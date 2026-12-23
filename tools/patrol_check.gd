extends SceneTree
## Faction patrols by reputation (Lanes._patrols, run.patrol_mood, Main.meet_patrol). For a side set to "stop": a
## patrol signals, closes in and inspects (contraband aboard: taken, reputation down); another of that side within
## the inspection gap leaves you alone; after it, one signals again and outrunning it counts as a refusal. For a side
## set to "attack": its warships turn on you, and fighting costs reputation. Prints PATROL_CHECK fails N and saves a
## still of each box.
## "$G" --path . --audio-driver Dummy --fixed-fps 60 --position 400,1500 --resolution 390x844 -s res://tools/patrol_check.gd -- --out=<dir>

var out := "user://patrol_check"
var fails := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	_run()


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])


func _fail(t: String) -> void:
	fails += 1
	print("FAIL " + t)


## A fresh patrol of faction f, or {}.
func _patrol(main, f: int) -> Dictionary:
	for g in main.lanes.groups:
		if g["kind"] == "patrol" and int(g.get("fac", -1)) == f and not g.get("stopped", false) \
				and not g.get("away", false) and not g.get("calling", false):
			return g
	return {}


## Away from the planet nearest q (patrols loop round their capitals; meetings keep clear of planets).
func _out(q: Vector3) -> Vector3:
	var best := 0
	for i in Data.PLANETS.size():
		if q.distance_to(Data.planet_pos(i)) - Data.planet_radius(i) < q.distance_to(Data.planet_pos(best)) - Data.planet_radius(best):
			best = i
	var o := q - Data.planet_pos(best)
	o.y = 0.0
	return o.normalized()


## Holds the ship 300 m off patrol g (inside the call, outside the box) for up to `secs`; "run" then takes it 1500 m
## away. Returns what happened: "box", "called", "ran" or "none".
func _near(main, g: Dictionary, secs: float, run_off := false) -> String:
	if g.is_empty():
		return "no patrol"
	main.traffic._flown = 1000.0
	var called := false
	for t in int(secs * 60.0):
		var q: Vector3 = main.lanes._group_frame(g)[0]
		if not called:
			main.ship.position = q + _out(q) * 300.0
		main.ship.speed = 0.0
		await process_frame
		if main.state == Main.S.POPUP:
			return "box"
		if g.get("calling", false) and not called:
			called = true
			if run_off:
				main.ship.position = q + _out(q) * 1500.0
		if called and run_off and not g.get("calling", false):
			return "ran"
	return "called" if called else "none"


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
	var stop_f: int = (int(run.side) + 1) % 4
	var att_f: int = (int(run.side) + 2) % 4
	for want in [["stop", stop_f], ["attack", att_f]]:
		var f: int = want[1]
		var v := float(run.rep[f])
		while run.patrol_mood(f) != want[0] and v > -500.0:
			v -= 1.0
			run.rep[f] = v
		if run.patrol_mood(f) != want[0]:
			v = 0.0
			while run.patrol_mood(f) != want[0] and v < 500.0:
				v += 1.0
				run.rep[f] = v
		print("MOOD %s at rep %.0f: %s" % [Data.FACTIONS[f].name, v, run.patrol_mood(f)])
	# 1. contraband aboard: signalled, closed in, inspected
	run.hand.append(Cards.JOKER)
	run.hand_from.append([-1, run.day, 0])
	var g: Dictionary = _patrol(main, stop_f)
	print("GAP with contraband %.0f days (seat 3, else 7)" % main.lanes.inspection_gap(g))
	var r: String = await _near(main, g, 8.0)
	if r != "box":
		_fail("no inspection (%s)" % r)
	else:
		await _shot("stop")
		var before: float = run.rep[stop_f]
		main.talk.choose(0, true)
		for i in 60:
			await process_frame
		var jokers := 0
		for c in run.hand:
			jokers += 1 if Cards.is_joker(c) else 0
		print("STOP submit: jokers left %d, rep %.1f -> %.1f" % [jokers, before, run.rep[stop_f]])
		if jokers > 0 or run.rep[stop_f] >= before:
			_fail("contraband not taken or rep not lowered")
		if main.state == Main.S.POPUP:
			main.talk.choose(0, true)
	# 2. within the gap no other patrol of that side calls
	var g2: Dictionary = _patrol(main, stop_f)
	r = await _near(main, g2, 4.0)
	print("SAME DAY: %s (want none)" % r)
	if r != "none":
		_fail("inspected again within the gap")
	# 3. a week on: called again; outrunning it is a refusal
	run.day += main.lanes.inspection_gap(g2) + 0.5
	var before2: float = run.rep[stop_f]
	r = await _near(main, g2, 10.0, true)
	print("RAN: %s, rep %.1f -> %.1f" % [r, before2, run.rep[stop_f]])
	if r != "ran" or run.rep[stop_f] >= before2:
		_fail("outrunning an inspection was not a refusal")
	# 4. the attack (reputation eases back by the day: set it again, well past the step)
	run.rep[att_f] = float(run.rep[att_f]) - 15.0
	var ga: Dictionary = _patrol(main, att_f)
	if ga.is_empty():
		_fail("no attack patrol")
		print("PATROL_CHECK fails %d" % fails)
		quit()
		return
	main.traffic._flown = 1000.0
	for t in 360:
		var qa: Vector3 = main.lanes._group_frame(ga)[0]
		main.ship.position = qa + _out(qa) * 150.0
		main.ship.speed = 0.0
		await process_frame
		if main.state == Main.S.POPUP:
			break
	var hostile: int = main.pirates.size()
	print("ATTACK: %d hostile ships, group away %s" % [hostile, ga.get("away", false)])
	if hostile < 2 or not ga.get("away", false):
		_fail("the patrol did not turn on the player")
	else:
		await _shot("attack")
		var before3: float = run.rep[att_f]
		main.talk.choose(0, true)
		for i in 90:
			await process_frame
		print("ATTACK fight: rep %.1f -> %.1f" % [before3, run.rep[att_f]])
		if run.rep[att_f] >= before3:
			_fail("fighting a patrol cost no reputation")
	print("PATROL_CHECK fails %d" % fails)
	quit()
