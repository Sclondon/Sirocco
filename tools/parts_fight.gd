extends SceneTree
## Real fights flown by the bot, by the ship parts fitted: raiders come at a Drifter in open space, as strong as Traffic
## makes them on that day. For each day, band and set of parts: fights won, the shield's lowest and the seconds taken.
##   "$G" --headless --path . --audio-driver Dummy --fixed-fps 60 -s res://tools/parts_fight.gd -- [--n=6] [--day=120]
## The bot flies straight at its target and never dodges: compare the rows with each other, not with a player.

const KITS := [[], ["s_shield", "s_guns"], ["s_shield", "s_shield2", "s_guns", "s_guns2"]]
const CASES := [[10.0, 1], [50.0, 2], [120.0, 3]] # [day, raiders]
const LIMIT := 75.0 # s
var n := 6
var only := 0.0 # --day=120: that case alone


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--n="):
			n = int(a.substr(4))
		elif a.begins_with("--day="):
			only = float(a.substr(6))
	_run()


func _run() -> void:
	for cs: Array in CASES:
		if only > 0.0 and cs[0] != only:
			continue
		for kit: Array in KITS:
			var won := 0
			var lost := 0
			var low: Array = []
			var secs: Array = []
			var stats := ""
			for i in n:
				seed(100 + i)
				var r: Array = await _fight(kit, cs, 100 + i)
				won += 1 if r[0] == "won" else 0
				lost += 1 if r[0] == "lost" else 0
				low.append(r[1])
				secs.append(r[2])
				stats = r[3]
			low.sort()
			secs.sort()
			print("FIGHT day %3d, %d raider%s, %-44s %s  won %d lost %d unfinished %d of %d; shield at its lowest (median) %d%%; %.0f s" % [cs[0], cs[1],
				"s" if cs[1] > 1 else " ", str(kit), stats, won, lost, n - won - lost, n, roundi(100.0 * float(low[n / 2])), secs[n / 2]])
	print("DONE")
	quit()


func _fight(kit: Array, cs: Array, sd: int) -> Array:
	var main: Main = load("res://main.tscn").instantiate()
	main.bot = true
	root.add_child(main)
	await process_frame
	main.start_run()
	main.undock()
	main.traffic.enabled = false
	for i in 90:
		await process_frame
	var run := main.run
	run.day = cs[0]
	for id: String in kit:
		run.fit_part(id)
	run.shield = run.shield_max()
	var pir: Piracy = main.lanes.piracy
	var spot := Vector3(-3200, 0, 2600)
	for k in 400:
		var a := k * 2.399
		var p := Vector3(cos(a), 0.0, sin(a)) * (2500.0 + k * 9.0)
		if pir._body_near(p) == Vector3.INF and main.traffic._clear(p, 900.0):
			spot = p
			break
	main.orbit_planet = -1
	main.ship.sphere = false
	main.ship.basis = Basis()
	main.ship.position = spot
	main.ship.heading = 0.6
	main.ship.rotation.y = 0.6
	for i in 20:
		await process_frame
	var out := [""]
	pir.downed.connect(func(_by: String) -> void: out[0] = "lost")
	var r := RandomNumberGenerator.new()
	r.seed = sd
	for j in int(cs[1]):
		var pr := Pirate.new()
		pr.setup(Models.fleet(Data.PIRATE_MODEL))
		pr.position = main.ship.position + main.ship.forward() * r.randf_range(150.0, 220.0) + main.ship.right() * r.randf_range(-90.0, 90.0)
		pr.heading = main.ship.heading + PI
		pr.hp = 25.0 + run.day * 0.35 # (as Traffic._add_group)
		pr.max_speed = 44.0 + run.day * 0.07
		pr.damage = 5.0 + run.day / 25.0
		main.add_child(pr)
		main.pirates.append(pr)
	var low := 1.0
	var t := 0.0
	while out[0] == "" and t < LIMIT:
		await process_frame
		t += 1.0 / 60.0
		low = minf(low, run.shield / run.shield_max())
		if main.pirates.is_empty():
			out[0] = "won"
	var stats := "shield %d guns %d every %.2f s" % [run.shield_max(), run.gun_damage(), run.fire_interval()]
	paused = false
	main.queue_free()
	await process_frame
	await process_frame
	return [out[0], low, t, stats]
