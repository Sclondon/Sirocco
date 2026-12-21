#!/bin/sh
# Build fleet ships one after another (Blender, headless), printing each one's summary lines.
#   sh tools/build_fleet.sh name...      (names in tools/fleet_ships.py)
cd "$(dirname "$0")/.."
B="/c/Program Files/Blender Foundation/Blender 4.3/blender.exe"
for n in "$@"; do
  timeout 900 "$B" -b --factory-startup --python tools/build_ship_from_sheet.py -- "$n" 2>&1 \
    | grep -E "RAW|LOW|INSIDE|RESULT|STRETCH|LINING|BORE|Error|DONE" || echo "FAILED $n"
done
