#!/bin/sh
set -eu
cd "$(dirname "$0")/.."

# Test suite, modularized: each lib file is sourced into this one shell
# (same TMP/CHECKS/trap state), in the original execution order.
. ./tests/lib/harness.sh
. ./tests/lib/pool.sh
. ./tests/lib/units_a.sh
. ./tests/lib/api.sh
. ./tests/lib/units_b.sh
. ./tests/lib/tmux.sh
printf '\nall %d checks passed\n' "$CHECKS"
