# Tmux screen checks 4/4: pet narrow, slash menu, cache migration, error window -- sourced by tests/test.sh (same shell), not run directly.
    TMUX_SESS="Meong-pet-narrow-$$"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    tmux new-session -d -s "$TMUX_SESS" -x 44 -y 22 \
        "env TERM=xterm-256color LC_ALL=C.UTF-8 LANG=C.UTF-8 \
         MEONG_CONFIG_DIR='$TMP/config' XDG_CACHE_HOME='$TMP/cache' \
         '$BIN_ABS' --url '$URL' --model mock/plain"
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'ask anything'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux send-keys -l -t "$TMUX_SESS" "$(printf '\033[<0;3;1M')"
    tmux send-keys -l -t "$TMUX_SESS" "$(printf '\033[<0;3;1m')"
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq '( ^.^ )'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    pane=$(tmux capture-pane -p -t "$TMUX_SESS")
    printf '%s\n' "$pane" | grep -Fq '( ^.^ )' \
        || fail "pet card did not open on a narrow terminal"
    printf '%s\n' "$pane" | grep -Eq 'dielus +1x' \
        || fail "narrow pet card clipped the pet counter"
    printf '%s\n' "$pane" | grep -Fq 'mood' \
        || fail "narrow pet card clipped the mood line"
    printf '%s\n' "$pane" | grep -Fq 'model' \
        || fail "narrow pet card clipped the model line"
    printf '%s\n' "$pane" | grep -Fq 'purrr' \
        || fail "narrow pet card clipped the reaction"

    tmux resize-window -t "$TMUX_SESS" -x 36 -y 10
    sleep 0.4
    pane=$(tmux capture-pane -p -t "$TMUX_SESS")
    header=$(printf '%s\n' "$pane" | head -1)
    case "$header" in
        " $cat_icon Meong  |  "*) ;;
        *) fail "36-column header lost the cat brand" ;;
    esac
    tmux capture-pane -p -t "$TMUX_SESS" | tail -1 |
        grep -Fq 'mock/plain' || fail "36-column footer lost the model id"
    printf '%s\n' "$pane" | grep -Fq '( ^.^ )' \
        || fail "pet card vanished at 36x10"
    printf '%s\n' "$pane" | grep -Eq 'dielus +1x' \
        || fail "pet card lost its counter at 36x10"
    ok "pet card fits 44x22 and 36x10 terminals"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    TMUX_SESS=""

    TMUX_SESS="Meong-reasononly-$$"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    tmux new-session -d -s "$TMUX_SESS" -x 110 -y 40 \
        "env TERM=xterm-256color LC_ALL=C.UTF-8 LANG=C.UTF-8 \
         MEONG_CONFIG_DIR='$TMP/config' XDG_CACHE_HOME='$TMP/cache' \
         '$BIN_ABS' --url '$URL' --model mock/reasononly --no-mouse"
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'ask anything'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux send-keys -l -t "$TMUX_SESS" 'hello'
    tmux send-keys -t "$TMUX_SESS" Enter
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'tok |'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    sleep 0.2
    pane=$(tmux capture-pane -p -t "$TMUX_SESS")
    printf '%s\n' "$pane" | grep -Fq '○ thinking ▾' \
        || fail "reasoning-only reply folded its only content"
    printf '%s\n' "$pane" | grep -Fq 'First pass:' \
        || fail "reasoning-only reply lost its first line"
    printf '%s\n' "$pane" | grep -Fq -- '- alpha beta gamma delta' \
        || fail "reasoning-only reply lost its list item"
    printf '%s\n' "$pane" | grep -Fq '╰─ last thought' \
        || fail "reasoning close did not land on the last line"
    first_row=$(printf '%s\n' "$pane" | grep -n 'First pass:' |
        cut -d: -f1 | head -1)
    bullet_row=$(printf '%s\n' "$pane" |
        grep -n -- '- alpha beta gamma delta' | cut -d: -f1 | head -1)
    [ $((bullet_row - first_row)) -eq 2 ] \
        || fail "reasoning paragraph break collapsed"
    if printf '%s\n' "$pane" | grep -Fq '## Plan'; then
        fail "ATX marker leaked into the reasoning view"
    fi
    printf '%s\n' "$pane" | grep -Fq 'Plan' \
        || fail "reasoning heading text disappeared"
    ok "reasoning-only reply stays unfolded and structured"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    TMUX_SESS=""

    TMUX_SESS="Meong-slash-$$"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    tmux new-session -d -s "$TMUX_SESS" -x 110 -y 40 \
        "env TERM=xterm-256color LC_ALL=C.UTF-8 LANG=C.UTF-8 \
         MEONG_CONFIG_DIR='$TMP/config' XDG_CACHE_HOME='$TMP/cache' \
         '$BIN_ABS' --url '$URL' --model mock/plain --no-mouse"
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'ask anything'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux send-keys -t "$TMUX_SESS" Tab
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'choose a model'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux send-keys -t "$TMUX_SESS" F1
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq '( ^.^ )'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    pane=$(tmux capture-pane -p -t "$TMUX_SESS")
    printf '%s\n' "$pane" | grep -Fq '( ^.^ )' \
        || fail "f1 did not open the pet card"
    if printf '%s\n' "$pane" | grep -Fq 'choose a model'; then
        fail "f1 left the model picker open under the pet card"
    fi
    tmux send-keys -t "$TMUX_SESS" Escape
    i=0
    while [ "$i" -lt 100 ]; do
        if ! tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq '( ^.^ )'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    pane=$(tmux capture-pane -p -t "$TMUX_SESS")
    if printf '%s\n' "$pane" | grep -Fq '( ^.^ )'; then
        fail "escape did not close the pet card"
    fi
    if printf '%s\n' "$pane" | grep -Fq 'choose a model'; then
        fail "the picker came back after closing the pet card"
    fi
    if ! printf '%s\n' "$pane" | grep -Fq 'ask anything'; then
        fail "closing the pet card leaked a character into the composer"
    fi
    ok "f1 pets Meong over the picker without swallowing keys"

    tmux send-keys -l -t "$TMUX_SESS" '/'
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'pick a model, or switch directly'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    pane=$(tmux capture-pane -p -t "$TMUX_SESS")
    for cmd in /model /models /system /clear /retry /help /quit; do
        printf '%s\n' "$pane" | grep -Fq "$cmd" \
            || fail "slash menu is missing $cmd"
    done
    menu_line=$(printf '%s\n' "$pane" |
        grep -n 'pick a model, or switch directly' | head -1 | cut -d: -f1)
    box_line=$(printf '%s\n' "$pane" | grep -n '^ ┌' | tail -1 | cut -d: -f1)
    [ -n "$menu_line" ] && [ -n "$box_line" ] &&
        [ "$menu_line" -lt "$box_line" ] \
        || fail "slash menu is not above the composer"
    ok "slash menu lists commands above the composer"

    tmux send-keys -t "$TMUX_SESS" Down
    tmux send-keys -t "$TMUX_SESS" Down
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq '› /system'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux capture-pane -p -t "$TMUX_SESS" | grep -Fq '› /system' \
        || fail "down did not focus /system"
    tmux send-keys -t "$TMUX_SESS" Enter
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq '❯ /system'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    pane=$(tmux capture-pane -p -t "$TMUX_SESS")
    printf '%s\n' "$pane" | grep -Fq '❯ /system' \
        || fail "enter did not complete /system into the composer"
    if printf '%s\n' "$pane" | grep -Fq 'pick a model, or switch directly'; then
        fail "slash menu stayed open after completion"
    fi
    tmux send-keys -l -t "$TMUX_SESS" 'off'
    tmux send-keys -t "$TMUX_SESS" Enter
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'system prompt cleared'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux capture-pane -p -t "$TMUX_SESS" | grep -Fq 'system prompt cleared' \
        || fail "completed /system did not accept its argument"
    ok "slash menu focus and enter completion"

    tmux send-keys -l -t "$TMUX_SESS" '/cl'
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq '/clear       forget the conversation'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux capture-pane -p -t "$TMUX_SESS" |
        grep -Fq '/clear       forget the conversation' \
        || fail "typing /cl did not filter to /clear"
    tmux send-keys -t "$TMUX_SESS" Enter
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq '❯ /clear'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux capture-pane -p -t "$TMUX_SESS" | grep -Fq '❯ /clear' \
        || fail "enter did not complete /cl to /clear"
    tmux send-keys -t "$TMUX_SESS" Enter
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'talk to anything behind PAIG'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux capture-pane -p -t "$TMUX_SESS" |
        grep -Fq 'talk to anything behind PAIG' \
        || fail "completed /clear did not run"
    ok "slash filter narrows and enter completes"

    tmux send-keys -l -t "$TMUX_SESS" '/'
    sleep 0.3
    tmux send-keys -t "$TMUX_SESS" Escape
    sleep 0.3
    if tmux capture-pane -p -t "$TMUX_SESS" |
        grep -Fq 'pick a model, or switch directly'; then
        fail "escape did not close the slash menu"
    fi
    tmux send-keys -t "$TMUX_SESS" C-u
    tmux send-keys -l -t "$TMUX_SESS" '/he'
    sleep 0.3
    tmux send-keys -t "$TMUX_SESS" Tab
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq '❯ /help'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux capture-pane -p -t "$TMUX_SESS" | grep -Fq '❯ /help' \
        || fail "tab did not complete /he to /help"
    tmux send-keys -t "$TMUX_SESS" Enter
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'Meong | help'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux capture-pane -p -t "$TMUX_SESS" | grep -Fq 'Meong | help' \
        || fail "tab completion did not run /help"
    tmux send-keys -t "$TMUX_SESS" q
    tmux send-keys -l -t "$TMUX_SESS" '/help'
    sleep 0.3
    tmux send-keys -t "$TMUX_SESS" Enter
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'Meong | help'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux capture-pane -p -t "$TMUX_SESS" | grep -Fq 'Meong | help' \
        || fail "an exact command plus enter no longer runs"
    ok "slash menu escape, tab, and exact-command enter"

    tmux send-keys -t "$TMUX_SESS" q
    tmux send-keys -l -t "$TMUX_SESS" '/quit'
    tmux send-keys -t "$TMUX_SESS" Enter
    i=0
    while [ "$i" -lt 100 ]; do
        if ! tmux has-session -t "$TMUX_SESS" 2>/dev/null; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux has-session -t "$TMUX_SESS" 2>/dev/null \
        && fail "slash /quit did not exit Meong"
    ok "slash menu /quit exits"
    TMUX_SESS=""

    TMUX_SESS="Meong-slash-cancel-$$"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    tmux new-session -d -s "$TMUX_SESS" -x 110 -y 40 \
        "env TERM=xterm-256color LC_ALL=C.UTF-8 LANG=C.UTF-8 \
         MEONG_CONFIG_DIR='$TMP/config' XDG_CACHE_HOME='$TMP/cache' \
         '$BIN_ABS' --url '$URL' --model mock/slow --no-mouse"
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
            grep -Eq '^  . [0-9]+\.[0-9]+s +[^ ]+ ch'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux send-keys -l -t "$TMUX_SESS" '/'
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'pick a model, or switch directly'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux send-keys -t "$TMUX_SESS" C-c
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'stopped'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux capture-pane -p -t "$TMUX_SESS" | grep -Fq 'stopped' \
        || fail "ctrl-c was swallowed by the slash menu while streaming"
    ok "ctrl-c still cancels while the slash menu is open"
    tmux send-keys -t "$TMUX_SESS" C-u
    tmux send-keys -l -t "$TMUX_SESS" '/quit'
    tmux send-keys -t "$TMUX_SESS" Enter
    i=0
    while [ "$i" -lt 100 ]; do
        if ! tmux has-session -t "$TMUX_SESS" 2>/dev/null; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux has-session -t "$TMUX_SESS" 2>/dev/null \
        && fail "cancel slash session did not exit"
    TMUX_SESS=""

    TMUX_SESS="Meong-slash-short-$$"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    tmux new-session -d -s "$TMUX_SESS" -x 40 -y 12 \
        "env TERM=xterm-256color LC_ALL=C.UTF-8 LANG=C.UTF-8 \
         MEONG_CONFIG_DIR='$TMP/config' XDG_CACHE_HOME='$TMP/cache' \
         '$BIN_ABS' --url '$URL' --model mock/plain --no-mouse"
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'ask anything'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux send-keys -l -t "$TMUX_SESS" '/'
    sleep 0.3
    if tmux capture-pane -p -t "$TMUX_SESS" |
        grep -Fq 'pick a model, or switch directly'; then
        fail "slash menu was drawn over the composer on a short terminal"
    fi
    tmux send-keys -t "$TMUX_SESS" Enter
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'unknown command'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    pane=$(tmux capture-pane -p -t "$TMUX_SESS")
    printf '%s\n' "$pane" | grep -Fq 'unknown command' \
        || fail "enter on a hidden slash menu did not submit"
    if printf '%s\n' "$pane" | grep -Fq '❯ /model'; then
        fail "a hidden slash menu still completed the composer"
    fi
    ok "slash menu stays hidden when the terminal is too short"

    tmux resize-window -t "$TMUX_SESS" -x 110 -y 40
    tmux send-keys -t "$TMUX_SESS" C-l
    tmux send-keys -l -t "$TMUX_SESS" '/clear'
    tmux send-keys -t "$TMUX_SESS" Enter
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'ask anything'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux send-keys -l -t "$TMUX_SESS" '/'
    sleep 0.3
    tmux resize-window -t "$TMUX_SESS" -x 34 -y 20
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'terminal too small'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux send-keys -H -t "$TMUX_SESS" 1b 4f 4d
    sleep 0.5
    tmux resize-window -t "$TMUX_SESS" -x 110 -y 40
    tmux send-keys -t "$TMUX_SESS" C-l
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'unknown command'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    pane=$(tmux capture-pane -p -t "$TMUX_SESS")
    printf '%s\n' "$pane" | grep -Fq 'unknown command' \
        || fail "keypad enter below the draw minimum did not submit"
    if printf '%s\n' "$pane" | grep -Fq '❯ /model'; then
        fail "hidden slash menu completed the composer at 34 columns"
    fi
    ok "slash menu follows the draw minimum at 34 columns"

    tmux send-keys -l -t "$TMUX_SESS" '/quit'
    tmux send-keys -t "$TMUX_SESS" Enter
    i=0
    while [ "$i" -lt 100 ]; do
        if ! tmux has-session -t "$TMUX_SESS" 2>/dev/null; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux has-session -t "$TMUX_SESS" 2>/dev/null \
        && fail "short slash session did not exit"
    TMUX_SESS=""

    LEGACY="$TMP/legacy-cache"
    mkdir -p "$LEGACY"
    printf 'mock/plain\nmock/split\n' >"$LEGACY/models"
    TMUX_SESS="Meong-legacy-$$"
    tmux new-session -d -s "$TMUX_SESS" -x 110 -y 40 \
        "env TERM=xterm-256color LC_ALL=C.UTF-8 LANG=C.UTF-8 \
         MEONG_CACHE_DIR='$LEGACY' \
         '$BIN_ABS' --url '$URL' --model mock/split"
    i=0
    while [ "$i" -lt 200 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'mock/split'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    head -1 "$LEGACY/models" | grep -Fq '#meong-models-v3' \
        || fail "legacy cache was not migrated to v3"
    click_rc 40 5
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Eq 'provider +mock'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux capture-pane -p -t "$TMUX_SESS" | grep -Eq 'context +131,072' \
        || fail "legacy cache migration did not load capabilities"
    ok "legacy model cache migrates to v3 with capabilities"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    TMUX_SESS=""

    V2CACHE="$TMP/v2-cache"
    mkdir -p "$V2CACHE"
    printf '#meong-models-v2\nmock/plain\t-1\t-1\t-1\t-1\t-1\t-1\t-1\t-1\nmock/split\t131072\t65536\t-1\t1\t0\t1\t0\t0\n' \
        >"$V2CACHE/models"
    TMUX_SESS="Meong-v2-$$"
    tmux new-session -d -s "$TMUX_SESS" -x 110 -y 40 \
        "env TERM=xterm-256color LC_ALL=C.UTF-8 LANG=C.UTF-8 \
         MEONG_CACHE_DIR='$V2CACHE' \
         '$BIN_ABS' --url '$URL' --model mock/split"
    i=0
    while [ "$i" -lt 200 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'mock/split'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    head -1 "$V2CACHE/models" | grep -Fq '#meong-models-v3' \
        || fail "v2 cache was not migrated to v3"
    click_rc 40 5
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Eq 'provider +mock'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux capture-pane -p -t "$TMUX_SESS" |
        grep -Fq '~ models.dev estimate for missing fields' \
        || fail "v2 cache migration did not load enriched capabilities"
    ok "v2 model cache migrates to v3 with estimates"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    TMUX_SESS=""

    TMUX_SESS="Meong-errorwin-$$"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    tmux new-session -d -s "$TMUX_SESS" -x 110 -y 40 \
        "env TERM=xterm-256color LC_ALL=C.UTF-8 LANG=C.UTF-8 \
         MEONG_CONFIG_DIR='$TMP/config' XDG_CACHE_HOME='$TMP/cache' \
         '$BIN_ABS' --url '$URL' --model mock/flaky-tmux"
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'ask anything'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux send-keys -l -t "$TMUX_SESS" 'hello'
    tmux send-keys -t "$TMUX_SESS" Enter
    i=0
    while [ "$i" -lt 200 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'request failed'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    pane=$(tmux capture-pane -p -t "$TMUX_SESS")
    printf '%s\n' "$pane" | grep -Fq 'request failed' \
        || fail "a failed request did not open the error window"
    printf '%s\n' "$pane" | grep -Fq 'mock flaky failure' \
        || fail "error window lost the gateway message"
    printf '%s\n' "$pane" | grep -Fq 'retry' \
        || fail "error window lost the retry choice"
    printf '%s\n' "$pane" | grep -Fq 'close' \
        || fail "error window lost the close choice"
    ok "a failed request opens a window with retry and close"

    tmux capture-pane -e -p -t "$TMUX_SESS" >"$TMP/errorwin.ansi"
    python3 tests/python/panel_attr.py "$TMP/errorwin.ansi" 'error window' \
        || fail "error window background"
    ok "error window has a solid background"

    row=$(tmux capture-pane -p -t "$TMUX_SESS" |
        grep -n 'retry' | head -1 | cut -d: -f1)
    [ -n "$row" ] || fail "error window retry row not found"
    click_rc "$row" 30
    i=0
    while [ "$i" -lt 200 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'recovered after retry'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux capture-pane -p -t "$TMUX_SESS" |
        grep -Fq 'recovered after retry' \
        || fail "clicking retry did not replay the failed request"
    ok "clicking retry replays the failed request"

    tmux send-keys -l -t "$TMUX_SESS" '/quit'
    tmux send-keys -t "$TMUX_SESS" Enter
    i=0
    while [ "$i" -lt 100 ]; do
        if ! tmux has-session -t "$TMUX_SESS" 2>/dev/null; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux has-session -t "$TMUX_SESS" 2>/dev/null \
        && fail "error window session did not exit"
    TMUX_SESS=""

    TMUX_SESS="Meong-errornoinline-$$"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    tmux new-session -d -s "$TMUX_SESS" -x 110 -y 40 \
        "env TERM=xterm-256color LC_ALL=C.UTF-8 LANG=C.UTF-8 \
         MEONG_CONFIG_DIR='$TMP/config' XDG_CACHE_HOME='$TMP/cache' \
         '$BIN_ABS' --url '$URL' --model mock/error200 --no-mouse"
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'ask anything'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux send-keys -l -t "$TMUX_SESS" 'hello'
    tmux send-keys -t "$TMUX_SESS" Enter
    i=0
    while [ "$i" -lt 200 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'request failed'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux send-keys -t "$TMUX_SESS" Escape
    i=0
    while [ "$i" -lt 100 ]; do
        if ! tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'request failed'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    pane=$(tmux capture-pane -p -t "$TMUX_SESS")
    printf '%s\n' "$pane" | grep -Fq '◑ hello' \
        || fail "closing the error window dropped the user turn"
    if printf '%s\n' "$pane" | grep -Fq 'mock says no'; then
        fail "the closed error window left an inline error row"
    fi
    ok "closing the error window leaves no inline error row"
    tmux send-keys -l -t "$TMUX_SESS" '/quit'
    tmux send-keys -t "$TMUX_SESS" Enter
    i=0
    while [ "$i" -lt 100 ]; do
        if ! tmux has-session -t "$TMUX_SESS" 2>/dev/null; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux has-session -t "$TMUX_SESS" 2>/dev/null \
        && fail "inline-error session did not exit"
    TMUX_SESS=""
