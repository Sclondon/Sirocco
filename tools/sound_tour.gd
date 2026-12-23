extends SceneTree
## About a minute of play for hearing the sound mix (Sound, scripts/sound.gd): the port, launch, cruising, a fold,
## a trader's hail, a pirate fight with your guns and their shots on your shield, flying on, a landing. Prints each
## sound as it plays. To hear it, record with Godot's movie maker (no speakers) and take the audio out:
##   "$G" --path . --position 400,1500 --resolution 390x844 --fixed-fps 30 --write-movie <dir>/tour.avi -s res://tools/sound_tour.gd [-- --no-limit]
## Headless (no recording): add --headless --audio-driver Dummy. Prints SOUND lines and the music track changes.

var main: Main


func _initialize() -> void:
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _wait(s: float) -> void:
	await create_timer(s).timeout


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	Sound.me.tool = true # (sound on without a press, and with the window unfocused)
	Sound.me._unlocked = true
	Sound.me._apply()
	Sound.me.trace = true
	if "--no-limit" in OS.get_cmdline_user_args(): # (to hear whether the files alone keep under full scale, as on the web)
		AudioServer.set_bus_effect_enabled(0, 0, false)
	await _wait(2.0)
	main.start_run()
	main.traffic.enabled = false
	await _wait(5.0) # the glide to the port and the shop
	print("T %.1f launch" % _now())
	main.hud.port.launch()
	await _wait(3.0)
	main.hud.lever.lever = 1.0 # cruise
	await _wait(6.0)
	print("T %.1f fold" % _now())
	main.fold.toggle()
	await _wait(5.0)
	main.fold.toggle()
	await _wait(3.0)
	print("T %.1f hail" % _now())
	main.dev_encounter(2)
	await _wait_box(10.0)
	if main.talk != null and main.talk.visible:
		main.talk.choose(1)
		await _wait(3.0)
	print("T %.1f pirates" % _now())
	main.dev_encounter(0)
	await _wait_box(10.0)
	if main.talk != null and main.talk.visible:
		main.talk.choose(1) # fight
	await _wait(1.0)
	main.hud.console.fire.held = true # (the fire dome)
	for i in 40: # (your guns, at their own rate)
		if main.state == Main.S.FLY:
			main._fire_player()
		await _wait(0.3)
	main.hud.console.fire.held = false
	await _wait(4.0)
	# a landing at the nearest world
	print("T %.1f land" % _now())
	main.hud.lever.lever = 0.0
	var p := main.nearest_port() if main.has_method("nearest_port") else 0
	if main.state == Main.S.POPUP and main.talk != null and main.talk.visible:
		main.talk.choose(0)
		await _wait(2.0)
	var c := Data.planet_pos(p)
	main.ship.position = c + Vector3(0, 0, 1) * (Data.planet_radius(p) + 30.0)
	main.near_planet = p
	main.state = Main.S.FLY
	main._into_orbit(p)
	await _wait(2.5)
	main._start_land(p, 1)
	await _wait(main.land_time + 5.0)
	print("T %.1f end" % _now())
	quit()


func _wait_box(limit: float) -> void:
	var t := 0.0
	while t < limit and not (main.talk != null and main.talk.visible):
		await _wait(0.2)
		t += 0.2
	await _wait(3.0) # (the line types and speaks)


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0
