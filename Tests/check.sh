#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT
swiftc Nocturne/Night.swift Shared/Guide.swift Tests/main.swift -o "$out/dates"
"$out/dates"
swiftc Nocturne/Night.swift Nocturne/PlaybackLog.swift Tests/LogTests.swift -o "$out/logs"
"$out/logs"
clang -O3 -c Nocturne/Tide.c -o "$out/Tide.o"
swiftc -O -import-objc-header Nocturne/Tide.h Shared/Guide.swift Tests/Audio/main.swift "$out/Tide.o" -o "$out/adapt"
"$out/adapt"
clang -O3 Tests/SoundCheck.c "$out/Tide.o" -o "$out/sounds"
"$out/sounds"
if [ "${1:-}" = overnight ]; then
    clang -O3 Tests/Overnight.c "$out/Tide.o" -o "$out/overnight"
    "$out/overnight"
fi
