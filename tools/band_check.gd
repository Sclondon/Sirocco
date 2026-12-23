extends SceneTree
## A day-one pirate band attacking in turns (Fight.mark_for) on a ship that does nothing, in open space, with
## nothing else about: how long until the shield breaks, for bands of two and three from several sides. Fails if any
## run never breaks it within 40 s. Prints BAND lines and BAND_CHECK fails N.
## "$G" --path . --audio-driver Dummy --fixed-fps 60 --position 400,1500 --resolution 390x844 -s res://tools/band_check.gd

var fails := 0


func _initialize() -> void:
	_run()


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
	# open space: far from every planet and sun, the core and the tubes
	var spot := Vector3.INF
	for k in 400:
		var a := k * 2.399
		var p := Vector3(cos(a), 0.0, sin(a)) * (2500.0 + k * 9.0)
		if pir._body_near(p) == Vector3.INF and main.traffic._clear(p, 900.0):
			var ok := true
			for g in main.gates.gates:
				if (g.pos as Vector3).distance_to(p) < 1500.0:
					ok = false
			if ok:
				spot = p
				break
	print("BAND spot %s" % str(spot))
	var times: Array = []
	for n in [2, 3]:
		for side in 4:
			main.ship.position = spot + Vector3(side * 37.0, 0.0, n * 53.0)
			main.ship.heading = side * PI * 0.5
			main.ship.rotation.y = main.ship.heading
			main.ship.speed = 0.0
			for pr0 in main.pirates.duplicate():
				main.pirates.erase(pr0)
				pr0.queue_free()
			pir._answers.clear()
			pir.fight.reset()
			for i in 20:
				await process_frame
			run.shield = run.shield_max()
			for w in 600: # (a box between fights is allowed: an envoy; turned down, then on)
				if main.state == Main.S.FLY:
					break
				if main.talk != null and main.talk.is_open() and w % 30 == 0:
					print("BAND a box between fights, turned down")
					main.talk.choose(1, true)
				await process_frame
			run.shield = run.shield_max()
			var band: Array = []
			for j in n:
				var pr := Pirate.new()
				pr.setup(Models.fleet(Data.PIRATE_MODEL))
				pr.position = main.ship.position + main.ship.forward() * 300.0 + main.ship.right() * (j - 1) * 30.0
				pr.hp = 25.0 + run.day * 0.35
				pr.damage = 5.0 + run.day / 25.0
				main.add_child(pr)
				main.pirates.append(pr)
				band.append(pr)
			var t := 0.0
			var first := -1.0
			var broke := -1.0
			var boxes := 0
			var last_hit := -1.0
			var gap := 0.0
			var was: float = run.shield
			while t < 40.0:
				main.ship.speed = 0.0
				for pr1 in main.pirates.duplicate():
					if not band.has(pr1):
						main.pirates.erase(pr1)
						pr1.queue_free()
				if main.state != Main.S.FLY:
					boxes += 1
				await process_frame
				t += 1.0 / 60.0
				if run.shield < was - 0.01:
					if last_hit >= 0.0:
						gap = maxf(gap, t - last_hit)
					last_hit = t
				was = run.shield
				if first < 0.0 and run.shield < run.shield_max():
					first = t
				if run.shield <= 0.0:
					broke = t
					break
			# no ending: the shield back, the band gone, before the next
			run.shield = run.shield_max()
			for pr2 in band:
				if is_instance_valid(pr2):
					main.pirates.erase(pr2)
					pr2.queue_free()
			print("BAND n=%d side=%d first hit %.1f s, broke %.1f s (%.1f under fire), longest lull %.1f s, boxes %d" % [n, side, first, broke, broke - first, gap, boxes])
			if broke < 0.0:
				fails += 1
				print("FAIL band of %d never broke the shield" % n)
			else:
				times.append(broke - first)
			if boxes > 0:
				fails += 1
				print("FAIL a box opened during the fight")
	print("BAND under fire: %s" % str(times))
	print("BAND_CHECK fails %d" % fails)
	quit()
