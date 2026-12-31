#!/bin/sh
# Runs a c64dev script (game/tests/*.txt) on a machine that does not boot first. Screenshots go to game/tests/out.
# usage, from the repository root:  game/test.sh game/tests/start.txt
# C64DEV: the c64dev command (default "c64dev"). The ROM set is found as docs of c64dev say (C64_ROMS, ~/.c64dev/roms).
set -e
cd "$(dirname "$0")/.."
python game/gen.py
"${C64DEV:-c64dev}" script "$1" --no-boot --no-drive --out game/tests/out 2>&1
