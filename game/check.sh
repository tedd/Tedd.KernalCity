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
check 1  '^00A1: 00 0[1-9] 00' "shooting gives cash"
check 2  '^0059: 00'           "SPACE far from a car does nothing"
check 3  '^0059: 01 ([1-9A-F].|.[1-9A-F])' "the player walks to the parked car and drives it"
check 4  '^00D2: 10'           "the dashboard is on the screen in the car"
check 5  '^0059: 00'           "the player leaves the car"
check 6  '^00D2: 14'           "the full view comes back"
check 7  '^0059: 01 .. .. 01'  "a car with a driver is taken, heat 1"
check 8  '^0091: 0[1-9]'       "the police come"
check 9  '^00AD: 01'           "the chase tune plays"
check 10 '^[0-9A-F]{4}: 03'    "a police car reaches the player on foot: an officer"
check 11 '^00AC: 04'           "the beach has sand"
check 12 '^00A0: 00'           "the last case does not end the game"
check 13 '^005C: 03'           "the last case gives heat 3"
check 14 '^00A0: 02'           "the boat wins the game"
check 15 '^00A0: 02'           "last case, then along the pier to the boat on foot (joystick only)"
check 16 '^00A0: 02'           "last case, then to the boat by car (joystick only)"
check 17 '^0059: 01'           "the player is in the car at the boat"
check 18 '^005B: 00'           "the player dies"
check 19 '^005B: 64'           "a new game has full health"
check 20 '^0666: ([048C][1-9A-E]|[159D][A-F]|[26AE][0-7])' "a cell of the floor shows two floors"
# the city that the game made, and the traffic (files written by the last step of the script)
if city=$(python game/tests/city.py 2>&1); then echo "ok    $city"; else echo "FAIL  $city"; fail=1; fi
if printf '%s\n' "$out" | grep -Eqi "^Argument |^Unknown |assembly failed|error:"; then
    echo "FAIL  a step of the script reported an error"; printf '%s\n' "$out" | grep -Ei "^Argument |^Unknown |assembly failed|error:" | head -5; fail=1
fi
exit $fail