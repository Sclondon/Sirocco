extends SceneTree
## Meeting a lane trader (Main.meet_lane_trader): its real hand is offered, a buy and a sale go through and the box
## comes back for a second deal, then Done resumes flight. Cards are counted before and after.
##   "$G" --headless --path . --audio-driver Dummy -s res://tools/lane_trader_meet.gd

var main
var fails := 0


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _show(label: String) -> Array:
	var t: TalkBox = main.talk
	if t == null or not t.is_open():
		print("FAIL %s: no box" % label)
		fails += 1
		return []
	var opts: Array = t._spec.get("choices", [])
	print("%s | %s | %s" % [label, t._who.text, t._spec.get("text", "")])
	for o in opts:
		print("    ", o.get("text", ""), "  ", o.get("note", ""), "" if o.get("enabled", true) else "  (dimmed)")
	return opts


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(5)
	main.start_run()
	main.undock()
	main.traffic.enabled = false
	main.traffic.clear()
	await _frames(3)
	var run: RunState = main.run
	run.advance(12.0)
	run.gold = 5000
	var lt: LaneTraders = run.traders
	var i := 0
	for k in lt.list.size():
		if lt.list[k].hand.size() >= 2:
			i = k
			break
	var before: int = lt.list[i].hand.size() + run.hand.size()
	var n_hand := run.hand.size()
	main.meet_lane_trader(i)
	await _frames(2)
	var opts := _show("first")
	if opts.size() < 2:
		print("FAIL: no cards offered")
		fails += 1
	main.talk.choose(0, true) # buy its first card
	await _frames(4)
	if run.hand.size() != n_hand + 1:
		print("FAIL: buy did not land (%d -> %d)" % [n_hand, run.hand.size()])
		fails += 1
	opts = _show("second")
	var sell := -1
	for j in opts.size():
		if String(opts[j].get("text", "")).begins_with("Sell"):
			sell = j
	if sell >= 0:
		main.talk.choose(sell, true)
		await _frames(4)
		opts = _show("third")
	main.talk.choose(opts.size() - 1, true) # Done
	await _frames(4)
	if main.state != Main.S.FLY:
		print("FAIL: state %d after Done" % main.state)
		fails += 1
	var after: int = lt.list[i].hand.size() + run.hand.size()
	if after != before:
		print("FAIL: cards %d -> %d" % [before, after])
		fails += 1
	print("LANE_TRADER_MEET fails %d" % fails)
	quit()
