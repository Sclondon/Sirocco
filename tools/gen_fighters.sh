#!/bin/sh
# Send each fighter's cut-out to the local Hunyuan3D 2.1 single-image shape server (http://127.0.0.1:8081, started
# separately with C:\Users\stewa\ai3d\start_hunyuan3d.cmd; stop it afterwards).
#   sh tools/gen_fighters.sh [seed] name...   ->  art/ship/fighters/<name>/<name>_gen_raw.glb (gitignored)
#   SET=houses sh tools/gen_fighters.sh 7 vael ...   the great houses' ships (art/ship/houses/)
cd "$(dirname "$0")/.."
SEED=$1; shift
for n in "$@"; do
  d=art/ship/${SET:-fighters}/$n
  B64=$(base64 -w0 "$d/${n}_view.png")
  printf '{"image":"%s","seed":%s,"octree_resolution":380,"num_inference_steps":30}' "$B64" "$SEED" > "$d/.req.json"
  curl -s -o "$d/${n}_gen_raw.glb" -w "$n %{http_code} %{size_download} bytes\n" -H "Content-Type: application/json" \
    --data-binary "@$d/.req.json" http://127.0.0.1:8081/generate || echo "FAILED $n"
  mv "$d/.req.json" "${TMP:-/tmp}/" 2>/dev/null
done
