import json
import logging
import threading
from typing import Annotated, Any, AsyncIterator, Dict, Optional, Sequence, TypedDict

from fastapi import Depends
from langchain_core.language_models import BaseChatModel
from langchain_core.messages import (
    AIMessage,
    AnyMessage,
    HumanMessage,
    SystemMessage,
)
from langchain_core.tools import BaseTool
from langgraph.graph import END, START, StateGraph
from langgraph.graph.message import add_messages
from langgraph.graph.state import CompiledStateGraph
from langgraph.prebuilt import ToolNode
from pydantic import BaseModel, Field
from sqlalchemy.ext.asyncio import AsyncSession

from ..domain.users import User
from ..infrastructure.db import get_async_session
from ..infrastructure.futu_tools import (
    QueryStockFinacialReport,
    QueryStockHistoricalData,
    QueryStockNews,
    QueryStockPeerComparison,
    QueryStockSpotData,
    QueryStockValue,
)
from ..infrastructure.llm_factory import (
    LLMConfig,
    get_chat_model,
    llm_config_cache_key,
    resolve_llm_config,
)

logger = logging.getLogger(__name__)

MAX_AGENT_ITERATIONS = 10

REPORT_SYSTEM_PROMPT = """你是金融专家，会使用很多金融工具：
1.QueryStockFinacialReport：查询财报
2.QueryStockHistoricalData：查询历史行情数据
3.QueryStockNews：查询股票相关新闻
4.QueryStockPeerComparison：查询和同行业比较的数据
5.QueryStockSpotData：查询当前行情
6.QueryStockValue：查询个股估值情况
请根据用户的股票代码，使用合适的工具查询最近的季度或者报告期的相关数据，结合价值投资的理念分析这家公司的四要素:
### 盈利能力
1. 净利率是否稳定，避免忽高忽低。
2. 毛利率越高说明有溢价空间，例如茅台常年90%+的毛利。
3. 净利润能否持续稳定，3~5年10%以上就是不错的

### 竞争优势
1. 营收增长率，如果跑赢行业平均，则说明在抢占市场。
2. 研发投入，尤其是科技公司，投入高则说明在提高技术壁垒。
3. 客户集中度，如果前5大客户占收入80%则说明有依赖过高的风险。

### 财务健康度
避免踩雷
1. 资产负债率，一般制造业在60%以下，金融服务业稍高但也要看结构。
2. 现金流，一般要常年为正，且和净利润成正比，避免赚钱但是没钱的现象。

### 估值
入场时机
1. 市盈率 PE，和行业平均相比是否合理。
2. 市净率 PB，适合重资产行业，例如银行，低于1时结合资产结构进行判断。

### 总结
最后评估该股票是否值得长期投资，主要亮点和风险是什么？以及当前价格是多少？
建议的投资价格区间是多少？预期的价格支撑点(阻力位)是多少？
"""


class ReportSummary(BaseModel):
    """Structured summary extracted from the final stock analysis report."""

    watch: bool = Field(description="是否值得长期投资")
    advantage: str = Field(description="亮点")
    risk: str = Field(description="风险")
    current_price: float = Field(description="当前价格")
    price_range: list[float] = Field(description="建议的投资价格区间")
    max_price: float = Field(description="价格支撑点(阻力位)")


class ReportState(TypedDict, total=False):
    messages: Annotated[list[AnyMessage], add_messages]
    iterations: int
    final_answer: str
    summary: Optional[Dict[str, Any]]
    error: Optional[str]


DEFAULT_REPORT_TOOLS: Sequence[BaseTool] = (
    QueryStockFinacialReport,
    QueryStockHistoricalData,
    QueryStockNews,
    QueryStockPeerComparison,
    QueryStockSpotData,
    QueryStockValue,
)


def build_fallback_summary(error: str) -> Dict[str, Any]:
    """Return a contract-compatible summary used when generation/extraction fails."""
    return {
        "watch": False,
        "advantage": "",
        "risk": f"报告生成失败: {error}",
        "current_price": None,
        "price_range": [],
        "max_price": None,
    }


def _message_text(content: Any) -> str:
    if isinstance(content, str):
        return content
    if isinstance(content, list):
        parts: list[str] = []
        for item in content:
            if isinstance(item, str):
                parts.append(item)
            elif isinstance(item, dict):
                text = item.get("text")
                if isinstance(text, str):
                    parts.append(text)
        return "".join(parts)
    return "" if content is None else str(content)


def build_report_graph(
    model: BaseChatModel,
    *,
    tools: Optional[Sequence[BaseTool]] = None,
    max_iterations: int = MAX_AGENT_ITERATIONS,
) -> CompiledStateGraph:
    """Build the LangGraph stock report generation workflow.

    Flow: agent (model + tools) -> ToolNode loop -> final answer ->
    structured summary extraction. The loop is bounded by ``max_iterations``.
    """
    report_tools = list(tools) if tools is not None else list(DEFAULT_REPORT_TOOLS)
    bound_model = model.bind_tools(report_tools)
    structured_model = model.with_structured_output(ReportSummary)
    tool_node = ToolNode(report_tools, handle_tool_errors=True)

    async def agent_node(state: ReportState) -> ReportState:
        response = await bound_model.ainvoke(state.get("messages", []))
        return {
            "messages": [response],
            "iterations": state.get("iterations", 0) + 1,
        }

    def route_after_agent(state: ReportState) -> str:
        messages = state.get("messages", [])
        last = messages[-1] if messages else None
        tool_calls = getattr(last, "tool_calls", None) or []
        if tool_calls:
            if state.get("iterations", 0) >= max_iterations:
                return "max_steps"
            return "tools"
        return "finalize"

    async def max_steps_node(state: ReportState) -> ReportState:
        messages = state.get("messages", [])
        last = messages[-1] if messages else None
        content = _message_text(getattr(last, "content", "")) if last else ""
        return {
            "final_answer": content
            or "已达到最大工具调用步数，未能生成完整分析报告。",
            "error": "max_iterations_exceeded",
        }

    async def finalize_node(state: ReportState) -> ReportState:
        final_answer = ""
        for message in reversed(state.get("messages", [])):
            if isinstance(message, AIMessage) and not getattr(
                message, "tool_calls", None
            ):
                text = _message_text(message.content)
                if text.strip():
                    final_answer = text
                    break
        if not final_answer:
            final_answer = state.get("final_answer") or ""
        if not final_answer:
            final_answer = "未能生成最终分析报告。"
        return {"final_answer": final_answer}

    async def summarize_node(state: ReportState) -> ReportState:
        final_answer = state.get("final_answer", "")
        messages = [
            SystemMessage(
                content="你是金融报告结构化提取助手，请从分析报告中准确提取关键信息。"
            ),
            HumanMessage(
                content=f"请从报告中提取关键信息。\n\n资产分析报告：{final_answer}"
            ),
        ]
        try:
            result = await structured_model.ainvoke(messages)
            if isinstance(result, BaseModel):
                summary = result.model_dump()
            elif isinstance(result, dict):
                summary = ReportSummary.model_validate(result).model_dump()
            else:
                raise ValueError(
                    f"Unexpected structured output type: {type(result)!r}"
                )
        except Exception as exc:  # pragma: no cover - exercised via tests
            logger.exception("Failed to extract structured report summary")
            summary = build_fallback_summary(str(exc))
        return {"summary": summary}

    builder = StateGraph(ReportState)
    builder.add_node("agent", agent_node)
    builder.add_node("tools", tool_node)
    builder.add_node("max_steps", max_steps_node)
    builder.add_node("finalize", finalize_node)
    builder.add_node("summarize", summarize_node)

    builder.add_edge(START, "agent")
    builder.add_conditional_edges(
        "agent",
        route_after_agent,
        {
            "tools": "tools",
            "max_steps": "max_steps",
            "finalize": "finalize",
        },
    )
    builder.add_edge("tools", "agent")
    builder.add_edge("max_steps", "finalize")
    builder.add_edge("finalize", "summarize")
    builder.add_edge("summarize", END)

    return builder.compile()


_GRAPH_CACHE: Dict[tuple[str, int], CompiledStateGraph] = {}
_GRAPH_CACHE_LOCK = threading.Lock()


def get_report_graph(
    config: Optional[LLMConfig] = None,
    *,
    max_iterations: int = MAX_AGENT_ITERATIONS,
) -> CompiledStateGraph:
    """Return a compiled graph cached by LLM config and max iterations."""
    resolved = config or resolve_llm_config()
    key = (llm_config_cache_key(resolved), max_iterations)
    with _GRAPH_CACHE_LOCK:
        graph = _GRAPH_CACHE.get(key)
        if graph is None:
            model = get_chat_model(resolved)
            graph = build_report_graph(model, max_iterations=max_iterations)
            _GRAPH_CACHE[key] = graph
        return graph


def clear_report_graph_cache() -> None:
    """Clear cached compiled graphs (mainly useful for tests)."""
    with _GRAPH_CACHE_LOCK:
        _GRAPH_CACHE.clear()


class ReportService:
    def __init__(self, session: Annotated[AsyncSession, Depends(get_async_session)]):
        self.session = session
        self.config = resolve_llm_config()
        self.model = get_chat_model(self.config)

    def _get_graph(self) -> CompiledStateGraph:
        return get_report_graph(self.config)

    async def generate_report(
        self, user: User, report_code: str
    ) -> AsyncIterator[str]:
        """
        生成股票分析报告，支持流式响应

        Args:
            user: 用户对象
            report_code: 股票代码

        Returns:
            生成器，逐块返回报告内容
        """
        graph = self._get_graph()
        input_state: ReportState = {
            "messages": [
                SystemMessage(content=REPORT_SYSTEM_PROMPT),
                HumanMessage(
                    content=f"请分析股票{report_code}的四要素，并总结。"
                ),
            ],
            "iterations": 0,
        }

        final_answer = ""
        final_answer_emitted = False
        summary: Optional[Dict[str, Any]] = None

        try:
            async for event in graph.astream_events(input_state, version="v2"):
                event_type = event.get("event")

                if event_type == "on_chat_model_stream":
                    chunk = event["data"]["chunk"]
                    text = _message_text(getattr(chunk, "content", None))
                    if text:
                        yield text
                elif event_type == "on_chat_model_end":
                    yield "\n\n\n"
                elif event_type == "on_tool_start":
                    yield (
                        f"\n\n[工具调用] {event['name']} with "
                        f"{event['data']['input']}\n\n"
                    )
                elif event_type == "on_chain_end":
                    name = event.get("name")
                    output = event.get("data", {}).get("output")
                    if name == "finalize" and isinstance(output, dict):
                        final_answer = output.get("final_answer") or ""
                        yield "[[Final Answer Start]]"
                        yield final_answer
                        yield "[[Final Answer End]]"
                        final_answer_emitted = True
                    elif name == "summarize" and isinstance(output, dict):
                        if output.get("summary") is not None:
                            summary = output["summary"]
                    elif name == "LangGraph" and isinstance(output, dict):
                        if output.get("summary") is not None:
                            summary = output["summary"]
                        if not final_answer_emitted and output.get("final_answer"):
                            final_answer = output["final_answer"]
                            yield "[[Final Answer Start]]"
                            yield final_answer
                            yield "[[Final Answer End]]"
                            final_answer_emitted = True
        except Exception as exc:
            logger.exception(
                "Report generation failed for report_code=%s", report_code
            )
            if not final_answer_emitted:
                yield "[[Final Answer Start]]"
                yield f"报告生成失败: {exc}"
                yield "[[Final Answer End]]"
            summary = build_fallback_summary(str(exc))

        if summary is None:
            summary = build_fallback_summary("未能生成结构化结果")

        yield "[[final output start]]"
        yield json.dumps(summary, ensure_ascii=False)
        yield "[[final output end]]"
