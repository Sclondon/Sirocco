extends SceneTree
## Derelicts (scripts/derelicts.gd): stills near, middling and far, a trap beside a real one from middling distance,
## and clips of flying up and taking the card (--clip take) and of a trap springing (--clip trap); --time measures
## frame times with and without a wreck near (run without --fixed-fps for that). Prints DER lines.
## "$G" --path . --audio-driver Dummy --fixed-fps 30 --position 400,1500 --resolution 390x844 -s res://tools/derelict_shots.gd -- --out=<dir> [--clip=take|trap] [--time]

var out := "user://derelict_shots"
var clip := ""
var timing := false
const START := Vector3(2600, 0, 5500)


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		if a.begins_with("--clip="):
			clip = a.substr(7)
		if a == "--time":
			timing = true
	DirAccess.make_dir_recursive_absolute(out)
	_run()


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])


func _hand(main, n: int) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 5 + n
	main.run.hand.clear()
	main.run.hand_from.clear()
	for i in n:
		main.run.hand.append(r.randi_range(0, 51))
		main.run.hand_from.append([-1, 1.0, 0])


func _fly(main, at: Vector3, to: Vector3, speed := -1.0) -> void:
	main.orbit_planet = -1
	main.orbit_body = -1
	main.orbit_star = -1
	main.set("_orbit_t", 0.0)
	main.set("_leaving", -1)
	main.set("_ride", -1)
	main.ship.sphere = false
	main.ship.basis = Basis()
	main.ship.position = at
	main.ship.heading = atan2(-to.x, -to.z)
	main.ship.rotation.y = main.ship.heading
	main.ship.speed = main.ship.max_speed if speed < 0.0 else speed
	main.hud.lever.set_lever(1.0 if speed < 0.0 else speed / main.ship.max_speed)
	main.hud.show_flight()


func _frames(n: int) -> void:
	for f in n:
		await process_frame


## The ship d m short of p, looking at it, still.
func _look(main, p: Vector3, d: float, from_dir: Vector3) -> void:
	_fly(main, p + from_dir.normalized() * d, -from_dir, 0.0)
	main.ship.speed = 0.0
	main.hud.lever.set_lever(0.0)


func _clear(w) -> void:
	for e in w._dev:
		w._free(e)
	w._dev.clear()


func _run() -> void:
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	for i in 5:
		await process_frame
	main.start_run()
	main.undock()
	for i in 20:
		await process_frame
	main.traffic.enabled = false
	main.run.day = 12.0
	_hand(main, 5)
	var w: Derelicts = main.lanes.piracy.wrecks
	for e in w.list:
		w._free(e)
	w.list.clear() # (only the ones placed here)
	_fly(main, START, Vector3(1, 0, 0.3))
	await _frames(10)
	var dir := Vector3(-1, 0, -0.3).normalized()
	if timing:
		await _time(main, w, dir)
		quit()
		return
	if clip == "near": # 4 s of a real one near, the ship still
		var en: Dictionary = w.dev_spawn(400.0, 0)
		_look(main, en.pos, 95.0, dir)
		await _frames(90)
		for f in 120:
			await process_frame
			if f % 2 == 0:
				await _shot("near_%03d" % (f / 2))
		quit()
		return
	if clip == "take" or clip == "trap":
		await _film(main, w, dir, clip == "trap")
		quit()
		return
	# a real one: near, middling, far
	var e: Dictionary = w.dev_spawn(400.0, 0)
	var p: Vector3 = e.pos
	for v in [["near", 50.0], ["mid", 260.0], ["far", 640.0]]:
		_look(main, p, float(v[1]), dir)
		await _frames(150 if v[0] == "near" else 60)
		await _shot("real_" + String(v[0]))
		print("DER ", v[0], " built ", not (e.w as Dictionary).is_empty())
	print("DER clear")
	_clear(w)
	await _frames(3)
	print("DER cleared")
	# a trap beside a real one, from middling distance
	_look(main, START, 0.0, dir)
	await _frames(2)
	var a: Dictionary = w.dev_spawn(400.0, 0, -45.0)
	await _frames(3)
	print("DER real built")
	var b: Dictionary = w.dev_spawn(400.0, 1, 45.0)
	await _frames(3)
	print("DER trap built")
	var mid: Vector3 = (a.pos + b.pos) * 0.5
	# far first, then nearer: the nearest stays outside SPRING (the trap 157 m off), so the band stays dark
	_look(main, mid, 640.0, dir)
	await _frames(150)
	await _shot("pair_far_real_left_trap_right")
	_look(main, mid, 270.0, dir)
	await _frames(60)
	await _shot("pair_mid_real_left_trap_right")
	_look(main, mid, 200.0, dir)
	await _frames(45)
	await _shot("pair_close_real_left_trap_right")
	_look(main, mid, 150.0, dir)
	await _frames(45)
	await _shot("pair_near_real_left_trap_right")
	# a full hold at the card
	_clear(w)
	quit()


## Flying up and taking the card (and, for a trap, the band springing): every 2nd frame.
func _film(main, w: Derelicts, dir: Vector3, trap: bool) -> void:
	_look(main, START, 0.0, dir)
	await _frames(2)
	var e: Dictionary = w.dev_spawn(420.0, 1 if trap else 0)
	await _frames(5)
	var book := int(e.w.book)
	var at: Vector3 = (w.piracy.lanes.tow.loose[book] as Dictionary).at
	var from: Vector3 = main.ship.position - at
	from.y = 0.0
	_fly(main, at + from.normalized() * 260.0, -from, main.ship.max_speed * 0.7)
	await _frames(20)
	var n := 0
	var after := -1
	for f in 330:
		var lw: Dictionary = w.piracy.lanes.tow.loose.get(book, {})
		if not lw.is_empty():
			var to: Vector3 = (lw.at as Vector3) - main.ship.position
			to.y = 0.0
			var want := atan2(-to.x, -to.z)
			main.ship.heading = lerp_angle(main.ship.heading, want, 0.08)
		elif after < 0:
			after = f
			print("DER taken at frame ", f, " hand ", main.run.hand.size(), " pirates ", main.pirates.size())
		if after >= 0 and f - after > (110 if trap else 60):
			break
		await process_frame
		if f % 2 == 0:
			await _shot("%s_%03d" % ["trap" if trap else "take", n])
			n += 1
	print("DER film frames ", n, " pirates ", main.pirates.size())


func _time(main, w: Derelicts, dir: Vector3) -> void:
	for with in [false, true]:
		_clear(w)
		_look(main, START, 0.0, dir)
		if with:
			w.dev_spawn(100.0, 0)
			w.dev_spawn(150.0, 0, 60.0)
		await _frames(60)
		var t0 := Time.get_ticks_usec()
		await _frames(240)
		print("DER time ", "two wrecks" if with else "none", " ms/frame ", (Time.get_ticks_usec() - t0) / 240000.0)
