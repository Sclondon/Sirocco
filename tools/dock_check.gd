extends SceneTree
## Can a player dock by hand? Flies with the console's stick (fake touches) at a market planet and at a capital's
## station, presses the console's dock key, and prints DOCKED / NOT DOCKED for each. No bot.
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x844 -s res://tools/dock_check.gd

var main


func _initialize() -> void:
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _touch(index: int, at: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = root.get_final_transform() * at
	e.pressed = pressed
	Input.parse_input_event(e)


func _drag(index: int, at: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = index
	e.position = root.get_final_transform() * at
	Input.parse_input_event(e)


# Puts the ship `back` short of a point, nose on, and flies at it with the stick pushed straight up until the dock
# key lights (or time runs out); then presses the key. Returns whether the game docked.
func _fly_and_dock(name: String, target: Vector3, back: float, want: int) -> bool:
	var c: Console = main.hud.console
	main.ship.sphere = false
	var dir := Vector3(1, 0, 0.3).normalized()
	main.ship.position = target - dir * back
	main.ship.position.y = 0.0
	main.ship.heading = atan2(-dir.x, -dir.z)
	main.ship.speed = 0.0
	await _frames(5)
	var home := c.point("Stick")
	var px := c.model.px_per_metre()
	_touch(0, home, true)
	await _frames(1)
	_drag(0, home + Vector2(0, -0.6) * px)
	var t := 0
	while t < 60 * 40 and not c._can_dock():
		await _frames(1)
		t += 1
		if t % 60 == 0:
			print("  t=%d dist=%.0f near=%d orbit=%d sphere=%s state=%d" % [t / 60, main.ship.position.distance_to(target), main.near_planet, main.orbit_planet, main.ship.sphere, main.state])
	_touch(0, home, false)
	print("%s: lit after %.1f s near=%d (want %d) orbit=%d speed=%.1f" % [name, t / 60.0, main.near_planet, want, main.orbit_planet, main.ship.speed])
	await _frames(20)
	_touch(1, c.point("Dock"), true)
	_touch(1, c.point("Dock"), false)
	await _frames(5)
	var ok: bool = main.state == main.S.PORT and main.docked_at == want
	print("%s: %s at %d" % [name, "DOCKED" if ok else "NOT DOCKED", main.docked_at])
	return ok


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(20)
	main.start_run()
	main.traffic.enabled = false
	await _frames(5)
	main.undock()
	await _frames(30)
	# a market planet
	var ports := Data.markets()
	var p: int = ports[3 % ports.size()]
	var ok1 := await _fly_and_dock("planet " + Data.planet_name(p), Data.planet_pos(p), Data.planet_radius(p) + 220.0, p)
	main.undock()
	await _frames(30)
	# a capital's station
	var ok2 := false
	for o: Dictionary in main.lanes.outposts:
		if String(o["kind"]) == "station" and int(o["market"]) >= 0:
			ok2 = await _fly_and_dock("station of " + Data.planet_name(o["market"]), o["pos"], Lanes.STATION_R + 260.0, o["market"])
			break
	print("PASSED" if ok1 and ok2 else "FAILED")
	quit()
