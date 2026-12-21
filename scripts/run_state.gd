class_name RunState
extends RefCounted
## One run: money, cargo, hull, upgrades, days, and every planet's market.

const DAYS := 150
const START_GOLD := 600
const STEP := 1.025 # each unit bought raises a price by this much; each sold lowers it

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
	if g == Data.SPICE: # cheap only on the three spice worlds, dearer the further from them (Data.spice_markup)
		m = Data.spice_markup(p)
	elif (d["cheap"] as Array).has(g):
		m = 0.55
	elif (d["dear"] as Array).has(g):
		m = 1.75
	return maxi(1, roundi(Data.good_base(g) * m * float(factors[p][g])))


func avg_paid(g: int) -> int:
	if cargo[g] <= 0:
		return 0
	return roundi(float(paid[g]) / cargo[g])


func buy(p: int, g: int) -> bool:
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


## Whole units of spice the tank can still take.
func fuel_room() -> int:
	return floori(fuel_max() - fuel + 0.001)


## How much the tank can still take, fractions included (a tank at 9.4 of 10 still gets topped up).
func fuel_gap() -> float:
	return maxf(0.0, fuel_max() - fuel)


## The part of a unit left after the whole ones (bought pro rata), or 0 when it is too small to bother with.
func _fuel_frac() -> float:
	var f := fuel_gap() - fuel_room()
	return f if f > 0.01 else 0.0


## What filling the tank at port p would cost: spice from the hold first (already yours), the rest at the port's
## spice price.
func fill_cost(p: int) -> int:
	var buy_n := maxi(0, fuel_room() - cargo[Data.SPICE])
	# walk fill()'s own loop (each unit bought raises the price by STEP), so the button shows what the tap charges
	var keep: float = factors[p][Data.SPICE]
	var total := 0
	for k in buy_n:
		total += price(p, Data.SPICE)
		factors[p][Data.SPICE] = float(factors[p][Data.SPICE]) * STEP
	if _fuel_frac() > 0.0:
		total += ceili(price(p, Data.SPICE) * _fuel_frac())
	factors[p][Data.SPICE] = keep
	return total


## One tap fills the tank at port p: hold spice first, then as much as the gold buys (each unit bought raises the
## price, as in the market). Returns how many units went in.
func fill(p: int) -> int:
	var n := 0
	while fuel_room() > 0 and cargo[Data.SPICE] > 0:
		var a := avg_paid(Data.SPICE)
		cargo[Data.SPICE] -= 1
		paid[Data.SPICE] = maxi(0, paid[Data.SPICE] - a)
		fuel += 1.0
		n += 1
	while fuel_room() > 0 and gold >= price(p, Data.SPICE):
		gold -= price(p, Data.SPICE)
		factors[p][Data.SPICE] = float(factors[p][Data.SPICE]) * STEP
		fuel += 1.0
		n += 1
	# the last part of a unit: bought pro rata, or a crate from the hold if the gold won't stretch
	var f := _fuel_frac()
	if fuel_room() <= 0 and f > 0.0:
		var c := ceili(price(p, Data.SPICE) * f)
		if gold >= c:
			gold -= c
			factors[p][Data.SPICE] = float(factors[p][Data.SPICE]) * pow(STEP, f)
			fuel = fuel_max()
		elif cargo[Data.SPICE] > 0:
			paid[Data.SPICE] = maxi(0, paid[Data.SPICE] - avg_paid(Data.SPICE))
			cargo[Data.SPICE] -= 1
			fuel = fuel_max()
	if fuel_room() <= 0 and fuel_gap() < 0.01:
		fuel = maxf(fuel, fuel_max() - 0.001)
	return n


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


func over() -> bool:
	return day >= DAYS + 1
