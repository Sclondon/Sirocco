extends SceneTree
## Why the bot (or a player) does or doesn't dock: prints the ship's state every 2 s while the bot flies.
## "$G" --headless --path . --audio-driver Dummy --fixed-fps 60 -s res://tools/dock_probe.gd

func _initialize() -> void:
	_run()


func _run() -> void:
	var main = load("res://main.tscn").instantiate()
	main.bot = true
	root.add_child(main)
	await process_frame
	main.start_run()
	for i in 60 * 120:
		await process_frame
		if i % 300 == 0 and main.ship:
			var d := -1.0
			if main.course >= 0:
				d = main.ship.position.distance_to(Data.planet_pos(main.course)) - Data.planet_radius(main.course)
			print("t=%d state=%d course=%d dist=%.0f near=%d orbit=%d speed=%.1f thr=%.2f max=%.1f fuel=%.1f dry=%s lever=%.2f sphere=%s" % [
				i / 60, main.state, main.course, d, main.near_planet, main.orbit_planet, main.ship.speed, main.ship.throttle,
				main.ship.max_speed, main.run.fuel, main.run.dry(), main.hud.lever.lever, main.ship.sphere], " kind=", main.run.kind, " gold=", main.run.gold, " docked_at=", main.docked_at, " pos=", main.ship.position.round())
	quit()
