extends SceneTree
## The six moving highliners (scripts/gates.gd): checks with CHECK lines (PASS / FAIL).
##   --log     150 days of the schedule from a run's start: never more than six, never two tubes of a layer within
##             700, how often each place is stood at, how many pairs cross layers; the same seed twice gives the same
##             stops (deterministic).
##   --wait    a player sitting in a tube when its day comes: it waits, and leaves once the ship is clear.
##   --replan  a course planned through a tube that then leaves: Main drops it and plans again.
##   --cross   every kind of layer crossing a pair can make, both ways, flown: out of the far mouth on the new layer,
##             same heading and speed, the world on the new layer (layer, active system, layer buttons off inside),
##             no jump in the ship's place on screen across the plane, and turning back halfway (back on the old
##             layer, free). Stills at the mouth and just through (--out=<dir>).
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x844 -s res://tools/highliner_check.gd -- --log --wait --replan --cross --out=<dir>

var out := "user://highliner_check"
var main
var fails := 0
var args: PackedStringArray


func _initialize() -> void:
	args = OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()


func _check(what: String, ok: bool, more := "") -> void:
	print("CHECK %s %s %s" % ["PASS" if ok else "FAIL", what, more])
	if not ok:
		fails += 1


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	for i in 5:
		await process_frame
	for part in ["--log", "--wait", "--replan", "--cross", "--chart", "--event"]:
		if not part in args:
			continue
		await _fresh() # (each part on a new run: one leaves the ship and the schedule where the next can't use them)
		match part:
			"--log": _log()
			"--wait": await _wait()
			"--replan": await _replan()
			"--cross": await _cross()
			"--chart": await _chart()
			"--event": await _event()
	print("HIGHLINERCHECK done, %d failed" % fails)
	quit()


func _fresh() -> void:
	if main.state == main.S.MAP:
		main.close_map()
		for i in 90:
			await process_frame
	main.gates.reset()
	main.start_run()
	main.undock()
	main.traffic.enabled = false
	main.traffic.clear()
	for i in 3:
		await process_frame


## Runs the schedule alone (no flying) by days: the ship far off so nothing waits for it.
func _sim(days: float, seed_v: int) -> Array:
	var g: Gates = main.gates
	main.ship.position = Vector3(90000, 0, 90000)
	g._start(seed_v, 1.0)
	main.run.day = 1.0
	var stops: Array = []
	var worst := INF
	var most := 0
	var crossing := 0
	var visits := {}
	for p in g.ships.size():
		for e in [g.ships[p]["a"], g.ships[p]["b"]]:
			visits[int(e)] = int(visits.get(int(e), 0)) + 1
	while main.run.day < 1.0 + days:
		main.run.day += 0.05
		for k in 3:
			g._sched_step(2.0)
			_note(g, stops, visits)
		var here := 0
		for i in g.gates.size():
			if g.here(i):
				here += 1
				for j in range(i + 1, g.gates.size()):
					if g.here(j) and (j >> 1) != (i >> 1) and int(g.gates[i]["layer"]) == int(g.gates[j]["layer"]):
						var dd := (g.gates[i]["pos"] as Vector3).distance_to(g.gates[j]["pos"])
						if dd < 700.0 and dd < worst:
							print("LOG close day %.1f gates %d %d %.0f phases %d %d" % [main.run.day, i, j, dd, int(g.ships[i >> 1]["phase"]), int(g.ships[j >> 1]["phase"])])
						worst = minf(worst, dd)
		most = maxi(most, here)
	for k in range(1, stops.size(), 2):
		if String(stops[k]).ends_with("x"):
			crossing += 1
	return [stops, worst, most, visits, crossing]


func _note(g: Gates, stops: Array, visits: Dictionary) -> void:
	for p in g.ships.size():
		var sh: Dictionary = g.ships[p]
		if int(sh["phase"]) != Gates.P.ARRIVING:
			continue
		var key := "%d:%d" % [p, int(sh["n"])]
		if stops.has(key):
			continue
		var cross := int(g.gates[p * 2]["layer"]) != int(g.gates[p * 2 + 1]["layer"])
		stops.append(key)
		stops.append("%s %s-%s%s" % [key, g._end_name(int(sh["a"])), g._end_name(int(sh["b"])), " x" if cross else ""])
		for e in [sh["a"], sh["b"]]:
			visits[int(e)] = int(visits.get(int(e), 0)) + 1


func _log() -> void:
	var t0 := Time.get_ticks_msec()
	var r: Array = _sim(150.0, 777)
	var ms := Time.get_ticks_msec() - t0
	var stops: Array = r[0]
	var names: Array = []
	for k in range(1, stops.size(), 2):
		names.append(stops[k])
	print("LOG stops: ", names)
	var vis: Dictionary = r[3]
	var vl: Array = []
	for e in vis.keys():
		vl.append("%s %d" % [main.gates._end_name(int(e)), int(vis[e])])
	print("LOG visits: ", ", ".join(vl))
	print("LOG places never visited: ", Data.SYSTEMS.size() + 1 - vis.size(), " of ", Data.SYSTEMS.size() + 1)
	_check("log: never more than six tubes", int(r[2]) <= 6, "most %d" % int(r[2]))
	_check("log: no two tubes of a layer within 700", float(r[1]) >= 700.0, "closest %.0f" % float(r[1]))
	_check("log: they move (several stops each)", names.size() >= 15, "%d stops in 150 days" % names.size())
	_check("log: some pairs cross layers, not all", int(r[4]) > 0 and int(r[4]) < names.size(), "%d of %d" % [int(r[4]), names.size()])
	print("LOG 150 days simulated in %d ms" % ms)
	var r2: Array = _sim(150.0, 777)
	_check("log: same seed, same stops", str(r2[0]) == str(r[0]))
	var r3: Array = _sim(150.0, 778)
	_check("log: another seed, other stops", str(r3[0]) != str(r[0]))
	main.gates._start(main.rng.randi(), main.run.day)


## A pair whose day has come waits while the ship sits in its tube, and goes once the ship is clear.
func _wait() -> void:
	var g: Gates = main.gates
	var i := -1
	for k in g.gates.size():
		if g.on_layer(k) and g.parked(k):
			i = k
			break
	if i < 0:
		_check("wait: a parked tube on this layer", false)
		return
	var p := i >> 1
	main.ship.position = g.gates[i]["pos"]
	main.ship.speed = 0.0
	main.hud.lever.set_lever(0.0)
	g.ships[p]["until"] = main.run.day - 0.1
	for k in 30:
		await process_frame
		main.ship.position = g.gates[i]["pos"] # (held in the bore)
		main.ship.speed = 0.0
	_check("wait: does not leave with the ship inside", int(g.ships[p]["phase"]) == Gates.P.PARKED)
	main.ship.position += Vector3(4000, 0, 4000)
	for k in 10:
		await process_frame
	_check("wait: leaves once the ship is clear", int(g.ships[p]["phase"]) == Gates.P.LEAVING)


## A course through a tube that then leaves: dropped and planned again (and the new plan does not use it).
func _replan() -> void:
	var g: Gates = main.gates
	# a goal far across the map on the layer flown, from beside a parked tube's mouth, so the plan takes it
	var i := -1
	for k in g.gates.size():
		if g.on_layer(k) and g.parked(k):
			i = k
			break
	if i < 0:
		_check("replan: a parked tube", false)
		return
	main.run.gold = 5000
	main.ship.position = g.entry(i, 1.0) - (g.gates[i]["axis"] as Vector3) * 200.0
	var to := int(g.gates[i]["to"])
	var target := -1
	var bd := INF
	for pl in Data.PLANETS.size():
		if Data.is_market(pl) and Data.system_layer(Data.planet_system(pl)) == int(g.gates[to]["layer"]):
			var d := Data.planet_pos(pl).distance_to(g.gates[to]["pos"])
			if d < bd:
				bd = d
				target = pl
	main.hud.map.course_to(target, false)
	var used := false
	for v: Dictionary in main.course_via:
		used = used or (int(v["gate"]) >> 1) == (i >> 1)
	_check("replan: the plan goes through the tube", used, "via %d" % main.course_via.size())
	g.ships[i >> 1]["until"] = main.run.day - 0.1
	main.ship.position += Vector3(6000, 0, 0) # (away, so it can go)
	for k in 6:
		await process_frame
	main.course_point()
	var still := false
	for v: Dictionary in main.course_via:
		still = still or (int(v["gate"]) >> 1) == (i >> 1)
	_check("replan: dropped once it leaves", not still and main.course == target, "via %d" % main.course_via.size())


## Puts pair 0 at ends a and b (set straight, parked), for the crossing cases.
func _place(a: int, b: int) -> bool:
	var g: Gates = main.gates
	var f := g._fit(a, b, 0, false)
	if f.is_empty():
		return false
	g.ships[0]["next"] = f
	g._arrive(0, main.run.day)
	g.ships[0]["phase"] = Gates.P.PARKED
	g.ships[0]["until"] = main.run.day + 50.0
	g._move(0, 0.0, false)
	g._set_node(0)
	g._set_node(1)
	return true


## Every end on layer l, the core first on the middle layer, then the systems furthest out first.
func _ends_on(l: int) -> Array:
	var out: Array = [Gates.CORE] if l == 0 else []
	var ss: Array = []
	for s in Data.SYSTEMS.size():
		if Data.system_layer(s) == l:
			ss.append(s)
	ss.sort_custom(func(x, y): return Data.system_pos(x).length() > Data.system_pos(y).length())
	return out + ss


func _end_on(l: int, avoid := -99) -> int:
	if l == 0:
		return Gates.CORE
	var best := -1
	for s in Data.SYSTEMS.size():
		if Data.system_layer(s) == l and s != avoid:
			if best < 0 or Data.system_pos(s).length() > Data.system_pos(best).length():
				best = s
	return best


func _cross() -> void:
	var g: Gates = main.gates
	var kinds := [[0, 1], [0, -1], [1, -1], [0, 0]]
	for kd in kinds:
		var la: int = kd[0]
		var lb: int = kd[1]
		var placed := false
		for a in _ends_on(la):
			for b in _ends_on(lb):
				if a != b and not placed and _place(a, b):
					placed = true
					print("PAIR %s - %s" % [g._end_name(a), g._end_name(b)])
		if not placed:
			_check("cross %d<->%d: placed" % [la, lb], false)
			continue
		for back in [false, true]:
			await _through(back, "%d->%d" % [la, lb] if not back else "%d->%d" % [lb, la])
		await _turn_back(la, lb)


## Through pair 0 from gate 0 (or back from gate 1) at cruise, watching the ship's place on screen across the plane.
func _through(back: bool, what: String) -> void:
	var g: Gates = main.gates
	var i := 1 if back else 0
	var j := 1 - i
	var gi: Dictionary = g.gates[i]
	var ax: Vector3 = (gi["axis"] as Vector3) * (-1.0 if back else 1.0)
	main._set_layer(int(gi["layer"]))
	main.orbit_planet = -1
	main.ship.sphere = false
	main.ship.basis = Basis()
	main.ship.position = (gi["pos"] as Vector3) - ax * (Gates.HALF + 60.0)
	main.ship.heading = atan2(-ax.x, -ax.z)
	main.ship.rotation.y = main.ship.heading
	main.ship.speed = main.ship.max_speed
	main.hud.lever.set_lever(1.0)
	g.cam_shift = Vector3.ZERO
	g._cam_last = Vector3.INF
	g._cam_gate = -1
	g._met_run = main.run # (paid before: passes pay by themselves)
	g.reset()
	main.run.gold = 5000
	main._follow_cam(1.0, true)
	var jump := 0.0
	var last := Vector2.INF
	var crossed := false
	var speed0: float = main.ship.max_speed
	var head0: float = main.ship.heading
	var shot := false
	var diffs: Array[float] = [] # picture change frame to frame from just before the plane until the camera is across
	var cross_at := -1
	var pic: Image = null
	for k in 900:
		var was: Vector3 = main.ship.position
		await process_frame
		if g._rel(i, was)[0] * (-1.0 if back else 1.0) > -80.0 and shot:
			main.hud.visible = false # (the 3D picture only: no labels or toasts)
			await RenderingServer.frame_post_draw
			var im := root.get_texture().get_image()
			im.resize(39, 84, Image.INTERPOLATE_BILINEAR)
			if pic != null:
				diffs.append(_diff(pic, im))
			pic = im
		var sp: Vector2 = main.cam.unproject_position(main.ship.global_position - g.cam_shift) # (where it is seen: through the mouth while the camera is behind)
		if last != Vector2.INF:
			if sp.distance_to(last) > 40.0 and "--debug" in args:
				print("DBG step %.1f at frame %d along %.0f" % [sp.distance_to(last), k, g._rel(i, main.ship.position)[0]])
			jump = maxf(jump, sp.distance_to(last))
		last = sp
		if k % 30 == 0 and "--debug" in args:
			var rr: Array = g._rel(i, main.ship.position)
			print("DBG fly %d along %.0f lat %.1f v %.1f shut %s state %d layer %d on %s" % [k, rr[0], (rr[1] as Vector3).length(), main.ship.speed, g.is_shut(i), main.state, Data.current_layer, g.on_layer(i)])
		if not shot and g._rel(i, was)[0] * (-1.0 if back else 1.0) > -100.0 and not crossed:
			await _shot("cross_%s_in" % what.replace(">", "").replace("-", "m"))
			shot = true
		if main.ship.position.distance_to(was) > 600.0:
			crossed = true
			cross_at = diffs.size()
			for q in 150:
				await process_frame
				if q < 100:
					await RenderingServer.frame_post_draw
					var im := root.get_texture().get_image()
					im.resize(39, 84, Image.INTERPOLATE_BILINEAR)
					diffs.append(_diff(pic, im))
					pic = im
				if q % 10 == 0 and "--debug" in args:
					print("DBG q %d shift %s camgate %d step %.1f" % [q, g.cam_shift, g._cam_gate, jump])
				var sq: Vector2 = main.cam.unproject_position(main.ship.global_position - g.cam_shift)
				jump = maxf(jump, sq.distance_to(last))
				last = sq
			main.hud.visible = true
			await _shot("cross_%s_out" % what.replace(">", "").replace("-", "m"))
			break
	_check("cross %s: through" % what, crossed)
	if not crossed:
		return
	var lj := int(g.gates[j]["layer"])
	_check("cross %s: on the far layer" % what, Data.current_layer == lj and is_equal_approx(main.layer_f, float(lj)), "layer %d" % Data.current_layer)
	_check("cross %s: same heading" % what, absf(wrapf(main.ship.heading - head0, -PI, PI)) < 0.15)
	_check("cross %s: same speed" % what, absf(main.ship.speed - speed0) < 2.0, "%.1f" % main.ship.speed)
	_check("cross %s: ship steady on screen" % what, jump < 25.0, "biggest step %.1f px" % jump)
	_check("cross %s: camera across" % what, g.cam_shift == Vector3.ZERO)
	var sorted := diffs.duplicate()
	sorted.sort()
	var med: float = sorted[sorted.size() / 2] if not sorted.is_empty() else 0.0
	var worst := 0.0
	var at := -1
	for k in diffs.size():
		if diffs[k] > worst:
			worst = diffs[k]
			at = k - cross_at
	_check("cross %s: picture steady across the plane" % what, worst < maxf(med * 4.0, 0.03),
		"biggest change %.3f (frame %d from the crossing), typical %.3f" % [worst, at, med])
	_check("cross %s: no layer switch at the mouth" % what, not main.can_switch_layer(1) and not main.can_switch_layer(-1))
	_check("cross %s: active system is the far end's" % what, int(g.gates[j]["home"]) < 0 or main.active_system == int(g.gates[j]["home"]),
		"active %d home %d" % [main.active_system, int(g.gates[j]["home"])])


## The chart, pulled out: each layer's highliners (days left, links across layers, the next stop near the end), and a
## route to a world on another layer picked so the planner can take a tube that changes layer.
func _chart() -> void:
	var g: Gates = main.gates
	main.run.gold = 5000
	# pair 0 from the home system to a far system on another layer (so the planner has a crossing tube to weigh)
	var home := Data.planet_system(0)
	var far_end := -1
	for l in [1, -1]:
		for b in _ends_on(l):
			if far_end < 0 and b >= 0 and _place(home, b):
				far_end = b
	print("CHART pair 0: %s - %s" % [g._end_name(home), g._end_name(far_end)])
	g.ships[1]["until"] = main.run.day + 2.0 # (one near its end: its next stop shows)
	main.open_map()
	for k in 90:
		await process_frame
	var map = main.hud.map
	map._ease_to(Vector2(main.ship.position.x, main.ship.position.z), map._scale_for(5000.0))
	for k in 60:
		await process_frame
	for l in Data.LAYERS:
		map.show_layer(int(l))
		for k in 20:
			await process_frame
		await _shot("chart_layer_%d" % int(l))
	# a world on another layer, reached best through a crossing tube if one serves
	var best := MapUI.capital(far_end) if far_end >= 0 else -1
	var best_x := false
	for pl in ([best] if best >= 0 else range(Data.PLANETS.size())):
		if not Data.is_market(pl) or Data.system_layer(Data.planet_system(pl)) == Data.current_layer:
			continue
		var r: Dictionary = map.plan(Data.planet_pos(pl), Data.system_layer(Data.planet_system(pl)))
		var x := false
		for v: Dictionary in r["via"]:
			x = x or int(v["layer_in"]) != int(v["layer_out"])
		if x and not best_x or best < 0:
			best = pl
			best_x = x
	_check("chart: a route uses a tube that changes layer", best_x)
	map._pick(map._sel_planet(best), true)
	for k in 40:
		await process_frame
	await _shot("chart_route")
	main.close_map()
	for k in 60:
		await process_frame


## A tube leaving and then arriving, watched from beside it: frames (event_leave_NNN.png, event_arrive_NNN.png every
## third frame) for a clip, and checks that each makes a bow wave in the wake (the lens is on) and that it settles.
func _event() -> void:
	var g: Gates = main.gates
	var i := -1
	var clear := -1.0
	for k in g.gates.size(): # (the tube on this layer furthest from any destination: no comet tails or pulsar beams in the clip)
		if not (g.on_layer(k) and g.parked(k)):
			continue
		var c := INF
		for w in main.wonders.count():
			c = minf(c, main.wonders.pos(w).distance_to(g.gates[k]["pos"]))
		if c > clear:
			clear = c
			i = k
	if i < 0:
		_check("event: a parked tube on this layer", false)
		return
	var p := i >> 1
	var gi: Dictionary = g.gates[i]
	var out: Vector3 = (gi["axis"] as Vector3) * (1.0 if (i & 1) == 0 else -1.0)
	var side := Vector3(-out.z, 0.0, out.x)
	# beside and behind it, looking along its way out: it draws off ahead and its wave opens back toward the ship
	main.orbit_planet = -1
	main.ship.sphere = false
	main.ship.basis = Basis()
	main.ship.position = (gi["pos"] as Vector3) + side * 110.0 - out * (Gates.HALF + 70.0)
	var look: Vector3 = (gi["pos"] as Vector3) + out * 900.0 - main.ship.position
	main.ship.heading = atan2(-look.x, -look.z)
	main.ship.rotation.y = main.ship.heading
	main.ship.speed = 0.0
	main.hud.lever.set_lever(0.0)
	main._follow_cam(1.0, true)
	for k in 30:
		await process_frame
	var film := "--film" in args
	var was_at := [g.gates[p * 2]["pos"], g.gates[p * 2 + 1]["pos"], g.gates[p * 2]["axis"]]
	var nd: Node3D = gi["node"]
	print("EVENT gate %d ship %s gate %s node %s vis %s scale %s screen %s behind %s heading %.2f" % [i, main.ship.position, gi["pos"], nd.global_position, nd.is_visible_in_tree(), nd.scale, main.cam.unproject_position(nd.global_position), main.cam.is_position_behind(nd.global_position), main.ship.heading])
	var lens_seen := false
	g.ships[p]["until"] = main.run.day - 0.01
	for k in 2400: # (a wave's laid stretch fades over ~20 s, as the ship's does)
		await process_frame
		main.ship.speed = 0.0
		lens_seen = lens_seen or main.galaxy._ribbon.visible
		if "--debug" in args and k % 20 == 0:
			var dv: Array = []
			for id in main.galaxy._driven:
				dv.append("%d w %.2f n %d" % [id, main.galaxy._driven[id].front_w, main.galaxy._driven[id].p.size()])
			print("EV %d k %.3f scale %.3f fold %.2f dist %.0f phase %d t %.2f ribbon %s free %d driven %s pos %s" % [k, float(gi.get("k", -1.0)), (gi["node"] as Node3D).scale.x, float(gi.get("fold", 1.0)), main.ship.position.distance_to(gi["pos"]), int(g.ships[p]["phase"]), float(g.ships[p]["t"]), main.galaxy._ribbon.visible, main.galaxy._free.size(), dv, gi["pos"]])
		if film and k % 3 == 0 and k < 600:
			await _shot("event_leave_%03d" % (k / 3))
		if "--ab" in args and k in [150, 180, 210]: # the same frame with the lens and without
			paused = true
			if "--above" in args: # (a look from above at what the wave bends)
				var c: Vector3 = gi["pos"]
				main.cam.global_position = c - out * 250.0 + Vector3(0, 420, 0)
				main.cam.look_at(c - out * 150.0, out)
				await process_frame
			await _shot("ab_%d_on" % k)
			var lens = main.galaxy.lens
			lens.process_mode = Node.PROCESS_MODE_DISABLED
			lens._rect.visible = false
			await process_frame
			await _shot("ab_%d_off" % k)
			lens.process_mode = Node.PROCESS_MODE_INHERIT
			paused = false
		if int(g.ships[p]["phase"]) == Gates.P.AWAY:
			g.ships[p]["arrive"] = 9999.0 # (held away until the arrival below)
		if k > 60 and int(g.ships[p]["phase"]) == Gates.P.AWAY and not main.galaxy._ribbon.visible:
			break
	_check("event: leaving makes a bow wave", lens_seen)
	_check("event: and it settles", not main.galaxy._ribbon.visible)
	# arriving: the next stop is set on this side of the ship (the same places, so it is seen)
	var sh: Dictionary = g.ships[p]
	sh["next"] = {"a": sh["a"], "b": sh["b"], "pa": was_at[0], "pb": was_at[1], "axis": was_at[2],
		"la": int(g.gates[p * 2]["layer"]), "lb": int(g.gates[p * 2 + 1]["layer"])}
	# off its way in (an arrival waits for a ship where the tube will stand), looking at where it comes in
	main.ship.position = (was_at[i & 1] as Vector3) + side * 380.0 - out * 200.0
	var look2: Vector3 = (was_at[i & 1] as Vector3) + out * 300.0 - main.ship.position
	main.ship.heading = atan2(-look2.x, -look2.z)
	main.ship.rotation.y = main.ship.heading
	main._follow_cam(1.0, true)
	sh["arrive"] = main.run.day - 0.01
	lens_seen = false
	for k in 2400: # (a wave's laid stretch fades over ~20 s, as the ship's does)
		await process_frame
		main.ship.speed = 0.0
		lens_seen = lens_seen or main.galaxy._ribbon.visible
		if "--debug" in args and k % 20 == 0:
			var dv: Array = []
			for id in main.galaxy._driven:
				dv.append("%d w %.2f n %d" % [id, main.galaxy._driven[id].front_w, main.galaxy._driven[id].p.size()])
			print("EV %d k %.3f scale %.3f fold %.2f dist %.0f phase %d t %.2f ribbon %s free %d driven %s pos %s" % [k, float(gi.get("k", -1.0)), (gi["node"] as Node3D).scale.x, float(gi.get("fold", 1.0)), main.ship.position.distance_to(gi["pos"]), int(g.ships[p]["phase"]), float(g.ships[p]["t"]), main.galaxy._ribbon.visible, main.galaxy._free.size(), dv, gi["pos"]])
		if film and k % 3 == 0 and k < 600:
			await _shot("event_arrive_%03d" % (k / 3))
		if k > 60 and int(sh["phase"]) == Gates.P.PARKED and not main.galaxy._ribbon.visible:
			break
	_check("event: arriving makes a bow wave", lens_seen)
	_check("event: parked again", int(sh["phase"]) == Gates.P.PARKED)


## Mean colour change between two small pictures (0..1).
func _diff(a: Image, b: Image) -> float:
	var sum := 0.0
	for y in a.get_height():
		for x in a.get_width():
			var c := a.get_pixel(x, y) - b.get_pixel(x, y)
			sum += absf(c.r) + absf(c.g) + absf(c.b)
	return sum / (3.0 * a.get_width() * a.get_height())


## In through gate 0, then turned round inside the far tube and back through: on the first layer again, charged once.
func _turn_back(la: int, lb: int) -> void:
	var g: Gates = main.gates
	g.reset()
	g._met_run = null
	g._granted = 0
	main.run.gold = 5000
	var gi: Dictionary = g.gates[0]
	var ax: Vector3 = gi["axis"]
	main._set_layer(la)
	main.ship.position = (gi["pos"] as Vector3) - ax * 60.0
	main.ship.heading = atan2(-ax.x, -ax.z)
	main.ship.rotation.y = main.ship.heading
	main.ship.speed = main.ship.max_speed
	g.cam_shift = Vector3.ZERO
	g._cam_last = Vector3.INF
	main._follow_cam(1.0, true)
	var through := false
	for k in 300:
		var was: Vector3 = main.ship.position
		await process_frame
		if main.ship.position.distance_to(was) > 600.0:
			through = true
			break
	var gold_after: int = main.run.gold
	# about: straight back toward the plane
	main.ship.heading = atan2(ax.x, ax.z)
	main.ship.rotation.y = main.ship.heading
	var back := false
	for k in 400:
		var was: Vector3 = main.ship.position
		await process_frame
		if main.ship.position.distance_to(was) > 600.0:
			back = true
			break
	_check("turn back %d<->%d: through and back" % [la, lb], through and back)
	_check("turn back %d<->%d: on the first layer again" % [la, lb], Data.current_layer == la, "layer %d" % Data.current_layer)
	_check("turn back %d<->%d: charged once" % [la, lb], main.run.gold == gold_after and gold_after == 5000 - g.toll(0), "gold %d" % main.run.gold)
