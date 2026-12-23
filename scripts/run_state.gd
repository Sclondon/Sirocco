class_name RunState
extends RefCounted
## One run: money, cargo, hull, upgrades, days, and every planet's market.

const DAYS := 150
const START_GOLD := 600
const STEP := 1.025 # each unit bought raises a price by this much; each sold lowers it
const MOOD_STEP := 0.035 # a good's galaxy-wide drift: up to this share a day ...
const MOOD_PULL := 0.03 # ... pulled back toward 1 by this share a day (so it wanders, typically 8% off and at times 20%, over weeks)

var gold := START_GOLD
var day := 1.0
var hull := 100.0
var cargo: Array[int] = []
var paid: Array[int] = [] # total paid for what is held, per good
var kind := 0 # which hull (Data.HULLS)
var levels := {"hold": 0, "hull": 0, "engine": 0, "guns": 0, "tank": 0}
var fuel := 0.0 # spice in the tank (Data: spice is the ships' fuel); starts full
var factors: Array = [] # per planet, per good: supply and demand drift round 1.0
var visited: Array[bool] = []
# per good, the galaxy-wide demand: a slow drift shared by every port, so goods trend up and down across the galaxy
# (each port's own factor alone averages out flat over sixty ports). Claude's pick, 2026-12-22, for the market panel
var mood: Array[float] = []
var history: MarketHistory # every port's price a day, for the market panel (made in _init with a real past)
var wing := 0 # fighters aboard or out (not lost); a lost one is replaced at a port (restock)
var rng := RandomNumberGenerator.new()
var _whole := 1


func _init() -> void:
	rng.randomize()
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
	for g in Data.GOODS.size():
		mood.append(1.0)
	# a real past for the market graphs: the same daily tick run PAST days before day 1, each day recorded
	history = MarketHistory.new()
	for k in MarketHistory.PAST:
		_tick_markets()


func capacity() -> int:
	return Data.hull_stat(kind, "hold") + 15 * int(levels["hold"])


func cargo_count() -> int:
	var n := 0
	for q in cargo:
		n += q
	return n


func space() -> int:
	return capacity() - cargo_count()


func max_hull() -> float:
	return Data.hull_stat(kind, "hull") + 40.0 * int(levels["hull"])


func max_speed() -> float:
	return Data.hull_stat(kind, "speed") + 9.0 * int(levels["engine"])


func gun_damage() -> float:
	return Data.hull_stat(kind, "guns") + 6.0 * int(levels["guns"])


func fire_interval() -> float:
	return 0.32 - 0.04 * int(levels["guns"])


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


## One crate of g from port p's shelves: only what it sells (Data.stock; it buys anything). Traders and wrecks use
## add_cargo, refuelling _fill: neither is bound by the shelves.
func buy(p: int, g: int) -> bool:
	if not Data.sells(p, g):
		return false
	var pr := price(p, g)
	if gold < pr or space() <= 0:
		return false
	gold -= pr
	cargo[g] += 1
	paid[g] += pr
	factors[p][g] = float(factors[p][g]) * STEP
	return true


func sell(p: int, g: int) -> bool:
	if cargo[g] <= 0:
		return false
	factors[p][g] = float(factors[p][g]) / STEP
	var a := avg_paid(g)
	gold += price(p, g)
	paid[g] = maxi(0, paid[g] - a)
	cargo[g] -= 1
	return true


## A whole deal at port p: pending[g] > 0 buys that many, < 0 sells. Sales are worked first, as trade_deal does them,
## each unit stepping its price as sell / buy do, so the sum is the trade. Returns pay (+ you pay, - you get), gold
## and space after, whether each holds up, and any (something pending). The rules of trading live here, apart from
## the screen (TradeExchange), so another way to trade could use them.
func quote_deal(p: int, pending: Array) -> Dictionary:
	var keep: Array = (factors[p] as Array).duplicate()
	var got := 0
	var spent := 0
	var net := 0
	for g in pending.size():
		for k in maxi(0, -int(pending[g])):
			factors[p][g] = float(factors[p][g]) / STEP
			got += price(p, g)
		net += int(pending[g])
	for g in pending.size():
		for k in maxi(0, int(pending[g])):
			spent += price(p, g)
			factors[p][g] = float(factors[p][g]) * STEP
	factors[p] = keep
	var gold_after := gold + got - spent
	var space_after := space() - net
	return {"pay": spent - got, "gold": gold_after, "space": space_after, "gold_ok": gold_after >= 0,
		"space_ok": space_after >= 0, "any": pending.any(func(n: int) -> bool: return n != 0)}


## Does a whole deal (quote_deal) or nothing: false if money or space would go below zero, or a buy isn't sold here.
func trade_deal(p: int, pending: Array) -> bool:
	var q := quote_deal(p, pending)
	if not q["any"] or not q["gold_ok"] or not q["space_ok"]:
		return false
	for g in pending.size():
		if int(pending[g]) > 0 and not Data.sells(p, g):
			return false
	for g in pending.size():
		for k in maxi(0, -int(pending[g])):
			sell(p, g)
	for g in pending.size():
		for k in maxi(0, int(pending[g])):
			buy(p, g)
	return true


func buy_max(p: int, g: int) -> void:
	while buy(p, g):
		pass


func sell_all(p: int, g: int) -> void:
	while sell(p, g):
		pass


func add_cargo(g: int, q: int, cost_each: int) -> int:
	var n := mini(q, space())
	if n <= 0:
		return 0
	cargo[g] += n
	paid[g] += n * cost_each
	return n


func lose_cargo() -> void:
	for g in cargo.size():
		cargo[g] = 0
		paid[g] = 0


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


## Hold size hull h would have with the upgrades you own.
func hull_capacity(h: int) -> int:
	return Data.hull_stat(h, "hold") + 15 * int(levels["hold"])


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


# ---------------------------------------------------------------- fuel (spice in its own tank)

## The tank's size: the hull's own plus the tank upgrades.
func fuel_max() -> float:
	return float(Data.hull_stat(kind, "tank") + Data.TANK_STEP * int(levels["tank"]))


## Burns spice for delta seconds of flight (Data.burn). Returns true while there is any left.
func burn(delta: float, speed_share: float, folding: bool, fighters: int) -> bool:
	fuel = maxf(0.0, fuel - Data.burn(speed_share, folding, kind, fighters) * delta)
	return fuel > 0.0


func dry() -> bool:
	return fuel <= 0.0


## How much the tank can still take, fractions included (a tank at 9.4 of 10 still gets topped up).
func fuel_gap() -> float:
	return maxf(0.0, fuel_max() - fuel)


## The spice grade port p sells fuel cheapest in (gold per tank unit): what a fill buys there.
func fuel_grade(p: int) -> int:
	var best := Data.SPICE
	var low := INF
	for g in Data.SPICES:
		var each := price(p, g) / Data.fuel_per(g)
		if each < low:
			low = each
			best = g
	return best


## What filling the tank at port p would cost: the same walk as fill(), not applied.
func fill_cost(p: int) -> int:
	return int(_fill(p, false)["cost"])


## Would a fill at port p put anything in the tank (spice in the hold, or gold for some)?
func can_fill(p: int) -> bool:
	return float(_fill(p, false)["gain"]) > 0.001


## One tap fills the tank at port p (Data.SPICES: any grade fills it by its strength):
## 1. whole crates from the hold, lowest grade first, while each fits;
## 2. then whole crates bought in the grade that is cheapest per tank unit here (each raises its price, as in the
##    market);
## 3. the last part of a crate bought pro rata, or, if the gold won't stretch, one more crate from the hold (its
##    spare is lost).
## Returns how many crates went in.
func fill(p: int) -> int:
	return int(_fill(p, true)["n"])


func _fill(p: int, apply: bool) -> Dictionary:
	var keep_fuel := fuel
	var keep_gold := gold
	var keep_cargo := cargo.duplicate()
	var keep_paid := paid.duplicate()
	var keep_f: Array = (factors[p] as Array).duplicate()
	var n := 0
	var cost := 0
	for g in Data.SPICES:
		while cargo[g] > 0 and fuel_gap() >= Data.fuel_per(g) - 0.001:
			paid[g] = maxi(0, paid[g] - avg_paid(g))
			cargo[g] -= 1
			fuel += Data.fuel_per(g)
			n += 1
	var b := fuel_grade(p)
	var per := Data.fuel_per(b)
	while fuel_gap() >= per - 0.001 and gold >= price(p, b):
		cost += price(p, b)
		gold -= price(p, b)
		factors[p][b] = float(factors[p][b]) * STEP
		fuel += per
		n += 1
	var f := fuel_gap() / per
	if f > 0.01 and f < 1.0:
		var c := ceili(price(p, b) * f)
		if gold >= c:
			cost += c
			gold -= c
			factors[p][b] = float(factors[p][b]) * pow(STEP, f)
			fuel = fuel_max()
		else:
			for g in Data.SPICES:
				if cargo[g] > 0:
					paid[g] = maxi(0, paid[g] - avg_paid(g))
					cargo[g] -= 1
					fuel = fuel_max()
					n += 1
					break
	if fuel_gap() < 0.01:
		fuel = maxf(fuel, fuel_max() - 0.001)
	fuel = minf(fuel, fuel_max())
	var gain := fuel - keep_fuel
	if not apply:
		fuel = keep_fuel
		gold = keep_gold
		cargo.assign(keep_cargo)
		paid.assign(keep_paid)
		factors[p] = keep_f
	return {"n": n, "cost": cost, "gain": gain}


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
	var v := 0
	for g in cargo.size():
		v += cargo[g] * Data.good_base(g)
	return v


func net_worth() -> int:
	return gold + cargo_value() + roundi(fuel * Data.good_base(Data.SPICE)) + roundi(Data.hull_stat(kind, "price") * Data.TRADE_IN)


func advance(days: float) -> void:
	day += days
	while floori(day) > _whole:
		_whole += 1
		_tick_markets()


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
