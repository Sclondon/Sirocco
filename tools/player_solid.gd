extends SceneTree
## The player's own ship flown straight at solid things, at cruise and folding, in a small hull and the Barge: a sun,
## a planet's edge (aimed past the orbit catch), a capital station, a gate tube's outside wall and a waystation.
## Logs the closest the ship's centre came to each surface as drawn, frames with the centre inside, frames whose move
## went across the surface (in at neither end), the biggest step in one frame, and whether an orbit caught it or the
## fold dropped out. Run it at --fixed-fps 60 and at 15 (a phone's bad frames).
## "$G" --path . --audio-driver Dummy --fixed-fps 60 --position 400,1500 --resolution 390x844 -s res://tools/player_solid.gd

var main
var inside := 0


func _initialize() -> void:
	_run()


## A box met on the way (a house's offer, an envoy, a hail, a patrol) answered as a player would, by its last
## choice: closed without an answer it held the game (POPUP) or came straight back, and the cases after it stood still.
func _answer() -> void:
	if main.talk != null and main.talk.is_open():
		main.talk.choose(99, true)


func _place(pos: Vector3, f: Vector3) -> void:
	main.orbit_planet = -1
	main.ship.sphere = false
	main._ride = -1
	main._leaving = -1 # (an orbit that caught it last case: its leave and swoop held the ship still for the rest)
	main._just_left = -1
	main._orbit_t = 0.0
	_answer()
	main.fold.stop() # (a fold engaged after a climb out would carry on into this case)
	main.ship.basis = Basis()
	main.ship.position = pos
	main.ship.heading = atan2(-f.x, -f.z)
	main.ship.rotation.y = main.ship.heading
	main.ship.speed = 0.0
	main._follow_cam(1.0, true)
	if main.state != Main.S.FLY:
		main._resume()


## Gap from p to the target's surface as drawn now (negative inside).
func _gap(kind: String, idx: int, p: Vector3) -> float:
	match kind:
		"sun":
			return p.distance_to(main.stars[idx].global_position) - Data.star_radius(idx) * float(main.star_k[idx])
		"planet":
			return p.distance_to(main.planets[idx].global_position) - Data.planet_radius(idx) * float(main.planet_k[idx])
		"gate":
			var r: Array = main.gates._rel(idx, p)
			var lat: float = (r[1] as Vector3).length()
			if absf(float(r[0])) > Gates.HALF:
				return Vector2(absf(float(r[0])) - Gates.HALF, maxf(lat - Gates.OUTER, 0.0)).length()
			if lat < Gates.BORE:
				return Gates.BORE - lat # (in the bore: clear)
			return lat - Gates.OUTER if lat > Gates.OUTER else -minf(lat - Gates.BORE, Gates.OUTER - lat)
		_:
			var o: Dictionary = main.lanes.outposts[idx]
			var n: Node3D = o["node"]
			return p.distance_to(n.global_position) - float(o["rim"]) * n.scale.x
	return INF


func _try(name: String, kind: String, idx: int, aim: Vector3, from: float, fold: bool, dir := Vector3(0.6, 0, -0.8)) -> void:
	dir = dir.normalized()
	main.run.fuel = main.run.fuel_max()
	main.run.day = minf(main.run.day, 20.0) # (so the run never ends mid-test)
	main.run.hull = 100.0
	_place(aim - dir * from, dir)
	main.hud.stick.value = Vector2(0, 1)
	if fold:
		main.fold.toggle()
	var best := INF
	var bad := 0
	var crossed := 0
	var step := 0.0
	var top := 0.0
	var caught := false
	var dropped := false
	var was: Vector3 = main.ship.position
	for f in 1500:
		_answer()
		await process_frame
		if main.ship.sphere:
			caught = true
			break
		if fold and not main.fold.busy():
			dropped = true
		var p: Vector3 = main.ship.position
		if p.distance_to(was) > step:
			step = p.distance_to(was)
			if step > 25.0:
				print("   step %.1f at frame %d, gap %.1f, speed %.0f, fold %s" % [step, f, _gap(kind, idx, p), main.ship.speed, main.fold.busy()])
		top = maxf(top, main.ship.speed)
		var g := _gap(kind, idx, p)
		best = minf(best, g)
		if g < 0.0:
			bad += 1
		elif p.distance_to(was) < 200.0: # (not a gate crossing)
			for k in range(1, 8): # along the frame's move too: a step that jumped over the surface
				if _gap(kind, idx, was.lerp(p, k / 8.0)) < 0.0:
					crossed += 1
					break
		was = p
		if g < 0.5 and main.ship.speed < 1.0 and f > 120:
			break # (held against it)
	if main.fold.busy():
		main.fold.toggle()
	main.hud.stick.value = Vector2.ZERO
	for f in 20:
		await process_frame
	inside += bad + crossed
	print("%-30s closest %7.1f  inside %d  moves across %d  biggest step %.1f  top speed %.0f%s%s" % [
		name + (" fold" if fold else " cruise"), best, bad, crossed, step, top,
		"  (orbit caught it)" if caught else "", "  (fold dropped out)" if dropped and fold else ""])


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	for i in 10:
		await process_frame
	main.start_run()
	main.undock()
	for i in 10:
		await process_frame
	main.leave_orbit()
	for i in 120:
		await process_frame
	if "--no-sweep" in OS.get_cmdline_user_args():
		main.sweep_step = 1e9 # (the move in one piece, as before the sweep: for before-and-after)
		print("(no sweep)")
	main.traffic.enabled = false
	main.traffic.clear()
	var lanes: Lanes = main.lanes
	var home := Data.planet_system(0)
	var cap: int = lanes._capital(home)
	var station := -1
	var way := -1
	for k in lanes.outposts.size():
		var o: Dictionary = lanes.outposts[k]
		if o["kind"] == "station" and int(o["market"]) == cap:
			station = k
		if o["kind"] == "waystation" and way < 0:
			way = k
	for k in 3:
		await process_frame # (the run's own highliner schedule starts on its first frame: Gates._sched_step)
	for p in main.gates.ships.size():
		main.gates.ships[p]["until"] = 9999.0 # (kept parked for the whole check: highliners move)
	var gate := -1
	var gd := INF
	for i in main.gates.gates.size():
		if main.gates.here(i) and main.gates.parked(i) and (main.gates.gates[i]["pos"] as Vector3).distance_to(Data.planet_pos(cap)) < gd:
			gd = (main.gates.gates[i]["pos"] as Vector3).distance_to(Data.planet_pos(cap))
			gate = i
	var other := -1
	for i in Data.PLANETS.size():
		if Data.planet_system(i) == home and i != cap and Data.planet_parent(i) < 0:
			other = i
			break
	var st_pos: Vector3 = lanes.outposts[station]["pos"]
	var away: Vector3 = (st_pos - Data.planet_pos(cap)).normalized()
	var st_dir := Vector3(-away.z, 0, away.x) # (across the planet's line, so the fold doesn't drop for the planet)
	var ax: Vector3 = main.gates.gates[gate]["axis"]
	var gate_dir := Vector3(-ax.z, 0, ax.x) # (at the tube's side, square to it)
	for hull in ["Drifter", "Barge"]:
		for h in Data.HULLS.size():
			if Data.HULLS[h]["name"] == hull and main.run.kind != h:
				main.run.gold += main.run.hull_cost(h) + 100
				main.buy_hull(h)
		print("== ", hull, " (size ", main.ship_size(), ")")
		var sr: float = Data.star_radius(home) * main.star_big
		var pr: float = Data.planet_radius(other)
		var edge: Vector3 = Data.planet_pos(other) + Vector3(0.8, 0, 0.6) * (pr + main.orbit_reach * 0.5) # (past the catch, on its edge)
		var targets := [["sun", "sun", home, Data.system_pos(home), Vector3(0.6, 0, -0.8)],
			["planet edge", "planet", other, edge, Vector3(0.6, 0, -0.8)],
			["capital station", "station", station, st_pos, st_dir],
			["tube outside wall", "gate", gate, main.gates.gates[gate]["pos"], gate_dir],
			["waystation", "station", way, lanes.outposts[way]["pos"], Vector3(0.6, 0, -0.8)]]
		var only := ""
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--only="):
				only = arg.substr(7) # (one target by a word of its name, e.g. --only=tube)
		for t in targets:
			if only != "" and not String(t[0]).contains(only):
				continue
			var near: float = 250.0 + (sr if t[1] == "sun" else 0.0)
			await _try(t[0], t[1], t[2], t[3], near, false, t[4])
			await _try(t[0], t[1], t[2], t[3], near + 350.0, true, t[4])
	print("FRAMES INSIDE OR ACROSS TOTAL ", inside)
	quit()
