extends SceneTree
## Card trading: bots play 150-day runs on the real RunState and map (no flight: days and spice by distance, no gates,
## no pirates), so the card numbers can be tuned. Prints each style's net worth by day (median and best), when it got
## its first upgrade, a Mantle and a Barge, the sets it sold, and a money-pump check (a table bought whole and sold at
## once at the best port nearby).
##   "$G" --headless --path . --audio-driver Dummy -s res://tools/card_sim.gd -- [--runs=12] [--days=150] [--log=<seed, from 1000>]
## Styles: "clumsy" (buys at random, sells everything anywhere, flies anywhere near), "hauler" (buys what sells for
## more nearby, sells singles), "captain" (the sensible player the numbers are tuned for: keeps what it saw on each
## table, buys toward sets, weighs each port's want, what its hand fetches there, its table and the spice to get there),
## "planner" (a captain that keeps its pairs and threes and buys toward fours, full houses and the four spices, selling
## small sets only late or when broke: _project), "pirate" (a captain that robs lane traders). BIG counts the big hands.
## --lever=seek tries a part that lays a card of a rank you hold two of on each table (no gain: 3.4 big hands a run
## against 3.3; not built).

var STYLES := ["clumsy", "hauler", "captain"]
const SIDE_GOLD := 2500.0 # the captain values a unit of push for its side at this much gold
var sides := [0]
var bribe := "never" # never / always / late (only to join the leader after 70% of the run)
var side_bias := 1.0
const AT := [5, 10, 20, 40, 85, 150]
const REACH := 2600.0 # how far a bot looks for its next port
var runs := 12
var days := 150
var by_start := false # --start=all|seats|<planets, by commas>: sides are start planets (the user's pick of a start)
var hull_k := -1 # --hull=<name>: the starting ship
var _near := {}
var planning := false # the "planner" style: a captain that keeps pairs and threes toward the big hands
const BIG := ["four", "full_house", "court", "run5", "flush5"]
var derelicts := 0.0 # --derelicts=N: distress-signal cards picked up a run (Derelicts: a fresh card by its RANK_W, a trap's the better of two; each costs a day's detour)
var use_stations := true # --no_stations: the bots ignore the stations' tables (to compare)
var station_stops := 0 # landings at a station, all styles
var station_buys := 0 # cards bought off a station's table
var slots_less := 0 # --slots_less=1: this many slots left empty of trading parts (ship parts take them)
var ev_rules := {} # rule -> landings at a port with it, holding cards
var ev_treats := {} # treatment -> cards sold with it
var free_parts: Array = []
var fit_ship := ["s_shield", "s_hold"] # --fit=<ids>: a careful captain's ship parts, kept once fitted
var lever := "" # --lever=<name>: a way to make the big hands reachable, tried in the sim (see _lever)


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--runs="):
			runs = int(a.substr(7))
		elif a.begins_with("--days="):
			days = int(a.substr(7))
			RunState.days_total = days
		elif a.begins_with("--side="):
			sides = [0, 1, 2, 3] if a.substr(7) == "all" else [int(a.substr(7))]
		elif a.begins_with("--styles="):
			STYLES = Array(a.substr(9).split(","))
		elif a.begins_with("--oss="):
			RunState.OSSUREN_TRAIT = a.substr(6)
		elif a.begins_with("--bribe="):
			bribe = a.substr(8)
		elif a.begins_with("--start="):
			by_start = true
			sides = []
			for f in 4:
				for p in Data.starts(f):
					if a.substr(8) == "all" or (a.substr(8) == "seats" and RunState.HOMES.has(Data.planet_name(p))) or a.substr(8).split(",").has(Data.planet_name(p)):
						sides.append(p)
		elif a.begins_with("--hull="):
			hull_k = -2 if a.substr(7) == "house" else Data.hull_index(a.substr(7)) # house: each start's own house ship
		elif a.begins_with("--table="):
			RunState.TABLE_MAX = int(a.substr(8))
		elif a.begins_with("--reach="): # the war's rules, as tools/territory_sim.gd takes them
			RunState.REACH_N = int(a.substr(8))
		elif a.begins_with("--camp_k="):
			RunState.CAMP_K = Array(a.substr(9).split(",")).map(func(x): return float(x))
		elif a.begins_with("--drive="):
			RunState.CAMP_DRIVE = float(a.substr(8))
		elif a.begins_with("--derelicts="):
			derelicts = float(a.substr(12))
		elif a.begins_with("--tpow="):
			Cards.TABLE_POW = float(a.substr(7))
		elif a.begins_with("--kind_k="):
			Cards.KIND_K = float(a.substr(9))
		elif a == "--solo":
			RunState.SELL_WITH_TABLE = false # (the old rule: sets from your cards alone)
		elif a == "--no_treats": # (the user's A, B and E of 2026-12-26 measured one by one)
			RunState.TREATS_ON = false
		elif a == "--no_rules":
			RunState.RULES_ON = false
		elif a == "--no_new_parts":
			RunState.NEW_PARTS_ON = false
		elif a.begins_with("--slots_less="):
			slots_less = int(a.substr(13))
		elif a.begins_with("--free="): # fit these parts free on day 1 (to see what a build is worth)
			free_parts = Array(a.substr(7).split(","))
		elif a.begins_with("--ship_slot="):
			RunState.SHIP_SLOT = int(a.substr(12)) # part slots every hull has on top of its own (ship parts share them)
		elif a.begins_with("--fit="):
			fit_ship = Array(a.substr(6).split(",", false)) # the ship parts the captain buys when it sees them
		elif a == "--no_stations":
			use_stations = false
		elif a.begins_with("--station_w="):
			RunState.STATION_W = float(a.substr(12))
		elif a.begins_with("--station_buy="):
			RunState.STATION_BUY_K = float(a.substr(14))
		elif a.begins_with("--station_high="):
			RunState.STATION_HIGH = float(a.substr(15))
		elif a.begins_with("--seed0="):
			SEED0 = int(a.substr(8))
		elif a.begins_with("--stand="):
			RunState.STAND_K = float(a.substr(8))
		elif a.begins_with("--tire="):
			RunState.TIRE_K = float(a.substr(7))
		elif a.begins_with("--chest="):
			RunState.WAR_CHEST_K = float(a.substr(8))
		elif a.begins_with("--hold="):
			RunState.CAMP_HOLD = float(a.substr(7))
		elif a.begins_with("--side_push="):
			RunState.SIDE_PUSH_K = Array(a.substr(12).split(",")).map(func(x): return float(x))
		elif a.begins_with("--give="):
			for kv in a.substr(7).split(","):
				RunState.START_HELD[kv.get_slice(":", 0)] = int(kv.get_slice(":", 1))
		elif a.begins_with("--lever="):
			lever = a.substr(8)
			if lever == "spices":
				RunState.SPICE_OTHER_K = 1.0 # (spice worlds deal the other three spices as often as their own suit allows)
		elif a.begins_with("--bias="):
			side_bias = float(a.substr(7))
		elif a.begins_with("--holds="):
			match a.substr(8):
				"small":
					RunState.HOLD_CARDS = {"Drifter": 6, "Veil": 6, "Lancer": 7, "Mantle": 7, "Regent": 8, "Barge": 8, "Wheel": 8}
				"big":
					RunState.HOLD_CARDS = {"Drifter": 8, "Veil": 8, "Lancer": 9, "Mantle": 10, "Regent": 11, "Barge": 11, "Wheel": 11}
	_values()
	_pump()
	for sd in sides:
		for st in STYLES:
			_style(st, sd)
	quit()


## What sets of the commonest and rarest cards make at the base price.
func _values() -> void:
	print("VALUE card at base, to buy, a pair, three, four of a kind (Cards.KINDS)")
	for r in [2, 5, 8, 10, 11, 14]:
		var c := Cards.make(0, r)
		var v := Cards.base_value(c)
		print("  %-2s %-9s %5.0f  buy %5.0f  pair %5.0f  three %5.0f  four %6.0f" % [Cards.RANKS[r - 2], Cards.name_of(c), v,
			v * RunState.BUY_K, v * 2 * Cards.KINDS.pair[0], v * 3 * Cards.KINDS.three[0], v * 4 * Cards.KINDS.four[0]])
	var f := RunState.new(3)
	var lo := 1e9
	var hi := 0.0
	for p in Data.markets():
		lo = minf(lo, f.fuel_unit(p))
		hi = maxf(hi, f.fuel_unit(p))
	print("FUEL a tank unit %d to %d gold; a hop in a system (800) %.2f units, a jump (2000) %.2f" % [lo, hi,
		800.0 / 40.0 * Data.BURN_CRUISE, 2000.0 / 320.0 * Data.BURN_FOLD])


## A whole table bought and sold together at one port nearby (same layer, within REACH): the best ratio found, and the
## tenth best (a typical good find).
func _pump() -> void:
	var run := RunState.new(7)
	run.gold = 1000000
	run.levels.hold = 40
	var ks: Array = []
	var line := ""
	var worst := 0.0
	for p in Data.markets():
		var t: Array = run.table(p)
		if t.size() < 2:
			continue
		var cost := 0
		for c in t:
			cost += run.card_price(p, c)
		var best := 0.0
		for q in _near_ports(p):
			var vals: Array = []
			for c in t:
				vals.append(run.card_sell(q, c))
			var part := Cards.partition(t, vals, Cards.want(q))
			var k := float(part.gold) / maxf(1.0, cost)
			if k > best:
				best = k
			if k > worst:
				worst = k
				line = "%s -> %s: %d cards cost %d, sell %d" % [Data.planet_name(p), Data.planet_name(q), t.size(), cost, part.gold]
		ks.append(best)
	ks.sort()
	print("PUMP whole table resold at the best port near: best x%.2f (%s), tenth best x%.2f, median x%.2f" % [worst, line,
		ks[-10], ks[ks.size() / 2]])


var SEED0 := 1000 # --seed0=N: first seed (fresh seeds for a check)


func _style(st: String, sd: int) -> void:
	var by := {}
	var ev := {"upgrade": [], "Barge": [], "Regent": [], "parts": []}
	var sets := {}
	for i in runs:
		var r := _play(st, SEED0 + i, sets, ev, sd)
		for d in AT:
			if not by.has(d):
				by[d] = []
			by[d].append(int(r.get(d, 0)))
	var s := "STYLE %-8s %s worth by day (median / best):" % [st, ("start %s (%s) in %s" % [Data.planet_name(sd), Cards.SUITS[Data.start_side(sd)], ("house" if hull_k == -2 else String(Data.HULLS[maxi(0, hull_k)].name))]) if by_start else ("side %s" % Cards.SUITS[sd])]
	for d in AT:
		var a: Array = by[d]
		a.sort()
		s += "  %d: %d / %d" % [d, a[a.size() / 2], a[-1]]
	print(s)
	var e := "  first"
	for k in ["upgrade", "Barge", "Regent"]:
		var a: Array = ev[k]
		a.sort()
		e += "  %s: %d of %d runs%s" % [k, a.size(), runs, (", median day %d, earliest %d" % [a[a.size() / 2], a[0]]) if not a.is_empty() else ""]
	print(e)
	var sc: Array = ev.get("score", [])
	sc.sort()
	var bk: Array = ev.get("broke", [])
	bk.sort()
	print("  BROKE (gold and hand under 150) in %d of %d runs, median day %d, earliest %d" % [bk.size(), runs, bk[bk.size() / 2] if not bk.is_empty() else 0, bk[0] if not bk.is_empty() else 0])
	print("  SPICE consumed %.1f a run (one per %.0f days), days of travel cruised for want of spice %.1f a run; tanks needed %.1f a run; spice on the table at %d%% of landings (%d landings a run)" % [float(ev.get("spice", 0)) / runs, 150.0 * runs / maxf(1.0, float(ev.get("spice", 0))), float(ev.get("crawl", 0.0)) / runs, float(ev.get("fuel_need", 0.0)) / runs, roundi(100.0 * int(ev.get("spice_seen", 0)) / maxf(1.0, int(ev.get("land", 0)))), int(ev.get("land", 0)) / runs])
	if int(ev.get("kills", 0)) > 0:
		print("  PIRATE kills %.1f a run, cards destroyed %.1f a run" % [float(ev.kills) / runs, float(ev.get("burnt", 0)) / runs])
	print("  STATIONS landings %.1f a run (of %d), cards bought there %.1f a run" % [float(ev.get("st_stop", 0)) / runs, int(ev.get("land", 0)) / runs, float(ev.get("st_buy", 0)) / runs])
	print("  THRONE side won %d of %d; score median %d best %d; switched %d" % [int(ev.get("won", 0)), runs, sc[sc.size() / 2] if not sc.is_empty() else 0, sc[-1] if not sc.is_empty() else 0, int(ev.get("switched", 0))])
	print("  THRONE taken by (Ossuren, Vael, Karst, Nacre): ", ev.get("wins_by", []))
	var pc := {}
	for id in ev.parts:
		pc[id] = int(pc.get(id, 0)) + 1
	print("  parts bought (%d in %d runs): %s" % [ev.parts.size(), runs, pc])
	print("  RULES landings (%d runs) %s; TREATED cards sold: gilded %d, wild %d, volatile %d" % [runs, ev_rules, int(ev_treats.get(1, 0)), int(ev_treats.get(2, 0)), int(ev_treats.get(3, 0))])
	ev_rules = {}
	ev_treats = {}
	var ks: Array = sets.keys()
	ks.sort_custom(func(a, b) -> bool: return int(sets[a][1]) > int(sets[b][1]))
	var lands := maxf(1.0, float(sets.get("~any_mark", [0, 0])[0]))
	var n_sets := 0
	var n_pairs := 0
	var n_big := 0
	for k in sets.keys():
		var kk := String(k).trim_suffix("*")
		if kk.begins_with("~") or kk == "single":
			continue
		n_sets += int(sets[k][0])
		if kk == "pair":
			n_pairs += int(sets[k][0])
		if kk == "four" or kk == "court":
			n_big += int(sets[k][0])
	var gp: Array = sets.get("~gap", [0, 0])
	print("  TABLE max %d: stops offering a card that makes a set %d%%, stops buying nothing %d%%; sets sold %.1f a run (pairs %d%%), fours and courts %.2f a run; days between set sales %.1f" % [RunState.TABLE_MAX, roundi(100.0 * float(sets.get("~any_mark", [0, 0])[1]) / lands), roundi(100.0 * float(sets.get("~no_buy", [0, 0])[0]) / lands), float(n_sets) / runs, roundi(100.0 * n_pairs / maxf(1.0, n_sets)), float(n_big) / runs, float(gp[1]) / maxf(1.0, float(gp[0]))])
	var t1: Array = sets.get("~table1", [0, 0])
	var tn: Array = sets.get("~tablen", [0, 0])
	print("  COMBO landings where the hand carried joins the table %d%%, a random hand of its size %d%%; sets sold with table cards %.1f a run (one card of yours %.1f, avg %d gold; more %.1f, avg %d gold)" % [roundi(100.0 * int(ev.get("combo_mine", 0)) / maxf(1.0, int(ev.get("combo_land", 0)))), roundi(100.0 * int(ev.get("combo_rand", 0)) / maxf(1.0, int(ev.get("combo_land", 0)))), float(int(t1[0]) + int(tn[0])) / runs, float(t1[0]) / runs, int(t1[1]) / maxi(1, int(t1[0])), float(tn[0]) / runs, int(tn[1]) / maxi(1, int(tn[0]))])
	print("  BIG hands (four, full house, four spices, run or flush of 5): %.2f a run, in %d of %d runs" % [float(ev.get("big_n", 0)) / runs, int(ev.get("big_runs", 0)), runs])
	var t := "  sold (count, gold):"
	for k in ks:
		t += " %s %d/%d" % [k, sets[k][0], sets[k][1]]
	print(t)


## One run; returns {day: net worth} at each day.
func _play(st: String, seed_: int, sets: Dictionary, ev: Dictionary, sd := 0) -> Dictionary:
	var pirate := st == "pirate" # (a pirate captain: trades like the captain and robs lane traders on the way, _rob)
	if pirate:
		st = "captain"
	planning = st == "planner" # (a captain who builds toward the big hands: _project)
	if planning:
		st = "captain"
	var hk := Data.house_hull(sd) if hull_k == -2 else hull_k
	var run := RunState.new(seed_, 0, sd, hk) if by_start else RunState.new(seed_, sd, -1, hk)
	for id: String in free_parts:
		run.fit_part(id)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var seen := {} # port -> the cards on its table when last there
	if run.first_port >= 0: # (the game points the player there at the start)
		seen[run.first_port] = run.table(run.first_port).duplicate()
	var p := run.home
	var out := {}
	var mark := 1
	var got := {}
	var log := st == "captain" and ("--log=%d" % seed_) in OS.get_cmdline_user_args()
	while not run.over():
		var g0 := run.gold
		var of := run.bribe_offer()
		if not of.is_empty():
			var take := bribe == "always" or (bribe == "late" and run.day > RunState.days_total * 0.7) # (only weaker sides bribe, so a late switch is to a side behind)
			if take:
				run.take_bribe()
				ev["switched"] = int(ev.get("switched", 0)) + 1
			else:
				run.refuse_bribe()
		if not run.hand.is_empty():
			sets["~landings"] = [int(sets.get("~landings", [0, 0])[0]) + 1, int(sets.get("~landings", [0, 0])[1]) + (1 if run.hints(p).any(func(h: String) -> bool: return h != "" and h != "pair") else 0)]
			sets["~any_mark"] = [int(sets.get("~any_mark", [0, 0])[0]) + 1, int(sets.get("~any_mark", [0, 0])[1]) + (1 if run.hints(p).any(func(h: String) -> bool: return h != "") else 0)]
		for dd: Dictionary in run.demands:
			if run.toward(dd) >= 1.0:
				sets["~ready"] = [int(sets.get("~ready", [0, 0])[0]) + 1, int(sets.get("~ready", [0, 0])[1]) + (1 if RunState.takes(int(dd.faction), p) else 0)]
			_lever(run, p)
			if RunState.SELL_WITH_TABLE and not run.table(p).is_empty():
				_combo_count(run, p, rng, ev)
		_sell(st, run, p, sets, rng)
		_spend(st, run, p, ev, got)
		var h0 := run.hand.duplicate()
		var n0 := run.hand.size() - run.table(p).size()
		_buy(st, run, p, rng)
		if Data.is_station(p):
			ev["st_stop"] = int(ev.get("st_stop", 0)) + 1
			ev["st_buy"] = int(ev.get("st_buy", 0)) + maxi(0, (run.hand.size() - run.table(p).size()) - n0) / 2
		if run.hand == h0:
			sets["~no_buy"] = [int(sets.get("~no_buy", [0, 0])[0]) + 1, 0]
		seen[p] = run.table(p).duplicate()
		var q := _next(st, run, p, seen, rng)
		var d := Data.planet_pos(p).distance_to(Data.planet_pos(q))
		var used := _fuel_for(run, d)
		ev["fuel_need"] = float(ev.get("fuel_need", 0.0)) + used / run.fuel_max()
		ev["land"] = int(ev.get("land", 0)) + 1
		if run.table(p).any(func(c: int) -> bool: return not Cards.is_joker(c) and RunState.SPICE_FILL.has(Cards.good(c))):
			ev["spice_seen"] = int(ev.get("spice_seen", 0)) + 1
		var left := used # (spice consumed on the way as the tank runs low, as a player would)
		while left > run.fuel:
			if run.burnable().is_empty():
				break
			if run.fuel_gap() < run.fuel_max() * RunState.SPICE_REFUSE:
				left -= run.fuel
				run.fuel = 0.0
			if not _eat_spice(run, p, 0.0):
				break
		used = left
		var crawl := 0.0 # (dry: the rest cruised, no fold; cruising burns nothing and the calendar runs by distance, so no days are lost)
		if used > run.fuel:
			ev["crawl"] = float(ev.get("crawl", 0.0)) + (1.0 - run.fuel / used) * _days_for(run, d)
			used = run.fuel
		run.fuel -= used
		if log and run.day < 50:
			print("  LOG d%.0f %-8s %+5d gold %5d hand %2d/%d %s -> %s (%.0f, %.2f fuel)" % [run.day, Data.planet_name(p),
				run.gold - g0, run.gold, run.hand.size(), run.capacity(), _hand_text(run), Data.planet_name(q), d, used])
		run.advance(_days_for(run, d) + crawl)
		p = q
		if derelicts > 0.0 and rng.randf() < derelicts * (_days_for(run, d) + crawl) / float(RunState.days_total) and run.space() > 0:
			var trap := rng.randf() < Derelicts.TRAP_SHARE
			var best := 2
			for k in (2 if trap else 1):
				var tot := 0.0
				for x in Derelicts.RANK_W:
					tot += x
				var u := rng.randf() * tot
				for j in Derelicts.RANK_W.size():
					u -= float(Derelicts.RANK_W[j])
					if u <= 0.0:
						best = maxi(best, j + 2)
						break
			run.hand.append(Cards.make(rng.randi() % Cards.SUITS.size(), best))
			run.hand_from.append([-1, run.day, 0])
			run._sync()
			run.advance(1.0) # (the detour)
			ev["derelict"] = int(ev.get("derelict", 0)) + 1
		if pirate:
			_rob(run, p, rng, ev)
		while mark <= int(run.day) and mark <= days:
			out[mark] = run.net_worth()
			mark += 1
		if not ev.has("~broke_this") and run.gold + run.hand.reduce(func(a: int, c: int) -> int: return a + run.card_sell(p, c), 0) < 150:
			ev["~broke_this"] = true
			ev["broke"] = ev.get("broke", []) + [int(run.day)]
	while mark <= days:
		out[mark] = run.net_worth()
		mark += 1
	ev.erase("~broke_this")
	ev["big_runs"] = int(ev.get("big_runs", 0)) + (1 if int(run.get_meta("big", 0)) > 0 else 0)
	ev["big_n"] = int(ev.get("big_n", 0)) + int(run.get_meta("big", 0))
	ev["burnt"] = int(ev.get("burnt", 0)) + run.destroyed - run.spice_used
	ev["spice"] = int(ev.get("spice", 0)) + run.spice_used
	var fs := run.final_score()
	ev["won"] = int(ev.get("won", 0)) + (1 if fs.won else 0)
	var wb: Array = ev.get("wins_by", [0, 0, 0, 0])
	wb[run.throne()] += 1
	ev["wins_by"] = wb
	if not ev.has("score"):
		ev["score"] = []
	ev["score"].append(int(fs.score))
	sets["~posted"] = [int(sets.get("~posted", [0, 0])[0]) + run.posted, 0]
	sets["~changes"] = [int(sets.get("~changes", [0, 0])[0]) + run.changes, 0]
	return out


## The planner's projects: {rank: true} for the (at most two) ranks it holds two or more of, the commonest first, and
## the four spice ranks when it holds two or more different ones (building the four spices).
func _project(run: RunState) -> Dictionary:
	var n := {}
	var spice := {}
	for c in run.hand:
		if Cards.is_joker(c):
			continue
		n[Cards.rank(c)] = int(n.get(Cards.rank(c), 0)) + 1
		if Cards.rank(c) >= Cards.FACE_RANK:
			spice[Cards.rank(c)] = true
	var rs: Array = n.keys().filter(func(r): return int(n[r]) >= 2)
	rs.sort_custom(func(a, b) -> bool: return int(n[a]) > int(n[b]) or (int(n[a]) == int(n[b]) and int(a) < int(b)))
	var out := {}
	for r in rs.slice(0, 2):
		out[int(r)] = true
	if spice.size() >= 2 and run.day > 15:
		for r in range(Cards.FACE_RANK, 15):
			out[r] = true
	return out


## A lever tried for the big hands, on landing at p (the planner and captain alike see it):
## "seek": the Seeker part (one card on the table is one of a rank you hold two or more of, if the port has one in
## its back room); "hint": nothing here (the planner reads the next table: _next_table); "" none.
func _lever(run: RunState, p: int) -> void:
	if lever != "seek" or not planning:
		return
	var n := {}
	for c in run.hand:
		if not Cards.is_joker(c):
			n[Cards.rank(c)] = int(n.get(Cards.rank(c), 0)) + 1
	var t: Array = run.tables[p]
	var st: Array = run.stocks[p]
	for r in n:
		if int(n[r]) < 2 or t.any(func(c: int) -> bool: return not Cards.is_joker(c) and Cards.rank(c) == int(r)):
			continue
		for j in st.size():
			if not Cards.is_joker(int(st[j])) and Cards.rank(int(st[j])) == int(r):
				var c: int = st[j]
				st.remove_at(j)
				if t.size() >= RunState.table_size(p) and not t.is_empty():
					st.append(t.pop_at(0))
				t.append(c)
				return
	return


func _hand_text(run: RunState) -> String:
	var s := ""
	for c in run.hand:
		s += "%s%s " % [Cards.label(c), "?" if Cards.is_joker(c) else Cards.SUITS[Cards.suit(c)].substr(0, 1)]
	return s



## The pirate bot's leg: about one in two legs it meets a lane trader and kills it (seen more often in a side's
## space), keeps what it can of the cards (a third burn in the fight), pays repairs; wanted levels bring patrols and
## bounty hunters (a card burnt, more repairs), and it pays its fines when it can spare twice the sum.
func _rob(run: RunState, p: int, rng: RandomNumberGenerator, ev: Dictionary) -> void:
	var f_here := Data.planet_faction(p)
	if rng.randf() < 0.5:
		var cands: Array = []
		for i in run.traders.list.size():
			var t: Dictionary = run.traders.list[i]
			if t.hand.size() >= 2 and (int(t.to) == p or int(t.at) == p or rng.randf() < 0.05):
				cands.append(i)
		if not cands.is_empty():
			var i: int = cands[rng.randi() % cands.size()]
			var side_: int = run.traders.list[i].side
			var seen := rng.randf() < (0.7 if f_here >= 0 else 0.35)
			var mark := run.act(side_, "kill", seen, Data.planet_system(p))
			var cards := run.traders.lose(i)
			var id := run.book_new("wreck", cards, side_ if mark else -1)
			for j in range(run.book_cards(id).size() - 1, -1, -1):
				if rng.randf() < 0.5:
					run.book_burn(id, j)
			run.book_take(id)
			run.book_close(id, p)
			run.gold = maxi(0, run.gold - 350) # (the fight's cost: shields, ammunition, fighters)
			ev["kills"] = int(ev.get("kills", 0)) + 1
	if f_here >= 0 and run.wanted_step(f_here) >= 2 and rng.randf() < 0.5 and not run.hand.is_empty():
		run.lose_hand_card(rng.randi() % run.hand.size(), "burn")
		run.gold = maxi(0, run.gold - 200)
	if run.bounty >= 1.0 and rng.randf() < 0.3:
		run.gold = maxi(0, run.gold - 250)
	for f in 4:
		if f == f_here and run.wanted_step(f) >= 1 and run.gold > run.fine(f) * 2:
			run.pay_fine(f, p)
	if run.bounty >= 1.0 and run.gold > run.fine(-1) * 2:
		run.pay_fine(-1, p)

## Spice for a trip of d: between systems (past 900) the bots fold, inside one they cruise.
const BUY_SPICE := false # (bots buy no spice just to fold: it costs more than the time saved is worth to them)

## Consumes the hand's least worth spice card when the tank is under `below` of full (0: whenever it fits). False if none.
func _eat_spice(run: RunState, p: int, below: float) -> bool:
	if below > 0.0 and run.fuel >= run.fuel_max() * below:
		return false
	var best := -1
	for i in run.burnable():
		var paired := run.hand.filter(func(c: int) -> bool: return Cards.rank(c) == Cards.rank(run.hand[i])).size() > 1
		if planning and _project(run).has(Cards.rank(run.hand[i])):
			continue
		if run.spice_fill(i) > 0.0 and not paired and (best < 0 or run.card_sell(p, run.hand[i]) < run.card_sell(p, run.hand[best])):
			best = i
	return best >= 0 and run.consume_spice(best) > 0.0


func _fuel_for(run: RunState, d: float) -> float:
	var spd := float(run.max_speed())
	var u := (d / (spd * 8.0) * Data.BURN_FOLD) if d > 900.0 else (d / spd * Data.BURN_CRUISE)
	return u * pow(float(Data.HULLS[run.kind]["size"]) / 6.0, 0.6) * (RunState.VAEL_FUEL_K if run.my_trait() == "fuel" else 1.0)


func _days_for(run: RunState, d: float) -> float:
	return maxf(d / (float(run.max_speed()) * 4.0), 1.0)


## On landing: does the hand carried offer a set with this table's cards, and would a random hand of the same size
## (cards drawn by Cards.COPIES, any suit)? For the COMBO line.
func _combo_count(run: RunState, p: int, _rng: RandomNumberGenerator, ev: Dictionary) -> void:
	var rng := RandomNumberGenerator.new() # (its own draws, so the bot's own luck is the same with and without it)
	rng.seed = hash([p, run.day, run.gold])
	ev["combo_land"] = int(ev.get("combo_land", 0)) + 1
	var can: Array = []
	for i in run.hand.size():
		if run.can_sell_here(p, i):
			can.append(i)
	if not can.is_empty() and run.quote(p, [], can).melds.any(func(m: Dictionary) -> bool: return not (m.table as Array).is_empty()):
		ev["combo_mine"] = int(ev.get("combo_mine", 0)) + 1
	var tot := 0
	for x in Cards.COPIES:
		tot += int(x)
	var cs: Array = []
	var vals: Array = []
	for k in maxi(run.hand.size(), 6):
		var u := rng.randi() % tot
		var r := 2
		for j in Cards.COPIES.size():
			u -= int(Cards.COPIES[j])
			if u < 0:
				r = j + 2
				break
		var c := Cards.make(rng.randi() % 4, r)
		cs.append(c)
		vals.append(run.card_sell(p, c))
	var tcs: Array = []
	var tvals: Array = []
	for c: int in run.table(p):
		tcs.append(c)
		tvals.append(run.card_sell(p, c))
	if Cards.partition(cs, vals, {}, run.mods(), tcs, tvals).melds.any(func(m: Dictionary) -> bool: return not (m.table as Array).is_empty()):
		ev["combo_rand"] = int(ev.get("combo_rand", 0)) + 1


# ---------------------------------------------------------------- selling

func _sell(st: String, run: RunState, p: int, sets: Dictionary, rng: RandomNumberGenerator) -> void:
	var can: Array = []
	for i in run.hand.size():
		if run.can_sell_here(p, i):
			can.append(i)
	if can.is_empty():
		return
	if run.rule_at(p) != "":
		ev_rules[run.rule_at(p)] = int(ev_rules.get(run.rule_at(p), 0)) + 1
	if run.rule_at(p) == "one": # (one card, or none until a fresh table: the one that pays most over what it cost)
		if not run.rule_ready(p):
			return
		var top := -1
		for i in can:
			if top < 0 or run.sell_value(p, i) > run.sell_value(p, top):
				top = i
		if st == "clumsy" or not (_project(run) if planning else {}).has(Cards.rank(run.hand[top])):
			can = [top]
		else:
			return
	var late := run.day > RunState.days_total - 5
	var give: Array = []
	if st == "clumsy":
		for i in can:
			if rng.randf() < 0.7 or late:
				give.append(i)
	else:
		var q := run.quote(p, [], can)
		if int(q.prize) > 0:
			give = can.duplicate()
		var proj := _project(run) if planning else {}
		for m: Dictionary in q.melds:
			if int(q.prize) > 0:
				break
			if planning and not late and not BIG.has(String(m.kind)) and run.gold >= 300 \
					and m.cards.any(func(k: int) -> bool: return proj.has(Cards.rank(run.hand[k]))):
				continue # (kept toward a big hand)
			var paid := 0
			var near := 0
			for i in m.cards:
				paid += int(run.hand_from[i][2])
				near += _best_near(run, p, run.hand[i])
			var single := String(m.kind) == "single"
			var ok := late
			if st == "hauler":
				ok = ok or float(m.gold) >= paid * 1.1
			elif single:
				# a single: sell when this is about the best price around, or the hand is full
				ok = ok or (float(m.gold) >= paid * 1.1 and float(m.gold) >= near * 0.85) or (run.space() <= 0 and float(m.gold) >= paid) or (run.gold < 300 and float(m.gold) >= paid * 0.75)
			else:
				ok = ok or float(m.gold) >= paid * 1.15 or bool(m.wanted)
				if st == "captain" and not late and run.meets_open(String(m.kind), m.cards.map(func(k): return run.hand[k])) >= 0:
					ok = false # kept for a demand elsewhere
			if ok:
				give.append_array(m.cards)
	if give.is_empty():
		return
	var q2 := run.quote(p, [], give)
	if not q2.ok:
		return
	if int(q2.prize) > 0:
		sets["~demand"] = [int(sets.get("~demand", [0, 0])[0]) + 1, int(sets.get("~demand", [0, 0])[1]) + int(q2.prize)]
	for m: Dictionary in q2.melds:
		var k := String(m.kind) + ("*" if m.wanted else "")
		if String(m.kind) != "single":
			if run.has_meta("last_set"):
				sets["~gap"] = [int(sets.get("~gap", [0, 0])[0]) + 1, int(sets.get("~gap", [0, 0])[1]) + int(run.day - float(run.get_meta("last_set")))]
			run.set_meta("last_set", run.day)
		if String(m.kind) != "single" and not run.has_meta("first_set"):
			run.set_meta("first_set", run.day)
			sets["~first_set_day"] = [int(sets.get("~first_set_day", [0, 0])[0]) + 1, int(sets.get("~first_set_day", [0, 0])[1]) + int(run.day)]
		if BIG.has(String(m.kind)):
			run.set_meta("big", int(run.get_meta("big", 0)) + 1)
		if not sets.has(k):
			sets[k] = [0, 0]
		sets[k][0] += 1
		sets[k][1] += int(m.gold)
		if not (m.get("table", []) as Array).is_empty():
			var kt := "~table" + ("1" if (m.cards as Array).size() == 1 else "n")
			sets[kt] = [int(sets.get(kt, [0, 0])[0]) + 1, int(sets.get(kt, [0, 0])[1]) + int(m.gold)]
	for i in give:
		if Cards.treat(run.hand[i]) > 0:
			ev_treats[Cards.treat(run.hand[i])] = int(ev_treats.get(Cards.treat(run.hand[i]), 0)) + 1
	run.approve(p, [], give)


# ---------------------------------------------------------------- buying

const HINT_GAIN := {"three": 1.0, "run": 0.8, "flush": 0.5, "pair": 0.45, "any": 0.6, "": 0.0}
const PLAN_GAIN := 2.0 # the planner values a card toward a big hand at this much more than its price nearby


func _buy(st: String, run: RunState, p: int, rng: RandomNumberGenerator) -> void:
	if run.day > RunState.days_total - 6:
		return
	var reserve := mini(120, roundi(run.gold * 0.25))
	while BUY_SPICE and run.fuel < run.fuel_max() * 0.8 and run.burnable().size() < 3: # keep three spices for the tank: the cheapest on the table
		var t0: Array = run.table(p)
		var cheap := -1
		for i in t0.size():
			if not Cards.is_joker(int(t0[i])) and RunState.SPICE_FILL.has(Cards.good(int(t0[i]))) and run.card_price(p, int(t0[i])) <= run.gold and (cheap < 0 or run.card_price(p, int(t0[i])) < run.card_price(p, int(t0[cheap]))):
				cheap = i
		if cheap >= 0 and run.space() <= 0: # full: sell the least worth other card to make room
			var low := -1
			for j in run.hand.size():
				if Cards.fuel_of(run.hand[j]) <= 0.0 and (low < 0 or run.card_sell(p, run.hand[j]) < run.card_sell(p, run.hand[low])):
					low = j
			if low >= 0:
				run.approve(p, [], [low])
				t0 = run.table(p)
				cheap = -1
				for i in t0.size():
					if not Cards.is_joker(int(t0[i])) and RunState.SPICE_FILL.has(Cards.good(int(t0[i]))) and run.card_price(p, int(t0[i])) <= run.gold and (cheap < 0 or run.card_price(p, int(t0[i])) < run.card_price(p, int(t0[cheap]))):
						cheap = i
		if cheap < 0 or run.space() <= 0 or not run.approve(p, [cheap], []):
			break
	while run.space() > 0:
		var t: Array = run.table(p)
		var proj := _project(run) if planning else {}
		var best := -1
		var best_v := 0.0
		for i in t.size():
			var c: int = t[i]
			var price := run.card_price(p, c)
			if price > run.gold - (60 if st == "clumsy" else reserve):
				continue
			var v := 0.0
			match st:
				"clumsy":
					v = rng.randf() - 0.5
				"hauler":
					v = _best_near(run, p, c) - price * 1.3
				"captain":
					var h := Cards.completes(run.hand, c)
					v = _best_near(run, p, c) * (1.0 + float(HINT_GAIN[h])) - price * 1.15
					if planning and not Cards.is_joker(c) and proj.has(Cards.rank(c)):
						var held := run.hand.filter(func(x: int) -> bool: return not Cards.is_joker(x) and Cards.rank(x) == Cards.rank(c)).size()
						if Cards.rank(c) < Cards.FACE_RANK or held == 0 or held >= 2:
							v += _best_near(run, p, c) * PLAN_GAIN # (toward a four, a full house or the four spices)
					for d: Dictionary in run.demands:
						var up := run.toward(d, c) - run.toward(d)
						if up > 0.0:
							v += float(d.prize) * up * run.toward(d, c) * 0.6
			if v > best_v:
				best_v = v
				best = i
		if best < 0 or not run.approve(p, [best], []):
			return


# ---------------------------------------------------------------- spending

func _spend(st: String, run: RunState, p: int, ev: Dictionary, got: Dictionary) -> void:
	run.fill(p)
	if Data.is_station(p):
		return # (a station trades only)
	run.repair()
	var keep := 700
	for n in ["Barge", "Regent"]:
		var h := -1
		for k in Data.HULLS.size():
			if String(Data.HULLS[k]["name"]) == n:
				h = k
		if h >= 0 and run.hull_capacity(h) > run.capacity() and run.gold - run.hull_cost(h) > keep and run.change_hull(h):
			_event(ev, got, n, run.day)
	if st == "captain":
		var pick := ""
		var slots := maxi(1, run.part_slots() - slots_less)
		if run.parts.size() >= slots: # full: swap the cheapest fitted part for a dearer one on offer
			var low := ""
			for id in run.parts:
				if Cards.PARTS[id].has("ship"):
					continue
				if low == "" or int(Cards.PARTS[id].price) < int(Cards.PARTS[low].price):
					low = id
			for id in run.offers(p) if low != "" else []:
				var pr := int(Cards.PARTS[id].price)
				if not run.parts.has(id) and pr > int(Cards.PARTS[low].price) * 2 and run.gold - pr > 1500 + pr * 0.3:
					run.sell_part(low)
					break
		for id in run.offers(p):
			var pr := int(Cards.PARTS[id].price)
			if run.parts.size() < slots and run.can_buy_part(p, id) and run.gold - pr > 1500 + pr * 0.3 and (pick == "" or pr > int(Cards.PARTS[pick].price)):
				pick = id
		if pick != "" and run.buy_part(p, pick):
			ev["parts"].append(pick)
	if fit_ship.has("level") and int(run.levels.hold) < 1 and run.gold - 500 > keep + 300: # (--ship_slot=0 --fit=level: the rules before, one hold level)
		run.gold -= 500
		run.levels.hold = 1
	if fit_ship.has("levels"): # (--ship_slot=0 --fit=levels: as the bot really bought them before 2026-12-26, all four, of which only the first adds a card)
		var c4 := run.upgrade_cost("hold")
		if c4 > 0 and run.gold - c4 > keep + 300:
			run.upgrade("hold")
	for id in run.ship_offers(p): # (the levels it bought before 2026-12-26 are parts now)
		if fit_ship.has(id) and run.gold - run.part_price(id) > keep + 300 and run.buy_part(p, id):
			_event(ev, got, "upgrade", run.day)
			ev["parts"].append(id)


func _event(ev: Dictionary, got: Dictionary, k: String, day: float) -> void:
	if got.has(k):
		return
	got[k] = true
	ev[k].append(int(day))


# ---------------------------------------------------------------- where next

## Where next: each port in reach by what the hand would fetch there (sets, its want), what its table held when last
## seen (or an average table if never), less the spice to get there, per day of the trip.
func _next(st: String, run: RunState, p: int, seen: Dictionary, rng: RandomNumberGenerator) -> int:
	if st != "clumsy" and run.first_port >= 0 and run.first_port != p: # (the game sets this course at the start)
		return run.first_port
	var cands := _near_ports(p).duplicate()
	if st == "captain" and not run.demands.is_empty(): # a demand it holds a set for: its ports on this layer too
		var l := 0
		for d: Dictionary in run.demands:
			if run.toward(d) < 1.0:
				continue
			for q in Data.markets():
				if q != p and not cands.has(q) and RunState.takes(int(d.faction), q):
					cands.append(q)
	if st == "captain": # holding a set for a demand: straight to the nearest port that takes it
		var go := -1
		for d: Dictionary in run.demands:
			if run.toward(d) < 1.0:
				continue
			for q in cands:
				if RunState.takes(int(d.faction), q) and (go < 0 or Data.planet_pos(p).distance_to(Data.planet_pos(q)) < Data.planet_pos(p).distance_to(Data.planet_pos(go))):
					go = q
		if go >= 0:
			return go
	if cands.is_empty():
		return p
	if st == "clumsy":
		return cands[rng.randi() % cands.size()]
	var paid := 0.0
	for i in run.hand.size():
		paid += float(run.hand_from[i][2])
	var best: int = cands[0]
	var best_v := -1e9
	for q in cands:
		var d := Data.planet_pos(p).distance_to(Data.planet_pos(q))
		var vals: Array = []
		for c in run.hand:
			vals.append(run.card_sell(q, c))
		var sale := float(Cards.partition(run.hand, vals, {}).gold)
		if st == "captain":
			var real: Array = run.tables[q] # (what it fetches there with the table as it was last seen: Cards.partition joins the table)
			var real_u: Dictionary = run.used[q]
			run.tables[q] = (seen.get(q, []) as Array).duplicate()
			run.used[q] = {}
			var qq := run.quote(q, [], range(run.hand.size()))
			run.tables[q] = real
			run.used[q] = real_u
			sale = float(qq.sale) + float(qq.prize)
			if int(qq.sway.f) == run.side:
				sale += float(qq.sway.amount) * SIDE_GOLD * side_bias
		var v := sale - paid
		if st == "captain":
			var tab := 0.0
			var cards: Array = seen.get(q, [])
			if cards.is_empty():
				tab = 40.0 * RunState.table_size(q)
			for c in cards:
				tab += maxf(0.0, _best_near(run, q, c) * (1.0 + float(HINT_GAIN[Cards.completes(run.hand, c)])) - run.card_price(q, c) * 1.15)
			v += tab * 0.5 * minf(1.0, float(run.space() + 2) / 4.0)
		v -= _fuel_for(run, d) * run.fuel_unit(q)
		v = v / (_days_for(run, d) + 0.5) + rng.randf() * 5.0
		if v > best_v:
			best_v = v
			best = q
	return best


func _near_ports(p: int) -> Array:
	if not _near.has(p):
		var l := 0
		var out: Array = []
		for q in (Data.ports() if use_stations else Data.markets()):
			if q != p and Data.planet_pos(p).distance_to(Data.planet_pos(q)) < REACH:
				out.append(q)
		_near[p] = out
	return _near[p]


## The most card c sells for alone at a port near p.
func _best_near(run: RunState, p: int, c: int) -> int:
	var best := 0
	for q in _near_ports(p):
		best = maxi(best, run.card_sell(q, c))
	return best
