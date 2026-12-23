extends SceneTree
## The run's end wins over any open box (Main._close_boxes, the guard in Main._resume): ends the run with a trader's
## reply box up and then taps where its Done was; with the swap view open and taps its deny; with the hand view open;
## docked with an order letter open. Each time the end card must stay and flight must not resume.
## Prints END lines and "END fails N".
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x844 -s res://tools/end_wins_check.gd -- --out=<dir>

var out := "user://end_wins_check"
var main: Main
var fails := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _wait(sec: float) -> void:
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < sec * 1000.0:
		await process_frame


func _check(what: String, ok: bool, note := "") -> void:
	print("END %-44s %s %s" % [what, "ok" if ok else "FAIL", note])
	if not ok:
		fails += 1


func _touch(at: Vector2, down: bool) -> void:
	var t := InputEventScreenTouch.new()
	t.index = 0
	t.pressed = down
	t.position = root.get_final_transform() * at
	Input.parse_input_event(t)


func _tap_at(at: Vector2) -> void:
	_touch(at, true)
	await _frames(2)
	_touch(at, false)
	await _frames(4)


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var s := DisplayServer.window_get_size()
	root.get_texture().get_image().save_png("%s/%dx%d_%s.png" % [out, s.x, s.y, name])


func _fresh() -> void:
	main.start_run()
	main.undock()
	main.traffic.enabled = false
	await _frames(40)


func _ended(what: String) -> void:
	await _wait(TalkBox.REPLY_TIME + 0.5)
	_check(what + ": state stays END", main.state == Main.S.END, "state %d" % main.state)
	_check(what + ": end card shown", main.hud.popup.is_visible_in_tree())
	_check(what + ": no box left open", not main.talk.visible and not (main.has_meta("swap_view") and (main.get_meta("swap_view") as SwapView).visible))


func _trader() -> int:
	var lt: LaneTraders = main.run.traders
	lt.list[0].hand = [Cards.make(1, 9), Cards.make(2, 6), Cards.make(0, 11)]
	lt.list[0].paid = [300, 120, 900]
	lt.list[0].cap = 7
	lt.list[0].gold = 3000
	return 0


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(5)
	# 1. a trader's reply box up, the run ends, then a tap where Done was
	await _fresh()
	var i := _trader()
	main.meet_lane_trader(i, "trader")
	await _frames(20)
	var opts: Array = main.talk._spec.get("choices", [])
	var done_at := (main.talk._choices.get_child(opts.size() - 1) as Control).get_global_rect().get_center()
	main.talk.choose(opts.size() - 1) # "no": its reply line is up, Done to come
	await _frames(10)
	_check("reply box up", main.talk.visible and main.talk._reply_t >= 0.0)
	main.end_run()
	await _frames(4)
	await _tap_at(done_at)
	await _tap_at(main.talk.get_global_rect().get_center())
	await _shot("end_over_reply")
	await _ended("reply box")
	# 2. the swap view open
	await _fresh()
	i = _trader()
	main.meet_lane_trader(i, "trader")
	await _frames(20)
	main.talk.choose(0, true)
	await _frames(20)
	var sv: SwapView = main.get_meta("swap_view") if main.has_meta("swap_view") else null
	_check("swap view open", sv != null and sv.visible)
	if sv != null:
		var deny_at := sv._deny.get_global_rect().get_center()
		main.end_run()
		await _frames(4)
		await _tap_at(deny_at)
		await _ended("swap view")
	# 3. the hand view open
	await _fresh()
	var hv := main.hud.hand_view
	hv.open_at()
	await _wait(0.5)
	_check("hand view open", hv.open and main.state == Main.S.POPUP, "open %s state %d" % [hv.open, main.state])
	main.end_run()
	await _wait(0.8)
	_check("hand view: swept away", not hv.open)
	await _tap_at(main.hud.popup.get_global_rect().get_center() + Vector2(0, -200))
	await _ended("hand view")
	# 4. docked, an order letter open
	await _fresh()
	var ex: TradeExchange = main.hud.port._exchange
	var p := Data.markets()[0] as int
	main.hud.show_port(p)
	await _frames(20)
	if main.run.demands.is_empty(): # (a fresh run may have none: the sets list instead)
		ex.show_sets(true)
		await _frames(10)
		_check("sets list open", ex._sets_panel.visible)
		main.end_run()
		await _frames(10)
		_check("sets list: shut", not ex._sets_panel.visible)
		await _ended("sets list")
	else:
		ex._demand_card.open(main.run, 0, main.hud.port.skin, p)
		await _frames(10)
		_check("letter open", ex._demand_card.visible)
		main.end_run()
		await _frames(10)
		_check("letter: shut", not ex._demand_card.visible)
		await _ended("letter")
	print("END fails ", fails)
	quit()
