# sh prof.sh <project folder> <out prefix> <where...>: script time a function a frame in each place (prof.gd lists them),
# and the worst single frames. A window on monitor 2; writes <prefix>.<where>.txt. Leaves tools/_prof.gd in the folder.
G="/c/Program Files (x86)/Steam/steamapps/common/Godot Engine/godot.windows.opt.tools.64.exe"; src=$1; o=$2; shift 2
cp "$(dirname "$0")/prof.gd" "$src/tools/_prof.gd"
for w in "$@"; do
 node "$(dirname "$0")/gdprofw.mjs" 6071 $o.$w.txt 400 > $o.$w.log 2>&1 & N=$!
 sleep 0.7
 timeout 150 "$G" --path "$src" --audio-driver Dummy --position 400,1500 --resolution 390x638 --disable-vsync --remote-debug tcp://127.0.0.1:6071 -s res://tools/_prof.gd -- --where=$w </dev/null > $o.$w.game 2>&1; echo "$w exit $?"
 sleep 1; kill $N 2>/dev/null; echo "== $w"; sed -n 1p $o.$w.txt; sed -n 3p $o.$w.txt
done
