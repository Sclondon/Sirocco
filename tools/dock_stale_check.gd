extends SceneTree
## Docking after the hand changed in flight (a spice card burned, a card robbed or lost, cards scooped): the trade
## screen must lay out the hand as it is now, not the order left from the last visit (the release smoke run hit an
## out-of-bounds index in TradeExchange._lay_hand on docking). Cases: two cards fewer, an empty hand, three more,
## each docked at the same port and at another. Prints DOCK lines and "DOCK fails N".
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x844 -s res://tools/dock_stale_check.gd

var fails := 0
var main: Main
var errors_seen := 0


func _check(what: String, ok: bool, more := "") -> void:
	print("DOCK %s %s %s" % ["ok  " if ok else "FAIL", what, more])
	if not ok:
		fails += 1


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _initialize() -> void:
	_run()


func _shown(ex: TradeExchange) -> int:
	var n := 0
	for k in ex._hcards.size():
		if ex._hcards[k].visible:
			n += 1
	return n


func _case(name_: String, change: Callable, at: int) -> void:
	var run := main.run
	var ex: TradeExchange = main.hud.port._exchange
	main.undock()
	await _frames(30)
	change.call(run)
	await _frames(10)
	main._dock(at, false)
	await _frames(40)
	var n := run.hand.size()
	_check("%s: the trade screen shows the hand as it is" % name_, ex._order.size() == n and _shown(ex) == n and ex._hand_sig == run.hand,
		"hand %d, order %d, shown %d" % [n, ex._order.size(), _shown(ex)])
	ex.refresh()
	await _frames(10)


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(30)
	main.start_run()
	main.traffic.enabled = false
	await _frames(120)
	var run := main.run
	var home: int = main.docked_at
	var other := -1
	for p in Data.PLANETS.size():
		if p != home and Data.is_market(p):
			other = p
			break
	run.levels["hold"] = 3
	for c in [Cards.make(0, 7), Cards.make(1, 7), Cards.make(2, 4), Cards.make(3, 9), Cards.make(1, 11)]:
		if run.hand.size() < run.capacity():
			run.hand.append(c)
			run.hand_from.append([-1, -10.0, 0])
	main.hud.port._exchange.refresh()
	await _frames(20)
	print("DOCK start hand %d at %s" % [run.hand.size(), Data.planet_name(home)])
	await _case("two cards fewer, same port", func(r: RunState) -> void:
		for k in 2:
			r.hand.pop_back()
			r.hand_from.pop_back(), home)
	await _case("one fewer, another port", func(r: RunState) -> void:
		r.hand.pop_front()
		r.hand_from.pop_front(), other)
	await _case("empty hand", func(r: RunState) -> void:
		r.hand.clear()
		r.hand_from.clear(), home)
	await _case("three more", func(r: RunState) -> void:
		for c in [Cards.make(0, 2), Cards.make(2, 12), Cards.make(3, 13)]:
			r.hand.append(c)
			r.hand_from.append([-1, -10.0, 0]), home)
	await _case("more again, another port", func(r: RunState) -> void:
		for c in [Cards.make(1, 3), Cards.make(1, 4)]:
			if r.hand.size() < r.capacity():
				r.hand.append(c)
				r.hand_from.append([-1, -10.0, 0]), other)
	print("DOCK fails %d" % fails)
	quit()
