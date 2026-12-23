extends SceneTree
## The hand opened in flight (scripts/ui/hand_view.gd): fake fingers tap the towed line, raise a card, sort, group
## the sets, pull a spice card onto the fuel bubble, close by a tap outside; checks the game holds and the line comes
## back. Stills at each step (<out>/<w>x<h>_*.png); --clip films the opening and closing (every 2nd frame).
## "$G" --path . --audio-driver Dummy --fixed-fps 30 --position 400,1500 --resolution 390x844 -s res://tools/hand_view_check.gd -- --out=<dir> [--clip]
## Prints HAND lines and "HAND fails N".

var out := "user://hand_view_check"
var clip := false
var fails := 0
var main: Main
var hv: HandView
var _film := ""
var _frame := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		if a == "--clip":
			clip = true
	DirAccess.make_dir_recursive_absolute(out)
	_run()


func _tag() -> String:
	var s := root.get_visible_rect().size
	return "%dx%d" % [int(s.x), int(s.y)]


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s_%s.png" % [out, _tag(), name])


func _check(what: String, ok: bool, more := "") -> void:
	print("HAND %s %s %s" % ["ok  " if ok else "FAIL", what, more])
	if not ok:
		fails += 1


func _frames(n: int) -> void:
	for f in n:
		await process_frame
		if clip and _film != "":
			_frame += 1
			if _frame % 2 == 0:
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png("%s/clip_%s_%03d.png" % [out, _film, _frame / 2])


func _touch(at: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = 0
	e.position = root.get_final_transform() * at
	e.pressed = pressed
	Input.parse_input_event(e)


func _drag(at: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = 0
	e.position = root.get_final_transform() * at
	Input.parse_input_event(e)


func _tap(a: Vector2) -> void:
	_touch(a, true)
	await _frames(2)
	_touch(a, false)
	await _frames(3)


## Where hand card i is on the screen (viewport units) while the hand is open.
func _card(i: int) -> Vector2:
	for c: Dictionary in hv._cards:
		if int(c.i) == i:
			return hv.get_global_transform_with_canvas() * (c.cur.pos as Vector2)
	return Vector2.INF


## The part of hand card i that shows in the overlapped row: its left strip (HandView.SHOW of it), not its middle,
## which the next card covers.
func _strip(i: int) -> Vector2:
	for c: Dictionary in hv._cards:
		if int(c.i) == i:
			var p: Dictionary = c.cur
			var local := (p.pos as Vector2) + Vector2(-float(p.w) * 0.25, 0.0).rotated(float(p.a))
			return hv.get_global_transform_with_canvas() * local
	return Vector2.INF


func _hand(n: int) -> void:
	var picks := [Cards.make(0, 7), Cards.make(2, 7), Cards.make(1, 4), Cards.make(1, 5), Cards.make(1, 6),
		Cards.make(3, 11), Cards.make(0, 2), Cards.make(2, 13), Cards.make(3, 9), Cards.make(3, 3), Cards.make(3, 12),
		Cards.make(0, 10)]
	main.run.hand.clear()
	main.run.hand_from.clear()
	for k in n:
		main.run.hand.append(picks[k % picks.size()])
		main.run.hand_from.append([-1, 1.0, 0])


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	for i in 5:
		await process_frame
	main.start_run()
	main.undock()
	await _frames(20)
	main.traffic.enabled = false
	hv = main.hud.hand_view
	_hand(7)
	main.run.levels["hold"] = 2
	# open flight, cruising
	main.orbit_planet = -1
	main.orbit_body = -1
	main.orbit_star = -1
	main.set("_orbit_t", 0.0)
	main.set("_leaving", -1)
	main.set("_ride", -1)
	main.ship.sphere = false
	main.ship.basis = Basis()
	main.ship.position = Vector3(2600, 0, 5500)
	main.ship.heading = atan2(-1.0, -0.3)
	main.ship.rotation.y = main.ship.heading
	main.ship.speed = main.ship.max_speed
	main.hud.lever.set_lever(1.0)
	main.hud.show_flight()
	await _frames(90)
	var tow: CardTow = main.lanes.tow
	_check("the line is drawn", tow.screen_cards.size() == 7, str(tow.screen_cards.size()))
	await _shot("line")
	# a tap on the line opens the hand and holds the game
	var e: Dictionary = tow.screen_cards[tow.screen_cards.size() / 2]
	_film = "open"
	await _tap(e.pos)
	await _frames(14)
	_film = ""
	_check("a tap on the line opens the hand", hv.open and hv._cards.size() == 7, str(hv.open))
	_check("the game holds", main.state == Main.S.POPUP)
	_check("the line hides", tow.hide_line)
	await _shot("open")
	var day0: float = main.run.day
	await _frames(30)
	_check("days stand still", is_equal_approx(main.run.day, day0), "%.3f -> %.3f" % [day0, main.run.day])
	# a tap raises a card large; a second lowers it
	var i0: int = hv._order()[3]
	var aim := _strip(i0)
	await _tap(aim)
	await _frames(12)
	_check("a tap raises a card", hv._raised == i0, "%d at %s (the card under it: %d)" % [hv._raised, str(aim), hv._card_at(hv.get_global_transform_with_canvas().affine_inverse() * aim)])
	await _shot("raised")
	await _tap(_card(i0))
	await _frames(12)
	_check("a tap lowers it", hv._raised == -1)
	# sort and sets keys
	var mid := func(b: Control) -> Vector2: return hv.get_global_transform_with_canvas() * (b.position + b.size * 0.5)
	_check("the keys show", hv._sort_b.visible and hv._sets_b.visible)
	var was := hv.sort_by_suit
	await _tap(mid.call(hv._sort_b))
	await _frames(12)
	_check("the sort key sorts", hv.sort_by_suit != was)
	await _shot("sorted")
	await _tap(mid.call(hv._sets_b))
	await _frames(14)
	_check("the sets key groups the sets", hv.sets_on and hv._labels.size() >= 1, "%d names" % hv._labels.size())
	await _shot("sets")
	await _tap(mid.call(hv._sets_b))
	await _frames(10)
	# a spice card pulled onto the fuel bubble dissolves into the tank
	main.run.fuel = main.run.fuel_max() * 0.3
	var si := -1
	for x in main.run.hand.size():
		if main.run.spice_fill(x) > 0.0:
			si = x
	var b = main.hud.console.bubble
	if si >= 0 and b != null:
		var n0 := main.run.hand.size()
		var f0 := main.run.fuel
		var a := _card(si)
		var to: Vector2 = b.get_global_transform_with_canvas() * (b.size * 0.5)
		_touch(a, true)
		await _frames(2)
		for q in 12:
			_drag(a.lerp(to, (q + 1.0) / 12.0))
			await _frames(1)
		await _shot("pull_spice")
		_touch(to, false)
		await _frames(16)
		_check("a spice card on the bubble fills the tank", main.run.hand.size() == n0 - 1 and main.run.fuel > f0,
				"hand %d fuel %.1f -> %.1f" % [main.run.hand.size(), f0, main.run.fuel])
		_check("the hand view follows", hv._cards.size() == n0 - 1, str(hv._cards.size()))
	else:
		_check("a spice card and the bubble", false, "%d %s" % [si, b])
	# a non-spice card dropped on the bubble is refused
	var ni := -1
	for x in main.run.hand.size():
		if main.run.spice_fill(x) <= 0.0:
			ni = x
			break
	if ni >= 0 and b != null:
		var n1 := main.run.hand.size()
		var a := _card(ni)
		var to: Vector2 = b.get_global_transform_with_canvas() * (b.size * 0.5)
		_touch(a, true)
		await _frames(2)
		for q in 12:
			_drag(a.lerp(to, (q + 1.0) / 12.0))
			await _frames(1)
		_touch(to, false)
		await _frames(16)
		_check("a plain card on the bubble stays", main.run.hand.size() == n1)
	# a tap outside closes, and flight resumes
	_film = "close"
	await _tap(hv.get_global_transform_with_canvas() * Vector2(hv.size.x * 0.5, hv.size.y * 0.08))
	await _frames(16)
	_film = ""
	_check("a tap outside closes", not hv.open and hv._cards.is_empty())
	_check("flight resumes", main.state == Main.S.FLY)
	_check("the line comes back", not tow.hide_line)
	await _frames(30)
	_check("the line is drawn again", tow.screen_cards.size() == main.run.hand.size(), str(tow.screen_cards.size()))
	# an empty hand has nothing to tap
	main.run.hand.clear()
	main.run.hand_from.clear()
	await _frames(20)
	await _tap(Vector2(root.get_visible_rect().size.x * 0.5, root.get_visible_rect().size.y * 0.6))
	await _frames(6)
	_check("an empty hand opens nothing", not hv.open)
	print("HAND fails %d" % fails)
	quit()
