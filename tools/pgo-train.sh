#!/bin/sh
# Train the PGO profile in this checkout. No network, no external model keys.
set -eu

cd "$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"

PGO_DIR=${MEONG_PGO_DIR:-build/pgo}
case "$PGO_DIR" in
    /*) ;;
    *) PGO_DIR=$PWD/$PGO_DIR ;;
esac
export MEONG_PGO=generate
export MEONG_PGO_DIR=$PGO_DIR

rm -rf "$PGO_DIR"
mkdir -p "$PGO_DIR"

TMP=$(mktemp -d)
cleanup() { rm -rf "$TMP"; }
trap cleanup EXIT HUP INT TERM

run_sse() {
    label=$1
    bytes=$2
    port_file=$TMP/$label.port
    python3 tests/python/bench_sse.py \
        --bytes "$bytes" --port 0 --port-file "$port_file" \
        >"$TMP/$label.server.log" 2>&1 &
    server=$!
    i=0
    while [ ! -s "$port_file" ] && [ "$i" -lt 200 ]; do
        i=$((i + 1))
        sleep 0.05
    done
    [ -s "$port_file" ] || { cat "$TMP/$label.server.log" >&2; exit 1; }
    ./build/meong --url "http://127.0.0.1:$(cat "$port_file")" \
        --model bench/stream --stream --oneshot hi >"$TMP/$label.client.log" 2>&1
    kill "$server" 2>/dev/null || true
    wait "$server" 2>/dev/null || true
}

# test.sh rebuilds with MEONG_PGO=generate and exercises CLI, mocks and TUI.
./tests/test.sh
run_sse train1 1048576
run_sse train8 8388608

count=$(find "$PGO_DIR" -type f -name '*.gcda' | wc -l)
[ "$count" -gt 0 ] || { printf 'pgo-train: no .gcda in %s\n' "$PGO_DIR" >&2; exit 1; }
printf 'pgo-train: %s .gcda files in %s\n' "$count" "$PGO_DIR"
