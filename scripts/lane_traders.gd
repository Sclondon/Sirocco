class_name LaneTraders
extends RefCounted
## The galaxy's traders, as plain data worked out a day at a time, off screen too (the user, 2026-12-23: "The npc
## traders should be real traders, and should haul their hands behind them"; rules Claude's, after the coordinator's
## brief; flying and looks are Lanes'). Each holds a hand of real cards taken off port tables, so no card is made or
## lost: it buys what a port lays out, flies on, and sells where it pays, into that port's back room, moving prices
## the way the player's deals do. Each has a side (loyal to a faction, or free) and one goal: collect a suit, a
## rank or a run, or haul cheap to dear. A set it sells pushes territory as the player's do, weaker (INF_SHARE).
## Follows from the run's seed. RunState owns one (`run.traders`) and ticks it each day.
##
## For Lanes: `list[i]` = {hand (card ids, in order), side (-1 free), at (port it is at or left), to (port bound for),
## left (day it left), eta (day it arrives), cap, goal {kind, v}, gold}; `events` (append-only until taken):
## {i, kind "buy" / "sell" / "lost" / "back", port, cards}; take them with `take_events()`.
## For the encounter: `offer(i)`, `bid(i, c)`, `player_buy(i, j)`, `player_sell(i, hand_i)`; `lose(i)` when pirates
## destroy one (its cards for the wreck), `return_cards(cards, p)` for a wreck left behind.

const COUNT := 48
const DAY_DIST := 150.0 # map units a trader flies a day (about a Drifter's cruise)
const START_GOLD := 1500
const CAP_MIN := 3 # cards a trader carries: 3 to 7 by ship
const CAP_MAX := 7
const BUY_MAX := 2 # cards it takes off one table
const LEAVE_MIN := 3 # it never leaves a table with fewer
const FREE_SHARE := 0.35 # traders loyal to nobody
const INF_SHARE := 0.15 # a trader's set pushes territory this much of what the player's would
const HAUL_MARGIN := 1.2 # a hauler sells a single for this much over what it paid
const ASK_K := 1.15 # what it asks the player for a card, over its sale value at its next port
const ASK_NEED := 1.6 # ... for a card its own set needs
const BID_K := 0.8 # what it pays for the player's card, of its sale value at its next port
const BID_NEED := 1.35 # ... for one that completes its set (gladly)
const NEAR := 8 # ports it weighs as its next stop
const RESPAWN_DAYS := 6.0 # a trader lost to pirates is replaced after this

var run: RunState
var list: Array = []
var events: Array = []
var rng := RandomNumberGenerator.new()
static var _near := {} # port -> its NEAR nearest ports


func _init(run_: RunState, seed_: int) -> void:
	run = run_
	rng.seed = hash([seed_, "traders"])
	for i in COUNT:
		list.append(_new(i, run.day + rng.randf() * 4.0))


func _new(i: int, eta: float) -> Dictionary:
	var ports := Data.markets()
	var at: int = ports[rng.randi() % ports.size()]
	var side := -1 if rng.randf() < FREE_SHARE else rng.randi() % 4
	var kinds := ["suit", "rank", "run", "haul"]
	var goal := {"kind": kinds[rng.randi() % kinds.size()], "v": 0}
	match String(goal.kind):
		"suit":
			goal.v = side if side >= 0 else rng.randi() % 4
		"rank":
			goal.v = rng.randi_range(2, 10)
	return {"id": i, "hand": [], "paid": [], "cap": rng.randi_range(CAP_MIN, CAP_MAX), "side": side, "goal": goal,
		"at": at, "to": at, "left": run.day, "eta": eta, "gold": START_GOLD}


## One day: every trader that has arrived trades and sets off again.
func tick() -> void:
	for i in list.size():
		var t: Dictionary = list[i]
		if run.day < float(t.eta):
			continue
		t.at = t.to
		_sell(i)
		_buy(i)
		var nxt := _next(t)
		t.to = nxt
		t.left = run.day
		t.eta = run.day + maxf(1.0, Data.planet_pos(int(t.at)).distance_to(Data.planet_pos(nxt)) / DAY_DIST)


func take_events() -> Array:
	var e := events
	events = []
	return e


## Does card c serve trader t's goal (given the rest of its hand)?
func needs(t: Dictionary, c: int) -> bool:
	if Cards.is_joker(c):
		return false
	match String(t.goal.kind):
		"suit":
			return Cards.suit(c) == int(t.goal.v)
		"rank":
			return Cards.rank(c) == int(t.goal.v)
		"run":
			for h: int in t.hand:
				if not Cards.is_joker(h) and absi(Cards.rank(h) - Cards.rank(c)) == 1:
					return true
			return t.hand.is_empty()
	return false


## Does this set complete trader t's goal?
func _meets(t: Dictionary, kind: String) -> bool:
	match String(t.goal.kind):
		"suit":
			return kind.begins_with("flush")
		"rank":
			return kind in ["pair", "two_pair", "three", "full_house", "four"]
		"run":
			return kind.begins_with("run")
	return kind != "single"


func _sell(i: int) -> void:
	var t: Dictionary = list[i]
	var p := int(t.at)
	if t.hand.is_empty():
		return
	var vals: Array = []
	for c: int in t.hand:
		vals.append(run.card_sell(p, c))
	var tcs: Array = [] # (a trader's cards make sets with the port's free table cards as yours do: RunState.quote; it uses none up)
	var tvals: Array = []
	if RunState.SELL_WITH_TABLE:
		for j: int in run._free_table(p, []):
			tcs.append(run.tables[p][j])
			tvals.append(run.card_sell(p, run.tables[p][j]))
	var part := Cards.partition(t.hand, vals, run.want_now(p), {}, tcs, tvals)
	var out: Array = [] # hand indices sold
	var gold := 0
	var push := 0.0
	var full: bool = t.hand.size() >= int(t.cap)
	for m: Dictionary in part.melds:
		var kind := String(m.kind)
		var sell := false
		if kind != "single" and (_meets(t, kind) or full):
			sell = true
		elif kind == "single":
			var k: int = m.cards[0]
			sell = String(t.goal.kind) == "haul" and float(vals[k]) >= float(t.paid[k]) * HAUL_MARGIN
			sell = sell or (full and not needs(t, t.hand[k]))
		if sell:
			out.append_array(m.cards)
			gold += int(m.gold)
			if kind != "single":
				push += maxf(0.0, float(m.mult) - 1.0)
	if out.is_empty():
		return
	out.sort()
	out.reverse()
	var cards: Array = []
	for k: int in out:
		var c: int = t.hand[k]
		cards.append(c)
		if not Cards.is_joker(c):
			run.factors[p][Cards.good(c)] = float(run.factors[p][Cards.good(c)]) / RunState.CARD_STEP
		run.stocks[p].append(c)
		t.hand.remove_at(k)
		t.paid.remove_at(k)
	t.gold = int(t.gold) + gold
	if push > 0.0:
		run.trader_sway(p, int(t.side), push * INF_SHARE)
	events.append({"i": i, "kind": "sell", "port": p, "cards": cards})


func _buy(i: int) -> void:
	var t: Dictionary = list[i]
	var p := int(t.at)
	if p == run.first_port: # the first hand's match is the player's (the start stays gentle)
		return
	var tbl: Array = run.tables[p]
	var got: Array = []
	while got.size() < BUY_MAX and t.hand.size() < int(t.cap) and tbl.size() > LEAVE_MIN:
		var best := -1
		var best_v := 0.0
		for j in tbl.size():
			var c: int = tbl[j]
			if Cards.is_joker(c):
				continue
			var pr := run.card_price(p, c)
			if pr > int(t.gold):
				continue
			var v := Data.good_base(Cards.good(c)) * Cards.LOT / float(pr) # cheap here against its worth
			if needs(t, c):
				v += 1.0
			elif String(t.goal.kind) != "haul":
				v -= 0.6
			if v > best_v + 0.05:
				best_v = v
				best = j
		if best < 0 or best_v < 1.0:
			break
		var c: int = tbl[best]
		var pr := run.card_price(p, c)
		tbl.remove_at(best)
		t.hand.append(c)
		t.paid.append(pr)
		t.gold = int(t.gold) - pr
		run.factors[p][Cards.good(c)] = float(run.factors[p][Cards.good(c)]) * RunState.CARD_STEP
		got.append(c)
	if not got.is_empty():
		events.append({"i": i, "kind": "buy", "port": p, "cards": got})


## Where trader t goes next: of the ports near it, where its hand sells best, its side's ports first if it is loyal,
## and ports whose tables hold what its goal needs; a little chance so they spread.
func _next(t: Dictionary) -> int:
	var p := int(t.at)
	var best := p
	var best_v := -1e9
	for q: int in near_ports(p):
		var v := 0.0
		for c: int in t.hand:
			v += run.card_sell(q, c)
		for c: int in run.tables[q]:
			if needs(t, c):
				v += 150.0
		if int(t.side) >= 0 and Data.system_faction(Data.planet_system(q)) == int(t.side):
			v *= 1.3
		v /= 1.0 + Data.planet_pos(p).distance_to(Data.planet_pos(q)) / (DAY_DIST * 4.0)
		v *= rng.randf_range(0.7, 1.3)
		if v > best_v:
			best_v = v
			best = q
	return best


static func near_ports(p: int) -> Array:
	if _near.has(p):
		return _near[p]
	var l: Array = []
	for q in Data.markets():
		if q != p:
			l.append([Data.planet_pos(p).distance_to(Data.planet_pos(q)), q])
	l.sort_custom(func(a, b) -> bool: return float(a[0]) < float(b[0]))
	var out: Array = l.slice(0, NEAR).map(func(x): return int(x[1]))
	_near[p] = out
	return out


# ---------------------------------------------------------------- meeting the player

## Trader i's hand as it offers it: [{card, ask, need}], need = its own set wants that card (so it asks more).
func offer(i: int) -> Array:
	var t: Dictionary = list[i]
	var out: Array = []
	for j in t.hand.size():
		var c: int = t.hand[j]
		var rest: Dictionary = t.duplicate()
		rest.hand = t.hand.duplicate()
		rest.hand.remove_at(j)
		var need := needs(rest, c)
		var v := maxf(float(run.card_sell(int(t.to), c)), float(t.paid[j]) * 1.1) * ASK_K * (ASK_NEED if need else 1.0)
		out.append({"card": c, "ask": maxi(1, roundi(v)), "need": need})
	return out


## What trader i pays for the player's card c: more, gladly, for one that completes its set.
func bid(i: int, c: int) -> Dictionary:
	var t: Dictionary = list[i]
	if Cards.is_joker(c) or t.hand.size() >= int(t.cap) + 1:
		return {"gold": 0, "need": false}
	var after: Array = t.hand.duplicate()
	after.append(c)
	var vals: Array = []
	for h: int in after:
		vals.append(run.card_sell(int(t.to), h))
	var done := false
	for m: Dictionary in Cards.partition(after, vals, {}).melds:
		if (after.size() - 1) in m.cards and String(m.kind) != "single" and _meets(t, String(m.kind)):
			done = true
	var v := run.card_sell(int(t.to), c) * BID_K * (BID_NEED if done else 1.0)
	return {"gold": mini(int(t.gold), roundi(v)), "need": done}


func player_buy(i: int, j: int) -> bool:
	var t: Dictionary = list[i]
	if j < 0 or j >= t.hand.size() or run.space() <= 0:
		return false
	var ask := int(offer(i)[j].ask)
	if run.gold < ask:
		return false
	var c: int = t.hand[j]
	t.hand.remove_at(j)
	t.paid.remove_at(j)
	t.gold = int(t.gold) + ask
	run.gold -= ask
	run.hand.append(c)
	run.hand_from.append([int(t.at), run.day, ask]) # (carried from where the trader last traded)
	run._sync()
	return true


func player_sell(i: int, k: int) -> bool:
	var t: Dictionary = list[i]
	if k < 0 or k >= run.hand.size():
		return false
	var c := run.hand[k]
	var b := bid(i, c)
	if int(b.gold) <= 0:
		return false
	run.hand.remove_at(k)
	run.hand_from.remove_at(k)
	run.gold += int(b.gold)
	t.gold = int(t.gold) - int(b.gold)
	t.hand.append(c)
	t.paid.append(int(b.gold))
	run._sync()
	return true


## Pirates destroyed trader i: its cards (for the wreck it leaves); a new trader takes its place later.
func lose(i: int) -> Array:
	var t: Dictionary = list[i]
	var cards: Array = t.hand.duplicate()
	var at := int(t.to)
	list[i] = _new(i, run.day + RESPAWN_DAYS)
	list[i].at = at
	list[i].to = at
	events.append({"i": i, "kind": "lost", "port": at, "cards": cards})
	return cards


## A wreck's cards left behind drift to the back room of port p (so none are lost).
func return_cards(cards: Array, p: int) -> void:
	run.stocks[p].append_array(cards)
	events.append({"i": -1, "kind": "back", "port": p, "cards": cards})


## Card j of trader i's hand shot to pieces (its towed cards burn when hit): destroyed for good.
func burn_card(i: int, j: int) -> void:
	var t: Dictionary = list[i]
	if j < 0 or j >= t.hand.size():
		return
	t.hand.remove_at(j)
	t.paid.remove_at(j)
	run.destroyed += 1
	events.append({"i": i, "kind": "burn", "port": -1, "cards": []})
