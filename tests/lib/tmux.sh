# Tmux screen checks: wrapper (body chunks sourced in the then-branch) -- sourced by tests/test.sh (same shell), not run directly.
if command -v tmux >/dev/null 2>&1; then
. ./tests/lib/tmux_1.sh
. ./tests/lib/tmux_2.sh
. ./tests/lib/tmux_3.sh
. ./tests/lib/tmux_4.sh
else
    printf 'skip - tmux not found, screen check for the input gap skipped\n'
fi

