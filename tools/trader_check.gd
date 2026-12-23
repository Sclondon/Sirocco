extends SceneTree
## Lane traders over whole runs, no player (LaneTraders): cards kept (none made or lost), buys and sells, sets sold,
## how bare tables get, the first hand's match left alone, territory changes.
##   "$G" --headless --path . --audio-driver Dummy -s res://tools/trader_check.gd -- [--runs=4]
func _init() -> void:
	var runs := 4
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--runs="):
			runs = int(a.substr(7))
	var fails := 0
	for r in runs:
		var run := RunState.new(7000 + r, r % 4)
		var n0 := _count(run)
		var match_card: int = run.table(run.first_port)[-1] if run.first_port >= 0 else -1
		var fp := run.first_port
		var buys := 0
		var sells := 0
		var sets := 0
		var bare := 0
		var match_ok := true
		var days := 0
		while not run.over():
			run.advance(1.0)
			days += 1
			for e: Dictionary in run.traders.take_events():
				if e.kind == "buy":
					buys += e.cards.size()
				elif e.kind == "sell":
					sells += e.cards.size()
					if e.cards.size() >= 2:
						sets += 1
			if run.day < RunState.FIRST_HOLD_DAYS and fp >= 0 and not match_card in run.table(fp):
				match_ok = false
			for p in Data.markets():
				if run.table(p).size() < 2:
					bare += 1
		var n1 := _count(run)
		var ok := n0 == n1 and match_ok
		fails += 0 if ok else 1
		print("TRADERS run %d: cards %d -> %d, bought %d, sold %d (sets %d), tables under 2 cards %.1f%% of port-days, first match kept %s, changes %d" % [
			r, n0, n1, buys, sells, sets, 100.0 * bare / float(days * Data.markets().size()), match_ok, run.changes])
	print("TRADER_CHECK fails %d" % fails)
	quit()


func _count(run: RunState) -> int:
	var n := run.hand.size()
	for p in Data.PLANETS.size():
		n += run.tables[p].size() + run.stocks[p].size()
	for t: Dictionary in run.traders.list:
		n += t.hand.size()
	return n
