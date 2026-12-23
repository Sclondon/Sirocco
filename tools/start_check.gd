extends SceneTree
## The twelve starts (Data.starts): each one's likeliest first-hand ranks, a few dealt hands, the day-0 worth spread,
## whether every hand has something to do (a pair, or a match laid nearby), and the big ships' unlock records.
## godot --headless -s res://tools/start_check.gd
func _init() -> void:
	var fails := 0
	for f in 4:
		for p in Data.starts(f):
			var odds := RunState.start_deal_odds(p)
			var top: Array = []
			for o: Array in odds.slice(0, 4):
				top.append(Cards.name_of(Cards.make(0, int(o[0]))))
			var ws: Array = []
			var hs: Array = []
			for k in 20:
				var run := RunState.new(9000 + k, 0, p)
				if run.side != f:
					fails += 1
				ws.append(run.net_worth())
				if k < 3:
					hs.append(run.hand.map(func(c: int) -> String: return Cards.name_of(c)))
				var paired := false
				for i in run.hand.size():
					for j in range(i + 1, run.hand.size()):
						paired = paired or Cards.rank(run.hand[i]) == Cards.rank(run.hand[j])
				if not paired and run.first_port < 0:
					fails += 1
			ws.sort()
			print("START %-9s %-8s likely %s  worth day 0 %d-%d  hands %s" % [Data.planet_name(p), Cards.SUITS[f], top, ws[0], ws[-1], hs])
	for h in Data.starter_hulls():
		print("HULL %-8s starter %s hand %d shield %.0f speed %.0f tank %.0f guns %.0f slots %d bay %d price %d" % [Data.HULLS[h].name, RunState.unlocked(h), RunState.HOLD_CARDS[Data.HULLS[h].name], float(Data.HULLS[h].hull) * RunState.SHIELD_PER_HULL, float(Data.HULLS[h].speed), float(Data.HULLS[h].tank), float(Data.HULLS[h].guns), RunState.PART_SLOTS[Data.HULLS[h].name], Data.hull_bay(h), int(Data.HULLS[h].price)])
	for id in RunState.UNLOCKS:
		print("UNLOCK %s: %s %s" % [id, RunState.short_goal(id), RunState.unlock_progress(id)])
	print("fails %d" % fails)
	quit()
