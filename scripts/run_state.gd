class_name RunState
extends RefCounted
## One run: money, the hold (a hand of cards, Cards), hull, upgrades, days, and every port's market: its prices per
## good (each card's price is its good's price scaled by the card's worth) and its table of cards.

const DAYS := 150
const START_GOLD := 650
const SIDE_GOLD := [0, 0, 0, 0] # (retired: the start planets carry it now, START_ADJ; was [200, 0, 100, 100])
## Gold added at each start planet, evening day-20 worth over the twelve (tools/card_sim.gd --start=all, captains in
## the four basic ships, 32 runs a start; the old side gold folded in). The four seats (HOMES), the only starts since
## 2026-12-26, tuned again with a bot that buys only what does something (--start=seats, 100 runs each).
const START_ADJ := {"Zahra": 300, "Ochre": -100, "Mirage": 100, "Nefta": 250, "Glacis": -50, "Cinder": 350,
	"Siwa": 700, "Shroud": 200, "Vesper": 550, "Corvel": 0, "Lumen": -700, "Dakhla": -50}
const STEP := 1.025 # each card bought raises its good's price there by this much; each sold lowers it
const CARD_STEP := 1.06 # a card is a lot of crates, so each one bought or sold moves its good's price there this much
const MOOD_STEP := 0.035 # a good's galaxy-wide drift: up to this share a day ...
const MOOD_PULL := 0.03 # ... pulled back toward 1 by this share a day (so it wanders, typically 8% off and at times 20%, over weeks)
# cards (Claude's picks, tuned with tools/card_sim.gd)
const BUY_K := 1.05 # a card costs its sale value at that port x this (the goods market had no spread)
const POOL_K := 2.2 # cards in the galaxy per card laid out on the ports' tables
const RESTOCK_DAYS := 3 # a port lays out a fresh table this often
static var SELL_WITH_TABLE := true # sold cards make sets with the table's (quote); false: your cards alone (card_sim --solo)
const DRIFT := 0.2 # (was 0.35 before the traders carried cards about) chance a day that a port passes a hidden card to another port that deals in its good
const OWN_SUIT := 1.0 # where a card is dealt: ports of its own suit (its faction) ...
const OTHER_SUIT := 0.12 # ... and now and then another's
const NOBODY_SUIT := 0.3 # ... and at nobody's ports (throne, Sol, unclaimed) any suit alike: the places to match pairs
const HOLD_STEP := 1 # cards per hold upgrade
const FUEL_BASE := 60.0 # a tank unit at the common spice's base price (was 140, priced for 20-crate holds; cut for
# hands of cards so a small early hand still pays its trip)
const LEAN_POW := 0.5 # cards feel a port's cheap or dear lean to this power (cheap 0.55 -> 0.74, dear 1.75 -> 1.32), so the
# best neighbour route is about 3x with sets, not 5.5x
## The hold in cards per hull (the coordinator's "about 8 for the Drifter up to 16 to 20 for the Barge").
## Cards a hull holds (the user, 2026-12-23: "Definitely cut it to 12 or ever lower"; the coordinator: 7 on the Drifter,
## about 10 on the biggest with every upgrade, 12 the hard ceiling). Bigger hulls pay back in part slots, tank,
## speed, hull and fighters instead. A var so tools/card_sim.gd can try other tables.
static var HOLD_CARDS := {"Drifter": 7, "Veil": 6, "Lancer": 7, "Mantle": 8, "Regent": 10, "Barge": 11, "Wheel": 9,
	"Ossuren": 8, "Rusk": 7, "Solenne": 7, "Vael": 7, "Rhime": 7, "Lirr": 6, "Karst": 7, "Sable": 7, "Astrel": 6, "Nacre": 7, "Verdane": 7, "Aurelline": 8} # (basic 6-8, big 10-11: Data.STARTER_HULLS, BIG_HULLS)
const HOLD_LEVELS := 1 # hold upgrades on offer (each +HOLD_STEP)
const HAND_MAX := 12 # never more cards than this, upgrades, parts and traits included
const SPICE_HOME_K := 6.0 # a spice world deals face cards of its holder's suit this much more often
static var SPICE_OTHER_K := 0.3 # the other three spices at a spice world
const SPICE_ELSE_K := 0.4 # a spice anywhere but a spice world
const OCHRE_ELSE_K := 1.0 # ... but Ochre, the common fuel, as often as any good there
static var TABLE_MAX := 6 # the most cards a table lays out (the user's 6; tools/card_sim.gd --table= tries others)
static var days_total := DAYS # the run's length (a var so tools can try 110)

var gold := START_GOLD
var day := 1.0
var hull: float: # (retired 2026-12-23: the shield is all; kept as its other name so old callers hit the shield)
	get:
		return shield
	set(v):
		shield = v
var hand: Array[int] = [] # the hold: card ids (Cards)
var hand_from: Array = [] # per hand card: [port bought at (-1 none), day, gold paid]
var earned := 0 # gold gained from deals this run (sales less buys, when a deal comes out ahead): the Barge's unlock
var start_planet := -1 # where the run began (the user's pick), -1: the side's seat
var start_hull := 0 # the hull it began in
var cargo: Array[int] = [] # per good: cards of it in the hand (kept in step by _sync, for readers by good)
var paid: Array[int] = [] # per good: total paid for those cards
var kind := 0 # which hull (Data.HULLS)
var levels := {"hold": 0, "hull": 0, "engine": 0, "guns": 0, "tank": 0, "shield": 0}
var fuel := 0.0 # the tank, filled only by consuming a spice card (consume_spice); starts full
var fuel_mix := {} # Data good -> share of what is in the tank now (the gauge shows the mix); the start is Ochre
var spice_used := 0 # spice cards consumed this run
var factors: Array = [] # per planet, per good: supply and demand drift round 1.0
var visited: Array[bool] = []
# per good, the galaxy-wide demand: a slow drift shared by every port, so goods trend up and down across the galaxy
# (each port's own factor alone averages out flat over sixty ports). Claude's pick, 2026-12-22, for the market panel
var mood: Array[float] = []
var history: MarketHistory # every port's price a day, for the market panel (made in _init with a real past)
var tables: Array = [] # per planet: card ids laid out
var used: Array = [] # per port: card id -> how many of its table cards of that id have joined a set you sold (table_used)
var stocks: Array = [] # per planet: card ids in the back room
var table_day: Array[float] = []
var sated_until: Array[float] = [] # per planet: its want pays again from this day
var wing := 0 # fighters aboard or out (not lost); a lost one is replaced at a port (restock)
var parts: Array[String] = [] # fitted ship parts (Cards.PARTS ids), at most part_slots()
var grown := {} # growing part id -> what it adds now (Cards.GROW); gone when the part is sold
var port_rules := {} # port -> a Cards.RULES id, fixed for the run (_set_rules)
var _rule_day := {} # port with the "one" rule -> the table_day its card was sold on (none again till a fresh table)
var last_deal := {} # what the last approve did: {"burnt": [hand indices as quoted], "lost": gold, "treated": hand index now or -1}
var demands: Array = [] # open great-house demands: {faction (-1 the throne), port, need, by, prize}
var met: Array = [] # demands met: {faction, day, prize}
var posted := 0 # demands posted this run
var _next_demand := 2.0
var first_port := -1 # where the first hand's match waits (_start_hand); the game sets the first course there
var traders: LaneTraders # the galaxy's traders, real hands of cards (LaneTraders)
const FIRST_HOLD_DAYS := 15.0 # ... held there this long at most
var rng := RandomNumberGenerator.new()
var _whole := 1


## seed_ 0: random. start_ a planet from Data.starts (its system's faction is the side; -1: side_'s seat, the old
## start). hull_ a Data.HULLS index (-1: the Drifter); a big one only when unlocked (RunState.unlocked, the screen's
## check, not enforced here so tools can try it).
func _init(seed_ := 0, side_ := 0, start_ := -1, hull_ := -1) -> void:
	if start_ >= 0 and Data.start_side(start_) >= 0:
		side_ = Data.start_side(start_)
	side = side_
	start_planet = start_
	if hull_ >= 0:
		kind = hull_
	start_hull = kind
	gold = START_GOLD + int(SIDE_GOLD[side]) # (evens the four starts: day-20 medians, tools/card_sim.gd)
	if seed_ == 0:
		rng.randomize()
	else:
		rng.seed = seed_
	wing = Data.hull_bay(kind)
	fuel = fuel_max()
	fuel_mix = {Data.SPICE: 1.0}
	for g in Data.GOODS.size():
		cargo.append(0)
		paid.append(0)
	for p in Data.PLANETS.size() + Data.stations().size(): # (planets, then the stations' ports: Data.station)
		var f: Array[float] = []
		for g in Data.GOODS.size():
			f.append(rng.randf_range(0.85, 1.15))
		factors.append(f)
		visited.append(false)
		tables.append([])
		used.append({})
		stocks.append([])
		table_day.append(-99.0)
		sated_until.append(0.0)
	for g in Data.GOODS.size():
		mood.append(1.0)
	# a real past for the market graphs: the same daily tick run PAST days before day 1, each day recorded
	history = MarketHistory.new()
	_init_territory()
	for k in MarketHistory.PAST:
		_tick_markets()
	_deal()
	home = start_ if start_ >= 0 else home_port(side)
	_set_rules()
	gold = maxi(100, gold + int(START_ADJ.get(Data.planet_name(home), 0)))
	_init_rep()
	_start_hand(home)
	if Data.BIG_HULLS.has(String(Data.HULLS[kind].name)):
		gold = maxi(0, gold - BIG_START_GOLD)
	traders = LaneTraders.new(self, seed_ if seed_ != 0 else rng.randi())


func capacity() -> int:
	return hull_capacity(kind)


## Hold size in cards hull h would have with the upgrades you own.
func hull_capacity(h: int) -> int:
	var n := int(HOLD_CARDS.get(String(Data.HULLS[h]["name"]), 7)) + HOLD_STEP * mini(int(levels["hold"]), HOLD_LEVELS) + int(ship_bonus("hold"))
	if my_trait() == "berth":
		n += 1
	return mini(n, HAND_MAX)


func cargo_count() -> int:
	return hand.size()


func space() -> int:
	return capacity() - hand.size()


## Retired with the hull (the shield is all): its old name for the shield's size.
func max_hull() -> float:
	return shield_max()


func max_speed() -> float:
	return Data.hull_stat(kind, "speed") + 9.0 * int(levels["engine"]) + ship_bonus("engine")


func gun_damage() -> float:
	return Data.hull_stat(kind, "guns") + 6.0 * int(levels["guns"]) + ship_bonus("guns")


func fire_interval() -> float:
	return maxf(0.13, 0.32 - 0.04 * int(levels["guns"]) - ship_bonus("rate"))


## A good's price at port p (its lean there, drift and mood): the market panel's graphs, and every card of the good
## is priced from it.
func price(p: int, g: int) -> int:
	return maxi(1, roundi(lean(p)[g] * float(factors[p][g]) * mood[g]))


## Every good's fixed part of its price at port p: its base times the port's lean. Never changes, so worked out once
## (a run's start prices every good at every port 120 times, for the market's past).
static var _lean := {}


static func lean(p: int) -> PackedFloat64Array:
	if not _lean.has(p):
		var out := PackedFloat64Array()
		for g in Data.GOODS.size():
			out.append(_lean_of(p, g))
		_lean[p] = out
	return _lean[p]


static func _lean_of(p: int, g: int) -> float:
	var d: Dictionary = Data.PLANETS[p] if not Data.is_station(p) else STATION_ROW # (a station leans nowhere)
	var m := 1.0
	if Data.is_spice(g): # each grade cheap only on its own spice world, dearer the further from it (Data.spice_markup)
		m = Data.spice_markup(p, g)
	elif (d["cheap"] as Array).has(g):
		m = 0.55
	elif (d["dear"] as Array).has(g):
		m = 1.75
	return Data.good_base(g) * m


func avg_paid(g: int) -> int:
	if cargo[g] <= 0:
		return 0
	return roundi(float(paid[g]) / cargo[g])


# ---------------------------------------------------------------- cards

## What port p pays for card c sold alone (sets multiply it, Cards.meld).
func card_sell(p: int, c: int) -> int:
	if Cards.is_joker(c):
		return 0
	var g := Cards.good(c)
	var b := float(Data.good_base(g))
	return maxi(1, roundi(b * pow(float(price(p, g)) / b, LEAN_POW) * Cards.LOT * float(Cards.TREAT_PAY[Cards.treat(c)])))



## What hand card i fetches at port p before sets: card_sell, and for Ossuren (its "haul" trait) more the farther it
## was carried from where it was bought: +HAUL_PER per 1,000 between the two systems, up to HAUL_MAX.
func sell_value(p: int, i: int) -> int:
	return roundi(card_sell(p, hand[i]) * haul_k(p, i))


func haul_k(p: int, i: int) -> float:
	if my_trait() != "haul" or i < 0 or i >= hand_from.size() or int(hand_from[i][0]) < 0:
		return 1.0
	var d := Data.planet_pos(p).distance_to(Data.planet_pos(int(hand_from[i][0])))
	return 1.0 + minf(HAUL_MAX, HAUL_PER * d / 1000.0)

## What card c costs off port p's table.
func card_price(p: int, c: int) -> int:
	return maxi(1, roundi(card_sell(p, Cards.plain(c)) * float(Cards.TREAT_COST[Cards.treat(c)]) * BUY_K * (STATION_BUY_K if Data.is_station(p) else 1.0) * (Cards.HAGGLE_K if parts.has("haggler") else 1.0) * rep_price(p)))


## The cards laid out at port p now.
func table(p: int) -> Array:
	return tables[p]


## The port's want, or {} while it is sated (Cards.want).
func want_now(p: int) -> Dictionary:
	return Cards.want(p) if want_ready(p) else {}


func want_ready(p: int) -> bool:
	return day >= sated_until[p]


## Per card on port p's table: the kind of set it would make with the hand ("" none): the gentle mark.
func hints(p: int) -> Array:
	var out: Array = []
	for c in tables[p]:
		out.append(Cards.completes(hand, c))
	return out


## Can hand card i be sold at port p? Not where it was bought, until that port restocks (no buying a set off one
## table and selling it straight back).
func can_sell_here(p: int, i: int) -> bool:
	var f: Array = hand_from[i]
	return not (int(f[0]) == p and day - float(f[1]) < RESTOCK_DAYS)


## Per card on port p's table: has it joined a set you sold since the table was laid? A used card stays on the table
## (it can still be bought) but joins no more sets until the port restocks, so selling one Water after another onto
## the same pair pays the set once. Which of two alike cards counts as used is the first on the table.
func table_used(p: int) -> Array[bool]:
	var out: Array[bool] = []
	var left: Dictionary = (used[p] as Dictionary).duplicate()
	for c: int in tables[p]:
		var u := int(left.get(c, 0)) > 0
		if u:
			left[c] = int(left[c]) - 1
		out.append(u)
	return out


## The table cards a deal's sales may join: indices into port p's table, less those used and those being bought.
func _free_table(p: int, take: Array) -> Array:
	var u := table_used(p)
	var out: Array = []
	for i in tables[p].size():
		if not u[i] and not take.has(i):
			out.append(i)
	return out


## Which table cards (indices into port p's table) hand card i would join if sold, alone or with the cards already
## in give, grouped as quote groups them: [] for none. For the trade desk's glow before anything is moved.
func sell_joins(p: int, i: int, give := [], take := []) -> Array:
	var g: Array = give.duplicate()
	if not g.has(i):
		g.append(i)
	for m: Dictionary in quote(p, take, g).melds:
		if (m.cards as Array).has(i):
			return m.get("table", [])
	return []


## A deal at port p: take = indices into its table, give = indices into the hand. Returns {net (+ you get), sale,
## cost, melds: [{cards (hand indices), table (indices into port p's table of the cards that joined it), kind, base,
## mult, gold, wanted, steps}], wanted (the want used), gold and space after, ok, why ("" / "gold" / "space" /
## "here" / "empty")}. Sold cards make sets with the free cards on the table (Cards.partition's tcs); gold is paid
## for your cards only.
func quote(p: int, take: Array, give: Array) -> Dictionary:
	var cs: Array = []
	var vals: Array = []
	var why := ""
	for i in give:
		cs.append(hand[i])
		vals.append(sell_value(p, i))
		if not can_sell_here(p, i):
			why = "here"
	var rule := rule_at(p)
	var free := _free_table(p, take) if SELL_WITH_TABLE and not give.is_empty() and rule != "own" and rule != "one" else []
	var tcs: Array = []
	var tvals: Array = []
	for j: int in free:
		tcs.append(tables[p][j])
		tvals.append(card_sell(p, tables[p][j]))
	var md := mods()
	md.given = give.size()
	md.rule = rule
	if md.has("kept_line"): # (the cold vault: what you keep, known only here)
		for e: Array in md.line:
			if e[1] == "hoard":
				e[2] = Cards.HOARD_ADD * (hand.size() - give.size())
	var part := Cards.partition(cs, vals, want_now(p), md, tcs, tvals)
	if rule == "one" and (give.size() > 1 or (give.size() == 1 and not rule_ready(p))):
		why = "one"
		if not rule_ready(p):
			part = {"gold": 0, "melds": []}
	var wanted := false
	for m: Dictionary in part.melds:
		var idx: Array = []
		for k in m.cards:
			idx.append(give[k])
		m.cards = idx
		var tix: Array = []
		for k in m.get("table", []):
			tix.append(free[k])
		m.table = tix
		wanted = wanted or bool(m.wanted)
	var risk := 0 # (what the volatile cards going would not pay if every one burned)
	for m: Dictionary in part.melds:
		for k in m.cards.size():
			if Cards.treat(hand[m.cards[k]]) == Cards.VOLT:
				risk += _share_of(m, k)
	var cost := 0
	for i in take:
		cost += card_price(p, tables[p][i])
	var sale := int(part.gold)
	var dem := _demand_met(p, part.melds)
	var sw := _sway_of(p, part.melds)
	var prize := int(demands[dem].prize) if dem >= 0 else 0
	var gold_after := gold + sale + prize - cost
	var space_after := space() + give.size() - take.size()
	if why == "":
		if Data.planet_faction(p) >= 0 and float(wanted_by[Data.planet_faction(p)]) >= 1.0:
			why = "wanted" # (its tables are shut to you until the wanted level falls or is paid off: pay_fine)
		elif take.is_empty() and give.is_empty():
			why = "empty"
		elif space_after < 0:
			why = "space"
		elif gold_after < 0 or (risk > 0 and not take.is_empty() and gold_after - risk < 0):
			why = "gold" # (nothing bought with money a volatile card may not bring)
	return {"risk": risk, "rule": rule, "net": sale + prize - cost, "sale": sale, "cost": cost, "melds": part.melds, "wanted": wanted,
		"demand": dem, "prize": prize, "sway": sw,
		"gold": gold_after, "space": space_after, "ok": why == "", "why": why}


## What the k-th of set m's own cards brings of its gold.
static func _share_of(m: Dictionary, k: int) -> int:
	return roundi(float(m.gold) * float(m.vals[k]) / maxf(1.0, float(m.base)))


## Does a whole deal (quote) or nothing. A volatile card going may burn (Cards.BURN_CHANCE): it pays nothing and is
## destroyed, its set stands for the others. last_deal says what burned and which card a met order treated. Sold cards go to the port's back room, bought ones into the hand.
func approve(p: int, take: Array, give: Array) -> bool:
	var q := quote(p, take, give)
	if not q.ok:
		return false
	if p == first_port:
		first_port = -1
	var burnt: Array = []
	var lost := 0
	for m: Dictionary in q.melds:
		for k in m.cards.size():
			if Cards.treat(hand[m.cards[k]]) == Cards.VOLT and _treat_rng.randf() < Cards.BURN_CHANCE:
				burnt.append(int(m.cards[k]))
				lost += _share_of(m, k)
	last_deal = {"burnt": burnt, "lost": lost, "treated": -1}
	if int(q.gold) - lost > gold:
		earned += int(q.gold) - lost - gold
	gold = int(q.gold) - lost
	if q.rule == "one" and not give.is_empty():
		_rule_day[p] = table_day[p]
	_grow_sold(q.melds)
	if q.wanted:
		sated_until[p] = day + Cards.SATED_DAYS
	_sway(p, q)
	for m: Dictionary in q.melds: # (the table cards that joined a set are used until the port restocks)
		for j: int in m.get("table", []):
			var c: int = tables[p][j]
			used[p][c] = int(used[p].get(c, 0)) + 1
	if int(q.demand) >= 0:
		var d: Dictionary = demands[int(q.demand)]
		_order_met(p, int(d.faction))
		met.append({"faction": d.faction, "day": day, "prize": d.prize})
		demands.remove_at(int(q.demand))
		_next_demand = minf(_next_demand, day + DEMAND_GAP_MET)
	var gs := give.duplicate()
	gs.sort()
	gs.reverse()
	for i: int in gs:
		var c := hand[i]
		if not Cards.is_joker(c):
			factors[p][Cards.good(c)] = float(factors[p][Cards.good(c)]) / CARD_STEP
		if burnt.has(i):
			destroyed += 1
		else:
			stocks[p].append(c)
		hand.remove_at(i)
		hand_from.remove_at(i)
	var ts := take.duplicate()
	ts.sort()
	ts.reverse()
	for i: int in ts:
		var c: int = tables[p][i]
		var pr := card_price(p, c)
		tables[p].remove_at(i)
		hand.append(c)
		hand_from.append([p, day, pr])
		if not Cards.is_joker(c):
			factors[p][Cards.good(c)] = float(factors[p][Cards.good(c)]) * CARD_STEP
	if int(q.demand) >= 0:
		last_deal.treated = _treat_best(int(met[-1].faction), p)
	_sync()
	return true


# ---------------------------------------------------------------- treated cards, port rules, growing parts
# The user, 2026-12-26: "We need go add more interactive variety to the card game aspect like balatro", then of the
# options "Lets do A B and E" (special parts, treated cards, planets with rules). The rules and numbers are Claude's,
# tuned with tools/card_sim.gd. Each has a switch so the simulator can measure the game without it.
static var TREATS_ON := true
static var RULES_ON := true
static var NEW_PARTS_ON := true
static var TREAT_PORT := 0.03 # share of the cards dealt to planets' back rooms that carry a treatment ...
static var TREAT_STATION := 0.15 # ... and to stations' (a crossroads: the place to look for them)
const TREAT_ODDS := [Cards.GILD, Cards.GILD, Cards.WILD, Cards.WILD, Cards.VOLT]
var _treat_rng := RandomNumberGenerator.new() # (its own draws, so the rest of a seed's galaxy is as it was)


## A met order also treats the dearest plain card left in your hand: gilded by the throne, Ossuren and Nacre, made
## wild by Vael and Karst. Returns its hand index, -1 none.
func _treat_best(f: int, p: int) -> int:
	if not TREATS_ON:
		return -1
	var best := -1
	for i in hand.size():
		if not Cards.is_joker(hand[i]) and Cards.treat(hand[i]) == 0 and (best < 0 or card_sell(p, hand[i]) > card_sell(p, hand[best])):
			best = i
	if best >= 0:
		hand[best] = Cards.treated(hand[best], Cards.WILD if f == 1 or f == 2 else Cards.GILD)
	return best


## Which ports have a rule this run: one of the two ports in each unclaimed system, which rule by the seed, the kinds
## spread evenly. So never a start, a seat, the Emperor's or a port near where a run begins, and the plain port of the
## same system is always the next stop.
func _set_rules() -> void:
	port_rules.clear()
	if not RULES_ON:
		return
	var r := RandomNumberGenerator.new()
	r.seed = hash([rng.seed, "rules"])
	var by := {}
	for p in Data.markets():
		var s := Data.planet_system(p)
		if Data.start_faction(s) < 0 and not Data.imperial_system(s):
			if not by.has(s):
				by[s] = []
			by[s].append(p)
	var kinds: Array = []
	for s in by:
		if (by[s] as Array).size() < 2:
			continue
		if kinds.is_empty():
			kinds = Cards.RULES.keys()
		port_rules[by[s][r.randi() % by[s].size()]] = kinds.pop_at(r.randi() % kinds.size())


## Port p's rule (a Cards.RULES id), "" none.
func rule_at(p: int) -> String:
	return String(port_rules.get(p, ""))


## Can the "one" rule's card still be sold here (once a table)? True at every other port.
func rule_ready(p: int) -> bool:
	return rule_at(p) != "one" or not _rule_day.has(p) or float(_rule_day[p]) != table_day[p]


func _grow(id: String) -> void:
	if parts.has(id):
		grown[id] = minf(float(grown.get(id, 0.0)) + float(Cards.GROW[id][0]), float(Cards.GROW[id][1]))


## The growing parts after a sale: the ledger a step for each run, the streak a step for a sale all in sets, back to
## nothing when a single card went.
func _grow_sold(melds: Array) -> void:
	var singles := false
	for m: Dictionary in melds:
		if String(m.kind) == "single":
			singles = true
		elif String(m.kind).begins_with("run"):
			_grow("ledger")
	if singles:
		grown.erase("streak")
	elif not melds.is_empty():
		_grow("streak")


## Moves the fitted part in slot `from` to slot `to` (the others close up): slots count left to right (Cards.meld, the relay).
func move_part(from: int, to: int) -> void:
	if from < 0 or from >= parts.size() or from == to:
		return
	var id: String = parts.pop_at(from)
	parts.insert(clampi(to, 0, parts.size()), id)


## Consumes a spice card from the hand into the tank (the user, 2026-12-23: "The fuel gauge should be a little bubble
## filled with your spice melange fluid, and you should have to consume spice cards to fill it up"): the only way the tank
## fills. In flight or at a port; the card is gone for good (counted in `destroyed`). Rarer spice fills more
## (`SPICE_FILL`, shares of the tank, x1.5 with the feeder part); overfill is lost, and it is refused while the tank
## is within `SPICE_REFUSE` of full. Returns the tank units added (0: not a spice card, or refused).
func consume_spice(i: int) -> float:
	if i < 0 or i >= hand.size() or Cards.is_joker(hand[i]):
		return 0.0
	var g := Cards.good(hand[i])
	if not SPICE_FILL.has(g) or fuel_gap() < fuel_max() * SPICE_REFUSE:
		return 0.0
	var f := float(SPICE_FILL[g]) * fuel_max() * (Cards.FEEDER_K if parts.has("feeder") else 1.0)
	var add := minf(f, fuel_gap())
	var was := fuel
	fuel += add
	for k in fuel_mix.keys():
		fuel_mix[k] = float(fuel_mix[k]) * was / fuel
	fuel_mix[g] = float(fuel_mix.get(g, 0.0)) + add / fuel
	for k in fuel_mix.keys():
		if float(fuel_mix[k]) < 0.005:
			fuel_mix.erase(k)
	hand.remove_at(i)
	hand_from.remove_at(i)
	destroyed += 1
	spice_used += 1
	_grow("furnace")
	_sync()
	return add


## What consuming hand card i would add to the tank now (0: refused), for the screens.
func spice_fill(i: int) -> float:
	if i < 0 or i >= hand.size() or Cards.is_joker(hand[i]) or not SPICE_FILL.has(Cards.good(hand[i])) or fuel_gap() < fuel_max() * SPICE_REFUSE:
		return 0.0
	return minf(float(SPICE_FILL[Cards.good(hand[i])]) * fuel_max() * (Cards.FEEDER_K if parts.has("feeder") else 1.0), fuel_gap())


## Old name (the earlier burn button).
func burn_card(i: int) -> float:
	return consume_spice(i)


# ---------------------------------------------------------------- ship parts (Cards.PARTS)

## Part slots by hull (Claude's picks).
const PART_SLOTS := {"Drifter": 3, "Veil": 3, "Lancer": 2, "Mantle": 2, "Regent": 5, "Barge": 5, "Wheel": 4,
	"Ossuren": 2, "Rusk": 2, "Solenne": 3, "Vael": 2, "Rhime": 2, "Lirr": 3, "Karst": 2, "Sable": 2, "Astrel": 4, "Nacre": 4, "Verdane": 2, "Aurelline": 3}
static var SHIP_SLOT := 1 # every hull's slots plus this, since ship parts share them (card_sim --ship_slot=)
const OFFER_DAYS := 12 # a port's parts on offer change this often
const PART_BACK := 0.5 # a part sells back for this share of its price


func part_slots() -> int:
	return int(PART_SLOTS.get(String(Data.HULLS[kind]["name"]), 2)) + SHIP_SLOT


## What the fitted ship parts add to a stat ("shield", "regen", "guns", "rate", "engine", "hold", "tank").
func ship_bonus(stat: String) -> float:
	var v := 0.0
	for id in parts:
		var s: Dictionary = Cards.PARTS[id].get("ship", {})
		v += float(s.get(stat, 0.0))
	return v


## The ship parts port p offers now, on top of its trading parts (offers): sold at every planet with a market, whatever
## your standing, as the levels were. The first is always a shield or guns (fights depend on them), the second an engine, a
## hold or a tank; at developed ports a share (HEAVY_AT) of the shields, guns and engines are the heavy ones, and a port
## of development 3 sells only the first (its tray has three trading parts).
const HEAVY_AT := [0.0, 0.0, 0.35, 0.65] # by development
func ship_offers(p: int) -> Array[String]:
	var out: Array[String] = []
	if Data.is_station(p) or not Data.is_market(p):
		return out
	var dev := Data.port_dev(p)
	var r := RandomNumberGenerator.new()
	r.seed = hash([rng.seed, p, int(day) / OFFER_DAYS, "ship"])
	var a := String(["s_shield", "s_guns"][r.randi() % 2])
	var first := p == home and day < OFFER_DAYS
	if first:
		a = "s_shield" # (a run always starts beside a shield it can afford)
	var b := String(["s_engine", "s_hold", "s_tank"][r.randi() % 3])
	for id: String in ([a, b] if dev < 3 else [a]):
		if Cards.PARTS.has(id + "2") and r.randf() < float(HEAVY_AT[dev]) and not first:
			id += "2"
		out.append(id)
	return out


## Every part port p sells now: its trading parts, then its ship parts.
func all_offers(p: int) -> Array[String]:
	return offers(p) + ship_offers(p)


## Whether a fitted part can be sold back now: not a hold your cards need.
func can_sell_part(id: String) -> bool:
	var s: Dictionary = Cards.PARTS[id].get("ship", {}) if parts.has(id) else {}
	return parts.has(id) and (not s.has("hold") or hand.size() <= capacity() - int(s.hold))


## After a part came or went: a new shield comes charged, and nothing is over its new most.
func _ship_fitted(id: String, on: bool) -> void:
	var s: Dictionary = Cards.PARTS[id].get("ship", {})
	if on and s.has("shield"):
		shield += float(s.shield) * (SHIELD_BUILD_K if my_trait() == "build" else 1.0)
	if not s.is_empty():
		shield = minf(shield, shield_max())
		fuel = minf(fuel, fuel_max())


## The parts port p offers now: as many as its development (0-3), from the tiers it reaches (tier <= dev, at least
## 1), charters only in their faction's space, changing every OFFER_DAYS. The same for a seed, port and period.
func offers(p: int) -> Array[String]:
	var out: Array[String] = []
	if Data.is_station(p):
		return out # (a station trades only)
	var dev := Data.port_dev(p)
	if dev <= 0 or not rep_open(Data.planet_faction(p), "parts"):
		return out
	var pool: Array[String] = []
	for id: String in Cards.PARTS:
		var row: Dictionary = Cards.PARTS[id]
		if int(row.tier) > maxi(dev, 1):
			continue
		if row.has("faction") and Data.planet_faction(p) != int(row.faction):
			continue
		if row.has("new") and not NEW_PARTS_ON:
			continue
		if row.has("ship"):
			continue # (ship_offers)
		pool.append(id)
	var r := RandomNumberGenerator.new()
	r.seed = hash([rng.seed, p, int(day) / OFFER_DAYS])
	for k in mini(dev, pool.size()):
		out.append(pool.pop_at(r.randi() % pool.size()))
	return out


func can_buy_part(p: int, id: String) -> bool:
	if not all_offers(p).has(id) or parts.has(id) or gold < swap_price(id):
		return false
	return parts.size() < part_slots() if rival_part(id) == "" else bool(Cards.PARTS[id].get("heavy", false)) # (the heavy one takes the light one's slot; never the other way)


## The fitted part that holds the same place on the ship as part id ("" none): one shield, one guns and one engine at a time
## (Claude's call, 2026-12-26: all four shield and gun parts together ended every fight in seconds).
const ONE_EACH := ["shield", "guns", "engine"]
func rival_part(id: String) -> String:
	var at := String(Cards.PARTS[id].get("at", ""))
	if ONE_EACH.has(at):
		for q in parts:
			if q != id and String(Cards.PARTS[q].get("at", "")) == at:
				return q
	return ""


## What part id costs you now: its price, less what the part it replaces sells back for.
func swap_price(id: String) -> int:
	var old := rival_part(id)
	return part_price(id) - (roundi(int(Cards.PARTS[old].price) * PART_BACK) if old != "" else 0)


func buy_part(p: int, id: String) -> bool:
	if not can_buy_part(p, id):
		return false
	gold -= swap_price(id)
	var old := rival_part(id)
	if old != "":
		parts[parts.find(old)] = id # (in the same slot)
		_ship_fitted(old, false)
	else:
		fit_part(id)
	_ship_fitted(id, true)
	return true


## Fits a part in the next slot; one that adds goes left of those that multiply, so a new part is never placed badly (you
## can move it: move_part).
func fit_part(id: String) -> void:
	var at := parts.size()
	if Cards.ADDS.has(id):
		for k in parts.size():
			if Cards.COPIED.has(parts[k]) and not Cards.ADDS.has(parts[k]):
				at = k
				break
		while at > 0 and at < parts.size() and parts[at - 1] == "relay":
			at -= 1 # (never between a relay and the part it copies)
	parts.insert(at, id)


## Sells a fitted part back (any port) for PART_BACK of its price. Returns the gold.
func sell_part(id: String) -> int:
	if not can_sell_part(id):
		return 0
	parts.erase(id)
	grown.erase(id)
	_ship_fitted(id, false)
	var back := roundi(int(Cards.PARTS[id].price) * PART_BACK)
	gold += back
	return back


## The fitted parts as Cards.meld reads them: flags by id for those that change what makes a set or what is paid, and
## line, the parts with a step in the sum in slot order: [the part shown, what it does, its amount]. A relay stands in
## the line as the part to its right.
func mods() -> Dictionary:
	var m := {}
	var charters: Array = []
	var line: Array = []
	for k in parts.size():
		var id := parts[k]
		var as_ := relayed(k)
		match id:
			"fence":
				m.fence = Cards.FENCE_K
			"broker":
				m.broker = Cards.BROKER_ADD
			"berths":
				m.berths = Cards.BERTH_ADD * space()
			"patron":
				m.patron = Cards.PATRON_K
			"wheel", "collector", "mirror", "mill", "reliquary", "gap", "ballast", "shill":
				m[id] = true
			_:
				if id.begins_with("charter_"):
					charters.append(int(id.substr(8)))
		if as_ != "":
			line.append([id, as_, part_amount(as_)])
			if as_ == "hoard":
				m.kept_line = true
	if not charters.is_empty():
		m.charters = charters
	m.line = line
	if my_trait() == "patron" and not m.has("patron"):
		m.patron = NACRE_WANT_K
	return m


## What the part in slot k does in the sum: itself, for a relay the part to its right (through other relays); "" for a
## part with no step of its own (or a relay beside one, or beside nothing).
func relayed(k: int) -> String:
	while k < parts.size() and parts[k] == "relay":
		k += 1
	return parts[k] if k < parts.size() and Cards.COPIED.has(parts[k]) else ""


## A part's amount now: what it adds, or multiplies by.
func part_amount(id: String) -> float:
	match id:
		"fence":
			return Cards.FENCE_K
		"broker":
			return Cards.BROKER_ADD
		"berths":
			return Cards.BERTH_ADD * space()
		"reliquary":
			return 0.5
		"mill":
			return 1.5
		"trio":
			return Cards.TRIO_K
		"finisher":
			return Cards.FINISH_ADD
		"hoard":
			return Cards.HOARD_ADD * hand.size()
		"ledger", "streak", "furnace":
			return float(grown.get(id, 0.0))
	return 1.3 if id.begins_with("charter_") else 0.0


# ---------------------------------------------------------------- great-house demands
# The four factions and the throne post demands: a set of a kind sold at any port the poster holds before a day,
# for a prize that grows with the day: the goal a player flies toward (the coordinator, 2026-12-23: met "far more
# often"). So: plain kinds early (a need's "from" day), a new one usually built on what the hand already holds (a
# pair of a good in it, a flush of its strongest suit), taken at any port of the poster's systems (the throne: Sol, the Emperor's seat),
# a month to meet it. At most DEMANDS_OPEN at once. Numbers Claude's.
const DEMANDS_OPEN := 3
const DEMAND_DAYS := 30 # time to meet one
const DEMAND_GAP := 6.0 # days between new demands
const DEMAND_GAP_MET := 3.0 # a new one this soon after one is met
const DEMAND_FIT := 0.7 # chance a new demand is built on the hand
const NEEDS := {
	"pair_of": {"say": "A pair or more of %s", "prize": 700, "from": 0},
	"three": {"say": "Three of a kind", "prize": 1100, "from": 0},
	"flush": {"say": "A flush of %s cards", "prize": 1600, "from": 12},
	"run": {"say": "A run of 4", "prize": 1800, "from": 20},
	"spices": {"say": "A set of spices", "prize": 2500, "from": 35},
	"full_house": {"say": "A full house", "prize": 3000, "from": 45},
}


## Where faction f (-1 the throne) takes its demands: its seat's best-developed port.
static func seat_port(f: int) -> int:
	var name_ := String(Data.EMPEROR_ROW.seat) if f < 0 else String(Data.FACTIONS[f]["name"])
	var best := -1
	for p in Data.markets():
		if Data.system_name(Data.planet_system(p)) == name_ and (best < 0 or Data.port_dev(p) > Data.port_dev(best)):
			best = p
	return best


## Does port p take faction f's demands (-1 the throne)? Any port of a system it holds now (the throne: Sol, the Emperor's seat).
static func takes(f: int, p: int) -> bool:
	var s := Data.planet_system(p)
	if f < 0:
		return Data.system_name(s) == String(Data.EMPEROR_ROW.seat)
	return Data.system_faction(s) == f


## What demand d asks, in words ("Karst: A flush of Karst cards").
static func demand_text(d: Dictionary) -> String:
	var row: Dictionary = NEEDS[d.need]
	var s := String(row.say)
	if d.need == "pair_of":
		s = s % Cards.name_of(Cards.make(0, int(d.rank)))
	elif d.need == "flush":
		s = s % Cards.SUITS[int(d.faction)]
	return s


func _tick_demands() -> void:
	for i in range(demands.size() - 1, -1, -1):
		if day > float(demands[i].by):
			demands.remove_at(i)
	if demands.size() >= DEMANDS_OPEN or day < _next_demand:
		return
	_next_demand = day + DEMAND_GAP
	var who: Array = [-1, 0, 1, 2, 3]
	for d in demands:
		who.erase(int(d.faction))
	var needs: Array = []
	for k: String in NEEDS:
		if day >= float(NEEDS[k].from):
			needs.append(k)
	var need: String = needs[rng.randi() % needs.size()]
	var fit := rng.randf() < DEMAND_FIT
	var ranks: Array = []
	var suits := [0, 0, 0, 0]
	for c in hand:
		if not Cards.is_joker(c):
			ranks.append(Cards.rank(c))
			suits[Cards.suit(c)] += 1
	var f: int = who[rng.randi() % who.size()]
	if need == "flush":
		who.erase(-1) # the throne has no suit
		if who.is_empty():
			return
		f = who[rng.randi() % who.size()]
		if fit:
			for g in who:
				if suits[g] > suits[f]:
					f = g
	var port := seat_port(f)
	if port < 0:
		return
	_next_demand = day + DEMAND_GAP
	var d := {"faction": f, "port": port, "need": need, "by": day + DEMAND_DAYS, "rank": 0}
	if need == "pair_of":
		d.rank = ranks[rng.randi() % ranks.size()] if fit and not ranks.is_empty() else rng.randi_range(2, 10)
	d.prize = roundi(int(NEEDS[need].prize) * (1.0 + day / 50.0) / 50.0) * 50
	demands.append(d)
	posted += 1


## The open demand (anywhere) that a set of these cards and kind would meet, best prize first, or -1: for hints and bots.
func meets_open(kind: String, cs: Array) -> int:
	var best := -1
	for i in demands.size():
		if _meets(demands[i], kind, cs) and (best < 0 or int(demands[i].prize) > int(demands[best].prize)):
			best = i
	return best


## How far the hand is toward open demand d (0..1): the share of the set it already holds. For the chart and bots.
func toward(d: Dictionary, extra := -1) -> float:
	var cs: Array = hand.duplicate()
	if extra >= 0:
		cs.append(extra)
	var best := 0
	var need := 3
	match String(d.need):
		"pair_of":
			need = 2
			for c in cs:
				best += 1 if not Cards.is_joker(c) and Cards.rank(c) == int(d.rank) else 0
		"three", "full_house":
			var n := {}
			for c in cs:
				if not Cards.is_joker(c):
					n[Cards.rank(c)] = int(n.get(Cards.rank(c), 0)) + 1
			for r in n:
				best = maxi(best, int(n[r]))
			if String(d.need) == "full_house":
				need = 5
				var pairs := 0
				for r in n:
					pairs += mini(int(n[r]), 3) if int(n[r]) >= 2 else 0
				best = mini(pairs, 5)
		"flush":
			need = 4
			for c in cs:
				best += 1 if not Cards.is_joker(c) and Cards.is_suit(c, int(d.faction)) else 0
		"run":
			need = 4
			var have := {}
			for c in cs:
				if not Cards.is_joker(c):
					have[Cards.rank(c)] = true
			for lo in range(2, 12):
				var k := 0
				for r in range(lo, lo + 4):
					k += 1 if have.has(r) else 0
				best = maxi(best, k)
		"spices":
			var n := {}
			for c in cs:
				if not Cards.is_joker(c) and Cards.rank(c) >= 11:
					n[Cards.rank(c)] = int(n.get(Cards.rank(c), 0)) + 1
			need = 2
			for r in n:
				best = maxi(best, int(n[r]))
	return clampf(float(best) / need, 0.0, 1.0)


## The open demand at port p that one of these melds meets (index into demands), or -1. The best prize first.
func _demand_met(p: int, melds: Array) -> int:
	var best := -1
	for i in demands.size():
		var d: Dictionary = demands[i]
		if not takes(int(d.faction), p) or day > float(d.by) or not rep_open(int(d.faction), "orders"):
			continue
		for m: Dictionary in melds:
			var cs: Array = []
			for k in m.cards:
				cs.append(hand[k])
			for k in m.get("table", []): # (the table's cards in the set count toward the order too)
				cs.append(tables[p][k])
			if _meets(d, String(m.kind), cs) and (best < 0 or int(d.prize) > int(demands[best].prize)):
				best = i
	return best


static func _meets(d: Dictionary, kind: String, cs: Array) -> bool:
	match String(d.need):
		"three":
			return kind in ["three", "four", "full_house"]
		"pair_of":
			var n := 0
			for c in cs:
				n += 1 if Cards.rank(c) == int(d.rank) else 0
			return kind != "single" and n >= 2
		"run":
			return kind in ["run4", "run5"]
		"flush":
			if not kind.begins_with("flush"):
				return false
			for c in cs:
				if not Cards.is_joker(c) and not Cards.is_suit(c, int(d.faction)):
					return false
			return true
		"spices":
			if kind == "single":
				return false
			for c in cs:
				if not Cards.is_joker(c) and Cards.rank(c) < 11:
					return false
			return true
		"full_house":
			return kind == "full_house"
	return false


# ---------------------------------------------------------------- territory
# The user, 2026-12-23: "The factions should vye for territory over the map over time as well". The coordinator's
# reading: seats, Corith and Sol never fall; influence drifts daily (reach, chance, the player's deeds); contested
# systems deal both suits; news in one line; no runaway; neutral ports stay a third or more. How: every other system
# with a market has a holder (a faction or nobody) and at most one rival pressing it, the faction with the most pull
# there (nearby held systems, seats counting more, plus its push: influence from sets sold and orders met, fading
# by PUSH_EASE a day), or nobody's unrest. The rival's gain drifts by pull against hold plus chance, and at 1 the
# system changes hands. Data.held carries the holdings, so every reader (Data.system_faction, cards' suits, fleets,
# the chart) sees them live. Numbers Claude's, tools/territory_sim.gd and tools/card_sim.gd.
static var TERR_REACH := 1540.0 # a held system's pull halves at this distance
static var TERR_RATE := 0.07 # gain a day per unit of pull over hold
static var TERR_NOISE := 0.26 # chance's share a day
const TERR_EASE := 0.985 # gain fades toward 0 by this a day
const TERR_HOLD := 0.4 # a holder's own hold on a system
const TERR_OWN := 0.5 # the holder's own nearby systems count this much toward its hold
const TERR_UNREST := 0.3 # nobody's pull on a held system
const TERR_FREE := 0.22 # a free system's hold
const TERR_SEAT := 1.6 # a seat's pull against a sworn system's 1
const TERR_SPICE := 1.4 # rivals press a spice world this much harder
const TERR_CONTEST := 0.35 # past this gain a system is contested (deals the rival's suit too)
const NEUTRAL_SHARE := 0.33 # free systems never fall below this share of the contested ones
const LEAD_MAX := 9 # no faction holds more than this many systems (seats counted)
const PUSH_EASE := 0.96 # pushed influence fades by this a day
static var INF_K := 0.45 # push per unit of a set's strength (its multiplier over a single)
const INF_SIDE := 1.5 # your own side's sets count this much more
const INF_CONTESTED := 2.0 # ... and a contested system's this much
const INF_ORDER := 0.3 # push for the poster round a met order's port
const FRONT_DIST := 2200.0 # a system this near one your side holds is a front: good hands sold there count for your side
var territory := {} # system -> {"f": holder (-1 nobody), "rival": faction pressing (-1 none), "unrest": bool, "gain": -1..1, "push": [4], "pull": [4]}
var news: Array[String] = [] # one-line news for the game to show (Main takes them)
var war_events: Array[Dictionary] = [] # the war, as events for the overlay and chart (FlightOverlay takes and clears them): {"kind": "move" (a side starts a campaign) | "taken" | "held" (a push thrown back) | "broke", "s": system, "to": new or kept holder (-1 nobody), "from": loser or attacker (-1 none), "day"}
var changes := 0 # times a system changed hands
var _player_push := {} # system -> push the player gave there lately, for "took it from them"


static func fixed_system(s: int) -> bool:
	var n := Data.system_name(s)
	if Data.imperial_system(s): # (the Emperor's: Sol and Corith)
		return true
	for row: Dictionary in Data.FACTIONS:
		if (row.systems as Array)[0] == n:
			return true
	return false


static var _pull := {} # [s, t] -> geometry weight


static func _w(s: int, t: int) -> float:
	var k := s * 1000 + t
	if not _pull.has(k):
		var d := Data.system_pos(s).distance_to(Data.system_pos(t))
		_pull[k] = 1.0 / (1.0 + pow(d / TERR_REACH, 2.0))
	return float(_pull[k])


static func _has_spice(s: int) -> bool:
	for i in Data.spice_worlds():
		if Data.planet_system(i) == s:
			return true
	return false


func _init_territory() -> void:
	_reach.clear()
	Data.held.clear()
	_pull.clear()
	territory.clear()
	var has_port := {}
	for p in Data.markets():
		has_port[Data.planet_system(p)] = true
	for s in Data.SYSTEMS.size():
		if has_port.has(s) and not fixed_system(s):
			territory[s] = {"f": Data.start_faction(s), "rival": -1, "unrest": false, "gain": 0.0,
				"push": [0.0, 0.0, 0.0, 0.0], "pull": [0.0, 0.0, 0.0, 0.0]}
			if START_HELD.has(Data.system_name(s)) and territory.has(s):
				territory[s].f = int(START_HELD[Data.system_name(s)])
				Data.held[s] = territory[s].f
	_pulls_now()


func _holdings(f: int) -> int:
	return int(standing()[f]) if f >= 0 else 0


## Systems held per faction now (seats included): the throne race.
func standing() -> Array:
	var out := [0, 0, 0, 0]
	for s in Data.SYSTEMS.size():
		var f := Data.system_faction(s)
		if f >= 0:
			out[f] += 1
	return out


func _pulls_now() -> void:
	for s: int in territory:
		var t: Dictionary = territory[s]
		var pull := [0.0, 0.0, 0.0, 0.0]
		for u in Data.SYSTEMS.size():
			var f := Data.system_faction(u)
			if f < 0 or u == s:
				continue
			pull[f] += _w(s, u) * (TERR_SEAT if fixed_system(u) else 1.0)
		t.pull = pull


# Campaigns (the coordinator, 2026-12-23, after the first time-lapse: "the war doesn't look like a war"; nearly every
# sworn system was contested all the time and little changed). Each side presses one aim at a time (a neighbour, a
# free system, a spice world, the leader's flank, or one it just lost: the counter-push), for 10-16 days; it is
# contested only while the push is far on, and it ends taken or thrown back (then that side leaves it alone for
# CAMP_GUARD days) and the side rests a few days before the next. Pushes from sets sold (yours, traders') feed the
# campaign there and, past CAMP_PLAYER, start one. Numbers Claude's, tools/territory_sim.gd.
static var CAMP_DRIVE := 0.075 # a campaign's own gain a day, on top of pull against hold
static var CAMP_K := [0.72, 1.22, 1.06, 1.0] # each side's drive, evened so each takes the throne about as often (since the brake, STAND_K 1; [0.85, 1.1, 1.18, 0.97] before it; with REACH_N 3: near 1 each, where the old distance rule needed 0.38-1.75; [0.38, 1.48, 0.39, 1.75] before)
static var SIDE_PUSH_K := [1.0, 1.0, 1.0, 1.0] # the player's push for their own side, by side: even since REACH_N 3 ([0.65, 0.55, 1.8, 4.5] before, which moved the lean weakly and noisily)
const CAMP_NOISE := 0.18 # chance's share a day in a campaign
const CAMP_STRETCH := 5.0 # a side past this many systems presses less
const CAMP_DAYS := [10, 16] # how long a side presses before giving up
const CAMP_REST := [3, 8] # days between a side's campaigns
const CAMP_GUARD := 25.0 # after a push is thrown back, that side leaves the system alone this long
const CAMP_LOST := 30.0 # a system lost this recently is the loser's first aim (the counter-push)
static var CAMP_HOLD := 6.0 # days a system just taken is safe from the side that lost it (the coordinator: "a taken system could resist only its last owner for some days"); with REACH_N 3 it cut the take-backs within 20 days from 7.1 a run to 2.7, changes 20 to 18 (off before: 8 or 15 days under the distance rule tipped the throne to Vael)
const CAMP_SHOW := 0.1 # the campaign shows (rival set, dashed on the chart) past this gain
const CAMP_PLAYER := 1.5 # pushed influence this high in a system starts a campaign there (a second one at most)
const HAND_GAIN := 0.15 # a set sold for the campaigning side moves the gain at once by this share of its push
var campaigns := [[], [], [], []] # per faction: [{"s", "until"}] (one, or two when pushed into a second)
var _rest := [0.0, 0.0, 0.0, 0.0]
var _guard := {} # s * 10 + f -> day f may aim at s again
var _lost := {} # f * 1000 + s -> day f lost s


func _aimed(s: int) -> int:
	for f in 4:
		for c: Dictionary in campaigns[f]:
			if int(c.s) == s:
				return f
	return -1


func _free_count() -> int:
	var n := 0
	for s in territory:
		n += 1 if int(territory[s].f) < 0 else 0
	return n


## f's pull on s as the campaigns weigh it (its reach, stretched thin past three systems, spice pressed harder).
func _press(s: int, f: int, held_n: Array) -> float:
	var t: Dictionary = territory[s]
	return float(FAC_K[f]) * float(t.pull[f]) * CAMP_STRETCH / maxf(CAMP_STRETCH, held_n[f]) * (TERR_SPICE if _has_spice(s) else 1.0)


# A gentle brake (the coordinator, 2026-12-23: ends like 7/6/2/1, a side down to its seat, are "a dull end for
# whoever picked it"): the fewer systems a side holds, the harder it defends what is left, and a side past TIRE_AT
# presses with less drive. Numbers Claude's, tools/territory_sim.gd (its SEAT_ONLY line). ON: STAND_K 1 with CAMP_K
# retuned in a calm region (single 0.04-0.05 steps of one side move shares about as much as the sampling noise, ~7
# points), confirmed on fresh seeds: a side ends on its seat alone in 7 of 160 runs (90 of 120 without), ends like
# 6/4/3/3; the captain's throne by side 57/47/50/41 (180 runs a side). TIRE_K did little, left 0.
static var STAND_AT := 4 # a side holding fewer than this (its seat counted) defends harder ...
static var STAND_K := 1.0 # ... its hold x (1 + this for each system under STAND_AT)
static var TIRE_AT := 6 # a side holding more than this ...
static var TIRE_K := 0.0 # ... has its campaigns' drive / (1 + this for each system over)


func _last_stand(h: int, held_n: Array) -> float:
	return 1.0 + STAND_K * maxi(0, STAND_AT - int(held_n[h]))


func _tired(f: int, held_n: Array) -> float:
	return 1.0 / (1.0 + TIRE_K * maxi(0, int(held_n[f]) - TIRE_AT))


func _start_campaign(f: int, s: int) -> void:
	campaigns[f].append({"s": s, "until": day + rng.randi_range(CAMP_DAYS[0], CAMP_DAYS[1])})
	war_events.append({"kind": "move", "s": s, "to": int(territory[s].f), "from": f, "day": day})
	territory[s].gain = maxf(0.0, float(territory[s].gain))


func _pick_aim(f: int, held_n: Array) -> int:
	if int(held_n[f]) >= LEAD_MAX:
		return -1
	var free_ok := _free_count() - 1 >= NEUTRAL_SHARE * territory.size()
	var leader := 0
	for g in 4:
		leader = g if int(held_n[g]) > int(held_n[leader]) else leader
	var best := -1
	var bv := 0.0
	for s: int in territory:
		var t: Dictionary = territory[s]
		var h := int(t.f)
		if h == f or _aimed(s) >= 0 or day < float(_guard.get(s * 10 + f, -1.0)) or not _borders(s, f):
			continue
		if h < 0 and not free_ok:
			continue
		var v := _press(s, f, held_n) + float(t.push[f]) * 2.0
		v *= 3.0 if h < 0 else 1.0
		v *= 1.5 if _has_spice(s) else 1.0
		v *= 1.3 if h >= 0 and h == leader and leader != f else 1.0
		v *= 2.5 if day - float(_lost.get(f * 1000 + s, -999.0)) < CAMP_LOST else 1.0
		v *= rng.randf_range(0.6, 1.4)
		if v > bv:
			bv = v
			best = s
	return best


func _tick_territory() -> void:
	if war_events.size() > 200: # (nobody took them: keep the last ones)
		war_events = war_events.slice(-100)
	_pulls_now()
	var held_n := standing()
	for s: int in territory:
		var t: Dictionary = territory[s]
		for f in 4:
			t.push[f] = float(t.push[f]) * PUSH_EASE
	# pushed hard enough, a system becomes an aim (the player's strong hands, a busy trade)
	for s: int in territory:
		var t: Dictionary = territory[s]
		if _aimed(s) >= 0:
			continue
		for f in 4:
			if f != int(t.f) and float(t.push[f]) >= CAMP_PLAYER and campaigns[f].size() < 2 and int(held_n[f]) < LEAD_MAX \
					and (int(t.f) >= 0 or _free_count() - 1 >= NEUTRAL_SHARE * territory.size()):
				_start_campaign(f, s)
				break
	for f in 4:
		if campaigns[f].is_empty() and day >= float(_rest[f]):
			var s := _pick_aim(f, held_n)
			if s >= 0:
				_start_campaign(f, s)
	var aimed := {}
	for f in 4:
		for c: Dictionary in campaigns[f].duplicate():
			var s := int(c.s)
			var t: Dictionary = territory[s]
			aimed[s] = true
			var h := int(t.f)
			var hold := (TERR_HOLD + TERR_OWN * (float(FAC_K[h]) * float(t.pull[h]) + float(t.push[h]))) * _last_stand(h, held_n) if h >= 0 else TERR_FREE
			var g := float(t.gain) * TERR_EASE + TERR_RATE * (_press(s, f, held_n) + float(t.push[f]) - hold) + CAMP_DRIVE * float(CAMP_K[f]) * _tired(f, held_n) \
				+ rng.randf_range(-1.0, 1.0) * CAMP_NOISE
			t.gain = clampf(g, -1.0, 1.0)
			if float(t.gain) > TERR_CONTEST:
				c.hot = true # (contested from here until the campaign ends: no flicker)
			t.rival = f if bool(c.get("hot", false)) or float(t.gain) > CAMP_SHOW else -1
			if float(t.gain) >= 1.0 and h < 0 and _free_count() - 1 < NEUTRAL_SHARE * territory.size():
				t.gain = 0.9 # (held off: the free systems are too few; the campaign runs out)
			if float(t.gain) >= 1.0:
				campaigns[f].erase(c)
				_rest[f] = day + rng.randi_range(CAMP_REST[0], CAMP_REST[1])
				if h >= 0:
					_lost[h * 1000 + s] = day
					_guard[s * 10 + h] = day + CAMP_HOLD # (a fresh conquest is held a while before the loser can strike back: no ping-pong)
					for c2: Dictionary in campaigns[h].duplicate(): # the loser turns to win it back
						if float(territory[int(c2.s)].gain) < 0.3:
							campaigns[h].erase(c2)
							territory[int(c2.s)].rival = -1
					_rest[h] = minf(float(_rest[h]), day)
				_change(s, f)
				held_n = standing()
			elif float(t.gain) <= -0.5 or day >= float(c.until):
				campaigns[f].erase(c)
				_rest[f] = day + rng.randi_range(CAMP_REST[0], CAMP_REST[1])
				_guard[s * 10 + f] = day + CAMP_GUARD
				if bool(c.get("hot", false)):
					war_events.append({"kind": "held", "s": s, "to": h, "from": f, "day": day})
				t.gain = 0.0
				t.rival = -1
	for s: int in territory:
		if not aimed.has(s):
			var t: Dictionary = territory[s]
			t.rival = -1
			t.unrest = false
			t.gain = float(t.gain) * TERR_EASE
	for s in _player_push.keys():
		_player_push[s] = float(_player_push[s]) * PUSH_EASE


func _change(s: int, to: int) -> void:
	_reach.clear()
	var t: Dictionary = territory[s]
	var was := int(t.f)
	t.f = to
	t.rival = -1
	t.unrest = false
	t.gain = -0.2 # a new holder has a grip at first
	Data.held[s] = to
	changes += 1
	var n := Data.system_name(s)
	war_events.append({"kind": "broke" if to < 0 else "taken", "s": s, "to": to, "from": was, "day": day})
	var mine := float(_player_push.get(s, 0.0)) # the player's part in it
	if mine > 0.15:
		if was >= 0:
			rep_event(was, -15.0, "Took %s from them" % n)
			_hurt[was] = day
		if to >= 0:
			rep_event(to, 8.0, "Helped take %s" % n)
	_player_push.erase(s)
	for p in Data.markets(): # a spice world's spice cards take its new holder's suit
		if Data.planet_system(p) == s and Data.PLANETS[p].get("spice", false) and to >= 0:
			for l: Array in [stocks[p], tables[p]]:
				for j in l.size():
					if not Cards.is_joker(int(l[j])) and Data.is_spice(Cards.good(int(l[j]))):
						l[j] = Cards.make(to, Cards.rank(int(l[j])))


## Is system s contested (its rival far on), and by whom (-1 none)? Contested ports deal the rival's suit too.
func contested_by(s: int) -> int:
	if not territory.has(s):
		return -1
	var t: Dictionary = territory[s]
	var f := _aimed(s)
	if f >= 0:
		for c: Dictionary in campaigns[f]:
			if int(c.s) == s and bool(c.get("hot", false)):
				return f
	return -1


## Would good hands sold in system s count for your side? In its own systems, and in a neutral or enemy system it
## borders (within FRONT_DIST of a system it holds): opening a front. Elsewhere a sale strengthens the holder.
func front_open(s: int) -> bool:
	if side < 0 or not territory.has(s):
		return false
	if int(territory[s].f) == side:
		return false
	if REACH_N > 0 and reach_set(side).has(s):
		return true
	for u in Data.SYSTEMS.size():
		if u != s and Data.system_faction(u) == side and Data.system_pos(s).distance_to(Data.system_pos(u)) <= FRONT_DIST:
			return true
	return false


## The n fronts most worth pushing, best first: your side's pull and push there, spice worlds and systems your side
## already presses counting more. For the chart's front marks.
func best_fronts(n: int) -> Array:
	var l: Array = []
	for s: int in territory:
		if not front_open(s):
			continue
		var t: Dictionary = territory[s]
		var v := float(t.pull[side]) + float(t.push[side]) * 2.0
		v *= 1.6 if _has_spice(s) else 1.0
		v *= 1.4 if int(t.rival) == side else 1.0
		v *= 0.7 if int(t.f) >= 0 else 1.0 # (a free system is easier to take)
		l.append([v, s])
	l.sort_custom(func(a, b) -> bool: return float(a[0]) > float(b[0]))
	return l.slice(0, n).map(func(x): return int(x[1]))


## Who a sale at port p of these melds helps, and how much: {"f": faction (-1 nobody), "amount": push}. Shown on the
## deal (quote().sway) as a symbol.
func _sway_of(p: int, melds: Array) -> Dictionary:
	var s := Data.planet_system(p)
	var k := 0.0
	for m: Dictionary in melds:
		if String(m.kind) != "single":
			k += maxf(0.0, float(m.mult) - 1.0)
	if k <= 0.0 or not territory.has(s):
		return {"f": -1, "amount": 0.0}
	var t: Dictionary = territory[s]
	var f := int(t.f)
	if side >= 0 and (f == side or front_open(s)):
		f = side
	if f < 0:
		return {"f": -1, "amount": 0.0}
	var a := INF_K * k * (INF_SIDE * float(SIDE_PUSH_K[side]) if f == side else 1.0) * (INF_CONTESTED if contested_by(s) >= 0 or (f == side and int(t.rival) >= 0) else 1.0)
	return {"f": f, "amount": a}


func _sway(p: int, q: Dictionary) -> void:
	var sw: Dictionary = q.sway
	var s := Data.planet_system(p)
	if int(sw.f) >= 0 and territory.has(s):
		var t: Dictionary = territory[s]
		if int(sw.f) == int(t.f) and int(sw.f) == side and WAR_CHEST_K > 0.0 and _aimed(s) < 0:
			_war_chest(side, float(sw.amount) * WAR_CHEST_K) # (your side's own system, nobody pressing it: to its war)
		elif int(sw.f) == int(t.f):
			t.gain = float(t.gain) - float(sw.amount) # the holder's hold
		else:
			t.push[int(sw.f)] = float(t.push[int(sw.f)]) + float(sw.amount)
			if _aimed(s) == int(sw.f): # (a campaign there: a strong hand moves it at once)
				t.gain = minf(0.999, float(t.gain) + float(sw.amount) * HAND_GAIN)
		if int(sw.f) == side:
			_player_push[s] = float(_player_push.get(s, 0.0)) + float(sw.amount)
	var holder := Data.system_faction(s) # reputation: sets sold at a faction's port please it
	if holder >= 0:
		var k := 0.0
		for m: Dictionary in q.melds:
			k += maxf(0.0, float(m.mult) - 1.0) if String(m.kind) != "single" else 0.0
		if k > 0.0:
			rep_event(holder, REP_SET * k, "")
		if q.wanted:
			rep_event(holder, REP_WANT, "")
	if _along_f >= 0 and day <= _along_until and Data.system_faction(s) == _along_f and int(sw.f) >= 0:
		_along_f = -1 # the hand sold in the briber's space: played along
		_along_done()


# The war chest (the coordinator, 2026-12-23: the throne leaned by side when a strong player played; "look at the
# ground first"). A strong hand sold for your side in one of its own systems that nobody is pressing used to do
# nothing (it only steadied a hold that wasn't in question), so how much of a player's trade reached the war
# depended on the side's ground: whether its campaigns and the systems it must defend were near where the player
# trades. Now that push goes to the side's war wherever it is: the system of its own most under attack (it steadies
# the hold there), else its campaigns (shared), else nothing. Numbers Claude's, tools/card_sim.gd --side=all.
static var WAR_CHEST_K := 0.0


func _war_chest(f: int, a: float) -> void:
	var worst := -1
	for s: int in territory:
		var r := _aimed(s)
		if int(territory[s].f) == f and r >= 0 and r != f and (worst < 0 or float(territory[s].gain) > float(territory[worst].gain)):
			worst = s
	if worst >= 0:
		territory[worst].gain = float(territory[worst].gain) - a
		return
	var cs: Array = campaigns[f]
	for c: Dictionary in cs:
		var t: Dictionary = territory[int(c.s)]
		t.push[f] = float(t.push[f]) + a / cs.size()
		t.gain = minf(0.999, float(t.gain) + a / cs.size() * HAND_GAIN)
		_player_push[int(c.s)] = float(_player_push.get(int(c.s), 0.0)) + a / cs.size()


## A trader's set sold at port p pushes territory like the player's, weaker (LaneTraders.INF_SHARE): for its own side
## where that side holds the system or borders it (a front), else for the holder.
func trader_sway(p: int, f: int, k: float) -> void:
	var s := Data.planet_system(p)
	if not territory.has(s):
		return
	var t: Dictionary = territory[s]
	var to := int(t.f)
	if f >= 0 and (f == to or _borders(s, f)):
		to = f
	if to < 0:
		return
	var a := INF_K * k * (INF_CONTESTED if contested_by(s) >= 0 else 1.0)
	if to == int(t.f):
		t.gain = float(t.gain) - a
	else:
		t.push[to] = float(t.push[to]) + a


func _borders(s: int, f: int) -> bool:
	if REACH_N > 0 and reach_set(f).has(s):
		return true
	for u in Data.SYSTEMS.size():
		if u != s and Data.system_faction(u) == f and Data.system_pos(s).distance_to(Data.system_pos(u)) <= FRONT_DIST:
			return true
	return false


# Reach by count, not distance (the coordinator, 2026-12-23: the throne leaned by side when a strong player played,
# Karst 12 and Nacre 14 of 40 against Vael 25; "look at the ground first"). Within FRONT_DIST the sides' ground was
# uneven: Karst bordered five systems, Vael three, Ossuren and Nacre two (both of Nacre's pressed by Vael too), and
# Sedge bordered nobody, so it never changed hands; the drive weights evening that out (CAMP_K 0.38-1.75) made the
# player's push worth more on some sides than others. Now a side's fronts are those within FRONT_DIST and, at least,
# the REACH_N systems nearest to what it holds (not its own, not the Emperor's), however far: every side has at least
# as many aims (Nacre and Ossuren gain Sedge, nobody's before), and a far one is still hard (its pull falls with
# distance). With it the drive weights come out near 1 (CAMP_K) and the player's push needs none (SIDE_PUSH_K): a
# captain (tools/card_sim.gd --start=all, 15 runs a start) took the throne 53/55/44/55% by side, against 64/55/48/33%
# before with the weights. Only counting the nearest, not the distance, swung the war to whichever side was ahead
# (tried, dropped). 0 brings back the distance rule alone. tools/ground_probe.gd prints the ground.
static var REACH_N := 3
static var START_HELD := {} # unclaimed systems a side holds from the start, by name -> faction (none: tools/territory_sim.gd --give= tries some)
var _reach := {} # f -> {s: true}, worked out again when a system changes hands


func reach_set(f: int) -> Dictionary:
	if f < 0 or f > 3:
		return {}
	if not _reach.has(f):
		var l: Array = []
		for s: int in territory:
			if Data.system_faction(s) == f:
				continue
			var d := INF
			for u in Data.SYSTEMS.size():
				if u != s and Data.system_faction(u) == f:
					d = minf(d, Data.system_pos(s).distance_to(Data.system_pos(u)))
			l.append([d, s])
		l.sort()
		var out := {}
		for x: Array in l.slice(0, REACH_N):
			out[int(x[1])] = true
		_reach[f] = out
	return _reach[f]


func _order_met(p: int, f: int) -> void:
	var s := Data.planet_system(p)
	_big_order = day
	if f >= 0:
		rep_event(f, REP_ORDER, "Met their order")
		if territory.has(s):
			territory[s].push[f] = float(territory[s].push[f]) + INF_ORDER
		if f == side:
			_player_push[s] = float(_player_push.get(s, 0.0)) + INF_ORDER


# ---------------------------------------------------------------- your side and the throne
# The user (2026-12-23): backing a faction ("Yes backing a faction sounds fun"), then "I think you should just pick a
# faction at the beginning". You pick one of the four before the run, start docked at its seat, and on the last day
# the faction holding the most systems takes the throne (ties by pushed influence). Each has one trait (Claude's
# picks, evened by the bots). Score: your fortune, x2 to x3 if your side takes the throne (more for a side that does
# worse alone), less for a turncoat the later they switched.
const HOMES := ["Zahra", "Nefta", "Siwa", "Corvel"] # each faction's start: a port of its seat
const TRAITS := ["haul", "fuel", "build", "patron"] # Ossuren, Vael, Karst, Nacre
static var OSSUREN_TRAIT := "haul" # "haul" (cards carried far pay more) or "berth" (+1 card of hold): tools try both
const VAEL_FUEL_K := 0.85 # Vael: spice lasts longer (burns at this share)
const SPICE_FILL := {1: 0.5, 7: 0.7, 8: 0.95, 13: 1.3} # shares of the tank a spice card fills: Ochre, Amaranth, Cerule, Solferine
const SPICE_REFUSE := 0.1 # a spice card is refused while the tank lacks less than this share
const HAUL_PER := 0.08 # Ossuren: a card sells for 8% more per 1,000 carried from where it was bought
const HAUL_MAX := 0.4 # up to +40% (5,000 or more)
const NACRE_WANT_K := 2.5
const BUILD_PART_K := 0.8
static var ALONE_WIN := [0.18, 0.2, 0.44, 0.18] # each side's throne share with no player (tools/territory_sim.gd)
static var FAC_K := [0.74, 1.08, 0.75, 1.46] # each faction's pull, evened so each takes the throne about as often alone (tools/territory_sim.gd --tune)
var side := 0
var past_sides: Array = [] # [faction, day left]
var switch_day := -1.0
var home := 0


static func trait_of(f: int) -> String:
	if f < 0 or f >= TRAITS.size():
		return ""
	return OSSUREN_TRAIT if f == 0 else String(TRAITS[f])


static func trait_text(f: int) -> String:
	match trait_of(f):
		"haul":
			return "Cards carried far sell for more (+%d%% per 1,000 flown, up to +%d%%)" % [roundi(HAUL_PER * 100.0), roundi(HAUL_MAX * 100.0)]
		"berth":
			return "+1 card of hold"
		"fuel":
			return "Spice lasts longer"
		"build":
			return "Ships and parts 20% cheaper, shields 20% stronger"
		"patron":
			return "Planets' wants pay x%.1f" % NACRE_WANT_K
	return ""


static func home_port(f: int) -> int:
	var name_ := String(HOMES[clampi(f, 0, 3)])
	for p in Data.markets():
		if Data.planet_name(p) == name_:
			return p
	return seat_port(clampi(f, 0, 3))


func part_price(id: String) -> int:
	var pr := float(Cards.PARTS[id].price)
	if my_trait() == "build":
		pr *= BUILD_PART_K
	if id == "charter_%d" % side and rep_step(side) >= 4:
		pr *= 0.5
	return roundi(pr)


## Who takes the throne now (most systems; ties by pushed influence).
func throne() -> int:
	var st := standing()
	var best := 0
	var best_v := -1.0
	for f in 4:
		var inf := 0.0
		for s in territory:
			inf += float(territory[s].push[f])
		var v := float(st[f]) * 1000.0 + inf
		if v > best_v:
			best_v = v
			best = f
	return best


# ---------------------------------------------------------------- starter unlocks (kept between runs, like the best score)
# The user, 2026-12-23: "You should also be able to choose your starting ship out of the 4 basic, and unlock the others
# as starters somehow". The two big ships start a run once unlocked for good (the coordinator's reading: Barge by
# trade, Regent by your side taking the throne). Only the game records them (note_unlocks, at a run's end); tools never.

const UNLOCK_FILE := "user://unlocks.cfg"
const LOCKED_STARTERS := {"Barge": "trade", "Regent": "throne"}
const UNLOCKS := {"trade": {"need": 25000, "goal": "Earn 25,000 in a run"}, "throne": {"need": 0, "goal": "Win the throne"}}


static var _ucfg: ConfigFile # read once and kept (the start screen asked for it some thirty times a frame, each a file read)


static func _unlock_cfg() -> ConfigFile:
	if _ucfg == null:
		_ucfg = ConfigFile.new()
		_ucfg.load(UNLOCK_FILE)
	return _ucfg


## May hull h start a run?
static func unlocked(h: int) -> bool:
	var n := String(Data.HULLS[h].name)
	if String(Data.HULLS[h].get("class", "")) == "house": # its own side's start always (start_ok); any side's once won with
		return bool(_unlock_cfg().get_value("house", n, false))
	if not LOCKED_STARTERS.has(n):
		return Data.STARTER_HULLS.has(n)
	return bool(_unlock_cfg().get_value("done", String(LOCKED_STARTERS[n]), false))


## (best so far, needed); needed 0 for a deed with no count (then x is 1 once done).
static func unlock_progress(id: String) -> Vector2:
	var cfg := _unlock_cfg()
	var need := float(UNLOCKS[id].need)
	if need <= 0.0:
		return Vector2(1.0 if bool(cfg.get_value("done", id, false)) else 0.0, 0.0)
	return Vector2(minf(need, float(cfg.get_value("best", id, 0))), need)


## Has house hull h been won with (a throne won in a run begun in it)? Then it starts a run for any side.
static func house_won(h: int) -> bool:
	return bool(_unlock_cfg().get_value("house", String(Data.HULLS[h].name), false))


## May hull h start a run at planet p? The three house ships of p's side always (each was its own start world's until
## 2026-12-26, when you came to pick a side and not a world); otherwise unlocked().
static func start_ok(h: int, p: int) -> bool:
	var f := Data.house_side(h)
	return (f >= 0 and f == Data.start_side(p)) or unlocked(h)


static func short_goal(id: String) -> String:
	return String(UNLOCKS[id].goal)


## What starting in a big ship adds to net worth that a basic start lacks (its trade-in above a basic's).
func start_gift() -> int:
	if not Data.BIG_HULLS.has(String(Data.HULLS[start_hull].name)):
		return 0
	return roundi((Data.hull_stat(start_hull, "price") - Data.hull_stat(Data.hull_index("Drifter"), "price")) * Data.TRADE_IN)


## At a run's end (the game's end screen calls it once): records progress, returns the hull names newly unlocked.
func note_unlocks() -> Array:
	var cfg := _unlock_cfg()
	var out: Array = []
	cfg.set_value("best", "trade", maxi(int(cfg.get_value("best", "trade", 0)), earned))
	var now := {"trade": earned >= int(UNLOCKS.trade.need), "throne": over() and throne() == side and switch_day < 0.0}
	if bool(now.throne) and String(Data.HULLS[start_hull].get("class", "")) == "house" and not bool(cfg.get_value("house", String(Data.HULLS[start_hull].name), false)):
		cfg.set_value("house", String(Data.HULLS[start_hull].name), true) # (counted by the ship you started in)
		out.append(String(Data.HULLS[start_hull].name))
	for n in LOCKED_STARTERS:
		var id := String(LOCKED_STARTERS[n])
		if bool(now[id]) and not bool(cfg.get_value("done", id, false)):
			cfg.set_value("done", id, true)
			out.append(n)
	cfg.save(UNLOCK_FILE)
	return out


## The score: your fortune, multiplied when your side takes the throne (x2, up to x3 for a side that wins less alone);
## a turncoat keeps 0.75 x (1 - switch day / run length) of the extra. In gold, so best scores stay comparable.
func final_score() -> Dictionary:
	var worth := net_worth() - start_gift() # (a big ship started in was not bought: its trade-in above a basic's is not yours to score)
	var won := throne() == side
	var k := clampf(1.0 + 0.25 / maxf(0.05, float(ALONE_WIN[side])), 2.0, 3.0) if won else 1.0
	if won and switch_day >= 0.0:
		k = 1.0 + (k - 1.0) * 0.75 * maxf(0.0, 1.0 - switch_day / days_total)
	var score := roundi(worth * k)
	return {"score": score, "worth": worth, "won": won, "mult": k, "throne": throne(), "standing": standing(),
		"title": _title(won, score, kills >= 4), "kills": kills}


static func _title(won: bool, score: int, pirate := false) -> String:
	if pirate: # (four or more kills: the end knows a pirate)
		return "Pirate King" if won else ("Dread Corsair" if score >= 40000 else ("Corsair" if score >= 8000 else "Raider"))
	if won:
		return "Regent" if score >= 150000 else ("High Lord" if score >= 60000 else "Lord")
	return "Magnate" if score >= 40000 else ("Merchant" if score >= 8000 else "Trader")


# ---------------------------------------------------------------- reputation
# The user (2026-12-23): "We need a reputation screen for the factions then probably". One value per faction, -100 to
# 100, in five steps; it moves by what you do, and each step does one or two plain things. Your side starts Friendly,
# the others Cold. Numbers Claude's.
const REP_STEPS := ["Hostile", "Cold", "Neutral", "Friendly", "Sworn"]
const REP_EDGES := [-100.0, -50.0, -15.0, 15.0, 50.0, 100.01]
const REP_PRICE := [1.2, 1.08, 1.0, 0.96, 0.92] # cards at their ports cost this much
const REP_CUT := [2, 1, 0, 0, 0] # cards fewer on their tables
const REP_PATROL := ["attack", "stop", "ignore", "help", "help"]
const REP_START_SIDE := 40.0
const REP_START_OTHER := -20.0
const REP_SET := 1.5 # per unit of a set's strength sold at their port
const REP_WANT := 2.0
const REP_ORDER := 12.0
const REP_EVENTS := {"fight_patrol": -15.0, "contraband": -10.0, "refused_inspection": -8.0, "broke_order": -6.0}
const REP_REST := 0.995 # a day, toward 0 (your side toward its start)
var rep := [0.0, 0.0, 0.0, 0.0]
var rep_log := [[], [], [], []] # per faction: [{"day", "text", "delta"}], the last 6
var _rep_tally := [0.0, 0.0, 0.0, 0.0] # small moves gathered into one log line a week
var _held_start := [0, 0, 0, 0]
var _trend_hist: Array = [] # per day: total push per faction
var step_changes: Array = [] # [faction, old step, new step] for the screens to take (and clear)
const LINES := ["Old haulers of the bone deserts.", "Fliers of water and ice.", "Steel foundries at the core.", "Pearl houses and patrons."]


func _init_rep() -> void:
	for f in 4:
		rep[f] = REP_START_SIDE if f == side else REP_START_OTHER
		rep_log[f] = []
	_held_start = standing()


static func step_of(v: float) -> int:
	for i in range(4, -1, -1):
		if v >= float(REP_EDGES[i]):
			return i
	return 0


func rep_step(f: int) -> int:
	if f < 0:
		return 2
	var st := step_of(float(rep[f]))
	if f == side and day < _shamed_until:
		st = mini(st, 2) # caught playing along: its perks are off for a while
	return st


## Changes faction f's view of you: d is an amount, or a REP_EVENTS key for other systems (patrol fights, contraband,
## a refused inspection, a broken order). text (if any) goes in its log; small moves are gathered weekly.
func rep_event(f: int, d, text := "") -> void:
	if f < 0 or f > 3:
		return
	var dv := float(REP_EVENTS.get(d, 0.0)) if d is String else float(d)
	if d is String and text == "":
		text = String({"fight_patrol": "Fought their patrol", "contraband": "Contraband found",
			"refused_inspection": "Refused an inspection", "broke_order": "Broke an order"}.get(d, d))
	var before := rep_step(f)
	rep[f] = clampf(float(rep[f]) + dv, -100.0, 100.0)
	if text == "":
		_rep_tally[f] = float(_rep_tally[f]) + dv
	else:
		_log(f, text, dv)
	if rep_step(f) != before:
		step_changes.append([f, before, rep_step(f)])
		pass # (the step shows on the reputation panel; FlightOverlay dropped the "<Side>: <step>" line)


func _log(f: int, text: String, dv: float) -> void:
	var l: Array = rep_log[f]
	l.push_front({"day": int(day), "text": text, "delta": roundi(dv)})
	if l.size() > 6:
		l.pop_back()


func _tick_rep() -> void:
	var tot := [0.0, 0.0, 0.0, 0.0]
	for s in territory:
		for f in 4:
			tot[f] += float(territory[s].push[f])
	_trend_hist.append(tot)
	if _trend_hist.size() > 11:
		_trend_hist.pop_front()
	for f in 4:
		var rest := REP_START_SIDE if f == side else 0.0
		rep[f] = rest + (float(rep[f]) - rest) * REP_REST
		if int(day) % 7 == 0 and absf(float(_rep_tally[f])) >= 1.0:
			_log(f, "Sold to them" if float(_rep_tally[f]) > 0.0 else "Dealt against them", float(_rep_tally[f]))
			_rep_tally[f] = 0.0


## The cut a port's table gets from its holder's view of you.
func rep_table_cut(p: int) -> int:
	var f := Data.planet_faction(p)
	return int(REP_CUT[rep_step(f)]) if f >= 0 else 0


func rep_price(p: int) -> float:
	var f := Data.planet_faction(p)
	return float(REP_PRICE[rep_step(f)]) if f >= 0 else 1.0


## What faction f's patrols do about you: "help", "ignore", "stop" (an inspection) or "attack".
func patrol_mood(f: int) -> String:
	if f >= 0 and float(wanted_by[f]) >= 2.0:
		return "attack" # (wanted: piracy)
	if f >= 0 and float(wanted_by[f]) >= 0.5 and String(REP_PATROL[rep_step(f)]) != "attack":
		return "stop"
	return String(REP_PATROL[rep_step(f)]) if f >= 0 else "ignore"


## Are faction f's parts ("parts") or orders ("orders") open to you? Hostile: neither. Cold: orders only.
func rep_open(f: int, what: String) -> bool:
	if f < 0:
		return true
	var st := rep_step(f)
	return st >= 2 if what == "parts" else st >= 1


static func step_gives(st: int) -> Array:
	var out: Array = []
	var pr := float(REP_PRICE[st])
	if pr != 1.0:
		out.append(("Cards cost %d%% more" if pr > 1.0 else "Cards cost %d%% less") % roundi(absf(pr - 1.0) * 100.0))
	if int(REP_CUT[st]) > 0:
		out.append("%d fewer cards" % int(REP_CUT[st]))
	out.append(String({"attack": "Patrols attack", "stop": "Patrols stop you", "ignore": "Patrols ignore you", "help": "Patrols help"}[REP_PATROL[st]]))
	if st == 0:
		out.append("No parts or orders")
	elif st == 1:
		out.append("Won't sell you parts")
	if st == 4:
		out.append("Charter half price")
	return out


## Everything the reputation screen shows for faction f.
func rep_view(f: int) -> Dictionary:
	var st := rep_step(f)
	var lo := float(REP_EDGES[st])
	var hi := float(REP_EDGES[st + 1])
	var trend := 0.0
	if _trend_hist.size() >= 2:
		trend = clampf((float(_trend_hist[-1][f]) - float(_trend_hist[0][f])) * 2.0, -1.0, 1.0)
	var orders: Array = []
	for d in demands:
		if int(d.faction) == f:
			orders.append(d)
	return {"step": st, "step_name": REP_STEPS[st], "within": clampf((float(rep[f]) - lo) / (hi - lo), 0.0, 1.0),
		"gives": step_gives(st), "next_gives": step_gives(st + 1) if st < 4 else [], "log": rep_log[f],
		"held": standing()[f], "held_start": _held_start[f], "trend": trend, "orders": orders, "is_side": f == side,
		"trait": trait_text(f), "line": LINES[f]}


# ---------------------------------------------------------------- bribes
# The user (2026-12-23): "Maybe they can try to bribe you to switch sides mid game via event". A rival's envoy hails
# (Main.meet_envoy) when it makes sense: your sales just cost it a system, it has fallen behind your side to last, or
# you met a big order. At most BRIBES a run (one more if you keep refusing), never before day 20 or in the last 15,
# never the same faction twice running, BRIBE_GAP days apart. Rules the coordinator's, approved; numbers Claude's.
const BRIBES := 2
const BRIBE_GAP := 12.0
const BRIBE_SPREAD := 45.0 # the n-th envoy (from 0) comes no sooner than day 20 + 45 n, so one can come late
const ALONG_RISK := 0.4 # chance your side finds out you played along
var bribes_made := 0
var bribes_refused := 0
var _last_briber := -1
var _last_bribe := -99.0
var _hurt := {} # faction -> day your sales cost it a system
var _big_order := -99.0
var _along_f := -1
var _along_until := -1.0
var _shamed_until := -1.0
var offer: Dictionary = {} # the open offer, or {}


## An envoy's offer if one is due now, else {}: {faction, gift: {kind, gold/cards/id/system}, say_gift, say_lose}.
## Main asks at a quiet moment; it shows the offer and calls take_bribe / refuse_bribe / play_along.
func bribe_offer() -> Dictionary:
	if not offer.is_empty():
		return offer
	var cap := BRIBES + (1 if bribes_refused >= BRIBES else 0)
	if bribes_made >= cap or day < 20.0 or day > days_total - 15 or day - _last_bribe < BRIBE_GAP or day < 20.0 + BRIBE_SPREAD * bribes_made:
		return {}
	var st := standing()
	var low := 0
	for f in 4:
		if int(st[f]) < int(st[low]):
			low = f
	var who := -1
	for f in 4:
		if f == side or f == _last_briber:
			continue
		var why := (_hurt.has(f) and day - float(_hurt[f]) < 6.0) or (f == low and int(st[f]) < int(st[side])) or day - _big_order < 3.0
		if why and (who < 0 or int(st[f]) < int(st[who])):
			who = f
	if who < 0:
		return {}
	var k := 1.0 + 0.25 * rep_step(who)
	var kinds: Array = ["gold", "cards"]
	var part := ""
	for id: String in Cards.PARTS:
		if int(Cards.PARTS[id].tier) == 3 and not parts.has(id):
			part = id
	if part != "":
		kinds.append("part")
	var ts: Array = []
	for s in territory:
		if int(territory[s].rival) == who:
			ts.append(s)
	if not ts.is_empty():
		kinds.append("system")
	var gift := {"kind": kinds[rng.randi() % kinds.size()]}
	match String(gift.kind):
		"gold":
			gift.gold = roundi((600.0 + 70.0 * day) * k / 50.0) * 50
		"cards":
			gift.cards = [Cards.make(who, 11 + rng.randi() % 4), Cards.make(who, 11 + rng.randi() % 4)]
		"part":
			gift.id = part
		"system":
			gift.system = ts[rng.randi() % ts.size()]
	offer = {"faction": who, "gift": gift, "say_gift": _gift_text(gift), "say_lose": "%s turns on you" % Data.FACTIONS[side].name}
	bribes_made += 1
	_last_briber = who
	_last_bribe = day
	return offer


static func _gift_text(g: Dictionary) -> String:
	match String(g.kind):
		"gold":
			return "%d gold" % int(g.gold)
		"cards":
			return "%s, %s" % [Cards.name_of(int(g.cards[0])), Cards.name_of(int(g.cards[1]))]
		"part":
			return Cards.part_name(String(g.id))
		"system":
			return Data.system_name(int(g.system))
	return ""


## Take the offer and switch sides: their trait and perks are yours, your old side turns hostile. Returns the old
## side's one line.
func take_bribe() -> String:
	if offer.is_empty():
		return ""
	var f := int(offer.faction)
	var g: Dictionary = offer.gift
	match String(g.kind):
		"gold":
			gold += int(g.gold)
		"cards":
			for c in g.cards:
				if space() > 0:
					hand.append(int(c))
					hand_from.append([-1, day, 0])
				else:
					gold += card_sell(home, int(c))
			_sync()
		"part":
			if parts.size() < part_slots():
				fit_part(String(g.id))
			else:
				gold += int(Cards.PARTS[String(g.id)].price) / 2
		"system":
			territory[int(g.system)].gain = 0.95
	var old := side
	past_sides.append([old, int(day)])
	side = f
	switch_day = day
	rep[old] = -60.0
	_log(old, "Went over to %s" % Data.FACTIONS[f].name, -100.0)
	rep[f] = maxf(float(rep[f]), REP_START_SIDE)
	_log(f, "Joined them", 60.0)
	offer = {}
	news.append("You fly for %s" % Data.FACTIONS[f].name)
	return "%s: Traitor." % Data.FACTIONS[old].name


## Refuse: your side hears of it and thanks you (300 gold). Returns its line.
func refuse_bribe() -> String:
	if offer.is_empty():
		return ""
	var f := int(offer.faction)
	bribes_refused += 1
	rep_event(side, 8.0, "Refused %s" % Data.FACTIONS[f].name)
	rep_event(f, -5.0, "Refused them")
	gold += 300
	offer = {}
	return "%s: +300" % Data.FACTIONS[side].name


## Play along: a smaller sum now to sell your next set in their space; risky (your side may find out).
func play_along() -> String:
	if offer.is_empty():
		return ""
	_along_f = int(offer.faction)
	_along_until = day + 15.0
	var g := roundi((300.0 + 30.0 * day) / 50.0) * 50
	gold += g
	offer = {}
	return "+%d" % g


func _along_done() -> void:
	rep_event(_last_briber, 6.0, "Sold a hand for them")
	if rng.randf() < ALONG_RISK:
		_shamed_until = day + 20.0
		rep_event(side, -20.0, "Caught dealing with %s" % Data.FACTIONS[_last_briber].name)
		news.append("%s: We know what you did." % Data.FACTIONS[side].name)


# ---------------------------------------------------------------- the first hand
# The coordinator's brief: the first landing decides whether a new player understands the game, so the run starts
# with a gentle hand: one card whose match lies on the table of the nearest port in the home system (a day or two
# away), and a cheap card to fill. Buy the match there, and the pair sells at the next port: the first set sale
# within the first few minutes.

const START_RANK := 7 # the first hand's match when the near port deals in nothing to fit
const START_VALUE := 200.0 # what the match sells for at home, near enough, on every side (with a margin first)

## The first hand is dealt from the start planet's odds (the user, 2026-12-23: "which also determines your starting hand
## (each planet has is own weighted randkm starting hand)"): START_HAND cards, its own cheap goods most, what it sells
## next, its dear goods hardly, a spice now and then (its own on a spice world), mostly its side's suit. Redrawn until
## worth about START_WORTH at home, and the gold evens the rest, so no start is worth far more than another. If the
## hand holds no pair, one of its cards (4-10, the best margin) gets its match laid on the nearest port's table, so
## there is always something to do. The old fixed deal (a match and a Water) is retired below as _start_hand_v1.
const START_HAND := 3
const START_WORTH := 500.0
const START_SUIT_K := 0.65 # the share of the first hand in the side's own suit
const BIG_START_GOLD := 0 # less gold when starting in an unlocked big ship (tools/card_sim.gd --hull=; set from the runs)


## Per rank 2-14 its weight in port p's first hand, likeliest first: [[rank, weight], ...] (the start screen shows the top few).
static func start_deal_odds(p: int) -> Array:
	var row: Dictionary = Data.PLANETS[p]
	var cheap: Array = row.get("cheap", [])
	var dear: Array = row.get("dear", [])
	var out: Array = []
	for r in range(2, 15):
		var g := Cards.good(Cards.make(0, r))
		var w := 5.0 if cheap.has(g) else (2.0 if Data.sells(p, g) else 0.6)
		if dear.has(g):
			w = 0.2
		if r >= 11:
			w = 1.2 if Data.spice_source(g) == p else (0.25 if bool(row.get("spice", false)) else 0.08)
		elif r == 10:
			w *= 0.5
		out.append([r, w])
	out.sort_custom(func(a: Array, b: Array) -> bool: return float(a[1]) > float(b[1]))
	return out


func _start_hand(home: int) -> void:
	var near := -1
	for p in Data.markets():
		if p == home:
			continue
		var same := Data.planet_system(p) == Data.planet_system(home)
		var d := Data.planet_pos(p).distance_to(Data.planet_pos(home)) - (100000.0 if same else 0.0)
		if near < 0 or d < Data.planet_pos(near).distance_to(Data.planet_pos(home)) - (100000.0 if Data.planet_system(near) == Data.planet_system(home) else 0.0):
			near = p
	var odds := start_deal_odds(home)
	var tot := 0.0
	for o: Array in odds:
		tot += float(o[1])
	var own := maxi(Cards.suit_of_port(home), side)
	var best: Array = []
	var best_w := INF
	for attempt in 24:
		var h: Array = []
		for k in START_HAND:
			var x := rng.randf() * tot
			var r := 2
			for o: Array in odds:
				x -= float(o[1])
				if x <= 0.0:
					r = int(o[0])
					break
			var s := own if rng.randf() < START_SUIT_K else (own + 1 + rng.randi() % 3) % 4
			h.append(Cards.make(s, r))
		var w := 0.0
		for c: int in h:
			w += card_sell(home, c)
		var off := absf(log(maxf(1.0, w) / START_WORTH))
		if off < best_w:
			best_w = off
			best = h
		if off < 0.25:
			break
	var worth := 0.0
	for c: int in best:
		hand.append(c)
		hand_from.append([-1, day, 0])
		worth += card_sell(home, c)
	gold = maxi(START_GOLD / 2, gold + roundi(START_WORTH - worth))
	var paired := false
	for i in hand.size():
		for j in range(i + 1, hand.size()):
			paired = paired or Cards.rank(hand[i]) == Cards.rank(hand[j])
	if near >= 0 and not paired:
		var pick := -1
		var pick_k := -1.0
		for c: int in hand:
			if Cards.rank(c) < 4 or Cards.rank(c) > 10:
				continue
			var k := float(card_sell(home, c)) / maxf(1.0, card_price(near, c))
			if k > pick_k:
				pick_k = k
				pick = c
		if pick < 0:
			pick = hand[0]
		var mate := Cards.make((Cards.suit(pick) + 1) % 4, Cards.rank(pick))
		var t: Array = tables[near]
		if t.size() >= table_size(near):
			stocks[near].append(t.pop_back())
		t.append(mate)
		table_day[near] = day
		first_port = near
	_sync()


func _start_hand_v1(home: int) -> void:
	var near := -1
	for p in Data.markets():
		if p == home:
			continue
		var same := Data.planet_system(p) == Data.planet_system(home) # (a port of the home system first; else the nearest, as for Corvel)
		var d := Data.planet_pos(p).distance_to(Data.planet_pos(home)) - (100000.0 if same else 0.0)
		if near < 0 or d < Data.planet_pos(near).distance_to(Data.planet_pos(home)) - (100000.0 if Data.planet_system(near) == Data.planet_system(home) else 0.0):
			near = p
	if near < 0:
		return
	# the match: a good the near port deals in, worth a pair, dearer at home than there
	var best := -1
	var best_v := -1.0
	for r in range(4, 11): # (any of 4-10: the match is laid on its table whatever the port stocks)
		var c := Cards.make(0, r)
		# (closest to START_RANK first, so the four sides' first sets are worth about the same; then the better margin)
		var k := float(card_sell(home, c)) / maxf(1.0, card_price(near, c))
		var v := -absf(log(maxf(1.0, card_sell(home, c)) / START_VALUE)) * 3.0 + (10.0 if k >= 1.0 else 0.0) + 0.1 * k + rng.randf() * 0.01 # (a margin first)
		if v > best_v:
			best_v = v
			best = r
	if best < 0: # (the near port deals in none of 4-10: its table still gets the match)
		best = START_RANK
	var s := maxi(Cards.suit_of_port(home), 0)
	var s2 := maxi(Cards.suit_of_port(near), 0)
	if s2 == s:
		s2 = (s + 1) % Cards.SUITS.size()
	hand.append(Cards.make(s, best))
	hand_from.append([-1, day, 0])
	hand.append(Cards.make(s2, 2)) # a Water to fill
	hand_from.append([-1, day, 0])
	var t: Array = tables[near]
	var mate := Cards.make(s2, best)
	if t.size() >= table_size(near):
		stocks[near].append(t.pop_back())
	t.append(mate)
	table_day[near] = day # (so it waits for the player)
	first_port = near
	_sync()


## Hand indices of the spice cards (consume_spice).
func burnable() -> Array:
	var out: Array = []
	for i in hand.size():
		if Cards.fuel_of(hand[i]) > 0.0:
			out.append(i)
	return out


func _sync() -> void:
	for g in cargo.size():
		cargo[g] = 0
		paid[g] = 0
	for i in hand.size():
		var g := Cards.good(hand[i])
		if g >= 0:
			cargo[g] += 1
			paid[g] += int(hand_from[i][2])


func _deal() -> void:
	var ports := Data.ports()
	var shown := 0
	for p in ports:
		shown += table_size(p)
	var base := 0
	for n in Cards.COPIES:
		base += int(n) * Cards.SUITS.size()
	var k := POOL_K * shown / float(base)
	for s in Cards.SUITS.size():
		for r in range(2, 15):
			var c := Cards.make(s, r)
			var n := maxi(1, roundi(int(Cards.COPIES[r - 2]) * k))
			var w := _home_weights(c, ports) # (the same for every copy of the card)
			for j in n:
				var at := _home_pick(w, ports)
				if Data.is_spice(Cards.good(c)) and _spice_world(at) and Data.spice_source(Cards.good(c)) != at and rng.randf() > SPICE_OTHER_K:
					continue # (a spice world's other spices only now and then: the rest are not in this run's deck)
				stocks[at].append(c)
	_treat_rng.seed = hash([rng.seed, "treats"])
	if TREATS_ON:
		for p in ports: # (a few of the cards dealt out carry a treatment, for good: Cards.treated)
			var share := TREAT_STATION if Data.is_station(p) else TREAT_PORT
			for j in stocks[p].size():
				if _treat_rng.randf() < share:
					stocks[p][j] = Cards.treated(stocks[p][j], TREAT_ODDS[_treat_rng.randi() % TREAT_ODDS.size()])
	for p in ports:
		table_day[p] = -float(p % RESTOCK_DAYS) # staggered, so ports don't all restock on one day
		_lay(p)


# Stations are ports of their own (the user, 2026-12-23: "The stations are their own shop, but max of 3"; Data.station).
# A station lays out at most STATION_TABLE cards in one row from its own back room, restocks like any port, keeps its
# own prices and want; its standing is its system's holder's (a waystation's nobody's, so its table is never shut to
# the wanted). The reason to stop (the coordinator's suggestion, tuned with tools/card_sim.gd): a crossroads, every
# suit alike and every good; the higher ranks and the spices a little likelier than on a planet's table; dearer to buy.
# Selling there is as at a port: the same sets, its own want, and a capital's station sways its system's war as its
# planets do (a waystation's sales sway nobody's). Trade only: no shipyard or ships pages, no orders posted there.
# Numbers Claude's.
const STATION_TABLE := 3
static var STATION_W := 0.04 # a card's weight toward a station's back room (any suit; a planet's own suit is 1)
static var STATION_HIGH := 0.5 # ... times 1 + this x (rank - 2) / 12: an Ace 1.5 times a 2's
static var STATION_SPICE := 2.0 # ... spices this much more again (elsewhere off their worlds they are 0.4)
static var STATION_BUY_K := 1.8 # cards cost this much more off a station's table (1.2-1.6 let the bot earn 16-30% more by day 150, short hops to a fresh table by every capital)
const STATION_ROW := {"cheap": [], "dear": []}


func _station_weight(c: int) -> float:
	var x := STATION_W * (1.0 + STATION_HIGH * float(Cards.rank(c) - 2) / 12.0)
	return x * (STATION_SPICE if Data.is_spice(Cards.good(c)) else 1.0)


func _spice_world(p: int) -> bool:
	return not Data.is_station(p) and bool(Data.PLANETS[p].get("spice", false))


## How many cards port p lays out: one plus its development and resources (Data.port_dev, port_res), 3 to 6.
static func table_size(p: int) -> int:
	if Data.is_station(p):
		return mini(STATION_TABLE, TABLE_MAX)
	return clampi(1 + Data.port_dev(p) + Data.port_res(p), mini(3, TABLE_MAX), TABLE_MAX) # at most 6 (the user: "6 should just be the max, depends on the development and resources of the planet")


## A port for card c: one that deals in its good, mostly of its own suit.
func _home_for(c: int, ports: Array) -> int:
	return _home_pick(_home_weights(c, ports), ports)


func _home_weights(c: int, ports: Array) -> PackedFloat64Array: # (one a port, then their sum)
	var g := Cards.good(c)
	var w := PackedFloat64Array()
	var tot := 0.0
	for p in ports:
		var x := 0.0
		if Data.sells(p, g) or g == Data.SPICE: # (Ochre, the common fuel, at every port)
			var s := Cards.suit_of_port(p)
			x = NOBODY_SUIT if s < 0 else (OWN_SUIT if s == Cards.suit(c) else OTHER_SUIT)
			if Data.is_spice(g) and _spice_world(p):
				# a spice world: only its holder's suit; its own spice most, the other three now and then
				x = 0.0 if s != Cards.suit(c) else x * (SPICE_HOME_K if Data.spice_source(g) == p else SPICE_OTHER_K)
			elif Data.is_spice(g):
				x *= OCHRE_ELSE_K if g == Data.SPICE else SPICE_ELSE_K # elsewhere spices turn up rarely (Ochre, the common fuel, less so)
			if contested_by(Data.planet_system(p)) == Cards.suit(c):
				x = maxf(x, OWN_SUIT * 0.6) # contested: the rival's suit comes in too
			if Data.is_station(p):
				x = _station_weight(c)
		w.append(x)
		tot += x
	w.append(tot)
	return w


func _home_pick(w: PackedFloat64Array, ports: Array) -> int:
	var tot := w[ports.size()]
	if tot <= 0.0:
		return ports[rng.randi() % ports.size()]
	var r := rng.randf() * tot
	for i in ports.size():
		r -= w[i]
		if r <= 0.0:
			return ports[i]
	return ports[-1]


## Lays out a fresh table at port p from its back room: up to table_size cards, no two of a rank and no ready run
## where it can help it (a set is something you put together, not something you buy whole).
func _lay(p: int) -> void:
	var st: Array = stocks[p]
	st.append_array(tables[p])
	tables[p] = []
	for i in st.size():
		var j := rng.randi_range(i, st.size() - 1)
		var t = st[i]
		st[i] = st[j]
		st[j] = t
	var n := mini(maxi(1, table_size(p) - rep_table_cut(p)), st.size())
	var t: Array = []
	for pass_ in 2:
		var i := 0
		while i < st.size() and t.size() < n:
			var c: int = st[i]
			var h := Cards.completes(t, c)
			if h == "" or (pass_ == 1 and h != "three"):
				t.append(c)
				st.remove_at(i)
			else:
				i += 1
	tables[p] = t
	used[p] = {}
	table_day[p] = day


func _restock() -> void:
	var ports := Data.ports()
	var planets := Data.markets() # (back rooms pass cards on to planets only: a station keeps what is dealt or sold to it)
	for p in ports:
		if p == first_port and day < FIRST_HOLD_DAYS:
			pass # the first hand's match waits until the player deals there (approve)
		elif day - table_day[p] >= RESTOCK_DAYS:
			_lay(p)
		if not stocks[p].is_empty() and rng.randf() < DRIFT:
			var c: int = stocks[p].pop_at(rng.randi() % stocks[p].size())
			var to := planets[rng.randi() % planets.size()]
			for tries in 6:
				if Data.sells(to, Cards.good(c)) and to != p:
					break
				to = planets[rng.randi() % planets.size()]
			stocks[to].append(c)


# ---------------------------------------------------------------- the old goods calls (one card of a good at a time)
# Kept so screens and tools written for goods still work while they move to cards: buy and sell pick a card of the
# good (the cheapest on the table, the cheapest in the hand), quote_deal / trade_deal map counts per good onto quote.

func buy(p: int, g: int) -> bool:
	var i := _table_card(p, g, [])
	return i >= 0 and approve(p, [i], [])


func sell(p: int, g: int) -> bool:
	var i := _hand_card(p, g, [])
	return i >= 0 and approve(p, [], [i])


func _table_card(p: int, g: int, skip: Array) -> int:
	var best := -1
	for i in tables[p].size():
		var c: int = tables[p][i]
		if Cards.good(c) == g and not skip.has(i) and (best < 0 or card_price(p, c) < card_price(p, tables[p][best])):
			best = i
	return best


func _hand_card(p: int, g: int, skip: Array) -> int:
	for i in hand.size():
		if Cards.good(hand[i]) == g and not skip.has(i) and can_sell_here(p, i):
			return i
	return -1


## pending[g] > 0 buys that many cards of good g off the table, < 0 sells that many from the hand.
func _pending_cards(p: int, pending: Array) -> Array:
	var take: Array = []
	var give: Array = []
	var short := false
	for g in pending.size():
		for k in maxi(0, int(pending[g])):
			var i := _table_card(p, g, take)
			if i < 0:
				short = true
				break
			take.append(i)
		for k in maxi(0, -int(pending[g])):
			var i := _hand_card(p, g, give)
			if i < 0:
				short = true
				break
			give.append(i)
	return [take, give, short]


func quote_deal(p: int, pending: Array) -> Dictionary:
	var tg := _pending_cards(p, pending)
	var q := quote(p, tg[0], tg[1])
	return {"pay": -int(q.net), "gold": q.gold, "space": q.space, "gold_ok": int(q.gold) >= 0 and not tg[2],
		"space_ok": int(q.space) >= 0, "any": pending.any(func(n: int) -> bool: return n != 0), "cards": q}


func trade_deal(p: int, pending: Array) -> bool:
	var tg := _pending_cards(p, pending)
	if tg[2]:
		return false
	return approve(p, tg[0], tg[1])


func buy_max(p: int, g: int) -> void:
	while buy(p, g):
		pass


func sell_all(p: int, g: int) -> void:
	while sell(p, g):
		pass


## Puts q cards of good g into the hand (traders, wrecks): its rank, a random suit. Returns how many fitted.
func add_cargo(g: int, q: int, cost_each: int) -> int:
	var n := mini(q, space())
	var r := Cards.rank_of_good(g)
	if n <= 0 or r < 0:
		return 0
	for k in n:
		hand.append(Cards.make(rng.randi() % Cards.SUITS.size(), r))
		hand_from.append([-1, day, cost_each])
	_sync()
	return n


## Takes every card of good g out of the hand (a trader bought them all).
func drop_good(g: int) -> void:
	for i in range(hand.size() - 1, -1, -1):
		if Cards.good(hand[i]) == g:
			hand.remove_at(i)
			hand_from.remove_at(i)
	_sync()


func lose_cargo() -> void:
	hand.clear()
	hand_from.clear()
	_sync()


## RETIRED 2026-12-26 with upgrade() (the user: "the only way to upgrade should be those parts"): nothing in the game
## buys levels any more, ship parts took their place (Cards.PARTS "ship"). `levels` still counts wherever it is not 0
## (a run begun before, the tools), so nothing bought is lost.
func upgrade_cost(k: String) -> int:
	var lvl := int(levels[k])
	var costs: Array = Data.UPGRADE_COSTS[k]
	if lvl >= costs.size():
		return -1
	return int(costs[lvl])


func upgrade(k: String) -> bool:
	var c := upgrade_cost(k)
	if c < 0 or gold < c:
		return false
	gold -= c
	levels[k] = int(levels[k]) + 1
	if k == "shield":
		shield += SHIELD_STEP * (SHIELD_BUILD_K if my_trait() == "build" else 1.0)
	return true


## What changing to hull h costs: its price less the trade-in of the hull you fly now.
func hull_cost(h: int) -> int:
	var back := roundi(Data.hull_stat(kind, "price") * Data.TRADE_IN)
	return maxi(0, roundi(Data.hull_stat(h, "price") * (BUILD_PART_K if my_trait() == "build" else 1.0)) - back) # (Karst: ships as cheap as parts)


func can_change_hull(h: int) -> bool:
	return h != kind and gold >= hull_cost(h) and cargo_count() <= hull_capacity(h)


## Changes hull: keeps cargo (it must fit) and upgrades; the shield comes up full.
func change_hull(h: int) -> bool:
	if not can_change_hull(h):
		return false
	gold -= hull_cost(h)
	kind = h
	shield = shield_max()
	fuel = minf(fuel, fuel_max())
	wing = Data.hull_bay(h) # a new hull comes with its full wing
	return true


## Replaces lost fighters at a port, as many as the gold pays for (Data.FIGHTER cost each). Returns the gold spent.
func restock() -> int:
	var each := int(Data.FIGHTER["cost"])
	var n := mini(Data.hull_bay(kind) - wing, gold / maxi(each, 1))
	if n <= 0:
		return 0
	wing += n
	gold -= n * each
	return n * each


# ---------------------------------------------------------------- fuel (its own tank)

## The tank's size: the hull's own plus the tank upgrades.
func fuel_max() -> float:
	return float(Data.hull_stat(kind, "tank") + Data.TANK_STEP * int(levels["tank"])) + ship_bonus("tank")


## Burns fuel for delta seconds of flight (Data.burn). Returns true while there is any left.
func burn(delta: float, speed_share: float, folding: bool, fighters: int) -> bool:
	fuel = maxf(0.0, fuel - Data.burn(speed_share, folding, kind, fighters) * delta * (VAEL_FUEL_K if my_trait() == "fuel" else 1.0))
	return fuel > 0.0


func dry() -> bool:
	return fuel <= 0.0


## How much the tank can still take, fractions included (a tank at 9.4 of 10 still gets topped up).
func fuel_gap() -> float:
	return maxf(0.0, fuel_max() - fuel)


## Fuel is bought in the common spice's price at that port (dearer far from the spice worlds).
func fuel_grade(_p: int) -> int:
	return Data.SPICE


## Gold for one tank unit at port p.
func fuel_unit(p: int) -> int:
	return maxi(1, roundi(price(p, Data.SPICE) * FUEL_BASE / Data.good_base(Data.SPICE) * (VAEL_FUEL_K if my_trait() == "fuel" else 1.0)))


## What filling the tank at port p would cost.
func fill_cost(_p: int) -> int:
	return 0


## Would a fill at port p put anything in the tank?
func can_fill(_p: int) -> bool:
	return false


## Retired 2026-12-23 (the user: "you should have to consume spice cards to fill it up"): gold buys no fuel. These
## stay so old callers read "nothing to fill" (0, false); `_fill` below is kept, unused.
func fill(_p: int) -> int:
	return 0


func _fill(p: int, apply: bool) -> Dictionary:
	var unit := fuel_unit(p)
	var want := fuel_gap()
	if want < 0.01:
		return {"n": 0, "cost": 0, "gain": 0.0}
	var afford := float(gold) / maxf(1.0, unit)
	var gain := minf(want, afford)
	var cost := ceili(gain * unit)
	if apply:
		fuel = minf(fuel_max(), fuel + gain)
		if fuel_gap() < 0.01:
			fuel = fuel_max()
		gold -= cost
	return {"n": ceili(gain), "cost": cost, "gain": gain}


## What a tow to a port costs (dry or wrecked out there): a base and a share of the distance.
func tow_cost(dist: float) -> int:
	return 120 + roundi(dist * 0.08)


## Retired with the hull (the user, 2026-12-23: "I think you should only have a shield gauge its just about protecting
## the cards, if you get hit without shields thats it"): nothing to repair; docking tops the shield up for free.
func repair_cost() -> int:
	return 0


func repair() -> void:
	shield = shield_max()


func cargo_value() -> int:
	var v := 0.0
	for c in hand:
		v += Cards.base_value(c)
	return roundi(v)


func net_worth() -> int:
	return gold + cargo_value() + roundi(fuel * FUEL_BASE) + roundi(Data.hull_stat(kind, "price") * Data.TRADE_IN)


func advance(days: float) -> void:
	day += days
	while floori(day) > _whole:
		_whole += 1
		_tick_markets()
		_restock()
		if traders != null:
			traders.tick()
		_tick_demands()
		_tick_territory()
		_tick_rep()
		_tick_wanted()


func _tick_markets() -> void:
	for p in factors.size():
		var row: Array = factors[p]
		for g in row.size():
			row[g] = clampf(lerpf(row[g], 1.0, 0.05) * (1.0 + rng.randf_range(-0.04, 0.04)), 0.4, 2.5)
	for g in mood.size():
		mood[g] = clampf(lerpf(mood[g], 1.0, MOOD_PULL) * (1.0 + rng.randf_range(-MOOD_STEP, MOOD_STEP)), 0.65, 1.5)
	if history != null:
		history.record(self)


func over() -> bool:
	return ended or day >= days_total + 1


# ---------------------------------------------------------------- piracy and the books of loose cards
# The user (2026-12-23): "You should be able to shoot other ships such as traders, if you kill them you can steal the
# cards, but shooting the cards destroys them as well (if you get their shields down)", then "It should effect
# reputation (if detected eg in controlled space or seen by nearby ships) and yes pirates and patrols should attack
# this way was well, but the pirates shouldn't try to destroy your cargo just steal it". The fighting and what is seen
# are the flight's (Lanes, Traffic); these are the books and what a deed means. Every card is always somewhere: a
# table, a back room, a hand (yours, a trader's), a book (a pirate's hold, a wreck, cards drifting), or destroyed for
# good (`destroyed`). Numbers Claude's.
const SHIELD_PER_HULL := 0.5 # a ship's base shield: this share of its hull row (Drifter 50, Barge and Regent 100)
const SHIELD_STEP := 25.0 # per shield level (Data.UPGRADE_COSTS "shield")
const SHIELD_BUILD_K := 1.2 # Karst: shields 20% stronger
const SHIELD_REGEN := 4.0 # shield points a second, recharging out of fire (the flight waits SHIELD_WAIT first)
const SHIELD_REGEN_STEP := 1.5 # ... more per shield level
const SHIELD_WAIT := 3.0
const END_ON_DOWN := false # true: shot down with the shield gone ends the run there and scores it (the other choice put to the user)
const DOWN_GOLD := 250 # downed and towed, you keep at least this much gold
const DOWN_CARDS := 2 # ... and are given this many cheap cards from the port's back room if your hand is gone
const WANTED_FALL := 0.04 # wanted level a day, toward 0
const WANTED_ACT := {"fire": 0.5, "kill": 1.5, "convoy": 2.0} # wanted level a seen deed adds with the victim's side
const REP_ACT := {"fire": -6.0, "kill": -18.0, "convoy": -25.0} # standing a seen deed costs with the victim's side
const OWN_SIDE_K := 2.0 # ... twice that against your own side, and its perks stop for PERKS_OFF days
const PERKS_OFF := 20.0
const RIVAL_GLAD := 3.0 # the victim's chief rival is this much pleased by a seen kill
const FINE_PER := 350 # gold to pay off a wanted level at one of that side's ports (or a bounty at any port)
const CONVOY_PUSH := 0.06 # a convoy of a side killed in a contested system pushes against that side there
var shield := 50.0 # (the flight runs it; RunState keeps it so a dock or a save sees it)
var ended := false # the run ended early (END_ON_DOWN)
var wanted_by := [0.0, 0.0, 0.0, 0.0] # per faction: 0 none; at 1 its tables are shut to you, at 2 its patrols attack
var bounty := 0.0 # for free traders' deaths: bounty hunters (Traffic) come for you from 1
var kills := 0 # traders and convoy ships you killed (for the end title)
var destroyed := 0 # cards destroyed for good (shot, burned)
var books := {} # id -> {"kind": "pirate" / "wreck" / "drift", "cards": [...], "from": faction marked stolen (-1 clean)}
var _book_next := 1
var _perks_off_until := -1.0


## Your side's trait, unless robbing your own side stopped its perks for a while.
func my_trait() -> String:
	return "" if day < _perks_off_until else trait_of(side)


func shield_max() -> float:
	return (Data.hull_stat(kind, "hull") * SHIELD_PER_HULL + SHIELD_STEP * int(levels.get("shield", 0)) + ship_bonus("shield")) * (SHIELD_BUILD_K if my_trait() == "build" else 1.0)


func shield_regen() -> float:
	return SHIELD_REGEN + SHIELD_REGEN_STEP * int(levels.get("shield", 0)) + ship_bonus("regen")


## Hit with the shield down (the user: "if you get hit without shields thats it"). by "pirate" (the hand goes to
## their book: they own it until killed or they sell) or anything else (the hand burns). Unless END_ON_DOWN ends the
## run, you are towed to port p (its cost, never below DOWN_GOLD left) and, with no cards left, given DOWN_CARDS cheap
## ones from its back room (none made). Returns {"book": pirate book id or -1, "lost": cards, "tow": gold paid, "given": cards}.
func downed(by: String, p: int, dist := 0.0) -> Dictionary:
	var lost: Array = hand.duplicate()
	var book := -1
	if by == "pirate":
		book = book_new("pirate", lost)
	else:
		destroyed += lost.size()
	hand.clear()
	hand_from.clear()
	if END_ON_DOWN:
		ended = true
		_sync()
		return {"book": book, "lost": lost, "tow": 0, "given": []}
	var tow := clampi(tow_cost(dist), 0, maxi(0, gold - DOWN_GOLD))
	gold = maxi(gold - tow, DOWN_GOLD)
	var given: Array = []
	var room: Array = stocks[p]
	for k in DOWN_CARDS:
		var best := -1
		for j in room.size():
			if not Cards.is_joker(int(room[j])) and (best < 0 or Cards.rank(int(room[j])) < Cards.rank(int(room[best]))):
				best = j
		if best >= 0:
			var c: int = room.pop_at(best)
			hand.append(c)
			hand_from.append([p, day, 0])
			given.append(c)
	fuel = maxf(fuel, fuel_max() * 0.25) # (a quarter tank; dry only means slow anyway)
	if fuel_mix.is_empty():
		fuel_mix = {Data.SPICE: 1.0}
	shield = shield_max()
	_sync()
	return {"book": book, "lost": lost, "tow": tow, "given": given}


## A deed against a ship of faction f (-1 a free trader): "fire" (shot at it), "kill" (destroyed a trader), "convoy"
## (destroyed a convoy or patrol ship), at system s (-1 open space). Only a seen deed costs standing, raises the wanted
## level or bounty and marks the loot; the flight decides what was seen (faction space, a ship in sight, the
## victim's call getting out). Returns whether loot from it is marked stolen.
func act(f: int, what: String, seen: bool, s := -1) -> bool:
	if what in ["kill", "convoy"]:
		kills += 1
	if what == "convoy" and f >= 0 and s >= 0 and territory.has(s):
		var t: Dictionary = territory[s]
		if contested_by(s) >= 0 or int(t.rival) >= 0:
			if int(t.f) == f:
				t.gain = float(t.gain) + CONVOY_PUSH
			else:
				t.push[f] = maxf(0.0, float(t.push[f]) - CONVOY_PUSH)
	if seen and s >= 0 and Data.imperial_system(s):
		bounty += 0.5 # (seen in the Emperor's space: imperial law puts a price on you too)
	if not seen:
		return false
	if f < 0:
		bounty += float(WANTED_ACT.get(what, 0.5))
		return false
	var k := OWN_SIDE_K if f == side else 1.0
	rep_event(f, float(REP_ACT.get(what, -6.0)) * k, {"fire": "Fired on our ships", "kill": "Killed one of our traders",
		"convoy": "Destroyed our convoy"}.get(what, "Attacked us"))
	wanted_by[f] = minf(5.0, float(wanted_by[f]) + float(WANTED_ACT.get(what, 0.5)) * k)
	if f == side and what != "fire":
		_perks_off_until = day + PERKS_OFF
	if what != "fire":
		var r := _chief_rival(f)
		if r >= 0 and r != f:
			rep_event(r, RIVAL_GLAD, "")
	return true


## The faction pressing f hardest (most systems where it is f's rival), else -1.
func _chief_rival(f: int) -> int:
	var n := [0, 0, 0, 0]
	for s in territory:
		var t: Dictionary = territory[s]
		if int(t.f) == f and int(t.rival) >= 0:
			n[int(t.rival)] += 1
	var best := -1
	for g in 4:
		if g != f and int(n[g]) > 0 and (best < 0 or int(n[g]) > int(n[best])):
			best = g
	return best


func wanted_step(f: int) -> int:
	return floori(float(wanted_by[f])) if f >= 0 else floori(bounty)


func fine(f: int) -> int:
	return ceili(float(wanted_by[f]) if f >= 0 else bounty) * FINE_PER


## Pay off a wanted level at port p (one of f's ports; a bounty, f = -1, at any port).
func pay_fine(f: int, p: int) -> bool:
	var c := fine(f)
	if c <= 0 or gold < c or (f >= 0 and Data.planet_faction(p) != f):
		return false
	gold -= c
	if f >= 0:
		wanted_by[f] = 0.0
	else:
		bounty = 0.0
	return true


func _tick_wanted() -> void:
	for f in 4:
		wanted_by[f] = maxf(0.0, float(wanted_by[f]) - WANTED_FALL)
	bounty = maxf(0.0, bounty - WANTED_FALL)


## Hand indices faction f's patrols take: jokers, and cards marked stolen from f.
func contraband_for(f: int) -> Array:
	var out: Array = []
	for i in hand.size():
		if Cards.is_joker(hand[i]) or (hand_from[i].size() > 3 and int(hand_from[i][3]) == f):
			out.append(i)
	return out


# -- books: cards out of every hand and port for a while

## Opens a book of loose cards ("pirate" a pirate ship's hold, "wreck", "drift"); from = the side they are marked
## stolen from (-1 clean). Returns its id.
func book_new(kind: String, cards: Array, from := -1) -> int:
	var id := _book_next
	_book_next += 1
	books[id] = {"kind": kind, "cards": cards.duplicate(), "from": from}
	return id


func book_cards(id: int) -> Array:
	return books[id].cards if books.has(id) else []


## The player scoops or takes card j of book id (all with j = -1) into the hand, as far as the hold allows.
## Marked loot keeps its mark (contraband with that side's patrols until sold). Returns the cards taken.
func book_take(id: int, j := -1) -> Array:
	if not books.has(id):
		return []
	var b: Dictionary = books[id]
	var got: Array = []
	var idx: Array = range(b.cards.size()) if j < 0 else [j]
	idx.reverse()
	for k: int in idx:
		if space() <= 0 or k >= b.cards.size():
			continue
		var c: int = b.cards[k]
		b.cards.remove_at(k)
		hand.append(c)
		hand_from.append([-1, day, 0, int(b.from)])
		got.append(c)
	if b.cards.is_empty():
		books.erase(id)
	_sync()
	return got


func book_add(id: int, cards: Array) -> void:
	if books.has(id):
		books[id].cards.append_array(cards)


## Cards destroyed for good: shot off a towed hand, burned in a book (j = -1: all of it).
func book_burn(id: int, j := -1) -> int:
	if not books.has(id):
		return 0
	var b: Dictionary = books[id]
	var n: int = b.cards.size() if j < 0 else 1
	if j < 0:
		b.cards.clear()
	elif j < b.cards.size():
		b.cards.remove_at(j)
	else:
		n = 0
	destroyed += n
	if b.cards.is_empty():
		books.erase(id)
	return n


## A book ends: what is left goes to port p's back room (a wreck drifting in, a pirate selling at a lawless port).
func book_close(id: int, p: int) -> void:
	if not books.has(id):
		return
	stocks[p].append_array(books[id].cards)
	books.erase(id)


## Your hand card k leaves in flight: "burn" (a stray shot: destroyed for good) or "cut" (cut loose and towed off by
## pirates: put it in their book with book_add). Returns the card (-1 none).
func lose_hand_card(k: int, how: String) -> int:
	if k < 0 or k >= hand.size():
		return -1
	var c := hand[k]
	hand.remove_at(k)
	hand_from.remove_at(k)
	if how == "burn":
		destroyed += 1
	_sync()
	return c


## A pirate band's own small hand, taken from lawless ports' back rooms (nobody's systems), so no card is made.
## Returns its book id.
func pirate_hand(n: int) -> int:
	var cards: Array = []
	var ports := Data.markets()
	for tries in n * 6:
		if cards.size() >= n:
			break
		var p: int = ports[rng.randi() % ports.size()]
		if Data.planet_faction(p) < 0 and not stocks[p].is_empty():
			cards.append(stocks[p].pop_at(rng.randi() % stocks[p].size()))
	return book_new("pirate", cards)


## A port where pirates sell: nobody's (the Emperor's Sol and Corith count as lawful).
static func lawless_port(near: Vector3) -> int:
	var best := -1
	for p in Data.markets():
		if Data.planet_faction(p) >= 0 or Data.imperial_system(Data.planet_system(p)):
			continue
		if best < 0 or Data.planet_pos(p).distance_to(near) < Data.planet_pos(best).distance_to(near):
			best = p
	return best


## Every card in the galaxy now (for checks): tables, back rooms, your hand, traders', books, and destroyed.
func card_total() -> int:
	var n := hand.size() + destroyed
	for p in tables.size():
		n += tables[p].size() + stocks[p].size()
	if traders != null:
		for t: Dictionary in traders.list:
			n += t.hand.size()
	for id in books:
		n += books[id].cards.size()
	return n
