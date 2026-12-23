#!/bin/sh
# The Drifter v4 beside its sheet: each of the five views, the sheet's picture over the model's render
# (build_drifter_v4.py --look <dir>), into <dir>/compare.png.
#   sh tools/drifter_compare.sh <dir>
D="$1"
F=/c/Projects/scareathon/trailer/node_modules/ffmpeg-static/ffmpeg.exe
V="$(dirname "$0")/../art/ship/fleet/dune_ship/views"
args=""
filt=""
i=0
for v in front left top right back; do
  args="$args -i $V/$v.png -i $D/v4_$v.png"
  a=$((i*2)); b=$((i*2+1))
  filt="$filt[$a]scale=iw*2:ih*2,pad=2200:ih+8:(ow-iw)/2:4:color=0x202020[s$i];[$b]pad=2200:ih+8:(ow-iw)/2:4:color=0x404048[r$i];[s$i][r$i]hstack=inputs=1[q$i];"
  i=$((i+1))
done
# two columns: sheet | model, one row per view
filt=""
i=0
for v in front left top right back; do
  a=$((i*2)); b=$((i*2+1))
  filt="$filt[$a]scale=iw*2:ih*2,pad=1100:760:(ow-iw)/2:(oh-ih)/2:color=0x303030[s$i];[$b]pad=1100:760:(ow-iw)/2:(oh-ih)/2:color=0x383848[r$i];[s$i][r$i]hstack[p$i];"
  i=$((i+1))
done
filt="$filt[p0][p1][p2][p3][p4]vstack=5,scale=iw/2:ih/2"
"$F" -y -v error $args -filter_complex "$filt" "$D/compare.png" && echo "COMPARE $D/compare.png"
