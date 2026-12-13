# Parallel pool engine (MEONG_TEST_JOBS clamp, watchdog reaper) -- sourced by tests/test.sh (same shell), not run directly.
# --- parallel C units (MEONG_TEST_JOBS=1 restores sequential) ---
# Concurrency is clamped per phase: compile units are CPU-bound (13),
# tui PTY cases are timing-sensitive (4). Unlimited-all-at-once starves
# the PTY deadlines and turns the suite red, so it is not the default.
# MEONG_TEST_JOBS=N overrides both; =1 restores sequential.
if [ -n "${MEONG_TEST_JOBS:-}" ]; then
    case "$MEONG_TEST_JOBS" in
        ''|*[!0-9]*) printf 'MEONG_TEST_JOBS must be a non-negative integer, 0=unlimited (got %s)\n' "$MEONG_TEST_JOBS" >&2; exit 2 ;;
    esac
    JOBS=$MEONG_TEST_JOBS
    JOBS_A=$MEONG_TEST_JOBS
    JOBS_B=$MEONG_TEST_JOBS
else
    JOBS_A=13
    JOBS_B=4
    JOBS=$JOBS_A
fi
JOB_DIR="$TMP/.jobs"
mkdir -p "$JOB_DIR"
JOB_PIDFILE=
JOB_SEQ=0
POOL_TOTAL=0
job_rc() {
    printf '%s\n' "$?" >"$JOB_DIR/$JOB_ID.rc" 2>/dev/null
}
wait_slot() {
    [ -f "$1" ] || return 0
    _wp=$(cat "$1")
    # poll: a blocking wait defers traps in dash, stranding cleanup on INT
    while kill -0 "$_wp" 2>/dev/null; do sleep 0.05; done
    wait "$_wp" 2>/dev/null || true
}
kill_tree() {
    for _p in /proc/[0-9]*; do
        [ -f "$_p/stat" ] || continue
        _ppid=$(awk '{print $4}' "$_p/stat" 2>/dev/null)
        [ "$_ppid" = "$1" ] && kill_tree "$(basename "$_p")"
    done
    kill "$1" 2>/dev/null || true
}
pool_launch() {
    JOB_SEQ=$((JOB_SEQ + 1))
    POOL_TOTAL=$JOB_SEQ
    mkdir -p "$JOB_DIR"
    _name=$2
    if [ "$JOBS" = 1 ]; then
        ( trap - EXIT INT TERM HUP; "$@" ) \
            >"$JOB_DIR/$JOB_SEQ.log" 2>&1
        printf '%s\n' "$?" >"$JOB_DIR/$JOB_SEQ.rc"
        return 0
    fi
    if [ "$JOBS" -gt 1 ]; then
        _slot=$(( (JOB_SEQ - 1) % JOBS ))
        _pidfile="$JOB_DIR/slot.$_slot.pid"
        if [ -f "$_pidfile" ]; then
            wait_slot "$_pidfile"
        fi
    else
        _pidfile="$JOB_DIR/slot.$JOB_SEQ.pid"
    fi
    JOB_ID=$JOB_SEQ
    export JOB_ID
    (
        trap - EXIT INT TERM HUP
        trap job_rc EXIT
        JOB_MODE=1
        "$@"
    ) >"$JOB_DIR/$JOB_SEQ.log" 2>&1 &
    _jobpid=$!
    _parentpid=$$
    printf '%s\n' "$_jobpid" >"$_pidfile"
    printf '%s\n' "$_jobpid" >"$JOB_DIR/$JOB_SEQ.pid"
    # watchdog sibling: if this shell dies hard (-9), reap the job subtree
    # so grandchildren (cc, tui_test.py) never orphan. Exits with the job.
    ( trap - EXIT INT TERM HUP
      while kill -0 "$_parentpid" 2>/dev/null; do
          kill -0 "$_jobpid" 2>/dev/null || exit 0
          sleep 0.2
      done
      kill_tree "$_jobpid" 2>/dev/null
    ) >/dev/null 2>&1 &
}
pool_finish() {
    if [ "$JOBS" != 1 ]; then
        for _f in "$JOB_DIR"/*.pid; do
            [ -f "$_f" ] || continue
            case "$_f" in */slot.*.pid) wait_slot "$_f" ;; esac
        done
        _n=1
        while [ "$_n" -le "$POOL_TOTAL" ]; do
            [ -f "$JOB_DIR/$_n.pid" ] && wait_slot "$JOB_DIR/$_n.pid"
            _n=$((_n + 1))
        done
    fi
    _n=0
    while [ -f "$JOB_DIR/$((_n + 1)).log" ]; do
        _n=$((_n + 1))
        _rc=$(cat "$JOB_DIR/$_n.rc" 2>/dev/null || echo 1)
        while IFS= read -r _line; do
            case "$_line" in
                '@OK@'*) ok "${_line#@OK@?}" ;;
                '@INC@'*) CHECKS=$((CHECKS + 1)) ;;
                *) printf '%s\n' "$_line" ;;
            esac
        done <"$JOB_DIR/$_n.log"
        if [ "$_rc" != 0 ]; then
            if [ "$JOBS" = 1 ]; then
                sed -e '/^@OK@/d' -e '/^@INC@/d' "$JOB_DIR/$_n.log" >&2
            else
                printf '%s\n' "--- job $_n log ---" >&2
                sed -e '/^@OK@/d' -e '/^@INC@/d' "$JOB_DIR/$_n.log" >&2
            fi
            fail "parallel job $_n failed"
        fi
    done
    rm -f "$JOB_DIR"/*.log "$JOB_DIR"/*.rc "$JOB_DIR"/*.pid
    JOB_SEQ=0
    POOL_TOTAL=0
}

