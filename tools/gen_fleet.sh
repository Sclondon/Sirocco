#!/bin/sh
# Run the local Hunyuan3D-2mv server (http://127.0.0.1:8082, started separately) on each ship's prepared views, one
# job at a time.  sh tools/gen_fleet.sh [seed] name...   ->  art/ship/fleet/<name>/<name>_gen_raw.glb (gitignored)
cd "$(dirname "$0")/.."
PY=/c/Users/stewa/ai3d/hunyuan3d2/.venv/Scripts/python.exe
REQ=/c/Users/stewa/ai3d/outputs_mv/test/request_mv.py
SEED=$1; shift
for n in "$@"; do
  d=art/ship/fleet/$n
  "$PY" "$REQ" "$d/${n}_gen_raw.glb" front=$d/views_gen/front.png left=$d/views_gen/left.png \
    right=$d/views_gen/right.png back=$d/views_gen/back.png seed=$SEED recenter=0 octree_resolution=380 \
    || echo "FAILED $n"
done
