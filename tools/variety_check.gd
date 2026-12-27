extends SceneTree
## Checks the special parts, treated cards and port rules (RunState, Cards; the user, 2026-12-26: "Lets do A B and E"):
## each does what its line says, a deal's money is the quote's (less a burned card's share), every set's steps multiply out
## to what it pays and its cards' shares sum to its base, no card is lost, and the rules stand where they should.
##   "$G" --headless --path . --audio-driver Dummy -s res://tools/variety_check.gd
## Prints CHECK lines and FAILS n.

var fails := 0


func _check(what: String, ok: bool, more := "") -> void:
	print("CHECK %-58s %s %s" % [what, "ok" if ok else "FAIL", more])
	if not ok:
		fails += 1


func _setup(p: int, table: Array, hand: Array, parts := [], rule := "") -> RunState:
	var run := RunState.new(21)
	run.tables[p] = table.duplicate()
	run.used[p] = {}
	run.table_day[p] = run.day
	run.hand.clear()
	run.hand_from.clear()
	for c: int in hand:
		run.hand.append(c)
		run.hand_from.append([-1, run.day, 0])
	run.sated_until[p] = 1e9
	run.demands.clear()
	run.parts.assign(parts)
	run.port_rules = {p: rule} if rule != "" else {}
	run.gold = 5000
	run.rep = [40.0, 40.0, 40.0, 40.0]
	return run


## A set's steps worked out in order: must be its multiplier.
func _steps(m: Dictionary) -> float:
	var k := 1.0
	for st: Array in m.steps:
		match String(st[1]):
			"=":
				k = float(st[2])
			"x":
				k *= float(st[2])
			"+":
				k += float(st[2])
	return k


func _init() -> void:
	var p := 0
	for q in Data.markets():
		if Data.planet_name(q) == "Cress":
			p = q
	var c := func(s: int, r: int, t := 0) -> int: return Cards.treated(Cards.make(s, r), t)

	# the id
	var ok := true
	for t in 4:
		for k in 52:
			var x := Cards.treated(k, t)
			ok = ok and Cards.plain(x) == k and Cards.treat(x) == t and Cards.suit(x) == k / 13 and Cards.rank(x) == k % 13 + 2 and not Cards.is_joker(x)
	_check("a treated card keeps its suit, rank and good", ok)
	_check("contraband takes no treatment", Cards.treated(Cards.JOKER, 1) == Cards.JOKER)

	# treatments
	var run := _setup(p, [], [c.call(0, 5), c.call(0, 5, 1), c.call(0, 5, 3)])
	var v := run.sell_value(p, 0)
	_check("gilded pays x1.5, volatile x3", absf(run.sell_value(p, 1) - v * 1.5) <= 1.0 and absf(run.sell_value(p, 2) - v * 3.0) <= 2.0, "%d %d %d" % [v, run.sell_value(p, 1), run.sell_value(p, 2)])
	run = _setup(p, [], [c.call(0, 2), c.call(0, 5), c.call(0, 9), c.call(1, 13, 2)])
	var q := run.quote(p, [], [0, 1, 2, 3])
	_check("a wild card fills a flush", String(q.melds[0].kind) == "flush4", str(q.melds[0].kind))
	run = _setup(p, [], [c.call(0, 2), c.call(0, 5), c.call(0, 9), c.call(1, 13)])
	_check("... a plain one does not", String(run.quote(p, [], [0, 1, 2, 3]).melds[0].kind) != "flush4")
	var burns := 0
	var sums := true
	var whole := true
	for i in 400:
		run = _setup(p, [], [c.call(0, 5, 3), c.call(1, 5)])
		run._treat_rng.seed = i
		var n0 := run.card_total()
		q = run.quote(p, [], [0, 1])
		run.approve(p, [], [0, 1])
		var lost := int(run.last_deal.lost)
		burns += (run.last_deal.burnt as Array).size()
		sums = sums and run.gold == 5000 + int(q.sale) - lost and (lost > 0) == not (run.last_deal.burnt as Array).is_empty()
		whole = whole and run.card_total() == n0
	_check("volatile burns about 1 in 4", burns > 70 and burns < 130, "%d of 400" % burns)
	_check("... the money is the quote less its share", sums)
	_check("... no card is lost from the count", whole)

	# parts
	var trip := [c.call(0, 5), c.call(1, 5), c.call(2, 5)]
	run = _setup(p, [], trip, ["trio"])
	_check("third key: x1.4 on exactly three", is_equal_approx(float(run.quote(p, [], [0, 1, 2]).melds[0].mult), 2.8 * 1.4))
	_check("... not on two", is_equal_approx(float(run.quote(p, [], [0, 1]).melds[0].mult), 1.8))
	run = _setup(p, [], trip + [c.call(0, 9), c.call(1, 12)], ["hoard"])
	_check("cold vault: +0.2 for each card kept", is_equal_approx(float(run.quote(p, [], [0, 1, 2]).melds[0].mult), 3.2))
	run = _setup(p, [], trip, ["broker", "charter_0"])
	run.parts.assign(["broker", "trio"])
	var a := float(run.quote(p, [], [0, 1, 2]).melds[0].mult)
	run.move_part(0, 1)
	var b := float(run.quote(p, [], [0, 1, 2]).melds[0].mult)
	_check("slots count in order: adding first pays more", is_equal_approx(a, 3.3 * 1.4) and is_equal_approx(b, 2.8 * 1.4 + 0.5), "%.2f, turned round %.2f" % [a, b])
	run.parts.assign(["relay", "broker"])
	_check("relay copies the part to its right", is_equal_approx(float(run.quote(p, [], [0, 1, 2]).melds[0].mult), 3.8))
	run.parts.assign(["broker", "relay"])
	_check("... nothing with none there", is_equal_approx(float(run.quote(p, [], [0, 1, 2]).melds[0].mult), 3.3))
	run.parts.assign(["relay", "s_shield", "broker"])
	_check("... nothing beside a ship part", is_equal_approx(float(run.quote(p, [], [0, 1, 2]).melds[0].mult), 3.3))
	run.parts.assign(["s_guns", "relay", "broker", "s_hold"])
	_check("... and still copies among ship parts", is_equal_approx(float(run.quote(p, [], [0, 1, 2]).melds[0].mult), 3.8))
	run.parts.assign(["relay", "haggler"])
	_check("... nor one with no step", is_equal_approx(float(run.quote(p, [], [0, 1, 2]).melds[0].mult), 2.8))
	run = _setup(p, [], [c.call(0, 5), c.call(1, 6), c.call(2, 8)], ["gap"])
	_check("gap bridge: 5 6 8 is a run", String(run.quote(p, [], [0, 1, 2]).melds[0].kind) == "run3")
	run = _setup(p, [c.call(2, 8)], [c.call(0, 5), c.call(1, 6)], ["gap"])
	_check("... with the planet's card too", String(run.quote(p, [], [0, 1]).melds[0].kind) == "run3")
	run = _setup(p, [], [c.call(0, 5), c.call(1, 6), c.call(2, 9)], ["gap"])
	_check("... 5 6 9 is not", String(run.quote(p, [], [0, 1, 2]).melds[0].kind) == "single")
	run = _setup(p, [c.call(1, 5), c.call(2, 5)], [c.call(0, 5)], ["shill"])
	_check("shill: paid in full with the planet's cards", is_equal_approx(float(run.quote(p, [], [0]).melds[0].mult), 2.8))
	run = _setup(p, [], [c.call(0, 5)], ["ballast"])
	_check("low ballast: a 5 pays x3", int(run.quote(p, [], [0]).sale) == run.sell_value(p, 0) * 3)
	run = _setup(p, [], [c.call(0, 5, 1), c.call(1, 5, 2)], ["finisher"])
	_check("finisher: +0.5 a treated card", is_equal_approx(float(run.quote(p, [], [0, 1]).melds[0].mult), 2.8))
	run = _setup(p, [], [c.call(0, 5), c.call(1, 6), c.call(2, 7), c.call(0, 9)], ["ledger", "streak"])
	run.approve(p, [], [0, 1, 2])
	_check("a run sold: the ledger and the streak grow", is_equal_approx(float(run.grown.ledger), 0.1) and is_equal_approx(float(run.grown.streak), 0.15), str(run.grown))
	run.approve(p, [], [0])
	_check("... a single ends the streak only", run.grown.has("ledger") and not run.grown.has("streak"))
	run.parts.append("furnace")
	run.hand.append(c.call(0, 11))
	run.hand_from.append([-1, run.day, 0])
	run.fuel = 0.0
	run.consume_spice(0)
	_check("a spice burned: the furnace grows", is_equal_approx(float(run.grown.get("furnace", 0.0)), 0.2))
	for i in 60:
		run._grow("ledger")
	_check("a growing part has a most", is_equal_approx(float(run.grown.ledger), 2.0))
	run.sell_part("ledger")
	_check("... and is gone when sold", not run.grown.has("ledger"))
	run.parts.assign(["trio"])
	run.fit_part("broker")
	_check("a new part that adds goes left of one that multiplies", Array(run.parts) == ["broker", "trio"], str(run.parts))

	# one shield, one guns, one engine: the heavy one takes the light one's slot
	run = _setup(p, [], trip, ["trio", "s_shield", "relay"])
	run.shield = run.shield_max()
	run.gold = 9000
	var at_ := -1
	for q9 in Data.markets():
		for d9 in 40:
			run.day = 1.0 + d9 * 12.0
			if at_ < 0 and run.ship_offers(q9).has("s_shield2"):
				at_ = q9
				break
		if at_ >= 0:
			break
	var full := run.parts.size() >= run.part_slots()
	run.kind = Data.hull_index("Mantle") # (three slots: full)
	full = run.parts.size() >= run.part_slots()
	var g9 := run.gold
	_check("a heavy shield replaces the light one, slots full", full and run.can_buy_part(at_, "s_shield2") and run.buy_part(at_, "s_shield2") and Array(run.parts) == ["trio", "s_shield2", "relay"], str(run.parts))
	_check("... half the old one's price back", g9 - run.gold == run.part_price("s_shield2") - 250, str(g9 - run.gold))
	_check("... the light one is no rival to it", run.rival_part("s_shield") == "s_shield2" and not run.can_buy_part(at_, "s_shield"))
	run.day = 1.0

	# rules
	run = _setup(p, [], [c.call(0, 5), c.call(1, 5), c.call(2, 5)], [], "no_pairs")
	_check("no pairs: a pair goes as singles", run.quote(p, [], [0, 1]).melds.all(func(m: Dictionary) -> bool: return String(m.kind) == "single"))
	_check("... three x1.5", is_equal_approx(float(run.quote(p, [], [0, 1, 2]).melds[0].mult), 4.2))
	run = _setup(p, [c.call(3, 5)], [c.call(0, 5), c.call(1, 5)], [], "own")
	q = run.quote(p, [], [0, 1])
	_check("own: the planet's cards stay out, x1.4", (q.melds[0].table as Array).is_empty() and is_equal_approx(float(q.melds[0].mult), 1.8 * 1.4))
	run = _setup(p, [], [c.call(0, 4), c.call(1, 12)], [], "low")
	_check("low: a 4 pays x2.5, a spice half", absi(int(run.quote(p, [], [0]).sale) - roundi(run.sell_value(p, 0) * 2.5)) <= 1 and absi(int(run.quote(p, [], [1]).sale) - roundi(run.sell_value(p, 1) * 0.5)) <= 1)
	run = _setup(p, [], [c.call(0, 5), c.call(1, 5), c.call(2, 5), c.call(0, 6), c.call(1, 6)], [], "five")
	_check("five: three is no set, a full house x2", String(run.quote(p, [], [0, 1, 2]).melds[0].kind) == "single" and is_equal_approx(float(run.quote(p, [], [0, 1, 2, 3, 4]).melds[0].mult), 7.8))
	run = _setup(p, [], [c.call(0, 5), c.call(1, 9), c.call(2, 9)], [], "one")
	_check("one: two cards refused", not run.quote(p, [], [0, 1]).ok and run.quote(p, [], [0, 1]).why == "one")
	_check("... one card at x5", int(run.quote(p, [], [1]).sale) == mini(run.sell_value(p, 1) * 5, int(Cards.ONE_MOST)) and run.approve(p, [], [1]))
	run.hand.append(c.call(1, 13))
	run.hand_from.append([-1, run.day, 0])
	run._rule_day.clear()
	var dear := run.hand.size() - 1
	_check("... a dear spice no more than the rule's most", absi(int(run.quote(p, [], [dear]).sale) - maxi(int(Cards.ONE_MOST), run.sell_value(p, dear))) <= 1, str(run.quote(p, [], [dear]).sale))
	run._rule_day[p] = run.table_day[p]
	_check("... then none till a fresh table", not run.quote(p, [], [0]).ok)
	run._lay(p)
	run.table_day[p] = run.day + 3.0
	_check("... and again after", run.quote(p, [], [0]).ok)
	var starts: Array = []
	for f in 4:
		starts.append_array(Data.starts(f))
	var counts := {}
	ok = true
	for sd in range(1, 21):
		run = RunState.new(sd, 0, starts[sd % 12], 0)
		counts[run.port_rules.size()] = true
		ok = ok and run.rule_at(run.first_port) == "" and run.port_rules.values().size() >= 5
		for pp: int in run.port_rules:
			ok = ok and not starts.has(pp) and Data.start_faction(Data.planet_system(pp)) < 0 and not Data.imperial_system(Data.planet_system(pp))
	_check("rules: never a start, a seat's system or the first port", ok, "%s ports of %d" % [counts.keys(), Data.markets().size()])

	# random deals: the steps, the shares, the money
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var bad := 0
	var slow := 0
	var ids: Array = Cards.PARTS.keys()
	for i in 600:
		var hd: Array = []
		var tb: Array = []
		for k in rng.randi_range(1, 9):
			hd.append(c.call(rng.randi() % 4, rng.randi_range(2, 14), rng.randi() % 4 if rng.randf() < 0.4 else 0) if rng.randf() > 0.05 else Cards.JOKER)
		for k in rng.randi_range(0, 6):
			tb.append(c.call(rng.randi() % 4, rng.randi_range(2, 14), 0))
		var ps: Array = []
		for k in rng.randi_range(0, 5):
			var id: String = ids[rng.randi() % ids.size()]
			if not ps.has(id):
				ps.append(id)
		run = _setup(p, tb, hd, ps, (["", ""] + Cards.RULES.keys())[rng.randi() % 7])
		run.grown = {"ledger": 0.4, "streak": 0.3, "furnace": 0.2}
		if i % 2 == 0:
			run.sated_until[p] = 0.0
		var give: Array = range(hd.size()) if run.rule_at(p) != "one" else [0]
		var t0 := Time.get_ticks_usec()
		q = run.quote(p, [], give)
		slow = maxi(slow, Time.get_ticks_usec() - t0)
		var tot := 0
		for m: Dictionary in q.melds:
			var sh := 0
			for x: int in m.vals:
				sh += x
			tot += int(m.gold)
			if absf(_steps(m) - float(m.mult)) > 0.001 or sh != int(m.base) or absi(roundi(int(m.base) * float(m.mult)) - int(m.gold)) > 0 or (m.vals as Array).size() != (m.cards as Array).size():
				bad += 1
		if tot != int(q.sale):
			bad += 1
		var g0 := run.gold
		if q.ok:
			run.approve(p, [], give)
			if run.gold != g0 + int(q.net) - int(run.last_deal.lost):
				bad += 1
	_check("600 random deals: steps, shares and money agree", bad == 0, "%d bad; slowest quote %.1f ms" % [bad, slow / 1000.0])
	# what a build is worth: 60 hands of 7 (cards by Cards.COPIES) and a table of 5, sold whole or their best set alone,
	# whichever pays more, against the same hands with no parts
	var base := 0.0
	for b2: Array in [[], ["broker"], ["broker", "fence", "collector"], ["broker", "reliquary", "berths", "mirror", "mill"], ["trio"], ["hoard"], ["gap"], ["ballast"],
			["shill"], ["ledger"], ["ledger", "relay", "trio"], ["ledger", "streak", "trio"], ["ledger", "streak", "furnace", "relay", "trio"]]:
		var tot2 := 0.0
		rng.seed = 77
		for i in 60:
			var cs: Array = []
			for k in 12:
				var r2 := rng.randi() % 56
				var rk := 2
				for j in Cards.COPIES.size():
					r2 -= int(Cards.COPIES[j])
					if r2 < 0:
						rk = j + 2
						break
				cs.append(c.call(rng.randi() % 4, rk))
			run = _setup(p, cs.slice(0, 5), cs.slice(5), b2)
			run.grown = {"ledger": 1.0, "streak": 0.75, "furnace": 0.6} # (about what a run that plays to them has late on)
			var qa := run.quote(p, [], range(7))
			var top := int(qa.sale)
			for m: Dictionary in qa.melds:
				top = maxi(top, int(run.quote(p, [], m.cards).sale))
			tot2 += top
		if b2.is_empty():
			base = tot2
		print("POWER x%.2f  %s" % [tot2 / base, b2])
	print("FAILS %d" % fails)
	quit()
