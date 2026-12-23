extends SceneTree
## Stills of the start screen (StartPick): the planet page for each side, the ship page for every hull.
##   "$G" --audio-driver Dummy --position 400,1500 --resolution 390x844 --path . -s res://tools/start_shots.gd -- --out=<dir>

var main: Node
var f := 0
var out := "user://start_shots"
var steps: Array = [] # [frame, callable]


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	main = load("res://main.tscn").instantiate()
	root.add_child(main)


func _process(_d: float) -> bool:
	f += 1
	if f == 60:
		main.hud.title._open_pick()
		var pick: StartPick = main.hud.title.pick
		var at := 60
		for s in 4:
			at += 70
			steps.append([at, func() -> void: pick.pick_side(s)])
			steps.append([at + 60, _save.bind("planet_%d" % s)])
		at += 70
		steps.append([at, func() -> void: pick._set_page(1)])
		for k in StartPick.hulls_for(pick.planet()).size():
			at += 40
			steps.append([at, func() -> void:
				pick.hull_id = pick.ships()[k]
				pick._show_hull()])
			steps.append([at + 30, _save.bind("ship_%d" % k)])
		steps.append([at + 40, func() -> void: quit()])
	for st: Array in steps:
		if st[0] == f:
			(st[1] as Callable).call()
	return false


func _save(name_: String) -> void:
	var p := "%s/%s.png" % [out, name_]
	root.get_texture().get_image().save_png(p)
	print("SHOT ", p)
