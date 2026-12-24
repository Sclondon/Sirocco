extends SceneTree
## Selling into the planet's cards (scratch check for the trade page's combo display): a set hand and table, then by
## fake fingers: the quiet rims, a hand 9 pressed (the table's pair lights), pulled onto the pair, a J tapped (a second
## group), a table 9 bought (it leaves its group) and put back, the seal (the flash), after (used cards plain).
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x638 -s res://tools/_combo_shots.gd -- --out=<dir> [--clip]
## --clip: only the one card onto the pair and the seal, every 2nd frame into <out>/clip (run with --fixed-fps 30).

var out := "user://combo_shots"
var clip := false
var station := false # --station: at the first station (a table of three)
var main: Main
var port: PortUI
var ex: TradeExchange
var _n := 0
var _rec := false


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a == "--station":
			station = true
		elif a == "--clip":
			clip = true
	DirAccess.make_dir_recursive_absolute(out + "/clip")
	process_frame.connect(_on_frame)
	_run()


func _on_frame() -> void:
	if not _rec:
		return
	_n += 1
	if _n % 2 == 0:
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/clip/f%04d.png" % [out, _n / 2])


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
	await _frames(4)


func _mid(c: Control) -> Vector2:
	return c.get_global_rect().get_center()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _wait(sec: float) -> void:
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < sec * 1000.0:
		await process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("SHOT ", name)


func _accept_at() -> Vector2:
	var d := port.get_node_or_null("TradeDesk") as TradeDesk
	if d == null:
		return _mid(ex._ok_b)
	return d.get_global_transform_with_canvas() * d.symbol_at("KeyAccept")


func _hk(c: int) -> int: # the hand tile showing card c
	var run := main.run
	for k in ex._order.size():
		if run.hand[ex._order[k]] == c:
			return k
	return -1


func _state(what: String) -> void:
	var t0 := Time.get_ticks_usec()
	ex.refresh()
	var t1 := Time.get_ticks_usec()
	var t2 := Time.get_ticks_usec()
	for i in main.run.hand.size():
		main.run.sell_joins(port.planet, i, ex.give, ex.take)
	print("TIME refresh %d us, sell_joins all %d us (hand %d)" % [t1 - t0, Time.get_ticks_usec() - t2, main.run.hand.size()])
	var g: Array = ex._groups().map(func(x: Dictionary) -> String: return "%s hand%s table%s" % [x.m.kind, x.hand, x.table])
	print("STATE %s joinable %s groups %s net %s used %s" % [what, ex._joinable, g, ex._q.get("net", 0), main.run.table_used(port.planet)])


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(30)
	main.start_run()
	main.traffic.enabled = false
	await _wait(3.0)
	port = main.hud.port
	ex = port._exchange
	TradeExchange._sets_shown = true
	ex.show_sets(false)
	var run := main.run
	if station: # (a station's table of three)
		var sp: int = Data.stations()[0]
		main.undock()
		await _wait(0.3)
		main.ship.position = Data.station(sp).pos + Vector3(40, 0, 0)
		main._dock(sp, false)
		await _wait(2.5)
		port = main.hud.port
		ex = port._exchange
	var p := port.planet
	run.tables[p] = [Cards.make(0, 9), Cards.make(2, 9), Cards.make(1, 3), Cards.make(3, 12), Cards.make(0, 5), Cards.make(2, 11)]
	if station:
		run.tables[p] = [Cards.make(0, 9), Cards.make(2, 9), Cards.make(3, 12)]
	print("PORT ", p, " ", port.place_name())
	run.used[p] = {}
	run.hand = [Cards.make(3, 9), Cards.make(1, 11), Cards.make(0, 2), Cards.make(1, 7), Cards.make(2, 13), Cards.make(3, 14), Cards.make(0, 7)]
	run.hand_from = []
	for k in run.hand.size():
		run.hand_from.append([-1, -10.0, 0])
	run.gold = maxi(run.gold, 5000)
	run._sync()
	ex.clear()
	port.refresh()
	ex.enter(TradeExchange.ENTER_TIME)
	await _wait(TradeExchange.ENTER_TIME + 0.4)
	ex.finish()
	await _frames(6)
	_state("quiet")
	var nine := _hk(Cards.make(3, 9))
	var a := _mid(ex._hcards[nine])
	var b := _mid(ex._tcards[0]).lerp(_mid(ex._tcards[1]), 0.5)
	if clip:
		_rec = true
		await _wait(0.6)
	else:
		await _shot("c0_quiet")
	_touch(a, true) # the 9 pressed: the pair of 9s on the table lights
	await _wait(0.5)
	if not clip:
		await _shot("c1_press")
	for k in 18: # pulled onto the pair
		_drag(a.lerp(b, (k + 1.0) / 18.0))
		await _frames(1)
	_touch(b, false)
	await _wait(1.4)
	_state("one group")
	if not clip:
		ex._finish_build()
		await _frames(4)
		await _shot("c2_group")
		await _tap(_mid(ex._hcards[_hk(Cards.make(2, 13))])) # the K: a second group, a run with the table's J and Q
		await _wait(1.2)
		ex._finish_build()
		await _frames(4)
		_state("two groups")
		await _shot("c3_two")
		await _tap(_mid(ex._tcards[1])) # a table 9 bought: it leaves its group
		await _wait(1.0)
		ex._finish_build()
		await _frames(4)
		_state("bought one")
		await _shot("c4_bought")
		await _tap(_mid(ex._tcards[1])) # and put back
		await _wait(1.0)
		ex._finish_build()
		await _frames(4)
	await _wait(TradeExchange.KEY_LOCK + 0.1)
	var g0 := run.gold
	await _tap(_accept_at())
	if not clip:
		await _wait(0.12)
		await _shot("c5_flash")
		await _wait(0.3)
		await _shot("c6_flash_late")
	await _wait(1.4)
	print("SEAL gold %d -> %d" % [g0, run.gold])
	_state("after")
	if not clip:
		await _shot("c7_after")
		var tn := _hk(Cards.make(0, 7)) # a hand 7 pressed after: nothing of the used table lights
		if tn >= 0:
			_touch(_mid(ex._hcards[tn]), true)
			await _wait(0.3)
			await _shot("c8_after_press")
			_touch(_mid(ex._hcards[tn]), false)
			await _frames(4)
	_rec = false
	print("DONE")
	quit()
