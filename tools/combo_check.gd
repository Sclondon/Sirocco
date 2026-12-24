extends SceneTree
## Checks the rule that sold cards make sets with the port's table (RunState.quote, Cards.partition's table cards):
## one card onto a pair on the table, a table card being bought never joins, used cards join no more until the
## port restocks, the table cards stay, only your cards are paid, a station's table works alike, sell_joins, and
## an order (demand) met by a set with table cards.
##   "$G" --headless --path . --audio-driver Dummy -s res://tools/combo_check.gd
## Prints CHECK lines and FAILS n.

var fails := 0


func _check(what: String, ok: bool, more := "") -> void:
	print("CHECK %-52s %s %s" % [what, "ok" if ok else "FAIL", more])
	if not ok:
		fails += 1


func _port(run: RunState) -> int:
	for p in Data.markets():
		if p != run.home and Data.planet_faction(p) < 0:
			return p
	return Data.markets()[1]


## A fresh run with port p's table and the hand set by hand (cards bought nowhere, so they can be sold anywhere).
func _setup(seed_: int, p: int, table: Array, hand: Array) -> RunState:
	var run := RunState.new(seed_)
	run.tables[p] = table.duplicate()
	run.used[p] = {}
	run.table_day[p] = run.day
	run.hand.clear()
	run.hand_from.clear()
	for c: int in hand:
		run.hand.append(c)
		run.hand_from.append([-1, run.day, 0])
	run.sated_until[p] = 1e9 # (no want, so the sums are plain)
	run.demands.clear()
	return run


func _set_of(q: Dictionary, i: int) -> Dictionary:
	for m: Dictionary in q.melds:
		if (m.cards as Array).has(i):
			return m
	return {}


func _init() -> void:
	var W0 := Cards.make(0, 2)
	var W1 := Cards.make(1, 2)
	var W2 := Cards.make(2, 2)
	var W3 := Cards.make(3, 2)
	var O1 := Cards.make(1, 5)
	var S6 := Cards.make(2, 6)
	var S7 := Cards.make(3, 7)
	var run := RunState.new(11)
	var p := _port(run)

	# 1. One Water sold onto a table pair of Waters: three of a kind, paid on the one card.
	run = _setup(11, p, [W1, W2, O1], [W0])
	var q := run.quote(p, [], [0])
	var m := _set_of(q, 0)
	var alone := run.sell_value(p, 0)
	_check("one card onto a table pair makes three", String(m.get("kind", "")) == "three", str(m.get("kind")))
	_check("... joined table cards 0 and 1", (m.get("table", []) as Array) == [0, 1], str(m.get("table")))
	_check("... paid on your card only", int(m.base) == alone and int(q.sale) == roundi(alone * float(m.mult)), "base %d alone %d mult %.2f" % [m.base, alone, m.mult])
	_check("... pays more than selling it alone", int(q.sale) > alone)
	var t_before: Array = run.table(p).duplicate()
	_check("approve", run.approve(p, [], [0]))
	_check("... table cards stay on the table", run.table(p) == t_before, str(run.table(p)))
	var u := run.table_used(p)
	_check("... the two that joined are used", Array(u) == [true, true, false], str(u))

	# 2. Selling another Water onto the same pair pays it alone (the pair is used until the port restocks).
	run.hand.append(W3)
	run.hand_from.append([-1, run.day, 0])
	q = run.quote(p, [], [run.hand.size() - 1])
	m = _set_of(q, run.hand.size() - 1)
	_check("a second Water onto the used pair: single", String(m.get("kind", "")) == "single", str(m.get("kind")))
	_check("sell_joins is empty then", run.sell_joins(p, run.hand.size() - 1).is_empty())
	run._lay(p)
	_check("restock clears used", not run.table_used(p).has(true), str(run.table_used(p)))

	# 3. A table card being bought in the same deal never joins.
	run = _setup(12, p, [W1, O1], [W0])
	q = run.quote(p, [0], [0])
	m = _set_of(q, 0)
	_check("a table card in take does not join", String(m.get("kind", "")) == "single", str(m.get("kind")))
	q = run.quote(p, [1], [0])
	_check("... another bought, the Water still joins", String(_set_of(q, 0).get("kind", "")) == "pair")

	# 4. A run with table cards; the best grouping for you: your own pair of Ores beats lending one to the run.
	run = _setup(13, p, [S6, S7], [Cards.make(0, 5)])
	q = run.quote(p, [], [0])
	_check("a 5 onto a table 6 and 7: run of three", String(_set_of(q, 0).get("kind", "")) == "run3", str(_set_of(q, 0).get("kind")))
	_check("sell_joins says which", run.sell_joins(p, 0) == [0, 1], str(run.sell_joins(p, 0)))

	# 5. Carrying your own set pays more than leaning on the table for it.
	run = _setup(14, p, [W1], [W0, W2])
	var own := run.quote(p, [], [0, 1])
	run = _setup(14, p, [W1, W2], [W0])
	var lean := run.quote(p, [], [0])
	_check("your own pair + a table Water pays more than one Water onto a table pair", int(own.sale) > int(lean.sale), "%d against %d" % [own.sale, lean.sale])

	# 6. A set needs one of your cards; a table pair alone is nothing.
	run = _setup(15, p, [W1, W2], [O1])
	q = run.quote(p, [], [0])
	_check("no set from table cards alone", String(_set_of(q, 0).get("kind", "")) == "single")

	# 7. An order met by a set that has table cards in it (at the first house seat that takes orders from you).
	var met := -2
	var where := ""
	for f in [-1, 0, 1, 2, 3]:
		var sp7 := run.seat_port(f) if f >= 0 else -1
		for pp in ([sp7] if sp7 >= 0 else Data.markets()):
			if met >= 0 or not RunState.takes(f, pp):
				continue
			run = _setup(16, pp, [W1, W2], [W0])
			if not run.rep_open(f, "orders"):
				continue
			run.demands = [{"faction": f, "port": pp, "need": "three", "by": run.day + 30, "rank": 0, "prize": 500}]
			met = int(run.quote(pp, [], [0]).demand)
			where = Data.planet_name(pp)
	_check("an order for a three met with table cards", met == 0, "at %s: demand %d" % [where, met])

	# 8. A station's table of three works alike.
	var s := Data.stations().size()
	if s > 0:
		var sp := Data.PLANETS.size()
		run = _setup(17, sp, [W1, W2, O1], [W0])
		q = run.quote(sp, [], [0])
		_check("a station: one Water onto its pair", String(_set_of(q, 0).get("kind", "")) == "three")

	# 9. The old rule for comparison: off, no table card joins.
	RunState.SELL_WITH_TABLE = false
	run = _setup(18, p, [W1, W2], [W0])
	q = run.quote(p, [], [0])
	_check("SELL_WITH_TABLE off: single", String(_set_of(q, 0).get("kind", "")) == "single")
	RunState.SELL_WITH_TABLE = true

	# 10. Time: a full hold of 10 against a table of 6, and sell_joins for each card.
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var tb: Array = []
	var hd: Array = []
	for k in 6:
		tb.append(Cards.make(rng.randi() % 4, rng.randi_range(2, 14)))
	for k in 10:
		hd.append(Cards.make(rng.randi() % 4, rng.randi_range(2, 14)))
	run = _setup(19, p, tb, hd)
	var t0 := Time.get_ticks_usec()
	run.quote(p, [], range(10))
	var t1 := Time.get_ticks_usec()
	for i in 10:
		run.sell_joins(p, i)
	var t2 := Time.get_ticks_usec()
	print("TIME quote 10 + 6: %.1f ms; sell_joins for all 10: %.1f ms" % [(t1 - t0) / 1000.0, (t2 - t1) / 1000.0])
	print("FAILS %d" % fails)
	quit()
