import json
from typing import Any, AsyncIterator, List, Optional

import pytest
from langchain_core.language_models import BaseChatModel
from langchain_core.messages import AIMessage, AIMessageChunk, BaseMessage
from langchain_core.outputs import ChatGeneration, ChatGenerationChunk, ChatResult
from langchain_core.runnables import RunnableLambda
from langchain_core.tools import tool
from pydantic import ConfigDict, Field

from app.services import report_service
from app.services.report_service import (
    ReportSummary,
    build_fallback_summary,
    build_report_graph,
    get_report_graph,
)


@tool
def LookupTool(symbol: str) -> dict:
    """Look up test data for a symbol."""
    return {"symbol": symbol, "metric": 42}


class FakeChatModel(BaseChatModel):
    """Deterministic streaming chat model for graph/SSE tests."""

    model_config = ConfigDict(arbitrary_types_allowed=True)

    scripted_responses: List[Any] = Field(default_factory=list)
    structured_result: Any = None
    structured_error: Optional[Exception] = None
    received_messages: List[List[BaseMessage]] = Field(default_factory=list)
    bound_tools: List[Any] = Field(default_factory=list)
    streaming: bool = True

    @property
    def _llm_type(self) -> str:
        return "fake-report-model"

    def _next_response(self, messages: List[BaseMessage]) -> Any:
        self.received_messages.append(list(messages))
        index = len(self.received_messages) - 1
        if index < len(self.scripted_responses):
            response = self.scripted_responses[index]
        elif self.scripted_responses:
            response = self.scripted_responses[-1]
        else:
            response = AIMessage(content="默认最终分析")
        if isinstance(response, Exception):
            raise response
        return response

    def _generate(
        self,
        messages: List[BaseMessage],
        stop: Optional[List[str]] = None,
        run_manager: Any = None,
        **kwargs: Any,
    ) -> ChatResult:
        response = self._next_response(messages)
        return ChatResult(generations=[ChatGeneration(message=response)])

    async def _astream(
        self,
        messages: List[BaseMessage],
        stop: Optional[List[str]] = None,
        run_manager: Any = None,
        **kwargs: Any,
    ) -> AsyncIterator[ChatGenerationChunk]:
        response = self._next_response(messages)
        content = response.content if isinstance(response.content, str) else ""
        tool_calls = getattr(response, "tool_calls", None) or []
        if content:
            midpoint = max(1, len(content) // 2)
            for piece in (content[:midpoint], content[midpoint:]):
                if not piece:
                    continue
                chunk = ChatGenerationChunk(
                    message=AIMessageChunk(content=piece)
                )
                if run_manager is not None:
                    await run_manager.on_llm_new_token(piece, chunk=chunk)
                yield chunk
        if tool_calls:
            tool_call_chunks = [
                {
                    "name": call["name"],
                    "args": json.dumps(call.get("args", {}), ensure_ascii=False),
                    "id": call.get("id"),
                    "index": index,
                    "type": "tool_call_chunk",
                }
                for index, call in enumerate(tool_calls)
            ]
            chunk = ChatGenerationChunk(
                message=AIMessageChunk(content="", tool_call_chunks=tool_call_chunks)
            )
            if run_manager is not None:
                await run_manager.on_llm_new_token("", chunk=chunk)
            yield chunk
        elif not content:
            chunk = ChatGenerationChunk(message=AIMessageChunk(content=""))
            if run_manager is not None:
                await run_manager.on_llm_new_token("", chunk=chunk)
            yield chunk

    def bind_tools(self, tools: Any, **kwargs: Any) -> "FakeChatModel":
        self.bound_tools = list(tools)
        return self

    def with_structured_output(self, schema: Any, **kwargs: Any) -> RunnableLambda:
        async def extract(messages: List[BaseMessage]) -> Any:
            if self.structured_error is not None:
                raise self.structured_error
            if self.structured_result is not None:
                return self.structured_result
            return ReportSummary(
                watch=True,
                advantage="稳定盈利能力",
                risk="估值偏高",
                current_price=100.0,
                price_range=[90.0, 120.0],
                max_price=120.0,
            )

        return RunnableLambda(extract)


class FakeReportService(report_service.ReportService):
    """ReportService with injected graph and no LLM configuration."""

    def __init__(self, graph: Any):
        self.session = object()
        self.config = None
        self.model = None
        self._test_graph = graph

    def _get_graph(self) -> Any:
        return self._test_graph


def _tool_call_message() -> AIMessage:
    return AIMessage(
        content="",
        tool_calls=[
            {
                "name": "LookupTool",
                "args": {"symbol": "AAPL"},
                "id": "call_1",
                "type": "tool_call",
            }
        ],
    )


def _summary_dict() -> dict:
    return {
        "watch": True,
        "advantage": "稳定盈利能力",
        "risk": "估值偏高",
        "current_price": 100.0,
        "price_range": [90.0, 120.0],
        "max_price": 120.0,
    }


class TestReportGraph:
    @pytest.mark.asyncio
    async def test_graph_runs_tool_loop_then_structured_summary(self):
        model = FakeChatModel(
            scripted_responses=[
                _tool_call_message(),
                AIMessage(content="最终分析结果"),
            ]
        )
        graph = build_report_graph(model, tools=[LookupTool], max_iterations=5)

        result = await graph.ainvoke(
            {
                "messages": [{"role": "user", "content": "分析 AAPL"}],
                "iterations": 0,
            }
        )

        assert result["iterations"] == 2
        assert result["final_answer"] == "最终分析结果"
        assert result["summary"] == _summary_dict()
        assert model.bound_tools == [LookupTool]
        # Tool result is passed back to the second model call.
        second_call_messages = model.received_messages[1]
        assert second_call_messages[-1].type == "tool"
        assert '"metric": 42' in second_call_messages[-1].content

    @pytest.mark.asyncio
    async def test_graph_stops_at_max_iterations(self):
        model = FakeChatModel(
            scripted_responses=[
                _tool_call_message(),
                _tool_call_message(),
                _tool_call_message(),
            ]
        )
        graph = build_report_graph(model, tools=[LookupTool], max_iterations=2)

        result = await graph.ainvoke(
            {
                "messages": [{"role": "user", "content": "分析 AAPL"}],
                "iterations": 0,
            }
        )

        assert result["iterations"] == 2
        assert result["error"] == "max_iterations_exceeded"
        assert "最大工具调用步数" in result["final_answer"]
        assert result["summary"] == _summary_dict()
        assert len(model.received_messages) == 2

    @pytest.mark.asyncio
    async def test_graph_falls_back_when_structured_extraction_fails(self):
        model = FakeChatModel(
            scripted_responses=[AIMessage(content="最终分析结果")],
            structured_error=RuntimeError("schema mismatch"),
        )
        graph = build_report_graph(model, tools=[LookupTool], max_iterations=3)

        result = await graph.ainvoke(
            {
                "messages": [{"role": "user", "content": "分析 AAPL"}],
                "iterations": 0,
            }
        )

        assert result["final_answer"] == "最终分析结果"
        assert result["summary"]["watch"] is False
        assert result["summary"]["price_range"] == []
        assert "schema mismatch" in result["summary"]["risk"]

    @pytest.mark.asyncio
    async def test_graph_propagates_model_exception(self):
        model = FakeChatModel(
            scripted_responses=[RuntimeError("model unavailable")]
        )
        graph = build_report_graph(model, tools=[LookupTool], max_iterations=3)

        with pytest.raises(RuntimeError, match="model unavailable"):
            await graph.ainvoke(
                {
                    "messages": [{"role": "user", "content": "分析 AAPL"}],
                    "iterations": 0,
                }
            )


class TestReportSSEContract:
    @pytest.mark.asyncio
    async def test_stream_preserves_sse_contract_and_tool_markers(self):
        model = FakeChatModel(
            scripted_responses=[
                _tool_call_message(),
                AIMessage(content="最终分析结果"),
            ]
        )
        graph = build_report_graph(model, tools=[LookupTool], max_iterations=5)
        service = FakeReportService(graph)

        chunks = [
            chunk
            async for chunk in service.generate_report(user=None, report_code="AAPL")
        ]

        # Token chunks are streamed.
        assert "最终分析结果" in "".join(
            chunk for chunk in chunks if not chunk.startswith("[[")
        )
        # Tool call marker preserves legacy format.
        tool_markers = [c for c in chunks if "[工具调用]" in c]
        assert len(tool_markers) == 1
        assert "LookupTool" in tool_markers[0]
        assert "AAPL" in tool_markers[0]
        # Final answer markers wrap the final answer.
        assert chunks.index("[[Final Answer Start]]") < chunks.index("[[Final Answer End]]")
        start = chunks.index("[[Final Answer Start]]")
        end = chunks.index("[[Final Answer End]]")
        assert "".join(chunks[start + 1 : end]) == "最终分析结果"
        # Final JSON markers wrap a valid JSON object with the legacy schema.
        output_start = chunks.index("[[final output start]]")
        output_end = chunks.index("[[final output end]]")
        final_json = "".join(chunks[output_start + 1 : output_end])
        parsed = json.loads(final_json)
        assert parsed == _summary_dict()
        assert set(parsed) == {
            "watch",
            "advantage",
            "risk",
            "current_price",
            "price_range",
            "max_price",
        }

    @pytest.mark.asyncio
    async def test_stream_emits_fallback_output_on_model_exception(self):
        model = FakeChatModel(
            scripted_responses=[RuntimeError("model unavailable")]
        )
        graph = build_report_graph(model, tools=[LookupTool], max_iterations=3)
        service = FakeReportService(graph)

        chunks = [
            chunk
            async for chunk in service.generate_report(user=None, report_code="AAPL")
        ]

        assert "[[Final Answer Start]]" in chunks
        assert "[[Final Answer End]]" in chunks
        error_answer = "".join(
            chunks[chunks.index("[[Final Answer Start]]") + 1 : chunks.index("[[Final Answer End]]")]
        )
        assert "model unavailable" in error_answer
        output_start = chunks.index("[[final output start]]")
        output_end = chunks.index("[[final output end]]")
        parsed = json.loads("".join(chunks[output_start + 1 : output_end]))
        assert parsed["watch"] is False
        assert "model unavailable" in parsed["risk"]

    @pytest.mark.asyncio
    async def test_stream_emits_valid_json_on_max_steps(self):
        model = FakeChatModel(
            scripted_responses=[
                _tool_call_message(),
                _tool_call_message(),
                _tool_call_message(),
            ]
        )
        graph = build_report_graph(model, tools=[LookupTool], max_iterations=2)
        service = FakeReportService(graph)

        chunks = [
            chunk
            async for chunk in service.generate_report(user=None, report_code="AAPL")
        ]

        assert "[[Final Answer Start]]" in chunks
        output_start = chunks.index("[[final output start]]")
        output_end = chunks.index("[[final output end]]")
        parsed = json.loads("".join(chunks[output_start + 1 : output_end]))
        assert parsed == _summary_dict()


class TestReportGraphCaching:
    def test_get_report_graph_reuses_compiled_graph_for_same_config(self, monkeypatch):
        calls = []
        model = FakeChatModel(scripted_responses=[AIMessage(content="ok")])

        def fake_get_chat_model(config, *, streaming=True):
            calls.append(config)
            return model

        monkeypatch.setattr(report_service, "get_chat_model", fake_get_chat_model)
        report_service.clear_report_graph_cache()

        config = report_service.LLMConfig(
            provider="deepseek",
            model="deepseek-v4-pro",
            api_key="sk-test",
        )
        first = get_report_graph(config)
        second = get_report_graph(config)

        assert first is second
        assert len(calls) == 1

        changed = report_service.LLMConfig(
            provider="deepseek",
            model="deepseek-v4-pro",
            api_key="sk-test",
            base_url="http://127.0.0.1:9100/v1",
        )
        third = get_report_graph(changed)
        assert third is not first
        assert len(calls) == 2

    def test_fallback_summary_keeps_contract_keys(self):
        summary = build_fallback_summary("boom")
        assert set(summary) == {
            "watch",
            "advantage",
            "risk",
            "current_price",
            "price_range",
            "max_price",
        }
        assert "boom" in summary["risk"]
