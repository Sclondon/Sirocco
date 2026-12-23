class_name Skirmish
extends Node
## Skirmishes (the coordinator's brief, 2026-12-23, on the territory rules): in a contested system (RunState.contested_by)
## (its reach and AROUND past it) the holder's and the rival's patrols fight each other within sight of the player, on and off. Two or three warships
## a side (Lanes.warship: their designs, hull tint, engines, PATROL_HP), made past FarSize.GONE on either side of a
## meeting point in open space ahead of the player (never on a planet's approach or by a sun), flying in and fighting
## ship to ship with their own bolts. The player may pass, or join in: their shots hit these ships too (Main's bullet
## and aim hooks: hit(), ships()); at the end each side the player hit is displeased and the other pleased
## (rep_event, capped), and the side left flying gets a push in that system's territory (more if the player helped
## it). Out of sight nothing is fought: the territory tick's sum is the war. Survivors fly off (Traffic.depart) and are
## freed out of sight. Rules and numbers Claude's.

const MEET_AHEAD := 380.0 # the meeting point, this far from the player
const START_OUT := 800.0 # each side starts this far either side of it (both past GONE from the player)
const PLANET_CLEAR := 260.0 # the meeting point keeps this off every planet's surface (and the player too)
const AROUND := 1000.0 # a system's fights happen within its reach and this far round it (systems are ~500 across)
const FIRST_WAIT := 15.0 # seconds of flight in a contested system before the first
const WAIT_MIN := 60.0 # between skirmishes, seconds of flight
const WAIT_MAX := 120.0
const FIGHT_MAX := 75.0 # a fight left standing this long breaks off
const SHOT_SPEED := 170.0
const SHOT_DMG := 9.0
const HIT_CHANCE := 0.7
const REP_HIT := 1.5 # per hit by the player: the side hit loses this, at most REP_CAP a skirmish
const REP_HELP := 1.0 # ... and the other gains this, at most HELP_CAP
const REP_CAP := 12.0
const HELP_CAP := 8.0
const PUSH := 0.2 # the winner's push in that system (RunState territory push, which fades by PUSH_EASE a day)
const PUSH_HELPED := 0.15 # more if the player hit the loser

var main: Main
var system := -1
var sides: Array = [-1, -1] # [holder, rival] factions
var crews: Array = [[], []] # Pirate nodes per side, alive
var _shots: Array = [] # {node, vel, life, to (Pirate), dmg}
var _hits := [0, 0] # player's hits on each side
var _wait := FIRST_WAIT
var _t := 0.0
var _run = null
var fights := 0 # skirmishes begun this run (for checks)
var last := {} # the last one's outcome (for checks): {system, winner, hits}


func running() -> bool:
	return system >= 0


## Every ship of the skirmish (for the player's aim).
func ships() -> Array:
	return crews[0] + crews[1]


## A player's bullet at pos: hits a skirmish ship within reach? Damages it and counts the hit.
func hit(pos: Vector3, dmg: float) -> bool:
	for si in 2:
		for p: Pirate in crews[si]:
			if p.position.distance_to(pos) < 4.5:
				p.hp -= dmg
				_hits[si] += 1
				return true
	return false


func _process(delta: float) -> void:
	if main == null or main.run == null:
		return
	if main.run != _run: # a new run: nothing carries over
		_run = main.run
		_end(-1, true)
		_wait = FIRST_WAIT
		fights = 0
	if main.state != Main.S.FLY:
		return
	if running():
		_fight(delta)
		_size()
		return
	var s := around(main.ship.position)
	if s < 0 or main.run.contested_by(s) < 0 or int(main.run.territory[s].f) < 0:
		return
	_wait -= delta
	if _wait <= 0.0 and main.traffic != null and main.traffic._free():
		begin(s)


## Starts one in system s if a meeting point in open space can be found (tools call it to force one).
func begin(s: int) -> bool:
	if main.run.contested_by(s) < 0 or int(main.run.territory[s].f) < 0:
		return false
	var at := _spot()
	if at == Vector3.INF:
		_wait = 5.0 # (try again shortly)
		return false
	system = s
	sides = [int(main.run.territory[s].f), main.run.contested_by(s)]
	_hits = [0, 0]
	_t = 0.0
	fights += 1
	var to := at - main.ship.position
	to.y = 0.0
	var across := Vector3(-to.z, 0.0, to.x).normalized()
	for si in 2:
		var fleet: Array = main.lanes.fleet_for(s) if si == 0 else []
		if fleet.is_empty():
			fleet = main.lanes.fleet_for(_seat(sides[si]))
		var n := main.rng.randi_range(2, 3)
		var from := at + across * START_OUT * (1.0 if si == 0 else -1.0)
		for i in n:
			var designs: Array = fleet[1]
			var p: Pirate = main.lanes.warship(String(designs[i % designs.size()]), fleet[0])
			p.position = from + Vector3((i - 1) * 22.0, 0.0, (i % 2) * 18.0)
			p.heading = atan2(-(at - from).x, -(at - from).z)
			p.rotation.y = p.heading
			p.max_speed = 44.0
			p.gap = 30.0
			p.cooldown = main.rng.randf_range(0.5, 2.0)
			p.fire_interval = 1.4
			main.traffic._beacon(p, fleet[0])
			main.add_child(p)
			crews[si].append(p)
	_size()
	return true


## The system whose ground point p is on: within its reach and AROUND past it, the nearest star; -1 in deep space.
static func around(p: Vector3) -> int:
	var best := -1
	var bd := INF
	for s in Data.SYSTEMS.size():
		var d := Vector2(p.x - Data.system_pos(s).x, p.z - Data.system_pos(s).z).length()
		if d < Data.system_reach(s) + AROUND and d < bd:
			bd = d
			best = s
	return best


## The seat system of faction f.
func _seat(f: int) -> int:
	var n := String((Data.FACTIONS[f].systems as Array)[0])
	for s in Data.SYSTEMS.size():
		if Data.system_name(s) == n:
			return s
	return -1


## A meeting point MEET_AHEAD off the player, off to one side of the heading, clear of planets and suns; INF if none.
func _spot() -> Vector3:
	var me: Vector3 = main.ship.position
	for i in Data.PLANETS.size():
		if me.distance_to(Data.planet_pos(i)) < Data.planet_radius(i) + PLANET_CLEAR:
			return Vector3.INF
	var h: float = main.ship.heading
	for k in 8:
		var a := h + main.rng.randf_range(-1.2, 1.2)
		var at := me + Vector3(-sin(a), 0.0, -cos(a)) * MEET_AHEAD
		var ok := true
		for i in Data.PLANETS.size():
			if at.distance_to(Data.planet_pos(i)) < Data.planet_radius(i) + PLANET_CLEAR:
				ok = false
				break
		for s in Data.SYSTEMS.size():
			if ok and at.distance_to(Data.system_pos(s)) < Data.star_radius(s) * 1.25 + PLANET_CLEAR:
				ok = false
		if ok:
			return at
	return Vector3.INF


func _fight(delta: float) -> void:
	_t += delta
	Pirate.separate(ships(), 14.0)
	for si in 2:
		var foes: Array = crews[1 - si]
		for p: Pirate in crews[si]:
			var foe := _nearest(p, foes)
			if foe == null:
				continue
			if p.step(delta, foe.position, foe.forward() * foe.speed):
				_fire(p, foe)
	_step_shots(delta)
	for si in 2: # losses
		for i in range(crews[si].size() - 1, -1, -1):
			var p: Pirate = crews[si][i]
			if p.hp <= 0.0:
				main._blast(p.position, 9.0, Color(1.0, 0.55, 0.2))
				crews[si].remove_at(i)
				p.queue_free()
	var far := true
	for p: Pirate in ships():
		if p.position.distance_to(main.ship.position) < FarSize.GONE + 200.0:
			far = false
	if crews[0].is_empty() or crews[1].is_empty():
		_end(1 if crews[0].is_empty() else 0, false)
	elif _t > FIGHT_MAX or (far and _t > 20.0):
		_end(-1, false) # broke off (or the player left it behind): no winner


func _nearest(p: Pirate, list: Array) -> Pirate:
	var best: Pirate = null
	var bd := INF
	for q: Pirate in list:
		var d := p.position.distance_to(q.position)
		if d < bd:
			bd = d
			best = q
	return best


func _fire(p: Pirate, foe: Pirate) -> void:
	var from := p.position + p.forward() * 4.0
	var t := from.distance_to(foe.position) / SHOT_SPEED
	var aim := foe.position + foe.forward() * foe.speed * t
	if main.rng.randf() > HIT_CHANCE: # a miss: past it to one side
		aim += Vector3(main.rng.randf_range(-1, 1), 0.0, main.rng.randf_range(-1, 1)).normalized() * 14.0
	var dir := (aim - from).normalized()
	var b := Fx.bolt(false)
	main.add_child(b)
	b.position = from
	b.look_at(from + dir)
	_shots.append({"node": b, "vel": dir * SHOT_SPEED, "life": t + 0.25, "to": foe, "dmg": SHOT_DMG})


func _step_shots(delta: float) -> void:
	for i in range(_shots.size() - 1, -1, -1):
		var s: Dictionary = _shots[i]
		var n: Node3D = s["node"]
		n.position += (s["vel"] as Vector3) * delta
		s["life"] = float(s["life"]) - delta
		var to = s["to"]
		var struck: bool = is_instance_valid(to) and (to as Pirate).position.distance_to(n.position) < 5.0
		if struck:
			(to as Pirate).hp -= float(s["dmg"])
			Fx.impact(main, n.position, s["vel"], false, 0.8)
		if struck or float(s["life"]) <= 0.0:
			n.queue_free()
			_shots.remove_at(i)


## Ends it: winner side index (-1 none). Survivors fly off; the player's part settles reputation; the winner pushes.
func _end(winner: int, quiet: bool) -> void:
	if system < 0:
		return
	var run = main.run
	if not quiet and run != null:
		for si in 2:
			var h: int = _hits[si]
			if h > 0:
				var nm := Data.system_name(system)
				run.rep_event(sides[si], -minf(h * REP_HIT, REP_CAP), "Fired on their ships at %s" % nm)
				run.rep_event(sides[1 - si], minf(h * REP_HELP, HELP_CAP), "Fought beside them at %s" % nm)
		if winner >= 0 and run.territory.has(system):
			var push: Array = run.territory[system].push
			var w: int = sides[winner]
			push[w] = float(push[w]) + PUSH + (PUSH_HELPED if _hits[1 - winner] > 0 else 0.0)
	last = {"system": system, "winner": sides[winner] if winner >= 0 else -1, "hits": _hits.duplicate()}
	for si in 2:
		for p: Pirate in crews[si]:
			if quiet or main.traffic == null:
				p.queue_free()
			else:
				main.traffic.depart(p)
		crews[si] = []
	for s in _shots:
		(s["node"] as Node).queue_free()
	_shots.clear()
	system = -1
	_wait = main.rng.randf_range(WAIT_MIN, WAIT_MAX)


## Each ship's model and speck by its distance from the player (as Traffic sizes its own).
func _size() -> void:
	if main.traffic == null:
		return
	var from: Vector3 = main.traffic._from()
	var cam_p: Vector3 = main.cam.global_position
	for p: Pirate in ships():
		main.traffic._size_ship(p, p.model, from, cam_p, 1.0)
