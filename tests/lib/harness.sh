# Harness: vars, cleanup/ok/fail, build + rulebook + CLI preflight -- sourced by tests/test.sh (same shell), not run directly.
TMP=$(mktemp -d)
MOCK_PID=""
TMUX_SESS=""
DEEP_SESS=""
CHECKS=0
BIN=${MEONG_BIN:-./build/meong}
export MEONG_BIN="$BIN"
HOSTCC=${HOSTCC:-cc}
NC_LIBS=$(pkg-config --libs ncursesw 2>/dev/null || echo "-lncursesw")

cleanup() {
    [ -n "${_CLEANED:-}" ] && return 0
    _CLEANED=1
    if [ -d "$TMP/.jobs" ]; then
        for _pf in "$TMP"/.jobs/*.pid; do
            [ -f "$_pf" ] || continue
            _jp=$(cat "$_pf")
            kill -TERM -"$_jp" 2>/dev/null || kill "$_jp" 2>/dev/null || true
        done
        for _pf in "$TMP"/.jobs/*.pid; do
            [ -f "$_pf" ] || continue
            _cp=$(cat "$_pf")
            while kill -0 "$_cp" 2>/dev/null; do sleep 0.05; done
            wait "$_cp" 2>/dev/null || true
        done
    fi
    if [ -n "$TMUX_SESS" ]; then
        tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    fi
    if [ -n "$DEEP_SESS" ]; then
        tmux kill-session -t "$DEEP_SESS" 2>/dev/null || true
    fi
    if [ -n "$MOCK_PID" ]; then
        kill "$MOCK_PID" 2>/dev/null || true
        wait "$MOCK_PID" 2>/dev/null || true
    fi
    rm -rf "$TMP"
}
trap cleanup EXIT HUP INT TERM

ok() {
    CHECKS=$((CHECKS + 1))
    printf 'ok %d - %s\n' "$CHECKS" "$1"
}

fail() {
    printf 'FAIL: %s\n' "$1" >&2
    if [ -f "$TMP/mock.log" ]; then
        printf '%s\n' '--- mock log ---' >&2
        cat "$TMP/mock.log" >&2
    fi
    exit 1
}

./build.sh

if [ "${ASAN_BUILD:-0}" = "1" ]; then
    strings "$BIN" | grep -q __asan_init || fail "ASAN_BUILD=1 but $BIN is not ASan-instrumented"
fi

"$PWD/build/rulecheck" src >/dev/null || fail "rulebook audit failed on src/"
ok "rulebook: src/ stays within the law"

mkdir -p "$TMP/law"
seq 1 2001 >"$TMP/law/big.c"
if "$PWD/build/rulecheck" "$TMP/law" >/dev/null 2>&1; then
    fail "rulebook accepted a 2001-line source file"
fi
ok "rulebook: loc-per-file law bites"

"$BIN" --help >"$TMP/help" 2>&1 || fail "meong --help failed"
grep -q -- '--yolo' "$TMP/help" \
    && grep -q -- '--mode' "$TMP/help" \
    && grep -q -- '--allow-writes' "$TMP/help" \
    && grep -q -- '--no-exec' "$TMP/help" \
    && grep -q -- '--no-mutate' "$TMP/help" \
    || fail "permission flags missing from --help"
if grep -q -- '--allow-exec' "$TMP/help"; then
    fail "--help advertises the removed --allow-exec flag"
fi
if timeout 5 "$BIN" --allow-exec >"$TMP/noexec" 2>&1; then
    fail "--allow-exec was accepted after removal"
fi
grep -q -- 'unknown option --allow-exec' "$TMP/noexec" \
    || fail "--allow-exec rejection did not name the option"
if ! "$BIN" --no-exec --help >/dev/null 2>&1; then
    fail "--no-exec was not accepted"
fi
ok "cli: permission flags are documented, no --allow-exec"
