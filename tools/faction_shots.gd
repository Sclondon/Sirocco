extends SceneTree
## Stills of the choosing screen (FactionPick): one per side, each over its home world, plus one mid-swipe.
##   "$G" --audio-driver Dummy --position 400,1500 --resolution 390x844 --path . -s res://tools/faction_shots.gd -- --out=<dir>

var main: Node
var f := 0
var out := "user://faction_shots"
var side := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	main = load("res://main.tscn").instantiate()
	root.add_child(main)


func _process(_d: float) -> bool:
	f += 1
	var pick: FactionPick = main.hud.title.pick
	if f == 60:
		main.hud.title._open_pick()
		pick._t = 14.0
	var t := f - 60
	if t > 0 and t % 120 == 0 and side < 4:
		pick._t = 14.0 # (the ship mid-way across)
		pick.target = side
		pick.pos = side
	if t > 0 and t % 120 == 100 and side < 4:
		_save("%s/side_%d.png" % [out, side])
		side += 1
	if side == 4 and t % 120 == 30:
		pick.target = 1
		pick.pos = 1.45 # mid-swipe
		pick._drag = true
	if side == 4 and t % 120 == 50:
		_save("%s/swipe.png" % out)
		return true
	return false


func _save(p: String) -> void:
	root.get_texture().get_image().save_png(p)
	print("SHOT ", p)
