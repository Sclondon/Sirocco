#!/bin/sh
# The Drifter v4 against its sheet, five views (build_drifter_v4.py --look <dir> renders v4_<view>.png at 2x):
#   <dir>/compare.png  sheet | model, one row per view
#   <dir>/overlay.png  the model drawn at 55% over the sheet, one row per view (where they part, the model is off)
#   sh tools/drifter_compare.sh <dir>
D="$1"
F=/c/Projects/scareathon/trailer/node_modules/ffmpeg-static/ffmpeg.exe
V="$(dirname "$0")/../art/ship/fleet/dune_ship/views"
args=""
for v in front left top right back; do
  args="$args -i $V/$v.png -i $D/v4_$v.png"
done
filt=""
over=""
i=0
for v in front left top right back; do
  a=$((i*2)); b=$((i*2+1))
  filt="$filt[$a]scale=iw*2:ih*2,split[s$i][o$i];[s$i]pad=1100:760:(ow-iw)/2:(oh-ih)/2:color=0x303030[l$i];[$b]split[r$i][m$i];[r$i]pad=1100:760:(ow-iw)/2:(oh-ih)/2:color=0x383848[q$i];[l$i][q$i]hstack[p$i];"
  filt="$filt[m$i]format=rgba,colorchannelmixer=aa=0.55[t$i];[o$i][t$i]overlay=0:0,pad=1100:760:(ow-iw)/2:(oh-ih)/2:color=0x303030[v$i];"
  i=$((i+1))
done
filt="$filt[p0][p1][p2][p3][p4]vstack=5,scale=iw/2:ih/2[cmp];[v0][v1][v2][v3][v4]vstack=5,scale=iw/2:ih/2[ovl]"
"$F" -y -v error $args -filter_complex "$filt" -map "[cmp]" "$D/compare.png" -map "[ovl]" "$D/overlay.png" && echo "COMPARE $D/compare.png $D/overlay.png"
