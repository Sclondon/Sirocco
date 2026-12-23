extends SceneTree
## The highliner tolls, flown (scripts/gates.gd): the keeper's first hail and paying, turning round inside (free),
## the next passage paying by itself, turning away, too poor (the shut red field, sliding off), and folding straight
## at a shut mouth. Prints CHECK lines (PASS / FAIL) and takes phone stills: the label, the hail, the shut mouth.
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x844 -s res://tools/toll_check.gd -- --out=<dir>

var out := "user://toll_check"
var main
var gi := -1
var fails := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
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


## The ship lined up dist before gate gi's mouth, heading in along +axis (or back along -axis), at cruise.
func _line_up(dist: float, back := false) -> void:
	var g: Dictionary = main.gates.gates[gi]
	var ax: Vector3 = g["axis"] * (-1.0 if back else 1.0)
	main.orbit_planet = -1 # (out of any orbit or leaving swoop the undock started)
	main.ship.sphere = false
	main.ship.basis = Basis()
	main.ship.position = (g["pos"] as Vector3) - ax * (Gates.HALF + dist)
	main.ship.heading = atan2(-ax.x, -ax.z)
	main.ship.rotation.y = main.ship.heading
	main.ship.speed = main.ship.max_speed
	main.gates.cam_shift = Vector3.ZERO
	main.gates._cam_last = Vector3.INF
	main._follow_cam(1.0, true)


## Fly up to n frames; returns "hail" (the box opened), "cross" (moved through), or "" (neither).
func _fly(n: int) -> String:
	for i in n:
		var was: Vector3 = main.ship.position
		await process_frame
		if main.state == Main.S.POPUP:
			return "hail"
		if main.ship.position.distance_to(was) > 600.0:
			return "cross"
		if i % 120 == 0 and "--debug" in OS.get_cmdline_user_args():
			var rr: Array = main.gates._rel(gi, main.ship.position)
			print("FLY along %.0f lat %.1f v %.1f state %d granted %d paid %d shut %s" % [rr[0], (rr[1] as Vector3).length(), main.ship.speed, main.state, main.gates._granted, main.gates._paid, main.gates._shut])
	return ""


## The gate here whose way in (2700 back along its axis) is clearest of everything solid but tubes: the cases line
## the ship up on that way, and a planet, sun or station on it pushed the ship off the axis (the old flaky fails).
func _clearest_gate() -> int:
	var solids := Solids.all(main)
	var pad: float = main.ship_size() * 3.0 + 20.0
	var best := -1
	var best_room := -INF
	for i in main.gates.gates.size():
		if not main.gates.here(i):
			continue
		var g: Dictionary = main.gates.gates[i]
		var ax: Vector3 = g["axis"]
		var room := INF
		for k in 136:
			var q: Vector3 = (g["pos"] as Vector3) - ax * (Gates.HALF + 20.0 * k)
			room = minf(room, Data.WORLD_EDGE - q.length()) # (past the map's edge the ship is held back)
			for sd in solids:
				if int(sd[3]) == -2:
					continue # (tubes: the ship meets its own on purpose)
				room = minf(room, q.distance_to(Solids.on_seg(sd[0], sd[1], q)) - float(sd[2]))
		if room > best_room:
			best_room = room
			best = i
	print("WAY gate %d clear by %.0f (pad %.0f)" % [best, best_room, pad])
	_check("a gate with a clear way in", best_room > pad, "%.0f" % best_room)
	return best


func _away() -> void:
	main.ship.position += Vector3(5000, 0, 5000) # clear of both tubes: passages and refusals are forgotten
	main.run.fuel = main.run.fuel_max() # (folds burn spice: a dry tank opens the tow offer, which holds the game)
	for i in 3:
		await process_frame


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	for i in 5:
		await process_frame
	main.start_run()
	main.undock()
	main.traffic.enabled = false
	main.traffic.clear()
	main.run.bribes_made = 99 # (a rival envoy's bribe opens its box past day 20 whatever traffic does: it held case 6's fold)
	main.hud.lever.set_lever(1.0)
	for i in 400:
		if main._land < 0:
			break
		await process_frame # (the lift-off sets the ship's place from the planet each frame: it threw the first line-up off by ~500)
	for i in 3:
		await process_frame # (the run's own highliner schedule starts on its first frame: Gates._sched_step)
	gi = _clearest_gate()
	main.gates.ships[gi >> 1]["until"] = 9999.0 # (kept parked for the whole check: highliners move, Gates._sched_step)
	var t: int = main.gates.toll(gi)
	print("GATE %d to %s, toll %d" % [gi, main.gates.dest_name(gi), t])
	main.run.gold = 1000

	# 1) the first time: the keeper hails; pay; the crossing charges once
	_line_up(500.0)
	if "--debug" in OS.get_cmdline_user_args():
		var at: Vector3 = main.ship.position
		for sd: Array in Solids.all(main):
			var d: float = at.distance_to(Solids.on_seg(sd[0], sd[1], at)) - float(sd[2])
			if d < 300.0:
				print("NEAR solid kind %s gap %.0f r %.0f" % [str(sd[3]), d, float(sd[2])])
		for k in main.gates.gates.size():
			var gk: Dictionary = main.gates.gates[k]
			print("TUBE %d here %s parked %s pos %s axis %s push %s" % [k, main.gates.here(k), main.gates.parked(k), gk["pos"], gk["axis"], main.gates._wall_push(k, at, main.ship_beam())])
		await process_frame
		print("MOVED %.1f from %s to %s orbit %d sphere %s land %d gate %s core %.0f state %d" % [main.ship.position.distance_to(at), at, main.ship.position, main.orbit_body, main.ship.sphere, main._land, main.gates.gates[gi]["pos"], at.length(), main.state])
	for i in 20:
		await process_frame
	await _shot("label")
	var r := await _fly(600)
	_check("first approach hails", r == "hail")
	if r != "hail":
		print("TOLLCHECK done, %d failed" % fails)
		quit()
		return
	for i in 30:
		await process_frame
	await _shot("hail")
	main.talk.choose(0, true)
	_check("no charge before the crossing", main.run.gold == 1000)
	r = await _fly(1500)
	_check("paid passage goes through", r == "cross", "gold %d" % main.run.gold)
	_check("charged the toll once", main.run.gold == 1000 - t)

	# 2) turning round inside, back through: free
	for i in 20:
		await process_frame
	var f: Vector3 = -main.ship.forward()
	main.ship.heading = atan2(-f.x, -f.z)
	main.ship.rotation.y = main.ship.heading
	r = await _fly(1500)
	_check("turning round inside goes back through", r == "cross")
	_check("turning round inside is free", main.run.gold == 1000 - t, "gold %d" % main.run.gold)

	# 3) the next passage pays by itself, no box
	await _away()
	_line_up(400.0)
	r = await _fly(1500)
	_check("second passage: no hail, goes through", r == "cross")
	_check("second passage charged", main.run.gold == 1000 - 2 * t, "gold %d" % main.run.gold)

	# 4) a new run's first hail: turn away (nothing charged, shut, the ship comes about)
	await _away()
	main.gates._met_run = null
	main.run.gold = 1000 # (enough for any toll: two passages may have left less than one)
	var gold: int = main.run.gold
	_line_up(400.0)
	r = await _fly(600)
	_check("new run hails again", r == "hail")
	if r == "hail":
		main.talk.choose(1, true)
	_check("turned away: mouth shut", main.gates.is_shut(gi))
	r = await _fly(240)
	_check("turned away: not through", r != "cross")
	_check("turned away: no charge", main.run.gold == gold)
	var fw: Vector3 = main.ship.forward()
	_check("turned away: ship came about", fw.dot(main.gates.gates[gi]["axis"]) < 0.0, "dot %.2f" % fw.dot(main.gates.gates[gi]["axis"]))

	# 5) too poor: shut red field, the keeper's line, the ship glances off and never crosses
	await _away()
	main.gates._met_run = main.run
	main.run.gold = t - 1
	_line_up(400.0)
	main.gates.assist = 0.0 # (straight at the plane, the hardest case)
	r = await _fly(500)
	_check("too poor: no hail", r != "hail")
	_check("too poor: never through", r != "cross")
	_check("too poor: no charge", main.run.gold == t - 1)
	_check("too poor: shut", main.gates.is_shut(gi))
	main.gates.assist = 1.0
	_line_up(150.0)
	main.ship.speed = 0.0
	main.hud.lever.set_lever(0.0)
	for i in 50:
		await process_frame
	await _shot("shut")
	main.hud.lever.set_lever(1.0)

	# 6) folding straight at a shut mouth: the drive drops out short, then the field holds
	await _away()
	_line_up(2600.0)
	main.fold.toggle()
	var dropped := false
	r = ""
	for i in 900:
		var was: Vector3 = main.ship.position
		await process_frame
		if i % 60 == 0 and "--debug" in OS.get_cmdline_user_args():
			var rr: Array = main.gates._rel(gi, main.ship.position)
			print("FOLD %d along %.0f lat %.1f v %.1f mode %d state %d fuel %.1f box %s" % [i, rr[0], (rr[1] as Vector3).length(), main.ship.speed, main.fold.mode, main.state, main.run.fuel, str(main.talk._spec.get("name", main.talk._spec.keys())) if main.state == Main.S.POPUP else ""])
		if main.fold.mode == FoldDrive.F.IDLE and i > 10:
			dropped = true
		if main.ship.position.distance_to(was) > 600.0:
			r = "cross"
			print("JUMP frame %d from %s to %s fold %d" % [i, was, main.ship.position, main.fold.mode])
	_check("fold at a shut mouth: dropped out", dropped)
	_check("fold at a shut mouth: never through", r != "cross")
	_check("fold at a shut mouth: no charge", main.run.gold == t - 1)
	print("TOLLCHECK done, %d failed" % fails)
	quit()
