# Tmux screen checks 1/4: gap session, picker, help, composer -- sourced by tests/test.sh (same shell), not run directly.
    BIN_ABS=$(readlink -f "$BIN")
    TMUX_SESS="Meong-gap-$$"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    tmux new-session -d -s "$TMUX_SESS" -x 110 -y 40 -c "$PWD" \
        "env TERM=xterm-256color LC_ALL=C.UTF-8 LANG=C.UTF-8 \
         MEONG_CONFIG_DIR='$TMP/config' XDG_CACHE_HOME='$TMP/cache' \
         '$BIN_ABS' --url '$URL' --model mock/split --no-mouse"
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
    for needle in 'Hello, Meong' '🌊🐟' 'int x = 1;' 'ctx <1%'; do
        i=0
        while [ "$i" -lt 100 ]; do
            if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
                grep -Fq "$needle"; then
                break
            fi
            i=$((i + 1))
            sleep 0.05
        done
        tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq "$needle" || fail "streamed reply missing: $needle"
    done
    ok "streamed reply rendered on screen"
    tmux capture-pane -p -t "$TMUX_SESS" | grep -Fq 'enter send | ? help' \
        || fail "idle footer lost the help hint"
    if tmux capture-pane -p -t "$TMUX_SESS" | grep -Fq 'tab models'; then
        fail "idle footer still advertises the old tab hint"
    fi
    ok "footer uses pipes and the ? help hint"
    tmux send-keys -l -t "$TMUX_SESS" 'aku'
    found=0
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq '❯ aku'; then
            found=1
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    [ "$found" = 1 ] || fail "input text is glued to the prompt"
    ok "prompt gap before input text (tmux screen)"

    tmux send-keys -t "$TMUX_SESS" C-u
    tmux send-keys -l -t "$TMUX_SESS" '/model'
    tmux send-keys -t "$TMUX_SESS" Enter
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'choose a model'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux capture-pane -e -p -t "$TMUX_SESS" >"$TMP/panel.ansi"
    tmux capture-pane -p -t "$TMUX_SESS" | grep -Fq '┌── choose a model' \
        || fail "picker corners are not square"
    ok "picker uses grid corners"
    python3 tests/python/panel_attr.py "$TMP/panel.ansi" 'empty filter' \
        || fail "picker background (empty filter)"
    tmux send-keys -l -t "$TMUX_SESS" 'mock'
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'filter mock'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux capture-pane -e -p -t "$TMUX_SESS" >"$TMP/panel.ansi"
    python3 tests/python/panel_attr.py "$TMP/panel.ansi" 'typed filter' \
        || fail "picker background (typed filter)"
    tmux send-keys -t "$TMUX_SESS" BSpace
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'filter moc'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux capture-pane -p -t "$TMUX_SESS" | grep -Fq 'filter moc' \
        || fail "picker filter ignores backspace"
    ok "picker filter backspace"
    tmux send-keys -l -t "$TMUX_SESS" 'zzz'
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'no matches'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux capture-pane -e -p -t "$TMUX_SESS" >"$TMP/panel.ansi"
    python3 tests/python/panel_attr.py "$TMP/panel.ansi" 'no matches' \
        || fail "picker background (no matches)"
    tmux send-keys -t "$TMUX_SESS" Escape
    ok "picker panel has a solid background"

    tmux send-keys -l -t "$TMUX_SESS" '/help'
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
    tmux capture-pane -e -p -t "$TMUX_SESS" >"$TMP/panel.ansi"
    python3 tests/python/panel_attr.py "$TMP/panel.ansi" 'help panel' \
        || fail "help panel background"
    ok "help panel has a solid background"

    tmux send-keys -t "$TMUX_SESS" q
    tmux send-keys -t "$TMUX_SESS" C-u
    tmux send-keys -l -t "$TMUX_SESS" '/model mock/slow'
    tmux send-keys -t "$TMUX_SESS" Enter
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'model mock/slow'; then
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
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq '◑ go'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux capture-pane -p -t "$TMUX_SESS" | grep -Fq '◑ go' \
        || fail "user role icon is not inline with the prompt"
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq '✦ slow'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux capture-pane -p -t "$TMUX_SESS" | grep -Fq '✦ slow' \
        || fail "assistant role icon is not inline with the reply"
    ok "chat uses inline role icons without labels"
    tmux send-keys -l -t "$TMUX_SESS" 'sec'
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq '❯ sec'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux capture-pane -p -t "$TMUX_SESS" | grep -Fq '❯ sec' \
        || fail "composer rejected typing while streaming"
    tmux capture-pane -p -t "$TMUX_SESS" |
        grep -Eq '^  . [0-9]+\.[0-9]+s +[^ ]+ ch' \
        || fail "stream ended before the queued prompt was entered"
    tmux send-keys -l -t "$TMUX_SESS" 'ond'
    tmux send-keys -t "$TMUX_SESS" Enter
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'queue ↓'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    pane=$(tmux capture-pane -p -t "$TMUX_SESS")
    gen_line=$(printf '%s\n' "$pane" | grep -nE ' ch$' | head -1 |
        cut -d: -f1)
    label_line=$(printf '%s\n' "$pane" | grep -n 'queue ↓' | head -1 |
        cut -d: -f1)
    prompt_line=$(printf '%s\n' "$pane" | grep -n '^    second' | head -1 |
        cut -d: -f1)
    box_line=$(printf '%s\n' "$pane" | grep -n '^ ┌' | tail -1 | cut -d: -f1)
    [ -n "$gen_line" ] && [ -n "$label_line" ] && [ -n "$prompt_line" ] &&
        [ -n "$box_line" ] || fail "streaming status lines are missing"
    [ "$gen_line" -lt "$box_line" ] \
        || fail "status line is not above the composer"
    [ "$label_line" -eq $((gen_line + 1)) ] \
        || fail "queue label is not directly under the status line"
    [ "$prompt_line" -eq $((gen_line + 2)) ] \
        || fail "queued prompt is not directly under the queue label"
    [ "$prompt_line" -lt "$box_line" ] \
        || fail "queued prompt is not above the composer"
    ok "composer stays editable, queue sits above the box"
    tmux send-keys -t "$TMUX_SESS" C-c
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    TMUX_SESS=""

    TMUX_SESS="Meong-effort-$$"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    tmux new-session -d -s "$TMUX_SESS" -x 110 -y 40 -c "$PWD" \
        "env TERM=xterm-256color LC_ALL=C.UTF-8 LANG=C.UTF-8 \
         MEONG_CONFIG_DIR='$TMP/config-effort' \
         XDG_CACHE_HOME='$TMP/cache-effort' \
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
    tmux send-keys -l -t "$TMUX_SESS" '/model'
    tmux send-keys -t "$TMUX_SESS" Enter
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'choose a model'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux send-keys -l -t "$TMUX_SESS" 'effort'
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'filter effort'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux send-keys -t "$TMUX_SESS" Enter
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'choose thinking effort'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux capture-pane -p -t "$TMUX_SESS" |
        grep -Fq 'choose thinking effort' \
        || fail "picking a model did not open the effort picker"
    tmux capture-pane -p -t "$TMUX_SESS" | grep -Fq 'default' \
        || fail "effort picker lost the default row"
    tmux send-keys -t "$TMUX_SESS" Down Down Down Down
    tmux send-keys -t "$TMUX_SESS" Enter
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'thinking effort high'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux capture-pane -p -t "$TMUX_SESS" | grep -Fq 'thinking effort high' \
        || fail "effort picker did not apply high"
    tmux send-keys -l -t "$TMUX_SESS" 'hello'
    tmux send-keys -t "$TMUX_SESS" Enter
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'effort=high'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux capture-pane -p -t "$TMUX_SESS" | grep -Fq 'effort=high' \
        || fail "TUI request omitted reasoning_effort"
    tmux send-keys -l -t "$TMUX_SESS" '/effort'
    tmux send-keys -t "$TMUX_SESS" Enter
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'choose thinking effort'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux send-keys -t "$TMUX_SESS" Escape
    i=0
    while [ "$i" -lt 100 ]; do
        if ! tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'choose thinking effort'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    if tmux capture-pane -p -t "$TMUX_SESS" |
        grep -Fq 'choose thinking effort'; then
        fail "escape did not close the effort picker"
    fi
    tmux send-keys -l -t "$TMUX_SESS" '/effort medium'
    tmux send-keys -t "$TMUX_SESS" Enter
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'thinking effort medium'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux capture-pane -p -t "$TMUX_SESS" | grep -Fq 'thinking effort medium' \
        || fail "/effort level did not apply directly"
    tmux send-keys -t "$TMUX_SESS" F2
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Eq '│  effort +medium'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    pane=$(tmux capture-pane -p -t "$TMUX_SESS")
    printf '%s\n' "$pane" | grep -Eq '│  effort +medium' \
        || fail "model card does not show the thinking effort"
    printf '%s\n' "$pane" | grep -Fq 'reasoning' \
        || fail "model card lost its capability rows"
    ok "effort: model picker chains into the effort picker"
    tmux send-keys -t "$TMUX_SESS" Escape
    sleep 0.2
    tmux capture-pane -e -p -t "$TMUX_SESS" >"$TMP/footer.ansi"
    python3 - "$TMP/footer.ansi" <<'PY' || fail "footer effort label"
import sys
sys.path.insert(0, "tests/python")
from panel_attr import cells

rows = cells(open(sys.argv[1], encoding="utf-8").read())
line = next(row for row in reversed(rows) if row)
text = "".join(ch for ch, _, _ in line)
mi = text.find("mock/effort")
ei = text.find("medium")
if mi < 0 or ei < 0:
    sys.exit(f"footer text: {text!r}")
if ei <= mi:
    sys.exit("footer effort is not after the model")
if line[mi][1] != 154:
    sys.exit(f"footer model fg={line[mi][1]}, want 154")
if line[ei][1] != 208:
    sys.exit(f"footer effort fg={line[ei][1]}, want 208")
print(f"footer: model fg=154, effort fg=208, text={text!r}")
PY
    ok "footer shows the effort in orange next to the model"
    footer=$(tmux capture-pane -p -t "$TMUX_SESS" | tail -1)
    ex=$(printf '%s\n' "$footer" | awk '{print index($0,"medium")}')
    [ "$ex" -gt 0 ] || fail "footer effort label is missing"
    rows=$(tmux display-message -p -t "$TMUX_SESS" '#{pane_height}')
    tmux send-keys -l -t "$TMUX_SESS" \
        "$(printf '\033[<0;%d;%dM' "$ex" "$rows")"
    tmux send-keys -l -t "$TMUX_SESS" \
        "$(printf '\033[<0;%d;%dm' "$ex" "$rows")"
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'choose thinking effort'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    pane=$(tmux capture-pane -p -t "$TMUX_SESS")
    printf '%s\n' "$pane" | grep -Fq 'choose thinking effort' \
        || fail "clicking the footer effort did not open the picker"
    printf '%s\n' "$pane" | grep -Eq '› medium' \
        || fail "clicking the footer effort lost the current level"
    tmux send-keys -t "$TMUX_SESS" Escape
    ok "clicking the footer effort opens the effort picker"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    TMUX_SESS=""

    TMUX_SESS="Meong-cache-$$"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    tmux new-session -d -s "$TMUX_SESS" -x 110 -y 40 \
        "env TERM=xterm-256color LC_ALL=C.UTF-8 LANG=C.UTF-8 \
         MEONG_CONFIG_DIR='$TMP/config' XDG_CACHE_HOME='$TMP/cache' \
         '$BIN_ABS' --url '$URL' --model mock/cache --no-mouse"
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
            grep -Fq 'cache 71%'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux capture-pane -p -t "$TMUX_SESS" | grep -Fq 'cache 71%' \
        || fail "footer did not show the cached-token ratio"
    ok "footer shows the cache hit ratio"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    TMUX_SESS=""

    TMUX_SESS="Meong-cache-narrow-$$"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    tmux new-session -d -s "$TMUX_SESS" -x 40 -y 20 \
        "env TERM=xterm-256color LC_ALL=C.UTF-8 LANG=C.UTF-8 \
         MEONG_CONFIG_DIR='$TMP/config' XDG_CACHE_HOME='$TMP/cache' \
         '$BIN_ABS' --url '$URL' --model mock/cache --no-mouse"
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
            tail -2 | head -1 | grep -Fq 'ctx '; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    narrow=$(tmux capture-pane -p -t "$TMUX_SESS" | tail -2 | head -1)
    printf '%s\n' "$narrow" | grep -Fq 'ctx ' \
        || fail "narrow footer lost the context segment"
    if printf '%s\n' "$narrow" | grep -Fq 'cache'; then
        fail "narrow footer kept the cache segment"
    fi
    ok "narrow footer drops cache before context"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    TMUX_SESS=""

    TMUX_SESS="Meong-nocache-$$"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    tmux new-session -d -s "$TMUX_SESS" -x 110 -y 40 \
        "env TERM=xterm-256color LC_ALL=C.UTF-8 LANG=C.UTF-8 \
         MEONG_CONFIG_DIR='$TMP/config' XDG_CACHE_HOME='$TMP/cache' \
         '$BIN_ABS' --url '$URL' --model mock/nocache --no-mouse"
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
            grep -Fq 'cache -'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux capture-pane -p -t "$TMUX_SESS" | grep -Fq 'cache -' \
        || fail "footer did not distinguish an absent cache field"
    ok "footer shows cache - when the gateway omits the field"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    TMUX_SESS=""

    TMUX_SESS="Meong-mode-$$"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    tmux new-session -d -s "$TMUX_SESS" -x 110 -y 40 -c "$PWD" \
        "env TERM=xterm-256color LC_ALL=C.UTF-8 LANG=C.UTF-8 \
         MEONG_CONFIG_DIR='$TMP/config-mode' \
         XDG_CACHE_HOME='$TMP/cache-mode' \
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
    footer=$(tmux capture-pane -p -t "$TMUX_SESS" | tail -1)
    printf '%s\n' "$footer" | grep -Eq 'default *$' \
        || fail "footer mode label missing before any toggle"
    tmux send-keys -t "$TMUX_SESS" F3
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'choose permission mode'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    pane=$(tmux capture-pane -p -t "$TMUX_SESS")
    printf '%s\n' "$pane" | grep -Fq 'choose permission mode' \
        || fail "F3 did not open the mode picker"
    printf '%s\n' "$pane" | grep -Eq '› default' \
        || fail "mode picker did not preselect the current mode"
    tmux send-keys -t "$TMUX_SESS" Down
    tmux send-keys -t "$TMUX_SESS" Enter
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            tail -1 | grep -Eq 'Read-Only *$'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux capture-pane -p -t "$TMUX_SESS" | tail -1 | grep -Eq 'Read-Only *$' \
        || fail "enter in the mode picker did not apply Read-Only"
    ok "F3 opens the mode picker; down+enter applies"
    footer=$(tmux capture-pane -p -t "$TMUX_SESS" | tail -1)
    mx=$(printf '%s\n' "$footer" | awk '{print index($0,"Read-Only")}')
    [ "$mx" -gt 0 ] || fail "footer mode label is missing after the apply"
    rows=$(tmux display-message -p -t "$TMUX_SESS" '#{pane_height}')
    tmux send-keys -l -t "$TMUX_SESS" \
        "$(printf '\033[<0;%d;%dM' "$mx" "$rows")"
    tmux send-keys -l -t "$TMUX_SESS" \
        "$(printf '\033[<0;%d;%dm' "$mx" "$rows")"
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'choose permission mode'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux capture-pane -p -t "$TMUX_SESS" | grep -Fq 'choose permission mode' \
        || fail "clicking the footer mode did not open the picker"
    tmux send-keys -t "$TMUX_SESS" Escape
    sleep 0.2
    pane=$(tmux capture-pane -p -t "$TMUX_SESS")
    printf '%s\n' "$pane" | grep -Fq 'choose permission mode' \
        && fail "escape did not close the mode picker"
    printf '%s\n' "$pane" | tail -1 | grep -Eq 'Read-Only *$' \
        || fail "escape changed the mode instead of keeping it"
    ok "clicking the mode opens the picker; escape keeps it"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    TMUX_SESS=""

    TMUX_SESS="Meong-spin-$$"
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
    first_spin=""
    spin_changed=0
    i=0
    while [ "$i" -lt 10 ]; do
        line=$(tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -E '^  . [0-9]+\.[0-9]+s +[^ ]+ ch' | head -1)
        [ -n "$line" ] || break
        glyph=${line#  }
        glyph=${glyph%% *}
        case "$glyph" in
            ▖|▘|▝|▗) ;;
            *) fail "unexpected spinner glyph: $glyph" ;;
        esac
        layout=$(python3 -c 'import re,sys; print(1 if re.match(r"^  [▖▘▝▗] \d+\.\d+s +\S+ ch", sys.argv[1]) else 0)' "$line")
        [ "$layout" = 1 ] || fail "status line layout changed: |$line|"
        [ -n "$first_spin" ] || first_spin=$glyph
        [ "$glyph" = "$first_spin" ] || spin_changed=1
        i=$((i + 1))
        sleep 0.1
    done
    [ "$spin_changed" = 1 ] || fail "spinner glyph never changed"
    ok "status spinner rotates with a stable layout"
    header=$(tmux capture-pane -p -t "$TMUX_SESS" | head -1)
    case "$header" in
        *streaming*) ;;
        *) fail "streaming header lost its status" ;;
    esac
    width=$(printf '%s\n' "$header" | python3 -c '
import sys
sys.path.insert(0, "tests/python")
from panel_attr import screen
rows = screen(sys.stdin.read())
print(len("".join(ch for ch, _ in rows[0]).rstrip()))
')
    [ "$width" = 109 ] \
        || fail "streaming header ends at $width columns, want 109"
    ok "streaming header keeps its right edge at cols-2"
    tmux send-keys -t "$TMUX_SESS" C-c
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    TMUX_SESS=""

