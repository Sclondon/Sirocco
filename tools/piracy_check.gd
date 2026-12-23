extends SceneTree
## Piracy (scripts/piracy.gd): fires on a lane trader until it dies (its shield, its call, a plea, the wreck's loose
## cards), scoops them; your shield taking hits and falling; a pirate cutting your tail card with your shield down
## and being killed for it. Stills of each. Prints PIRACY_CHECK fails N.
## "$G" --path . --audio-driver Dummy --fixed-fps 60 --position 400,1500 --resolution 390x844 -s res://tools/piracy_check.gd -- --out=<dir>

var out := "user://piracy_check"
var fails := 0
var clip := false # --clip: frames of the robbery (first shot to the scoop) and of being downed, every 3rd frame
var _cf := 0
var _cn := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		if a == "--clip":
			clip = true
	DirAccess.make_dir_recursive_absolute(out)
	_run()


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])


## One frame of the clip (every 3rd call, at most 900 in all).
func _frame(tag: String) -> void:
	_cf += 1
	if not clip or _cf % 3 != 0 or _cn >= 900:
		return
	DirAccess.make_dir_recursive_absolute("%s/%s" % [out, tag])
	root.get_texture().get_image().save_png("%s/%s/f%04d.png" % [out, tag, _cn])
	_cn += 1


func _fail(t: String) -> void:
	fails += 1
	print("FAIL " + t)


func _face(main, at: Vector3) -> void:
	var to: Vector3 = at - main.ship.position
	to.y = 0.0
	main.ship.heading = atan2(-to.x, -to.z)
	main.ship.rotation.y = main.ship.heading


func _run() -> void:
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	for i in 5:
		await process_frame
	main.start_run()
	main.undock()
	for i in 10:
		await process_frame
	main.traffic.enabled = false
	var run = main.run
	var pir: Piracy = main.lanes.piracy
	for d in 6:
		run.advance(1.0)
		run.traders.tick()
	run.advance(0.5)
	for i in 10:
		await process_frame
	# 1. a lane trader under fire
	var g: Dictionary = {}
	var n: Node3D = null
	for tries in 12:
		for k in main.lanes.groups:
			if not k.has("lt") or k.get("away", false) or (run.traders.list[int(k.lt)].hand as Array).size() < 2:
				continue
			main.ship.position = (k["p"] as Vector3) + Vector3(90.0, 0.0, 60.0)
			main.ship.speed = 0.0
			for i in 15:
				await process_frame
			main.ship.position = (k["p"] as Vector3) + Vector3(90.0, 0.0, 60.0)
			for i in 10:
				await process_frame
			var m: Node3D = k["members"][0]["node"]
			if m != null and m.visible and m.global_position.distance_to(main.ship.position) < 250.0:
				g = k
				n = m
				break
		if not g.is_empty():
			break
		run.advance(0.5)
		run.traders.tick()
		for i in 5:
			await process_frame
	if g.is_empty():
		_fail("no lane trader out")
	else:
		print("TRADER %d hand %d" % [int(g.lt), run.traders.list[int(g.lt)].hand.size()])
		var lt := int(g.lt)
		var th: Dictionary = run.traders.list[lt]
		while (th.hand as Array).size() < 6: # (a fuller hand, so some survive burning)
			th.hand.append(th.hand[0])
			th.paid.append(th.paid[0])
		var before: int = run.card_total()
		var fire_t := 0.0
		var plead := false
		var called := false
		var shots := 0
		var engaged := false
		var last_t := Vector3.INF
		for t in 60 * 25:
			var target := Vector3.INF
			if pir.victims.is_empty() and not engaged and n != null and n.visible:
				target = n.global_position
			if not pir.victims.is_empty():
				engaged = true
				var v: Dictionary = pir.victims[0]
				if is_instance_valid(v.node):
					target = (v.node as Node3D).position
					if float(v.call_t) <= 0.0 and bool(v.seen):
						called = true
					plead = plead or bool(v.pleaded)
					# keep up with it
					var off: Vector3 = main.ship.position - target
					off.y = 0.0
					if v.node is Pirate: # (from its side, ahead of its towed cards, so the shots meet the ship)
						var vf: Vector3 = (v.node as Pirate).forward()
						off = (Vector3(-vf.z, 0.0, vf.x) + vf * 0.6).normalized() * 60.0
						main.ship.position = main.ship.position.lerp(target + off, 0.2)
					elif off.length() > 70.0:
						main.ship.position = target + off.normalized() * 70.0
			elif engaged:
				break
			if target == Vector3.INF:
				await process_frame
				continue
			var vel: Vector3 = (target - last_t) * 60.0 if last_t != Vector3.INF else Vector3.ZERO
			last_t = target
			var lead: Vector3 = target + vel * main.ship.position.distance_to(target) / 150.0
			_face(main, lead)
			main.ship.speed = 0.0
			if not engaged and main.ship.position.distance_to(target) > 50.0: # (close in before the first shot)
				main.ship.position = target + (main.ship.position - target).normalized() * 50.0
			fire_t -= 1.0 / 60.0
			if fire_t <= 0.0:
				fire_t = 0.25
				main._fire_player()
				shots += 1
			if shots == 6:
				await _shot("trader_shield")
			if shots > 0:
				_frame("rob")
			await process_frame
		print("SHOTS %d, plea %s, call %s, books %s" % [shots, plead, called, run.books.keys()])
		for i in 20:
			_frame("rob")
			await process_frame
		var loose: Dictionary = main.lanes.tow.loose
		var wrecked := 0
		for id in run.books:
			if String(run.books[id].kind) == "wreck":
				wrecked += (run.books[id].cards as Array).size()
		if loose.is_empty() and wrecked > 0:
			_fail("a wreck with cards but none drifting")
		elif loose.is_empty():
			print("WRECK empty (its cards were all shot off first)")
		else:
			await _shot("wreck")
			# fly through them
			var hand0: int = run.hand.size()
			for id in loose.keys():
				for k in 160:
					var pts: Array = loose.get(id, {}).get("pts", [])
					if pts.is_empty():
						break
					var to := Vector3(pts[0].x, 0.0, pts[0].z)
					main.ship.position = main.ship.position.move_toward(to, 3.0) # (flown through, not jumped)
					_frame("rob")
					await process_frame
			print("SCOOP hand %d -> %d (space %d)" % [hand0, run.hand.size(), run.space()])
			if run.hand.size() <= hand0 and run.space() > 0:
				_fail("nothing scooped")
		print("TRADER after: list hand %d, kills %d" % [run.traders.list[lt].hand.size(), int(run.get("kills") if run.get("kills") != null else 0)])
	# 2. your shield: a hit takes shield only; a break gives GRACE; the next hit downs you
	print("HOSTILE after the trader: %d (patrols answering its call)" % main.pirates.size())
	print("BOUNTY %.1f (hunters while 1+): cleared for the shield test" % run.bounty)
	run.bounty = 0.0
	for p in main.pirates:
		p.queue_free()
	main.pirates.clear()
	for b in main.bullets:
		(b.node as Node).queue_free()
	main.bullets.clear()
	for i in 30:
		await process_frame
	run.shield = run.shield_max()
	main.damage_player(run.shield_max() * 0.5, "pirate")
	print("SHIELD half hit: %.1f/%.1f" % [run.shield, run.shield_max()])
	main.damage_player(run.shield_max(), "pirate")
	var down_hand: int = run.hand.size()
	main.damage_player(5.0, "pirate") # (inside the grace: nothing)
	if main.state != Main.S.FLY:
		_fail("a hit inside the grace downed you")
	await _shot("shield_down")
	# 3. a band of three pirates (day 0 numbers, as Traffic makes them) on a still ship: full to down, and to downed
	if main.state == Main.S.FLY:
		while run.hand.size() < 5:
			run.hand.append(run.hand[0] if not run.hand.is_empty() else 0)
			run.hand_from.append([-1, 0, 0])
		for i in 260:
			await process_frame # (past the grace and the wait; the shield refills)
		print("REFILL %.1f/%.1f after 4.3 s" % [run.shield, run.shield_max()])
		run.shield = run.shield_max()
		pir._answers.clear() # (the trader's patrols, due later, are not this test)
		for pr0 in main.pirates.duplicate():
			main.pirates.erase(pr0)
			pr0.queue_free()
		var band: Array = []
		for j in 3:
			var pr := Pirate.new()
			pr.setup(Models.fleet(Data.PIRATE_MODEL))
			pr.position = main.ship.position + main.ship.forward() * 120.0 + Vector3.RIGHT * j * 16.0
			pr.hp = 25.0 + run.day * 0.35
			pr.damage = 5.0 + run.day / 25.0
			main.add_child(pr)
			main.pirates.append(pr)
			band.append(pr)
		var first := -1.0
		var broke := -1.0
		var t := 0.0
		var books0: int = run.books.size()
		while t < 40.0 and main.state == Main.S.FLY:
			for pr1 in main.pirates.duplicate():
				if not band.has(pr1):
					print("EXTRA hostile ship joined, removed")
					main.pirates.erase(pr1)
					pr1.queue_free()
			main.ship.speed = 0.0
			if broke >= 0.0:
				_frame("down")
			await process_frame
			t += 1.0 / 60.0
			if first < 0.0 and run.shield < run.shield_max():
				first = t
			if broke < 0.0 and run.shield <= 0.0:
				broke = t
			if is_equal_approx(t, 1.0):
				pass
		if clip: # (being robbed, to the box)
			for i in 200:
				_frame("down")
				await process_frame
		await _shot("downed")
		print("BAND first hit %.2f s, shield gone %.2f s (%.2f s under fire), downed %.2f s; state %d, hand %d, books %d -> %d" % [first, broke, broke - first, t, main.state, run.hand.size(), books0, run.books.size()])
		if broke - first < 6.0:
			_fail("a band took the shield in under 6 s")
		if main.state == Main.S.FLY:
			_fail("never downed")
	print("PIRACY_CHECK fails %d" % fails)
	quit()
