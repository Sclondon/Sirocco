# sh export.sh <project folder> <out folder>: a web export the driver can steer (rc_drive.gd added as an autoload, taken out
# again after). For measuring only, never to ship. Use a clean worktree with its own .godot.
G="/c/Program Files (x86)/Steam/steamapps/common/Godot Engine/godot.windows.opt.tools.64.exe"; P="$(dirname "$0")"
mkdir -p "$2"; cp "$1/project.godot" "$2.pg"; cp "$P/rc_drive.gd" "$1/rc_drive.gd"
grep -q RcDrive "$1/project.godot" || perl -pi -e 's/^(Voices=.*)$/$1\nRcDrive="*res:\/\/rc_drive.gd"/' "$1/project.godot"; grep RcDrive "$1/project.godot"
[ -d "$1/.godot/imported" ] || "$G" --headless --path "$1" --audio-driver Dummy --import </dev/null > "$2.imp" 2>&1
"$G" --headless --path "$1" --audio-driver Dummy --export-release Web "$2/index.html" </dev/null > "$2.log" 2>&1; echo exit $?
cp "$2.pg" "$1/project.godot"; mv "$1/rc_drive.gd" "$2.rc_used"
node "$1/tools/patch_web_gl.js" "$2/index.js" | tail -1; grep -E "ERROR|Parse" "$2.log" | head; ls -l "$2/index.pck"
