extends SceneTree
## Trading with a lane trader in flight (scripts/ui/swap_view.gd): opens a trader's box, takes "Trade cards", stills
## of the swap view, then fake fingers: take one of its cards, sell one of yours, the value, accept, deny, leave.
## Prints SWAP lines and "SWAP fails N".
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x844 -s res://tools/swap_check.gd -- --out=<dir>

var out := "user://swap_check"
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


func _check(what: String, ok: bool, note := "") -> void:
	print("SWAP %-30s %s %s" % [what, "ok" if ok else "FAIL", note])
	if not ok:
		fails += 1


func _touch(at: Vector2, down: bool) -> void:
	var t := InputEventScreenTouch.new()
	t.index = 0
	t.pressed = down
	t.position = root.get_final_transform() * at
	Input.parse_input_event(t)


func _tap(c: Control) -> void:
	var at := c.get_global_rect().get_center()
	_touch(at, true)
	await _frames(2)
	_touch(at, false)
	await _frames(4)


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var s := DisplayServer.window_get_size()
	root.get_texture().get_image().save_png("%s/%dx%d_%s.png" % [out, s.x, s.y, name])


func _open(i: int) -> SwapView:
	main.meet_lane_trader(i, "trader")
	await _frames(20)
	main.talk.choose(0, true)
	await _frames(20)
	return main.get_meta("swap_view") if main.has_meta("swap_view") else null


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(5)
	main.start_run()
	main.undock()
	main.traffic.enabled = false
	await _frames(60)
	var lt: LaneTraders = main.run.traders
	if (lt.list[0].hand as Array).size() < 3: # (a trader fresh out of port: give it a hand)
		lt.list[0].hand = [Cards.make(1, 9), Cards.make(2, 6), Cards.make(0, 11), Cards.make(3, 4)]
		lt.list[0].paid = [300, 120, 900, 60]
		lt.list[0].cap = 7
	var i := -1
	for k in lt.list.size():
		if (lt.list[k].hand as Array).size() >= 3:
			i = k
			break
	_check("a trader with cards", i >= 0)
	if i < 0:
		quit()
		return
	main.run.gold = 3000
	var sv := await _open(i)
	_check("Trade cards opens the swap view", sv != null and sv.visible)
	if sv == null:
		quit()
		return
	await _shot("swap_open")
	var tn := (lt.list[i].hand as Array).size()
	var hn := main.run.hand.size()
	# take one of its cards
	await _tap(sv._tcards[0])
	_check("tap its card: pending", sv._buy == [0], str(sv._buy))
	# sell one of yours it bids on
	var sell := -1
	for k in sv._bids.size():
		if int(sv._bids[k].gold) > 0:
			sell = k
			break
	if sell >= 0:
		await _tap(sv._hcards[sell])
		_check("tap your card: pending", sv._sell == [sell], str(sv._sell))
		_check("value", sv.net() == int(sv._bids[sell].gold) - int(sv._offer[0].ask), "%d" % sv.net())
		# a third is refused (two deals)
		if sv._hcards.size() > sell + 1:
			await _tap(sv._hcards[(sell + 1) % sv._hcards.size()])
			_check("two deals at most", sv._sell.size() + sv._buy.size() == 2)
	await _frames(4)
	await _shot("swap_pending")
	# deny clears, then pick again and accept
	await _tap(sv._deny)
	_check("deny clears", sv._buy.is_empty() and sv._sell.is_empty() and sv.visible)
	await _tap(sv._tcards[0])
	if sell >= 0:
		await _tap(sv._hcards[sell])
	var g0 := main.run.gold
	var expect := sv.net()
	await _tap(sv._ok)
	await _frames(6)
	_check("accept trades", not sv.visible and main.run.hand.size() == hn + 1 - (1 if sell >= 0 else 0) and (lt.list[i].hand as Array).size() == tn - 1 + (1 if sell >= 0 else 0),
		"gold %d -> %d (shown %+d), hand %d -> %d" % [g0, main.run.gold, expect, hn, main.run.hand.size()])
	_check("gold as shown", absi(main.run.gold - g0 - expect) <= 2, "%d" % (main.run.gold - g0 - expect))
	_check("the trader's line follows", main.talk.is_open())
	main.talk.choose(0, true)
	await _frames(10)
	_check("back in flight", main.state == Main.S.FLY, "state %d" % main.state)
	# open again and leave with nothing
	main.run.traders.list[i].hand = (lt.list[i].hand as Array)
	sv = await _open(i)
	await _tap(sv._deny)
	await _frames(6)
	_check("deny with nothing leaves", not sv.visible and main.talk.is_open())
	main.talk.choose(0, true)
	await _frames(10)
	print("SWAP fails ", fails)
	quit()
