# Pool A: parallel C unit tests (job_a_*) -- sourced by tests/test.sh (same shell), not run directly.
LAYOUT_SRCS=$(find src -name '*.c' ! -path 'src/rules/*' \
    ! -path 'src/main.c' ! -path 'src/ui/view.c' | sort)

job_a_0() {
    set +e
    $HOSTCC -std=c11 -O2 -D_DEFAULT_SOURCE -D_GNU_SOURCE -Isrc \
        -o "$TMP/json_skip_test" \
        tests/c/json_skip_test.c src/json/json.c src/util/util.c src/util/renameat2.c \
        || fail "json skip test did not compile"
    "$TMP/json_skip_test" >/dev/null \
        || fail "json skip table diverged from the recursive walk"
    printf '@OK@\t%s\n' 'json: cached skip matches the recursive walk'
}

job_a_1() {
    set +e
    $HOSTCC -std=c11 -O2 -D_DEFAULT_SOURCE -D_GNU_SOURCE -Isrc \
        -o "$TMP/utf8_cols_test" tests/c/utf8_cols_test.c src/util/util.c src/util/renameat2.c \
        || fail "utf8 cols test did not compile"
    "$TMP/utf8_cols_test" >/dev/null \
        || fail "utf8 column helpers disagree with wcwidth"
    printf '@OK@\t%s\n' 'util: utf8 columns and tail stay on codepoint boundaries'
}

job_a_2() {
    set +e
    $HOSTCC -std=c11 -O2 -D_DEFAULT_SOURCE -D_GNU_SOURCE -Isrc \
        -o "$TMP/preview_test" tests/c/preview_test.c src/util/util.c src/util/renameat2.c \
        || fail "preview test did not compile"
    "$TMP/preview_test" >/dev/null \
        || fail "preview scanner diverged from the scalar reference"
    printf '@OK@\t%s\n' 'util: preview scanner keeps bytes and control counts'
}

job_a_3() {
    set +e
    $HOSTCC -std=c11 -O2 -D_DEFAULT_SOURCE -D_GNU_SOURCE -Isrc \
        -o "$TMP/jdelta_test" tests/c/jdelta_test.c src/json/json.c \
        src/chat/tool_accum.c src/util/util.c src/util/renameat2.c \
        || fail "jdelta test did not compile"
    "$TMP/jdelta_test" >/dev/null \
        || fail "fast delta scanner diverged from jsmn"
    printf '@OK@\t%s\n' 'json: fast delta scanner matches jsmn'
}

job_a_4() {
    set +e
    $HOSTCC -std=c11 -O2 -D_DEFAULT_SOURCE -D_GNU_SOURCE -Isrc \
        -o "$TMP/msg_release_test" \
        tests/c/msg_release_test.c src/app/app.c src/chat/tool_accum.c \
        src/ui/md.c src/tools/perm.c src/util/util.c src/util/renameat2.c \
        || fail "msg_release test did not compile"
    "$TMP/msg_release_test" >/dev/null \
        || fail "msg_release left stale state"
    printf '@OK@\t%s\n' 'app: msg_release clears the message and is idempotent'
}

job_a_5() {
    set +e
    $HOSTCC -std=c11 -O2 -D_DEFAULT_SOURCE -D_GNU_SOURCE -Isrc \
        -o "$TMP/state_test" \
        tests/c/state_test.c src/app/state.c src/app/app.c \
        src/chat/tool_accum.c src/ui/md.c src/tools/perm.c src/util/util.c src/util/renameat2.c \
        || fail "state test did not compile"
    "$TMP/state_test" >/dev/null \
        || fail "state file lost model or effort"
    printf '@OK@\t%s\n' 'state: model and effort round-trip without clobbering'
}

job_a_6() {
    set +e
    $HOSTCC -std=c11 -O2 -D_DEFAULT_SOURCE -D_GNU_SOURCE -Isrc \
        -o "$TMP/markdown_test" \
        tests/c/markdown_test.c src/app/app.c src/chat/tool_accum.c \
        src/ui/md.c src/tools/perm.c src/util/util.c src/util/renameat2.c \
        || fail "markdown test did not compile"
    "$TMP/markdown_test" >/dev/null \
        || fail "markdown translation diverged"
    printf '@OK@\t%s\n' 'markdown: streaming syntax becomes styled display text'
}

job_a_7() {
    set +e
    $HOSTCC -std=c11 -O2 -D_DEFAULT_SOURCE -D_GNU_SOURCE -Isrc \
        -o "$TMP/tool_accum_test" \
        tests/c/tool_accum_test.c src/chat/tool_accum.c src/util/util.c src/util/renameat2.c \
        || fail "tool accumulator test did not compile"
    "$TMP/tool_accum_test" >/dev/null \
        || fail "tool accumulator merged or lost calls"
    printf '@OK@\t%s\n' 'tools: accumulator handles whole and fragmented calls'
}

job_a_8() {
    set +e
    $HOSTCC -std=c11 -O2 -D_DEFAULT_SOURCE -D_GNU_SOURCE -Isrc \
        -o "$TMP/tools_test" \
        tests/c/tools_test.c src/tools/tools.c src/tools/exec.c src/tools/shell.c src/tools/glob.c \
        src/tools/edit.c src/tools/write.c src/tools/perm.c src/json/json.c \
        src/util/util.c src/util/renameat2.c \
        || fail "tools test did not compile"
    "$TMP/tools_test" >"$TMP/tools.log" \
        || { cat "$TMP/tools.log"; fail "tool handlers failed"; }
    printf '@OK@\t%s\n' 'tools: read_file, search, list_dir and result bounding'
    grep -q 'read_file reports the file mode' "$TMP/tools.log" &&
        grep -q 'read_file reports crlf line endings' "$TMP/tools.log" \
        || fail "read metadata mode/eol missing"
    printf '@OK@\t%s\n' 'tools: read metadata reports mode and eol'
    grep -q 'read_file reports the emitted range length' "$TMP/tools.log" &&
        grep -q 'read metadata reports the working directory' "$TMP/tools.log" \
        || fail "read metadata range length/cwd missing"
    printf '@OK@\t%s\n' 'tools: read metadata reports range length and cwd'
}

job_a_9() {
    set +e
    $HOSTCC -std=c11 -O2 -D_DEFAULT_SOURCE -D_GNU_SOURCE -Isrc \
        -o "$TMP/glob_test" tests/c/glob_test.c src/tools/glob.c \
        || fail "glob matcher test did not compile"
    "$TMP/glob_test" >"$TMP/glob.log" \
        || { cat "$TMP/glob.log"; fail "glob matcher failed"; }
    printf '@OK@\t%s\n' 'tools: glob matcher handles **, segments and limits'
}

job_a_10() {
    set +e
    $HOSTCC -std=c11 -O2 -D_DEFAULT_SOURCE -D_GNU_SOURCE -DGLOB_VISIT_MAX=4 -Isrc \
        -o "$TMP/glob_visit_test" tests/c/glob_visit_test.c \
        src/tools/tools.c src/tools/exec.c src/tools/shell.c src/tools/glob.c src/tools/edit.c \
        src/tools/write.c src/tools/perm.c src/json/json.c src/util/util.c \
        src/util/renameat2.c \
        || fail "glob visit test did not compile"
    "$TMP/glob_visit_test" >"$TMP/glob_visit.log" \
        || { cat "$TMP/glob_visit.log"; fail "glob visit cap failed"; }
    printf '@OK@\t%s\n' 'tools: glob visit cap marks incomplete'
}

job_a_11() {
    set +e
    $HOSTCC -std=c11 -O2 -D_DEFAULT_SOURCE -D_GNU_SOURCE -Isrc \
        -o "$TMP/write_replace_test" \
        tests/c/write_replace_test.c src/util/util.c src/util/renameat2.c \
        || fail "write replace test did not compile"
    "$TMP/write_replace_test" >/dev/null \
        || fail "atomic replace failed"
    printf '@OK@\t%s\n' 'tools: atomic replace preserves mode and refuses links'
}

job_a_12() {
    set +e
    $HOSTCC -std=c11 -O2 -D_DEFAULT_SOURCE -D_GNU_SOURCE -Isrc \
        -o "$TMP/edit_test" \
        tests/c/edit_test.c src/tools/tools.c src/tools/exec.c src/tools/shell.c src/tools/glob.c \
        src/tools/edit.c src/tools/write.c src/tools/perm.c src/json/json.c \
        src/util/util.c src/util/renameat2.c \
        || fail "edit test did not compile"
    "$TMP/edit_test" >/dev/null \
        || fail "edit handler failed"
    printf '@OK@\t%s\n' 'tools: edit exact-unique, CRLF, stale and protected'
}

job_a_13() {
    set +e
    $HOSTCC -std=c11 -O2 -D_DEFAULT_SOURCE -D_GNU_SOURCE -Isrc \
        -o "$TMP/ticket_test" \
        tests/c/ticket_test.c src/tools/tools.c src/tools/exec.c src/tools/shell.c src/tools/glob.c \
        src/tools/edit.c src/tools/write.c src/tools/perm.c src/json/json.c \
        src/util/util.c src/util/renameat2.c \
        || fail "ticket test did not compile"
    "$TMP/ticket_test" >/dev/null \
        || fail "second permission pass failed"
    printf '@OK@\t%s\n' 'tools: ASK->y ticket rejects stale content'
}

job_a_14() {
    set +e
    $HOSTCC -std=c11 -O2 -D_DEFAULT_SOURCE -D_GNU_SOURCE -Isrc \
        -o "$TMP/edit_fault_test" \
        tests/c/edit_fault_test.c src/tools/tools.c src/tools/exec.c src/tools/shell.c src/tools/glob.c \
        src/tools/edit.c src/tools/write.c src/tools/perm.c src/json/json.c \
        src/util/util.c src/util/renameat2.c \
        -Wl,--wrap=openat,--wrap=close,--wrap=write,--wrap=fsync,--wrap=fchmod \
        -Wl,--wrap=unlinkat,--wrap=renameat \
        || fail "edit fault test did not compile"
    "$TMP/edit_fault_test" >/dev/null \
        || fail "edit publish-path fault injection failed"
    printf '@OK@\t%s\n' 'tools: edit publish-path fault injection'
}

job_a_15() {
    set +e
    $HOSTCC -std=c11 -O2 -D_DEFAULT_SOURCE -D_GNU_SOURCE -Isrc \
        -o "$TMP/write_test" \
        tests/c/write_test.c src/tools/tools.c src/tools/exec.c src/tools/shell.c src/tools/glob.c \
        src/tools/edit.c src/tools/write.c src/tools/perm.c src/json/json.c \
        src/util/util.c src/util/renameat2.c \
        || fail "write test did not compile"
    "$TMP/write_test" >/dev/null \
        || fail "write handler failed"
    printf '@OK@\t%s\n' 'tools: write create-only, overwrite, identity and caps'
}

job_a_16() {
    set +e
    $HOSTCC -std=c11 -O2 -D_DEFAULT_SOURCE -D_GNU_SOURCE -Isrc \
        -o "$TMP/write_fault_test" \
        tests/c/write_fault_test.c src/util/util.c src/util/renameat2.c \
        -Wl,--wrap=openat,--wrap=close,--wrap=write,--wrap=fsync,--wrap=fchmod \
        -Wl,--wrap=unlinkat,--wrap=renameat,--wrap=linkat \
        -Wl,--wrap=meong_renameat2_noreplace \
        || fail "write fault test did not compile"
    "$TMP/write_fault_test" >/dev/null \
        || fail "write fault injection failed"
    printf '@OK@\t%s\n' 'tools: write create/overwrite fault injection'
}

job_a_17() {
    set +e
    $HOSTCC -std=c11 -O2 -D_DEFAULT_SOURCE -D_GNU_SOURCE -Isrc \
        -o "$TMP/order_test" \
        tests/c/order_test.c src/util/util.c src/util/renameat2.c \
        -Wl,--wrap=openat,--wrap=close,--wrap=write,--wrap=fsync \
        -Wl,--wrap=fchmod,--wrap=renameat,--wrap=meong_renameat2_noreplace \
        || fail "syscall order test did not compile"
    "$TMP/order_test" >/dev/null \
        || fail "fsync/rename order failed"
    printf '@OK@\t%s\n' 'tools: fsync/rename syscall order'
}

job_a_18() {
    set +e
    $HOSTCC -std=c11 -O2 -D_DEFAULT_SOURCE -D_GNU_SOURCE -Isrc \
        -o "$TMP/perm_test" tests/c/perm_test.c src/tools/perm.c \
        || fail "permission policy test did not compile"
    "$TMP/perm_test" >/dev/null \
        || fail "permission policy matrix failed"
    printf '@OK@\t%s\n' 'tools: action-class policy and ask record'
}

job_a_19() {
    set +e
    $HOSTCC -std=c11 -O2 -D_DEFAULT_SOURCE -D_GNU_SOURCE -Isrc \
        -o "$TMP/shell_test" \
        tests/c/shell_test.c src/tools/tools.c src/tools/exec.c src/tools/shell.c \
        src/tools/glob.c src/tools/edit.c src/tools/write.c src/tools/perm.c \
        src/json/json.c src/util/util.c src/util/renameat2.c \
        || fail "shell test did not compile"
    "$TMP/shell_test" >"$TMP/shell.log" \
        || { cat "$TMP/shell.log"; fail "shell handler failed"; }
    printf '@OK@\t%s\n' 'tools: shell ticket, env scrub, tail, poll, cap and kill'
}

job_a_20() {
    set +e
    $HOSTCC -std=c11 -O2 -D_DEFAULT_SOURCE -D_GNU_SOURCE -Isrc \
        -o "$TMP/prop_harness" \
        tests/c/prop_harness.c src/tools/tools.c src/tools/exec.c src/tools/shell.c src/tools/glob.c \
        src/tools/edit.c src/tools/write.c src/tools/perm.c src/json/json.c \
        src/util/util.c src/util/renameat2.c \
        || fail "property harness did not compile"
    # Suite smoke; the full audit is MEONG_PROP_EDIT=2000 MEONG_PROP_WRITE=800.
    MEONG_HARNESS="$TMP/prop_harness" \
    MEONG_PROP_EDIT="${MEONG_PROP_EDIT:-300}" \
    MEONG_PROP_WRITE="${MEONG_PROP_WRITE:-120}" \
        python3 tests/python/prop_edit_write.py >/dev/null \
        || fail "property/differential edit+write failed"
    printf '@OK@\t%s\n' 'tools: property/differential edit+write'
    
}

job_a_21() {
    set +e
    # shellcheck disable=SC2086
    $HOSTCC -std=c11 -O2 -D_DEFAULT_SOURCE -D_GNU_SOURCE -Isrc -Isrc/ui \
        -o "$TMP/layout_truncate_test" \
        tests/c/layout_truncate_test.c $LAYOUT_SRCS $NC_LIBS \
        || fail "layout test did not compile"
    "$TMP/layout_truncate_test" >/dev/null \
        || fail "layout truncation left stale rows"
    printf '@OK@\t%s\n' 'layout: /retry truncation drops removed rows'
}

job_a_22() {
    set +e
    # shellcheck disable=SC2086
    $HOSTCC -std=c11 -O2 -D_DEFAULT_SOURCE -D_GNU_SOURCE -Isrc -Isrc/ui \
        -o "$TMP/layout_stream_test" \
        tests/c/layout_stream_test.c $LAYOUT_SRCS $NC_LIBS \
        || fail "layout stream test did not compile"
    "$TMP/layout_stream_test" >/dev/null \
        || fail "incremental layout diverged from a full rebuild"
    printf '@OK@\t%s\n' 'layout: streaming cursor matches a full rebuild'
}

job_a_23() {
    set +e
    # shellcheck disable=SC2086
    $HOSTCC -std=c11 -O2 -D_DEFAULT_SOURCE -D_GNU_SOURCE -Isrc -Isrc/ui \
        -o "$TMP/layout_clear_test" \
        tests/c/layout_clear_test.c $LAYOUT_SRCS $NC_LIBS \
        || fail "layout clear test did not compile"
    "$TMP/layout_clear_test" >/dev/null \
        || fail "a cleared display left a stale layout row"
    printf '@OK@\t%s\n' 'layout: a cleared display is rebuilt before the next turn'
}

job_a_24() {
    set +e
    # shellcheck disable=SC2086
    $HOSTCC -std=c11 -O2 -D_DEFAULT_SOURCE -D_GNU_SOURCE -Isrc -Isrc/ui \
        -o "$TMP/layout_bench" tests/c/layout_bench.c $LAYOUT_SRCS $NC_LIBS \
        || fail "layout benchmark did not compile"
    "$TMP/layout_bench" stream 4096 64 >/dev/null \
        || fail "layout benchmark failed"
    printf '@OK@\t%s\n' 'layout: benchmark harness builds and runs'
}

job_a_25() {
    set +e
    # shellcheck disable=SC2086
    $HOSTCC -std=c11 -O2 -D_DEFAULT_SOURCE -D_GNU_SOURCE -Isrc -Isrc/ui \
        -o "$TMP/header_mid_test" \
        tests/c/header_mid_test.c $LAYOUT_SRCS $NC_LIBS \
        || fail "header title test did not compile"
    "$TMP/header_mid_test" >/dev/null \
        || fail "header title clamp cut by bytes or past the buffer"
    printf '@OK@\t%s\n' 'header: over-long chat title keeps a UTF-8 prefix and width'
}

JOBS=$JOBS_A
pool_launch job_a_0 json_skip_test
pool_launch job_a_1 utf8_cols_test
pool_launch job_a_2 preview_test
pool_launch job_a_3 jdelta_test
pool_launch job_a_4 msg_release_test
pool_launch job_a_5 state_test
pool_launch job_a_6 markdown_test
pool_launch job_a_7 tool_accum_test
pool_launch job_a_8 tools_test
pool_launch job_a_9 glob_test
pool_launch job_a_10 glob_visit_test
pool_launch job_a_11 write_replace_test
pool_launch job_a_12 edit_test
pool_launch job_a_13 ticket_test
pool_launch job_a_14 edit_fault_test
pool_launch job_a_15 write_test
pool_launch job_a_16 write_fault_test
pool_launch job_a_17 order_test
pool_launch job_a_18 perm_test
pool_launch job_a_19 shell_test
pool_launch job_a_20 prop_harness
pool_launch job_a_21 layout_truncate_test
pool_launch job_a_22 layout_stream_test
pool_launch job_a_23 layout_clear_test
pool_launch job_a_24 layout_bench
pool_launch job_a_25 header_mid_test
pool_finish

