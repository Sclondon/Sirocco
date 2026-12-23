class_name Traffic
extends Node
## Ships going about their business, met in the world instead of rolled at random (the user, 2026-12-20: "The
## events shouldnt just randomly pop up, you should have to run into the pirates, traders etc going about their
## business"). Placement, numbers and rules are Claude's picks (DESIGN.md, "Traffic"):
##   - Pirates lurk or patrol in groups, most on the lanes between systems, fewer inside systems, few near home.
##     They see the ship within `notice` and come for it; the pirate card (pay or fight) opens when they reach `meet`.
##     Outrun them past `lose` and they go back to their beat.
##   - Traders fly real routes between planets, stop at the far planet a while, then set off for another. Fly up to
##     one (within `hail`) and it hails you: the trader card.
##   - Traders take a Wheel gate when it makes their trip shorter; some pirate groups lurk by the gates' mouths
##     (scripts/gates.gd; Claude's picks, 2026-12-21).
##   - Wrecks drift where they were lost; fly into one to salvage it (as before).
##   - Ships live in a ring round the player: made 840-1100 away, gone past 1250, a cap per kind: both past
##     FarSize.GONE, where a ship is drawn at nothing, so none appears or vanishes in view (the user, 2026-12-22:
##     "ships often pop in an out of existence, they should instead just shrink when they get too far away").
##   - Nothing starts during a fold (you fold past them), in orbit round a planet (pirates hold off outside it), or
##     while another card or fight is on. Far off a ship shrinks to a speck, a glow in its engine colour, which fades
##     out by FarSize.GONE (_draw_far). A pirate leaving a fight flies off and shrinks away (depart); a wreck picked
##     up shrinks to nothing over a moment (vanish).

const SPAWN_MIN := 840.0
const SPAWN_MAX := 1100.0
const DESPAWN := 1250.0
const MAX_GROUPS := 2
const MAX_TRADERS := 0 # the hailing traders are the lane traffic's now (scripts/lanes.gd); was 4
const MAX_WRECKS := 0 # (the old wrecks: replaced by Derelicts, Piracy.wrecks)
const TRADER_SPEED := 34.0
const PIRATE_GLOW := Color(1.0, 0.3, 0.15)
const TRADER_GLOW := Color(1.0, 0.75, 0.35)

var main: Main
var enabled := true # tools turn traffic off to film other things
var pirate_rate := 1.0 # how often pirate groups turn up (0 none)
var notice := 240.0 # pirates see the ship within this
var meet := 75.0 # the pirate card opens within this
var lose := 520.0 # pirates give up beyond this
var hail := 45.0 # a trader hails within this (times the hull's size)
## Hails are something you run into, not pop-ups (the coordinator, 2026-12-23, after a release check met ~12 trader
## hails in a row flying to Earth, one every 2-3 s): one shared pause after ANY encounter (hail_days game days AND
## hail_wait seconds of flight, whichever is longer), never from a ship landing or lifting off, never near a planet
## (hail_planet_clear from any surface: landing, or an orbit about to catch you), never the same ship
## twice, and only when you fly up to it on purpose (heading at it within hail_aim, or slowed under hail_slow of top
## speed near it). Pirates keep their own rule but wait pirate_pause seconds of flight after another encounter.
## Numbers Claude's (the coordinator's starting points).
var hail_days := 3.0
var hail_wait := 90.0
var hail_planet_clear := 250.0
var hail_aim := deg_to_rad(25.0)
var hail_slow := 0.5
var pirate_pause := 20.0
var tow_days := 3.0 # after being downed and towed, no band comes for this many days AND tow_wait seconds of flight
var tow_wait := 90.0 # (the coordinator, 2026-12-23: a pirate waited by the port and robbed you again)
var _tow_day := -1000.0
var _tow_flown := 1000.0
var takeoff_clear := 6.0 # seconds of flight after leaving a port before any meeting but pirates (an envoy came on the first frame)
var _since_port := 0.0
var _met_day := -1000.0 # the game day of the last encounter of any kind
var _flown := 0.0 # seconds flown since then (step runs only in flight)
var groups: Array[Dictionary] = [] # {ships: Array[Pirate], posts: Array[Vector3], post: int, hunting: bool, calm: float}
var traders: Array[Dictionary] = [] # {node, to: int, wait: float, hailed: bool}
var rng := RandomNumberGenerator.new()
var _t_pirate := 4.0
var _t_trader := 0.5
var _t_wreck := 8.0
var _going: Array[Dictionary] = [] # ships and wrecks on their way out of sight: {node, vel} or {node, t, life}


func _ready() -> void:
	rng.randomize()


## Any encounter box (pirates, traders, wrecks, the tow, Main's own) starts the shared pause.
func _process(_delta: float) -> void:
	if main != null and main.run != null and main.state == Main.S.POPUP:
		_met_day = main.run.day
		_flown = 0.0
	if main != null and main.state == Main.S.PORT:
		_since_port = 0.0


## Can ship or group at pos hail the player now (the rules above)? Lanes and traders both ask.
func may_hail(pos: Vector3) -> bool:
	if not _may_meet():
		return false
	var s: Ship = main.ship
	var to := pos - s.position
	to.y = 0.0
	if to.length() > hail * _reach_k():
		return false
	var aimed := to.length() < 1.0 or s.forward().dot(to.normalized()) > cos(hail_aim)
	return aimed or s.speed < hail_slow * maxf(s.max_speed, 1.0)


## The shared part of every meeting that comes to you or that you fly up to: free, the pause after the last encounter
## run out, clear of planets. Envoys ask this as it is (Main._take_news).
func may_meet() -> bool:
	return _may_meet()


func _may_meet() -> bool:
	if not enabled or not _free() or _flown < hail_wait or main.run.day - _met_day < hail_days or _since_port < takeoff_clear:
		return false
	var s: Ship = main.ship
	for i in Data.PLANETS.size():
		if s.position.distance_to(Data.planet_pos(i)) < Data.planet_radius(i) + hail_planet_clear:
			return false
	return true


## Can a faction patrol stop or attack the player now (Lanes, by run.patrol_mood)? The hails' shared pause and
## planet clearance (the coordinator, 2026-12-23: two inspections and an envoy came on one flight to Earth, the last
## 31 m over it; only pirates may come sooner); how often is Lanes' (inspection_gap, in days). The patrol comes to
## you, so no "on purpose".
func may_stop() -> bool:
	return _may_meet()


## A meeting with pirates: their own rule, after the shared short pause, and never in the calm after a tow.
func _pirates_free() -> bool:
	return _free() and _flown >= pirate_pause and not after_tow_calm()


## Downed and towed (Piracy, after Main._wrecked): the calm starts now.
func after_tow() -> void:
	_tow_day = main.run.day
	_tow_flown = 0.0


## The calm after a tow: no pirate band, bounty hunters or ambush (the thieves only if you hunt them).
func after_tow_calm() -> bool:
	return main.run != null and (main.run.day - _tow_day < tow_days or _tow_flown < tow_wait)


## Called by Main._fly each frame.
func step(delta: float) -> void:
	if main.run == null:
		return
	_flown += delta
	_since_port += delta
	_tow_flown += delta
	_step_groups(delta)
	_step_traders(delta)
	_step_going(delta)
	_draw_far()
	if not enabled:
		return
	_t_pirate -= delta
	_t_trader -= delta
	_t_wreck -= delta
	if _t_pirate <= 0.0:
		_t_pirate = rng.randf_range(10.0, 16.0)
		if groups.size() < MAX_GROUPS:
			_try_pirates()
	if _t_trader <= 0.0:
		_t_trader = rng.randf_range(6.0, 11.0)
		if traders.size() < MAX_TRADERS:
			_try_trader()
	if _t_wreck <= 0.0:
		_t_wreck = rng.randf_range(18.0, 30.0)
		if main.derelicts.size() < MAX_WRECKS and rng.randf() < 0.5:
			var p := _spot(FarSize.SPECK + FarSize.MODEL_FADE + 40.0, 860.0, 1.0)
			if p != Vector3.INF:
				_wreck(p)


## Can a meeting start now?
const PIRATES_MAX := 3 # a band is two ships early, three at most later (the coordinator, 2026-12-23)
const AMBUSH_OPEN := 500.0 # a band waits at least this far from any planet's or sun's surface
const SAFE_DAYS := 5.0
const SAFE_REACH := 2500.0


func _free() -> bool:
	return main.state == Main.S.FLY and not main.fold.busy() and main.near_planet < 0 and main.orbit_body < 0 \
		and main.pirates.is_empty() and not in_fight()


## A fight going on (Fight.in_fight): no box of any kind opens during one (the coordinator, 2026-12-23).
func in_fight() -> bool:
	return main.lanes != null and main.lanes.piracy != null and main.lanes.piracy.fight.in_fight()


func clear() -> void:
	for o in _going:
		if is_instance_valid(o["node"]):
			(o["node"] as Node).queue_free()
	_going.clear()
	for g in groups:
		for p in g["ships"]:
			p.queue_free()
	groups.clear()
	for t in traders:
		t["node"].queue_free()
	traders.clear()


# ---------------------------------------------------------------- where things go

## A random point between rmin and rmax from the player, mostly ahead (within ahead_spread radians), clear of every
## planet and star and inside the map; Vector3.INF when none was found.
func _spot(rmin: float, rmax: float, ahead_spread: float) -> Vector3:
	var s := main.ship
	for k in 8:
		var a := s.heading + rng.randf_range(-ahead_spread, ahead_spread)
		if rng.randf() < 0.25:
			a = rng.randf() * TAU
		var p := Vector3(s.position.x, 0.0, s.position.z) + Vector3(-sin(a), 0.0, -cos(a)) * rng.randf_range(rmin, rmax)
		if _clear(p, 150.0):
			return p
	return Vector3.INF


func _clear(p: Vector3, pad: float) -> bool:
	if p.length() > Data.WORLD_EDGE - 60.0:
		return false
	for i in Data.PLANETS.size():
		if p.distance_to(Data.planet_pos(i)) < Data.planet_radius(i) + pad:
			return false
	for s in Data.SYSTEMS.size():
		if p.distance_to(Data.system_pos(s)) < Data.star_radius(s) * maxf(main.star_big, 1.0) + pad:
			return false
	return true


## The lane between two systems nearest p: [distance, direction along it].
func _lane(p: Vector3) -> Array:
	var best := INF
	var dir := Vector3.FORWARD
	for a in Data.SYSTEMS.size():
		for b in range(a + 1, Data.SYSTEMS.size()):
			var pa := Data.system_pos(a)
			var pb := Data.system_pos(b)
			var ab := pb - pa
			var t := clampf((p - pa).dot(ab) / ab.length_squared(), 0.0, 1.0)
			var d := p.distance_to(pa + ab * t)
			if d < best:
				best = d
				dir = ab.normalized()
	return [best, dir]


## How likely pirates are at p: few in the home system, some in other systems, most in the open, most of all on
## the lanes between systems; more when the hold is worth more.
func danger(p: Vector3) -> float:
	var sys := Data.system_at(p)
	var d := 1.0
	if sys == Data.planet_system(0):
		d = 0.12
	elif sys >= 0:
		d = 0.4 * pow(Data.system_danger(sys), 2.0) # (Sable, round the blue spice world, is pirate country: 1.3)
	elif float(_lane(p)[0]) < 220.0:
		d = 1.4
	var spice := 0.0
	for g: int in Data.SPICES: # (every grade)
		spice += main.run.cargo[g] * Data.good_base(g)
	return d * (1.0 + minf((main.run.cargo_value() + spice) / 3000.0, 0.6)) # (pirates like a hold of spice)


# ---------------------------------------------------------------- pirates

func _try_pirates() -> void:
	if after_tow_calm():
		return
	# no pirates near home in the first days (the coordinator's call: a start to learn in)
	if main.run != null and main.run.day < SAFE_DAYS \
			and main.ship.position.distance_to(Data.planet_pos(main.run.home)) < SAFE_REACH:
		return
	var p := _spot(SPAWN_MIN, SPAWN_MAX, 1.3)
	var lurk := false
	if main.gates != null and rng.randf() < 0.4:
		# waiting by a gate's mouth for whoever comes through
		var q := main.gates.lurk_spot(main.ship.position, SPAWN_MIN, SPAWN_MAX * 1.2, rng)
		if q != Vector3.INF and _clear(q, 60.0):
			p = q
			lurk = true
	var prey: Dictionary = {}
	var prey_at: Array[Vector3] = []
	var dz := Data.system_danger(Data.system_at(main.ship.position)) if Data.system_at(main.ship.position) >= 0 else 1.0
	if not lurk and main.lanes != null and rng.randf() < minf(0.5 * dz, 0.9):
		# lying in wait off the way ahead of a spice convoy (spice is what pirates want most)
		var sp := main.lanes.spice_ahead(main.ship.position, SPAWN_MAX * 1.6, 380.0)
		if not sp.is_empty():
			var f: Vector3 = sp[2]
			var q: Vector3 = (sp[1] as Vector3) + Vector3(-f.z, 0.0, f.x) * rng.randf_range(170.0, 240.0) \
				* (1.0 if rng.randf() < 0.5 else -1.0)
			var dq := q.distance_to(main.ship.position)
			if dq > SPAWN_MIN and dq < SPAWN_MAX * 1.3 and _clear(q, 60.0):
				p = q
				prey = sp[0]
				prey_at = [q]
	if p == Vector3.INF:
		return
	if not lurk and rng.randf() * 2.2 > danger(p) * pirate_rate * (1.6 if not prey.is_empty() else 1.0):
		return
	# few ships, so a fight reads on a phone (the coordinator, 2026-12-23): two early, three at most later
	var n := 2
	if main.run.day > 40.0 and rng.randf() < 0.5:
		n = 3
	var ps := Data.system_at(p)
	if not prey.is_empty() or (ps >= 0 and rng.randf() < Data.system_danger(ps) - 1.0):
		n = mini(n + 1, PIRATES_MAX) # bigger bands for a spice convoy, and in pirate country (Sable)
	var posts: Array[Vector3] = [p]
	var lane := _lane(p)
	if not prey.is_empty():
		posts = prey_at
	elif not lurk and main.lanes != null:
		# a band in ambush off the edge of a trade lane, not in it (the lanes are patrolled); inside pirate country
		# (system_danger over 1, Sable) the system's own ways too
		var ln := main.lanes.nearest(p, ps >= 0 and Data.system_danger(ps) > 1.0)
		if float(ln[0]) < 600.0:
			var along: Vector3 = ln[1]
			var side := Vector3(-along.z, 0.0, along.x) * (1.0 if rng.randf() < 0.5 else -1.0)
			var q: Vector3 = (ln[2] as Vector3) + side * rng.randf_range(170.0, 260.0)
			if _clear(q, 60.0) and q.distance_to(main.ship.position) > SPAWN_MIN: # (made out of sight only)
				p = q
				posts = [p]
	elif not lurk and float(lane[0]) < 260.0 and rng.randf() < 0.6:
		# a patrol up and down the lane
		var along: Vector3 = lane[1]
		posts = [p - along * 220.0, p + along * 220.0]
	if not _clear(p, AMBUSH_OPEN): # (ambushes only in open space: nothing big sweeps through a fight)
		return
	_add_group(p, n, posts, false)
	groups[groups.size() - 1]["prey"] = prey


func _add_group(p: Vector3, n: int, posts: Array[Vector3], hunting: bool) -> void:
	var ships: Array[Pirate] = []
	var day := main.run.day
	for j in n:
		var pr := Pirate.new()
		pr.setup(Models.fleet(Data.PIRATE_MODEL))
		pr.position = p + Vector3(rng.randf_range(-20.0, 20.0), 0.0, rng.randf_range(-20.0, 20.0)) + Vector3.RIGHT * j * 16.0
		pr.heading = rng.randf() * TAU
		pr.rotation.y = pr.heading
		pr.max_speed = 44.0 + day * 0.07
		pr.hp = 25.0 + day * 0.35
		pr.damage = 5.0 + day / 25.0
		pr.slot = Vector3(j * 16.0, 0.0, j * 9.0)
		main.add_child(pr)
		_beacon(pr, PIRATE_GLOW)
		pr.model.scale = Vector3.ONE * 0.001 # (made out of sight: _draw_far sizes it)
		ships.append(pr)
	groups.append({"ships": ships, "posts": posts, "post": 0, "hunting": hunting, "calm": 0.0, "aim": posts[0]})


func _step_groups(delta: float) -> void:
	var s := main.ship
	for gi in range(groups.size() - 1, -1, -1):
		var g: Dictionary = groups[gi]
		var ships: Array = g["ships"]
		if ships.is_empty():
			groups.remove_at(gi)
			continue
		var lead: Pirate = ships[0]
		var dist := INF
		for p in ships:
			dist = minf(dist, p.position.distance_to(s.position))
		if dist > DESPAWN:
			for p in ships:
				p.queue_free()
			groups.remove_at(gi)
			continue
		g["calm"] = maxf(0.0, float(g["calm"]) - delta)
		Pirate.separate(ships, 14.0)
		var orbiting := main.orbit_body >= 0 or main.near_planet >= 0
		if not g["hunting"]:
			if enabled and dist < notice and float(g["calm"]) <= 0.0 and not main.fold.busy() and not orbiting \
					and main.state == Main.S.FLY:
				g["hunting"] = true
				main.hud.toast("pirate", "", Color(1.0, 0.4, 0.3))
		elif dist > lose:
			g["hunting"] = false
			g["calm"] = 20.0
		if g["hunting"]:
			var target := s.position
			if orbiting:
				# hold off outside the orbit and wait
				var i: int = main.orbit_body if main.orbit_body >= 0 else main.near_planet
				var c := main.body_pos(i)
				var out := lead.position - c
				out.y = 0.0
				target = c + out.normalized() * (main.body_radius(i) + main.body_reach(i) + 90.0)
			for p in ships:
				if orbiting:
					p.cruise(delta, target + p.slot, 0.6)
				else:
					p.step(delta, s.position, s.forward() * s.speed) # no shots before the card
				main._push_out(p, 5.0)
			if dist < meet and _pirates_free():
				groups.remove_at(gi)
				main.meet_pirates(ships)
			continue
		# about their business: to the current post, then the next
		var aim: Vector3 = g["aim"]
		var prey: Dictionary = g.get("prey", {})
		if not prey.is_empty() and (prey["p"] as Vector3).distance_to(lead.position) < 420.0:
			# their spice convoy has come: close on it (its escorts shoot back)
			var cp: Vector3 = prey["p"]
			for p in ships:
				p.cruise(delta, cp + (lead.position - cp).normalized() * 70.0 + p.slot, 0.9)
				main._push_out(p, 5.0)
			continue
		if lead.position.distance_to(aim) < 25.0:
			var posts: Array = g["posts"]
			g["post"] = (int(g["post"]) + 1) % posts.size()
			var base: Vector3 = posts[g["post"]]
			aim = base + Vector3(rng.randf_range(-90.0, 90.0), 0.0, rng.randf_range(-90.0, 90.0))
			if not _clear(aim, 40.0):
				aim = base
			g["aim"] = aim
		for p in ships:
			p.cruise(delta, aim + p.slot, 0.45)
			main._push_out(p, 5.0)


# ---------------------------------------------------------------- traders

func _try_trader() -> void:
	var me := Vector3(main.ship.position.x, 0.0, main.ship.position.z)
	for k in 6:
		var ports := Data.markets() # traders run between ports only
		var a: int = ports[rng.randi_range(0, ports.size() - 1)]
		ports.erase(a)
		var b: int = ports[rng.randi_range(0, ports.size() - 1)]
		var pa := Data.planet_pos(a)
		var pb := Data.planet_pos(b)
		var picks: Array[Vector3] = []
		for j in 41:
			var q := pa.lerp(pb, j / 40.0)
			var d := q.distance_to(me)
			if d > SPAWN_MIN and d < SPAWN_MAX and _clear(q, 30.0):
				picks.append(q)
		if picks.is_empty():
			continue
		_add_trader(picks[rng.randi_range(0, picks.size() - 1)], b)
		return


func _add_trader(p: Vector3, to: int) -> Node3D:
	var tm := String(Data.TRADER_MODELS[rng.randi_range(0, Data.TRADER_MODELS.size() - 1)])
	var t := Models.fleet(tm)
	var tg := EngineGlow.new()
	t.get_child(0).add_child(tg)
	tg.setup(Data.engine_for(tm))
	tg.power = 0.8
	t.position = p
	var to_v := Data.planet_pos(to) - p
	t.rotation.y = atan2(-to_v.x, -to_v.z)
	main.add_child(t)
	_beacon(t, TRADER_GLOW)
	t.get_child(0).scale = Vector3.ONE * 0.001
	traders.append({"node": t, "to": to, "wait": 0.0, "hailed": false, "via": _via(p, to), "in": false})
	return t


func _step_traders(delta: float) -> void:
	var s := main.ship
	for i in range(traders.size() - 1, -1, -1):
		var tr: Dictionary = traders[i]
		var t: Node3D = tr["node"]
		var dist := t.position.distance_to(s.position)
		if dist > DESPAWN:
			t.queue_free()
			traders.remove_at(i)
			continue
		if float(tr["wait"]) > 0.0:
			# docked at a planet for a while, then off to another
			tr["wait"] = float(tr["wait"]) - delta
			if float(tr["wait"]) <= 0.0:
				var from: int = tr["to"]
				var ports := Data.markets()
				ports.erase(from)
				var nxt: int = ports[rng.randi_range(0, ports.size() - 1)]
				tr["to"] = nxt
				tr["hailed"] = false
				var way := (Data.planet_pos(nxt) - Data.planet_pos(from)).normalized()
				t.position = Data.planet_pos(from) + way * (Data.planet_radius(from) + 20.0)
				t.rotation.y = atan2(-way.x, -way.z)
				t.show()
				tr["via"] = _via(t.position, nxt)
				tr["in"] = false
			continue
		var goal := Data.planet_pos(tr["to"])
		var turn := 0.8
		var via: Dictionary = tr["via"]
		if not via.is_empty():
			# by a gate: to just off its mouth, then in along the axis
			var gi: int = via["g"]
			var sgn: float = via["sgn"]
			var ent := main.gates.entry(gi, sgn)
			if not tr["in"] and t.position.distance_to(ent) < 60.0:
				tr["in"] = true
			if tr["in"]:
				var ax: Vector3 = main.gates.gates[gi]["axis"]
				var r: Vector3 = t.position - (main.gates.gates[gi]["pos"] as Vector3)
				goal = (main.gates.gates[gi]["pos"] as Vector3) + ax * (r.dot(ax) + sgn * 80.0)
				turn = 2.5
			else:
				goal = ent
		var to_v := goal - t.position
		var want := atan2(-to_v.x, -to_v.z)
		t.rotation.y += clampf(wrapf(want - t.rotation.y, -PI, PI), -turn * delta, turn * delta)
		var h := t.rotation.y
		var was := t.position
		t.position += Vector3(-sin(h), 0.0, -cos(h)) * TRADER_SPEED * delta
		if main.gates != null and main.gates.carry(t, was, Gates.BORE) != Vector3.ZERO:
			tr["via"] = {}
			tr["in"] = false
		main._push_out(t, 8.0)
		to_v = Data.planet_pos(tr["to"]) - t.position
		if to_v.length() < Data.planet_radius(tr["to"]) + 25.0:
			t.hide()
			tr["wait"] = rng.randf_range(5.0, 10.0)
			continue
		if not tr["hailed"] and may_hail(t.position):
			tr["hailed"] = true # (never reset: one ship hails once)
			main.meet_trader(t)


## How far reaches grow with the hull (the carrier agent's Main.reach_k when it is there; ship_size grew 2.5x).
func _reach_k() -> float:
	return float(main.call("reach_k")) if main.has_method("reach_k") else main.ship_size()


## A trader's way to planet `to` from p through a gate, when shorter (else empty).
func _via(p: Vector3, to: int) -> Dictionary:
	return main.gates.route(p, Data.planet_pos(to)) if main.gates != null else {}


# ---------------------------------------------------------------- wrecks and dev

func _wreck(p: Vector3) -> void:
	var d := Models.derelict()
	d.position = p
	d.visible = false # (made out of sight: _draw_far sizes it)
	main.add_child(d)
	main.derelicts.append(d)


## Dev panel and test shots: a meeting of kind k (0 pirates, 1 wreck, 2 trader) right now.
func dev_spawn(k: int) -> void:
	var s := main.ship
	match k:
		0:
			var n := 1 + (1 if main.run.day > 40.0 else 0)
			var p := s.position + s.forward() * 180.0
			p.y = 0.0
			_add_group(p, n, [p] as Array[Vector3], true)
			var g: Dictionary = groups.pop_back()
			for pr in g["ships"]:
				var to: Vector3 = s.position - pr.position
				pr.heading = atan2(-to.x, -to.z)
				pr.rotation.y = pr.heading
			main.meet_pirates(g["ships"])
		1:
			if main.lanes != null and main.lanes.piracy != null and main.lanes.piracy.wrecks != null:
				main.lanes.piracy.wrecks.dev_spawn()
			else:
				var p := s.position + s.forward() * 130.0
				p.y = 0.0
				_wreck(p)
		2:
			var p := s.position + s.forward() * 40.0 * _reach_k() + s.right() * 14.0 * _reach_k()
			p.y = 0.0
			var near := 0
			var nd := INF
			for i in Data.PLANETS.size():
				var d := p.distance_to(Data.planet_pos(i))
				if d < nd and d > 200.0 and Data.is_market(i):
					nd = d
					near = i
			var t := _add_trader(p, near)
			traders[-1]["hailed"] = true
			t.rotation.y = s.heading + 0.25
			main.meet_trader(t)


# ---------------------------------------------------------------- seen from afar

## A soft glow in the ship's engine colour: its speck when far off (FarSize.light_k).
func _beacon(n: Node3D, c: Color) -> void:
	var b := Fx.sprite("glow", c * 1.6, 1.0)
	b.name = "Beacon"
	b.visible = false
	n.add_child(b)


## Where the ship stands for sizes: the player's ship, or the camera when the ship is hidden (the title).
func _from() -> Vector3:
	if main.ship != null and main.ship.visible:
		return main.ship.position
	return Vector3(main.cam.global_position.x, 0.0, main.cam.global_position.z)


func _dist(from: Vector3, p: Vector3) -> float:
	return main.gates.seen(from, p) if main.gates != null else from.distance_to(p)


## Every frame: each ship's model scaled by FarSize.model_k and its speck by light_k (pirates met or not, traders,
## ships on their way out), and wrecks shrunk the same (they have no speck). Cheap: a few sums per ship, a handful
## of ships.
func _draw_far() -> void:
	var from := _from()
	var cam_p := main.cam.global_position
	for g in groups:
		for p in g["ships"]:
			_size_ship(p, p.model, from, cam_p, 1.0)
	for p in main.pirates:
		_size_ship(p, p.model, from, cam_p, 1.0)
	for t in traders:
		var n: Node3D = t["node"]
		_size_ship(n, n.get_child(0) as Node3D, from, cam_p, 1.0)
	for d in main.derelicts:
		var k := FarSize.model_k(_dist(from, d.position))
		d.visible = k > 0.0
		d.scale = Vector3.ONE * maxf(k, 0.001)
	for o in _going:
		if o.has("vel"):
			var n: Node3D = o["node"]
			_size_ship(n, (n as Pirate).model, from, cam_p, 1.0)


## Sizes one ship's model (m) and speck by its distance; fade: a share on top (0 hides it).
func _size_ship(n: Node3D, m: Node3D, from: Vector3, cam_p: Vector3, fade: float) -> void:
	var d := _dist(from, n.position)
	if m != null:
		var k := FarSize.model_k(d) * fade
		m.visible = k > 0.0
		m.scale = Vector3.ONE * maxf(k, 0.001)
	var b := n.get_node_or_null("Beacon") as Node3D
	if b != null:
		var l := FarSize.light_k(d) * fade
		b.visible = l > 0.0
		b.scale = Vector3.ONE * maxf(n.global_position.distance_to(cam_p) * FarSize.PX * l, 0.001)


## A pirate that has left the fight (or got away): it flies on away from the ship, shrinking to a speck and to
## nothing, and is freed there; nothing shoots it or is shot by it any more.
func depart(p: Pirate) -> void:
	var away := p.position - main.ship.position
	away.y = 0.0
	var f := p.forward()
	if away.length() > 1.0 and f.dot(away.normalized()) < 0.3:
		f = away.normalized() # (turned to fly off, not back through)
	p.heading = atan2(-f.x, -f.z)
	p.rotation.y = p.heading
	_going.append({"node": p, "vel": f * maxf(p.max_speed, 30.0)})


## Something that must go while near (a wreck picked up): shrinks to nothing over t seconds where it is, then freed.
func vanish(n: Node3D, t: float) -> void:
	_going.append({"node": n, "t": t, "life": t, "s0": n.scale})


func _step_going(delta: float) -> void:
	var from := _from()
	for i in range(_going.size() - 1, -1, -1):
		var o: Dictionary = _going[i]
		var n: Node3D = o["node"]
		if not is_instance_valid(n):
			_going.remove_at(i)
			continue
		if o.has("vel"):
			var v: Vector3 = o["vel"]
			var sp := v.length()
			v = v.slerp(Solids.steer(n.position, v, sp, 10.0) * sp, minf(1.0, delta * 1.5)) # (round anything in the way)
			o["vel"] = v
			n.position += v * delta
			if v.length() > 0.1:
				n.rotation.y = atan2(-v.x, -v.z)
			if _dist(from, n.position) > FarSize.GONE + 20.0:
				n.queue_free()
				_going.remove_at(i)
			continue
		o["life"] = float(o["life"]) - delta
		var k := clampf(float(o["life"]) / maxf(float(o["t"]), 0.001), 0.0, 1.0)
		n.scale = (o["s0"] as Vector3) * maxf(k * k, 0.001)
		if k <= 0.0:
			n.queue_free()
			_going.remove_at(i)
