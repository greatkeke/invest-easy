#!/usr/bin/env python3
"""Local mock external services for the invest-easy local dev environment.

Single stdlib HTTP server on MOCK_PORT (default 9100) exposing:
  - GET  /health
  - POST /v1/chat/completions   OpenAI-compatible DeepSeek mock (stream + non-stream)
  - GET  /v1/models
  - GET  /v2/top-headlines      NewsAPI mock
  - GET  /v2/everything         NewsAPI mock
  - GET  /v2/sources            NewsAPI mock
"""
import json
import os
import sys
import time
from datetime import datetime, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse

PORT = int(os.environ.get("MOCK_PORT", "9100"))

REPORT_JSON = {
    "watch": True,
    "advantage": "Mock 分析：公司盈利稳定，毛利率较高，现金流健康，估值处于合理区间。",
    "risk": "Mock 分析：行业竞争加剧、宏观需求波动以及汇率风险。",
    "current_price": 123.45,
    "price_range": [100.0, 150.0],
    "max_price": 160.0,
}

REPORT_TEXT = (
    "## Mock 投资分析报告\n\n"
    "### 盈利能力\n净利率稳定，毛利率处于行业较高水平，净利润持续增长。\n\n"
    "### 竞争优势\n营收增速跑赢行业平均，研发投入持续提升技术壁垒。\n\n"
    "### 财务健康度\n资产负债率合理，经营性现金流常年为正。\n\n"
    "### 估值\n当前市盈率与行业平均相当，市净率合理。\n\n"
    "### 总结\nMock 结论：值得长期关注。当前价格约 123.45，"
    "建议投资价格区间 100.00 - 150.00，阻力位 160.00。\n"
)

NEWS_ARTICLES = [
    {
        "source": {"id": "mock-biz", "name": "Mock Business Wire"},
        "author": "Mock Reporter",
        "title": "Global markets steady as investors weigh rate outlook",
        "description": "Mock news summary: equities traded mixed amid rate expectations.",
        "url": "https://mock.news.local/articles/1",
        "urlToImage": "https://mock.news.local/images/1.jpg",
        "publishedAt": "2026-12-25T08:00:00Z",
        "content": "Mock article content 1. " * 5,
    },
    {
        "source": {"id": "mock-fin", "name": "Mock Financial Times"},
        "author": "Mock Editor",
        "title": "Technology shares lead gains in Asia trading",
        "description": "Mock news summary: tech stocks rose across Asian markets.",
        "url": "https://mock.news.local/articles/2",
        "urlToImage": "https://mock.news.local/images/2.jpg",
        "publishedAt": "2026-12-25T07:30:00Z",
        "content": "Mock article content 2. " * 5,
    },
    {
        "source": {"id": "mock-hk", "name": "Mock HK Daily"},
        "author": "Mock Author",
        "title": "Hong Kong stocks open higher on banking sector strength",
        "description": "Mock news summary: banking shares lifted the Hang Seng index.",
        "url": "https://mock.news.local/articles/3",
        "urlToImage": "https://mock.news.local/images/3.jpg",
        "publishedAt": "2026-12-25T07:00:00Z",
        "content": "Mock article content 3. " * 5,
    },
    {
        "source": {"id": "mock-us", "name": "Mock US Markets"},
        "author": "Mock Staff",
        "title": "US futures edge up ahead of inflation data",
        "description": "Mock news summary: futures point to a modestly higher open.",
        "url": "https://mock.news.local/articles/4",
        "urlToImage": "https://mock.news.local/images/4.jpg",
        "publishedAt": "2026-12-25T06:30:00Z",
        "content": "Mock article content 4. " * 5,
    },
    {
        "source": {"id": "mock-commodity", "name": "Mock Commodities"},
        "author": "Mock Analyst",
        "title": "Oil prices ease as supply concerns fade",
        "description": "Mock news summary: crude prices slipped in early trade.",
        "url": "https://mock.news.local/articles/5",
        "urlToImage": "https://mock.news.local/images/5.jpg",
        "publishedAt": "2026-12-25T06:00:00Z",
        "content": "Mock article content 5. " * 5,
    },
]

NEWS_SOURCES = [
    {"id": "mock-biz", "name": "Mock Business Wire", "description": "Mock business news", "url": "https://mock.news.local", "category": "business", "language": "en", "country": "us"},
    {"id": "mock-fin", "name": "Mock Financial Times", "description": "Mock finance news", "url": "https://mock.news.local", "category": "business", "language": "en", "country": "gb"},
    {"id": "mock-hk", "name": "Mock HK Daily", "description": "Mock HK news", "url": "https://mock.news.local", "category": "business", "language": "en", "country": "hk"},
]


def log(msg: str) -> None:
    print(f"[mock] {msg}", flush=True)


def _messages_text(body: dict) -> str:
    parts = []
    for m in body.get("messages") or []:
        content = m.get("content")
        if isinstance(content, list):
            content = " ".join(
                str(c.get("text", "")) if isinstance(c, dict) else str(c) for c in content
            )
        parts.append(str(content or ""))
    return "\n".join(parts)


def build_assistant_content(body: dict) -> str:
    text = _messages_text(body)
    lowered = text.lower()
    # report_service summary_agent prompt asks for key info / JSON extraction
    if "提取关键信息" in text or "资产分析报告" in text or (
        "watch" in lowered and "price_range" in lowered and "json" in lowered
    ):
        return "```json\n" + json.dumps(REPORT_JSON, ensure_ascii=False) + "\n```"
    return REPORT_TEXT


def build_structured_tool_call(body: dict):
    """Return (tool_name, arguments_json) when the request asks for structured output.

    LangGraph's ``with_structured_output(ReportSummary)`` sends the Pydantic schema
    as a forced tool call; answer with a matching tool_call instead of plain text.
    """
    for tool in body.get("tools") or []:
        fn = tool.get("function") if isinstance(tool, dict) else None
        if isinstance(fn, dict) and fn.get("name") == "ReportSummary":
            return fn["name"], json.dumps(REPORT_JSON, ensure_ascii=False)
    return None


class MockHandler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    server_version = "InvestEasyMock/1.0"

    def log_message(self, fmt, *args):  # silence default noisy stderr logs
        pass

    def _send_json(self, status: int, payload: dict) -> None:
        data = json.dumps(payload, ensure_ascii=False).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Access-Control-Allow-Origin", "*")
        self.end_headers()
        self.wfile.write(data)

    def do_OPTIONS(self):
        self.send_response(204)
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Access-Control-Allow-Methods", "GET, POST, OPTIONS")
        self.send_header("Access-Control-Allow-Headers", "*")
        self.send_header("Content-Length", "0")
        self.end_headers()

    def do_GET(self):
        parsed = urlparse(self.path)
        path = parsed.path.rstrip("/") or "/"
        query = parse_qs(parsed.query)
        if path in ("/health", "/"):
            self._send_json(200, {"status": "ok", "service": "invest-easy-mock"})
            return
        if path == "/v1/models":
            self._send_json(
                200,
                {
                    "object": "list",
                    "data": [
                        {"id": "deepseek-v4-pro", "object": "model", "owned_by": "mock"},
                        {"id": "deepseek-chat", "object": "model", "owned_by": "mock"},
                    ],
                },
            )
            return
        if path in ("/v2/top-headlines", "/v2/everything"):
            try:
                page = int(query.get("page", ["1"])[0])
                page_size = int(query.get("pageSize", query.get("page_size", ["10"]))[0])
            except ValueError:
                page, page_size = 1, 10
            page = max(page, 1)
            page_size = max(1, min(page_size, 100))
            start = (page - 1) * page_size
            articles = NEWS_ARTICLES[start : start + page_size]
            log(f"GET {self.path} -> {len(articles)} articles")
            self._send_json(
                200,
                {
                    "status": "ok",
                    "totalResults": len(NEWS_ARTICLES),
                    "articles": articles,
                },
            )
            return
        if path == "/v2/sources":
            log(f"GET {self.path}")
            self._send_json(200, {"status": "ok", "sources": NEWS_SOURCES})
            return
        self._send_json(404, {"error": "not found", "path": path})

    def do_POST(self):
        parsed = urlparse(self.path)
        path = parsed.path.rstrip("/") or "/"
        length = int(self.headers.get("Content-Length") or 0)
        raw = self.rfile.read(length) if length else b"{}"
        try:
            body = json.loads(raw.decode("utf-8") or "{}")
        except Exception:
            body = {}
        if path in ("/v1/chat/completions", "/chat/completions"):
            self._handle_chat(body)
            return
        self._send_json(404, {"error": "not found", "path": path})

    def _handle_chat(self, body: dict) -> None:
        model = body.get("model") or "deepseek-v4-pro"
        stream = bool(body.get("stream"))
        structured = build_structured_tool_call(body)
        content = "" if structured else build_assistant_content(body)
        has_tools = bool(body.get("tools"))
        log(
            f"POST /v1/chat/completions stream={stream} tools={has_tools} "
            f"structured={bool(structured)} messages={len(body.get('messages') or [])} "
            f"content_len={len(content)}"
        )
        created = int(time.time())
        cid = f"chatcmpl-mock-{created}"
        if not stream:
            if structured:
                tool_name, tool_args = structured
                message = {
                    "role": "assistant",
                    "content": None,
                    "tool_calls": [
                        {
                            "id": "call_mock_structured_1",
                            "type": "function",
                            "function": {"name": tool_name, "arguments": tool_args},
                        }
                    ],
                }
                finish_reason = "tool_calls"
            else:
                message = {"role": "assistant", "content": content}
                finish_reason = "stop"
            self._send_json(
                200,
                {
                    "id": cid,
                    "object": "chat.completion",
                    "created": created,
                    "model": model,
                    "choices": [
                        {
                            "index": 0,
                            "message": message,
                            "finish_reason": finish_reason,
                        }
                    ],
                    "usage": {
                        "prompt_tokens": 10,
                        "completion_tokens": max(1, len(content) // 4),
                        "total_tokens": 10 + max(1, len(content) // 4),
                    },
                },
            )
            return

        self.send_response(200)
        self.send_header("Content-Type", "text/event-stream; charset=utf-8")
        self.send_header("Cache-Control", "no-cache")
        self.send_header("Connection", "close")
        self.end_headers()
        self.close_connection = True

        def write_chunk(delta: dict, finish_reason=None) -> None:
            payload = {
                "id": cid,
                "object": "chat.completion.chunk",
                "created": created,
                "model": model,
                "choices": [
                    {
                        "index": 0,
                        "delta": delta,
                        "finish_reason": finish_reason,
                    }
                ],
            }
            line = "data: " + json.dumps(payload, ensure_ascii=False) + "\n\n"
            self.wfile.write(line.encode("utf-8"))
            self.wfile.flush()

        try:
            write_chunk({"role": "assistant", "content": ""})
            if structured:
                tool_name, tool_args = structured
                write_chunk(
                    {
                        "tool_calls": [
                            {
                                "index": 0,
                                "id": "call_mock_structured_1",
                                "type": "function",
                                "function": {"name": tool_name, "arguments": ""},
                            }
                        ]
                    }
                )
                write_chunk(
                    {
                        "tool_calls": [
                            {
                                "index": 0,
                                "function": {"arguments": tool_args},
                            }
                        ]
                    }
                )
                write_chunk({}, finish_reason="tool_calls")
            else:
                # Split into small chunks to exercise streaming aggregation.
                step = max(1, len(content) // 4)
                for i in range(0, len(content), step):
                    write_chunk({"content": content[i : i + step]})
                write_chunk({}, finish_reason="stop")
            self.wfile.write(b"data: [DONE]\n\n")
            self.wfile.flush()
        except (BrokenPipeError, ConnectionResetError):
            log("client disconnected during stream")


def main() -> None:
    server = ThreadingHTTPServer(("127.0.0.1", PORT), MockHandler)
    log(f"listening on http://127.0.0.1:{PORT}")
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        server.server_close()


if __name__ == "__main__":
    main()
