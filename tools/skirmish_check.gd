extends SceneTree
## Skirmishes (scripts/skirmish.gd): a system is made contested, a skirmish forced in it near the player, and watched
## to its end (who won, the winner's push); then another where the player fires on the rival's ships (reputation:
## the rival down, the holder up). Frame time and static memory while fighting; stills, and --clip frames of the
## first (every 3rd frame for 6 s). Prints SKIRMISH_CHECK fails N.
## "$G" --path . --audio-driver Dummy --fixed-fps 60 --position 400,1500 --resolution 390x844 -s res://tools/skirmish_check.gd -- --out=<dir> [--clip]

var out := "user://skirmish_check"
var clip := false
var fails := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		if a == "--clip":
			clip = true
	DirAccess.make_dir_recursive_absolute(out)
	_run()


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])


func _fail(t: String) -> void:
	fails += 1
	print("FAIL " + t)


## A spot in system s clear of every planet by `clear`.
func _open_spot(s: int, clear: float) -> Vector3:
	var c := Data.system_pos(s)
	for k in 64:
		var a := k * 0.7
		var r := Data.star_radius(s) * 1.25 + 600.0 + k * 25.0
		var p := c + Vector3(cos(a), 0.0, sin(a)) * r
		if Skirmish.around(p) != s:
			continue
		var ok := true
		for i in Data.PLANETS.size():
			if p.distance_to(Data.planet_pos(i)) < Data.planet_radius(i) + clear:
				ok = false
		if ok:
			return p
	return Vector3.INF


## Holds the ship 170 m off the fight's middle, facing it; fires on side `shoot_side` if >= 0. Returns frames run.
func _watch(main, sk, secs: float, shoot_side: int, film: String) -> Dictionary:
	var frames := 0
	var ms := 0.0
	var worst := 0.0
	var fire_t := 0.0
	var started := false
	for t in int(secs * 60.0):
		var all: Array = sk.ships()
		if all.is_empty():
			break
		var mid := Vector3.ZERO
		for p in all:
			mid += p.position
		mid /= all.size()
		var d: Vector3 = mid - main.ship.position
		d.y = 0.0
		for p in all:
			if (p as Pirate).position.distance_to(main.ship.position) < 300.0:
				started = true
		if true:
			var aim := mid
			if shoot_side >= 0 and not (sk.crews[shoot_side] as Array).is_empty():
				aim = (sk.crews[shoot_side][0] as Pirate).position
			var to: Vector3 = aim - main.ship.position
			to.y = 0.0
			main.ship.heading = atan2(-to.x, -to.z)
			main.ship.rotation.y = main.ship.heading
			if shoot_side >= 0 and to.length() > 120.0:
				main.ship.position = aim - to.normalized() * 120.0
			elif shoot_side < 0 and d.length() > 170.0:
				main.ship.position = mid - d.normalized() * 170.0
			main.ship.speed = 0.0
			if shoot_side >= 0 and to.length() < 220.0:
				fire_t -= 1.0 / 60.0
				if fire_t <= 0.0:
					fire_t = 0.3
					main._fire_player()
		await process_frame
		var dt := Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		if started:
			frames += 1
			ms += dt
			worst = maxf(worst, dt)
			if film != "" and frames % 3 == 0 and frames <= 360:
				await _shot("%s_%03d" % [film, frames / 3])
		if not sk.running():
			break
	return {"frames": frames, "ms": ms / maxf(frames, 1), "worst": worst}


func _run() -> void:
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	for i in 5:
		await process_frame
	main.start_run()
	main.undock()
	for i in 10:
		await process_frame
	main.traffic.enabled = true
	var run = main.run
	var sk: Skirmish = main.lanes.skirmish
	# a held system, made contested by another side
	var s := -1
	var spot := Vector3.INF
	for k: int in run.territory:
		if int(run.territory[k].f) >= 0:
			spot = _open_spot(k, Skirmish.PLANET_CLEAR + 60.0)
			if spot != Vector3.INF:
				s = k
				break
	if s < 0:
		_fail("no held system with open space")
		print("SKIRMISH_CHECK fails %d" % fails)
		quit()
		return
	var holder: int = run.territory[s].f
	var rival: int = (holder + 1) % 4
	run.territory[s].rival = rival
	run.territory[s].gain = 0.8
	print("SYSTEM %s holder %s rival %s contested_by %d" % [Data.system_name(s), Data.FACTIONS[holder].name,
		Data.FACTIONS[rival].name, run.contested_by(s)])
	main.ship.position = spot
	main.ship.speed = 0.0
	await process_frame
	var mem0 := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
	# 1. passing by: watched to the end
	var push0: Array = (run.territory[s].push as Array).duplicate()
	if not sk.begin(s):
		_fail("no skirmish could start")
	else:
		print("BEGIN %d v %d ships" % [sk.crews[0].size(), sk.crews[1].size()])
		var w: Dictionary = await _watch(main, sk, 90.0, -1, "clip" if clip else "")
		var mem1 := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
		print("FIGHT %d frames, %.2f ms process a frame (worst %.1f), static memory %.1f -> %.1f MB" % [w.frames, w.ms, w.worst, mem0, mem1])
		print("END %s, push %s -> %s" % [sk.last, push0, run.territory[s].push])
		if sk.running():
			_fail("the fight never ended")
		elif int(sk.last.winner) >= 0 and float(run.territory[s].push[int(sk.last.winner)]) <= float(push0[int(sk.last.winner)]):
			_fail("the winner got no push")
	await _shot("after")
	# 2. joining in against the rival
	for i in 30:
		await process_frame
	main.ship.position = spot
	run.territory[s].rival = rival
	run.territory[s].gain = 0.8
	var r_h: float = run.rep[holder]
	var r_r: float = run.rep[rival]
	if not sk.begin(s):
		_fail("no second skirmish")
	else:
		var shot_once := false
		for t in 40:
			await process_frame
		var w2: Dictionary = await _watch(main, sk, 90.0, 1, "")
		print("JOINED: hits %s, rep %s %.1f -> %.1f, %s %.1f -> %.1f" % [sk.last.get("hits"), Data.FACTIONS[holder].name,
			r_h, run.rep[holder], Data.FACTIONS[rival].name, r_r, run.rep[rival]])
		if int(sk.last.hits[1]) == 0:
			_fail("the player's shots never hit the rival")
		else:
			var lr: Dictionary = (run.rep_log[rival] as Array)[0]
			var lh: Dictionary = (run.rep_log[holder] as Array)[0]
			print("LOG %s: %s %d; %s: %s %d" % [Data.FACTIONS[rival].name, lr.text, lr.delta, Data.FACTIONS[holder].name, lh.text, lh.delta])
			if int(lr.delta) >= 0 or int(lh.delta) <= 0:
				_fail("reputation did not move")
	print("SKIRMISH_CHECK fails %d" % fails)
	quit()
