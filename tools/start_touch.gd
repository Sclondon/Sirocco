extends SceneTree
## Tap-through of the start screens (StartPick) with fake mouse presses at the controls' places: title play, every
## side tab, a sister world, a swipe on the world, next, the ship arrows and a swipe, back twice (to the title) and in
## again, launch in the Drifter, a tap to skip the deal; then that the title's home system is drawn again, the ship
## shown and the pick closed. Prints TOUCH ok/FAIL lines and "TOUCH fails N".
##   "$G" --audio-driver Dummy --position 400,1500 --resolution 390x844 --path . -s res://tools/start_touch.gd

var main: Node
var f := 0
var fails := 0
var queue: Array = [] # callables, one run every 12 frames


func _initialize() -> void:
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
	if f > 60 and f % 12 == 0 and not queue.is_empty():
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
		_check("title world hidden behind the pick", _hidden_count() > 0))
	for s in [1, 2, 3, 0]:
		queue.append(func() -> void: _tap_c(pick._tabs[s]))
		queue.append(func() -> void:
			_check("tab %d picks side %d" % [s, s], pick.side == s)
			_check("tab %d: title world still hidden" % s, _hidden_count() > 0))
	var was := [0]
	queue.append(func() -> void:
		was[0] = pick.spot
		var k := (pick.spot + 1) % StartPick.starts(pick.side).size()
		_tap(pick._sister_at(k)))
	queue.append(func() -> void: _check("a sister tap takes it", pick.spot != was[0]))
	queue.append(func() -> void:
		was[0] = pick.spot
		var c := pick._view_rect().get_center()
		_swipe(c + Vector2(80, 0), c - Vector2(80, 0)))
	queue.append(func() -> void: _check("a swipe on the world steps", pick.spot != was[0]))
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
		_check("back to the planet page", pick.page == 0)
		_tap_c(pick._back))
	queue.append(func() -> void:
		_check("back again closes the pick", not pick.visible and t._play.visible)
		_check("title world drawn again", _hidden_count() == 0)
		_tap_c(t._play))
	queue.append(func() -> void:
		_check("play opens it again", pick.visible)
		_tap_c(pick._next))
	queue.append(func() -> void:
		pick.hull_id = Data.hull_index("Drifter")
		pick._show_hull()
		_check("Drifter can be taken", not pick.locked())
		_tap_c(pick._next))
	queue.append(func() -> void:
		_check("launch starts the run in port", main.state == Main.S.PORT)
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
		print("TOUCH fails ", fails)
		quit())
