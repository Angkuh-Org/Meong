# Pool B: parallel PTY tests (job_b_*) -- sourced by tests/test.sh (same shell), not run directly.
job_b_0() {
    set +e
    MEONG_CONFIG_DIR="$TMP/tui/plain/config" XDG_CACHE_HOME="$TMP/tui/plain/cache" \
        timeout 30 python3 tests/python/tui_test.py "$URL" || fail "tui pty test"
    printf '@INC@\tx\n'
    
}

job_b_1() {
    set +e
    MEONG_CONFIG_DIR="$TMP/tui/failcall/config" XDG_CACHE_HOME="$TMP/tui/failcall/cache" \
        timeout 30 python3 tests/python/tui_test.py "$URL" --case failcall \
        || fail "tui failcall settlement"
    printf '@OK@\t%s\n' 'tools: a failed request settles with the retry text'
}

job_b_2() {
    set +e
    MEONG_CONFIG_DIR="$TMP/tui/ninecalls/config" XDG_CACHE_HOME="$TMP/tui/ninecalls/cache" \
        timeout 30 python3 tests/python/tui_test.py "$URL" --case ninecalls \
        || fail "tui ninecalls settlement"
    printf '@OK@\t%s\n' 'tools: a 9th call settles with the call-cap text'
}

job_b_3() {
    set +e
    MEONG_CONFIG_DIR="$TMP/tui/ask2/config" XDG_CACHE_HOME="$TMP/tui/ask2/cache" \
        timeout 30 python3 tests/python/tui_test.py "$URL" --case ask2 \
        || fail "tui ask2 settlement"
    printf '@OK@\t%s\n' 'tools: cancel keeps a completed result and settles the pending call'
}

job_b_4() {
    set +e
    MEONG_CONFIG_DIR="$TMP/tui/deny2/config" XDG_CACHE_HOME="$TMP/tui/deny2/cache" \
        timeout 30 python3 tests/python/tui_test.py "$URL" --case deny2 \
        || fail "tui deny2 settlement"
    printf '@OK@\t%s\n' 'tools: a denied call stays a normal error result'
}

job_b_5() {
    set +e
    MEONG_CONFIG_DIR="$TMP/tui/args/config" XDG_CACHE_HOME="$TMP/tui/args/cache" \
        timeout 30 python3 tests/python/tui_test.py "$URL" --case args \
        || fail "tui args settlement"
    printf '@OK@\t%s\n' 'tools: an arguments-cap failure settles with the args-cap text'
}

job_b_6() {
    set +e
    MEONG_CONFIG_DIR="$TMP/tui/badindex/config" XDG_CACHE_HOME="$TMP/tui/badindex/cache" \
        timeout 30 python3 tests/python/tui_test.py "$URL" --case badindex \
        || fail "tui badindex settlement"
    printf '@OK@\t%s\n' 'tools: a negative index settles with the index text'
}

job_b_7() {
    set +e
    MEONG_CONFIG_DIR="$TMP/tui/tools8sum/config" XDG_CACHE_HOME="$TMP/tui/tools8sum/cache" \
        timeout 45 python3 tests/python/tui_test.py "$URL" --case tools8sum \
        || fail "tui tools8sum final round"
    printf '@OK@\t%s\n' 'tools: the eighth batch is followed by one final answer'
}

job_b_8() {
    set +e
    MEONG_CONFIG_DIR="$TMP/tui/tools8cap/config" XDG_CACHE_HOME="$TMP/tui/tools8cap/cache" \
        timeout 45 python3 tests/python/tui_test.py "$URL" --case tools8cap \
        || fail "tui tools8cap round-cap refusal"
    printf '@OK@\t%s\n' 'tools: a final-response call is refused by the round cap'
}

job_b_9() {
    set +e
    MEONG_CONFIG_DIR="$TMP/tui/ninecallsfrag/config" XDG_CACHE_HOME="$TMP/tui/ninecallsfrag/cache" \
        timeout 30 python3 tests/python/tui_test.py "$URL" --case ninecallsfrag \
        || fail "tui ninecallsfrag overflow count"
    printf '@OK@\t%s\n' 'tools: fragmented overflow calls are counted once'
}

job_b_10() {
    set +e
    MEONG_CONFIG_DIR="$TMP/tui/capwrite/config" XDG_CACHE_HOME="$TMP/tui/capwrite/cache" \
        timeout 45 python3 tests/python/tui_test.py "$URL" --case capwrite \
        || fail "tui capwrite refusal"
    printf '@OK@\t%s\n' 'tools: a refused final write is never executed'
}

job_b_11() {
    set +e
    MEONG_CONFIG_DIR="$TMP/tui/retrycap/config" XDG_CACHE_HOME="$TMP/tui/retrycap/cache" \
        timeout 60 python3 tests/python/tui_test.py "$URL" --case retrycap \
        || fail "tui retrycap rewind"
    printf '@OK@\t%s\n' 'tools: /retry after the round cap reruns the turn'
}

job_b_12() {
    set +e
    MEONG_CONFIG_DIR="$TMP/tui/ask8/config" XDG_CACHE_HOME="$TMP/tui/ask8/cache" \
        timeout 40 python3 tests/python/tui_test.py "$URL" --case ask8 \
        || fail "tui ask8 cancel"
    printf '@OK@\t%s\n' 'tools: a round-8 cancel keeps results and skips the final request'
}

mkdir -p "$TMP/tui"
mkdir -p "$TMP/tui/plain/config" "$TMP/tui/plain/cache"
mkdir -p "$TMP/tui/failcall/config" "$TMP/tui/failcall/cache"
mkdir -p "$TMP/tui/ninecalls/config" "$TMP/tui/ninecalls/cache"
mkdir -p "$TMP/tui/ask2/config" "$TMP/tui/ask2/cache"
mkdir -p "$TMP/tui/deny2/config" "$TMP/tui/deny2/cache"
mkdir -p "$TMP/tui/args/config" "$TMP/tui/args/cache"
mkdir -p "$TMP/tui/badindex/config" "$TMP/tui/badindex/cache"
mkdir -p "$TMP/tui/tools8sum/config" "$TMP/tui/tools8sum/cache"
mkdir -p "$TMP/tui/tools8cap/config" "$TMP/tui/tools8cap/cache"
mkdir -p "$TMP/tui/ninecallsfrag/config" "$TMP/tui/ninecallsfrag/cache"
mkdir -p "$TMP/tui/capwrite/config" "$TMP/tui/capwrite/cache"
mkdir -p "$TMP/tui/retrycap/config" "$TMP/tui/retrycap/cache"
mkdir -p "$TMP/tui/ask8/config" "$TMP/tui/ask8/cache"

JOBS=$JOBS_B
pool_launch job_b_0 plain
pool_launch job_b_1 failcall
pool_launch job_b_2 ninecalls
pool_launch job_b_3 ask2
pool_launch job_b_4 deny2
pool_launch job_b_5 args
pool_launch job_b_6 badindex
pool_launch job_b_7 tools8sum
pool_launch job_b_8 tools8cap
pool_launch job_b_9 ninecallsfrag
pool_launch job_b_10 capwrite
pool_launch job_b_11 retrycap
pool_launch job_b_12 ask8
pool_finish

