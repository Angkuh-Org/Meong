# Tmux screen checks 2/4: effort/cache/spinner/markdown/mouse/title -- sourced by tests/test.sh (same shell), not run directly.
    TMUX_SESS="Meong-md-$$"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    tmux new-session -d -s "$TMUX_SESS" -x 110 -y 60 -c "$PWD" \
        "env TERM=xterm-256color LC_ALL=C.UTF-8 LANG=C.UTF-8 \
         MEONG_CONFIG_DIR='$TMP/config-md' XDG_CACHE_HOME='$TMP/cache-md' \
         '$BIN_ABS' --url '$URL' --model mock/markdown --no-mouse"
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'ask anything'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux send-keys -l -t "$TMUX_SESS" 'hi'
    tmux send-keys -t "$TMUX_SESS" Enter
    i=0
    while [ "$i" -lt 120 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq '7 tok'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    pane=$(tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null || true)
    for needle in 'Head' 'This is bold, italic and code.' '• one' \
        '1. first' '☐ todo' '☑ done' 'gone text' '│ quoted' \
        '│ name │ age │' '│ meong │ 9 │' 'int x = 1;' 'Docs'; do
        printf '%s\n' "$pane" | grep -Fq "$needle" \
            || fail "markdown screen missing: $needle"
    done
    for banned in '**' '```' '|---' '~~' 'https://example.com' \
        '# Heading'; do
        if printf '%s\n' "$pane" | grep -Fq "$banned"; then
            fail "markdown syntax leaked to the screen: $banned"
        fi
    done
    ok "assistant markdown renders as styled text and boxes"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    TMUX_SESS=""

    TMUX_SESS="Meong-mouse-$$"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    tmux new-session -d -s "$TMUX_SESS" -x 110 -y 40 \
        "env TERM=xterm-256color LC_ALL=C.UTF-8 LANG=C.UTF-8 \
         MEONG_CONFIG_DIR='$TMP/config' XDG_CACHE_HOME='$TMP/cache' \
         '$BIN_ABS' --url '$URL' --model mock/split"
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'ask anything'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    pane=$(tmux capture-pane -p -t "$TMUX_SESS")
    header=$(printf '%s\n' "$pane" | head -1)
    footer=$(printf '%s\n' "$pane" | tail -1)
    cat_icon=$(printf '\356\273\255')
    case "$header" in
        " $cat_icon Meong  |  "*) ;;
        *) fail "header does not start with the cat icon and pipe-separated brand" ;;
    esac
    case "$header" in
        *'new chat'*) ;;
        *) fail "header lost the new-chat placeholder" ;;
    esac
    case "$footer" in
        *'mock/split'*) ;;
        *) fail "footer lost the full model id" ;;
    esac
    case "$header" in
        *'·'*) fail "header still uses the dot separator" ;;
    esac
    cwd=$(readlink "/proc/$(tmux list-panes -F '#{pane_pid}' -t "$TMUX_SESS")/cwd" 2>/dev/null || true)
    [ -n "$cwd" ] || fail "cannot resolve the pane cwd"
    case "$header" in
        *"$cwd"*) ;;
        *) fail "header lost the working directory" ;;
    esac

    # A cwd past the old 511-byte getcwd() buffer must keep its tail, not
    # drop to "ready". Separate session: the main one has to survive.
    DEEP="$TMP/deep"
    i=0
    while [ "${#DEEP}" -lt 600 ]; do
        DEEP="$DEEP/deep-dir-abcdefghijklmnopqrstuvwxyz-0123456789-ABCDEFG"
        i=$((i + 1))
    done
    DEEP="$DEEP/tail-marker"
    mkdir -p "$DEEP"
    DEEP_SESS="Meong-deep-$$"
    tmux kill-session -t "$DEEP_SESS" 2>/dev/null || true
    tmux new-session -d -s "$DEEP_SESS" -x 110 -y 40 -c "$DEEP" \
        "env TERM=xterm-256color LC_ALL=C.UTF-8 LANG=C.UTF-8 \
         MEONG_CONFIG_DIR='$TMP/config-deep' XDG_CACHE_HOME='$TMP/cache-deep' \
         '$BIN_ABS' --url '$URL' --model mock/split --no-mouse"
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$DEEP_SESS" 2>/dev/null |
            grep -Fq 'ask anything'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    header=$(tmux capture-pane -p -t "$DEEP_SESS" 2>/dev/null | head -1)
    case "$header" in
        *'tail-marker'*) ;;
        *)
            tmux kill-session -t "$DEEP_SESS" 2>/dev/null || true
            fail "header lost the tail of a >600-byte cwd"
            ;;
    esac
    case "$header" in
        *'ready'*)
            tmux kill-session -t "$DEEP_SESS" 2>/dev/null || true
            fail "long cwd fell back to ready"
            ;;
    esac
    tmux kill-session -t "$DEEP_SESS" 2>/dev/null || true
    DEEP_SESS=""
    ok "header keeps the tail of a >600-byte cwd"

    click_rc() {
        tmux send-keys -l -t "$TMUX_SESS" \
            "$(printf '\033[<0;%d;%dM' "$2" "$1")"
        tmux send-keys -l -t "$TMUX_SESS" \
            "$(printf '\033[<0;%d;%dm' "$2" "$1")"
    }

    click_at() {
        click_rc "$1" 8
    }

    click_rc 1 3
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
        || fail "clicking the header brand did not open the pet card"
    printf '%s\n' "$pane" | grep -Fq 'purrr... jangan berhenti.' \
        || fail "first pet reaction is missing"
    printf '%s\n' "$pane" | grep -Eq 'dielus +1x' \
        || fail "pet counter did not start at 1"
    printf '%s\n' "$pane" | grep -Fq 'mood' \
        || fail "pet card is missing the mood line"
    ok "clicking Meong pets it and opens the cat card"

    tmux capture-pane -e -p -t "$TMUX_SESS" >"$TMP/pet.ansi"
    python3 tests/python/panel_attr.py "$TMP/pet.ansi" 'pet card' \
        || fail "pet card background"
    ok "pet card has a solid background"

    click_rc 20 50
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Eq 'dielus +2x'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    pane=$(tmux capture-pane -p -t "$TMUX_SESS")
    printf '%s\n' "$pane" | grep -Eq 'dielus +2x' \
        || fail "clicking inside the card did not pet again"
    printf '%s\n' "$pane" | grep -Fq 'meow. aku dengerin kok.' \
        || fail "the reaction did not change on the second pet"

    click_rc 1 20
    i=0
    while [ "$i" -lt 100 ]; do
        if ! tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq '( ^.^ )'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    if tmux capture-pane -p -t "$TMUX_SESS" |
        grep -Fq '( ^.^ )'; then
        fail "clicking outside the pet card did not close it"
    fi
    ok "petting the card grows the counter; outside click closes"

    click_rc 1 3
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq '( ^.^ )'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux send-keys -l -t "$TMUX_SESS" 'h'
    i=0
    while [ "$i" -lt 100 ]; do
        if ! tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq '( ^.^ )'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux capture-pane -p -t "$TMUX_SESS" | grep -Fq '❯ h' \
        || fail "typing closed the pet card and ate the first key"
    tmux send-keys -t "$TMUX_SESS" C-u
    ok "typing closes the pet card without eating the key"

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
    pane=$(tmux capture-pane -p -t "$TMUX_SESS")
    printf '%s\n' "$pane" | grep -Eq 'provider +mock' \
        || fail "clicking the footer model did not open its capability card"
    printf '%s\n' "$pane" | grep -Fq 'mock/split' \
        || fail "capability card does not name the current model"
    printf '%s\n' "$pane" | grep -Eq 'context +131,072' \
        || fail "capability card has the wrong context window"
    printf '%s\n' "$pane" | grep -Eq 'max output +65,536' \
        || fail "capability card has the wrong output limit"
    printf '%s\n' "$pane" | grep -Fq 'not reported: vision' \
        || fail "capability card did not summarize the missing vision flag"
    if printf '%s\n' "$pane" | grep -Eq 'vision +(yes|no)'; then
        fail "capability card invented a vision answer"
    fi
    printf '%s\n' "$pane" | grep -Eq 'tools +yes' \
        || fail "capability card lost the tool flag"
    printf '%s\n' "$pane" | grep -Eq 'reasoning +no' \
        || fail "capability card lost the reasoning flag"
    printf '%s\n' "$pane" | grep -Eq 'prompt cache +yes' \
        || fail "capability card lost the prompt-cache flag"
    printf '%s\n' "$pane" | grep -Eq 'cost +free' \
        || fail "capability card lost the cost line"
    printf '%s\n' "$pane" | grep -Fq '~ models.dev estimate for missing fields' \
        || fail "capability card lost the estimate marker"
    ok "clicking the footer model opens its capability card"

    click_rc 20 5
    i=0
    while [ "$i" -lt 100 ]; do
        if ! tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Eq 'provider +mock'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    if tmux capture-pane -p -t "$TMUX_SESS" |
        grep -Eq 'provider +mock'; then
        fail "clicking outside the capability card did not close it"
    fi
    ok "clicking outside the capability card closes it"

    tmux send-keys -t "$TMUX_SESS" F2
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Eq 'provider +mock'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux capture-pane -p -t "$TMUX_SESS" | grep -Eq 'provider +mock' \
        || fail "f2 did not open the capability card"
    tmux send-keys -t "$TMUX_SESS" Escape
    i=0
    while [ "$i" -lt 100 ]; do
        if ! tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Eq 'provider +mock'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux capture-pane -p -t "$TMUX_SESS" | grep -Eq 'provider +mock' \
        && fail "escape did not close the capability card"
    ok "f2 opens the capability card; escape closes it"

    tmux send-keys -t "$TMUX_SESS" F2
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Eq 'provider +mock'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux capture-pane -e -p -t "$TMUX_SESS" >"$TMP/card.ansi"
    python3 - "$TMP/card.ansi" <<'PY' || fail "capability card shadow"
import sys
sys.path.insert(0, "tests/python")
from panel_attr import screen

text = open(sys.argv[1], encoding="utf-8").read()
if "48;5;" not in text:
    sys.exit("card shadow: capture has no 256-colour SGR (TERM not 256?)")
rows = screen(text)
lines = ["".join(ch for ch, _ in row) for row in rows]
provider = None
for y, line in enumerate(lines):
    if "provider" in line and "mock" in line:
        provider = y
        break
if provider is None:
    sys.exit("card shadow: capability card body not found")
top = None
for y in range(provider - 1, -1, -1):
    if "┌" in lines[y] and "┐" in lines[y]:
        top = y
        break
if top is None:
    sys.exit("card shadow: capability card top border not found")
px = lines[top].index("┌")
rx = lines[top].index("┐")
w = rx - px + 1
bottom = None
for y in range(top + 1, len(rows)):
    if len(rows[y]) > px and rows[y][px][0] in "└╰+":
        bottom = y
if bottom is None or bottom + 1 >= len(rows):
    sys.exit("card shadow: bottom border or shadow row missing")
if any(len(rows[y]) <= px + w for y in range(top + 1, bottom + 2)):
    sys.exit("card shadow: capture rows end before the shadow column")
if any(len(rows[y]) <= px + 2 for y in range(top + 1, bottom)):
    sys.exit("card shadow: capture rows end before the card interior")
inner = {rows[y][px + 2][1] for y in range(top + 1, bottom)}
shadow = {rows[y][px + w][1] for y in range(top + 1, bottom + 1)}
if len(inner) != 1 or len(shadow) != 1:
    sys.exit(f"card shadow: mixed bgs inner={inner} shadow={shadow}")
panel_bg = inner.pop()
shadow_bg = shadow.pop()
if panel_bg is None or shadow_bg is None or panel_bg == shadow_bg:
    sys.exit(
        f"card shadow: no distinct shadow (panel={panel_bg}, shadow={shadow_bg})"
    )
if rows[bottom + 1][px + 1][1] != shadow_bg:
    sys.exit("card shadow: bottom shadow row is missing")
print(f"card shadow: panel={panel_bg} shadow={shadow_bg}")
PY
    ok "capability card casts a right and bottom shadow"
    tmux send-keys -t "$TMUX_SESS" Escape
    i=0
    while [ "$i" -lt 100 ]; do
        if ! tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Eq 'provider +mock'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done

    tmux send-keys -t "$TMUX_SESS" F2
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Eq 'provider +mock'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux send-keys -l -t "$TMUX_SESS" 'h'
    i=0
    while [ "$i" -lt 100 ]; do
        if ! tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Eq 'provider +mock'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux capture-pane -p -t "$TMUX_SESS" | grep -Fq '❯ h' \
        || fail "typing closed the capability card and ate the first key"
    tmux send-keys -t "$TMUX_SESS" C-u
    ok "typing closes the capability card without eating the key"

    head -1 "$TMP/cache/meong/models" | grep -Fq '#meong-models-v3' \
        || fail "model cache is not v3"
    awk -F '\t' '$1=="mock/split" && $2==131072 && $3==65536 &&
        $4==-1 && $5==1 && $6==0 && $7==1 && $8==0 && $9==0 && $10==1 {found=1}
        END {exit found ? 0 : 1}' "$TMP/cache/meong/models" \
        || fail "model cache lost the capability row"
    ok "model cache persists capabilities"

    tmux send-keys -l -t "$TMUX_SESS" 'hello'
    tmux send-keys -t "$TMUX_SESS" Enter
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'ctx <1%'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    sleep 0.2

    head_line=$(tmux capture-pane -p -t "$TMUX_SESS" |
        grep -F '○ thinking ▸' | head -1)
    [ -n "$head_line" ] \
        || fail "thinking block did not fold after the reply finished"
    if printf '%s\n' "$head_line" | grep -Fq 'tok |'; then
        fail "stats stayed on the folded thinking head"
    fi
    tmux capture-pane -p -t "$TMUX_SESS" | grep -Fq 'tok |' \
        || fail "reply lost its bottom stats"
    tmux send-keys -t "$TMUX_SESS" C-o
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'thinking a little'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    pane=$(tmux capture-pane -p -t "$TMUX_SESS")
    printf '%s\n' "$pane" | grep -Fq '○ thinking ▾' \
        || fail "ctrl-o did not expand the thinking block"
    head_line=$(printf '%s\n' "$pane" | grep -F '○ thinking ▾' | head -1)
    if printf '%s\n' "$head_line" | grep -Fq 'tok |'; then
        fail "stats stayed on the expanded thinking head"
    fi
    printf '%s\n' "$pane" | grep -Fq 'tok |' \
        || fail "expanded reply lost its bottom stats"
    printf '%s\n' "$pane" | grep -Fq '╰─ thinking a little' \
        || fail "reasoning gutter disappeared after expanding"

    reason_row=$(printf '%s\n' "$pane" | grep -n 'thinking a little' |
        head -1 | cut -d: -f1)
    click_at "$reason_row"
    i=0
    while [ "$i" -lt 100 ]; do
        if ! tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'thinking a little'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    if tmux capture-pane -p -t "$TMUX_SESS" |
        grep -Fq 'thinking a little'; then
        fail "reasoning text stayed visible after folding"
    fi
    tmux capture-pane -p -t "$TMUX_SESS" | grep -Fq '○ thinking ▸' \
        || fail "clicking a reasoning line did not fold the block"

    head_row=$(tmux capture-pane -p -t "$TMUX_SESS" |
        grep -n '○ thinking' | head -1 | cut -d: -f1)
    click_at "$head_row"
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'thinking a little'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    answer_row=$(tmux capture-pane -p -t "$TMUX_SESS" |
        grep -n '✦ Hello' | head -1 | cut -d: -f1)
    [ -n "$answer_row" ] || fail "answer row is missing"
    click_at "$answer_row"
    sleep 0.2
    tmux capture-pane -p -t "$TMUX_SESS" |
        grep -Fq 'thinking a little' \
        || fail "clicking the answer folded the reasoning block"

    tmux send-keys -t "$TMUX_SESS" C-o
    i=0
    while [ "$i" -lt 100 ]; do
        if ! tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'thinking a little'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux capture-pane -p -t "$TMUX_SESS" | grep -Fq '○ thinking ▸' \
        || fail "ctrl-o did not fold the thinking block"
    ok "mouse click and ctrl-o fold and unfold reasoning"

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
    before=$(tmux capture-pane -p -t "$TMUX_SESS" |
        grep -F 'esc' | head -1)
    tmux send-keys -l -t "$TMUX_SESS" "$(printf '\033[<64;20;12M')"
    sleep 0.2
    after=$(tmux capture-pane -p -t "$TMUX_SESS" |
        grep -F 'esc' | head -1)
    [ -n "$before" ] && [ "$before" != "$after" ] \
        || fail "mouse wheel did not scroll the picker"
    ok "mouse wheel still scrolls the picker"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    TMUX_SESS=""

    TMUX_SESS="Meong-title-$$"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    tmux new-session -d -s "$TMUX_SESS" -x 110 -y 40 \
        "env TERM=xterm-256color LC_ALL=C.UTF-8 LANG=C.UTF-8 \
         MEONG_CONFIG_DIR='$TMP/config-title' XDG_CACHE_HOME='$TMP/cache-title' \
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
    header=$(tmux capture-pane -p -t "$TMUX_SESS" | head -1)
    case "$header" in
        *'new chat'*) ;;
        *) fail "header lost the new-chat placeholder" ;;
    esac
    hits0=$(python3 - "$URL/stats" <<'PY'
import json
import sys
import urllib.request

with urllib.request.urlopen(sys.argv[1], timeout=2) as r:
    print(json.loads(r.read().decode())["title_hits"])
PY
)
    tmux send-keys -l -t "$TMUX_SESS" 'first prompt about the cat'
    tmux send-keys -t "$TMUX_SESS" Enter
    i=0
    while [ "$i" -lt 100 ]; do
        header=$(tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null | head -1)
        case "$header" in
            *'mock chat title'*) break ;;
        esac
        i=$((i + 1))
        sleep 0.05
    done
    case "$header" in
        *'mock chat title'*) ;;
        *) fail "first prompt did not set the AI chat title" ;;
    esac
    tmux capture-pane -p -t "$TMUX_SESS" | tail -1 |
        grep -Fq 'mock/split' || fail "title run lost the footer model"
    tmux send-keys -l -t "$TMUX_SESS" 'second prompt'
    tmux send-keys -t "$TMUX_SESS" Enter
    sleep 0.6
    delta=$(python3 - "$URL/stats" "$hits0" <<'PY'
import json
import sys
import urllib.request

with urllib.request.urlopen(sys.argv[1], timeout=2) as r:
    now = json.loads(r.read().decode())["title_hits"]
print(now - int(sys.argv[2]))
PY
)
    [ "$delta" = 1 ] || fail "title requests for this chat: $delta"
    ok "first prompt sets one AI title; the model stays in the footer"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    TMUX_SESS=""

    TMUX_SESS="Meong-title-live-$$"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    tmux new-session -d -s "$TMUX_SESS" -x 110 -y 40 \
        "env TERM=xterm-256color LC_ALL=C.UTF-8 LANG=C.UTF-8 \
         MEONG_CONFIG_DIR='$TMP/config-title-live' \
         XDG_CACHE_HOME='$TMP/cache-title-live' \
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
    hits0=$(python3 - "$URL/stats" <<'PY'
import json
import sys
import urllib.request

with urllib.request.urlopen(sys.argv[1], timeout=2) as r:
    print(json.loads(r.read().decode())["title_hits"])
PY
)
    tmux send-keys -l -t "$TMUX_SESS" 'overlap prompt'
    tmux send-keys -t "$TMUX_SESS" Enter
    seen=""
    i=0
    while [ "$i" -lt 100 ]; do
        seen=$(tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null | head -1)
        case "$seen" in
            *'mock chat title'*'streaming'*) break ;;
        esac
        i=$((i + 1))
        sleep 0.05
    done
    case "$seen" in
        *'mock chat title'*'streaming'*) ;;
        *) fail "title did not land while the chat was still streaming" ;;
    esac
    hits1=$(python3 - "$URL/stats" <<'PY'
import json
import sys
import urllib.request

with urllib.request.urlopen(sys.argv[1], timeout=2) as r:
    print(json.loads(r.read().decode())["title_hits"])
PY
)
    [ "$((hits1 - hits0))" -eq 1 ] \
        || fail "title requests during the slow chat: $((hits1 - hits0))"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    TMUX_SESS=""
    ok "title lands while the chat stream is still running"

    mkdir -p "$TMP/toolfix/sub"
    printf 'alpha\nbeta\ngamma\n' >"$TMP/toolfix/notes.md"
    TMUX_SESS="Meong-tools-$$"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    tmux new-session -d -s "$TMUX_SESS" -x 110 -y 44 -c "$TMP/toolfix" \
        "env TERM=xterm-256color LC_ALL=C.UTF-8 LANG=C.UTF-8 \
         MEONG_CONFIG_DIR='$TMP/config' XDG_CACHE_HOME='$TMP/cache' \
         '$BIN_ABS' --url '$URL' --model mock/tools-multi"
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
            grep -Fq 'tool said:'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux send-keys -t "$TMUX_SESS" C-t
    sleep 0.2
    pane=$(tmux capture-pane -p -t "$TMUX_SESS")
    printf '%s\n' "$pane" | grep -Fq '├─ ✓ read_file  notes.md:1-3' \
        || fail "first tool call lost its tree rail"
    printf '%s\n' "$pane" | grep -Fq '╰─ ✓ list_dir  .' \
        || fail "last tool call lost its terminal rail"
    printf '%s\n' "$pane" | grep -Fq '▸' \
        || fail "collapsed tool call lost its fold marker"
    if printf '%s\n' "$pane" | grep -Fq '[file: notes.md'; then
        fail "tool result is expanded by default"
    fi

    row=$(printf '%s\n' "$pane" | grep -n 'read_file  notes.md' |
        head -1 | cut -d: -f1)
    [ -n "$row" ] || fail "tool row is missing"
    click_at "$row"
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq '[file: notes.md'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    pane=$(tmux capture-pane -p -t "$TMUX_SESS")
    printf '%s\n' "$pane" | grep -Fq '[file: notes.md' \
        || fail "clicking a tool row did not open its box"
    printf '%s\n' "$pane" | grep -Fq '▾' \
        || fail "expanded tool call lost its open marker"
    row=$(printf '%s\n' "$pane" | grep -n 'read_file  notes.md' |
        head -1 | cut -d: -f1)
    click_at "$row"
    i=0
    while [ "$i" -lt 100 ]; do
        if ! tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq '[file: notes.md'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    if tmux capture-pane -p -t "$TMUX_SESS" |
        grep -Fq '[file: notes.md'; then
        fail "clicking the open tool row did not fold the box"
    fi
    tmux send-keys -t "$TMUX_SESS" C-o
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq '│ f notes.md'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux capture-pane -p -t "$TMUX_SESS" | grep -Fq '│ f notes.md' \
        || fail "ctrl-o did not expand the last tool call"
    tmux send-keys -t "$TMUX_SESS" C-o
    i=0
    while [ "$i" -lt 100 ]; do
        if ! tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq '│ f notes.md'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    if tmux capture-pane -p -t "$TMUX_SESS" | grep -Fq '│ f notes.md'; then
        fail "ctrl-o did not fold the last tool call"
    fi
    ok "tool calls render as a tree and expand into a box"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    TMUX_SESS=""

    TMUX_SESS="Meong-tools-ascii-$$"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    tmux new-session -d -s "$TMUX_SESS" -x 40 -y 20 -c "$TMP/toolfix" \
        "env TERM=xterm-256color LC_ALL=C LANG=C \
         MEONG_ASCII=1 NO_COLOR=1 \
         MEONG_CONFIG_DIR='$TMP/config' XDG_CACHE_HOME='$TMP/cache' \
         '$BIN_ABS' --url '$URL' --model mock/tools-multi"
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
            grep -Fq 'tool said:'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    tmux send-keys -t "$TMUX_SESS" C-t
    sleep 0.1
    tmux send-keys -t "$TMUX_SESS" C-o
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq '| f notes.md'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    sleep 0.2
    pane=$(tmux capture-pane -p -t "$TMUX_SESS")
    row=$(printf '%s\n' "$pane" | grep -n '| f notes.md' |
        head -1 | cut -d: -f1)
    top=$(printf '%s\n' "$pane" |
        grep -nE '^(     |  \|  )\+-{5,}\+$' | head -1 | cut -d: -f1)
    bot=$(printf '%s\n' "$pane" |
        grep -nE '^(     |  \|  )\+-{5,}\+$' | tail -1 | cut -d: -f1)
    [ -n "$row" ] || fail "ascii tool box lost its body row"
    [ -n "$top" ] && [ -n "$bot" ] && [ "$top" -lt "$row" ] &&
        [ "$row" -lt "$bot" ] \
        || fail "ascii tool box lost a horizontal rule"
    if printf '%s\n' "$pane" | grep -Fq '┌'; then
        fail "ascii tool box used a unicode corner"
    fi
    ok "narrow ascii tool box draws one-cell rules"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    TMUX_SESS=""

    TMUX_SESS="Meong-tools-think-$$"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    tmux new-session -d -s "$TMUX_SESS" -x 110 -y 44 -c "$TMP/toolfix" \
        "env TERM=xterm-256color LC_ALL=C.UTF-8 LANG=C.UTF-8 \
         MEONG_CONFIG_DIR='$TMP/config' XDG_CACHE_HOME='$TMP/cache' \
         '$BIN_ABS' --url '$URL' --model mock/tools-think"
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
            grep -Fq 'done with tools'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    sleep 0.2
    pane=$(tmux capture-pane -p -t "$TMUX_SESS")
    printf '%s\n' "$pane" | grep -Fq '○ thinking ▾' \
        || fail "thinking-plus-tools: reasoning did not stay open"
    printf '%s\n' "$pane" | grep -Fq '╰─ thinking a little with tools' \
        || fail "thinking-plus-tools: reasoning text is missing"
    printf '%s\n' "$pane" | grep -Fq '╰─ ✓ read_file  notes.md:1-3' \
        || fail "thinking-plus-tools: tool row is missing"
    head_row=$(printf '%s\n' "$pane" | grep -n '○ thinking' |
        head -1 | cut -d: -f1)
    [ -n "$head_row" ] || fail "thinking-plus-tools: head row is missing"
    click_at "$head_row"
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq '○ thinking ▸'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    pane=$(tmux capture-pane -p -t "$TMUX_SESS")
    head_line=$(printf '%s\n' "$pane" | grep -F '○ thinking ▸' | head -1)
    if printf '%s\n' "$head_line" | grep -Fq 'tok |'; then
        fail "thinking-plus-tools: intermediate thinking kept its stats"
    fi
    printf '%s\n' "$pane" | grep -Fq '14 tok |' \
        || fail "thinking-plus-tools: final stats are not accumulated"
    if printf '%s\n' "$pane" | grep -Fq '7 tok |'; then
        fail "thinking-plus-tools: per-response stats survived"
    fi
    head_row=$(printf '%s\n' "$pane" | grep -n '○ thinking ▸' |
        head -1 | cut -d: -f1)
    next_line=$(printf '%s\n' "$pane" | sed -n "$((head_row + 1))p")
    printf '%s\n' "$next_line" | grep -Fq '╰─ ✓ read_file  notes.md:1-3' \
        || fail "thinking-plus-tools: blank row before the tool group"
    ok "folded thinking attaches tool rows without a blank line"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    TMUX_SESS=""

    TMUX_SESS="Meong-tools-stream-$$"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    tmux new-session -d -s "$TMUX_SESS" -x 100 -y 30 -c "$TMP/toolfix" \
        "env TERM=xterm-256color LC_ALL=C.UTF-8 LANG=C.UTF-8 \
         MEONG_CONFIG_DIR='$TMP/config' XDG_CACHE_HOME='$TMP/cache' \
         '$BIN_ABS' --url '$URL' --model mock/tools-think-slow"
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
            grep -Fq '○ thinking ▾'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    pane=$(tmux capture-pane -p -t "$TMUX_SESS")
    printf '%s\n' "$pane" | grep -Fq '○ thinking ▾' \
        || fail "slow stream: thinking did not open"
    printf '%s\n' "$pane" | grep -Fq '╰─ thinking' \
        || fail "slow stream: reasoning close is missing"
    if printf '%s\n' "$pane" | grep -Fq '✦'; then
        fail "slow stream: empty assistant placeholder survived"
    fi
    ok "streaming thinking has no empty placeholder row"

    i=0
    while [ "$i" -lt 140 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq '14 tok |'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    sleep 0.2
    pane=$(tmux capture-pane -p -t "$TMUX_SESS")
    printf '%s\n' "$pane" | grep -Fq 'done with tools' \
        || fail "slow stream: final answer is missing"
    marker_row=$(printf '%s\n' "$pane" | grep -n '✦   1 tool call' |
        head -1 | cut -d: -f1)
    [ -n "$marker_row" ] || fail "slow stream: tool-call marker is missing"
    next_line=$(printf '%s\n' "$pane" | sed -n "$((marker_row + 1))p")
    printf '%s\n' "$next_line" | grep -Fq '╰─ ✓ read_file  notes.md:1-3' \
        || fail "slow stream: blank row before the tool group"
    printf '%s\n' "$pane" | grep -Fq '14 tok |' \
        || fail "slow stream: final stats are not accumulated"
    ok "slow stream attaches tool rows without a gap"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    TMUX_SESS=""

    TMUX_SESS="Meong-tools-perm-$$"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    tmux new-session -d -s "$TMUX_SESS" -x 90 -y 26 -c "$PWD" \
        "env TERM=xterm-256color LC_ALL=C.UTF-8 LANG=C.UTF-8 \
         MEONG_CONFIG_DIR='$TMP/config' XDG_CACHE_HOME='$TMP/cache' \
         '$BIN_ABS' --url '$URL' --model mock/tools --no-mouse"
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
    printf '%s\n' "$pane" | grep -Fq '? read_file  /proj/version.txt' \
        || fail "permission row lost its ask glyph"
    printf '%s\n' "$pane" | grep -Fq 'permission' \
        || fail "permission card did not replace the composer"
    printf '%s\n' "$pane" | grep -Fq 'outside cwd' \
        || fail "permission card lost the outside-cwd label"
    printf '%s\n' "$pane" | grep -Fq '{"path":"/proj/version.txt"}' \
        || fail "permission card hid the requested arguments"
    tmux capture-pane -e -p -t "$TMUX_SESS" >"$TMP/perm.ansi"
    python3 - "$TMP/perm.ansi" <<'PY' || fail "permission card layout"
import sys
sys.path.insert(0, "tests/python")
from panel_attr import cells

rows = cells(open(sys.argv[1], encoding="utf-8").read())
lines = ["".join(ch for ch, _, _ in row) for row in rows]
title = next(
    (y for y, line in enumerate(lines)
     if "permission" in line and "outside cwd" in line),
    None,
)
if title is None:
    sys.exit("permission card: title line not found")
call = next(
    (y for y, line in enumerate(lines)
     if y > title and "? read_file" in line),
    None,
)
if call is None:
    sys.exit("permission card: pending call row not found")
if call != title + 2:
    sys.exit(f"permission card: want one blank row (title={title}, call={call})")
if lines[title + 1].strip(" │|"):
    sys.exit("permission card: the gap row is not blank")
x = lines[title].index("outside cwd")
fg = rows[title][x][1]
if fg != 208:
    sys.exit(f"permission card: outside cwd fg={fg}, want 208")
if "\U000f0ecd" not in lines[title]:
    sys.exit("permission card: title lost the nf-md-shield_alert_outline glyph")
panel_bg = rows[title + 1][2][2]
qx = lines[call].index("?")
q_fg, q_bg = rows[call][qx][1], rows[call][qx][2]
if q_bg != panel_bg or q_fg != 154:
    sys.exit(
        f"permission card: ask glyph fg/bg={q_fg}/{q_bg}, "
        f"want 154/{panel_bg}"
    )
if not lines[title].lstrip(" ").startswith("┌──") or lines[title].index("permission") < 3:
    sys.exit("permission card: title lost its border prefix")
print(
    f"permission card: title={title}, call={call}, outside cwd fg={fg}, "
    f"ask fg/bg={q_fg}/{q_bg}"
)
PY
    printf '%s\n' "$pane" | grep -Fq '[ Allow ]' \
        || fail "permission card lost the allow button"
    printf '%s\n' "$pane" | grep -Fq '[ Reject ]' \
        || fail "permission card lost the reject button"
    printf '%s\n' "$pane" | grep -Fq '[ Always allow this session ]' \
        || fail "permission card lost the session button"
    printf '%s\n' "$pane" | grep -Fq 'always = this session' \
        || fail "permission card did not scope the session button"
    tmux send-keys -t "$TMUX_SESS" Right
    tmux send-keys -t "$TMUX_SESS" Enter
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'permission denied'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    pane=$(tmux capture-pane -p -t "$TMUX_SESS")
    printf '%s\n' "$pane" | grep -Fq '✗ read_file  /proj/version.txt' \
        || fail "denied permission did not turn the row into an error"
    if printf '%s\n' "$pane" | grep -Fq '[ Reject ]'; then
        fail "permission card survived the answer"
    fi
    ok "permission card denies with right-arrow and enter"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    TMUX_SESS=""

    TMUX_SESS="Meong-tools-always-$$"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    tmux new-session -d -s "$TMUX_SESS" -x 90 -y 26 -c "$PWD" \
        "env TERM=xterm-256color LC_ALL=C.UTF-8 LANG=C.UTF-8 \
         MEONG_CONFIG_DIR='$TMP/config' XDG_CACHE_HOME='$TMP/cache' \
         '$BIN_ABS' --url '$URL' --model mock/tools-session --no-mouse"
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
    printf '%s\n' "$pane" | grep -Fq '[ Always allow this session ]' \
        || fail "session allow: the card lost its third button"
    tmux send-keys -t "$TMUX_SESS" a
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
        || fail "session allow: the tool round never finished"
    if printf '%s\n' "$pane" | grep -Fq '[ Reject ]'; then
        fail "session allow prompted again for the second outside path"
    fi
    calls=$(printf '%s\n' "$pane" | grep -Fc '✗ read_file' || true)
    [ "${calls:-0}" -ge 2 ] \
        || fail "session allow did not run both outside calls"
    ok "always allow this session skips the next outside path"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    TMUX_SESS=""

    TMUX_SESS="Meong-tools-click-$$"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    tmux new-session -d -s "$TMUX_SESS" -x 90 -y 26 -c "$PWD" \
        "env TERM=xterm-256color LC_ALL=C.UTF-8 LANG=C.UTF-8 \
         MEONG_CONFIG_DIR='$TMP/config' XDG_CACHE_HOME='$TMP/cache' \
         '$BIN_ABS' --url '$URL' --model mock/tools"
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
    # 90x26 card: buttons at row 22 (1-based), Reject spans columns 15-24.
    tmux send-keys -l -t "$TMUX_SESS" "$(printf '\033[<0;19;22M')"
    tmux send-keys -l -t "$TMUX_SESS" "$(printf '\033[<0;19;22m')"
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'permission denied'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    pane=$(tmux capture-pane -p -t "$TMUX_SESS")
    printf '%s\n' "$pane" | grep -Fq '✗ read_file  /proj/version.txt' \
        || fail "clicking reject did not deny the call"
    ok "permission card rejects on a mouse click"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    TMUX_SESS=""

    TMUX_SESS="Meong-edit-card-$$"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    tmux new-session -d -s "$TMUX_SESS" -x 90 -y 26 -c "$PWD" \
        "env TERM=xterm-256color LC_ALL=C.UTF-8 LANG=C.UTF-8 \
         MEONG_CONFIG_DIR='$TMP/config' XDG_CACHE_HOME='$TMP/cache' \
         '$BIN_ABS' --url '$URL' --model mock/edit --no-mouse"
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
    printf '%s\n' "$pane" | grep -Fq '? edit' \
        || fail "edit card lost its tool row"
    printf '%s\n' "$pane" | grep -Fq 'notes.txt:2 -2 +2' \
        || fail "edit card lost the path/line/counts header"
    printf '%s\n' "$pane" | grep -Fq -- '-beta' \
        || fail "edit card lost the first removed line"
    printf '%s\n' "$pane" | grep -Fq -- '-gamma' \
        || fail "edit card lost the second removed line"
    printf '%s\n' "$pane" | grep -Fq -- '+BETA' \
        || fail "edit card lost the first added line"
    printf '%s\n' "$pane" | grep -Fq -- '+GAMMA' \
        || fail "edit card lost the second added line"
    printf '%s\n' "$pane" | grep -Fq '[ Allow ]' \
        || fail "edit card lost the allow button"
    printf '%s\n' "$pane" | grep -Fq '[ Reject ]' \
        || fail "edit card lost the reject button"
    if printf '%s\n' "$pane" | grep -Fq '[ Always'; then
        fail "edit card offered a session mutate grant"
    fi
    printf 'alpha\nbeta\ngamma\n' >"$TMP/edit/expected"
    tmux send-keys -t "$TMUX_SESS" n
    i=0
    while [ "$i" -lt 100 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'permission denied'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    cmp -s "$TMP/edit/notes.txt" "$TMP/edit/expected" \
        || fail "a denied edit changed the file"
    ok "edit card renders the diff and denies with n"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    TMUX_SESS=""

    TMUX_SESS="Meong-edit-allow-$$"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    tmux new-session -d -s "$TMUX_SESS" -x 90 -y 26 -c "$PWD" \
        "env TERM=xterm-256color LC_ALL=C.UTF-8 LANG=C.UTF-8 \
         MEONG_CONFIG_DIR='$TMP/config' XDG_CACHE_HOME='$TMP/cache' \
         '$BIN_ABS' --url '$URL' --model mock/edit --no-mouse"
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
    i=0
    while [ "$i" -lt 200 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'tool said: OK: edited'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    pane=$(tmux capture-pane -p -t "$TMUX_SESS")
    printf '%s\n' "$pane" | grep -Fq 'tool said: OK: edited' \
        || fail "edit y did not finish the tool round"
    printf 'alpha\nBETA\nGAMMA\n' >"$TMP/edit/expected"
    cmp -s "$TMP/edit/notes.txt" "$TMP/edit/expected" \
        || fail "edit y did not write the expected bytes"
    ok "edit card allows with y and writes the expected bytes"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    TMUX_SESS=""

    TMUX_SESS="Meong-edit-long-$$"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    tmux new-session -d -s "$TMUX_SESS" -x 90 -y 26 -c "$PWD" \
        "env TERM=xterm-256color LC_ALL=C.UTF-8 LANG=C.UTF-8 \
         MEONG_CONFIG_DIR='$TMP/config' XDG_CACHE_HOME='$TMP/cache' \
         '$BIN_ABS' --url '$URL' --model mock/edit-long --no-mouse"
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
    printf '%s\n' "$pane" | grep -Fq '... (preview truncated)' \
        || fail "long edit card hid the fitted preview marker"
    printf '%s\n' "$pane" | grep -Fq '[ Allow ]' \
        || fail "long edit card lost the allow button"
    tmux send-keys -t "$TMUX_SESS" y
    i=0
    while [ "$i" -lt 200 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'tool said: OK: edited'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    printf 'X\n' >"$TMP/edit/long.expected"
    cmp -s "$TMP/edit/long.txt" "$TMP/edit/long.expected" \
        || fail "long edit y did not write the expected bytes"
    ok "long edit card shows the truncation marker and allows with y"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    TMUX_SESS=""

    printf 'alpha\nbeta\ngamma\n' >"$TMP/edit/notes.txt"
    TMUX_SESS="Meong-edit-narrow-$$"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    tmux new-session -d -s "$TMUX_SESS" -x 40 -y 12 -c "$PWD" \
        "env TERM=xterm-256color LC_ALL=C.UTF-8 LANG=C.UTF-8 \
         MEONG_CONFIG_DIR='$TMP/config' XDG_CACHE_HOME='$TMP/cache' \
         '$BIN_ABS' --url '$URL' --model mock/edit --no-mouse"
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
    printf '%s\n' "$pane" | grep -Fq '[ Allow ]' \
        || fail "narrow edit card lost the allow button"
    printf '%s\n' "$pane" | grep -Fq '[ Reject ]' \
        || fail "narrow edit card lost the reject button"
    printf '%s\n' "$pane" | grep -Fq 'more lines' \
        || fail "narrow edit card hid lines without a marker"
    if printf '%s\n' "$pane" | grep -Fq -- '-beta'; then
        fail "narrow edit card showed a partial diff without a marker"
    fi
    ok "edit card falls back to an honest marker at 40x12"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    TMUX_SESS=""

    rm -f "$TMP/write/new.txt"
    TMUX_SESS="Meong-write-create-$$"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    tmux new-session -d -s "$TMUX_SESS" -x 90 -y 26 -c "$PWD" \
        "env TERM=xterm-256color LC_ALL=C.UTF-8 LANG=C.UTF-8 \
         MEONG_CONFIG_DIR='$TMP/config' XDG_CACHE_HOME='$TMP/cache' \
         '$BIN_ABS' --url '$URL' --model mock/write-create --no-mouse"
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
        || fail "write create card lost its tool row"
    printf '%s\n' "$pane" | grep -Fq 'create ' \
        || fail "write create card lost the create verb"
    printf '%s\n' "$pane" | grep -Fq 'new.txt' \
        || fail "write create card lost the path"
    printf '%s\n' "$pane" | grep -Fq '8 B, 1 line' \
        || fail "write create card lost the byte/line count"
    printf '%s\n' "$pane" | grep -Fq '| created' \
        || fail "write create card lost the content sample"
    if printf '%s\n' "$pane" | grep -Fq '[ Always'; then
        fail "write card offered a session mutate grant"
    fi
    tmux send-keys -t "$TMUX_SESS" y
    i=0
    while [ "$i" -lt 200 ]; do
        if tmux capture-pane -p -t "$TMUX_SESS" 2>/dev/null |
            grep -Fq 'tool said: OK: created'; then
            break
        fi
        i=$((i + 1))
        sleep 0.05
    done
    pane=$(tmux capture-pane -p -t "$TMUX_SESS")
    printf '%s\n' "$pane" | grep -Fq 'tool said: OK: created' \
        || fail "write create y did not finish the tool round"
    printf 'created\n' >"$TMP/write/expected"
    cmp -s "$TMP/write/new.txt" "$TMP/write/expected" \
        || fail "write create y did not write the expected bytes"
    ok "write create card allows and writes the expected bytes"
    tmux kill-session -t "$TMUX_SESS" 2>/dev/null || true
    TMUX_SESS=""

