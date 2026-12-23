extends SceneTree
## A robbery played by fake thumbs only (the coordinator's rule, 2026-12-23: clips of play are made by fake touches
## on the stick, the fire button and flicks, starting in open space, never setting the ship's place or heading, at
## true speed). The ship starts once behind a lane trader in open space; then a thumb on the stick steers at what is
## marked, a tap marks the trader, a thumb on fire shoots while it is roughly ahead, it stops firing at the plea for
## a moment, fires again to the kill and flies through the cards. Frames every 0.5 s (`half/`) and every 2nd frame
## (`all/`, for a film). Prints ROB lines.
## "$G" --path . --audio-driver Dummy --fixed-fps 60 --position 400,1500 --resolution 390x844 -s res://tools/rob_clip.gd -- --out=<dir> [--secs=12] [--downed]

var out := "user://rob_clip"
var secs := 12.0
var downed := false # --downed: being robbed instead (a pirate band, your shield down)
var main
var _f := 0
var _stick_at := Vector2.ZERO
var _stick_on := false
var _fire_on := false


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--secs="):
			secs = float(a.substr(7))
		elif a == "--downed":
			downed = true
	DirAccess.make_dir_recursive_absolute(out + "/half")
	DirAccess.make_dir_recursive_absolute(out + "/all")
	_run()


func _ev(e: InputEvent, at: Vector2) -> void:
	e.position = root.get_final_transform() * at
	Input.parse_input_event(e)


func _touch(i: int, at: Vector2, down: bool) -> void:
	var t := InputEventScreenTouch.new()
	t.index = i
	t.pressed = down
	_ev(t, at)


func _drag(i: int, at: Vector2) -> void:
	var d := InputEventScreenDrag.new()
	d.index = i
	_ev(d, at)


## The stick thumb: steer -1..1, thrust 0..1 (the stick's own sums in Main._fly, turned back into a thumb's place).
func _stick(steer: float, thrust: float) -> void:
	var home: Vector2 = main.hud.console.point("Stick")
	var px: float = main.hud.console.model.px_per_metre()
	var a := clampf(steer, -1.0, 1.0) * PI * 0.25
	var l := 0.12 + 0.88 * clampf(thrust, 0.0, 1.0)
	var v := Vector2(sin(a), cos(a)) * l
	var at := home + Vector2(v.x, -v.y) * Console.STICK_FULL * px
	if not _stick_on:
		_touch(0, home, true)
		_stick_on = true
	_drag(0, at)
	_stick_at = at


func _fire(on: bool) -> void:
	if on == _fire_on:
		return
	_fire_on = on
	_touch(1, main.hud.console.point("Fire"), on)


## Steer the nose toward p (on the plane), full thrust unless near.
func _steer_at(p: Vector3, thrust := 1.0) -> float:
	var to: Vector3 = p - main.ship.position
	to.y = 0.0
	var f: Vector3 = main.ship.forward()
	f.y = 0.0
	var a := f.signed_angle_to(to, Vector3.UP) # (+ is to the left)
	_stick(clampf(-a / 0.5, -1.0, 1.0), thrust)
	return absf(a)


func _frame() -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if _f % 2 == 0:
		img.save_png("%s/all/f%04d.png" % [out, _f / 2])
	if _f % 30 == 0:
		img.save_png("%s/half/t%05.1f.png" % [out, _f / 60.0])
	_f += 1


func _run() -> void:
	main = load("res://main.tscn").instantiate()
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
	for i in 10:
		await process_frame
	# the start: behind a lane trader in open space (the one time place and heading are set)
	var g: Dictionary = {}
	for tries in 30:
		for k in main.lanes.groups:
			if not k.has("lt") or k.get("away", false) or (run.traders.list[int(k.lt)].hand as Array).size() < 1:
				continue
			var p: Vector3 = k["p"]
			if float(run.traders.list[int(k.lt)].eta) - run.day < 1.0: # (mid-leg: not about to land)
				continue
			if p.length() < 1800.0: # (clear of the core's bulge and the black hole)
				continue
			if pir._body_near(p) != Vector3.INF or pir._body_near(p + (k.get("fwd", Vector3.FORWARD) as Vector3) * 400.0) != Vector3.INF:
				continue
			g = k
			break
		if not g.is_empty():
			break
		run.advance(0.5)
		run.traders.tick()
		for i in 3:
			await process_frame
	if g.is_empty():
		var nl := 0
		var no := 0
		for k in main.lanes.groups:
			if k.has("lt"):
				nl += 1
				if pir._body_near(k["p"]) == Vector3.INF:
					no += 1
					print("ROB open ", k.get("away", false), " ", (run.traders.list[int(k.lt)].hand as Array).size())
		print("ROB no trader in open space (%d lane traders, %d in open space)" % [nl, no])
		quit()
		return
	var lt := int(g.lt)
	var th: Dictionary = run.traders.list[lt]
	while (th.hand as Array).size() < 5:
		th.hand.append(run.hand[(th.hand as Array).size() % (run.hand as Array).size()])
		th.paid.append(10)
	var n: Node3D = null
	for i in 80:
		var m: Node3D = g["members"][0]["node"]
		var fw: Vector3 = g.get("fwd", Vector3.FORWARD)
		if m == null:
			main.ship.position = (g["p"] as Vector3) - fw * 150.0
		if m != null:
			fw = -m.global_basis.z
			fw.y = 0.0
			fw = fw.normalized()
			main.ship.position = m.global_position - fw * 120.0 + Vector3(-fw.z, 0.0, fw.x) * 20.0
			main.ship.heading = atan2(-fw.x, -fw.z)
			main.ship.rotation.y = main.ship.heading
			main.ship.speed = main.run.max_speed() * 0.8
			if m.visible and i > 20:
				n = m
				break
		await process_frame
	if n == null:
		print("ROB trader not drawn")
		quit()
		return
	for i in 40: # (the thumb already on the stick, following it, before the film starts)
		_steer_at(n.global_position, 0.9)
		await process_frame
	print("ROB start trader %d hand %d" % [lt, (th.hand as Array).size()])
	# play
	var frames := int(secs * 60.0)
	var phase := "close"
	var plea_t := -1.0
	var tapped := false
	var killed_at := -1
	var engaged := false
	var wreck_at := Vector3.INF
	var hand0: int = (run.hand as Array).size()
	for f in frames:
		var t := f / 60.0
		var v: Dictionary = pir.victims[0] if not pir.victims.is_empty() else {}
		var tgt: Vector3 = Vector3.INF
		if not v.is_empty() and is_instance_valid(v.node):
			tgt = (v.node as Node3D).position
		elif n != null and n.visible:
			tgt = n.global_position
		# a tap on the trader at 0.5 s marks it
		if not tapped and t > 0.5 and tgt != Vector3.INF and not main.cam.is_position_behind(tgt):
			tapped = true
			var sp: Vector2 = main.cam.unproject_position(tgt)
			_touch(2, sp, true)
			await process_frame
			_touch(2, sp, false)
			print("ROB t=%.1f tap -> target %s" % [t, str(pir.fight.target != null)])
		if not v.is_empty():
			engaged = true
		if wreck_at == Vector3.INF and engaged and pir.victims.is_empty():
			for id in pir._wrecks.keys():
				if String(run.books[id].get("kind", "")) == "wreck":
					wreck_at = pir._wrecks[id].at
					print("ROB t=%.1f killed, %d cards loose" % [t, run.book_cards(int(id)).size()])
			killed_at = f
		if f % 30 == 0:
			var tg: Node3D = pir.fight.target
			var px := -1.0
			if tg != null and is_instance_valid(tg) and not main.cam.is_position_behind(tg.global_position):
				var l: float = pir.fight.length_of(tg) * tg.scale.x
				px = main.cam.unproject_position(tg.global_position).distance_to(main.cam.unproject_position(tg.global_position + main.cam.global_basis.x * l))
			if tg != null and is_instance_valid(tg):
				print("ROB   target %s visible %s victims %d lane-node %s n.visible %s state %d" % [tg.get_class(), str(tg.visible), pir.victims.size(), str(tg == n), str(n.visible if is_instance_valid(n) else false), main.state])
			print("ROB t=%.1f target %s px %.0f dist %.0f shield %s hand %d" % [t, str(tg != null), px, tgt.distance_to(main.ship.position) if tgt != Vector3.INF else -1.0, str(v.get("shield", -1)), (run.hand as Array).size()])
		if wreck_at != Vector3.INF:
			phase = "scoop"
			_fire(false)
			if pir._wrecks.is_empty() or run.space() <= 0:
				_stick(0.0, 0.7) # (all taken: fly on)
			else:
				_steer_at(wreck_at, 0.8)
		elif tgt != Vector3.INF:
			var d: float = main.ship.position.distance_to(tgt)
			var off: float = _steer_at(tgt, 1.0 if d > 110.0 else (0.5 if d > 80.0 else 0.15))
			if not v.is_empty() and bool(v.pleaded) and plea_t < 0.0:
				plea_t = t
				print("ROB t=%.1f plea" % t)
			var hold := plea_t >= 0.0 and t - plea_t < 1.8 # (a moment to see it plead and slow)
			_fire(t > 1.6 and off < 0.6 and d < 260.0 and not hold)
		await _frame()
	_fire(false)
	print("ROB end: hand %d -> %d, victims %d, wrecks %d, killed at %.1f" % [hand0, (run.hand as Array).size(), pir.victims.size(), pir._wrecks.size(), killed_at / 60.0])
	quit()
