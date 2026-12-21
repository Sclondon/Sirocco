extends SceneTree
## Folding out of orbit: the fold must run, not drop out at once while the nose still faces the planet left.
## "$G" --headless --path . --audio-driver Dummy --fixed-fps 60 -s res://tools/fold_orbit_check.gd

func _initialize() -> void:
	_run()


func _run() -> void:
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	for i in 20:
		await process_frame
	main.start_run()
	main.traffic.enabled = false
	main.undock()
	for i in 150:
		await process_frame
	print("in orbit: sphere=", main.ship.sphere, " orbit=", main.orbit_planet)
	main.fold.toggle() # (as the lever pulled: swoop out, then fold)
	var folded := 0
	var dropped := false
	for i in 60 * 6:
		await process_frame
		if main.fold.mode == FoldDrive.F.FOLD:
			folded += 1
		elif folded > 0:
			dropped = true
			break
	var p: Vector3 = Data.planet_pos(main.docked_at)
	print("fold frames=%d dropped=%s over planet=%.0f" % [folded, dropped, main.ship.position.distance_to(p) - Data.planet_radius(main.docked_at)])
	print("PASSED" if folded > 60 and main.ship.position.distance_to(p) - Data.planet_radius(main.docked_at) > 300.0 else "FAILED")
	quit()
