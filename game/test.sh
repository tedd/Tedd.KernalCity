#!/bin/sh
# Runs a c64dev script (game/tests/*.txt) on a machine with empty ROMs. Screenshots go to game/tests/out.
# usage, from the repository root:  game/test.sh game/tests/start.txt
# C64DEV: the c64dev command (default "c64dev"). No ROM images are necessary (--no-roms).
set -e
cd "$(dirname "$0")/.."
python game/gen.py
"${C64DEV:-c64dev}" script "$1" --no-roms --out game/tests/out 2>&1
