#!/usr/bin/env python3
"""Drive the ncurses UI through a pty against the mock gateway."""
import fcntl
import json
import os
import pty
import re
import select
import shutil
import signal
import struct
import sys
import tempfile
import termios
import time
import urllib.request

URL = sys.argv[1]
BIN = os.path.abspath(os.environ.get("MEONG_BIN", "./build/meong"))
ENV = os.environ.copy()
ENV.setdefault("TERM", "xterm-256color")
ENV.setdefault("LANG", "C.UTF-8")
ENV.setdefault("LC_ALL", "C.UTF-8")

ANSI = re.compile(
    rb"\x1b(?:\[[0-9;?]*[ -/]*[@-~]|\][^\x07]*(?:\x07|\x1b\\)|[()][A-Za-z0-9]|[=>])"
)
CTRL = re.compile(rb"[\x00-\x08\x0b\x0c\x0e-\x1f]")


def clean(data: bytes) -> bytes:
    return CTRL.sub(b"", ANSI.sub(b"", data))


class Session:
    def __init__(self, args, env_overrides=None, cwd=None):
        self.buf = b""
        self.status = None
        env = dict(ENV)
        if env_overrides:
            env.update(env_overrides)
        pid, fd = pty.fork()
        if pid == 0:
            if cwd:
                os.chdir(cwd)
            fcntl.ioctl(
                0, termios.TIOCSWINSZ, struct.pack("HHHH", 40, 110, 0, 0)
            )
            os.execvpe(BIN, [BIN] + args, env)
        self.pid = pid
        self.fd = fd

    def read(self, timeout=0.1):
        try:
            ready, _, _ = select.select([self.fd], [], [], timeout)
        except InterruptedError:
            return
        if not ready:
            return
        try:
            data = os.read(self.fd, 65536)
        except OSError:
            return
        if data:
            self.buf += data
            if len(self.buf) > 3_000_000:
                self.buf = self.buf[-1_500_000:]

    def wait_for(self, needle, timeout=10.0):
        if isinstance(needle, str):
            needle = needle.encode()
        deadline = time.time() + timeout
        while time.time() < deadline:
            if needle in clean(self.buf):
                return True
            self.read(0.05)
        return False

    def mark(self):
        return len(self.buf)

    def wait_since(self, mark, needle, timeout=8.0):
        if isinstance(needle, str):
            needle = needle.encode()
        deadline = time.time() + timeout
        while time.time() < deadline:
            if needle in clean(self.buf[mark:]):
                return True
            self.read(0.05)
        return False

    def wait_picker_highlight(self, timeout=5.0):
        pattern = re.compile(rb"\x1b\[[0-9;]*7m")
        deadline = time.time() + timeout
        while time.time() < deadline:
            idx = self.buf.rfind(b"choose a model")
            if idx >= 0 and pattern.search(self.buf[idx:]):
                return True
            self.read(0.05)
        return False

    def send(self, data):
        os.write(self.fd, data)

    def wait_exit(self, timeout=6.0):
        deadline = time.time() + timeout
        while time.time() < deadline:
            pid, status = os.waitpid(self.pid, os.WNOHANG)
            if pid == self.pid:
                self.status = status
                return True
            self.read(0.05)
        return False

    def close(self):
        if self.status is None:
            try:
                os.kill(self.pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
            try:
                os.waitpid(self.pid, 0)
            except ChildProcessError:
                pass
        try:
            os.close(self.fd)
        except OSError:
            pass

    def dump(self):
        text = clean(self.buf).decode("utf-8", "replace")
        return text[-8000:]


def fail(msg, *sessions):
    print(f"FAIL: {msg}", file=sys.stderr)
    for i, s in enumerate(sessions):
        print(f"--- session {i} tail ---", file=sys.stderr)
        print(s.dump(), file=sys.stderr)
    raise SystemExit(1)


def plain_session(model, needle, label, done_marker=None, close_error=False,
                  extra=()):
    s = Session(["--url", URL, "--model", model, "--no-mouse", *extra])
    try:
        if not s.wait_for("ask anything"):
            fail(f"{label}: chat screen never appeared", s)
        s.send(b"hi\r")
        if not s.wait_for(needle, 10):
            fail(f"{label}: expected text never rendered", s)
        if done_marker and not s.wait_for(done_marker, 8):
            fail(f"{label}: stream never finished", s)
        if close_error:
            s.send(b"\x1b")
            time.sleep(0.2)
        s.send(b"/quit\r")
        if not s.wait_exit(6):
            fail(f"{label}: TUI did not exit", s)
        if s.status != 0:
            fail(f"{label}: exit status {s.status >> 8}", s)
        print(f"ok - tui {label}")
    finally:
        s.close()


SETTLE_CANCEL = "[interrupted by user]"
SETTLE_REQUEST = "[request failed before tool execution; safe to retry]"
SETTLE_ROUND_CAP = "[not run: tool round limit reached]"
SETTLE_CALL_CAP = "[not run: too many tool calls in one response (limit 8)]"
SETTLE_ARGS_CAP = "[not run: tool call arguments exceeded the 64 KiB limit]"
SETTLE_INDEX = "[not run: tool call index is out of range]"


def chat_bodies(model):
    """Every streamed chat body the mock recorded for one model."""
    try:
        with urllib.request.urlopen(URL.rstrip("/") + "/bodies", timeout=3) as r:
            data = json.loads(r.read().decode())
    except OSError as exc:
        fail(f"mock body log unreachable: {exc}")
    out = []
    for rec in data.get("bodies") or []:
        if rec.get("model") != model or not rec.get("stream"):
            continue
        try:
            out.append(json.loads(rec["body"]))
        except ValueError:
            fail("mock recorded an unparsable chat body")
    return out


def tool_texts(req):
    return [
        m.get("content")
        for m in req.get("messages") or []
        if m.get("role") == "tool"
    ]


def tool_ids(req):
    return [
        c.get("id")
        for m in req.get("messages") or []
        if m.get("role") == "assistant"
        for c in m.get("tool_calls") or []
    ]


def count_text(s, needle):
    time.sleep(0.3)
    for _ in range(8):
        s.read(0.05)
    return clean(s.buf).count(needle.encode())


def pane_text(s):
    time.sleep(0.3)
    for _ in range(8):
        s.read(0.05)
    return clean(s.buf).decode("utf-8", "replace")


def tool_workdir(label, names=None):
    if names is None:
        names = ["round-%d.txt" % i for i in range(1, 9)]
    cwd = tempfile.mkdtemp(prefix="meong-%s-" % label)
    for name in names:
        with open(os.path.join(cwd, name), "w") as f:
            f.write("one\ntwo\n")
    return cwd


def wait_posts(model, want, timeout=15.0):
    deadline = time.time() + timeout
    while time.time() < deadline:
        posts = chat_bodies(model)
        if len(posts) >= want:
            return posts
        time.sleep(0.1)
    fail("%s: chat posts never reached %d" % (model, want))


def stable_posts(s, model, want, label, delay=1.0):
    time.sleep(delay)
    posts = chat_bodies(model)
    if len(posts) != want:
        fail(f"{label}: chat posts {len(posts)}, want {want}", s)
    return posts


def users_of(req):
    return [
        m.get("content")
        for m in req.get("messages") or []
        if m.get("role") == "user"
    ]


def quit_ok(s, label):
    s.send(b"/quit\r")
    if not s.wait_exit(6):
        fail(f"{label}: TUI did not exit")
    if s.status != 0:
        fail(f"{label}: exit status {s.status >> 8}")


def case_failcall():
    s = Session(["--url", URL, "--model", "mock/failcall", "--no-mouse"])
    try:
        if not s.wait_for("ask anything"):
            fail("failcall: chat screen never appeared", s)
        s.send(b"go\r")
        if not s.wait_for("mock failure after calls", 10):
            fail("failcall: the request failure never surfaced", s)
        s.send(b"\x1b")
        if not s.wait_for(SETTLE_REQUEST, 5):
            fail("failcall: the retry text never rendered", s)
        s.send(b"second\r")
        if not s.wait_for("fail done", 10):
            fail("failcall: the follow-up never answered", s)
        posts = chat_bodies("mock/failcall")
        if len(posts) != 2:
            fail(f"failcall: chat posts {len(posts)}, want 2", s)
        texts = tool_texts(posts[1])
        if texts != [SETTLE_REQUEST, SETTLE_REQUEST]:
            fail(f"failcall: wire tool results {texts!r}", s)
        if "interrupted by user" in json.dumps(posts[1]):
            fail("failcall: the wire still says interrupted by user", s)
        quit_ok(s, "failcall")
        print("ok - tui request failure settles with the retry text")
    finally:
        s.close()


def run_ninecalls(model, label):
    cwd = tool_workdir(label, ["version.txt"])
    s = Session(
        ["--url", URL, "--model", model, "--no-mouse"], cwd=cwd
    )
    try:
        if not s.wait_for("ask anything"):
            fail(f"{label}: chat screen never appeared", s)
        s.send(b"go\r")
        if not s.wait_for("2 over the limit were dropped", 15):
            fail(f"{label}: the dropped-count note never appeared", s)
        pane = pane_text(s)
        if "request failed" in pane:
            fail(f"{label}: the response was aborted by an overlay", s)
        if "tool call arguments are too large" in pane:
            fail(f"{label}: the overflow was mislabeled as an args cap", s)
        if "6 over the limit" in pane:
            fail(f"{label}: a fragmented call was counted more than once", s)
        if count_text(s, SETTLE_CALL_CAP) < 8:
            fail(f"{label}: fewer than 8 call-cap rows", s)
        posts = stable_posts(s, model, 1, label)
        # TODO(fix): posts[0] is the first request and can never carry tool
        # results; this assertion is vacuous. Check posts[1] instead.
        if len(tool_texts(posts[0])) != 0:
            fail(f"{label}: the aborted batch already carried results", s)
        s.send(b"second\r")
        if not s.wait_for("nine done", 10):
            fail(f"{label}: the follow-up never answered", s)
        posts = stable_posts(s, model, 2, label, delay=0.3)
        texts = tool_texts(posts[1])
        if len(texts) != 8 or any(t != SETTLE_CALL_CAP for t in texts):
            fail(f"{label}: wire tool results {texts!r}", s)
        if tool_ids(posts[1]) != ["c%d" % i for i in range(8)]:
            fail(f"{label}: wire call ids {tool_ids(posts[1])!r}", s)
        quit_ok(s, label)
        print(f"ok - tui {label} refuses the batch with the call-cap text")
    finally:
        s.close()
        shutil.rmtree(cwd, ignore_errors=True)


def case_ninecalls():
    run_ninecalls("mock/ninecalls", "ninecalls")


def case_ninecallsfrag():
    run_ninecalls("mock/ninecallsfrag", "ninecallsfrag")


# TODO(fix): no row covers an all-over-cap response (only index 8) or a
# multi-call ROUND_CAP response; both would have caught the bookkeeping gaps.


def case_ask2():
    cwd = tempfile.mkdtemp(prefix="meong-ask2-")
    with open(os.path.join(cwd, "round-1.txt"), "w") as f:
        f.write("one\ntwo\n")
    s = Session(
        ["--url", URL, "--model", "mock/ask2", "--no-mouse"], cwd=cwd
    )
    try:
        if not s.wait_for("ask anything"):
            fail("ask2: chat screen never appeared", s)
        s.send(b"go\r")
        if not s.wait_for("[ Reject ]", 10):
            fail("ask2: the permission card never appeared", s)
        if os.path.exists(os.path.join(cwd, "created.txt")):
            fail("ask2: created.txt exists before approval", s)
        s.send(b"\x03")
        if not s.wait_for("tool chain cancelled", 5):
            fail("ask2: ctrl-c did not cancel the chain", s)
        if not s.wait_for("✓ read_file  round-1.txt", 5):
            fail("ask2: the completed read row was lost", s)
        if not s.wait_for(SETTLE_CANCEL, 5):
            fail("ask2: the pending call was not settled", s)
        if os.path.exists(os.path.join(cwd, "created.txt")):
            fail("ask2: created.txt exists after cancel", s)
        s.send(b"second\r")
        if not s.wait_for("ask done", 10):
            fail("ask2: the follow-up never answered", s)
        posts = chat_bodies("mock/ask2")
        if len(posts) != 2:
            fail(f"ask2: chat posts {len(posts)}, want 2", s)
        texts = tool_texts(posts[1])
        if len(texts) != 2:
            fail(f"ask2: wire tool results {texts!r}", s)
        if not texts[0].startswith("[file: round-1.txt"):
            fail(f"ask2: the read result changed: {texts[0]!r}", s)
        if texts[1] != SETTLE_CANCEL:
            fail(f"ask2: the pending result is {texts[1]!r}", s)
        quit_ok(s, "ask2")
        print("ok - tui cancel keeps a completed result and settles the pending call")
    finally:
        s.close()
        shutil.rmtree(cwd, ignore_errors=True)


def case_deny2():
    cwd = tempfile.mkdtemp(prefix="meong-deny2-")
    with open(os.path.join(cwd, "round-1.txt"), "w") as f:
        f.write("one\ntwo\n")
    s = Session(
        ["--url", URL, "--model", "mock/deny2", "--no-mouse"], cwd=cwd
    )
    try:
        if not s.wait_for("ask anything"):
            fail("deny2: chat screen never appeared", s)
        s.send(b"go\r")
        if not s.wait_for("[ Reject ]", 10):
            fail("deny2: the permission card never appeared", s)
        s.send(b"n")
        if not s.wait_for("deny done", 10):
            fail("deny2: the denied chain never reached the model", s)
        if not s.wait_for("permission denied", 5):
            fail("deny2: the denied row never rendered", s)
        if os.path.exists(os.path.join(cwd, "created.txt")):
            fail("deny2: created.txt exists after deny", s)
        posts = chat_bodies("mock/deny2")
        if len(posts) != 2:
            fail(f"deny2: chat posts {len(posts)}, want 2", s)
        texts = tool_texts(posts[1])
        if len(texts) != 2:
            fail(f"deny2: wire tool results {texts!r}", s)
        if not texts[0].startswith("[file: round-1.txt"):
            fail(f"deny2: the read result changed: {texts[0]!r}", s)
        if texts[1] != "ERROR: permission denied":
            fail(f"deny2: the denied result is {texts[1]!r}", s)
        quit_ok(s, "deny2")
        print("ok - tui a denied call stays a normal error result")
    finally:
        s.close()
        shutil.rmtree(cwd, ignore_errors=True)


def case_args():
    s = Session(["--url", URL, "--model", "mock/args", "--no-mouse"])
    try:
        if not s.wait_for("ask anything"):
            fail("args: chat screen never appeared", s)
        s.send(b"go\r")
        if not s.wait_for("tool call arguments are too large", 10):
            fail("args: the args-cap overlay never appeared", s)
        s.send(b"\x1b")
        s.send(b"second\r")
        if not s.wait_for("args done", 10):
            fail("args: the follow-up never answered", s)
        posts = chat_bodies("mock/args")
        if len(posts) != 2:
            fail(f"args: chat posts {len(posts)}, want 2", s)
        texts = tool_texts(posts[1])
        if texts != [SETTLE_ARGS_CAP]:
            fail(f"args: wire tool results {texts!r}", s)
        quit_ok(s, "args")
        print("ok - tui an arguments-cap failure settles with the args text")
    finally:
        s.close()


def case_badindex():
    s = Session(["--url", URL, "--model", "mock/badindex", "--no-mouse"])
    try:
        if not s.wait_for("ask anything"):
            fail("badindex: chat screen never appeared", s)
        s.send(b"go\r")
        if not s.wait_for("tool call index is out of range", 10):
            fail("badindex: the index overlay never appeared", s)
        s.send(b"\x1b")
        if not s.wait_for(SETTLE_INDEX, 5):
            fail("badindex: the index settlement never rendered", s)
        s.send(b"second\r")
        if not s.wait_for("badindex done", 10):
            fail("badindex: the follow-up never answered", s)
        posts = chat_bodies("mock/badindex")
        if len(posts) != 2:
            fail(f"badindex: chat posts {len(posts)}, want 2", s)
        texts = tool_texts(posts[1])
        if texts != [SETTLE_INDEX]:
            fail(f"badindex: wire tool results {texts!r}", s)
        quit_ok(s, "badindex")
        print("ok - tui a negative index settles with the index text")
    finally:
        s.close()


def case_tools8sum():
    cwd = tool_workdir("tools8sum")
    s = Session(
        ["--url", URL, "--model", "mock/tools8sum", "--no-mouse"], cwd=cwd
    )
    try:
        if not s.wait_for("ask anything"):
            fail("tools8sum: chat screen never appeared", s)
        s.send(b"go\r")
        if not s.wait_for("cap summary", 20):
            fail("tools8sum: the final answer never appeared", s)
        posts = stable_posts(s, "mock/tools8sum", 9, "tools8sum")
        final = posts[8]
        if users_of(final) != ["go"]:
            fail(f"tools8sum: final users {users_of(final)!r}", s)
        texts = tool_texts(final)
        if len(texts) != 8:
            fail(f"tools8sum: final has {len(texts)} results", s)
        for i, text in enumerate(texts):
            if not text.startswith("[file: round-%d.txt" % (i + 1)):
                fail(f"tools8sum: result {i} is {text[:40]!r}", s)
        if tool_ids(final) != ["r%d" % i for i in range(1, 9)]:
            fail(f"tools8sum: final ids {tool_ids(final)!r}", s)
        if "final calls were not executed" in pane_text(s):
            fail("tools8sum: a round-cap refusal was printed", s)
        s.send(b"second\r")
        if not s.wait_for("second done", 10):
            fail("tools8sum: the follow-up never answered", s)
        stable_posts(s, "mock/tools8sum", 10, "tools8sum", delay=0.3)
        quit_ok(s, "tools8sum")
        print("ok - tui the eighth batch gets one final answer")
    finally:
        s.close()
        shutil.rmtree(cwd, ignore_errors=True)


def case_tools8cap():
    cwd = tool_workdir("tools8cap")
    s = Session(
        ["--url", URL, "--model", "mock/tools8cap", "--no-mouse"], cwd=cwd
    )
    try:
        if not s.wait_for("ask anything"):
            fail("tools8cap: chat screen never appeared", s)
        s.send(b"go\r")
        if not s.wait_for("final calls were not executed", 20):
            fail("tools8cap: the refusal note never appeared", s)
        posts = stable_posts(s, "mock/tools8cap", 9, "tools8cap")
        final = posts[8]
        if users_of(final) != ["go"]:
            fail(f"tools8cap: final users {users_of(final)!r}", s)
        if len(tool_texts(final)) != 8:
            fail("tools8cap: the final request lost round results", s)
        if SETTLE_ROUND_CAP not in pane_text(s):
            fail("tools8cap: the refusal row never rendered", s)
        s.send(b"second\r")
        if not s.wait_for("cap done", 10):
            fail("tools8cap: the follow-up never answered", s)
        posts = stable_posts(s, "mock/tools8cap", 10, "tools8cap", delay=0.3)
        last = posts[9]
        texts = tool_texts(last)
        if len(texts) != 9 or texts[8] != SETTLE_ROUND_CAP:
            fail(f"tools8cap: wire results {texts[7:]!r}", s)
        if not texts[7].startswith("[file: round-8.txt"):
            fail(f"tools8cap: round-8 result changed: {texts[7][:40]!r}", s)
        if tool_ids(last) != ["r%d" % i for i in range(1, 10)]:
            fail(f"tools8cap: wire call ids {tool_ids(last)!r}", s)
        quit_ok(s, "tools8cap")
        print("ok - tui the final response is refused by the round cap")
    finally:
        s.close()
        shutil.rmtree(cwd, ignore_errors=True)


def case_capwrite():
    cwd = tool_workdir("capwrite")
    s = Session(
        ["--url", URL, "--model", "mock/capwrite", "--no-mouse"], cwd=cwd
    )
    try:
        if not s.wait_for("ask anything"):
            fail("capwrite: chat screen never appeared", s)
        s.send(b"go\r")
        if not s.wait_for("final calls were not executed", 20):
            fail("capwrite: the refusal note never appeared", s)
        posts = stable_posts(s, "mock/capwrite", 9, "capwrite")
        if os.path.exists(os.path.join(cwd, "created.txt")):
            fail("capwrite: the refused write executed", s)
        if "[ Reject ]" in pane_text(s):
            fail("capwrite: a permission card opened for a refused call", s)
        s.send(b"second\r")
        if not s.wait_for("capwrite done", 10):
            fail("capwrite: the follow-up never answered", s)
        posts = stable_posts(s, "mock/capwrite", 10, "capwrite", delay=0.3)
        texts = tool_texts(posts[9])
        if len(texts) != 9 or texts[8] != SETTLE_ROUND_CAP:
            fail(f"capwrite: wire results {texts[8:]!r}", s)
        if os.path.exists(os.path.join(cwd, "created.txt")):
            fail("capwrite: created.txt exists after the turn", s)
        quit_ok(s, "capwrite")
        print("ok - tui a final write call is refused and never runs")
    finally:
        s.close()
        shutil.rmtree(cwd, ignore_errors=True)


def case_retrycap():
    cwd = tool_workdir("retrycap")
    s = Session(
        ["--url", URL, "--model", "mock/retrycap", "--no-mouse"], cwd=cwd
    )
    try:
        if not s.wait_for("ask anything"):
            fail("retrycap: chat screen never appeared", s)
        s.send(b"go\r")
        if not s.wait_for("final calls were not executed", 20):
            fail("retrycap: the first refusal note never appeared", s)
        stable_posts(s, "mock/retrycap", 9, "retrycap")
        mark = s.mark()
        s.send(b"/retry\r")
        if not s.wait_since(mark, "final calls were not executed", 25):
            fail("retrycap: the retried turn never reached the cap", s)
        posts = wait_posts("mock/retrycap", 18)
        posts = stable_posts(s, "mock/retrycap", 18, "retrycap")
        if users_of(posts[9]) != ["go"]:
            fail(f"retrycap: the retry users {users_of(posts[9])!r}", s)
        if tool_texts(posts[9]):
            fail("retrycap: /retry kept the old tool history", s)
        s.send(b"second\r")
        if not s.wait_for("retry done", 10):
            fail("retrycap: the follow-up never answered", s)
        posts = stable_posts(s, "mock/retrycap", 19, "retrycap", delay=0.3)
        texts = tool_texts(posts[18])
        if len(texts) != 9 or texts[8] != SETTLE_ROUND_CAP:
            fail(f"retrycap: wire results {texts[8:]!r}", s)
        quit_ok(s, "retrycap")
        print("ok - tui /retry resets the round cap and reruns the turn")
    finally:
        s.close()
        shutil.rmtree(cwd, ignore_errors=True)


def case_ask8():
    cwd = tool_workdir("ask8")
    s = Session(["--url", URL, "--model", "mock/ask8", "--no-mouse"], cwd=cwd)
    try:
        if not s.wait_for("ask anything"):
            fail("ask8: chat screen never appeared", s)
        s.send(b"go\r")
        if not s.wait_for("[ Reject ]", 20):
            fail("ask8: the round-8 permission card never appeared", s)
        if os.path.exists(os.path.join(cwd, "created.txt")):
            fail("ask8: created.txt exists before approval", s)
        s.send(b"\x03")
        if not s.wait_for("tool chain cancelled", 5):
            fail("ask8: ctrl-c did not cancel the chain", s)
        if SETTLE_CANCEL not in pane_text(s):
            fail("ask8: the pending call was not settled", s)
        posts = stable_posts(s, "mock/ask8", 8, "ask8")
        if "final calls were not executed" in pane_text(s):
            fail("ask8: a final request started after the cancel", s)
        if os.path.exists(os.path.join(cwd, "created.txt")):
            fail("ask8: created.txt exists after cancel", s)
        s.send(b"second\r")
        if not s.wait_for("ask8 done", 10):
            fail("ask8: the follow-up never answered", s)
        posts = stable_posts(s, "mock/ask8", 9, "ask8", delay=0.3)
        texts = tool_texts(posts[8])
        if len(texts) != 9:
            fail(f"ask8: wire tool results {texts!r}", s)
        for i in range(7):
            if not texts[i].startswith("[file: round-%d.txt" % (i + 1)):
                fail(f"ask8: round-{i + 1} result changed: {texts[i]!r}", s)
        if not texts[7].startswith("[file: round-8.txt"):
            fail(f"ask8: round-8 read result {texts[7]!r}", s)
        if texts[8] != SETTLE_CANCEL:
            fail(f"ask8: the pending result is {texts[8]!r}", s)
        if tool_ids(posts[8]) != ["r%d" % i for i in range(1, 8)] + [
            "a0",
            "a1",
        ]:
            fail(f"ask8: wire call ids {tool_ids(posts[8])!r}", s)
        quit_ok(s, "ask8")
        print("ok - tui a round-8 cancel keeps results and skips the final request")
    finally:
        s.close()
        shutil.rmtree(cwd, ignore_errors=True)


TOOL_CASE_FUNCS = {
    "failcall": case_failcall,
    "ninecalls": case_ninecalls,
    "ninecallsfrag": case_ninecallsfrag,
    "ask2": case_ask2,
    "deny2": case_deny2,
    "args": case_args,
    "badindex": case_badindex,
    "tools8sum": case_tools8sum,
    "tools8cap": case_tools8cap,
    "capwrite": case_capwrite,
    "retrycap": case_retrycap,
    "ask8": case_ask8,
}


def main():
    if len(sys.argv) >= 4 and sys.argv[2] == "--case":
        name = sys.argv[3]
        fn = TOOL_CASE_FUNCS.get(name)
        if fn is None:
            print(f"unknown tui case {name!r}", file=sys.stderr)
            raise SystemExit(2)
        fn()
        return

    s = Session(["--url", URL, "--model", "mock/split", "--no-mouse"])
    try:
        if not s.wait_for("ask anything"):
            fail("the chat screen never appeared", s)
        s.send(b"hello\r")
        if not s.wait_for("ctx <1%", 12):
            fail("stream never finished", s)
        s.send(b"\x0f")
        if not s.wait_for("thinking a little", 5):
            fail("ctrl-o did not unfold reasoning without a mouse", s)
        s.send(b"/help\r")
        if not s.wait_for("commands", 5):
            fail("help overlay did not open", s)
        s.send(b"x")
        time.sleep(0.3)
        s.send(b"\t")
        if not s.wait_for("choose a model", 5):
            fail("model picker did not open", s)
        s.send(b"plain")
        time.sleep(0.3)
        s.send(b"\r")
        if not s.wait_for("model mock/plain", 5):
            fail("model selection did not apply", s)
        if not s.wait_for("choose thinking effort", 5):
            fail("effort picker did not follow the model picker", s)
        s.send(b"\r")
        if not s.wait_for("thinking effort default", 5):
            fail("effort picker did not apply default", s)
        s.send(b"/quit\r")
        if not s.wait_exit(6):
            fail("TUI did not exit on /quit", s)
        if s.status != 0:
            fail(f"TUI exit status {s.status >> 8}", s)
        print("ok - tui stream, help, picker, quit")
    finally:
        s.close()

    s = Session(["--url", URL, "--model", "mock/slow", "--no-mouse"])
    try:
        if not s.wait_for("ask anything"):
            fail("slow chat screen never appeared", s)
        s.send(b"go\r")
        if not s.wait_for("slow", 8):
            fail("slow stream never produced a token", s)
        s.send(b"\x03")
        if not s.wait_for("stopped", 5):
            fail("ctrl-c did not cancel the generation", s)
        s.send(b"/quit\r")
        if not s.wait_exit(6):
            fail("TUI did not exit after cancel", s)
        if s.status != 0:
            fail(f"TUI exit status after cancel {s.status >> 8}", s)
        print("ok - tui ctrl-c cancel")
    finally:
        s.close()

    s = Session(["--url", URL, "--model", "mock/plain", "--no-mouse"])
    try:
        if not s.wait_for("ask anything"):
            fail("help key chat screen never appeared", s)
        s.send(b"?")
        if not s.wait_for("commands", 5):
            fail("? did not open the help panel", s)
        s.send(b"x")
        time.sleep(0.2)
        s.send(b"hi?\r")
        if not s.wait_for("◑ hi?", 5):
            fail("? was not typed into a non-empty composer", s)
        if not s.wait_for("pong from mock", 10):
            fail("help key reply did not finish", s)
        s.send(b"/quit\r")
        if not s.wait_exit(6):
            fail("help key TUI did not exit", s)
        if s.status != 0:
            fail(f"help key TUI exit status {s.status >> 8}", s)
        print("ok - tui ? opens help only on an empty composer")
    finally:
        s.close()

    s = Session(["--url", URL, "--model", "mock/slow", "--no-mouse"])
    try:
        if not s.wait_for("ask anything"):
            fail("queue chat screen never appeared", s)
        s.send(b"first\r")
        if not s.wait_for(" ch", 8):
            fail("queue: slow stream never started", s)
        s.send(b"second\r")
        if not s.wait_for("queue ↓", 5):
            fail("queue: queued prompt is not shown", s)
        if not s.wait_for("◑ second", 12):
            fail("queue: queued prompt was not sent", s)
        s.send(b"/quit\r")
        if not s.wait_exit(8):
            fail("queue TUI did not exit", s)
        if s.status != 0:
            fail(f"queue TUI exit status {s.status >> 8}", s)
        print("ok - tui queue while streaming")
    finally:
        s.close()

    s = Session(["--url", URL, "--model", "mock/slow", "--no-mouse"])
    try:
        if not s.wait_for("ask anything"):
            fail("cancel queue chat screen never appeared", s)
        s.send(b"go\r")
        if not s.wait_for(" ch", 8):
            fail("cancel queue: slow stream never started", s)
        s.send(b"second\r")
        if not s.wait_for("queue ↓", 5):
            fail("cancel queue: queued prompt is not shown", s)
        s.send(b"\x03")
        if not s.wait_for("stopped", 5):
            fail("cancel queue: ctrl-c did not cancel", s)
        if not s.wait_for("queue ↓", 3):
            fail("cancel queue: queue vanished after cancel", s)
        s.send(b"\r")
        if not s.wait_for("◑ second", 12):
            fail("cancel queue: enter did not send the queued prompt", s)
        s.send(b"/quit\r")
        if not s.wait_exit(8):
            fail("cancel queue TUI did not exit", s)
        if s.status != 0:
            fail(f"cancel queue TUI exit status {s.status >> 8}", s)
        print("ok - tui ctrl-c keeps the queue for the next enter")
    finally:
        s.close()

    s = Session(["--url", URL, "--model", "mock/slowerror", "--no-mouse"])
    try:
        if not s.wait_for("ask anything"):
            fail("failing queue chat screen never appeared", s)
        s.send(b"first\r")
        if not s.wait_for(" ch", 8):
            fail("failing queue: stream never started", s)
        s.send(b"second\r")
        if not s.wait_for("queue ↓", 5):
            fail("failing queue: queued prompt is not shown", s)
        if not s.wait_for("mock queue failure", 12):
            fail("failing queue: the error never arrived", s)
        time.sleep(0.3)
        for _ in range(10):
            s.read(0.05)
        tail = clean(s.buf)
        tail = tail[tail.rfind(b"mock queue failure"):]
        if re.search(rb"\d+ ch", tail):
            fail("failing queue: failed reply drained the queue", s)
        s.send(b"\x1b")
        time.sleep(0.2)
        s.send(b"\x03")
        if not s.wait_exit(6):
            fail("failing queue TUI did not exit", s)
        if s.status != 0:
            fail(f"failing queue TUI exit status {s.status >> 8}", s)
        print("ok - tui failed reply keeps the queue")
    finally:
        s.close()

    s = Session(["--url", URL, "--model", "mock/flaky", "--no-mouse"])
    try:
        if not s.wait_for("ask anything"):
            fail("error window chat screen never appeared", s)
        s.send(b"try me\r")
        if not s.wait_for("request failed", 10):
            fail("failed request did not open the error window", s)
        if not s.wait_for("mock flaky failure", 5):
            fail("error window lost the request error", s)
        if not s.wait_for("retry", 5) or not s.wait_for("close", 5):
            fail("error window lost a choice", s)
        s.send(b"r")
        if not s.wait_for("recovered after retry", 10):
            fail("retry did not replay the failed request", s)
        s.send(b"/quit\r")
        if not s.wait_exit(6):
            fail("retry TUI did not exit", s)
        if s.status != 0:
            fail(f"retry TUI exit status {s.status >> 8}", s)
        print("ok - tui error window retry replays the request")
    finally:
        s.close()

    s = Session(["--url", URL, "--model", "mock/error200", "--no-mouse"])
    try:
        if not s.wait_for("ask anything"):
            fail("error close chat screen never appeared", s)
        s.send(b"hi\r")
        if not s.wait_for("request failed", 10):
            fail("error close: the request did not fail", s)
        s.send(b"\x1b")
        time.sleep(0.2)
        s.send(b"/quit\r")
        if not s.wait_exit(6):
            fail("escape did not close the error window", s)
        if s.status != 0:
            fail(f"error close TUI exit status {s.status >> 8}", s)
        print("ok - tui error window closes with escape")
    finally:
        s.close()

    plain_session("mock/error200", "mock says no", "200 json error",
                  close_error=True)
    plain_session("mock/json200", "pong from mock", "raw json fallback", "ctx 12")
    plain_session("mock/json200cache", "pong from mock", "raw json cache",
                  "cache 67%")
    plain_session("mock/tools", "tool said:", "whole tool call", "cache -",
                  extra=["--yolo"])
    plain_session("mock/tools-frag", "tool said:", "fragmented tool call",
                  "cache -", extra=["--yolo"])

    s = Session(["--url", URL, "--model", "mock/markdown", "--no-mouse"])
    try:
        if not s.wait_for("ask anything"):
            fail("markdown: chat screen never appeared", s)
        s.send(b"hi\r")
        if not s.wait_for("int x = 1;", 12):
            fail("markdown: the reply never rendered", s)
        if not s.wait_for("7 tok", 8):
            fail("markdown: the reply never finished", s)
        s.send(b"/quit\r")
        if not s.wait_exit(6):
            fail("markdown TUI did not exit", s)
        if s.status != 0:
            fail(f"markdown TUI exit status {s.status >> 8}", s)
        print("ok - tui markdown stream completes")
    finally:
        s.close()

    s = Session(["--url", URL, "--model", "mock/tools", "--no-mouse"])
    try:
        if not s.wait_for("ask anything"):
            fail("tool permission: chat screen never appeared", s)
        s.send(b"hi\r")
        if not s.wait_for("[ Reject ]", 10):
            fail("tool permission: prompt never appeared", s)
        s.send(b"n")
        if not s.wait_for("tool said:", 10):
            fail("tool permission: denied call did not reach the model", s)
        s.send(b"/quit\r")
        if not s.wait_exit(6):
            fail("tool permission: TUI did not exit", s)
        print("ok - tui tool permission deny")
    finally:
        s.close()

    s = Session(["--url", URL, "--model", "mock/tools", "--no-mouse"])
    try:
        if not s.wait_for("ask anything"):
            fail("tool permission enter: chat screen never appeared", s)
        s.send(b"hi\r")
        if not s.wait_for("[ Reject ]", 10):
            fail("tool permission enter: prompt never appeared", s)
        s.send(b"\r")
        if not s.wait_for("tool said:", 10):
            fail("tool permission enter: default focus did not reject", s)
        s.send(b"/quit\r")
        if not s.wait_exit(6):
            fail("tool permission enter: TUI did not exit", s)
        print("ok - tui tool permission default focus rejects")
    finally:
        s.close()

    s = Session(["--url", URL, "--model", "mock/tools", "--no-mouse"],
                env_overrides={"MEONG_YOLO": "0"})
    try:
        if not s.wait_for("ask anything"):
            fail("MEONG_YOLO=0: chat screen never appeared", s)
        s.send(b"hi\r")
        if not s.wait_for("[ Reject ]", 10):
            fail("MEONG_YOLO=0 did not disable yolo", s)
        s.send(b"n")
        if not s.wait_for("tool said:", 10):
            fail("MEONG_YOLO=0: denied call did not reach the model", s)
        s.send(b"/quit\r")
        if not s.wait_exit(6):
            fail("MEONG_YOLO=0: TUI did not exit", s)
        print("ok - MEONG_YOLO=0 stays off")
    finally:
        s.close()

    s = Session(["--url", URL, "--model", "mock/tools", "--no-mouse"])
    try:
        if not s.wait_for("ask anything"):
            fail("tool permission allow: chat screen never appeared", s)
        s.send(b"hi\r")
        if not s.wait_for("[ Reject ]", 10):
            fail("tool permission allow: prompt never appeared", s)
        s.send(b"y")
        if not s.wait_for("tool said:", 10):
            fail("tool permission allow: allowed call did not reach the model",
                 s)
        s.send(b"/quit\r")
        if not s.wait_exit(6):
            fail("tool permission allow: TUI did not exit", s)
        print("ok - tui tool permission allow")
    finally:
        s.close()
    plain_session("mock/tinyctx", "pong from mock", "context percentage",
                  "ctx 49%")

    s = Session(["--url", URL, "--model", "mock/split", "--no-mouse"])
    try:
        if not s.wait_for("ask anything"):
            fail("model switch chat screen never appeared", s)
        s.send(b"hi\r")
        if not s.wait_for("ctx <1%", 12):
            fail("model switch: the first reply never finished", s)
        s.send(b"/model mock/tinyctx\r")
        if not s.wait_for("model mock/tinyctx", 5):
            fail("model switch: the model note never appeared", s)
        time.sleep(0.3)
        s.read(0.3)
        tail = clean(s.buf)
        note_at = tail.rfind(b"model mock/tinyctx")
        ctx_at = -1
        for m in re.finditer(rb"(?:ctx (?:<1%|[0-9]+%?)|context trimmed)",
                             tail):
            ctx_at = m.start()
        if note_at >= 0 and ctx_at > note_at:
            fail("stale ctx survived a model switch", s)
        s.send(b"/quit\r")
        if not s.wait_exit(6):
            fail("model switch TUI did not exit", s)
        if s.status != 0:
            fail(f"model switch TUI exit status {s.status >> 8}", s)
        print("ok - tui model switch drops the stale ctx percentage")
    finally:
        s.close()

    s = Session(["--url", URL, "--model", "mock/huge", "--no-mouse"])
    try:
        if not s.wait_for("ask anything"):
            fail("huge chat screen never appeared", s)
        s.send(b"first\r")
        if not s.wait_for("ctx 42", 15):
            fail("huge reply never finished", s)
        s.send(b"second\r")
        if not s.wait_for("trimmed ok", 10):
            fail("context cap did not send the trim note", s)
        s.send(b"/quit\r")
        if not s.wait_exit(6):
            fail("huge TUI did not exit", s)
        if s.status != 0:
            fail(f"huge TUI exit status {s.status >> 8}", s)
        print("ok - tui context trim")
    finally:
        s.close()

    s = Session(["--url", URL, "--model", "mock/edge", "--no-mouse"])
    try:
        if not s.wait_for("ask anything"):
            fail("edge chat screen never appeared", s)
        s.send(b"first\r")
        if not s.wait_for("edge ok", 30):
            fail("trim edge lost the user turn after a huge tool round", s)
        s.send(b"/quit\r")
        if not s.wait_exit(6):
            fail("edge TUI did not exit", s)
        if s.status != 0:
            fail(f"edge TUI exit status {s.status >> 8}", s)
        print("ok - tui trim keeps the user turn after a huge tool round")
    finally:
        s.close()

    s = Session(["--url", URL, "--model", "mock/plain", "--no-mouse"])
    try:
        if not s.wait_for("ask anything"):
            fail("commands chat screen never appeared", s)
        s.send(b"/system foo\r")
        if not s.wait_for("system prompt set (3 bytes)", 5):
            fail("system set note missing", s)
        s.send(b"/system\r")
        if not s.wait_for("system: foo", 5):
            fail("system show note missing", s)
        s.send(b"/system off\r")
        if not s.wait_for("system prompt cleared", 5):
            fail("system clear note missing", s)
        s.send(b"hi\r")
        if not s.wait_for("pong from mock", 10):
            fail("basic reply missing", s)
        if not s.wait_for("ctx 42", 10):
            fail("basic reply never finished", s)
        mark = s.mark()
        s.send(b"\x10")
        s.send(b"\r")
        if not s.wait_since(mark, "pong from mock", 10):
            fail("history recall did not resend the prompt", s)
        mark = s.mark()
        s.send(b"/clear\r")
        if not s.wait_since(mark, "talk to anything behind PAIG", 5):
            fail("/clear did not return to the splash", s)
        mark = s.mark()
        s.send(b"/retry\r")
        if not s.wait_since(mark, "nothing to retry", 5):
            fail("/retry did not report an empty conversation", s)
        s.send(b"/quit\r")
        if not s.wait_exit(6):
            fail("commands TUI did not exit", s)
        if s.status != 0:
            fail(f"commands TUI exit status {s.status >> 8}", s)
        print("ok - tui system, clear, retry, history")
    finally:
        s.close()

    s = Session(
        ["--url", URL, "--model", "mock/split", "--no-mouse"],
        env_overrides={"LC_ALL": "C", "LANG": "C"},
    )
    try:
        if not s.wait_for("ask anything"):
            fail("C-locale chat screen never appeared", s)
        if b"+---" not in clean(s.buf):
            fail("C locale did not fall back to ASCII chrome", s)
        s.send(b"/quit\r")
        if not s.wait_exit(6):
            fail("C-locale TUI did not exit", s)
        if s.status != 0:
            fail(f"C-locale TUI exit status {s.status >> 8}", s)
        print("ok - tui C locale falls back to ascii")
    finally:
        s.close()

    s = Session(
        ["--url", URL, "--model", "mock/split", "--no-nerd", "--no-mouse"]
    )
    try:
        if not s.wait_for("ask anything"):
            fail("--no-nerd chat screen never appeared", s)
        if b"\xee\xbb\xad" in s.buf:
            fail("--no-nerd still drew the Nerd Font cat", s)
        if b" Meong  |  " not in clean(s.buf):
            fail("--no-nerd lost the plain brand header", s)
        s.send(b"/quit\r")
        if not s.wait_exit(6):
            fail("--no-nerd TUI did not exit", s)
        if s.status != 0:
            fail(f"--no-nerd TUI exit status {s.status >> 8}", s)
        print("ok - tui --no-nerd keeps a plain brand")
    finally:
        s.close()

    s = Session(
        [
            "--url",
            URL,
            "--model",
            "mock/split",
            "--ascii",
            "--no-color",
            "--no-mouse",
        ]
    )
    try:
        if not s.wait_for("ask anything"):
            fail("ascii chat screen never appeared", s)
        if b"+---" not in clean(s.buf):
            fail("ascii borders missing", s)
        s.send(b"\t")
        if not s.wait_for("choose a model"):
            fail("ascii model picker did not open", s)
        if not s.wait_picker_highlight():
            fail("no-color picker selection is not highlighted", s)
        s.send(b"\r")
        if not s.wait_for("choose thinking effort"):
            fail("ascii effort picker did not follow the model picker", s)
        s.send(b"\r")
        if not s.wait_for("thinking effort default"):
            fail("ascii effort picker did not apply default", s)
        s.send(b"/quit\r")
        if not s.wait_exit(6):
            fail("ascii TUI did not exit", s)
        if s.status != 0:
            fail(f"ascii TUI exit status {s.status >> 8}", s)
        print("ok - tui ascii/no-color picker")
    finally:
        s.close()


if __name__ == "__main__":
    main()
