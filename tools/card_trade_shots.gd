extends SceneTree
## The card trade screen: stills of hands of several sizes in the cargo tray, a set lit up, the hint marks, and a clip of
## the deal's value building (frames into <out>/build/).
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x844 -s res://tools/card_trade_shots.gd -- --out=<dir> [--hands=2,8,18] [--build] [--time]

var out := "user://card_trade_shots"
var hands := [8]
var build := false
var timing := false
var main: Main
var port: PortUI
var ex: TradeExchange


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--hands="):
			hands = Array(a.substr(8).split(",")).map(func(s: String) -> int: return int(s))
		elif a == "--build":
			build = true
		elif a == "--time":
			timing = true
	DirAccess.make_dir_recursive_absolute(out + "/build")
	_run()


func _wait(sec: float) -> void:
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < sec * 1000.0:
		await process_frame


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("SHOT ", name)


## A hand of n cards with some sets in it (pairs, a run, a flush), deterministic.
func _hand(n: int) -> Array[int]:
	var picks := [Cards.make(0, 7), Cards.make(2, 7), Cards.make(1, 4), Cards.make(1, 5), Cards.make(1, 6),
		Cards.make(3, 11), Cards.make(0, 2), Cards.make(2, 13), Cards.make(3, 9), Cards.make(3, 3), Cards.make(3, 12),
		Cards.make(0, 10), Cards.make(2, 3), Cards.make(1, 14), Cards.make(0, 8), Cards.make(2, 9), Cards.make(3, 6),
		Cards.make(1, 10), Cards.make(0, 12), Cards.make(2, 5), Cards.make(1, 8), Cards.make(3, 14), Cards.make(0, 4),
		Cards.JOKER]
	var h: Array[int] = []
	for k in n:
		h.append(picks[k % picks.size()])
	return h


func _set_hand(n: int) -> void:
	var run := main.run
	run.levels["hold"] = maxi(0, n - (run.capacity() - int(run.levels["hold"]) * RunState.HOLD_STEP) + 1)
	run.hand = _hand(n)
	run.hand_from = []
	for k in n:
		run.hand_from.append([-1, -10.0, 0])
	run._sync()
	ex.clear()
	port.refresh()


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
	var size := DisplayServer.window_get_size()
	var tag := "%dx%d" % [size.x, size.y]
	for n in hands:
		_set_hand(n)
		ex.enter(TradeExchange.ENTER_TIME)
		await _wait(TradeExchange.ENTER_TIME + 0.4)
		ex.finish()
		await _frames(4)
		await _shot("%s_hand%02d" % [tag, n])
	# a set lit up: the two sevens (and the 4-5-6 run) going out, one card raised
	_set_hand(hands[0] if hands[0] >= 8 else 8)
	await _frames(3)
	var hand := main.run.hand
	var idx: Array = []
	for i in hand.size():
		if Cards.rank(hand[i]) == 7 or (Cards.suit(hand[i]) == 1 and Cards.rank(hand[i]) in [4, 5, 6]):
			idx.append(i)
	ex.deal_cards(idx)
	ex.toggle_raise(_find(hand, Cards.make(3, 11)))
	ex._finish_build()
	await _frames(6)
	await _shot("%s_set_lit" % tag)
	print("QUOTE ", ex._q.net, " melds ", ex._q.melds.map(func(m: Dictionary) -> String: return "%s x%s %d" % [m.kind, m.mult, m.gold]))
	# hint: touch a table card that has a mark
	var hints := main.run.hints(port.planet)
	print("HINTS ", hints)
	for i in hints.size():
		if String(hints[i]) != "":
			ex._touch_hint = i
			ex._lay_hand()
			await _frames(6)
			await _shot("%s_hint" % tag)
			ex._touch_hint = -1
			break
	ex.clear()
	ex.toggle_take(0)
	ex._finish_build()
	await _frames(4)
	await _shot("%s_take" % tag)
	# parts on the rim, a demand letter by the name, the letter opened, the parts page
	var run := main.run
	run.parts.clear()
	for id in ["broker", "fence"]:
		if run.parts.size() < run.part_slots():
			run.parts.append(id)
	var p := port.planet
	var f := -2
	for g in [0, 1, 2, 3, -1]:
		if RunState.takes(g, p):
			f = g
			break
	if f > -2:
		run.demands.append({"faction": f, "port": p, "need": "pair_of", "rank": 7, "by": run.day + 18.0, "prize": 1500, "rank_": 0})
	ex.clear()
	port.refresh()
	await _frames(4)
	await _shot("%s_letters" % tag)
	print("LETTERS ", ex._letters.get_child_count(), " faction ", f)
	if ex._letters.get_child_count() > 0:
		ex._demand_card.open(run, run.demands.size() - 1, port.skin)
		await _frames(12)
		await _shot("%s_demand" % tag)
		ex._demand_card.visible = false
	port.show_tab(1)
	await _frames(8)
	await _shot("%s_parts" % tag)
	print("OFFERS ", run.offers(p), " slots ", run.part_slots())
	port.show_tab(0)
	ex.finish()
	await _frames(4)
	ex.clear()
	if build:
		await _frames(4)
		var st := [0, true] # frames, recording (a lambda copies plain locals)
		var shots := func() -> void:
			while st[1]:
				await RenderingServer.frame_post_draw
				var img := root.get_texture().get_image()
				img.resize(img.get_width() / 2, img.get_height() / 2, Image.INTERPOLATE_BILINEAR)
				img.save_png("%s/build/f%04d.png" % [out, st[0]])
				st[0] += 1
		shots.call()
		await _wait(0.3)
		ex.deal_cards(idx)
		await _wait(1.6)
		st[1] = false
		await _frames(2)
		print("BUILD frames ", st[0])
	if timing:
		_set_hand(19)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
		await _wait(0.5)
		var worst := 0.0
		var sum := 0.0
		var cnt := 0
		var last := Time.get_ticks_usec()
		var t0 := last
		while Time.get_ticks_usec() - t0 < 3e6:
			await process_frame
			var now := Time.get_ticks_usec()
			var d := (now - last) / 1000.0
			last = now
			worst = maxf(worst, d)
			sum += d
			cnt += 1
		print("TIME full hand idle: worst %.1f ms mean %.2f ms (%d frames)" % [worst, sum / cnt, cnt])
	print("DONE")
	quit()


func _dump(n: Node) -> void:
	if n is Control and (n as Control).is_visible_in_tree():
		var r := (n as Control).get_global_rect()
		if r.position.y < 880 and r.end.y > 880 and r.size.x > 600 and r.size.y < 900:
			print("DUMP ", n.get_path(), " ", r, " ", n.get_class())
	for c in n.get_children():
		_dump(c)


func _find(hand: Array, c: int) -> int:
	return hand.find(c)
