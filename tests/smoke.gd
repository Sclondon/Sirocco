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
	for i in FRAMES:
		await process_frame
		var port: bool = main.state == main.S.PORT
		if port and not was_port:
			docks += 1
		was_port = port
		if main.pirates.size() > 0:
			fights += 1
		if i % 600 == 0:
			print("t=%ds day=%.1f gold=%d hull=%d cargo=%d state=%d" % [i / 60, main.run.day, main.run.gold, main.run.hull, main.run.cargo_count(), main.state])
	var ok: bool = main.run.day > 10.0 and docks >= 1
	print("docks=%d pirate_frames=%d" % [docks, fights])
	print("PASSED" if ok else "FAILED")
	quit(0 if ok else 1)
