# Tmux screen checks 3/4: shell cards + shell jobs -- sourced by tests/test.sh (same shell), not run directly.
    shell_card_session() {
        model=$1
        mouse_flag=--no-mouse
        [ "${2:-}" = "mouse" ] && mouse_flag=
        name=$(printf '%s' "$model" | tr '/' '-')
        TMUX_SESS="Meong-$name-$$"
        tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
        tmux new-session -d -s "$TMUX_SESS" -x 90 -y 26 -c "$PWD" \
            "env TERM=xterm-256color LC_ALL=C.UTF-8 LANG=C.UTF-8 \
             MEONG_CONFIG_DIR='$TMP/config' XDG_CACHE_HOME='$TMP/cache' \
             '$BIN_ABS' --url '$URL' --model '$model' $mouse_flag"
        i=0
        while [ "$i" -lt 100 ]; do
            if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
                grep -Fq 'ask anything'; then
                break
            fi
            i=$((i + 1))
            sleep 0.05
        done
        tmux send-keys -l -t "$TMUX_SESS" 'go'
        tmux send-keys -t "$TMUX_SESS" Enter
        i=0
        while [ "$i" -lt 100 ]; do
            if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
                grep -Fq '[ Reject ]'; then
                break
            fi
            i=$((i + 1))
            sleep 0.05
        done
    }

    rm -f shell_should_not_exist
    TMUX_SESS="Meong-shell-card-$$"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    tmux new-session -d -s "$TMUX_SESS" -x 90 -y 26 -c "$PWD" \
        "env TERM=xterm-256color LC_ALL=C.UTF-8 LANG=C.UTF-8 \
         MEONG_CONFIG_DIR='$TMP/config' XDG_CACHE_HOME='$TMP/cache' \
         '$BIN_ABS' --url '$URL' --model mock/shell --no-mouse"
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'ask anything'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux send-keys -l -t "$TMUX_SESS" 'go'
    tmux send-keys -t "$TMUX_SESS" Enter
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq '[ Reject ]'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    pane=$(tmux capture-pane -p -t "$TMUX_SESS")
    printf '%s\n' "$pane" | grep -Fq '? shell' \
        || fail "shell card lost its tool row"
    printf '%s\n' "$pane" | grep -Fq 'printf shell-ok' \
        || fail "shell card lost the exact command"
    if printf '%s\n' "$pane" | grep -Fq '[ Always'; then
        fail "shell card offered a session exec grant"
    fi
    tmux send-keys -t "$TMUX_SESS" y
    i=0
    while [ "$i" -lt 200 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'tool said:'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    pane=$(tmux capture-pane -p -t "$TMUX_SESS")
    printf '%s\n' "$pane" | grep -Fq 'tool said:' \
        || fail "shell y did not finish the tool round"
    printf '%s\n' "$pane" | grep -Fq 'shell-ok' \
        || fail "shell y did not run the command"
    ok "shell card allows and runs the exact command"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    TMUX_SESS=""

    TMUX_SESS="Meong-shell-long-$$"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    tmux new-session -d -s "$TMUX_SESS" -x 90 -y 26 -c "$PWD" \
        "env TERM=xterm-256color LC_ALL=C.UTF-8 LANG=C.UTF-8 \
         MEONG_CONFIG_DIR='$TMP/config' XDG_CACHE_HOME='$TMP/cache' \
         '$BIN_ABS' --url '$URL' --model mock/shell-long --no-mouse"
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'ask anything'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux send-keys -l -t "$TMUX_SESS" 'go'
    tmux send-keys -t "$TMUX_SESS" Enter
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq '? shell'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    pane=$(tmux capture-pane -p -t "$TMUX_SESS")
    printf '%s\n' "$pane" | grep -Fq '? shell' \
        || fail "long shell card lost its tool row"
    printf '%s\n' "$pane" | grep -Fq 'TAILMARK' \
        || fail "long shell card hid the command tail"
    if printf '%s\n' "$pane" | grep -Fq 'reject only'; then
        fail "long shell card is reject-only"
    fi
    printf '%s\n' "$pane" | grep -Fq '[ Reject ]' \
        || fail "long shell card lost the reject button"
    if printf '%s\n' "$pane" | grep -Fq '[ Always'; then
        fail "long shell card offered a session exec grant"
    fi
    tmux send-keys -t "$TMUX_SESS" y
    i=0
    while [ "$i" -lt 200 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'tool said:'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    pane=$(tmux capture-pane -p -t "$TMUX_SESS")
    printf '%s\n' "$pane" | grep -Fq '1337' \
        || fail "long shell y did not run the full command"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    TMUX_SESS=""

    TMUX_SESS="Meong-shell-narrow-$$"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    tmux new-session -d -s "$TMUX_SESS" -x 40 -y 12 -c "$PWD" \
        "env TERM=xterm-256color LC_ALL=C.UTF-8 LANG=C.UTF-8 \
         MEONG_CONFIG_DIR='$TMP/config' XDG_CACHE_HOME='$TMP/cache' \
         '$BIN_ABS' --url '$URL' --model mock/shell-long --no-mouse"
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'ask anything'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux send-keys -l -t "$TMUX_SESS" 'go'
    tmux send-keys -t "$TMUX_SESS" Enter
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'reject only'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    pane=$(tmux capture-pane -p -t "$TMUX_SESS")
    printf '%s\n' "$pane" | grep -Fq '? shell' \
        || fail "narrow shell card lost its tool row"
    printf '%s\n' "$pane" | grep -Fq 'reject only' \
        || fail "narrow shell card did not refuse approval"
    printf '%s\n' "$pane" | grep -Fq '[ Reject ]' \
        || fail "narrow shell card lost the reject button"
    if printf '%s\n' "$pane" | grep -Fq 'TAILMARK'; then
        fail "narrow shell card showed bytes it cannot approve"
    fi
    tmux send-keys -t "$TMUX_SESS" y
    sleep 0.3
    pane=$(tmux capture-pane -p -t "$TMUX_SESS")
    if printf '%s\n' "$pane" | grep -Fq 'tool said:'; then
        fail "a truncated shell card accepted y"
    fi
    tmux send-keys -t "$TMUX_SESS" n
    i=0
    while [ "$i" -lt 200 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'tool said:'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    pane=$(tmux capture-pane -p -t "$TMUX_SESS")
    printf '%s\n' "$pane" | grep -Fq 'permission' \
        || fail "narrow shell card n did not deny"
    printf '%s\n' "$pane" | grep -Fq 'denied' \
        || fail "narrow shell card n did not deny"
    ok "truncated shell card wraps in full and stays reject-only when narrow"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    TMUX_SESS=""

    TMUX_SESS="Meong-shell-cancel-$$"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    tmux new-session -d -s "$TMUX_SESS" -x 90 -y 26 -c "$PWD" \
        "env TERM=xterm-256color LC_ALL=C.UTF-8 LANG=C.UTF-8 \
         MEONG_CONFIG_DIR='$TMP/config' XDG_CACHE_HOME='$TMP/cache' \
         '$BIN_ABS' --url '$URL' --model mock/shell-slow --no-mouse"
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'ask anything'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux send-keys -l -t "$TMUX_SESS" 'go'
    tmux send-keys -t "$TMUX_SESS" Enter
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq '[ Reject ]'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux send-keys -t "$TMUX_SESS" y
    sleep 0.5
    tmux send-keys -t "$TMUX_SESS" C-c
    i=0
    while [ "$i" -lt 200 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'tool chain cancelled'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    pane=$(tmux capture-pane -p -t "$TMUX_SESS")
    printf '%s\n' "$pane" | grep -Fq 'tool chain cancelled' \
        || fail "shell ctrl-c did not stop the chain"
    # The RUN row is already open, so the settlement text is on screen
    # without Ctrl-O (which would fold it shut again).
    i=0
    while [ "$i" -lt 200 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'interrupted after it started'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    pane=$(tmux capture-pane -p -t "$TMUX_SESS")
    printf '%s\n' "$pane" | grep -Fq 'interrupted after it started' \
        || fail "cancelled result did not settle as started"
    if printf '%s\n' "$pane" | grep -Fq 'tool said:'; then
        fail "a cancelled shell chain still asked the model"
    fi
    ok "shell ctrl-c cancels the live command and stops the chain"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    TMUX_SESS=""

    shell_card_session mock/shell
    pane=$(tmux capture-pane -p -t "$TMUX_SESS")
    printf '%s\n' "$pane" | grep -Fq '? shell' \
        || fail "enter card lost the shell row"
    if printf '%s\n' "$pane" | grep -Fq '[ Always'; then
        fail "shell card offered Always"
    fi
    tmux send-keys -t "$TMUX_SESS" Enter
    i=0
    while [ "$i" -lt 200 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'permission denied'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    pane=$(tmux capture-pane -p -t "$TMUX_SESS")
    printf '%s\n' "$pane" | grep -Fq 'permission denied' \
        || fail "shell card enter did not reject"
    ok "shell card enter rejects (Reject focused)"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    TMUX_SESS=""

    shell_card_session mock/shell
    tmux send-keys -t "$TMUX_SESS" Escape
    i=0
    while [ "$i" -lt 200 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'permission denied'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    pane=$(tmux capture-pane -p -t "$TMUX_SESS")
    printf '%s\n' "$pane" | grep -Fq 'permission denied' \
        || fail "shell card escape did not reject"
    ok "shell card escape rejects"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    TMUX_SESS=""

    shell_card_session mock/shell
    tmux send-keys -t "$TMUX_SESS" a
    sleep 0.3
    pane=$(tmux capture-pane -p -t "$TMUX_SESS")
    if printf '%s\n' "$pane" | grep -Fq 'tool said:'; then
        fail "shell card a accepted the call"
    fi
    tmux send-keys -t "$TMUX_SESS" n
    i=0
    while [ "$i" -lt 200 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'permission denied'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    pane=$(tmux capture-pane -p -t "$TMUX_SESS")
    printf '%s\n' "$pane" | grep -Fq 'permission denied' \
        || fail "shell card a was not inert"
    ok "shell card a is inert"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    TMUX_SESS=""

    shell_card_session mock/shell mouse
    # 90x26 shell card: Allow spans columns 4-12, row 22 (1-based).
    tmux send-keys -l -t "$TMUX_SESS" "$(printf '\033[<0;8;22M')"
    tmux send-keys -l -t "$TMUX_SESS" "$(printf '\033[<0;8;22m')"
    i=0
    while [ "$i" -lt 200 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'shell-ok'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    pane=$(tmux capture-pane -p -t "$TMUX_SESS")
    printf '%s\n' "$pane" | grep -Fq 'shell-ok' \
        || fail "shell card click Allow did not run"
    ok "shell card click Allow runs"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    TMUX_SESS=""

    rm -f /tmp/meong-gate7c-sig.pid
    shell_card_session mock/shell-slow
    tmux send-keys -t "$TMUX_SESS" y
    i=0
    while [ "$i" -lt 200 ]; do
        if [ -s /tmp/meong-gate7c-sig.pid ]; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    child=$(cat /tmp/meong-gate7c-sig.pid 2>/dev/null || true)
    pane_pid=$(tmux list-panes -t "$TMUX_SESS" -F '#{pane_pid}' | head -1)
    meong_pid=$(pgrep -P "$pane_pid" 2>/dev/null | head -1 || true)
    [ -n "$meong_pid" ] || meong_pid=$pane_pid
    [ -n "$child" ] || fail "SIGTERM: child pid missing"
    [ -n "$meong_pid" ] || fail "SIGTERM: Meong pid missing"
    kill -TERM "$meong_pid" 2>/dev/null || true
    i=0
    while [ "$i" -lt 200 ]; do
        if ! kill -0 "$child" 2>/dev/null; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    if kill -0 "$child" 2>/dev/null; then
        fail "SIGTERM to Meong left the child group alive"
    fi
    ok "SIGTERM to Meong kills the child group"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    TMUX_SESS=""
    rm -f /tmp/meong-gate7c-sig.pid

    rm -f "$TMP/write/new.txt"
    TMUX_SESS="Meong-no-mutate-$$"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    tmux new-session -d -s "$TMUX_SESS" -x 90 -y 26 -c "$PWD" \
        "env TERM=xterm-256color LC_ALL=C.UTF-8 LANG=C.UTF-8 \
         MEONG_CONFIG_DIR='$TMP/config' XDG_CACHE_HOME='$TMP/cache' \
         MEONG_NO_MUTATE=1 \
         '$BIN_ABS' --url '$URL' --model mock/write-create \
         --allow-writes --no-mouse"
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'ask anything'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux send-keys -l -t "$TMUX_SESS" 'go'
    tmux send-keys -t "$TMUX_SESS" Enter
    i=0
    while [ "$i" -lt 200 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'mutation is disabled'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    pane=$(tmux capture-pane -p -t "$TMUX_SESS")
    printf '%s\n' "$pane" | grep -Fq 'mutation is disabled' \
        || fail "no-mutate write did not report the switch"
    if printf '%s\n' "$pane" | grep -Fq '[ Reject ]'; then
        fail "no-mutate opened a permission card"
    fi
    [ ! -e "$TMP/write/new.txt" ] \
        || fail "no-mutate created the target file"
    ok "no-mutate outranks --allow-writes and creates no file"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    TMUX_SESS=""

    printf 'old\n' >"$TMP/write/exists.txt"
    chmod 0640 "$TMP/write/exists.txt"
    TMUX_SESS="Meong-write-overwrite-$$"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    tmux new-session -d -s "$TMUX_SESS" -x 90 -y 26 -c "$PWD" \
        "env TERM=xterm-256color LC_ALL=C.UTF-8 LANG=C.UTF-8 \
         MEONG_CONFIG_DIR='$TMP/config' XDG_CACHE_HOME='$TMP/cache' \
         '$BIN_ABS' --url '$URL' --model mock/write-overwrite --no-mouse"
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'ask anything'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux send-keys -l -t "$TMUX_SESS" 'go'
    tmux send-keys -t "$TMUX_SESS" Enter
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq '[ Reject ]'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    pane=$(tmux capture-pane -p -t "$TMUX_SESS")
    printf '%s\n' "$pane" | grep -Fq '? write' \
        || fail "write overwrite card lost its tool row"
    printf '%s\n' "$pane" | grep -Fq 'overwrite ' \
        || fail "write overwrite card lost the overwrite verb"
    printf '%s\n' "$pane" | grep -Fq '4 B -> 4 B' \
        || fail "write overwrite card lost old -> new bytes"
    printf '%s\n' "$pane" | grep -Fq '| new' \
        || fail "write overwrite card lost the content sample"
    tmux send-keys -t "$TMUX_SESS" n
    i=0
    while [ "$i" -lt 200 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'permission denied'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    pane=$(tmux capture-pane -p -t "$TMUX_SESS")
    printf '%s\n' "$pane" | grep -Fq 'permission denied' \
        || fail "write overwrite n did not deny the call"
    printf 'old\n' >"$TMP/write/expected"
    cmp -s "$TMP/write/exists.txt" "$TMP/write/expected" \
        || fail "write overwrite n changed the file"
    [ "$(stat -c %a "$TMP/write/exists.txt")" = "640" ] \
        || fail "write overwrite n changed the mode"
    ok "write overwrite card denies without changing bytes or mode"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    TMUX_SESS=""

    printf 'old\n' >"$TMP/write/exists.txt"
    chmod 0640 "$TMP/write/exists.txt"
    TMUX_SESS="Meong-write-esc-$$"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    tmux new-session -d -s "$TMUX_SESS" -x 90 -y 26 -c "$PWD" \
        "env TERM=xterm-256color LC_ALL=C.UTF-8 LANG=C.UTF-8 \
         MEONG_CONFIG_DIR='$TMP/config' XDG_CACHE_HOME='$TMP/cache' \
         '$BIN_ABS' --url '$URL' --model mock/write-overwrite --no-mouse"
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'ask anything'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux send-keys -l -t "$TMUX_SESS" 'go'
    tmux send-keys -t "$TMUX_SESS" Enter
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq '[ Reject ]'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux send-keys -t "$TMUX_SESS" Escape
    i=0
    while [ "$i" -lt 200 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'permission denied'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    pane=$(tmux capture-pane -p -t "$TMUX_SESS")
    printf '%s\n' "$pane" | grep -Fq 'permission denied' \
        || fail "write overwrite Escape did not deny the call"
    printf 'old\n' >"$TMP/write/expected"
    cmp -s "$TMP/write/exists.txt" "$TMP/write/expected" \
        || fail "write overwrite Escape changed the file"
    [ "$(stat -c %a "$TMP/write/exists.txt")" = "640" ] \
        || fail "write overwrite Escape changed the mode"
    ok "write overwrite card rejects on Escape"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    TMUX_SESS=""

    printf 'old\n' >"$TMP/write/exists.txt"
    TMUX_SESS="Meong-write-existing-$$"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    tmux new-session -d -s "$TMUX_SESS" -x 90 -y 26 -c "$PWD" \
        "env TERM=xterm-256color LC_ALL=C.UTF-8 LANG=C.UTF-8 \
         MEONG_CONFIG_DIR='$TMP/config' XDG_CACHE_HOME='$TMP/cache' \
         '$BIN_ABS' --url '$URL' --model mock/write-existing --no-mouse"
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'ask anything'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux send-keys -l -t "$TMUX_SESS" 'go'
    tmux send-keys -t "$TMUX_SESS" Enter
    i=0
    while [ "$i" -lt 200 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'already exists'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    pane=$(tmux capture-pane -p -t "$TMUX_SESS")
    printf '%s\n' "$pane" | grep -Fq 'already exists' \
        || fail "write without overwrite did not refuse"
    if printf '%s\n' "$pane" | grep -Fq '[ Reject ]'; then
        fail "write without overwrite opened a card"
    fi
    printf 'old\n' >"$TMP/write/expected"
    cmp -s "$TMP/write/exists.txt" "$TMP/write/expected" \
        || fail "write without overwrite changed the file"
    ok "write without overwrite refuses with no card"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    TMUX_SESS=""

    TMUX_SESS="Meong-write-narrow-$$"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    tmux new-session -d -s "$TMUX_SESS" -x 40 -y 12 -c "$PWD" \
        "env TERM=xterm-256color LC_ALL=C.UTF-8 LANG=C.UTF-8 \
         MEONG_CONFIG_DIR='$TMP/config' XDG_CACHE_HOME='$TMP/cache' \
         '$BIN_ABS' --url '$URL' --model mock/write-long --no-mouse"
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'ask anything'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux send-keys -l -t "$TMUX_SESS" 'go'
    tmux send-keys -t "$TMUX_SESS" Enter
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq '[ Reject ]'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    pane=$(tmux capture-pane -p -t "$TMUX_SESS")
    printf '%s\n' "$pane" | grep -Fq 'create ' \
        || fail "narrow write card lost the create verb"
    printf '%s\n' "$pane" | grep -Fq 'more lines' \
        || fail "narrow write card hid content without a marker"
    ok "write card falls back to an honest marker at 40x12"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    TMUX_SESS=""

