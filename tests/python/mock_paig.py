#!/usr/bin/env python3
"""Tiny PAIG-shaped mock for Meong's offline tests."""
import argparse
import json
import os
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

MODELS = [
    "mock/plain",
    "mock/effort",
    "mock/split",
    "mock/markdown",
    "mock/slow",
    "mock/huge",
    "mock/edge",
    "mock/json200",
    "mock/slowerror",
    "mock/error",
    "mock/error200",
    "mock/reasononly",
    "mock/tinyctx",
    "mock/flaky",
    "mock/flaky-tmux",
    "mock/cache",
    "mock/nocache",
    "mock/json200cache",
    "mock/tools",
    "mock/tools-frag",
    "mock/tools-multi",
    "mock/tools-session",
    "mock/tools-think",
    "mock/tools-think-slow",
    "mock/edit",
    "mock/write-create",
    "mock/write-overwrite",
    "mock/write-existing",
    "mock/write-long",
    "mock/shell",
    "mock/shell-long",
    "mock/shell-slow",
    "mock/failcall",
    "mock/ninecalls",
    "mock/ninecallsfrag",
    "mock/ask2",
    "mock/deny2",
    "mock/args",
    "mock/badindex",
    "mock/tools8sum",
    "mock/tools8cap",
    "mock/retrycap",
    "mock/capwrite",
    "mock/ask8",
]
FLAKY = {}
FLAKY_LOCK = threading.Lock()
TITLE_HITS = {"count": 0}
TITLE_LOCK = threading.Lock()
BODIES = []
BODIES_LOCK = threading.Lock()
CAPABILITIES = {
    "mock/effort": {
        "context_window": 131072,
        "max_output_tokens": 65536,
        "supports_function_calling": True,
        "supports_reasoning": True,
        "supports_prompt_caching": True,
        "input_cost_per_token": 0,
        "output_cost_per_token": 0,
        "estimated": True,
    },
    "mock/split": {
        "context_window": 131072,
        "max_output_tokens": 65536,
        "supports_function_calling": True,
        "supports_reasoning": False,
        "supports_prompt_caching": True,
        "input_cost_per_token": 0,
        "output_cost_per_token": 0,
        "estimated": True,
    },
    "mock/tinyctx": {
        "context_window": 100,
    },
    "mock/tools": {
        "context_window": 131072,
        "max_output_tokens": 65536,
        "supports_function_calling": True,
        "supports_reasoning": False,
        "supports_prompt_caching": True,
        "input_cost_per_token": 0,
        "output_cost_per_token": 0,
        "estimated": True,
    },
    "mock/tools-frag": {
        "context_window": 131072,
        "max_output_tokens": 65536,
        "supports_function_calling": True,
        "supports_reasoning": False,
        "supports_prompt_caching": True,
        "input_cost_per_token": 0,
        "output_cost_per_token": 0,
        "estimated": True,
    },
    "mock/tools-multi": {
        "context_window": 131072,
        "max_output_tokens": 65536,
        "supports_function_calling": True,
        "supports_reasoning": False,
        "supports_prompt_caching": True,
        "input_cost_per_token": 0,
        "output_cost_per_token": 0,
        "estimated": True,
    },
    "mock/tools-think": {
        "context_window": 131072,
        "max_output_tokens": 65536,
        "supports_function_calling": True,
        "supports_reasoning": True,
        "supports_prompt_caching": True,
        "input_cost_per_token": 0,
        "output_cost_per_token": 0,
        "estimated": True,
    },
    "mock/tools-think-slow": {
        "context_window": 131072,
        "max_output_tokens": 65536,
        "supports_function_calling": True,
        "supports_reasoning": True,
        "supports_prompt_caching": True,
        "input_cost_per_token": 0,
        "output_cost_per_token": 0,
        "estimated": True,
    },
}
CAPABILITIES["mock/tools-session"] = dict(CAPABILITIES["mock/tools-multi"])
CAPABILITIES["mock/edge"] = dict(CAPABILITIES["mock/tools"])
CAPABILITIES["mock/edit"] = dict(CAPABILITIES["mock/tools-multi"])
CAPABILITIES["mock/edit-long"] = dict(CAPABILITIES["mock/tools-multi"])
CAPABILITIES["mock/write-create"] = dict(CAPABILITIES["mock/tools-multi"])
CAPABILITIES["mock/write-overwrite"] = dict(CAPABILITIES["mock/tools-multi"])
CAPABILITIES["mock/write-existing"] = dict(CAPABILITIES["mock/tools-multi"])
CAPABILITIES["mock/write-long"] = dict(CAPABILITIES["mock/tools-multi"])
CAPABILITIES["mock/shell"] = dict(CAPABILITIES["mock/tools-multi"])
CAPABILITIES["mock/shell-long"] = dict(CAPABILITIES["mock/tools-multi"])
CAPABILITIES["mock/shell-slow"] = dict(CAPABILITIES["mock/tools-multi"])
for _m in (
    "mock/failcall",
    "mock/ninecalls",
    "mock/ninecallsfrag",
    "mock/ask2",
    "mock/deny2",
    "mock/args",
    "mock/badindex",
    "mock/tools8sum",
    "mock/tools8cap",
    "mock/retrycap",
    "mock/capwrite",
    "mock/ask8",
):
    CAPABILITIES[_m] = dict(CAPABILITIES["mock/tools-multi"])
CHUNKS = [3, 11, 1, 7, 19, 5, 13, 2]
TOOL_CALL_ID = "call_1"
TOOL_NAME = "read_file"
TOOL_ARGS = '{"path":"/proj/version.txt"}'
TOOL_OK_ARGS = '{"path":"notes.md","start_line":1,"end_line":3}'
TOOL_DIR_ID = "call_2"
TOOL_DIR_NAME = "list_dir"
TOOL_DIR_ARGS = '{"path":"."}'
TOOL_OTHER_ARGS = '{"path":"/proj/other.txt"}'
EDIT_ARGS = os.environ.get(
    "MOCK_EDIT_ARGS",
    '{"path":"/tmp/meong-card.txt","old_string":"beta","new_string":"BETA"}',
)
EDIT_LONG_ARGS = os.environ.get(
    "MOCK_EDIT_LONG_ARGS",
    '{"path":"/tmp/meong-card-long.txt","old_string":"beta","new_string":"X"}',
)
WRITE_CREATE_ARGS = os.environ.get(
    "MOCK_WRITE_CREATE_ARGS",
    '{"path":"/tmp/meong-write-new.txt","content":"created\\n"}',
)
WRITE_OVERWRITE_ARGS = os.environ.get(
    "MOCK_WRITE_OVERWRITE_ARGS",
    '{"path":"/tmp/meong-write-exists.txt","content":"new\\n",'
    '"overwrite":true}',
)
WRITE_EXISTING_ARGS = os.environ.get(
    "MOCK_WRITE_EXISTING_ARGS",
    '{"path":"/tmp/meong-write-exists.txt","content":"clobber\\n"}',
)
WRITE_LONG_ARGS = os.environ.get(
    "MOCK_WRITE_LONG_ARGS",
    '{"path":"/tmp/meong-write-long.txt","content":'
    '"one\\ntwo\\nthree\\nfour\\nfive\\nsix\\nseven\\n"}',
)
SHELL_ARGS = os.environ.get(
    "MOCK_SHELL_ARGS", '{"command":"printf shell-ok"}'
)
SHELL_LONG_ARGS = os.environ.get(
    "MOCK_SHELL_LONG_ARGS",
    json.dumps({
        "command": "printf '%s' \"$((7*191))\" # " + "a" * 230 + "TAILMARK"
    }),
)
SHELL_SLOW_ARGS = os.environ.get(
    "MOCK_SHELL_SLOW_ARGS",
    json.dumps({"command": "echo $$ > /tmp/meong-gate7c-sig.pid; sleep 5"}),
)
TOOL_CONTRACT = {
    "mock/tools": [(TOOL_CALL_ID, TOOL_NAME)],
    "mock/edge": [(TOOL_CALL_ID, TOOL_NAME)],
    "mock/tools-frag": [(TOOL_CALL_ID, TOOL_NAME)],
    "mock/edit": [(TOOL_CALL_ID, "edit")],
    "mock/edit-long": [(TOOL_CALL_ID, "edit")],
    "mock/write-create": [(TOOL_CALL_ID, "write")],
    "mock/write-overwrite": [(TOOL_CALL_ID, "write")],
    "mock/write-existing": [(TOOL_CALL_ID, "write")],
    "mock/write-long": [(TOOL_CALL_ID, "write")],
    "mock/shell": [(TOOL_CALL_ID, "shell")],
    "mock/shell-long": [(TOOL_CALL_ID, "shell")],
    "mock/shell-slow": [(TOOL_CALL_ID, "shell")],
    "mock/tools-multi": [
        (TOOL_CALL_ID, TOOL_NAME),
        (TOOL_DIR_ID, TOOL_DIR_NAME),
    ],
    "mock/tools-session": [
        (TOOL_CALL_ID, TOOL_NAME),
        (TOOL_DIR_ID, TOOL_NAME),
    ],
    "mock/tools-think": [(TOOL_CALL_ID, TOOL_NAME)],
    "mock/tools-think-slow": [(TOOL_CALL_ID, TOOL_NAME)],
    # Settlement cases: the follow-up body must pair every stored call.
    "mock/failcall": [("f0", TOOL_NAME), ("f1", TOOL_NAME)],
    "mock/ninecalls": [("c%d" % i, TOOL_NAME) for i in range(8)],
    "mock/ninecallsfrag": [("c%d" % i, TOOL_NAME) for i in range(8)],
    "mock/ask2": [("a0", TOOL_NAME), ("a1", "write")],
    "mock/deny2": [("a0", TOOL_NAME), ("a1", "write")],
    "mock/args": [("g0", TOOL_NAME)],
    "mock/badindex": [("i0", TOOL_NAME)],
}
# These cases build a fresh r1..r8 history per round, so the strict table
# above cannot name every id; pairing is checked structurally instead.
PAIRING_ONLY = {
    "mock/tools8sum",
    "mock/tools8cap",
    "mock/retrycap",
    "mock/capwrite",
    "mock/ask8",
}
TOOL_CASES = (
    "mock/failcall",
    "mock/ninecalls",
    "mock/ninecallsfrag",
    "mock/ask2",
    "mock/deny2",
    "mock/args",
    "mock/badindex",
)
TOOL_CASE_DONE = {
    "mock/failcall": "fail done",
    "mock/ninecalls": "nine done",
    "mock/ninecallsfrag": "nine done",
    "mock/ask2": "ask done",
    "mock/deny2": "deny done",
    "mock/args": "args done",
    "mock/badindex": "badindex done",
}
# C1 loop cases are content-driven, so /retry can restart the same turn from
# zero results without a per-model request counter.
C1_CASES = (
    "mock/tools8sum",
    "mock/tools8cap",
    "mock/retrycap",
    "mock/capwrite",
    "mock/ask8",
)


def c1_text_frames(model, text):
    return [
        sse_frame(chunk_obj(model, {"content": text})),
        sse_frame(chunk_obj(model, {}, "stop")),
        sse_frame(usage_obj(model)),
        b"data: [DONE]\n\n",
    ]


def c1_read_frame(model, cid, path):
    return sse_frame(
        chunk_obj(
            model,
            {
                "tool_calls": [
                    tool_case_call(
                        0, cid, TOOL_NAME, '{"path":"%s"}' % path
                    )
                ]
            },
        )
    )


def c1_tail(model):
    return [
        sse_frame(chunk_obj(model, {}, "tool_calls")),
        sse_frame(usage_obj(model)),
        b"data: [DONE]\n\n",
    ]


def c1_scene(model, body):
    """Return (kind, arg) for one C1 chat request.

    Rounds 1..7 each answer with one read; the request carrying the eighth
    result gets the case's final response. Any request with a second user
    message is the follow-up after the turn ended.
    """
    try:
        req = json.loads(body)
    except (ValueError, TypeError):
        req = {}
    msgs = req.get("messages") or []
    users = [m.get("content") for m in msgs if m.get("role") == "user"]
    results = [m for m in msgs if m.get("role") == "tool"]
    if model == "mock/tools8sum":
        if len(users) > 1:
            return ("text", "second done")
        if len(results) >= 8:
            return ("text", "cap summary")
        return ("read", len(results) + 1)
    if model == "mock/tools8cap":
        if len(users) > 1:
            return ("text", "cap done")
        if len(results) >= 8:
            return ("read", 9)
        return ("read", len(results) + 1)
    if model == "mock/retrycap":
        if len(users) > 1:
            return ("text", "retry done")
        if len(results) >= 8:
            return ("read", 9)
        return ("read", len(results) + 1)
    if model == "mock/capwrite":
        if len(users) > 1:
            return ("text", "capwrite done")
        if len(results) >= 8:
            return ("write", 9)
        return ("read", len(results) + 1)
    if model == "mock/ask8":
        if len(users) > 1:
            return ("text", "ask8 done")
        if len(results) >= 7:
            return ("pair", 8)
        return ("read", len(results) + 1)
    raise SystemExit("unknown C1 case %r" % model)
# mock/tools-frag ships TOOL_ARGS split into exactly these three deltas; the
# later two carry neither `index` nor `id`, so a client that only joins by
# index or id sees three calls, not one. See tool_accum.c.
TOOL_ARG_FRAGS = ['{"path":', '"/proj/', 'version.txt"}']
EDGE_ARGS = '{"path":"README.md"}'


def sse_frame(obj):
    return b"data: " + json.dumps(obj, separators=(",", ":")).encode() + b"\n\n"


def chunk_obj(model, delta, finish=None):
    return {
        "id": "chatcmpl-mock",
        "object": "chat.completion.chunk",
        "created": int(time.time()),
        "model": model,
        "choices": [
            {
                "index": 0,
                "delta": delta,
                "finish_reason": finish,
            }
        ],
    }


def usage_dict(model, prompt=42, completion=7):
    usage = {
        "prompt_tokens": prompt,
        "completion_tokens": completion,
        "total_tokens": prompt + completion,
    }
    if model in ("mock/cache", "mock/json200cache"):
        usage["prompt_tokens_details"] = {
            "cached_tokens": 30 if prompt == 42 else 8
        }
    return usage


def usage_obj(model):
    return {
        "id": "chatcmpl-mock",
        "object": "chat.completion.chunk",
        "created": int(time.time()),
        "model": model,
        "choices": [],
        "usage": usage_dict(model),
    }


def tool_case_call(index, cid, name, args):
    return {
        "index": index,
        "id": cid,
        "type": "function",
        "function": {"name": name, "arguments": args},
    }


def is_title_request(req):
    for m in req.get("messages") or []:
        if m.get("role") == "system" and "write a title for this chat" in (
            m.get("content") or ""
        ).lower():
            return True
    return False


def tool_result_error(req, model):
    """Check every role:"tool" message against the model's call contract.

    Returns None when the tool turn is well formed, else a reason string that
    do_POST serves as HTTP 400 so a broken client fails loudly instead of
    silently passing the TUI test.
    """
    want = TOOL_CONTRACT.get(model) or [(TOOL_CALL_ID, TOOL_NAME)]
    msgs = req.get("messages") or []
    got = [m for m in msgs if m.get("role") == "tool"]
    has_calls = any(
        m.get("role") == "assistant" and m.get("tool_calls") for m in msgs
    )
    if not got and not has_calls:
        return None
    if model in PAIRING_ONLY:
        calls = [
            c
            for m in msgs
            if m.get("role") == "assistant"
            for c in m.get("tool_calls") or []
        ]
        if len(got) != len(calls):
            return "expected %d tool messages, got %d" % (
                len(calls),
                len(got),
            )
        seen = {}
        for m in got:
            cid = m.get("tool_call_id")
            if not cid or cid in seen:
                return "tool result id %r is missing or duplicated" % (cid,)
            if not m.get("content"):
                return "tool result %r is empty" % (cid,)
            seen[cid] = m
        for c in calls:
            cid = c.get("id")
            name = (c.get("function") or {}).get("name")
            m = seen.get(cid)
            if m is None:
                return "assistant call %r has no result" % (cid,)
            if m.get("name") != name:
                return "result name mismatch for %r" % (cid,)
        return None
    if len(got) != len(want):
        return "expected %d tool messages, got %d" % (len(want), len(got))
    for m, (call_id, name) in zip(got, want):
        if m.get("tool_call_id") != call_id:
            return "tool_call_id must be %r, got %r" % (
                call_id,
                m.get("tool_call_id"),
            )
        if m.get("name") != name:
            return "tool name must be %r, got %r" % (name, m.get("name"))
        if not m.get("content"):
            return "tool content must be non-empty"
    return None


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, fmt, *args):
        pass

    def _json(self, status, payload):
        body = json.dumps(payload, separators=(",", ":")).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        try:
            self.wfile.write(body)
        except (BrokenPipeError, ConnectionResetError):
            pass

    def do_GET(self):
        if self.path == "/health":
            self._json(200, {"ok": True, "service": "mock-paig"})
            return
        if self.path.rstrip("/") == "/stats":
            with TITLE_LOCK:
                self._json(200, {"title_hits": TITLE_HITS["count"]})
            return
        if self.path.rstrip("/") == "/bodies":
            with BODIES_LOCK:
                self._json(200, {"bodies": list(BODIES)})
            return
        if self.path.rstrip("/") == "/v1/models":
            data = []
            for m in MODELS:
                entry = {
                    "id": m,
                    "object": "model",
                    "created": 1,
                    "owned_by": "mock",
                }
                if m in CAPABILITIES:
                    entry["capabilities"] = CAPABILITIES[m]
                data.append(entry)
            self._json(200, {"object": "list", "data": data})
            return
        self._json(404, {"error": {"message": "not found"}})

    def _chunk(self, data):
        self.wfile.write(b"%x\r\n" % len(data) + data + b"\r\n")
        self.wfile.flush()

    def _stream_simple(self, model, text):
        self.send_response(200)
        self.send_header("Content-Type", "text/event-stream; charset=utf-8")
        self.send_header("Transfer-Encoding", "chunked")
        self.end_headers()
        payload = b"".join(
            [
                sse_frame(chunk_obj(model, {"content": text})),
                sse_frame(usage_obj(model)),
                b"data: [DONE]\n\n",
            ]
        )
        try:
            self._chunk(payload)
            self.wfile.write(b"0\r\n\r\n")
            self.wfile.flush()
        except (BrokenPipeError, ConnectionResetError):
            pass

    def _stream(self, model, body):
        self.send_response(200)
        self.send_header("Content-Type", "text/event-stream; charset=utf-8")
        self.send_header("Cache-Control", "no-cache, no-transform")
        self.send_header("Transfer-Encoding", "chunked")
        self.end_headers()

        if model == "mock/split":
            frames = [
                sse_frame(
                    chunk_obj(model, {"reasoning_content": "thinking a little "})
                ),
                sse_frame(chunk_obj(model, {"content": "Hello, "})),
                sse_frame(chunk_obj(model, {"content": "Meong 🌊🐟"})),
                sse_frame(
                    chunk_obj(
                        model,
                        {"content": " done.\n\n```c\nint x = 1;\n```\n"},
                        "stop",
                    )
                ),
                sse_frame(usage_obj(model)),
                b"data: [DONE]\n\n",
            ]
            payload = b"".join(frames)
        elif model == "mock/effort":
            try:
                req = json.loads(body)
            except (ValueError, TypeError):
                req = {}
            effort = req.get("reasoning_effort") or "none"
            frames = [
                sse_frame(chunk_obj(model, {"content": "effort=%s" % effort})),
                sse_frame(usage_obj(model)),
                b"data: [DONE]\n\n",
            ]
            payload = b"".join(frames)
        elif model == "mock/markdown":
            chunks = [
                "# Head",
                "ing\n\nThis is **bo",
                "ld**, *it",
                "alic* and `co",
                "de`.\n\n- one\n- t",
                "wo\n\n1. first\n2. second\n- [ ] todo\n- [x] done\n",
                "~~gone~~ text\n\n> quoted\n\n| name | age |\n|---",
                "|---|\n| meong | 9 |\n\n```c\n",
                "int x = 1;\n```\n\n[Docs](https://example.com)\n",
            ]
            frames = [
                sse_frame(chunk_obj(model, {"content": text})) for text in chunks
            ]
            frames += [
                sse_frame(chunk_obj(model, {}, "stop")),
                sse_frame(usage_obj(model)),
                b"data: [DONE]\n\n",
            ]
            payload = b"".join(frames)
        elif model == "mock/slow":
            try:
                req = json.loads(body)
                second = any(
                    m.get("role") == "user" and m.get("content") == "second"
                    for m in req.get("messages", [])
                )
            except (ValueError, TypeError):
                second = False
            if second:
                frames = [
                    sse_frame(chunk_obj(model, {"content": "queued reply"})),
                    sse_frame(usage_obj(model)),
                    b"data: [DONE]\n\n",
                ]
            else:
                frames = [
                    sse_frame(chunk_obj(model, {"content": "slow "})),
                    sse_frame(chunk_obj(model, {"content": "token "})),
                    sse_frame(chunk_obj(model, {"content": "stream"})),
                    sse_frame(usage_obj(model)),
                    b"data: [DONE]\n\n",
                ]
            payload = b"".join(frames)
        elif model == "mock/slowerror":
            frames = [
                sse_frame(chunk_obj(model, {"content": "slow "})),
                sse_frame(chunk_obj(model, {"content": "error "})),
                b'data: {"error":{"message":"mock queue failure"}}\n\n',
            ]
            payload = b"".join(frames)
        elif model == "mock/reasononly":
            frames = [
                sse_frame(
                    chunk_obj(
                        model,
                        {"reasoning_content": "First pass:\n\n- alpha beta "
                                              "gamma delta"},
                    )
                ),
                sse_frame(
                    chunk_obj(
                        model,
                        {"reasoning_content": "\n\n## Plan\nlast thought"},
                    )
                ),
                sse_frame(usage_obj(model)),
                b"data: [DONE]\n\n",
            ]
            payload = b"".join(frames)
        elif model == "mock/edge":
            try:
                req = json.loads(body)
            except (ValueError, TypeError):
                req = {}
            if os.environ.get("MOCK_TRACE"):
                print(
                    "EDGE title=%s msgs=%s"
                    % (
                        is_title_request(req),
                        [
                            (m.get("role"), (m.get("content") or "")[:40])
                            for m in req.get("messages") or []
                        ],
                    ),
                    flush=True,
                )
            if is_title_request(req):
                frames = [
                    sse_frame(chunk_obj(model, {"content": "mock chat title"})),
                    sse_frame(chunk_obj(model, {}, "stop")),
                    sse_frame(usage_obj(model)),
                    b"data: [DONE]\n\n",
                ]
            else:
                msgs = req.get("messages") or []
                has_user = any(
                    m.get("role") == "user" and m.get("content") == "first"
                    for m in msgs
                )
                has_blob = any(
                    m.get("role") == "assistant"
                    and len(m.get("content") or "") > 1000
                    for m in msgs
                )
                has_tool = any(m.get("role") == "tool" for m in msgs)
                if has_user and has_blob and has_tool:
                    frames = [
                        sse_frame(chunk_obj(model, {"content": "edge ok"})),
                        sse_frame(chunk_obj(model, {}, "stop")),
                        sse_frame(usage_obj(model)),
                        b"data: [DONE]\n\n",
                    ]
                elif has_user and not has_tool:
                    frames = [
                        sse_frame(
                            chunk_obj(model, {"content": "x" * 210000})
                        ),
                        sse_frame(
                            chunk_obj(
                                model,
                                {
                                    "tool_calls": [
                                        {
                                            "index": 0,
                                            "id": TOOL_CALL_ID,
                                            "type": "function",
                                            "function": {
                                                "name": TOOL_NAME,
                                                "arguments": EDGE_ARGS,
                                            },
                                        }
                                    ]
                                },
                            )
                        ),
                        sse_frame(chunk_obj(model, {}, "tool_calls")),
                        sse_frame(usage_obj(model)),
                        b"data: [DONE]\n\n",
                    ]
                else:
                    frames = [
                        sse_frame(chunk_obj(model, {"content": "edge missing"})),
                        sse_frame(chunk_obj(model, {}, "stop")),
                        sse_frame(usage_obj(model)),
                        b"data: [DONE]\n\n",
                    ]
            payload = b"".join(frames)
        elif model in C1_CASES:
            kind, arg = c1_scene(model, body)
            if kind == "text":
                frames = c1_text_frames(model, arg)
            elif kind == "read":
                cid = "r%d" % arg
                path = "round-1.txt" if arg == 9 else "round-%d.txt" % arg
                frames = [c1_read_frame(model, cid, path)] + c1_tail(model)
            elif kind == "write":
                frames = [
                    sse_frame(
                        chunk_obj(
                            model,
                            {
                                "tool_calls": [
                                    tool_case_call(
                                        0,
                                        "w9",
                                        "write",
                                        '{"path":"created.txt",'
                                        '"content":"from mock\\n"}',
                                    )
                                ]
                            },
                        )
                    )
                ] + c1_tail(model)
            else:  # pair: round 8 asks for a read and a write
                frames = [
                    sse_frame(
                        chunk_obj(
                            model,
                            {
                                "tool_calls": [
                                    tool_case_call(
                                        0,
                                        "a0",
                                        TOOL_NAME,
                                        '{"path":"round-8.txt"}',
                                    ),
                                    tool_case_call(
                                        1,
                                        "a1",
                                        "write",
                                        '{"path":"created.txt",'
                                        '"content":"from mock\\n"}',
                                    ),
                                ]
                            },
                        )
                    )
                ] + c1_tail(model)
            payload = b"".join(frames)
        elif model in TOOL_CASES:
            try:
                req = json.loads(body)
                answered = any(
                    m.get("role") == "tool" for m in req.get("messages") or []
                )
            except (ValueError, TypeError):
                answered = False
            if answered:
                frames = [
                    sse_frame(
                        chunk_obj(model, {"content": TOOL_CASE_DONE[model]})
                    ),
                    sse_frame(chunk_obj(model, {}, "stop")),
                    sse_frame(usage_obj(model)),
                    b"data: [DONE]\n\n",
                ]
            elif model == "mock/failcall":
                # Two complete calls, then the request fails: both calls are
                # unanswered and must settle with the request-failure text.
                frames = [
                    sse_frame(
                        chunk_obj(
                            model,
                            {
                                "tool_calls": [
                                    tool_case_call(
                                        0, "f0", TOOL_NAME,
                                        '{"path":"round-1.txt"}',
                                    )
                                ]
                            },
                        )
                    ),
                    sse_frame(
                        chunk_obj(
                            model,
                            {
                                "tool_calls": [
                                    tool_case_call(
                                        1, "f1", TOOL_NAME,
                                        '{"path":"round-2.txt"}',
                                    )
                                ]
                            },
                        )
                    ),
                    b'data: {"error":{"message":"mock failure after calls"}}'
                    b"\n\n",
                    b"data: [DONE]\n\n",
                ]
            elif model == "mock/ninecalls":
                # Ten calls in one response: the 9th and 10th are over the
                # per-response cap; the 8 stored calls are settled.
                frames = [
                    sse_frame(
                        chunk_obj(
                            model,
                            {
                                "tool_calls": [
                                    tool_case_call(
                                        i, "c%d" % i, TOOL_NAME,
                                        '{"path":"version.txt"}',
                                    )
                                ]
                            },
                        )
                    )
                    for i in range(10)
                ]
                frames += [
                    sse_frame(chunk_obj(model, {}, "tool_calls")),
                    sse_frame(usage_obj(model)),
                    b"data: [DONE]\n\n",
                ]
            elif model == "mock/ninecallsfrag":
                # The 9th and 10th calls arrive as id/name plus two argument
                # deltas each: the dropped count must stay 2, not 6.
                frames = [
                    sse_frame(
                        chunk_obj(
                            model,
                            {
                                "tool_calls": [
                                    tool_case_call(
                                        i, "c%d" % i, TOOL_NAME,
                                        '{"path":"version.txt"}',
                                    )
                                ]
                            },
                        )
                    )
                    for i in range(8)
                ]
                for i in (8, 9):
                    frames.append(
                        sse_frame(
                            chunk_obj(
                                model,
                                {
                                    "tool_calls": [
                                        {
                                            "index": i,
                                            "id": "c%d" % i,
                                            "type": "function",
                                            "function": {"name": TOOL_NAME},
                                        }
                                    ]
                                },
                            )
                        )
                    )
                    frames.append(
                        sse_frame(
                            chunk_obj(
                                model,
                                {
                                    "tool_calls": [
                                        {
                                            "index": i,
                                            "function": {
                                                "arguments": '{"path":'
                                            },
                                        }
                                    ]
                                },
                            )
                        )
                    )
                    frames.append(
                        sse_frame(
                            chunk_obj(
                                model,
                                {
                                    "tool_calls": [
                                        {
                                            "index": i,
                                            "function": {
                                                "arguments": '"version.txt"}'
                                            },
                                        }
                                    ]
                                },
                            )
                        )
                    )
                frames += c1_tail(model)
            elif model in ("mock/ask2", "mock/deny2"):
                frames = [
                    sse_frame(
                        chunk_obj(
                            model,
                            {
                                "tool_calls": [
                                    tool_case_call(
                                        0, "a0", TOOL_NAME,
                                        '{"path":"round-1.txt"}',
                                    ),
                                    tool_case_call(
                                        1, "a1", "write",
                                        '{"path":"created.txt",'
                                        '"content":"from mock\\n"}',
                                    ),
                                ]
                            },
                        )
                    ),
                    sse_frame(chunk_obj(model, {}, "tool_calls")),
                    sse_frame(usage_obj(model)),
                    b"data: [DONE]\n\n",
                ]
            elif model == "mock/args":
                # The accumulated arguments pass the 64 KiB cap on the second
                # fragment; the first fragment already claimed slot 0.
                frames = [
                    sse_frame(
                        chunk_obj(
                            model,
                            {
                                "tool_calls": [
                                    tool_case_call(
                                        0, "g0", TOOL_NAME,
                                        '{"path":"' + "x" * 40000,
                                    )
                                ]
                            },
                        )
                    ),
                    sse_frame(
                        chunk_obj(
                            model,
                            {
                                "tool_calls": [
                                    {
                                        "index": 0,
                                        "function": {
                                            "arguments": "y" * 30000
                                        },
                                    }
                                ]
                            },
                        )
                    ),
                    sse_frame(chunk_obj(model, {}, "tool_calls")),
                    sse_frame(usage_obj(model)),
                    b"data: [DONE]\n\n",
                ]
            else:  # mock/badindex
                # A valid call first, then a negative index: the stored call
                # is settled, the malformed one is dropped before a slot.
                frames = [
                    sse_frame(
                        chunk_obj(
                            model,
                            {
                                "tool_calls": [
                                    tool_case_call(
                                        0, "i0", TOOL_NAME,
                                        '{"path":"version.txt"}',
                                    )
                                ]
                            },
                        )
                    ),
                    sse_frame(
                        chunk_obj(
                            model,
                            {
                                "tool_calls": [
                                    tool_case_call(
                                        -1, "i1", TOOL_NAME,
                                        '{"path":"version.txt"}',
                                    )
                                ]
                            },
                        )
                    ),
                    sse_frame(chunk_obj(model, {}, "tool_calls")),
                    sse_frame(usage_obj(model)),
                    b"data: [DONE]\n\n",
                ]
            payload = b"".join(frames)
        elif model in TOOL_CONTRACT:
            try:
                req = json.loads(body)
                answered = any(
                    m.get("role") == "tool" for m in req.get("messages") or []
                )
            except (ValueError, TypeError):
                answered = False
            if answered:
                text = ""
                for m in req.get("messages") or []:
                    if m.get("role") == "tool":
                        c = m.get("content")
                        text = c if isinstance(c, str) else json.dumps(c)
                final = (
                    "done with tools"
                    if model in ("mock/tools-think", "mock/tools-think-slow")
                    else "tool said: " + text
                )
                frames = [
                    sse_frame(chunk_obj(model, {"content": final})),
                    sse_frame(chunk_obj(model, {}, "stop")),
                    sse_frame(usage_obj(model)),
                    b"data: [DONE]\n\n",
                ]
            elif model in ("mock/tools-think", "mock/tools-think-slow"):
                frames = [
                    sse_frame(
                        chunk_obj(
                            model, {"reasoning_content": "thinking a little "}
                        )
                    ),
                    sse_frame(
                        chunk_obj(model, {"reasoning_content": "with tools"})
                    ),
                    sse_frame(
                        chunk_obj(
                            model,
                            {
                                "tool_calls": [
                                    {
                                        "index": 0,
                                        "id": TOOL_CALL_ID,
                                        "type": "function",
                                        "function": {
                                            "name": TOOL_NAME,
                                            "arguments": TOOL_OK_ARGS,
                                        },
                                    }
                                ]
                            },
                        )
                    ),
                    sse_frame(chunk_obj(model, {}, "tool_calls")),
                    sse_frame(usage_obj(model)),
                    b"data: [DONE]\n\n",
                ]
            elif model == "mock/tools-multi":
                frames = [
                    sse_frame(
                        chunk_obj(
                            model,
                            {
                                "tool_calls": [
                                    {
                                        "index": 0,
                                        "id": TOOL_CALL_ID,
                                        "type": "function",
                                        "function": {
                                            "name": TOOL_NAME,
                                            "arguments": TOOL_OK_ARGS,
                                        },
                                    },
                                    {
                                        "index": 1,
                                        "id": TOOL_DIR_ID,
                                        "type": "function",
                                        "function": {
                                            "name": TOOL_DIR_NAME,
                                            "arguments": TOOL_DIR_ARGS,
                                        },
                                    },
                                ]
                            },
                        )
                    ),
                    sse_frame(chunk_obj(model, {}, "tool_calls")),
                    sse_frame(usage_obj(model)),
                    b"data: [DONE]\n\n",
                ]
            elif model == "mock/tools-session":
                frames = [
                    sse_frame(
                        chunk_obj(
                            model,
                            {
                                "tool_calls": [
                                    {
                                        "index": 0,
                                        "id": TOOL_CALL_ID,
                                        "type": "function",
                                        "function": {
                                            "name": TOOL_NAME,
                                            "arguments": TOOL_ARGS,
                                        },
                                    },
                                    {
                                        "index": 1,
                                        "id": TOOL_DIR_ID,
                                        "type": "function",
                                        "function": {
                                            "name": TOOL_NAME,
                                            "arguments": TOOL_OTHER_ARGS,
                                        },
                                    },
                                ]
                            },
                        )
                    ),
                    sse_frame(chunk_obj(model, {}, "tool_calls")),
                    sse_frame(usage_obj(model)),
                    b"data: [DONE]\n\n",
                ]
            elif model in ("mock/edit", "mock/edit-long"):
                edit_args = EDIT_ARGS if model == "mock/edit" else EDIT_LONG_ARGS
                frames = [
                    sse_frame(
                        chunk_obj(
                            model,
                            {
                                "tool_calls": [
                                    {
                                        "index": 0,
                                        "id": TOOL_CALL_ID,
                                        "type": "function",
                                        "function": {
                                            "name": "edit",
                                            "arguments": edit_args,
                                        },
                                    }
                                ]
                            },
                        )
                    ),
                    sse_frame(chunk_obj(model, {}, "tool_calls")),
                    sse_frame(usage_obj(model)),
                    b"data: [DONE]\n\n",
                ]
            elif model in (
                "mock/write-create",
                "mock/write-overwrite",
                "mock/write-existing",
                "mock/write-long",
            ):
                write_args = {
                    "mock/write-create": WRITE_CREATE_ARGS,
                    "mock/write-overwrite": WRITE_OVERWRITE_ARGS,
                    "mock/write-existing": WRITE_EXISTING_ARGS,
                    "mock/write-long": WRITE_LONG_ARGS,
                }[model]
                frames = [
                    sse_frame(
                        chunk_obj(
                            model,
                            {
                                "tool_calls": [
                                    {
                                        "index": 0,
                                        "id": TOOL_CALL_ID,
                                        "type": "function",
                                        "function": {
                                            "name": "write",
                                            "arguments": write_args,
                                        },
                                    }
                                ]
                            },
                        )
                    ),
                    sse_frame(chunk_obj(model, {}, "tool_calls")),
                    sse_frame(usage_obj(model)),
                    b"data: [DONE]\n\n",
                ]
            elif model in ("mock/shell", "mock/shell-long", "mock/shell-slow"):
                shell_args = {
                    "mock/shell": SHELL_ARGS,
                    "mock/shell-long": SHELL_LONG_ARGS,
                    "mock/shell-slow": SHELL_SLOW_ARGS,
                }[model]
                frames = [
                    sse_frame(
                        chunk_obj(
                            model,
                            {
                                "tool_calls": [
                                    {
                                        "index": 0,
                                        "id": TOOL_CALL_ID,
                                        "type": "function",
                                        "function": {
                                            "name": "shell",
                                            "arguments": shell_args,
                                        },
                                    }
                                ]
                            },
                        )
                    ),
                    sse_frame(chunk_obj(model, {}, "tool_calls")),
                    sse_frame(usage_obj(model)),
                    b"data: [DONE]\n\n",
                ]
            elif model == "mock/tools":
                frames = [
                    sse_frame(
                        chunk_obj(
                            model,
                            {
                                "tool_calls": [
                                    {
                                        "index": 0,
                                        "id": TOOL_CALL_ID,
                                        "type": "function",
                                        "function": {
                                            "name": TOOL_NAME,
                                            "arguments": TOOL_ARGS,
                                        },
                                    }
                                ]
                            },
                        )
                    ),
                    sse_frame(chunk_obj(model, {}, "tool_calls")),
                    sse_frame(usage_obj(model)),
                    b"data: [DONE]\n\n",
                ]
            else:
                frames = [
                    sse_frame(
                        chunk_obj(
                            model,
                            {
                                "tool_calls": [
                                    {
                                        "index": 0,
                                        "id": TOOL_CALL_ID,
                                        "type": "function",
                                        "function": {
                                            "name": TOOL_NAME,
                                            "arguments": TOOL_ARG_FRAGS[0],
                                        },
                                    }
                                ]
                            },
                        )
                    ),
                    # No index and no id on purpose: only a client that
                    # appends an unattributed fragment to the previous call
                    # folds this in; an index/id-keyed one opens a new slot.
                    sse_frame(
                        chunk_obj(
                            model,
                            {
                                "tool_calls": [
                                    {"function": {"arguments": TOOL_ARG_FRAGS[1]}}
                                ]
                            },
                        )
                    ),
                    sse_frame(
                        chunk_obj(
                            model,
                            {
                                "tool_calls": [
                                    {"function": {"arguments": TOOL_ARG_FRAGS[2]}}
                                ]
                            },
                        )
                    ),
                    sse_frame(chunk_obj(model, {}, "tool_calls")),
                    sse_frame(usage_obj(model)),
                    b"data: [DONE]\n\n",
                ]
            payload = b"".join(frames)
        else:
            payload = b"".join(
                [
                    sse_frame(chunk_obj(model, {"role": "assistant", "content": ""})),
                    sse_frame(chunk_obj(model, {"content": "pong from mock"})),
                    sse_frame(usage_obj(model)),
                    b"data: [DONE]\n\n",
                ]
            )

        try:
            if model in ("mock/edge", "mock/args"):
                # The 210 KB first answer and the 70 KB argument cap case
                # are one big SSE line each; the generic CHUNKS loop below
                # would take tens of seconds at 2 ms a slice.
                self._chunk(payload)
            elif model in (
                "mock/slow",
                "mock/slowerror",
                "mock/tools-think-slow",
            ):
                for frame in frames:
                    self._chunk(frame)
                    time.sleep(0.50)
            else:
                i = 0
                n = 0
                while i < len(payload):
                    size = CHUNKS[n % len(CHUNKS)]
                    self._chunk(payload[i : i + size])
                    i += size
                    n += 1
                    time.sleep(0.002)
            self.wfile.write(b"0\r\n\r\n")
            self.wfile.flush()
        except (BrokenPipeError, ConnectionResetError):
            pass

    def do_POST(self):
        if self.path.rstrip("/") != "/v1/chat/completions":
            self._json(404, {"error": {"message": "not found"}})
            return
        length = int(self.headers.get("Content-Length", "0"))
        raw = self.rfile.read(length)
        try:
            req = json.loads(raw)
        except json.JSONDecodeError:
            self._json(400, {"error": {"message": "bad json"}})
            return
        model = req.get("model", "")
        stream = bool(req.get("stream"))
        with BODIES_LOCK:
            BODIES.append(
                {
                    "model": model,
                    "stream": stream,
                    "body": raw.decode("utf-8", "replace"),
                }
            )
        if os.environ.get("MOCK_TRACE"):
            print(
                "POST model=%s stream=%s bytes=%d" % (model, stream, len(raw)),
                flush=True,
            )

        if not stream and is_title_request(req):
            with TITLE_LOCK:
                TITLE_HITS["count"] += 1
            # PAIG's opencode free route forces stream:true; answer with SSE
            # even though the request body asks for false.
            self._stream_simple(model, "mock chat title")
            return

        if model in TOOL_CONTRACT:
            err = tool_result_error(req, model)
            if err:
                self._json(
                    400,
                    {"error": {"message": "mock %s: %s" % (model, err)}},
                )
                return

        if model in ("mock/flaky", "mock/flaky-tmux"):
            with FLAKY_LOCK:
                attempt = FLAKY.get(model, 0) + 1
                FLAKY[model] = attempt
            if attempt == 1:
                self._json(
                    429,
                    {
                        "type": "error",
                        "error": {
                            "type": "MockFlaky",
                            "message": "mock flaky failure",
                        },
                    },
                )
                return
            if stream:
                self._stream_simple(model, "recovered after retry")
                return
            self._json(
                200,
                {
                    "id": "chatcmpl-mock",
                    "object": "chat.completion",
                    "created": int(time.time()),
                    "model": model,
                    "choices": [
                        {
                            "index": 0,
                            "message": {
                                "role": "assistant",
                                "content": "recovered after retry",
                            },
                            "finish_reason": "stop",
                        }
                    ],
                    "usage": {
                        "prompt_tokens": 12,
                        "completion_tokens": 3,
                    },
                },
            )
            return

        if model == "mock/huge":
            msgs = req.get("messages", [])
            trimmed = any(
                m.get("role") == "system"
                and "Earlier turns" in m.get("content", "")
                for m in msgs
            )
            second = any(
                m.get("role") == "user" and m.get("content") == "second"
                for m in msgs
            )
            blob = any(
                m.get("role") == "assistant"
                and len(m.get("content", "")) > 1000
                for m in msgs
            )
            content = (
                "trimmed ok" if trimmed and second and not blob else "x" * 260000
            )
            if stream:
                self._stream_simple(model, content)
                return
            self._json(
                200,
                {
                    "id": "chatcmpl-mock",
                    "object": "chat.completion",
                    "model": model,
                    "choices": [
                        {
                            "index": 0,
                            "message": {
                                "role": "assistant",
                                "content": content,
                            },
                            "finish_reason": "stop",
                        }
                    ],
                    "usage": {
                        "prompt_tokens": 42,
                        "completion_tokens": 7,
                    },
                },
            )
            return

        if model == "mock/effort":
            effort = req.get("reasoning_effort") or "none"
            self._json(
                200,
                {
                    "id": "chatcmpl-mock",
                    "object": "chat.completion",
                    "created": int(time.time()),
                    "model": model,
                    "choices": [
                        {
                            "index": 0,
                            "message": {
                                "role": "assistant",
                                "content": "effort=%s" % effort,
                            },
                            "finish_reason": "stop",
                        }
                    ],
                    "usage": usage_dict(model, 12, 3),
                },
            )
            return
        if model == "mock/error":
            self._json(
                429,
                {
                    "type": "error",
                    "error": {
                        "type": "MockLimit",
                        "message": "mock says no",
                    },
                },
            )
            return
        if model == "mock/error200":
            self._json(
                200,
                {
                    "type": "error",
                    "error": {"type": "MockError", "message": "mock says no"},
                },
            )
            return
        if stream and model not in ("mock/json200", "mock/json200cache"):
            self._stream(model, raw)
            return
        self._json(
            200,
            {
                "id": "chatcmpl-mock",
                "object": "chat.completion",
                "created": int(time.time()),
                "model": model,
                "choices": [
                    {
                        "index": 0,
                        "message": {
                            "role": "assistant",
                            "content": "pong from mock",
                        },
                        "finish_reason": "stop",
                    }
                ],
                "usage": usage_dict(model, 12, 3),
            },
        )


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--port", type=int, default=0)
    ap.add_argument("--port-file")
    args = ap.parse_args()
    server = ThreadingHTTPServer(("127.0.0.1", args.port), Handler)
    server.daemon_threads = True
    port = server.server_address[1]
    if args.port_file:
        tmp = args.port_file + ".tmp"
        with open(tmp, "w") as f:
            f.write(str(port))
        os.replace(tmp, args.port_file)
    print(f"mock listening on {port}", flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
