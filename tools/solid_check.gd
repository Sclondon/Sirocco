extends SceneTree
## Ships flying through solid things (the user, 2026-12-22: "ships shouldint just fly straight through planets and
## stations etc"). Every frame, every ship drawn as a model (lane ships, pirates roaming, fighting and leaving,
## fighters, the player's carrier) is tested against what is drawn solid: planets, moons and suns (as drawn, both
## shrinks), stations and satellites (as drawn), the gates' tube walls and the black hole and pulsar. A ship counts
## as INSIDE when its centre is deeper than a third of its hull under the surface. Each time a ship goes from outside
## to inside is one ENTRY. Lane ships going down into the planet at their route's end (shrinking away, `dock` < 1) are
## not counted: that is their landing.
## Legs: busy lanes (cruise along the busiest lane out of home, fold through the next system), a capital with
## its patrols (sat by the loop), a pirate chase round a planet, and the player flying straight at a planet, a sun and
## a station at cruise and at fold speed. Plus a sweep of every lane group in the galaxy over 400 s of simulated time
## (true places, no drawing), which catches routes laid through bodies anywhere.
## "$G" --path . --audio-driver Dummy --fixed-fps 60 --position 400,1500 --resolution 390x844 -s res://tools/solid_check.gd

var main
var inside := {} # key -> true while inside something
var entries := 0
var leg_entries := 0
var frames_in := 0
var _ids := 0
var _bodies: Array = [] # this frame: [centre, radius, name]
var _skip := 2
var tested := 0
var closest := {} # what -> the least centre-to-surface gap this leg


func _initialize() -> void:
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame
		_measure()


## What is drawn solid this frame (current layer only), with drawn centres and radii.
func _collect() -> void:
	_bodies.clear()
	for i in main.planets.size():
		var n: Node3D = main.planets[i]
		if n.is_visible_in_tree() and Data.planet_on_layer(i):
			_bodies.append([n.global_position, Data.planet_radius(i) * float(main.planet_k[i]), "planet " + Data.planet_name(i)])
	for s in main.stars.size():
		var n: Node3D = main.stars[s]
		if n.is_visible_in_tree() and Data.on_layer(s):
			_bodies.append([n.global_position, Data.star_radius(s) * float(main.star_k[s]), "sun " + Data.system_name(s)])
	for o in main.lanes.outposts:
		var n: Node3D = o["node"]
		if n.is_visible_in_tree() and int(o["layer"]) == Data.current_layer:
			_bodies.append([n.global_position, float(o["rim"]) * n.scale.x, String(o["kind"])])
	if main.wonders != null:
		for k in main.wonders.places.size():
			if main.wonders.has_method("body_radius") and Wonders.LIST[k]["kind"] in ["black_hole", "pulsar"]:
				_bodies.append([main.wonders.body_pos(k), float(Wonders.LIST[k].get("radius", 10.0)), String(Wonders.LIST[k]["kind"])])


func _test(key: String, p: Vector3, hull: float, what: String, exempt := -1) -> void:
	var hit := ""
	tested += 1
	for b in _bodies:
		var gap := (b[0] as Vector3).distance_to(p) - float(b[1])
		if gap < float(closest.get(what, INF)):
			closest[what] = gap
		if (b[0] as Vector3).distance_to(p) < float(b[1]) - hull * 0.33:
			if exempt >= 0 and String(b[2]) == "planet " + Data.planet_name(exempt):
				continue
			hit = b[2]
			break
	if hit == "" and main.gates != null:
		for i in main.gates.gates.size():
			if main.gates.on_layer(i) and main.gates._wall_push(i, p, -hull * 0.33) != Vector3.ZERO:
				hit = "gate wall"
				break
	if hit != "":
		frames_in += 1
		if not inside.has(key) and _skip <= 0:
			entries += 1
			leg_entries += 1
			if entries <= 40:
				print("ENTRY %s (%s) into %s, %.0f m from the player" % [key, what, hit, p.distance_to(main.ship.position)])
		inside[key] = true
	else:
		inside.erase(key)


func _measure() -> void:
	if main.state != Main.S.FLY and main.state != Main.S.POPUP:
		return
	_collect()
	var lanes: Lanes = main.lanes
	for g in lanes.groups:
		if not g["near"] or float(g.get("lf", 0.0)) < 0.99:
			continue
		for m in g["members"]:
			var n: Node3D = m["node"]
			if n == null or not n.visible or n.scale.x < 0.01 or bool(n.get_meta("thru", false)):
				continue
			if not m.has("_key"):
				_ids += 1
				m["_key"] = "lane%d" % _ids
			var ex := -1
			if float(m.get("dock", 1.0)) < 0.999:
				continue # (going down into its route's end planet: its landing)
			_test(m["_key"], n.global_position, 4.0 * n.scale.x, "lane " + String(g["kind"]), ex)
	var ships: Array = []
	for tg in main.traffic.groups:
		ships.append_array(tg["ships"])
	ships.append_array(main.pirates)
	for o in main.traffic._going:
		ships.append(o["node"])
	for p in ships:
		if is_instance_valid(p) and p.model != null and p.model.visible and p.model.scale.x > 0.01:
			_test("pirate%d" % p.get_instance_id(), p.global_position, 4.0 * p.model.scale.x, "pirate")
	for f in main.wing.out:
		var n: Node3D = f["node"]
		if n.visible:
			_test("ftr%d" % n.get_instance_id(), n.global_position, 2.0 * n.scale.x / maxf(Data.FIGHTER.get("scale", 1.0), 0.01), "fighter")
	if not main.ship.sphere:
		var h: Vector3 = main.ship_half()
		_test("player", main.ship.global_position, maxf(h.x, h.z), "player")
	if _skip > 0:
		_skip -= 1


func _leg(name: String) -> void:
	var cl := ""
	for k in closest.keys():
		cl += " %s %.0f" % [k, closest[k]]
	print("LEG %s: %d entries  (%d ship-frames tested; closest to a surface:%s)" % [name, leg_entries, tested, cl])
	tested = 0
	closest.clear()
	leg_entries = 0


func _place(pos: Vector3, f: Vector3) -> void:
	main.orbit_planet = -1
	main.ship.sphere = false
	main.ship.basis = Basis()
	main.ship.position = pos
	main.ship.heading = atan2(-f.x, -f.z)
	main.ship.rotation.y = main.ship.heading
	main.ship.speed = 0.0
	main._follow_cam(1.0, true)
	inside.clear()
	_skip = 3


## Flies straight at p from `from` metres off, at cruise or folding, for up to n frames.
func _at_it(p: Vector3, from: float, fold: bool, n: int) -> void:
	var dir := Vector3(0.6, 0, -0.8).normalized()
	_place(p - dir * from, dir)
	if main.state != Main.S.FLY:
		print("  (state ", main.state, ": resumed)")
		main._resume()
	main.hud.stick.value = Vector2(0, 1)
	if fold:
		main.fold.toggle()
	await _frames(n)
	if fold and main.fold.busy():
		main.fold.toggle()
	main.hud.stick.value = Vector2.ZERO
	await _frames(30)


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	for i in 10:
		await process_frame
	if not "--no-sweep" in OS.get_cmdline_user_args():
		await _sweep()
		if "--sweep-only" in OS.get_cmdline_user_args():
			quit()
			return
	main.start_run()
	for h in Data.HULLS.size():
		if Data.HULLS[h]["name"] == "Barge":
			main.run.gold += main.run.hull_cost(h) + 100
			main.buy_hull(h)
	main.undock()
	await _frames(10)
	main.leave_orbit()
	main.hud.stick.value = Vector2(0, 1)
	await _frames(150)
	var lanes: Lanes = main.lanes
	var home := Data.planet_system(0)
	var cap: int = lanes._capital(home)
	# busy lanes: the busiest lane out of home, at cruise, then folding on along it
	var best := -1
	var most := -1
	for ri in lanes.routes.size():
		var r: Dictionary = lanes.routes[ri]
		if r["kind"] != "lane" or int(r["layer"]) != Data.current_layer:
			continue
		var n := 0
		for g in lanes.groups:
			if int(g["route"]) == ri:
				n += 1
		if int(r["sys"]) == home:
			n += 10
		if n > most:
			most = n
			best = ri
	var r: Dictionary = lanes.routes[best]
	var a: Vector3 = lanes._at(r, 260.0)[0]
	var f: Vector3 = lanes._at(r, 260.0)[1]
	_place(a + Vector3(-f.z, 0, f.x) * 40.0, f)
	main.hud.stick.value = Vector2(0, 1)
	main.wing.launch()
	await _frames(1200)
	main.wing.stow(true)
	main.fold.toggle()
	await _frames(500)
	main.fold.toggle()
	await _frames(120)
	_leg("busy lanes, cruise then fold")
	# a capital with its patrols: sat just outside the patrol loop for 20 s
	var cp := Data.planet_pos(cap)
	var out := (cp - Data.system_pos(home)).normalized()
	_place(cp + out.rotated(Vector3.UP, -0.6) * (Data.planet_radius(cap) + 240.0), -out)
	main.hud.stick.value = Vector2.ZERO
	await _frames(2400)
	_leg("capital with patrols")
	# a pirate chase round a planet: pirates spawned ahead, the player circling the planet just outside its catch
	var pl := cap
	var pr: float = Data.planet_radius(pl) + main.orbit_reach + 60.0
	_place(Data.planet_pos(pl) + Vector3(pr, 0, 0), Vector3(0, 0, -1))
	main.traffic.dev_spawn(0)
	await _frames(3)
	main._resume()
	for p in main.pirates:
		p.position = Data.planet_pos(pl) - Vector3(pr + 40.0, 0, 0) # on the far side: the chase is round or through it
	_skip = 3
	for t in 900:
		# keep circling: aim along the tangent
		var rel: Vector3 = main.ship.position - Data.planet_pos(pl)
		var tan := Vector3(rel.z, 0, -rel.x).normalized()
		var want_h := atan2(-tan.x, -tan.z)
		var diff := wrapf(want_h - main.ship.heading, -PI, PI)
		main.hud.stick.value = Vector2(clampf(diff * 3.0, -1.0, 1.0), 0.8)
		await _frames(1)
	for p in main.pirates:
		p.leaving = true
	await _frames(200)
	_leg("pirate chase round a planet")
	# the player straight at a planet, a sun and a station, cruising and folding
	main.traffic.enabled = false
	var other := -1
	for i in Data.PLANETS.size():
		if Data.planet_system(i) == home and i != cap and Data.planet_parent(i) < 0:
			other = i
			break
	await _at_it(Data.planet_pos(other), 500.0, false, 900)
	_leg("at a planet, cruise")
	await _at_it(Data.planet_pos(other), 2500.0, true, 900)
	_leg("at a planet, fold")
	await _at_it(Data.system_pos(home), 900.0, false, 1400)
	_leg("at the sun, cruise")
	await _at_it(Data.system_pos(home), 3000.0, true, 900)
	_leg("at the sun, fold")
	var st: Vector3 = Vector3.INF
	for o in lanes.outposts:
		if o["kind"] == "station" and int(o["market"]) == cap:
			st = o["pos"]
	await _at_it(st, 400.0, false, 900)
	_leg("at a station, cruise")
	await _at_it(st, 2500.0, true, 600)
	_leg("at a station, fold")
	print("ENTRIES TOTAL ", entries, "  (frames inside: ", frames_in, ")")
	quit()


## Every lane group in the galaxy over 400 s (true places, every 0.5 s): members inside a planet, sun or station that
## is not one end of the route they are on (those they land on).
func _sweep() -> void:
	var lanes: Lanes = main.lanes
	var hits := 0
	var seen := {}
	var stations: Array = []
	for o in lanes.outposts:
		if String(o["kind"]).ends_with("station"):
			stations.append(o)
	for step in 800:
		lanes.step(0.5)
		for gi in lanes.groups.size():
			var g: Dictionary = lanes.groups[gi]
			var fr: Array = lanes._group_frame(g)
			var p: Vector3 = fr[0]
			var f: Vector3 = fr[1]
			var side := Vector3(-f.z, 0.0, f.x)
			var r: Dictionary = lanes.routes[g["route"]]
			var pts: Array[Vector3] = r["pts"]
			var ends := [pts[0], pts[pts.size() - 1]]
			var l := int(g["layer"])
			for mi in (g["members"] as Array).size():
				var m: Dictionary = g["members"][mi]
				var sl: Vector2 = m["slot"]
				var q: Vector3 = lanes.member_at(g, m, p, f) if lanes.has_method("member_at") else p + side * sl.x - f * sl.y
				var what := ""
				for i in Data.PLANETS.size():
					if Data.system_layer(Data.planet_system(i)) != l:
						continue
					var c := Data.planet_pos(i)
					if c.distance_to(q) < Data.planet_radius(i):
						if c.distance_to(ends[0]) < 1.0 or c.distance_to(ends[1]) < 1.0:
							continue
						what = "planet " + Data.planet_name(i)
						break
				if what == "":
					for s in Data.SYSTEMS.size():
						if Data.system_layer(s) == l and Data.system_pos(s).distance_to(q) < Data.star_radius(s):
							what = "sun " + Data.system_name(s)
							break
				if what == "":
					for o in stations:
						if int(o["layer"]) == l and (o["pos"] as Vector3).distance_to(q) < float(o["rim"]):
							what = String(o["kind"])
							break
				var key := "%d.%d" % [gi, mi]
				if what != "":
					if not seen.has(key):
						hits += 1
						if hits <= 15:
							print("SWEEP %s (%s on a %s route) into %s at %s, route %d d %.0f of %.0f dir %d" % [key, g["kind"], r["kind"], what, q, g["route"], g["d"], r["len"], g["dir"]])
					seen[key] = true
				else:
					seen.erase(key)
	print("LEG galaxy sweep (400 s, every group): %d entries" % hits)
