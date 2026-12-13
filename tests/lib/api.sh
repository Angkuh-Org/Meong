# Mock gateway + sequential API checks -- sourced by tests/test.sh (same shell), not run directly.
PORT=$(python3 - <<'PY'
import socket
s = socket.socket()
s.bind(("127.0.0.1", 0))
print(s.getsockname()[1])
s.close()
PY
)

mkdir -p "$TMP/edit"
printf 'alpha\nbeta\ngamma\n' >"$TMP/edit/notes.txt"
export MOCK_EDIT_ARGS="{\"path\":\"$TMP/edit/notes.txt\",\"old_string\":\"beta\\ngamma\",\"new_string\":\"BETA\\nGAMMA\"}"
python3 - "$TMP/edit/long.txt" >"$TMP/edit/long.args" <<'PY'
import json, sys
line = "A" * 200
old = "\n".join([line] * 4)
with open(sys.argv[1], "w", encoding="utf-8") as f:
    f.write(old + "\n")
print(json.dumps({"path": sys.argv[1], "old_string": old, "new_string": "X"}))
PY
export MOCK_EDIT_LONG_ARGS="$(cat "$TMP/edit/long.args")"

mkdir -p "$TMP/write"
printf 'old\n' >"$TMP/write/exists.txt"
chmod 0640 "$TMP/write/exists.txt"
export MOCK_WRITE_CREATE_ARGS="{\"path\":\"$TMP/write/new.txt\",\"content\":\"created\\n\"}"
export MOCK_WRITE_OVERWRITE_ARGS="{\"path\":\"$TMP/write/exists.txt\",\"content\":\"new\\n\",\"overwrite\":true}"
export MOCK_WRITE_EXISTING_ARGS="{\"path\":\"$TMP/write/exists.txt\",\"content\":\"clobber\\n\"}"
export MOCK_WRITE_LONG_ARGS="{\"path\":\"$TMP/write/long.txt\",\"content\":\"one\\ntwo\\nthree\\nfour\\nfive\\nsix\\nseven\\n\"}"

python3 tests/python/mock_paig.py --port "$PORT" --port-file "$TMP/port" \
    >"$TMP/mock.log" 2>&1 &
MOCK_PID=$!

i=0
while [ ! -s "$TMP/port" ] && [ "$i" -lt 100 ]; do
    i=$((i + 1))
    sleep 0.05
done
[ -s "$TMP/port" ] || fail "mock gateway did not start"
PORT=$(cat "$TMP/port")
URL="http://127.0.0.1:$PORT"

models=$("$BIN" --url "$URL" --list-models) || fail "list-models failed"
printf '%s\n' "$models" | grep -Fqx 'mock/split' || fail "mock/split missing"
printf '%s\n' "$models" | grep -Fqx 'mock/error200' || fail "mock/error200 missing"
ok "list models"

models=$("$BIN" --url "$URL/v1" --list-models) || fail "base /v1 failed"
printf '%s\n' "$models" | grep -Fqx 'mock/plain' || fail "base /v1 list wrong"
ok "url with /v1 base"

models=$(PAIG_HOST=127.0.0.1 PAIG_PORT="$PORT" "$BIN" --list-models) \
    || fail "PAIG_HOST/PAIG_PORT failed"
printf '%s\n' "$models" | grep -Fqx 'mock/slow' || fail "env list wrong"
ok "PAIG_HOST/PAIG_PORT"

out=$("$BIN" --url "$URL" --model mock/plain --oneshot 'hi') \
    || fail "oneshot failed"
[ "$out" = "pong from mock" ] || fail "oneshot output: $out"
ok "oneshot"

out=$("$BIN" --url "$URL" --model mock/effort --oneshot 'hi') \
    || fail "effort baseline failed"
[ "$out" = "effort=none" ] || fail "unset effort leaked: $out"

out=$("$BIN" --url "$URL" --model mock/effort --effort high --oneshot 'hi') \
    || fail "effort flag failed"
[ "$out" = "effort=high" ] || fail "effort flag wire: $out"

out=$(MEONG_EFFORT=low "$BIN" --url "$URL" --model mock/effort \
    --oneshot 'hi') || fail "effort env failed"
[ "$out" = "effort=low" ] || fail "effort env wire: $out"

out=$(MEONG_EFFORT=medium "$BIN" --url "$URL" --model mock/effort \
    --effort default --oneshot 'hi') || fail "effort default failed"
[ "$out" = "effort=none" ] || fail "explicit default leaked: $out"

out=$("$BIN" --url "$URL" --model mock/effort --effort xhigh --stream \
    --oneshot 'hi') || fail "stream effort failed"
[ "$out" = "effort=xhigh" ] || fail "stream effort wire: $out"

if "$BIN" --effort turbo --oneshot hi >/dev/null 2>"$TMP/err"; then
    fail "invalid effort returned success"
fi
grep -Fq -e '--effort must be' "$TMP/err" \
    || fail "invalid effort message missing"
ok "thinking effort: flag, env, default, stream and validation"

out=$("$BIN" --url "$URL" --model mock/split --stream --oneshot 'hi') \
    || fail "stream failed"
case "$out" in
    *"Hello, Meong"*) ;;
    *) fail "stream lost the first tokens" ;;
esac
case "$out" in
    *"🌊🐟"*) ;;
    *) fail "stream lost split UTF-8" ;;
esac
case "$out" in
    *"int x = 1;"*) ;;
    *) fail "stream lost the code block" ;;
esac
ok "streaming SSE, split chunks, code block"

out=$("$BIN" --url "$URL" --model mock/json200 --stream --oneshot 'hi') \
    || fail "stream raw-json fallback failed"
[ "$out" = "pong from mock" ] || fail "stream raw-json output: $out"
ok "stream mode accepts a non-SSE 200 reply"

if "$BIN" --url "$URL" --model mock/error --oneshot hi \
    >/dev/null 2>"$TMP/err"; then
    fail "429 error returned success"
fi
grep -Fq '429' "$TMP/err" || fail "429 status missing from error"
grep -Fq 'mock says no' "$TMP/err" || fail "429 message missing"
ok "http error shape"

if "$BIN" --url "$URL" --model mock/error200 --stream --oneshot hi \
    >/dev/null 2>"$TMP/err"; then
    fail "200 bare-json stream error returned success"
fi
grep -Fq 'mock says no' "$TMP/err" || fail "bare-json stream error message missing"
ok "200 bare json error in stream mode"

if "$BIN" --url "$URL" --model mock/error200 --oneshot hi \
    >/dev/null 2>"$TMP/err"; then
    fail "200 bare-json error returned success"
fi
grep -Fq 'mock says no' "$TMP/err" || fail "bare-json error message missing"
ok "200 bare json error in oneshot mode"

if "$BIN" --url http://127.0.0.1:1 --oneshot hi \
    >/dev/null 2>"$TMP/err"; then
    fail "connection refused returned success"
fi
grep -Fq 'refused' "$TMP/err" || fail "connection refused message missing"
ok "connection refused"

