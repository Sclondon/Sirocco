extends SceneTree
## Scratch (look pass): the trade desk's crest with the coin and the money: no deal, a gain, a loss you can't afford,
## then the shipyard and ships pages. Prints CREST lines (the crest's ring and the hand's top, in px).
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x638 -s res://tools/_crest_shots.gd -- --out=<dir>

var out := "user://crest_shots"
var main: Main
var port: PortUI
var ex: TradeExchange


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


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var sz := DisplayServer.window_get_size()
	root.get_texture().get_image().save_png("%s/%dx%d_%s.png" % [out, sz.x, sz.y, name])
	var d := _desk()
	if d != null:
		var xf := d.get_global_transform_with_canvas()
		var k := root.get_final_transform().get_scale().x
		var cr := d.crest_rect()
		var top := (xf * cr.position).y * k
		var bot := (xf * cr.end).y * k
		var hand := INF
		for c in ex._hold.get_children():
			if c is Control and (c as Control).visible:
				hand = minf(hand, (c as Control).get_global_rect().position.y * k)
		print("CREST %s top %.0f bottom %.0f hand %.0f px" % [name, top, bot, hand])
	print("SHOT ", name)


func _desk() -> TradeDesk:
	return port.get_node_or_null("TradeDesk") as TradeDesk


func _set_hand(n: int) -> void:
	var run := main.run
	var picks := [Cards.make(0, 7), Cards.make(2, 7), Cards.make(1, 4), Cards.make(1, 5), Cards.make(1, 6),
		Cards.make(3, 11), Cards.make(0, 2), Cards.make(2, 13), Cards.make(3, 9)]
	run.levels["hold"] = maxi(0, n - (run.capacity() - int(run.levels["hold"]) * RunState.HOLD_STEP) + 1)
	var h: Array[int] = []
	for k in n:
		h.append(picks[k % picks.size()])
	run.hand = h
	run.hand_from = []
	for k in n:
		run.hand_from.append([-1, -10.0, 0])
	run._sync()
	ex.clear()
	port.refresh()


func _deal(sold: int, bought: int) -> void:
	_set_hand(7)
	ex.enter(TradeExchange.ENTER_TIME)
	await _wait(TradeExchange.ENTER_TIME + 0.3)
	ex.finish()
	await _frames(3)
	var idx: Array = []
	for k in sold:
		idx.append(ex._order[k + 1])
	if not idx.is_empty():
		ex.deal_cards(idx)
	for j in bought:
		ex.toggle_take(j * 2)
	ex._finish_build()
	await _wait(0.6)
	_desk().set_deal(ex._pay_l.text.to_int())


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(30)
	main.start_run()
	main.traffic.enabled = false
	await _wait(3.0)
	port = main.hud.port
	ex = port._exchange
	main.run.gold = 2480
	await _deal(0, 0)
	_desk().set_deal(0)
	await _wait(0.5)
	if "--nan" in OS.get_cmdline_user_args(): # (layouts not real yet, as a page's first frames: the desk must refuse them and come back)
		for i in 3:
			_desk().lay_wide(Rect2(0, 0, 0, 0), Rect2(0, 0, NAN, 10))
			_desk().lay_portrait(NAN)
			_desk().place(Vector2(NAN, NAN), Vector2.INF, NAN)
			print("NAN lay_ok ", _desk().lay_ok)
			await process_frame
		await _wait(0.5)
		print("NAN after lay_ok ", _desk().lay_ok)
	await _shot("none")
	await _deal(2, 0)
	await _shot("gain")
	main.run.gold = 60
	await _wait(1.0)
	await _deal(0, 2)
	await _shot("loss_short")
	ex.clear()
	_desk().set_deal(0)
	main.run.gold = 2480
	for i in [1, 2]:
		port.show_tab(i)
		await _wait(0.8)
		await _shot("page%d" % i)
	print("DONE")
	quit()
