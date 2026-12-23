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
	if c is GoodsCard: # (cards overlap and ease into place: wait, then tap the strip of it that shows)
		await _frames(20)
	var at := c.get_global_rect().get_center()
	if c is GoodsCard:
		at.x = c.get_global_rect().position.x + c.size.x * 0.12
	_touch(at, true)
	await _frames(2)
	_touch(at, false)
	await _frames(4)


## Which row a card lies in: 0 the trader's, 1 yours (upright the trader's is above the value, sideways left of it).
func _side(sv: SwapView, g: Control) -> int:
	var c := g.get_global_rect().get_center()
	var v := sv._value.get_global_rect().get_center()
	return (1 if c.y > v.y else 0) if sv.size.y >= sv.size.x else (1 if c.x > v.x else 0)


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
	# cards large enough to read (the coordinator: 80 px wide at 390, 70 at 360; lowered to 76 at 390 on 2026-12-23,
	# because the swap view keeps the trade screen's one card size, ~78 px on a 390x638 screen, and one size matters more)
	var px := 1e9
	for g: GoodsCard in sv._tcards + sv._hcards:
		if g.visible:
			px = minf(px, g.get_global_rect().size.x * root.get_final_transform().get_scale().x)
	var win := DisplayServer.window_get_size()
	var need := 76.0 if mini(win.x, win.y) >= 390 else 70.0
	_check("cards at least %d px wide" % int(need), px >= need, "%.0f px" % px)
	_check("the game holds", main.state == Main.S.POPUP, "state %d" % main.state)
	var tn := (lt.list[i].hand as Array).size()
	var hn := main.run.hand.size()
	# take one of its cards
	await _tap(sv._tcards[0])
	_check("tap its card: pending", sv._buy == [0], str(sv._buy))
	await _frames(20)
	_check("its card lies in your row", _side(sv, sv._tcards[0]) == 1)
	# sell one of yours it bids on
	var sell := -1
	for k in sv._bids.size():
		if int(sv._bids[k].gold) > 0:
			sell = k
			break
	if sell >= 0:
		await _tap(sv._hcards[sell])
		_check("tap your card: pending", sv._sell == [sell], str(sv._sell))
		await _frames(20)
		_check("your card lies in its row", _side(sv, sv._hcards[sell]) == 0)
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
	await _frames(20) # (the cards settle)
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
	# a trader with no cards that still bids on yours: the swap opens and its half shows plainly that it has none
	var keep: Array = (lt.list[i].hand as Array).duplicate()
	var keep_paid: Array = (lt.list[i].paid as Array).duplicate()
	var keep_gold := int(lt.list[i].gold)
	lt.list[i].hand = []
	lt.list[i].paid = []
	lt.list[i].gold = 5000
	sv = await _open(i)
	_check("empty trader: swap opens", sv != null and sv.visible)
	if sv != null:
		_check("empty trader: its half shows none", sv._tcards.is_empty() and sv._head.empty.size.x > 40.0, str(sv._head.empty))
		await _shot("swap_empty")
		await _tap(sv._deny)
		await _frames(6)
		main.talk.choose(0, true)
		await _frames(10)
	# nothing to swap at all (no cards, no gold to bid): no Trade cards, only the parting choice
	lt.list[i].gold = 0
	main.meet_lane_trader(i, "trader")
	await _frames(20)
	var nch: int = (main.talk._spec.get("choices", []) as Array).size()
	_check("nothing to trade: no Trade cards", nch == 1, "%d choices" % nch)
	main.talk.choose(0, true)
	await _frames(10)
	_check("and it parts to flight", main.state == Main.S.FLY, "state %d" % main.state)
	lt.list[i].hand = keep
	lt.list[i].paid = keep_paid
	lt.list[i].gold = keep_gold
	print("SWAP fails ", fails)
	quit()
