#!/bin/sh
# Builds ../release/kernalcity.prg, .d64, .t64 and .crt with the c64dev tool (Tedd.Commodore.DevTools.Cli).
# usage: ./build.sh [path of c64dev]
set -e
cd "$(dirname "$0")"
C64DEV="${1:-c64dev}"
HERE="$(pwd -W 2>/dev/null || pwd)"
mkdir -p ../release
python gen.py
"$C64DEV" call file_create "{\"format\":\"prg\",\"path\":\"$HERE/../release/kernalcity.prg\",\"source_path\":\"$HERE/kernalcity.asm\"}" --no-boot --no-drive
python mkcart.py
"$C64DEV" call file_create "{\"format\":\"d64\",\"path\":\"$HERE/../release/kernalcity.d64\",\"input\":\"$HERE/../release/kernalcity.prg\",\"name\":\"KERNAL CITY\",\"disk_name\":\"KERNAL CITY\",\"disk_id\":\"KC\"}" --no-boot --no-drive
"$C64DEV" call file_create "{\"format\":\"t64\",\"path\":\"$HERE/../release/kernalcity.t64\",\"input\":\"$HERE/../release/kernalcity.prg\",\"name\":\"KERNAL CITY\"}" --no-boot --no-drive
"$C64DEV" call file_create "{\"format\":\"crt\",\"path\":\"$HERE/../release/kernalcity.crt\",\"source_path\":\"$HERE/cart.asm\",\"kind\":\"16k\",\"name\":\"KERNAL CITY\"}" --no-boot --no-drive
