# One speaker's bust from its generated parts, start to finish: the pictures cleaned for shading (clean_views.py, with
# each part's options), the parts placed and cut (fit_gen_head.py), the bust built and baked (build_busts.py), imported.
#   sh tools/speaker.sh <who> [look dir]     who: a row of fit_gen_head.py's PARTS
set -e
W=$1
PY=/c/Users/stewa/ai3d/hunyuanpaint/.venv/Scripts/python.exe
B="/c/Program Files/Blender Foundation/Blender 4.3/blender.exe"
G="${GODOT:-/c/Program Files (x86)/Steam/steamapps/common/Godot Engine/godot.windows.opt.tools.64.exe}"
cd "$(dirname "$0")/.."
"$B" -b --factory-startup -P tools/fit_gen_head.py -- $W --clean 2>/dev/null </dev/null | tr -d '\r' | grep CLEANARGS | while read -r _ src out opts; do
  $PY -I tools/clean_views.py "$src" "$out" $opts </dev/null
done
timeout 600 "$B" -b --factory-startup -P tools/fit_gen_head.py -- $W </dev/null 2>&1 | grep -E "FIT|Error|error|line [0-9]"
timeout 900 "$B" -b --factory-startup -P tools/build_busts.py -- --only $W ${2:+--look "$2"} </dev/null 2>&1 | grep -E "Error|error|line [0-9]|BUST|TRIS|SHADE|INSIDE|WROTE|DONE"
timeout 300 "$G" --headless --path . --audio-driver Dummy --import </dev/null 2>&1 | grep -E "bust|SCRIPT ERROR" | head -5
ls -la assets/models/busts/$W.glb assets/models/busts/${W}_shade.png
