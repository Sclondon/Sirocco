extends SceneTree
## Leaves an orbit every way a player can and then flies by the stick alone, in the Drifter and the Barge: the plate
## (leave_orbit), climbing out (the climb key), the fold key over the planet, and docking then undocking. Each case
## catches the orbit by flying in, waits, leaves, and then pushes the stick forward for 4 s with nothing else held:
## it fails if the ship does not get up to most of its cruise speed and move away. A box that opens on the way
## (a house's offer, a hail) is answered by closing it, as a player would. Prints LEAVE lines and "fails N".
## Run: godot --headless --path . --audio-driver Dummy -s res://tools/orbit_leave_check.gd

var main: Main
var fails := 0


func _initialize() -> void:
	_run()


func _frames(n: int) -> void:
	for i in n:
		_answer()
		await process_frame


var answered := []


func _answer() -> void:
	if main.talk != null and main.talk.is_open(): # (answered as a player would: its last choice, then the reply)
		var who := str(main.talk._spec.get("name", "")) + " / " + str(main.talk._spec.get("who", ""))
		if who not in answered:
			answered.append(who)
			print("   (box: %s)" % who)
		main.talk.choose(99, true)


func _catch(planet: int) -> bool:
	main.fold.stop() # (the fold case's fold, engaged after its climb out, would carry on into this one)
	main.orbit_planet = -1
	main._ride = -1
	main._leaving = -1
	main._just_left = -1
	main._orbit_t = 0.0
	main.ship.sphere = false
	main.ship.basis = Basis()
	var c: Vector3 = Data.planet_pos(planet)
	var f := Vector3(0.6, 0, -0.8)
	main.ship.position = c - f * (Data.planet_radius(planet) + 160.0)
	main.ship.heading = atan2(-f.x, -f.z)
	main.ship.rotation.y = main.ship.heading
	main.ship.speed = 0.0
	main._follow_cam(1.0, true)
	if main.state != Main.S.FLY:
		main._resume()
	main.hud.stick.value = Vector2(0, 1)
	for i in 900:
		_answer()
		await process_frame
		if OS.get_cmdline_user_args().has("--trace") and i % 30 == 0:
			print("     t%d gap %.0f spd %.1f fold %d st %d ride %d orb %d sph %s" % [i, main.ship.position.distance_to(c) - Data.planet_radius(planet), main.ship.speed, main.fold.mode, main.state, main._ride, main.orbit_planet, main.ship.sphere])
		if main.ship.sphere:
			main.hud.stick.value = Vector2.ZERO
			await _frames(150)
			return true
	main.hud.stick.value = Vector2.ZERO
	print("   (no catch: gap %.1f speed %.1f state %d land %d leaving %d just_left %d fold %s pos %s)" % [main.ship.position.distance_to(c) - Data.planet_radius(planet), main.ship.speed, main.state, main._land, main._leaving, main._just_left, main.fold.busy(), main.ship.position])
	var pz = main.lanes.piracy
	print("   (down %s  hand_view %s  shield %s  run over %s  map %s)" % [str(pz._down.keys()) if pz != null else "-", main.hud.hand_view.open if main.hud.get("hand_view") else "-", main.run.shield, main.run.get("over"), main.state == Main.S.MAP])
	return false


func _leave(how: String) -> void:
	match how:
		"plate":
			main.leave_orbit()
		"climb":
			Input.action_press("climb")
			for i in 600:
				_answer()
				await process_frame
				if main._leaving >= 0 or not main.ship.sphere:
					break
			Input.action_release("climb")
		"fold":
			main.fold.toggle()
		"dock":
			main.dock_near()
			await _frames(240)
			if main.state != Main.S.PORT:
				print("   (not docked: state %d)" % main.state)
			main.undock()
	for i in 900:
		_answer()
		await process_frame
		if main._leaving < 0 and not main.ship.sphere and main._land < 0 and not main.fold.busy() and main._orbit_t <= 0.0:
			break
	if main.fold.busy():
		main.fold.toggle()
	await _frames(30)


func _fly_after(name: String) -> void:
	var from: Vector3 = main.ship.position
	var top := 0.0
	main.hud.stick.value = Vector2(0, 1)
	for i in 240:
		_answer()
		await process_frame
		top = maxf(top, main.ship.speed)
	main.hud.stick.value = Vector2.ZERO
	var moved := main.ship.position.distance_to(from)
	var want: float = 0.75 * main.ship.max_speed if "max_speed" in main.ship else 25.0
	var ok := top >= want and moved > 20.0 # (undocking resumes in orbit: flying round the planet counts) # (4 s from a standstill: the Barge gathers speed slowly)
	if not ok:
		fails += 1
	print("LEAVE %-22s top speed %5.1f (want %.0f)  moved %6.1f  state %d  sphere %s  leaving %d  %s" % [
		name, top, want, moved, main.state, main.ship.sphere, main._leaving, "ok" if ok else "FAIL"])


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(10)
	main.start_run()
	main.undock()
	await _frames(10)
	main.leave_orbit()
	await _frames(120)
	main.traffic.enabled = false
	main.traffic.clear()
	var home := Data.planet_system(0)
	var planet := -1
	for i in Data.PLANETS.size():
		if Data.planet_system(i) == home and Data.is_market(i) and Data.planet_parent(i) < 0:
			planet = i
			break
	for hull in ["Drifter", "Barge"]:
		for h in Data.HULLS.size():
			if Data.HULLS[h]["name"] == hull and main.run.kind != h:
				main.run.gold += main.run.hull_cost(h) + 100
				main.buy_hull(h)
		for how in ["plate", "climb", "fold", "dock"]:
			main.run.fuel = main.run.fuel_max()
			main.run.day = minf(main.run.day, 20.0)
			if not await _catch(planet):
				fails += 1
				print("LEAVE %s %s: the orbit never caught the ship  FAIL" % [hull, how])
				continue
			await _leave(how)
			await _fly_after(hull + " " + how)
	# a box met in open flight (a rival's envoy, the one that showed up above), each answer, then the stick alone
	for pick in 3:
		main.fold.stop()
		main.ship.position = Vector3(0, 0, 5600)
		main.ship.speed = 0.0
		if main.state != Main.S.FLY:
			main._resume()
		await _frames(20)
		var f := (main.run.side + 1) % 4
		main.run.offer = {"faction": f, "say_gift": "+500", "gift": {"kind": "gold", "gold": 500}}
		main.meet_envoy(main.run.offer)
		await _frames(30)
		main.talk.choose(pick, true)
		await _frames(150) # (the reply line holds the game a moment)
		await _fly_after("envoy answer %d" % pick)
	print("ORBIT LEAVE fails %d  (boxes answered: %d)" % [fails, answered.size()])
	quit()
