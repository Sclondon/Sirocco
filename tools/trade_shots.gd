extends SceneTree
## The exchange (TradeExchange) driven by fake touches, with stills: plain, mid drag, a pending exchange ready to
## approve, a full hold; then buy, sell, mixed, drag back (toward the other half), scroll (along a half) and not enough
## money, each checked against the run's numbers.
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x844 -s res://tools/trade_shots.gd -- --out=<dir> [--at=<planet name>]

var out := "user://trade_shots"
var at_name := ""
var main: Main
var ex: TradeExchange
var fails := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--at="):
			at_name = a.substr(5)
	DirAccess.make_dir_recursive_absolute(out)
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var s := DisplayServer.window_get_size()
	var path := "%s/%dx%d_%s.png" % [out, s.x, s.y, name]
	img.save_png(path)
	print("SHOT ", path)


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


## A finger pulled from a to b in steps (stop: leave it down at b).
func _pull(a: Vector2, b: Vector2, steps := 10, lift := true) -> void:
	_touch(a, true)
	await _frames(2)
	for k in steps:
		_drag(a.lerp(b, (k + 1.0) / steps))
		await _frames(1)
	if lift:
		_touch(b, false)
		await _frames(3)


func _tap(a: Vector2) -> void:
	_touch(a, true)
	await _frames(2)
	_touch(a, false)
	await _frames(3)


func _row(side: int, g: int) -> Control:
	return ex._rows[side][g]["panel"]


## Scrolls a row into view first (short screens hold only a few), then gives its middle.
func _at(side: int, g: int) -> Vector2:
	(ex._cols[side]["scroll"] as ScrollContainer).ensure_control_visible(_row(side, g))
	await _frames(3)
	return _mid(_row(side, g))


func _mid(c: Control) -> Vector2:
	return c.get_global_rect().get_center()


func _col(side: int) -> Vector2:
	return _mid(ex._cols[side]["panel"])


func _check(what: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(20)
	main.start_run()
	main.traffic.enabled = false
	if at_name != "":
		for i in Data.PLANETS.size():
			if Data.planet_name(i) == at_name:
				main.docked_at = i
				main.hud.port.open(i)
	await _frames(30)
	var port: PortUI = main.hud.port
	port.show_tab(0)
	ex = port._exchange
	var run := main.run
	run.cargo[2] = 6 # some ore and spice aboard, so both sides have rows
	run.cargo[Data.SPICE] = 3
	run.paid[2] = 6 * 30
	port.refresh()
	await _frames(10)
	await _shot("plain")
	await _tap(Vector2(20, 20)) # (the first fake touch only wakes the pointer)
	# buy: pull water from the shop to the hold
	var g0 := run.gold
	await _pull(await _at(1, 0), _col(0))
	_check("drag buy pends one water", ex.pending[0] == 1 and run.gold == g0)
	# mid drag still: pick up silk and hold it over the hold side
	await _pull(await _at(1, 4), _col(0), 10, false)
	await _frames(4)
	await _shot("mid_drag")
	var gi: Node3D = ex._stage._items[Data.GOODS.size() + 4]
	print("ghost visible=", gi.visible, " scale=", gi.scale.x, " pos=", gi.position, " finger=", ex._finger, " carrying=", ex._carrying)
	_touch(_col(0), false)
	await _frames(3)
	_check("drop parts pends one", ex.pending[4] == 1)
	# sell: tap an ore in the hold
	await _tap(await _at(0, 2))
	_check("tap sells one ore", ex.pending[2] == -1)
	# drag back: pull the water stack (now on the hold side) back to the shop
	await _pull(await _at(0, 0), _col(1))
	_check("drag back cancels the water", ex.pending[0] == 0)
	# more with + and all
	ex._nudge(2, -1)
	ex._all(1, Data.SPICE)
	await _frames(3)
	_check("all sells all spice", ex.pending[Data.SPICE] == -3)
	await _frames(5)
	await _shot("pending")
	# mixed approve: the quote must be what the trade does
	var q := ex.quote()
	var gold_before := run.gold
	var ok := ex.approve()
	_check("approve mixed", ok and run.gold == int(q["gold"]) and run.cargo[2] == 4 and run.cargo[4] == 1 and run.cargo[Data.SPICE] == 0)
	print("mixed: pay ", q["pay"], " gold ", gold_before, " -> ", run.gold)
	# not enough money: buy far more relics than the gold covers
	for k in 30:
		ex.move(1, 6)
	await _frames(3)
	var q2 := ex.quote()
	_check("short of money blocks approve", not q2["gold_ok"] and ex._ok_b.disabled and not ex.approve())
	await _shot("short")
	ex.clear()
	# split vs whole: three relics in one exchange cost what three exchanges of one cost
	run.gold = 5000
	var saved: Array = (run.factors[port.planet] as Array).duplicate()
	for k in 3:
		ex.move(1, 6)
	var whole := int(ex.quote()["pay"])
	ex.clear()
	var split := 0
	for k in 3:
		ex.move(1, 6)
		split += int(ex.quote()["pay"])
		ex.approve()
	_check("split costs the same as whole (%d vs %d)" % [whole, split], whole == split)
	run.factors[port.planet] = saved
	# a full hold: one or more of every good, so the hold runs off its edge
	var keep_cargo := run.cargo.duplicate()
	for g in Data.GOODS.size():
		run.cargo[g] = 0
	var left := run.capacity()
	for g in Data.GOODS.size():
		run.cargo[g] = mini(left, 2 + g % 3)
		left -= run.cargo[g]
	port.refresh()
	await _frames(6)
	await _shot("full_hold")
	# scroll: a pull along the hold (sideways stacked, up-down side by side) scrolls it and moves nothing
	var sc := ex._cols[0]["scroll"] as ScrollContainer
	var before := ex.pending.duplicate()
	sc.scroll_horizontal = 0
	sc.scroll_vertical = 0
	await _frames(3)
	var s0 := sc.scroll_horizontal + sc.scroll_vertical
	var first := _mid(_row(0, 0))
	await _pull(first, first - (Vector2(260, 0) if ex.stacked else Vector2(0, 260)), 12)
	await _frames(20)
	var s1 := sc.scroll_horizontal + sc.scroll_vertical
	_check("scroll moves the hold (%d -> %d) and nothing pends" % [s0, s1], s1 > s0 and ex.pending == before)
	await _shot("scrolled")
	for g in Data.GOODS.size():
		run.cargo[g] = keep_cargo[g]
	port.refresh()
	await _frames(6)
	await _shot("shop_end")
	# spice grades: buy, sell and refuel with each
	for g in Data.SPICES:
		run.gold = 5000
		ex.clear()
		ex.move(1, g)
		ex.approve()
		var had := run.cargo[g]
		ex.move(0, g)
		ex.approve()
		_check("%s bought then sold" % Data.GOODS[g]["name"], had >= 1 and run.cargo[g] == had - 1)
		run.cargo[g] = 1
		run.fuel = run.fuel_max() - Data.fuel_per(g)
		run.fill(port.planet)
		_check("%s crate fills the tank by %.1f" % [Data.GOODS[g]["name"], Data.fuel_per(g)], run.cargo[g] == 0 and run.fuel > run.fuel_max() - 0.01)
	run.fuel = 1.0
	var gb := run.gold
	run.fill(port.planet)
	print("fill bought ", Data.GOODS[run.fuel_grade(port.planet)]["name"], " here for ", gb - run.gold)
	_check("fill with no hold spice tops up", run.fuel > run.fuel_max() - 0.01)
	print("DONE fails=", fails)
	quit()
