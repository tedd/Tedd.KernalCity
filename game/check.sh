#!/bin/sh
# Automatic test of the game: runs game/tests/play.txt and compares the memory values with the expected ones.
# usage, from the repository root:  game/check.sh        (C64DEV: the c64dev command, default "c64dev")
# Exit code 0: all checks passed.
cd "$(dirname "$0")/.."
out=$(game/test.sh game/tests/play.txt) || { echo "$out"; echo "check: the script did not run"; exit 1; }
fail=0
# Each line: the n-th memory dump of the script, an extended regular expression for it, and what it shows.
check() {
    line=$(printf '%s\n' "$out" | grep -E '^[0-9A-F]{4}: ' | sed -n "$1p")
    if printf '%s' "$line" | grep -Eq "$2"; then echo "ok    $3   [$line]" | cut -c1-90
    else echo "FAIL  $3   expected /$2/, got [$line]"; fail=1; fi
}
check 1 '^00A1: 00 0[1-9] 00' "shooting gives cash"
check 2 '^0059: 01 [0-9A-F]*[1-9A-F]' "the player is in the car and it moves"
check 3 '^00A0: 02'           "the last case wins the game"
check 4 '^005B: 00'           "the player dies"
check 5 '^005B: 64'           "a new game has full health"
if printf '%s\n' "$out" | grep -Eqi "^Argument |^Unknown |assembly failed|error:"; then
    echo "FAIL  a step of the script reported an error"; printf '%s\n' "$out" | grep -Ei "^Argument |^Unknown |assembly failed|error:" | head -5; fail=1
fi
exit $fail
