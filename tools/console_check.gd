extends SceneTree
## The flight console (v4 desk, scripts/ui/console.gd) in the game: stills and a fake-touch run at the window's size.
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x844 -s res://tools/console_check.gd -- --out=<dir> [--clip]
## Stills: flight, steering, folding, a carrier (launch key fitted), a hail, orbit. Prints TOUCH lines (each control
## pressed by a fake finger at its drawn place and what it did), DRAWS (frames the desk drew while nothing moved) and
## MEM (the console's GPU memory at this screen and at a 3x phone's). --clip saves frames of steering and folding.

var out := "user://console_check"
var main
var c: Console
var clip := false
var stolen_mark := false # --stolen: stills of the thieves' mark on the scanner
var timing := false # --time: the fuel bubble's frame cost (shown against hidden)
var fails := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		if a == "--clip":
			clip = true
		if a == "--time":
			timing = true
		if a == "--stolen":
			stolen_mark = true
	DirAccess.make_dir_recursive_absolute(out)
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var s := DisplayServer.window_get_size()
	img.save_png("%s/%dx%d_%s.png" % [out, s.x, s.y, name])


func _touch(i: int, at: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i
	e.position = at * root.get_final_transform().get_scale()
	e.pressed = down
	Input.parse_input_event(e)


func _drag(i: int, at: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = i
	e.position = at * root.get_final_transform().get_scale()
	Input.parse_input_event(e)


func _tap(i: int, at: Vector2) -> void:
	_touch(i, at, true)
	await _frames(3)
	_touch(i, at, false)
	await _frames(3)


func _check(what: String, ok: bool, note := "") -> void:
	print("TOUCH %-14s %s %s" % [what, "ok" if ok else "FAIL", note])
	if not ok:
		fails += 1


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(20)
	main.start_run()
	main.traffic.enabled = false
	await _frames(5)
	main.undock()
	await _frames(150)
	c = main.hud.console
	await _shot("flight")
	if stolen_mark:
		# the thieves' mark on the scanner: one band ahead in range, then one far off (on the rim)
		var pz: Piracy = main.lanes.piracy
		var back: Vector3 = main.ship.position
		main.ship.position = (Data.system_pos(0) + Data.system_pos(1)) * 0.5  # (open space: the scanner shows)
		await _frames(30)
		pz.process_mode = Node.PROCESS_MODE_DISABLED  # (a made-up book: Piracy would close it at once)
		var s0: Vector3 = main.ship.position
		for far in [false, true]:
			var to: Vector3 = s0 + main.ship.forward() * (260.0 if not far else 5000.0) + main.ship.right() * 120.0
			pz.stolen = {"book": -1, "from": to, "to": to + Vector3(1, 0, 0), "port": 0, "day": main.run.day, "until": main.run.day + 4, "ship": null}
			await _frames(20)
			await _shot("stolen_far" if far else "stolen_near")
		pz.stolen = {}
		pz.process_mode = Node.PROCESS_MODE_INHERIT
		main.ship.position = back
		await _frames(30)
	# frames drawn while nothing moves (a frame is asked for by UPDATE_ONCE)
	var d0 := c.model.draws
	await _frames(60)
	var drawn := c.model.draws - d0
	print("DRAWS %d of 60 frames at rest" % drawn)
	# the glass as the dock key and the plate (leave) standing over it: both up in orbit after undocking
	_check("dock glass", c.dock_on == (main.near_planet >= 0), "near %d" % main.near_planet)
	_check("plate up", c.plate_on == main.can_leave() and c.plate_on, "can leave %s" % main.can_leave())
	var pr: Rect2 = c.plate_rect()
	var gtop := INF
	for i in 48:
		var a := TAU * i / 48.0
		gtop = minf(gtop, (c.strip().position + c._glass["c"] + (c._glass["u"] * cos(a) + c._glass["v"] * sin(a)) * 1.5).y)
	var sc: float = root.get_final_transform().get_scale().x
	print("PLATE %.0fx%.0f px, its foot %.0f, the glass's touch from %.0f (cut at %.0f), the ship at %.0f%% down" % [
		pr.size.x * sc, pr.size.y * sc, pr.end.y * sc, gtop * sc, (pr.end.y + Console.PLATE_GAP) * sc,
		100.0 * main.cam.unproject_position(main.ship.global_position).y / c.size.y])
	_check("plate size", pr.size.x * sc >= 52.0 and pr.size.y * sc >= 52.0)
	# the plate stands left of the radar: clear of the glass's glow (1.15 of its radius), the ship and the stick
	var rim := INF
	for i in 96:
		var a := TAU * i / 96.0
		var q: Vector2 = c.strip().position + c._glass["c"] + (c._glass["u"] * cos(a) + c._glass["v"] * sin(a)) * 1.15
		rim = minf(rim, 0.0 if pr.has_point(q) else (q - q.clamp(pr.position, pr.end)).length())
	var ship_at: Vector2 = main.cam.unproject_position(main.ship.global_position)
	var stick_at := c.point("Stick")
	print("PLATE x %.0f..%.0f px of %.0f, %.0f px from the glass's glow, %.0f px above the stick, ship at %.0f,%.0f" % [
		pr.position.x * sc, pr.end.x * sc, c.size.x * sc, rim * sc, (stick_at.y - pr.end.y) * sc, ship_at.x * sc, ship_at.y * sc])
	_check("plate clear of glass", rim * sc >= 4.0, "%.1f px" % (rim * sc))
	_check("plate clear of ship", not pr.grow(10.0).has_point(ship_at))
	_check("plate clear of stick", not pr.has_point(stick_at))
	# the fuel bubble: its touch at least 48 px across, clear of the lever's band
	var bb: FuelBubble = c.bubble
	var grip: Vector2 = c.point("FoldGrip") if c.model.has_part("FoldGrip") else c.point("FoldLever")
	print("BUBBLE r %.0f px, touch %.0f px across, centre %.0f above the strip, %.0f px from the lever's grip" % [
		bb.radius * sc, bb.reach() * 2.0 * sc, (c.strip().position.y - bb.centre.y) * sc, bb.centre.distance_to(grip) * sc])
	_check("bubble touch", bb.reach() * 2.0 * sc >= 48.0)
	_check("bubble clear of lever", bb.centre.distance_to(grip) > bb.reach() + Console.R_LEVER * c.model.px_per_metre() * 0.5,
		"%.0f" % bb.centre.distance_to(grip))
	await _tap(3, bb.centre)
	_check("bubble pick", bb.picking or main.run.burnable().is_empty())
	await _tap(3, bb.centre)
	_check("bubble pick closes", not bb.picking)
	await _shot("dock_plate")
	# a tap in the gap between them does nothing; the plate leaves (and folds away); the glass turns back
	await _tap(2, Vector2(pr.get_center().x, pr.end.y + Console.PLATE_GAP * 0.5))
	_check("gap", main.state == Main.S.FLY and main._leaving < 0)
	# the plate is round: a tap in its box's corner, off the disc, does not leave
	await _tap(2, pr.position + pr.size * 0.06)
	_check("plate corner", main._leaving < 0 and c.plate_on, "%s" % (pr.position + pr.size * 0.06))
	_touch(2, pr.get_center(), true)
	await _frames(2)
	_touch(2, pr.get_center(), false)
	if clip:
		await _rec("plate_fold", 60)
	await _frames(300)
	_check("plate leaves", main._leaving >= 0 or not main.ship.sphere, "sphere %s" % main.ship.sphere)
	_check("both down", not c.dock_on and not c.plate_on, "dock %s plate %s" % [c.dock_on, c.plate_on])
	var px := c.model.px_per_metre()
	# the stick: push up and right
	var home := c.point("Stick")
	_touch(0, home, true)
	await _frames(2)
	_drag(0, home + Vector2(0.3, -0.5) * px)
	await _frames(30)
	_check("stick", c.stick.value.y > 0.5 and c.stick.value.x > 0.2, str(c.stick.value))
	await _shot("steer")
	if clip:
		await _clip("steer", 0, home, px)
	_touch(0, home, false)
	await _frames(2)
	_check("stick let go", c.stick.value == Vector2.ZERO)
	# the far left of the helm takes the stick too
	_touch(0, Vector2(8, c.strip().get_center().y), true)
	await _frames(2)
	_check("helm edge", c._stick_touch == 0)
	_touch(0, Vector2(8, c.strip().get_center().y), false)
	await _frames(2)
	# fire, and the far right of the rack
	for at in [c.point("Fire"), Vector2(c.size.x - 8, c.strip().end.y - 10)]:
		_touch(1, at, true)
		await _frames(3)
		_check("fire", c.fire.held, str(at))
		_touch(1, at, false)
		await _frames(2)
	_check("fire let go", not c.fire.held)
	if c.model.split: # held sideways: the open view between the pieces takes nothing
		var open := Vector2(c.housing("Rack").position.x - 40, c.strip().get_center().y)
		_touch(1, open, true)
		await _frames(3)
		_check("open view", not c.fire.held and c._stick_touch == -1, str(open))
		_touch(1, open, false)
		await _frames(2)
	# the glass takes a tap and leaves the stick alone
	_touch(2, c.point("Screen"), true)
	await _frames(2)
	_check("glass", c._screen_touches.has(2) or c._stick_touch == -1, str(c.on_glass(c.point("Screen"))))
	_touch(2, c.point("Screen"), false)
	await _frames(2)
	# the fold lever: a tap on its grip throws it
	var avail: bool = main.fold.available()
	await _tap(3, c.point("FoldGrip"))
	await _frames(40)
	_check("lever tap", c._engaged() == avail, "available %s engaged %s" % [avail, c._engaged()])
	if c._engaged():
		await _frames(60)
		await _shot("fold")
		if clip:
			await _clip("fold", 0, home, px)
		_calm() # (an envoy met while folding holds the game: the lever can't drop)
		await _frames(5)
		await _tap(3, c.point("FoldGrip"))
		await _frames(30)
		_check("lever off", not c._engaged())
	# the chart key opens the chart
	await _tap(4, c.point("Chart"))
	await _frames(20)
	_check("chart key", main.state == Main.S.MAP)
	if main.state == Main.S.MAP:
		main.close_map()
		await _frames(80)
	# the ship key (right desk, left of the lamps) opens the ship viewer
	await _tap(4, c.point("Ship"))
	await _frames(20)
	var vw: ShipViewer = main.hud.viewer
	_check("ship key", vw != null and vw.visible, str(c.point("Ship")))
	if vw != null and vw.visible:
		vw.close()
		await _frames(40)
	await _tap(4, c.point("Chart"))
	await _frames(20)
	if main.state == Main.S.MAP:
		main.close_map()
		await _frames(80)
	# the overlay key (under the radar, since 2026-12-23): each tap steps off, routes, territory, both; its carved
	# symbol's routes and border light by the mode
	var m0 := FlightOverlay.mode
	var lit_ok := true
	for k in 4:
		await _tap(5, c.point("View"))
		await _frames(10)
		var m := FlightOverlay.mode
		var want := [m == FlightOverlay.ROUTES or m == FlightOverlay.BOTH, m == FlightOverlay.TERRITORY or m == FlightOverlay.BOTH]
		var got := [c._overlay_glow()["ViewGlow"] == Console.OVERLAY_ON, c._overlay_glow()["ViewBorderGlow"] == Console.OVERLAY_ON]
		lit_ok = lit_ok and want == got
		if k == 0:
			_check("overlay key", m != m0, "mode %d -> %d" % [m0, m])
	_check("overlay key cycles", FlightOverlay.mode == m0, "back to %d" % FlightOverlay.mode)
	_check("overlay key lights", lit_ok)
	paused = false
	await _frames(20)
	# no launch key on the Drifter; a carrier with a bay has one
	_check("no launch", not c.fitted("launch"))
	var bay := -1
	for h in Data.HULLS.size():
		if Data.hull_bay(h) > 0:
			bay = h
			break
	if bay >= 0:
		main.run.kind = bay
		main.refit_ship()
		await _frames(30)
		_check("launch fitted", c.fitted("launch"))
		# (the key itself must take the tap: its press lights, and fire is not held)
		_touch(6, c.point("Launch"), true)
		await _frames(2)
		var took: bool = c._press["Launch"] > 0.5 and not c.fire.held
		_touch(6, c.point("Launch"), false)
		await _frames(30)
		_check("launch key", took and (main.wing.out.size() > 0 or not c._can_launch()),
			"pressed %s usable %s out %d" % [took, c._can_launch(), main.wing.out.size()])
		await _shot("carrier")
	# a hail on the glass
	c.screen.hail("trader", Color(1.0, 0.75, 0.35), [["coin", "120"], ["fuel", "4"]],
		[{"icon": "check", "do": func() -> void: pass}, {"icon": "cross", "do": func() -> void: pass}])
	await _frames(6)
	await _shot("hail")
	var plate: Rect2 = c.screen._plates[1][0]
	var g := plate.get_center() / 256.0 - Vector2.ONE
	var at: Vector2 = c.strip().position + c._glass["c"] + c._glass["u"] * g.x + c._glass["v"] * g.y
	await _tap(7, at)
	_check("hail reply", not c.screen.hailing)
	# flying in to a world: the glass turns into the dock key (a tap in its first moment docks nothing), the plate
	# rises as the orbit catches the ship, and a tap on the glass docks
	_calm()
	await _frames(10)
	if main.fold.busy(): # (a fold left running by an earlier step would carry the ship off)
		main.fold.toggle()
		await _frames(30)
	var ps: Array = Data.markets()
	var p: int = ps[0] if ps.size() > 0 else 0
	var pc: Vector3 = Data.planet_pos(p)
	var dir: Vector3 = main.ship.position - pc
	dir.y = 0.0
	dir = dir.normalized() if dir.length() > 1.0 else Vector3.RIGHT
	main.ship.position = pc + dir * (Data.planet_radius(p) + main.orbit_reach + 60.0)
	main.ship.heading = atan2(dir.x, dir.z)
	main.ship.speed = 0.0
	c.stick.value = Vector2(0, 1)
	var n := 0
	while not c.dock_on and n < 600:
		n += 1
		_calm()
		if clip and n > 0:
			await _rec("dock_in", 1, n)
		else:
			await process_frame
	_touch(8, c.point("Screen"), true)
	await _frames(2)
	_touch(8, c.point("Screen"), false)
	await _frames(2)
	_check("dock grace", main.state == Main.S.FLY and c.dock_on, "after %d frames" % n)
	c.stick.value = Vector2.ZERO
	if clip:
		for i in 90:
			await _rec("dock_in", 1, n + 4 + i)
	await _frames(200)
	_check("plate in orbit", c.plate_on and c.dock_on)
	await _shot("orbit")
	print("POPS top %.0f strip top %.0f (in orbit: %s)" % [c.top(), c.strip().position.y, main.ship.sphere])
	# memory: the console's own textures and targets
	var s := c.strip()
	print("STRIP %.0fx%.0f canvas, %.1f%% of the height; model target %s, screen %s" % [s.size.x, s.size.y,
		100.0 * s.size.y / c.size.y, c.model.size, c.screen.size])
	var atlas: Texture2D = load(ConsoleModel.ATLAS)
	var atlas_mb := atlas.get_width() * atlas.get_height() * 4 / 1048576.0
	var scr := float(ConsoleScreen.RES * ConsoleScreen.RES) * 4.0 / 1048576.0
	for k in [root.get_final_transform().get_scale().x, 3.0 * 390.0 / 720.0]:
		c.model.lay_out(s.size, k, c.wide())
		var t := Vector2(c.model.size)
		var target := t.x * t.y * 8.0 / 1048576.0 # colour RGBA8 + depth 24/8, no MSAA
		var tp := Vector2(c.model._top.size)
		var top_mb := tp.x * tp.y * 8.0 / 1048576.0 # (the plate's picture above the strip: only while it is out)
		print("MEM at %.2f px a unit: target %dx%d %.2f MB, atlas %.2f MB, screen %.2f MB, plate %dx%d %.2f MB, total %.2f MB" % [
			k, t.x, t.y, target, atlas_mb, scr, tp.x, tp.y, top_mb, target + atlas_mb + scr + top_mb])
	await _tap(8, c.point("Screen"))
	await _frames(20)
	_check("dock tap", main.state != Main.S.FLY or main._land >= 0, "state %d" % main.state)
	if timing:
		await _time_bubble(c)
	print("FAILS %d" % fails)
	quit()


# The bubble's cost: frame and GPU time over 300 frames with it shown, then hidden, then shown (vsync off).
func _time_bubble(c: Console) -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var vp := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	for shown in [true, false, true, false]:
		c.bubble.visible = shown
		await _frames(30)
		var cpu := 0.0
		var gpu := 0.0
		var t0 := Time.get_ticks_usec()
		for i in 300:
			await process_frame
			gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
			cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp)
		print("BUBBLE TIME shown %s: frame %.2f ms, render cpu %.3f ms, gpu %.3f ms" % [shown,
			(Time.get_ticks_usec() - t0) / 300000.0, cpu / 300.0, gpu / 300.0])
	c.bubble.visible = true


# No envoy or other box over what is being checked: an offer pending is dropped, an open box refused.
func _calm() -> void:
	if "offer" in main.run:
		main.run.set("offer", {})
	var tb = main._talk()
	if tb != null and tb.is_open():
		tb.choose(1, true)


# Saves frames to a clip folder: n frames from now (every frame), named from `at`.
func _rec(name: String, n: int, at := -1) -> void:
	var dir := "%s/clip_%s" % [out, name]
	DirAccess.make_dir_recursive_absolute(dir)
	for i in n:
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/f%04d.png" % [dir, (at if at >= 0 else 0) + i])


func _clip(name: String, finger: int, home: Vector2, px: float) -> void:
	var dir := "%s/clip_%s" % [out, name]
	DirAccess.make_dir_recursive_absolute(dir)
	if name == "fold":
		_touch(finger, home, true)
	for i in 120:
		var a := i / 120.0 * TAU
		_drag(finger, home + Vector2(sin(a) * 0.45, -0.4 - 0.15 * cos(a)) * px)
		await process_frame
		if i % 3 == 0:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/f%04d.png" % [dir, i / 3])
	if name == "fold":
		_touch(finger, home, false)
