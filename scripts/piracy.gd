class_name Piracy
extends Node
## Shooting any ship, shields, and cards taken by force (the user, relayed 2026-12-23: "You should be able to shoot
## other ships such as traders, if you kill them you can steal the cards, but shooting the cards destroys them as
## well (if you get their shields down)", "It should effect reputation (if detected eg in controlled space or seen
## by nearby ships) and yes pirates and patrols should attack this way was well, but the pirates shouldn't try to
## destroy your cargo just steal it"). The flight's half; the books, standing and wanted levels are RunState's
## (afd3's: act, book_*, lose_hand_card, pirate_hand, shield_max).
##   - Lane ships are peaceful until you hit one: aim never picks them. The first hit turns its group: warships
##     (escorts, patrols) into hostile ships that fight to kill (Main's pirates, meta "kill"), traders and freighters
##     into fleeing victims here, each with a shield (a ring where it is hit) and a hull. With the shield down their
##     towed cards can be shot and burn for good.
##   - Seen or not (`seen_at`): inside a side's or the Emperor's space, any other ship drawn near, or a trader's call
##     going out CALL_DELAY after its shield falls (a signal ring). An eye over the mark while you would be seen.
##   - A trader may drop a card to be let go. A killed trader's cards drift glowing by the wreck: fly through to
##     scoop them (as the hold allows); the rest go to the nearest port when you leave or after WRECK_LIFE.
##   - Shields are all a ship has (the user, 2026-12-23: "I think you should only have a shield gauge its just
##     about protecting the cards, if you get hit without shields thats it"). Every ship's shield takes every hit
##     and comes back after a rest; down, the next hit on the ship ends it, and a hit on a towed card burns that card.
##     Yours is run.shield (RunState's numbers): a break is unmistakable (red rings, the flash, a note,
##     `shield_broke`), then GRACE (1 s) in which nothing hits; down, any hit on the ship or its tow is the last
##     (`player_downed`: RunState.downed decides what is lost; pirates take the hand, anyone else burns it).
##   - Bounty hunters while run.bounty >= 1. No pirates near home in the first days (Traffic).
## Looks: Fx's rings and flashes, CardTow's cards. Numbers Claude's.

const TRADER_SHIELD := 14.0
const TRADER_HP := 22.0
const FREIGHT_SHIELD := 24.0
const FREIGHT_HP := 45.0
const NPC_REST := 5.0 # seconds without a hit before a victim's shield comes back
const NPC_CHARGE := 4.0 # its shield a second, then
const FLEE_SPEED := 34.0
const CALL_DELAY := 3.0 # from a trader's shield falling to its call going out
const SEE_REACH := 420.0 # another ship this near the deed sees it
const GRACE := 1.0 # after your shield breaks nothing hits for this long
const SHOT_K := 0.55 # share of a shot's damage your shield takes: a day-one band of three needs ~7 s to take it down
const BUMP_K := 0.3 # share of a bump's force the shield takes (a bump never downs you)
const WRECK_LIFE := 60.0
const WRECK_LEAVE := 1200.0
const HUNT_GAP := 90.0
const DOWN_TIME := 1.2 # the hand seen leaving before the box: reeled in by the pirates, or burning card by card
const STOLEN_DAYS := 4.0 # the band that took your hand can be caught this long
const STOLEN_SPEED := 120.0 # ... flying on toward a lawless port at this many units a game day
const STOLEN_MEET := 900.0 # it is put back in the world when you come this near where it is
const SKILL_FROM := 0.15 # share of pirates that dodge on day 0 ...
const SKILL_TO := 0.6 # ... and by day 150
const DODGE_TELL := 0.35 # a skilled pirate's engines flare this long before it dodges
const DODGE_TIME := 0.35
const DODGE_WIDE := 22.0

## For the desk's gauges: run.shield now, run.shield_max(); these say when it changes.
signal shield_hit(amount: float) # a hit the shield took (it jolts)
signal downed(by: String) # hit with the shield down: the end of that flight (player_downed)
signal shield_broke # it fell to nothing (it cracks)
signal shield_full # recharged to full
var shield_hits := 0 # counters, for a gauge that polls
var recharge_since := -1.0 # Time.get_ticks_msec() / 1000.0 when it began to refill, -1 while not refilling

var main: Main
var lanes: Lanes
var victims: Array = [] # {node, g, lt, kind, f, sys, shield, shield_max, hp_max, last_hit, call_t, seen, pleaded, key}
var _watch := {} # Pirate -> {pos, hp, fac, book}: hostile ships whose end the books need
var _wrecks := {} # book id -> {at, warned}
var _shield_hit := -100.0
var _now := 0.0
var _hunt_t := HUNT_GAP
var _grace_until := -100.0
var _broken := false # the shield broke and is not full again: the red edges show (fading as it refills)
var _down := {} # the hand leaving: {by, t, cards, thief, pts, h, next}
var stolen := {} # the band with your hand: {book, from, to, port, day, until, ship}; empty when none
var _dodge := {} # Pirate -> {tell, t, dir, done}
var _run: RunState
var _eye: _Eye


func _ready() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 1
	add_child(layer)
	_eye = _Eye.new()
	_eye.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_eye.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_eye)


## Is your shield refilling now?
func recharging() -> bool:
	return recharge_since >= 0.0


## Hostile ships of yours to aim at: the victims (aim never picks a peaceful one).
func ships() -> Array:
	var out: Array = []
	for v in victims:
		if is_instance_valid(v.node):
			out.append(v.node)
	return out


# ---------------------------------------------------------------- your shield

## A hit of d on your ship by `by` ("pirate", "patrol", "hunter", ...; "" a bump). The shield takes it all; down,
## a hit ends the flight (player_downed). Nothing hits within GRACE of the shield breaking.
func absorb(d: float, by := "") -> void:
	var run := main.run
	if _now < _grace_until or not _down.is_empty():
		return
	if by == "": # a bump: a little shield, never the end
		run.shield = maxf(0.0, run.shield - d * BUMP_K)
		return
	_shield_hit = _now
	recharge_since = -1.0
	if run.shield <= 0.0:
		player_downed(by)
		return
	var take := minf(run.shield, d * SHOT_K)
	run.shield -= take
	shield_hits += 1
	shield_hit.emit(take)
	main.shake = 0.35
	Fx.burst(main, main.ship.position, "ring", Color(0.35, 0.7, 1.0) * 1.4, main.ship_size() * 9.0, 0.35, 0.6, 1.0)
	if run.shield <= 0.0:
		_grace_until = _now + GRACE
		_shield_down()


## Hit with your shield down: the end of this flight. The hand is seen leaving first (DOWN_TIME): pirates (by
## "pirate") reel the line in card by card toward the nearest band, which makes off with it; anyone else burns it
## card by card. Then Main._wrecked(by) has RunState.downed settle it (the pirates' book, the tow, or the run's end).
func player_downed(by: String) -> void:
	if not _down.is_empty():
		return
	var run := main.run
	var line: Dictionary = lanes.tow.line_of(-1)
	var thief: Pirate = null
	if by == "pirate":
		for pr: Pirate in main.pirates:
			if not pr.has_meta("kill") and (thief == null \
					or pr.position.distance_to(main.ship.position) < thief.position.distance_to(main.ship.position)):
				thief = pr
	_down = {"by": by, "t": 0.0, "cards": run.hand.duplicate(), "thief": thief, "pts": (line.get("pts", []) as Array).duplicate(),
		"h": float(line.get("h", 2.0)), "next": 0}
	Fx.burst(main, main.ship.position, "flash", Color(1.0, 0.5, 0.3) * 2.0, main.ship_size() * 10.0, 0.5, 0.4, 1.4)
	main.shake = 0.6
	downed.emit(by)


func _downing(delta: float) -> void:
	var d := _down
	d.t = float(d.t) + delta
	main.ship.speed = move_toward(main.ship.speed, 0.0, main.ship.max_speed * delta) # (dead in space)
	var cards: Array = d.cards
	var n := cards.size()
	var thief: Pirate = d.thief if is_instance_valid(d.thief) else null
	# one card a step, from the tail (nearest the camera) in
	var due := int(ceil(clampf(float(d.t) / (DOWN_TIME * 0.85), 0.0, 1.0) * n))
	while int(d.next) < due:
		var k: int = n - 1 - int(d.next)
		var pts: Array = d.pts
		var at: Vector3 = pts[k] if k < pts.size() else main.ship.position
		if thief != null:
			lanes.tow.fly(int(cards[k]), at, thief.position, 0.35, float(d.h))
		else:
			lanes.tow.burn(int(cards[k]), at, float(d.h))
		d.next = int(d.next) + 1
	lanes.tow.cut_tail = int(d.next)
	if float(d.t) < DOWN_TIME:
		return
	lanes.tow.cut_tail = 0
	var by: String = d.by
	var from: Vector3 = thief.position if thief != null else main.ship.position
	_down = {}
	_broken = false
	var books0: Array = main.run.books.keys()
	main._wrecked(by)
	if by == "pirate" and not main.run.over():
		for id in main.run.books.keys():
			if not books0.has(id):
				_stolen_begin(int(id), from)


func _shield_down() -> void:
	_broken = true
	# the warning: the shield bursting white-blue round the ship, then red at the screen's edges until it is back
	# (_Eye); never a wash over the desk or the words
	Fx.burst(main, main.ship.position, "flash", Color(0.75, 0.9, 1.0) * 2.4, main.ship_size() * 12.0, 0.3, 0.5, 1.6)
	Fx.burst(main, main.ship.position, "ring", Color(0.6, 0.85, 1.0) * 2.0, main.ship_size() * 16.0, 0.45, 0.4, 1.4)
	main.hud.toast("warn", "Shield down", Color(1.0, 0.35, 0.25))
	shield_broke.emit()


## An enemy shot at p by `by`: does it meet your towed hand? Then it is a hit on you (the shield takes it, or it
## is the last). True if it met the line.
func tow_hit(p: Vector3, d: float, by: String) -> bool:
	var line: Dictionary = lanes.tow.line_of(-1)
	if line.is_empty():
		return false
	for q: Vector3 in line.pts:
		if p.distance_to(q) < float(line.h) * 0.6:
			absorb(d, by)
			return true
	return false


## One of your shots (or your fighters') on hostile ship p in Main's fight: its shield first, then the hit ends it.
func strike(p: Pirate, dmg: float) -> void:
	if not p.has_meta("shield"):
		p.set_meta("shield", p.hp) # (as tough as it was: the same fight, one hit more)
		p.set_meta("shield_max", p.hp)
	var sh: float = p.get_meta("shield")
	p.set_meta("shield_t", _now)
	if sh > 0.0:
		sh = maxf(0.0, sh - dmg)
		p.set_meta("shield", sh)
		Fx.burst(main, p.position, "ring", Color(0.5, 0.8, 1.0) * 1.2, 9.0, 0.3, 0.5, 1.1)
		if sh <= 0.0:
			Fx.burst(main, p.position, "flash", Color(0.6, 0.85, 1.0) * 1.6, 12.0, 0.3, 0.4, 1.3)
		return
	p.hp = 0.0


# ---------------------------------------------------------------- your shots

## One of your shots at p: a victim, a peaceful lane ship (which turns its group), a card hanging off a ship with
## its shield down, or a loose card. True if it hit something.
func hit(p: Vector3, dmg: float) -> bool:
	for v in victims:
		var n: Pirate = v.node
		if not is_instance_valid(n):
			continue
		if _on_line(v.key, p) >= 0:
			if v.shield > 0.0:
				_damage(v, dmg, p)
			else:
				_hit_line(v.key, p, v)
			return true
		if p.distance_to(n.position) < _radius(n, String(v.model)):
			_damage(v, dmg, p)
			return true
	# cards towed by pirates (shooting them destroys them) and loose by wrecks
	for pr in _watch.keys():
		if is_instance_valid(pr) and int(_watch[pr].get("book", -1)) >= 0 and float((pr as Pirate).get_meta("shield", 1.0)) <= 0.0:
			var key := "p%d" % int(_watch[pr].book)
			var line: Dictionary = lanes.tow.line_of(key)
			if not line.is_empty():
				for k in (line.pts as Array).size():
					if p.distance_to(line.pts[k]) < float(line.h) * 0.6:
						var cards := main.run.book_cards(int(_watch[pr].book))
						if k < cards.size():
							lanes.tow.burn(int(cards[k]), line.pts[k], float(line.h))
							main.run.book_burn(int(_watch[pr].book), k)
						return true
	for id in lanes.tow.loose.keys():
		var pts: Array = lanes.tow.loose[id].pts
		for k in pts.size():
			if p.distance_to(pts[k]) < 3.0:
				var cards := main.run.book_cards(int(id))
				if k < cards.size():
					lanes.tow.burn(int(cards[k]), pts[k], 5.0)
					main.run.book_burn(int(id), k)
				return true
	# a peaceful lane ship
	for g in lanes.groups:
		if not g["near"] or g.get("away", false):
			continue
		for m in g["members"]:
			var n: Node3D = m["node"]
			if n == null or not n.visible or n.scale.x < 0.15:
				continue
			if p.distance_to(n.global_position) < _radius(n, String(m["model"])):
				_engage(g)
				# the shot lands on the nearest new victim (a warship took it as a hostile ship: Main's fight)
				var best: Dictionary = {}
				for v in victims:
					if v.g == g and is_instance_valid(v.node) and (best.is_empty() or (v.node as Node3D).position.distance_to(p) < (best.node as Node3D).position.distance_to(p)):
						best = v
				if not best.is_empty():
					_damage(best, dmg, p)
				else:
					for pr: Pirate in main.pirates:
						if pr.position.distance_to(p) < 12.0:
							strike(pr, dmg)
							break
				return true
	return false


func _radius(n: Node3D, model: String) -> float:
	return maxf(4.0, lanes.tow._length(model, n) * n.scale.x * 0.55)


## Which card of towed line key p meets (-1 none).
func _on_line(key, p: Vector3) -> int:
	var line: Dictionary = lanes.tow.line_of(key)
	if line.is_empty():
		return -1
	for k in (line.pts as Array).size():
		if p.distance_to(line.pts[k]) < float(line.h) * 0.6:
			return k
	return -1


func _hit_line(key, p: Vector3, v: Dictionary) -> bool:
	var line: Dictionary = lanes.tow.line_of(key)
	if line.is_empty() or int(v.lt) < 0:
		return false
	var hand: Array = main.run.traders.list[int(v.lt)].hand
	for k in (line.pts as Array).size():
		if p.distance_to(line.pts[k]) < float(line.h) * 0.6 and k < hand.size():
			lanes.tow.burn(int(hand[k]), line.pts[k], float(line.h))
			main.run.traders.burn_card(int(v.lt), k)
			return true
	return false


func _damage(v: Dictionary, dmg: float, at: Vector3) -> void:
	v.last_hit = _now
	var n: Pirate = v.node
	if v.shield > 0.0:
		var take := minf(v.shield, dmg)
		v.shield -= take
		dmg -= take
		Fx.burst(main, at, "ring", Color(0.5, 0.8, 1.0) * 1.3, _radius(n, String(v.model)) * 2.5, 0.3, 0.5, 1.1)
		if v.shield <= 0.0 and v.kind == "trader" and v.call_t < 0.0:
			v.call_t = CALL_DELAY # (its call for help goes out unless it dies first)
		return
	n.hp = 0.0 # (its shield down: the hit ends it)


# ---------------------------------------------------------------- turning a group

## The player has fired on lane group g: its warships turn on you, its traders and freighters flee as victims.
func _engage(g: Dictionary) -> void:
	var p: Vector3 = g["p"]
	var sys := Data.system_at(p)
	var lt := int(g.get("lt", -1))
	var f := int(g.get("side", -1)) if lt >= 0 else int(g.get("fac", -1))
	var seen := seen_at(p, g)
	for m in g["members"]:
		var model := String(m["model"])
		var at: Vector3 = m["dp"] if m.has("dp") else m["pos"]
		at.y = 0.0
		var pr: Pirate
		var warship := model == Lanes.NAVY_MODEL or model.begins_with("house:")
		if warship:
			pr = lanes.warship(model, m["col"])
			pr.set_meta("kill", true)
			pr.set_meta("fac", f)
		else:
			var t := Models.fleet(model)
			var e := Data.engine_for(model).duplicate(true)
			e["col"] = m["col"]
			e["core"] = (m["col"] as Color).lerp(Color.WHITE, 0.6)
			pr = Pirate.new()
			pr.setup(t, e)
			pr.max_speed = FLEE_SPEED
			pr.leaving = true
		pr.position = at
		var fw: Vector3 = m.get("fwd", Vector3.FORWARD)
		pr.heading = atan2(-fw.x, -fw.z)
		pr.rotation.y = pr.heading
		pr.speed = float(g["speed"])
		main.add_child(pr)
		if m["node"] != null:
			lanes._release(m)
		if warship:
			main.pirates.append(pr)
			continue
		var trader := lt >= 0 and victims.filter(func(v): return v.g == g).is_empty()
		var v := {"node": pr, "g": g, "lt": lt if trader else -1, "kind": "trader" if g["kind"] == "trader" else "freight",
			"model": model, "f": f, "sys": sys, "last_hit": _now, "call_t": -1.0, "seen": seen, "pleaded": false,
			"key": "v%d" % pr.get_instance_id()}
		v.shield_max = TRADER_SHIELD if v.kind == "trader" else FREIGHT_SHIELD
		v.shield = v.shield_max
		pr.hp = TRADER_HP if v.kind == "trader" else FREIGHT_HP
		v.hp_max = pr.hp
		victims.append(v)
		if int(v.lt) >= 0:
			lanes.tow.attached[v.key] = {"node": pr, "hand": main.run.traders.list[int(v.lt)].hand, "model": model}
	g["away"] = true
	g["struck"] = true # (hidden until you are far off: _process)
	main.run.act(f, "fire", seen, sys)
	if seen:
		_answer(f, p)


## A deed seen against side f near p: its patrols in sight turn on you.
func _answer(f: int, p: Vector3) -> void:
	if f < 0:
		return
	var told := false
	for g in lanes.groups:
		if g["kind"] != "patrol" or int(g.get("fac", -1)) != f or g.get("away", false):
			continue
		if (g["p"] as Vector3).distance_to(p) > FarSize.GONE:
			continue
		main.pirates.append_array(lanes.turn_hostile(g))
		if not told:
			told = true
			main.hud.toast("warn", "%s patrol" % String(Data.FACTIONS[f].name), Data.FACTIONS[f].col)


## Would a deed at p be seen? Inside a side's or the Emperor's space, or any other ship drawn near (not group g's).
func seen_at(p: Vector3, g: Dictionary = {}) -> bool:
	var s := Data.system_at(p)
	if s >= 0 and (Data.system_holder(s) >= 0):
		return true
	for o in lanes.groups:
		if o == g or not o["near"] or o.get("away", false):
			continue
		for m in o["members"]:
			var n: Node3D = m["node"]
			if n != null and n.visible and n.global_position.distance_to(p) < SEE_REACH:
				return true
	for v in victims:
		if v.g != g and is_instance_valid(v.node) and (v.node as Node3D).position.distance_to(p) < SEE_REACH:
			return true
	return false


# ---------------------------------------------------------------- each frame

func _process(delta: float) -> void:
	if main == null or main.run == null or lanes == null or lanes.tow == null:
		return
	if main.run != _run:
		_reset()
		_run = main.run
	var flying := main.state == Main.S.FLY
	_eye.target = Vector2.INF
	_eye.edge = 0.0
	if not flying:
		_eye.queue_redraw()
		return
	_now += delta
	var run := main.run
	# shield down: red at the screen's edges, pulsing gently, between the top bar and the desk
	if _broken or run.shield <= 0.0 or not _down.is_empty():
		var top := 0.0
		if main.hud != null and main.hud.top_bar != null:
			top = main.hud.top_bar.get_global_rect().end.y
		var bottom: float = main.hud.console.top() if main.hud != null and main.hud.console != null else _eye.size.y
		var left := 1.0 if not _down.is_empty() else 1.0 - 0.7 * clampf(run.shield / maxf(run.shield_max(), 1.0), 0.0, 1.0)
		_eye.edge = (0.55 + 0.25 * sin(_now * 4.0)) * left
		_eye.band = Vector2(top, bottom)
	if not _down.is_empty():
		_downing(delta)
		_eye.queue_redraw()
		return
	_dodges(delta)
	_stolen_step()
	# your shield comes back after a rest (RunState's numbers)
	if _now - _shield_hit > RunState.SHIELD_WAIT:
		if run.shield < run.shield_max():
			if recharge_since < 0.0:
				recharge_since = Time.get_ticks_msec() / 1000.0
			run.shield = minf(run.shield_max(), run.shield + run.shield_regen() * delta)
			if run.shield >= run.shield_max():
				recharge_since = -1.0
				_broken = false
				shield_full.emit()
	if run.shield >= run.shield_max():
		_broken = false # (filled some other way: a port, the tow)
	_victims(delta)
	_pirates(delta)
	_scoop(delta)
	_hunters(delta)
	_unhide()
	_lined_up()


func _reset() -> void:
	for v in victims:
		if is_instance_valid(v.node):
			(v.node as Node).queue_free()
	victims.clear()
	_watch.clear()
	_down = {}
	_broken = false
	stolen = {}
	_dodge.clear()
	_wrecks.clear()
	_shield_hit = -100.0


func _victims(delta: float) -> void:
	var me := main.ship.position
	for i in range(victims.size() - 1, -1, -1):
		var v: Dictionary = victims[i]
		var n: Pirate = v.node
		if not is_instance_valid(n):
			victims.remove_at(i)
			continue
		n.leaving = true
		n.step(delta, me, Vector3.ZERO)
		main._push_out(n, 5.0)
		if main.traffic != null:
			main.traffic._size_ship(n, n.model, main.traffic._from(), main.cam.global_position, 1.0)
		# its shield comes back after a rest
		if _now - float(v.last_hit) > NPC_REST:
			v.shield = minf(float(v.shield_max), float(v.shield) + NPC_CHARGE * delta)
		# its call for help
		if float(v.call_t) > 0.0:
			v.call_t = float(v.call_t) - delta
			if float(v.call_t) <= 0.0:
				v.seen = true
				Fx.burst(main, n.position, "ring", Color(1.0, 0.8, 0.35) * 1.6, 90.0, 1.4, 0.2, 1.0)
				Fx.burst(main, n.position, "ring", Color(1.0, 0.8, 0.35) * 1.2, 160.0, 2.0, 0.2, 1.0)
				main.run.act(int(v.f), "fire", true, int(v.sys)) # (its call names you)
				_answer(int(v.f), n.position)
		# a plea: a card dropped to be let go
		if int(v.lt) >= 0 and not v.pleaded and v.shield <= 0.0 and _now - float(v.last_hit) > 0.6:
			v.pleaded = true
			var t: Dictionary = main.run.traders.list[int(v.lt)]
			if t.hand.size() >= 2:
				var j: int = t.hand.size() - 1
				var c: int = t.hand[j]
				t.hand.remove_at(j)
				t.paid.remove_at(j)
				var id := main.run.book_new("drift", [c], int(v.f) if v.seen and int(v.f) >= 0 else -1)
				lanes.tow.drift(id, n.position - n.forward() * 10.0, WRECK_LIFE)
				_wrecks[id] = {"at": n.position, "warned": false}
				main.hud.toast("ship", "Take it. Let us go.", Color(0.85, 0.8, 0.6))
		if n.hp <= 0.0:
			_kill(v)
			victims.remove_at(i)
			continue
		if n.position.distance_to(me) > FarSize.GONE + 100.0:
			lanes.tow.attached.erase(v.key)
			n.queue_free()
			victims.remove_at(i)


func _kill(v: Dictionary) -> void:
	var n: Pirate = v.node
	main._blast(n.position, 9.0, Color(1.0, 0.55, 0.2))
	lanes.tow.attached.erase(v.key)
	if int(v.lt) >= 0:
		var cards := main.run.traders.lose(int(v.lt))
		var marked := main.run.act(int(v.f), "kill", bool(v.seen), int(v.sys))
		var id := main.run.book_new("wreck", cards, int(v.f) if marked else -1)
		lanes.tow.drift(id, n.position, WRECK_LIFE)
		_wrecks[id] = {"at": n.position, "warned": false}
	else:
		main.run.act(int(v.f), "convoy", bool(v.seen), int(v.sys))
	if bool(v.seen):
		_answer(int(v.f), n.position)
	n.queue_free()


## Groups you struck stay hidden until you are well away (a lane trader's own data puts it back on its way).
func _unhide() -> void:
	for g in lanes.groups:
		if g.get("struck", false) and (g["p"] as Vector3).distance_to(main.ship.position) > FarSize.GONE + 200.0:
			g["struck"] = false
			g["away"] = false


# ---------------------------------------------------------------- pirates

func _pirates(delta: float) -> void:
	var run := main.run
	# every pirate band carries a small real hand; note where each hostile ship is, for its end
	for pr: Pirate in main.pirates:
		if not _watch.has(pr):
			var w := {"pos": pr.position, "hp": pr.hp, "fac": int(pr.get_meta("fac", -1)), "book": -1, "kill": pr.has_meta("kill")}
			if not pr.has_meta("kill"):
				w.book = run.pirate_hand(main.rng.randi_range(0, 2))
				lanes.tow.attached["p%d" % int(w.book)] = {"node": pr, "hand": run.books[w.book].cards if run.books.has(w.book) else [], "model": Data.PIRATE_MODEL}
			_watch[pr] = w
	for pr in _watch.keys():
		var w: Dictionary = _watch[pr]
		if not is_instance_valid(pr) or not (pr as Node).is_inside_tree():
			_ended(w)
			_watch.erase(pr)
			continue
		var p: Pirate = pr
		w.pos = p.position
		w.hp = p.hp
		# its shield comes back after a rest
		if p.has_meta("shield") and _now - float(p.get_meta("shield_t", 0.0)) > NPC_REST:
			p.set_meta("shield", minf(float(p.get_meta("shield_max")), float(p.get_meta("shield")) + NPC_CHARGE * 2.0 * delta))


## A hostile ship gone: killed (its cards drift where it died; a side's warship counts against you) or got away
## (a pirate sells what it carries at a lawless port).
func _ended(w: Dictionary) -> void:
	var run := main.run
	var killed := float(w.hp) <= 0.0
	if killed and bool(w.kill) and int(w.fac) >= 0:
		var sys := Data.system_at(w.pos)
		var seen := seen_at(w.pos)
		run.act(int(w.fac), "convoy", seen, sys)
	var id := int(w.book)
	if id < 0 or not run.books.has(id):
		return
	lanes.tow.attached.erase("p%d" % id)
	if killed and not run.book_cards(id).is_empty():
		lanes.tow.drift(id, w.pos, WRECK_LIFE)
		_wrecks[id] = {"at": w.pos, "warned": false}
	else:
		var port := RunState.lawless_port(w.pos)
		if port >= 0:
			run.book_close(id, port)


# ---------------------------------------------------------------- loose cards

## Flying through a wreck's loose cards scoops them, one a frame, as far as the hold allows; left behind or after
## WRECK_LIFE they go to the nearest port's back room.
func _scoop(_delta: float) -> void:
	var run := main.run
	var me := main.ship.position
	var reach := main.ship_size() * 3.0 + 8.0
	for id in _wrecks.keys():
		var w: Dictionary = _wrecks[id]
		var lw: Dictionary = lanes.tow.loose.get(id, {})
		if not run.books.has(id) or lw.is_empty():
			if run.books.has(id):
				run.book_close(id, _port_near(w.at))
			lanes.tow.loose.erase(id)
			_wrecks.erase(id)
			continue
		if float(lw.t) > float(lw.life) or me.distance_to(w.at) > WRECK_LEAVE:
			run.book_close(id, _port_near(w.at))
			lanes.tow.loose.erase(id)
			_wrecks.erase(id)
			continue
		var pts: Array = lw.pts
		for k in pts.size():
			var q: Vector3 = pts[k]
			if Vector2(q.x - me.x, q.z - me.z).length() > reach:
				continue
			if run.space() <= 0:
				if not w.warned:
					w.warned = true
					main.hud.toast("warn", "Hold full", Icon.AMBER)
				break
			var got := run.book_take(id, k)
			for c: int in got:
				lanes.tow.fly(c, q, me, 0.3, 4.0)
				main.hud.toast("check", "+1", Color(0.5, 0.95, 0.7))
			(lw.offs as Array).remove_at(k)
			break


func _port_near(p: Vector3) -> int:
	var best := 0
	var bd := INF
	for i in Data.markets():
		var d := p.distance_to(Data.planet_pos(i))
		if d < bd:
			bd = d
			best = i
	return best


# ---------------------------------------------------------------- bounty hunters

func _hunters(delta: float) -> void:
	if main.run.bounty < 1.0 or main.traffic == null or not main.traffic._free():
		return
	_hunt_t -= delta
	if _hunt_t > 0.0:
		return
	_hunt_t = HUNT_GAP
	var dir := Vector3(main.rng.randf_range(-1, 1), 0.0, main.rng.randf_range(-1, 1)).normalized()
	for k in 2:
		var pr := lanes.warship(Data.PIRATE_MODEL, Color(0.75, 0.7, 0.62))
		pr.set_meta("kill", true)
		pr.set_meta("fac", -1)
		pr.position = main.ship.position + dir * 850.0 + Vector3(-dir.z, 0.0, dir.x) * (k * 30.0 - 15.0)
		pr.heading = atan2(dir.x, dir.z)
		pr.rotation.y = pr.heading
		main.add_child(pr)
		main.pirates.append(pr)
	main.hud.toast("warn", "Bounty hunters", Color(1.0, 0.6, 0.3))


# ---------------------------------------------------------------- the eye

## The eye over what you are lined up on (a peaceful lane ship or a victim within reach), shown only while a deed
## there would be seen.
func _lined_up() -> void:
	var f := main.ship.forward()
	var me := main.ship.position
	var best: Vector3 = Vector3.INF
	var ba := 0.2
	for v in victims:
		if is_instance_valid(v.node):
			var to: Vector3 = (v.node as Node3D).position - me
			var a := f.angle_to(to)
			if to.length() < 300.0 and a < ba:
				ba = a
				best = (v.node as Node3D).position
	if best == Vector3.INF:
		for g in lanes.groups:
			if not g["near"] or g.get("away", false) or g["kind"] == "patrol":
				continue
			for m in g["members"]:
				var n: Node3D = m["node"]
				if n == null or not n.visible:
					continue
				var to := n.global_position - me
				var a := f.angle_to(to)
				if to.length() < 300.0 and a < ba:
					ba = a
					best = n.global_position
	if best == Vector3.INF or not seen_at(best) or main.cam.is_position_behind(best):
		_eye.target = Vector2.INF
	else:
		_eye.target = main.cam.unproject_position(best) + Vector2(0, -34)
	_eye.queue_redraw()


class _Eye extends Control:
	var target := Vector2.INF
	var edge := 0.0 # red at the screen's edges (your shield down), 0..1
	var band := Vector2.ZERO # the screen rows it may use: under the top bar, over the desk

	func _draw() -> void:
		if edge > 0.0 and band.y > band.x:
			var w := size.x * 0.11
			var r := Color(1.0, 0.18, 0.12, 0.42 * edge)
			var clear := Color(1.0, 0.18, 0.12, 0.0)
			var y0 := band.x
			var y1 := band.y
			var hy := (y1 - y0) * 0.08
			draw_polygon(PackedVector2Array([Vector2(0, y0), Vector2(w, y0), Vector2(w, y1), Vector2(0, y1)]),
				PackedColorArray([r, clear, clear, r]))
			draw_polygon(PackedVector2Array([Vector2(size.x - w, y0), Vector2(size.x, y0), Vector2(size.x, y1), Vector2(size.x - w, y1)]),
				PackedColorArray([clear, r, r, clear]))
			draw_polygon(PackedVector2Array([Vector2(0, y0), Vector2(size.x, y0), Vector2(size.x, y0 + hy), Vector2(0, y0 + hy)]),
				PackedColorArray([r, r, clear, clear]))
			draw_polygon(PackedVector2Array([Vector2(0, y1 - hy), Vector2(size.x, y1 - hy), Vector2(size.x, y1), Vector2(0, y1)]),
				PackedColorArray([clear, clear, r, r]))
		if target == Vector2.INF:
			return
		var c := Color(1.0, 0.82, 0.45, 0.95)
		var w := 15.0
		var pts := PackedVector2Array()
		for k in 17:
			var t := float(k) / 16.0
			pts.append(target + Vector2(lerpf(-w, w, t), -sin(t * PI) * 7.0))
		for k in 17:
			var t := float(k) / 16.0
			pts.append(target + Vector2(lerpf(w, -w, t), sin(t * PI) * 7.0))
		draw_polyline(pts, c, 2.0, true)
		draw_circle(target, 3.6, c)


# ---------------------------------------------------------------- skilled pirates dodge

## Pirates (not lane warships) you are lined up on within 200 may dodge sideways like your dash: skilled ones
## (SKILL_FROM on day 0 to SKILL_TO by day 150, decided once per ship), never without a tell: their engines flare
## and a glow sparks on the side they will go DODGE_TELL before the move; then 3 s before the next.
func _dodges(delta: float) -> void:
	var me := main.ship.position
	var f := main.ship.forward()
	var day_k := clampf(main.run.day / 150.0, 0.0, 1.0)
	for p: Pirate in main.pirates:
		if p.has_meta("kill") or p.leaving:
			continue
		if not p.has_meta("skilled"):
			p.set_meta("skilled", main.rng.randf() < lerpf(SKILL_FROM, SKILL_TO, day_k))
		if not bool(p.get_meta("skilled")):
			continue
		var d: Dictionary = _dodge.get(p, {})
		if d.is_empty():
			var to := p.position - me
			to.y = 0.0
			if to.length() < 200.0 and f.angle_to(to) < 0.12 and float(p.get_meta("dodge_cd", -100.0)) < _now \
					and main.rng.randf() < delta * 0.9:
				var side := Vector3(-to.z, 0.0, to.x).normalized() * (1.0 if main.rng.randf() < 0.5 else -1.0)
				_dodge[p] = {"tell": DODGE_TELL, "t": 0.0, "dir": side, "done": 0.0}
				Fx.burst(main, p.position + side * 4.0, "glow", Color(1.0, 0.55, 0.2) * 2.0, 10.0, DODGE_TELL, 0.4, 1.2)
				Fx.burst(main, p.position - p.forward() * 3.0, "flash", Color(1.0, 0.6, 0.3) * 1.8, 7.0, 0.25, 0.4, 1.3)
			continue
		if float(d.tell) > 0.0:
			d.tell = float(d.tell) - delta
			continue
		d.t = float(d.t) + delta
		var u := clampf(float(d.t) / DODGE_TIME, 0.0, 1.0)
		var e := u * u * (3.0 - 2.0 * u)
		p.position += (d.dir as Vector3) * DODGE_WIDE * (e - float(d.done))
		d.done = e
		if u >= 1.0:
			_dodge.erase(p)
			p.set_meta("dodge_cd", _now + 3.0)
	for p in _dodge.keys():
		if not is_instance_valid(p):
			_dodge.erase(p)


# ---------------------------------------------------------------- the band with your hand

## The band that downed you flies on with your cards toward a lawless port, at STOLEN_SPEED a game day, for
## STOLEN_DAYS; come within STOLEN_MEET of where it is and it is back in the world (one skilled pirate towing them,
## met 400 off and turning to fight): kill it and they drift free. Otherwise the book is sold there when the days run out (book_close).
func _stolen_begin(id: int, at: Vector3) -> void:
	var port := RunState.lawless_port(at)
	var to: Vector3 = Data.planet_pos(port) if port >= 0 else at + Vector3.FORWARD * 1000.0
	stolen = {"book": id, "from": Vector3(at.x, 0.0, at.z), "to": to, "port": port, "day": main.run.day,
		"until": main.run.day + STOLEN_DAYS, "ship": null}
	main.hud.toast("warn", Data.planet_name(port) if port >= 0 else "", Color(1.0, 0.4, 0.3))


## Where the band with your hand is now (Vector3.INF when there is none); the port it makes for is stolen.port.
func stolen_at() -> Vector3:
	if stolen.is_empty():
		return Vector3.INF
	var from: Vector3 = stolen.from
	var to: Vector3 = stolen.to
	var gone := (main.run.day - float(stolen.day)) * STOLEN_SPEED
	return from + (to - from).normalized() * minf(gone, from.distance_to(to))


func _stolen_step() -> void:
	if stolen.is_empty():
		return
	var run := main.run
	var id := int(stolen.book)
	if not run.books.has(id) or run.book_cards(id).is_empty():
		stolen = {}
		return
	var had: bool = stolen.ship != null
	var ship: Pirate = stolen.ship if had and is_instance_valid(stolen.ship) else null
	if had and ship == null:
		stolen = {} # (its end: killed, the cards drifting, or got away and sold: _ended)
		return
	if ship == null and run.day > float(stolen.until):
		if int(stolen.port) >= 0:
			run.book_close(id, int(stolen.port))
		stolen = {}
		return
	if ship == null and stolen_at().distance_to(main.ship.position) < STOLEN_MEET:
		var at := stolen_at()
		var me := main.ship.position
		if at.distance_to(me) > 400.0: # (met inside Main's fight reach, 450, or it would break off at once)
			at = me + (at - me).normalized() * 400.0
		var pr := Pirate.new()
		pr.setup(Models.fleet(Data.PIRATE_MODEL), Data.PIRATE_ENGINE)
		pr.position = at
		pr.hp = 25.0 + run.day * 0.35
		pr.damage = 5.0 + run.day / 25.0
		pr.set_meta("skilled", true)
		main.add_child(pr)
		main.pirates.append(pr)
		_watch[pr] = {"pos": at, "hp": pr.hp, "fac": -1, "book": id, "kill": false}
		lanes.tow.attached["p%d" % id] = {"node": pr, "hand": run.books[id].cards, "model": Data.PIRATE_MODEL}
		stolen.ship = pr
