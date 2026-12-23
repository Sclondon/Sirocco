extends SceneTree
## The choosing screen's flow: swear to each side in turn, glide down, check the run starts docked at that side's home
## (RunState.home_port), a tap skips the glide, then end the run and restart: the title comes back with the picker
## open on the side last sworn. Prints FLOW lines and "FLOW fails N"; stills of the glide to --out (optional).
##   "$G" --audio-driver Dummy --position 400,1500 --resolution 390x844 --path . -s res://tools/faction_flow_check.gd -- [--out=dir]

var main: Node
var f := 0
var side := 0
var fails := 0
var out := ""
var _at := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	main = load("res://main.tscn").instantiate()
	root.add_child(main)


func _check(ok: bool, what: String) -> void:
	print("FLOW ", "ok   " if ok else "FAIL ", what)
	if not ok:
		fails += 1


func _process(_d: float) -> bool:
	f += 1
	var t: TitleView = main.hud.title
	var s := f - _at
	if f == 40:
		t._open_pick()
		_at = f
	elif _at > 0 and side < 4:
		if s == 20:
			t.pick.target = side
		elif s == 80:
			_check(t.home == FactionPick.home_world(side), "side %d: title over %s" % [side, Data.planet_name(t.home)])
			t.pick.sworn.emit(side)
		elif s == 100 and out != "":
			root.get_texture().get_image().save_png("%s/glide_%d.png" % [out, side])
		elif s == 104 and side == 3: # a tap skips the rest of the glide
			var ev := InputEventMouseButton.new()
			ev.button_index = MOUSE_BUTTON_LEFT
			ev.pressed = true
			ev.position = Vector2(100, 400)
			root.push_input(ev)
		elif s == 110 and side == 3:
			_check(t._glide < 0.0 or t._glide >= TitleView.GLIDE_TIME, "a tap skips the glide (glide %.2f)" % t._glide)
		elif s == 260:
			_check(main.state == Main.S.PORT, "side %d: in port (state %d)" % [side, main.state])
			_check(main.run.side == side, "side %d: run.side %d" % [side, main.run.side])
			var docked: int = main.run.home
			_check(docked == FactionPick.home_world(side), "side %d: docked at %s" % [side, Data.planet_name(docked)])
			main.end_run()
		elif s == 280:
			main.restart()
		elif s == 320:
			_check(main.state == Main.S.TITLE, "restart: title (state %d)" % main.state)
			_check(t.pick.visible, "restart: picker open")
			_check(t.pick.side() == side, "restart: picker on the last side %d (%d)" % [side, t.pick.side()])
			side += 1
			_at = f
	if side >= 4 or f > 3000:
		print("FLOW fails ", fails)
		return true
	return false
