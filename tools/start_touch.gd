extends SceneTree
## Tap-through of the start screens (StartPick) with fake mouse presses at the controls' places: title play, the arrows, a
## tap on a neighbouring card and a swipe, next, the ship arrows and a swipe, back twice (to the title) and in again; then
## for the side given (--side=0..3, 0) next, launch in the Drifter, a tap to skip the deal, docked at its seat; a restart
## opens the screen on that side again. Prints TOUCH ok/FAIL lines and "TOUCH fails N".
##   "$G" --audio-driver Dummy --position 400,1500 --resolution 390x844 --path . -s res://tools/start_touch.gd [-- --side=2]

var main: Node
var f := 0
var fails := 0
var queue: Array = [] # callables, one run every 40 frames
var want := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--side="):
			want = int(a.substr(7))
	main = load("res://main.tscn").instantiate()
	root.add_child(main)


func _check(what: String, ok: bool) -> void:
	print("TOUCH ", "ok   " if ok else "FAIL ", what)
	if not ok:
		fails += 1


func _press(at: Vector2, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.position = at
	e.global_position = at
	root.push_input(e, true)


func _move(at: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = at
	e.global_position = at
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(e, true)


func _tap(at: Vector2) -> void:
	_press(at, true)
	_press(at, false)


func _tap_c(c: Control) -> void:
	_tap(c.get_global_rect().get_center())


func _swipe(a: Vector2, b: Vector2) -> void:
	_press(a, true)
	for i in range(1, 7):
		_move(a.lerp(b, i / 6.0))
	_press(b, false)


func _hidden_count() -> int:
	var t: TitleView = main.hud.title
	var s := Data.planet_system(t.home)
	var n := 0
	for v: VisualInstance3D in main.planets[t.home].find_children("*", "VisualInstance3D", true, false):
		if v.layers == 0:
			n += 1
	for v: VisualInstance3D in main.stars[s].find_children("*", "VisualInstance3D", true, false):
		if v.layers == 0:
			n += 1
	return n


func _process(_d: float) -> bool:
	f += 1
	if f == 60:
		_plan()
	if f > 60 and f % 40 == 0 and not queue.is_empty():
		(queue.pop_front() as Callable).call()
	if f > 3000:
		_check("finished in time", false)
		print("TOUCH fails ", fails)
		quit()
	return false


func _plan() -> void:
	var t: TitleView = main.hud.title
	var pick: StartPick = t.pick
	queue.append(func() -> void: _tap_c(t._play))
	queue.append(func() -> void:
		_check("play opens the pick", pick.visible and pick.page == 0)
		_check("the seat shown behind the pick", _hidden_count() == 0 and t.home == pick.planet()))
	var was := [0]
	var turned := func(what: String, by: int) -> void:
		_check(what, pick.side == posmod(was[0] + by, 4) and pick._shown == pick.side)
		_check(what + ": the title over its seat", t.home == RunState.home_port(pick.side))
	for k in 4:
		queue.append(func() -> void:
			was[0] = pick.side
			_tap_c(pick._right))
		queue.append(turned.bind("right arrow turns to the next side", 1))
	queue.append(func() -> void:
		was[0] = pick.side
		_tap_c(pick._left))
	queue.append(turned.bind("left arrow turns back", -1))
	queue.append(func() -> void:
		was[0] = pick.side
		var b := pick._card_box()
		_tap(Vector2(b.end.x + b.size.x * 0.1, b.get_center().y)))
	queue.append(turned.bind("a tap on a neighbour takes it", 1))
	queue.append(func() -> void:
		was[0] = pick.side
		var c := pick._card_box().get_center()
		var w := pick._card_box().size.x * 0.4
		_swipe(c + Vector2(w, 0), c - Vector2(w, 0)))
	queue.append(turned.bind("a swipe turns the row", 1))
	queue.append(func() -> void: _tap_c(pick._next))
	queue.append(func() -> void: _check("next opens the ship page", pick.page == 1))
	var hw := [0]
	queue.append(func() -> void:
		hw[0] = pick.hull()
		_tap_c(pick._right))
	queue.append(func() -> void:
		_check("right arrow steps the ship", pick.hull() != hw[0])
		hw[0] = pick.hull()
		_tap_c(pick._left))
	queue.append(func() -> void:
		_check("left arrow steps back", pick.hull() != hw[0])
		hw[0] = pick.hull()
		var c := pick._view_rect().get_center()
		_swipe(c - Vector2(80, 0), c + Vector2(80, 0)))
	queue.append(func() -> void: _check("a swipe on the ship steps", pick.hull() != hw[0]))
	queue.append(func() -> void: _tap_c(pick._back))
	queue.append(func() -> void:
		_check("back to the side page", pick.page == 0)
		_tap_c(pick._back))
	queue.append(func() -> void:
		_check("back again closes the pick", not pick.visible and t._play.visible)
		_check("title world drawn again", _hidden_count() == 0 and t.home == t.world)
		_tap_c(t._play))
	queue.append(func() -> void:
		_check("play opens it again", pick.visible)
		pick.pick_side(want))
	queue.append(func() -> void:
		_check("side %d chosen" % want, pick.side == want)
		_tap_c(pick._next))
	queue.append(func() -> void:
		var own := pick.ships().filter(func(h: int) -> bool: return StartPick.is_house(h) and not pick.is_locked(h, pick.planet()))
		_check("the side's three house ships can be taken, the seat's first", own.size() >= 3 and pick.ships()[0] == Data.house_hull(pick.planet()))
		pick.hull_id = Data.hull_index("Drifter")
		pick._show_hull()
		_check("Drifter can be taken", not pick.locked())
		_tap_c(pick._next))
	queue.append(func() -> void:
		_check("launch starts the run at the seat of side %d" % want, main.state == Main.S.PORT and main.run.side == want and main.docked_at == RunState.home_port(want))
		_check("the deal is playing", pick.visible and pick.page == 2 and not pick._dealt.is_empty())
		_check("the real world drawn for the glide", _hidden_count() == 0)
		_check("the title ship hidden over the deal", not main.ship.visible)
		_tap(pick.size * 0.5))
	queue.append(func() -> void: pass)
	queue.append(func() -> void: pass)
	queue.append(func() -> void: pass)
	queue.append(func() -> void: pass)
	queue.append(func() -> void: pass)
	queue.append(func() -> void:
		_check("a tap skips the deal and it closes", not pick.visible)
		# (shown again, or hidden by PortView while docked, which shows it on undocking)
		var pv: Array = main.hud.port.find_children("*", "PortView", true, false)
		var held: bool = not pv.is_empty() and bool(pv[0].get("_hid_ship"))
		_check("the ship shown again (or held by the port view)", main.ship.visible or held)
		_check("the run has a hand", main.run != null and not main.run.hand.is_empty())
		main.restart())
	queue.append(func() -> void: pass)
	queue.append(func() -> void:
		_check("a restart opens on that side", pick.visible and pick.side == want and t.home == RunState.home_port(want))
		print("TOUCH fails ", fails)
		quit())
