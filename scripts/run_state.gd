class_name RunState
extends RefCounted
## One run: money, the hold (a hand of cards, Cards), hull, upgrades, days, and every port's market: its prices per
## good (each card's price is its good's price scaled by the card's worth) and its table of cards.

const DAYS := 150
const START_GOLD := 800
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
	for k in MarketHistory.PAST:
		_tick_markets()
	_deal()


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
	return maxi(1, roundi(card_sell(p, c) * BUY_K))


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
	var part := Cards.partition(cs, vals, want_now(p))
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
	var gold_after := gold + sale - cost
	var space_after := space() + give.size() - take.size()
	if why == "":
		if take.is_empty() and give.is_empty():
			why = "empty"
		elif space_after < 0:
			why = "space"
		elif gold_after < 0:
			why = "gold"
	return {"net": sale - cost, "sale": sale, "cost": cost, "melds": part.melds, "wanted": wanted,
		"gold": gold_after, "space": space_after, "ok": why == "", "why": why}


## Does a whole deal (quote) or nothing. Sold cards go to the port's back room, bought ones into the hand.
func approve(p: int, take: Array, give: Array) -> bool:
	var q := quote(p, take, give)
	if not q.ok:
		return false
	gold = int(q.gold)
	if q.wanted:
		sated_until[p] = day + Cards.SATED_DAYS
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
	var f := Cards.fuel_of(hand[i])
	if f <= 0.0 or fuel_gap() < 0.01:
		return 0.0
	var add := minf(f, fuel_gap())
	fuel += add
	hand.remove_at(i)
	hand_from.remove_at(i)
	_sync()
	return add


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


## How many cards port p lays out: three plus its development and resources (Data.port_dev, port_res), 3 to 9.
static func table_size(p: int) -> int:
	return clampi(3 + Data.port_dev(p) + Data.port_res(p), 3, 9)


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
		if day - table_day[p] >= RESTOCK_DAYS:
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
