#!/bin/sh
# Brings a rebuilt ship into the game after its bake (tools/ship_bake.py wrote <name>.glb and <name>_far.glb):
#   sh tools/ship_import.sh <name> [colour map px in play, 512] [its quality, 0.8]
# (before it, where a ship is heavy: NS=256 ES=128 a smaller normal or glow map, RDO=4 the maps packed harder)
# Sets the .import files (no shadow meshes; the maps lossy 0.8, colour 512, normal 512, glow 256), imports, copies the
# 1024 colour map to full/ (the viewer's) and saves <name>.tres, the material the one-mesh version wears.
N="$1"
C="${2:-512}"   # the colour map's size in play (the highliner's 1024: it is seen huge)
cd "$(dirname "$0")/.." || exit 1
G="/c/Program Files (x86)/Steam/steamapps/common/Godot Engine/godot.windows.opt.tools.64.exe"
D=assets/models/ships
LOG="${TMPDIR:-/tmp}/ship_import_$N.log"
run() { "$G" --headless --path . --audio-driver Dummy "$@" >"$LOG" 2>&1; grep -i "error" "$LOG" | grep -i "$N" | head -5; }
run --import
Q="${3:-0.8}"   # and its quality
for f in "$D/$N.glb" "$D/${N}_far.glb"; do
  [ -f "$f.import" ] || continue
  sed -i 's|^meshes/create_shadow_meshes=.*|meshes/create_shadow_meshes=false|' "$f.import"
done
for m in color normal emit; do
  s=512; [ $m = emit ] && s=${ES:-256}; [ $m = color ] && s=$C; [ $m = normal ] && s=${NS:-512}
  q=0.8; [ $m = color ] && q=$Q
  sed -i -e 's|^compress/mode=.*|compress/mode=4|' -e "s|^compress/lossy_quality=.*|compress/lossy_quality=$q|" \
    -e "s|^compress/rdo_quality_loss=.*|compress/rdo_quality_loss=${RDO:-0.0}|" -e 's|^mipmaps/generate=.*|mipmaps/generate=true|' -e "s|^process/size_limit=.*|process/size_limit=$s|" \
    -e 's|^detect_3d/compress_to=.*|detect_3d/compress_to=0|' "$D/${N}_${N}_$m.jpg.import"
done
# (Godot may keep a map it has just read in, whatever its settings now say: its record put aside, it is read again)
mkdir -p .godot/reread && mv .godot/imported/${N}_${N}_*.jpg-*.md5 .godot/reread/ 2>/dev/null
[ "$C" = 512 ] && cp "$D/${N}_${N}_color.jpg" "$D/full/"
[ "$C" != 512 ] || [ -f "$D/full/${N}_${N}_color.jpg.import" ] || cp "$D/full/drifter_drifter_color.jpg.import" "$D/full/${N}_${N}_color.jpg.import"
run --import
run -s res://tools/ship_mat.gd -- "$N"
grep "MAT" "$LOG"
ls -la $D/$N* | awk '{print $5, $9}'
