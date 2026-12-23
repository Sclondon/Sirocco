extends SceneTree
## Faction patrols by reputation (Lanes._patrols, run.patrol_mood, Main.meet_patrol): for "stop" and "attack", a
## patrol of a faction set to that step flies near the player and must meet them once; the inspection's two choices
## (with contraband in the hold, and clean) and the attack's fight are taken; reputation must move as rep_event says.
## Prints PATROL_CHECK fails N, and saves a still of each box.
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


## Puts the ship 150 m beside the nearest patrol of faction f in open space and waits up to 6 s for a meeting.
func _meet(main, f: int, mood: String) -> Dictionary:
	var lanes: Lanes = main.lanes
	for g in lanes.groups:
		if g["kind"] != "patrol" or int(g.get("fac", -1)) != f or g.get("stopped", false) or g.get("away", false):
			continue
		var p: Vector3 = g["p"]
		var clear := true
		for i in Data.PLANETS.size():
			if p.distance_to(Data.planet_pos(i)) < Data.planet_radius(i) + 400.0:
				clear = false
		if not clear:
			continue
		main.traffic._flown = 1000.0
		main.traffic._met_day = -1000.0
		for t in 360:
			var q: Vector3 = g["p"]
			main.ship.position = q + Vector3(150, 0, 0)
			main.ship.speed = 0.0
			await process_frame
			if main.state == Main.S.POPUP:
				return g
		print("FAIL no meeting with a %s patrol of %s" % [mood, Data.FACTIONS[f].name])
		fails += 1
		return {}
	print("FAIL no patrol of %s in open space" % Data.FACTIONS[f].name)
	fails += 1
	return {}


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
	# reputation steps: Cold (stop) and Hostile (attack), found by walking the value down
	for want in [["stop", stop_f], ["attack", att_f]]:
		var f: int = want[1]
		var v := 0.0
		while run.patrol_mood(f) != want[0] and v > -500.0:
			v -= 1.0
			run.rep[f] = v
		print("MOOD %s at rep %.0f: %s" % [Data.FACTIONS[f].name, v, run.patrol_mood(f)])
	# the inspection, with contraband
	run.hand.append(Cards.JOKER)
	run.hand_from.append([-1, run.day, 0])
	var g := await _meet(main, stop_f, "stop")
	if not g.is_empty():
		await _shot("stop")
		var before: float = run.rep[stop_f]
		main.talk.choose(0, true)
		for i in 60:
			await process_frame
		var jokers := 0
		for c in run.hand:
			jokers += 1 if Cards.is_joker(c) else 0
		print("STOP submit: jokers left %d, rep %.1f -> %.1f, state %d" % [jokers, before, run.rep[stop_f], main.state])
		if jokers > 0 or run.rep[stop_f] >= before:
			fails += 1
			print("FAIL contraband not taken or rep not lowered")
		if main.state == Main.S.POPUP:
			main.talk.choose(0, true)
	# the same group never stops you twice
	var g2 := await _meet(main, stop_f, "stop")
	if not g2.is_empty() and g2 == g:
		fails += 1
		print("FAIL the same patrol stopped twice")
	if not g2.is_empty():
		var before2: float = run.rep[stop_f]
		main.talk.choose(1, true)
		for i in 60:
			await process_frame
		print("STOP refuse: rep %.1f -> %.1f" % [before2, run.rep[stop_f]])
		if main.state == Main.S.POPUP:
			main.talk.choose(0, true)
	# the attack
	var ga := await _meet(main, att_f, "attack")
	if not ga.is_empty():
		var hostile: int = main.pirates.size()
		print("ATTACK: %d hostile ships, group away %s" % [hostile, ga.get("away", false)])
		if hostile < 2 or not ga.get("away", false):
			fails += 1
			print("FAIL the patrol did not turn on the player")
		await _shot("attack")
		var before3: float = run.rep[att_f]
		main.talk.choose(0, true)
		for i in 90:
			await process_frame
		print("ATTACK fight: rep %.1f -> %.1f" % [before3, run.rep[att_f]])
		await _shot("attack_fight")
	print("PATROL_CHECK fails %d" % fails)
	quit()
