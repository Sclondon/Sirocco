extends SceneTree
## Loads the game, lets the bot fly, trade and fight for a while, prints PASSED or FAILED.
## "$G" --headless --path . --audio-driver Dummy --fixed-fps 60 -s res://tests/smoke.gd </dev/null

const FRAMES := 60 * 120


func _initialize() -> void:
	_run()


func _run() -> void:
	var main = load("res://main.tscn").instantiate()
	main.bot = true
	root.add_child(main)
	await process_frame
	main.start_run()
	var docks := 0
	var was_port := true
	var fights := 0
	var forced := false
	var closest := INF
	for i in FRAMES:
		await process_frame
		var port: bool = main.state == main.S.PORT
		if port and not was_port:
			docks += 1
		was_port = port
		if main.pirates.size() > 0:
			fights += 1
			for p in main.pirates:
				closest = minf(closest, Vector2(p.position.x - main.ship.position.x, p.position.z - main.ship.position.z).length())
		# encounters are ships met in the world now, so a run may meet no pirates: after 40 s, bring one in once,
		# so the fight is always covered
		if not forced and fights == 0 and i > 60 * 40 and main.state == main.S.FLY:
			forced = true
			main.dev_encounter(0)
			# (in close, inside the pirates' firing reach of 3 gaps, so the fight runs: from the 180 the dev spawn
			# uses, the bot shot it down from afar and the fight went untested)
			var gap: float = 12.0 + 3.0 * main.ship_size()
			for p in main.pirates:
				p.position = main.ship.position + main.ship.forward() * gap * 2.0 + main.ship.right() * gap * 0.5
				p.position.y = 0.0
			print("no pirates met by t=%ds: one brought in" % [i / 60])
		if i % 600 == 0:
			print("t=%ds day=%.1f gold=%d hull=%d cargo=%d state=%d" % [i / 60, main.run.day, main.run.gold, main.run.hull, main.run.cargo_count(), main.state])
	var ok: bool = main.run.day > 10.0 and docks >= 1 and fights > 0
	print("docks=%d pirate_frames=%d closest pirate %.1f" % [docks, fights, closest])
	print("PASSED" if ok else "FAILED")
	quit(0 if ok else 1)
