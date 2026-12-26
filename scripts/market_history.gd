class_name MarketHistory
extends RefCounted
## Every port's price of every good, one point a game day, for the galactic market panel (the user, 2026-12-22:
## "there needs to be some kind of galactic market place panel, where you can see market place graphs of the
## economy"). RunState owns one (`run.history`) and records into it at the end of each daily market tick.
##
## A new run starts with a real past: RunState runs its own daily tick PAST times before day 1, recording each, so
## the lines before the start follow exactly the same rules as the days played (never drawn by hand).
## Points are the morning price of each day (after the tick); the panel draws today's point as the live price, so the
## graph's end always equals the shop. Kept in memory with the run (runs are not saved).
## Memory: ports x goods x days x 4 bytes, about 60 x 9 x 270 x 4 = 0.6 MB at most.

const PAST := 120 # days of history made before day 1

var first_day := 2 - PAST # the day of point 0 (the last pre-run tick is day 1's morning)
var ports: Array[int] = [] # Data.markets(), in order
var row := {} # planet -> its index in ports
var goods := 0
var prices: Array[PackedInt32Array] = [] # [port_index * goods + g] -> one price a day
var galaxy: Array[PackedFloat32Array] = [] # [g] -> the mean over every port, one a day


func _init() -> void:
	ports = Data.markets()
	goods = Data.GOODS.size()
	for k in ports.size():
		row[ports[k]] = k
		for g in goods:
			prices.append(PackedInt32Array())
	for g in goods:
		galaxy.append(PackedFloat32Array())


## One more day's point for every port and good (RunState calls this at the end of each market tick).
func record(run: RunState) -> void:
	var sums := PackedFloat32Array()
	sums.resize(goods)
	var mood: Array = run.mood
	for k in ports.size():
		var p := ports[k]
		var lean := RunState.lean(p)
		var row_now: Array = run.factors[p]
		for g in goods:
			var pr := maxi(1, roundi(lean[g] * float(row_now[g]) * float(mood[g]))) # (RunState.price, without the calls)
			prices[k * goods + g].append(pr)
			sums[g] += pr
	for g in goods:
		galaxy[g].append(sums[g] / maxf(1.0, ports.size()))


## How many days are kept.
func days() -> int:
	return galaxy[0].size() if goods > 0 else 0


## The day of the newest point.
func last_day() -> int:
	return first_day + days() - 1


## Port p's prices of good g, oldest first (empty if p has no port).
func series(p: int, g: int) -> PackedInt32Array:
	if not row.has(p):
		return PackedInt32Array()
	return prices[int(row[p]) * goods + g]


## The galaxy-wide mean of good g with today's point replaced by the live prices (so the end matches the shops).
func galaxy_live(run: RunState, g: int) -> PackedFloat32Array:
	var s := galaxy[g].duplicate()
	if s.is_empty():
		return s
	s[s.size() - 1] = live_mean(run, g)
	return s


## Port p's series of g with today's point the live price.
func port_live(run: RunState, p: int, g: int) -> PackedFloat32Array:
	var src := series(p, g)
	var s := PackedFloat32Array()
	s.resize(src.size())
	for i in src.size():
		s[i] = src[i]
	if not s.is_empty():
		s[s.size() - 1] = run.price(p, g)
	return s


func live_mean(run: RunState, g: int) -> float:
	var t := 0.0
	for p in ports:
		t += run.price(p, g)
	return t / maxf(1.0, ports.size())


## The share good g's galaxy-wide price moved over the last `span` days (0.1 = up 10%).
func change(run: RunState, g: int, span: int) -> float:
	var s := galaxy_live(run, g)
	if s.size() < 2:
		return 0.0
	var a := s[maxi(0, s.size() - 1 - span)]
	return s[s.size() - 1] / maxf(a, 0.01) - 1.0
