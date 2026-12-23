class_name RunState
extends RefCounted
## One run: money, the hold (a hand of cards, Cards), hull, upgrades, days, and every port's market: its prices per
## good (each card's price is its good's price scaled by the card's worth) and its table of cards.

const DAYS := 150
const START_GOLD := 650
const STEP := 1.025 # each card bought raises its good's price there by this much; each sold lowers it
const CARD_STEP := 1.06 # a card is a lot of crates, so each one bought or sold moves its good's price there this much
const MOOD_STEP := 0.035 # a good's galaxy-wide drift: up to this share a day ...
const MOOD_PULL := 0.03 # ... pulled back toward 1 by this share a day (so it wanders, typically 8% off and at times 20%, over weeks)
# cards (Claude's picks, tuned with tools/card_sim.gd)
const BUY_K := 1.05 # a card costs its sale value at that port x this (the goods market had no spread)
const POOL_K := 2.2 # cards in the galaxy per card laid out on the ports' tables
const RESTOCK_DAYS := 3 # a port lays out a fresh table this often
const DRIFT := 0.35 # chance a day that a port passes a hidden card to another port that deals in its good
const OWN_SUIT := 1.0 # where a card is dealt: ports of its own suit (its faction) ...
const OTHER_SUIT := 0.12 # ... and now and then another's
const NOBODY_SUIT := 0.3 # ... and at nobody's ports (throne, Sol, unclaimed) any suit alike: the places to match pairs
const HOLD_STEP := 1 # cards per hold upgrade
const FUEL_BASE := 60.0 # a tank unit at the common spice's base price (was 140, priced for 20-crate holds; cut for
# hands of cards so a small early hand still pays its trip)
const LEAN_POW := 0.5 # cards feel a port's cheap or dear lean to this power (cheap 0.55 -> 0.74, dear 1.75 -> 1.32), so the
# best neighbour route is about 3x with sets, not 5.5x
## The hold in cards per hull (the coordinator's "about 8 for the Drifter up to 16 to 20 for the Barge").
const HOLD_CARDS := {"Drifter": 8, "Mantle": 12, "Lancer": 10, "Barge": 18, "Wheel": 20, "Veil": 8, "Regent": 14}

var gold := START_GOLD
var day := 1.0
var hull := 100.0
var hand: Array[int] = [] # the hold: card ids (Cards)
var hand_from: Array = [] # per hand card: [port bought at (-1 none), day, gold paid]
var cargo: Array[int] = [] # per good: cards of it in the hand (kept in step by _sync, for readers by good)
var paid: Array[int] = [] # per good: total paid for those cards
var kind := 0 # which hull (Data.HULLS)
var levels := {"hold": 0, "hull": 0, "engine": 0, "guns": 0, "tank": 0}
var fuel := 0.0 # the tank (refilled with gold at any port, or a spice card burnt)
var factors: Array = [] # per planet, per good: supply and demand drift round 1.0
var visited: Array[bool] = []
# per good, the galaxy-wide demand: a slow drift shared by every port, so goods trend up and down across the galaxy
# (each port's own factor alone averages out flat over sixty ports). Claude's pick, 2026-12-22, for the market panel
var mood: Array[float] = []
var history: MarketHistory # every port's price a day, for the market panel (made in _init with a real past)
var tables: Array = [] # per planet: card ids laid out
var stocks: Array = [] # per planet: card ids in the back room
var table_day: Array[float] = []
var sated_until: Array[float] = [] # per planet: its want pays again from this day
var wing := 0 # fighters aboard or out (not lost); a lost one is replaced at a port (restock)
var parts: Array[String] = [] # fitted ship parts (Cards.PARTS ids), at most part_slots()
var demands: Array = [] # open great-house demands: {faction (-1 the throne), port, need, by, prize}
var met: Array = [] # demands met: {faction, day, prize}
var posted := 0 # demands posted this run
var _next_demand := 2.0
var first_port := -1 # where the first hand's match waits (_start_hand); the game sets the first course there
const FIRST_HOLD_DAYS := 15.0 # ... held there this long at most
var rng := RandomNumberGenerator.new()
var _whole := 1


func _init(seed_ := 0) -> void:
	if seed_ == 0:
		rng.randomize()
	else:
		rng.seed = seed_
	wing = Data.hull_bay(kind)
	fuel = fuel_max()
	for g in Data.GOODS.size():
		cargo.append(0)
		paid.append(0)
	for p in Data.PLANETS.size():
		var f: Array[float] = []
		for g in Data.GOODS.size():
			f.append(rng.randf_range(0.85, 1.15))
		factors.append(f)
		visited.append(false)
		tables.append([])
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
	_start_hand(0)


func capacity() -> int:
	return hull_capacity(kind)


## Hold size in cards hull h would have with the upgrades you own.
func hull_capacity(h: int) -> int:
	return int(HOLD_CARDS.get(String(Data.HULLS[h]["name"]), 8)) + HOLD_STEP * int(levels["hold"])


func cargo_count() -> int:
	return hand.size()


func space() -> int:
	return capacity() - hand.size()


func max_hull() -> float:
	return Data.hull_stat(kind, "hull") + 40.0 * int(levels["hull"])


func max_speed() -> float:
	return Data.hull_stat(kind, "speed") + 9.0 * int(levels["engine"])


func gun_damage() -> float:
	return Data.hull_stat(kind, "guns") + 6.0 * int(levels["guns"])


func fire_interval() -> float:
	return 0.32 - 0.04 * int(levels["guns"])


## A good's price at port p (its lean there, drift and mood): the market panel's graphs, and every card of the good
## is priced from it.
func price(p: int, g: int) -> int:
	var d: Dictionary = Data.PLANETS[p]
	var m := 1.0
	if Data.is_spice(g): # each grade cheap only on its own spice world, dearer the further from it (Data.spice_markup)
		m = Data.spice_markup(p, g)
	elif (d["cheap"] as Array).has(g):
		m = 0.55
	elif (d["dear"] as Array).has(g):
		m = 1.75
	return maxi(1, roundi(Data.good_base(g) * m * float(factors[p][g]) * mood[g]))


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
	return maxi(1, roundi(b * pow(float(price(p, g)) / b, LEAN_POW) * Cards.LOT))


## What card c costs off port p's table.
func card_price(p: int, c: int) -> int:
	return maxi(1, roundi(card_sell(p, c) * BUY_K * (Cards.HAGGLE_K if parts.has("haggler") else 1.0)))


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


## A deal at port p: take = indices into its table, give = indices into the hand. Returns {net (+ you get), sale,
## cost, melds: [{cards (hand indices), kind, base, mult, gold, wanted, steps}], wanted (the want used), gold and
## space after, ok, why ("" / "gold" / "space" / "here" / "empty")}.
func quote(p: int, take: Array, give: Array) -> Dictionary:
	var cs: Array = []
	var vals: Array = []
	var why := ""
	for i in give:
		cs.append(hand[i])
		vals.append(card_sell(p, hand[i]))
		if not can_sell_here(p, i):
			why = "here"
	var part := Cards.partition(cs, vals, want_now(p), mods())
	var wanted := false
	for m: Dictionary in part.melds:
		var idx: Array = []
		for k in m.cards:
			idx.append(give[k])
		m.cards = idx
		wanted = wanted or bool(m.wanted)
	var cost := 0
	for i in take:
		cost += card_price(p, tables[p][i])
	var sale := int(part.gold)
	var dem := _demand_met(p, part.melds)
	var prize := int(demands[dem].prize) if dem >= 0 else 0
	var gold_after := gold + sale + prize - cost
	var space_after := space() + give.size() - take.size()
	if why == "":
		if take.is_empty() and give.is_empty():
			why = "empty"
		elif space_after < 0:
			why = "space"
		elif gold_after < 0:
			why = "gold"
	return {"net": sale + prize - cost, "sale": sale, "cost": cost, "melds": part.melds, "wanted": wanted,
		"demand": dem, "prize": prize,
		"gold": gold_after, "space": space_after, "ok": why == "", "why": why}


## Does a whole deal (quote) or nothing. Sold cards go to the port's back room, bought ones into the hand.
func approve(p: int, take: Array, give: Array) -> bool:
	var q := quote(p, take, give)
	if not q.ok:
		return false
	if p == first_port:
		first_port = -1
	gold = int(q.gold)
	if q.wanted:
		sated_until[p] = day + Cards.SATED_DAYS
	for m: Dictionary in q.melds:
		if String(m.kind) != "single":
			var su := -1
			for k in m.cards:
				if not Cards.is_joker(hand[k]):
					su = Cards.suit(hand[k]) if su == -1 or su == Cards.suit(hand[k]) else -3
			if su >= 0:
				_deed(p, su, TERR_DEED)
	if int(q.demand) >= 0:
		var d: Dictionary = demands[int(q.demand)]
		_deed(p, int(d.faction), TERR_DEMAND)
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
	_sync()
	return true


## Burns a spice card (J, Q, K) from the hand into the tank, only when the player chooses (the user's "Spice should
## work as gas for ships"; never by itself). Returns the tank units added (0: not a spice card, or the tank is full).
func burn_card(i: int) -> float:
	if i < 0 or i >= hand.size():
		return 0.0
	var f := Cards.fuel_of(hand[i]) * (Cards.FEEDER_K if parts.has("feeder") else 1.0)
	if f <= 0.0 or fuel_gap() < 0.01:
		return 0.0
	var add := minf(f, fuel_gap())
	fuel += add
	hand.remove_at(i)
	hand_from.remove_at(i)
	_sync()
	return add


# ---------------------------------------------------------------- ship parts (Cards.PARTS)

## Part slots by hull (Claude's picks).
const PART_SLOTS := {"Drifter": 2, "Veil": 3, "Lancer": 3, "Mantle": 3, "Barge": 4, "Wheel": 4, "Regent": 5}
const OFFER_DAYS := 12 # a port's parts on offer change this often
const PART_BACK := 0.5 # a part sells back for this share of its price


func part_slots() -> int:
	return int(PART_SLOTS.get(String(Data.HULLS[kind]["name"]), 2))


## The parts port p offers now: as many as its development (0-3), from the tiers it reaches (tier <= dev, at least
## 1), charters only in their faction's space, changing every OFFER_DAYS. The same for a seed, port and period.
func offers(p: int) -> Array[String]:
	var out: Array[String] = []
	var dev := Data.port_dev(p)
	if dev <= 0:
		return out
	var pool: Array[String] = []
	for id: String in Cards.PARTS:
		var row: Dictionary = Cards.PARTS[id]
		if int(row.tier) > maxi(dev, 1):
			continue
		if row.has("faction") and Data.planet_faction(p) != int(row.faction):
			continue
		pool.append(id)
	var r := RandomNumberGenerator.new()
	r.seed = hash([rng.seed, p, int(day) / OFFER_DAYS])
	for k in mini(dev, pool.size()):
		out.append(pool.pop_at(r.randi() % pool.size()))
	return out


func can_buy_part(p: int, id: String) -> bool:
	return offers(p).has(id) and not parts.has(id) and parts.size() < part_slots() and gold >= int(Cards.PARTS[id].price)


func buy_part(p: int, id: String) -> bool:
	if not can_buy_part(p, id):
		return false
	gold -= int(Cards.PARTS[id].price)
	parts.append(id)
	return true


## Sells a fitted part back (any port) for PART_BACK of its price. Returns the gold.
func sell_part(id: String) -> int:
	if not parts.has(id):
		return 0
	parts.erase(id)
	var back := roundi(int(Cards.PARTS[id].price) * PART_BACK)
	gold += back
	return back


## The fitted parts as Cards.meld reads them.
func mods() -> Dictionary:
	var m := {}
	var charters: Array = []
	for id in parts:
		match id:
			"fence":
				m.fence = Cards.FENCE_K
			"broker":
				m.broker = Cards.BROKER_ADD
			"berths":
				m.berths = Cards.BERTH_ADD * space()
			"patron":
				m.patron = Cards.PATRON_K
			"wheel", "collector", "mirror", "mill", "reliquary":
				m[id] = true
			_:
				if id.begins_with("charter_"):
					charters.append(int(id.substr(8)))
	if not charters.is_empty():
		m.charters = charters
	return m


# ---------------------------------------------------------------- great-house demands
# The four factions and the throne post demands: a set of a kind sold at any port the poster holds before a day,
# for a prize that grows with the day: the goal a player flies toward (the coordinator, 2026-12-23: met "far more
# often"). So: plain kinds early (a need's "from" day), a new one usually built on what the hand already holds (a
# pair of a good in it, a flush of its strongest suit), taken at any port of the poster's systems (the throne: Corith),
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
	var name_ := "Corith" if f < 0 else String(Data.FACTIONS[f]["name"])
	var best := -1
	for p in Data.markets():
		if Data.system_name(Data.planet_system(p)) == name_ and (best < 0 or Data.port_dev(p) > Data.port_dev(best)):
			best = p
	return best


## Does port p take faction f's demands (-1 the throne)? Any port of a system it holds now (the throne: Corith).
static func takes(f: int, p: int) -> bool:
	var s := Data.planet_system(p)
	if f < 0:
		return Data.system_name(s) == "Corith"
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
				best += 1 if not Cards.is_joker(c) and Cards.suit(c) == int(d.faction) else 0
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
				if not Cards.is_joker(c) and Cards.rank(c) >= 11 and Cards.rank(c) <= 13:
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
		if not takes(int(d.faction), p) or day > float(d.by):
			continue
		for m: Dictionary in melds:
			var cs: Array = []
			for k in m.cards:
				cs.append(hand[k])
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
				if not Cards.is_joker(c) and Cards.suit(c) != int(d.faction):
					return false
			return true
		"spices":
			if kind == "single":
				return false
			for c in cs:
				if not Cards.is_joker(c) and (Cards.rank(c) < 11 or Cards.rank(c) > 13):
					return false
			return true
		"full_house":
			return kind == "full_house"
	return false


# ---------------------------------------------------------------- territory
# The user, 2026-12-23: "The factions should vye for territory over the map over time as well". The coordinator's
# reading: seats, Corith and Sol never fall; influence drifts daily (reach, chance, the player's deeds), about 10-15
# changes in 150 days; contested systems deal both suits; news in one line; no runaway; neutral ports stay a third or
# more. How: every other system with a market has a holder (a faction or nobody) and at most one rival pressing it,
# the faction with the most pull there (nearby held systems on its layer, seats counting more); the rival's gain
# drifts by pull against hold plus chance, and at 1 the system changes hands. Nobody presses too (unrest), so
# factions lose systems as well as take them. Sold sets of the rival's suit there push it on, the holder's hold it
# back; a met demand pushes the poster on round that port. Data.held carries the holdings, so every reader
# (Data.system_faction, cards' suits, fleets, the chart) sees them live. Numbers Claude's, tools/territory_sim.gd.
const TERR_REACH := 1400.0 # a held system's pull halves at this distance
const TERR_RATE := 0.07 # gain a day per unit of pull over hold
const TERR_NOISE := 0.26 # chance's share a day
const TERR_EASE := 0.985 # gain fades toward 0 by this a day
const TERR_HOLD := 0.4 # a holder's own hold on a system
const TERR_OWN := 0.5 # the holder's own nearby systems count this much toward its hold
const TERR_UNREST := 0.3 # nobody's pull on a held system
const TERR_FREE := 0.22 # a free system's hold
const TERR_SEAT := 1.6 # a seat's pull against a sworn system's 1
const TERR_CONTEST := 0.35 # past this gain a system is contested (deals the rival's suit too)
const TERR_DEED := 0.04 # gain from one set sold of the rival's (+) or holder's (-) suit there
const TERR_DEMAND := 0.25 # gain for the poster round a met demand's port
const NEUTRAL_SHARE := 0.33 # free systems never fall below this share of the contested ones
const LEAD_MAX := 6 # no faction holds more than this many systems (seats counted)
var territory := {} # system -> {"f": holder (-1 nobody), "rival": faction pressing (-1 none, or nobody's unrest -2), "gain": -1..1}
var news: Array[String] = [] # one-line news for the game to show (Main takes them)
var changes := 0 # times a system changed hands


static func fixed_system(s: int) -> bool:
	var n := Data.system_name(s)
	if n == "Corith" or n == "Sol":
		return true
	for row: Dictionary in Data.FACTIONS:
		if (row.systems as Array)[0] == n:
			return true
	return false


static var _pull := {} # [s, t] -> geometry weight, same layer only


static func _w(s: int, t: int) -> float:
	var k := s * 1000 + t
	if not _pull.has(k):
		var w := 0.0
		if Data.system_layer(s) == Data.system_layer(t):
			var d := Data.system_pos(s).distance_to(Data.system_pos(t))
			w = 1.0 / (1.0 + pow(d / TERR_REACH, 2.0))
		_pull[k] = w
	return float(_pull[k])


func _init_territory() -> void:
	Data.held.clear()
	territory.clear()
	var has_port := {}
	for p in Data.markets():
		has_port[Data.planet_system(p)] = true
	for s in Data.SYSTEMS.size():
		if has_port.has(s) and not fixed_system(s):
			territory[s] = {"f": Data.start_faction(s), "rival": -1, "gain": 0.0}


func _holdings(f: int) -> int:
	var n := 0
	for s in Data.SYSTEMS.size():
		if Data.system_faction(s) == f:
			n += 1
	return n


func _tick_territory() -> void:
	var free := 0
	for s in territory:
		free += 1 if int(territory[s].f) < 0 else 0
	for s: int in territory:
		var t: Dictionary = territory[s]
		var h := int(t.f)
		var pull := [0.0, 0.0, 0.0, 0.0]
		for u in Data.SYSTEMS.size():
			var f := Data.system_faction(u)
			if f < 0 or u == s:
				continue
			pull[f] += _w(s, u) * (TERR_SEAT if fixed_system(u) else 1.0)
		for f in 4: # a faction stretched past three systems presses less (no runaway leader)
			pull[f] = float(pull[f]) * 3.0 / maxf(3.0, _holdings(f))
		var rival := -2 if h >= 0 else -1 # nobody's unrest, the more the further the holder is stretched
		var best := TERR_UNREST * maxf(1.0, _holdings(h) / 3.0) if h >= 0 else 0.0
		for f in 4:
			if f != h and float(pull[f]) > best and _holdings(f) < LEAD_MAX:
				best = float(pull[f])
				rival = f
		if rival != int(t.rival):
			t.rival = rival
			t.gain = minf(float(t.gain), 0.0)
		if rival == -1:
			t.gain = float(t.gain) * TERR_EASE
			continue
		var hold := (TERR_HOLD + TERR_OWN * float(pull[h])) if h >= 0 else TERR_FREE
		var g := float(t.gain) * TERR_EASE + TERR_RATE * (best - hold) + rng.randf_range(-1.0, 1.0) * TERR_NOISE
		t.gain = clampf(g, -1.0, 1.0)
		if float(t.gain) >= 1.0:
			var to := -1 if rival == -2 else rival
			if h < 0 and free - 1 < NEUTRAL_SHARE * territory.size():
				t.gain = 0.6 # held off: the free systems are too few
				continue
			_change(s, to)
			free += (1 if to < 0 else 0) - (1 if h < 0 else 0)


func _change(s: int, to: int) -> void:
	var t: Dictionary = territory[s]
	var was := int(t.f)
	t.f = to
	t.rival = -1
	t.gain = -0.2 # a new holder has a grip at first
	Data.held[s] = to
	changes += 1
	var n := Data.system_name(s)
	if to < 0:
		news.append("%s breaks from %s" % [n, Data.FACTIONS[was].name])
	elif was < 0:
		news.append("%s takes %s" % [Data.FACTIONS[to].name, n])
	else:
		news.append("%s takes %s from %s" % [Data.FACTIONS[to].name, n, Data.FACTIONS[was].name])


## Is system s contested (its rival far on), and by whom (-1 none)? Contested ports deal the rival's suit too.
func contested_by(s: int) -> int:
	if not territory.has(s):
		return -1
	var t: Dictionary = territory[s]
	return int(t.rival) if int(t.rival) >= 0 and float(t.gain) > TERR_CONTEST else -1


## The player's deeds: a set sold at port p of suit f.
func _deed(p: int, f: int, amount: float) -> void:
	var s := Data.planet_system(p)
	if not territory.has(s):
		return
	var t: Dictionary = territory[s]
	if f == int(t.rival):
		t.gain = clampf(float(t.gain) + amount, -1.0, 0.99)
	elif f == int(t.f):
		t.gain = clampf(float(t.gain) - amount, -1.0, 0.99)


# ---------------------------------------------------------------- the first hand
# The coordinator's brief: the first landing decides whether a new player understands the game, so the run starts
# with a gentle hand: one card whose match lies on the table of the nearest port in the home system (a day or two
# away), and a cheap card to fill. Buy the match there, and the pair sells at the next port: the first set sale
# within the first few minutes.

func _start_hand(home: int) -> void:
	var near := -1
	for p in Data.markets():
		if p == home or Data.planet_system(p) != Data.planet_system(home):
			continue
		if near < 0 or Data.planet_pos(p).distance_to(Data.planet_pos(home)) < Data.planet_pos(near).distance_to(Data.planet_pos(home)):
			near = p
	if near < 0:
		return
	# the match: a good the near port deals in, worth a pair, dearer at home than there
	var best := -1
	var best_v := -1.0
	for g in Data.stock(near):
		var r := Cards.rank_of_good(g)
		if r < 4 or r > 10:
			continue
		var c := Cards.make(0, r)
		var v := float(card_sell(home, c)) / maxf(1.0, card_price(near, c)) + rng.randf() * 0.1
		if v > best_v:
			best_v = v
			best = r
	if best < 0:
		return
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


## Hand indices of the cards that can be burnt for fuel.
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
	var ports := Data.markets()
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
			for j in n:
				stocks[_home_for(c, ports)].append(c)
	for p in ports:
		table_day[p] = -float(p % RESTOCK_DAYS) # staggered, so ports don't all restock on one day
		_lay(p)


## How many cards port p lays out: one plus its development and resources (Data.port_dev, port_res), 3 to 6.
static func table_size(p: int) -> int:
	return clampi(1 + Data.port_dev(p) + Data.port_res(p), 3, 6) # at most 6 (the user: "6 should just be the max, depends on the development and resources of the planet")


## A port for card c: one that deals in its good, mostly of its own suit.
func _home_for(c: int, ports: Array) -> int:
	var g := Cards.good(c)
	var w: Array = []
	var tot := 0.0
	for p in ports:
		var x := 0.0
		if Data.sells(p, g):
			var s := Cards.suit_of_port(p)
			x = NOBODY_SUIT if s < 0 else (OWN_SUIT if s == Cards.suit(c) else OTHER_SUIT)
			if contested_by(Data.planet_system(p)) == Cards.suit(c):
				x = maxf(x, OWN_SUIT * 0.6) # contested: the rival's suit comes in too
		w.append(x)
		tot += x
	if tot <= 0.0:
		return ports[rng.randi() % ports.size()]
	var r := rng.randf() * tot
	for i in ports.size():
		r -= float(w[i])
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
	var n := mini(table_size(p), st.size())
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
	table_day[p] = day


func _restock() -> void:
	var ports := Data.markets()
	for p in ports:
		if p == first_port and day < FIRST_HOLD_DAYS:
			pass # the first hand's match waits until the player deals there (approve)
		elif day - table_day[p] >= RESTOCK_DAYS:
			_lay(p)
		if not stocks[p].is_empty() and rng.randf() < DRIFT:
			var c: int = stocks[p].pop_at(rng.randi() % stocks[p].size())
			var to := ports[rng.randi() % ports.size()]
			for tries in 6:
				if Data.sells(to, Cards.good(c)) and to != p:
					break
				to = ports[rng.randi() % ports.size()]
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
	if k == "hull":
		hull += 40.0
	return true


## What changing to hull h costs: its price less the trade-in of the hull you fly now.
func hull_cost(h: int) -> int:
	var back := roundi(Data.hull_stat(kind, "price") * Data.TRADE_IN)
	return maxi(0, Data.hull_stat(h, "price") - back)


func can_change_hull(h: int) -> bool:
	return h != kind and gold >= hull_cost(h) and cargo_count() <= hull_capacity(h)


## Changes hull: keeps cargo (it must fit) and upgrades; damage carries over as a share.
func change_hull(h: int) -> bool:
	if not can_change_hull(h):
		return false
	var share := hull / max_hull()
	gold -= hull_cost(h)
	kind = h
	hull = max_hull() * share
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
	return float(Data.hull_stat(kind, "tank") + Data.TANK_STEP * int(levels["tank"]))


## Burns fuel for delta seconds of flight (Data.burn). Returns true while there is any left.
func burn(delta: float, speed_share: float, folding: bool, fighters: int) -> bool:
	fuel = maxf(0.0, fuel - Data.burn(speed_share, folding, kind, fighters) * delta)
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
	return maxi(1, roundi(price(p, Data.SPICE) * FUEL_BASE / Data.good_base(Data.SPICE)))


## What filling the tank at port p would cost.
func fill_cost(p: int) -> int:
	return int(_fill(p, false)["cost"])


## Would a fill at port p put anything in the tank?
func can_fill(p: int) -> bool:
	return float(_fill(p, false)["gain"]) > 0.001


## One tap fills the tank at port p with gold, as far as the gold reaches. It never uses cards (burning a spice card
## is the player's own choice, burn_card). Returns tank units bought, rounded up.
func fill(p: int) -> int:
	return int(_fill(p, true)["n"])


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


func repair_cost() -> int:
	return ceili((max_hull() - hull) * 2.0)


func repair() -> void:
	var c := repair_cost()
	if c <= 0:
		return
	if gold >= c:
		gold -= c
		hull = max_hull()
	else:
		hull = minf(max_hull(), hull + gold / 2.0)
		gold = 0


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
		_tick_demands()
		_tick_territory()


func _tick_markets() -> void:
	for p in factors.size():
		for g in Data.GOODS.size():
			var f: float = factors[p][g]
			f = lerpf(f, 1.0, 0.05) * (1.0 + rng.randf_range(-0.04, 0.04))
			factors[p][g] = clampf(f, 0.4, 2.5)
	for g in mood.size():
		mood[g] = clampf(lerpf(mood[g], 1.0, MOOD_PULL) * (1.0 + rng.randf_range(-MOOD_STEP, MOOD_STEP)), 0.65, 1.5)
	if history != null:
		history.record(self)


func over() -> bool:
	return day >= DAYS + 1
