extends SceneTree
## Card trading: bots play 150-day runs on the real RunState and map (no flight: days and spice by distance, no gates,
## no pirates), so the card numbers can be tuned. Prints each style's gold by day against ship prices, the deals that
## paid best, and a money-pump check (a table bought whole and sold at once next door).
##   "$G" --headless --path . --audio-driver Dummy -s res://tools/card_sim.gd -- [--runs=20] [--days=150]

const STYLES := ["random", "hauler", "sets", "builder"]
var runs := 20
var days := 150


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--runs="):
			runs = int(a.substr(7))
		elif a.begins_with("--days="):
			days = int(a.substr(7))
	_values()
	_pump()
	for st in STYLES:
		_style(st)
	quit()


## What sets of the commonest and rarest cards make at the base price.
func _values() -> void:
	print("VALUE card base, x1.25 to buy; four of a kind (x9), pair (x2.5), run of 5 one world (x15)")
	for r in [2, 5, 8, 10, 11, 14]:
		var c := Cards.make(0, r)
		var v := Cards.base_value(c)
		print("  %-2s %-9s %4.0f  buy %4.0f  four %5.0f  pair %4.0f" % [Cards.RANKS[r - 2], Cards.name_of(c), v, v * 1.25, v * 4 * 3.2, v * 2 * 1.3])


## A whole table bought and sold together at the nearest ports (same layer, within 3000): the best ratio found.
func _pump() -> void:
	var run := RunState.new(7)
	run.gold = 1000000
	run.levels.hold = 40
	var worst := 0.0
	var line := ""
	for p in Data.markets():
		var t: Array = run.table(p)
		if t.size() < 2:
			continue
		var cost := 0
		for c in t:
			cost += run.card_price(p, c)
		for q in Data.markets():
			if q == p or Data.planet_pos(p).distance_to(Data.planet_pos(q)) > 3000.0:
				continue
			var vals: Array = []
			for c in t:
				vals.append(run.card_sell(q, c))
			var part := Cards.partition(t, vals, Cards.want(q))
			var k := float(part.gold) / maxf(1.0, cost)
			if k > worst:
				worst = k
				line = "%s -> %s: %d cards cost %d, sell %d" % [Data.planet_name(p), Data.planet_name(q), t.size(), cost, part.gold]
	print("PUMP best whole table resold nearby: x%.2f (%s)" % [worst, line])


func _style(st: String) -> void:
	var at := [10, 25, 50, 100, 150]
	var sums := {}
	var finals: Array = []
	var sets := {}
	var hulls := {}
	for i in runs:
		var r := _play(st, 1000 + i, sets, hulls)
		for d in at:
			sums[d] = float(sums.get(d, 0.0)) + float(r.get(d, 0))
		finals.append(int(r.get(days, 0)))
	finals.sort()
	var s := "STYLE %-8s worth by day" % st
	for d in at:
		s += "  %d: %.0f" % [d, float(sums[d]) / runs]
	print(s + "   final low %d mid %d high %d" % [finals[0], finals[finals.size() / 2], finals[-1]])
	var ks: Array = sets.keys()
	ks.sort_custom(func(a, b) -> bool: return int(sets[a][1]) > int(sets[b][1]))
	var t := "  sets (count, gold):"
	for k in ks:
		t += " %s %d/%d" % [k, sets[k][0], sets[k][1]]
	print(t)
	print("  hulls bought: %s" % [hulls])


## One run; returns {day: net worth} at each day.
func _play(st: String, seed_: int, sets: Dictionary, hulls: Dictionary) -> Dictionary:
	var run := RunState.new(seed_)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var ports: Array = []
	for p in Data.markets():
		if Data.system_layer(Data.planet_system(p)) == 0:
			ports.append(p)
	var p: int = ports[0]
	for q in ports:
		if Data.planet_name(q) == "Zahra":
			p = q
	var out := {}
	var mark := 1
	while not run.over():
		var g0 := run.gold
		_trade(st, run, p, sets, rng)
		var g1 := run.gold
		_spend(run, p, hulls)
		var q := _next(st, run, p, ports, rng)
		var d := Data.planet_pos(p).distance_to(Data.planet_pos(q))
		var far := d > 900.0 # between systems the bots fold
		var spd := float(run.max_speed())
		var used := (d / (spd * 8.0) * Data.BURN_FOLD) if far else (d / spd * Data.BURN_CRUISE)
		used *= pow(float(Data.HULLS[run.kind]["size"]) / 6.0, 0.6)
		if used > run.fuel:
			run.fill(p)
			while used > run.fuel and not run.burnable().is_empty():
				run.burn_card(run.burnable()[0])
			if used > run.fuel: # towed
				run.gold = maxi(0, run.gold - run.tow_cost(d))
				run.fuel = used
		run.fuel -= used
		if seed_ == 1000 and st == "builder" and run.day < 60 and "--log" in OS.get_cmdline_user_args():
			print("  LOG d%.0f %s trade %+d, gold %d, hand %d/%d table %d, next %s %.0f away, fuel use %.2f left %.1f" % [run.day, Data.planet_name(p), g1 - g0, run.gold, run.hand.size(), run.capacity(), run.table(p).size(), Data.planet_name(q), d, used, run.fuel])
		run.advance(maxf(d / (spd * 4.0), 1.0))
		p = q
		while mark <= int(run.day) and mark <= days:
			out[mark] = run.net_worth()
			mark += 1
	while mark <= days:
		out[mark] = run.net_worth()
		mark += 1
	return out


func _trade(st: String, run: RunState, p: int, sets: Dictionary, rng: RandomNumberGenerator) -> void:
	# sell: every sellable card (random: half at random), keep only the sets worth more than the singles where the
	# style builds and the hand is not full
	var give: Array = []
	for i in run.hand.size():
		if run.can_sell_here(p, i) and (st != "random" or rng.randf() < 0.5):
			give.append(i)
	if not give.is_empty():
		var q := run.quote(p, [], give)
		var keep: Array = []
		if st != "random":
			give = []
			for m: Dictionary in q.melds:
				var paid := 0
				for i in m.cards:
					paid += int(run.hand_from[i][2])
				if (String(m.kind) != "single" and st != "hauler") or float(m.gold) > paid * 1.15 or float(run.day) > RunState.DAYS - 6:
					give.append_array(m.cards)
		if not give.is_empty():
			var q2 := run.quote(p, [], give)
			if q2.ok:
				for m: Dictionary in q2.melds:
					var k := String(m.kind)
					if not sets.has(k):
						sets[k] = [0, 0]
					sets[k][0] += 1
					sets[k][1] += int(m.gold)
				run.approve(p, [], give)
	if float(run.day) > RunState.DAYS - 4:
		return
	# buy
	var t: Array = run.table(p)
	var order: Array = t.duplicate()
	order.shuffle()
	for c: int in order:
		if run.space() <= 0:
			break
		var price := run.card_price(p, c)
		if price > run.gold - 60:
			continue
		var take := false
		match st:
			"random":
				take = rng.randf() < 0.5
			"hauler": # sells for 1.3x somewhere near
				take = _best_near(run, p, c) > price * 1.3
			"sets":
				take = Cards.completes(run.hand, c) != "" or price < Cards.base_value(c) * 0.9
			"builder":
				var h := Cards.completes(run.hand, c)
				take = h in ["three", "run", "flush"] or (h == "pair" and run.space() > 2) or _best_near(run, p, c) > price * 1.3
		if take:
			run.approve(p, [t.find(c)], [])


func _spend(run: RunState, p: int, hulls: Dictionary) -> void:
	run.fill(p)
	run.repair()
	# a bigger hold first, then a ship with more room when it costs under half the gold
	var best := -1
	for h in Data.HULLS.size():
		if Data.for_sale(h) and run.hull_capacity(h) > run.capacity() + 3 and run.hull_cost(h) < run.gold * 0.5:
			if best < 0 or run.hull_capacity(h) > run.hull_capacity(best):
				best = h
	if best >= 0 and run.change_hull(best):
		var n := String(Data.HULLS[best]["name"])
		hulls[n] = int(hulls.get(n, 0)) + 1
	var c := run.upgrade_cost("hold")
	if c > 0 and c < run.gold * 0.4:
		run.upgrade("hold")


## Where next: a port within reach scored by how its table suits the hand and what it would pay for the hand.
func _next(st: String, run: RunState, p: int, ports: Array, rng: RandomNumberGenerator) -> int:
	var cands: Array = []
	for q in ports:
		if q != p and Data.planet_pos(p).distance_to(Data.planet_pos(q)) < 2600.0:
			cands.append(q)
	if cands.is_empty() or st == "random":
		return ports[rng.randi() % ports.size()] if cands.is_empty() else cands[rng.randi() % cands.size()]
	var best: int = cands[0]
	var best_v := -1e9
	for q in cands:
		var d := Data.planet_pos(p).distance_to(Data.planet_pos(q))
		var vals: Array = []
		for c in run.hand:
			vals.append(run.card_sell(q, c))
		var v := float(Cards.partition(run.hand, vals, run.want_now(q)).gold) if run.hand.size() <= 10 else 0.0
		for i in run.hand.size():
			v -= float(run.hand_from[i][2])
		for h in run.hints(q):
			v += 25.0 if h != "" else 0.0
		v += 8.0 * RunState.table_size(q) # a full table to buy from
		var spd := float(run.max_speed())
		var used := (d / (spd * 8.0) * Data.BURN_FOLD) if d > 900.0 else (d / spd * Data.BURN_CRUISE)
		v -= used * run.fuel_unit(q)
		v = v / maxf(d / (spd * 4.0), 1.0) + rng.randf() * 10.0
		if v > best_v:
			best_v = v
			best = q
	return best


var _near := {}


## The most card c sells for alone at a port within 2600 of p (same layer).
func _best_near(run: RunState, p: int, c: int) -> int:
	if not _near.has(p):
		var l := Data.system_layer(Data.planet_system(p))
		var out: Array = []
		for q in Data.markets():
			if q != p and Data.system_layer(Data.planet_system(q)) == l and Data.planet_pos(p).distance_to(Data.planet_pos(q)) < 2600.0:
				out.append(q)
		_near[p] = out
	var best := 0
	for q in _near[p]:
		best = maxi(best, run.card_sell(q, c))
	return best
