extends SceneTree
## Stills of the port over its planet (PortView: the world behind the see-through glass), docked properly at each
## planet named, after the view has eased in. --tab=0 the market (default), 2 the ships page. --list prints the
## market worlds with their kind and look brightness (to pick the brightest).
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x844 -s res://tools/port_view_shots.gd -- --out=<dir> --at=Zahra,Kesh [--tab=2] [--land]
## --land: drop from orbit to the city first (the landing's end eases into the view); --time: frame times docked
## against in flight. --ease (with --land): the camera's move each frame through the landing, the ease in, and
## after undocking the lift-off and ease out; prints the largest steps and any cut (a step far over its neighbours').

var out := "user://port_view_shots"
var names: Array = []
var tab := 0
var land := false
var timing := false
var ease := false
var skip := false # (--skip: with --land, a tap part way down)
var film := 0 # (--film=N: with --ease, every Nth frame of the landing and the lift-off saved into <out>/<label>/; run with --fixed-fps 30)
var bare := false # (--bare: a second still with the port see-through to nothing, to check the horizon)
var main: Main


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--at="):
			names = Array(a.substr(5).split(","))
		elif a.begins_with("--tab="):
			tab = int(a.substr(6))
		elif a == "--land":
			land = true
		elif a == "--bare":
			bare = true
		elif a == "--ease":
			ease = true
			land = true
		elif a.begins_with("--film="):
			film = int(a.substr(7))
		elif a == "--skip":
			skip = true
		elif a == "--time":
			timing = true
		elif a == "--list":
			for p in Data.markets():
				var look: Dictionary = Data.PLANETS[p]["look"]
				var kind := String((look.get("gen", {}) as Dictionary).get("type", look.get("kind", "")))
				var col: Color = look.get("dot", look.get("chart", Color.GRAY))
				print("WORLD %s kind=%s skin=%s lum=%.2f r=%.0f" % [Data.planet_name(p), kind, Skins.for_planet(p), col.get_luminance(), Data.planet_radius(p)])
			quit()
			return
	DirAccess.make_dir_recursive_absolute(out)
	if timing:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var s := DisplayServer.window_get_size()
	var path := "%s/%dx%d_%s.png" % [out, s.x, s.y, name]
	img.save_png(path)
	print("SHOT ", path)


func _wait(sec: float) -> void:
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < sec * 1000.0:
		await process_frame


## Average frame time over `sec` seconds with vsync off, ms, and the GPU's share: "frame / gpu".
func _ms(sec: float) -> String:
	var vp := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var t := Time.get_ticks_usec()
	var n := 0
	var gpu := 0.0
	while Time.get_ticks_usec() - t < sec * 1e6:
		await process_frame
		n += 1
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
	return "%.2f / gpu %.2f" % [(Time.get_ticks_usec() - t) / 1000.0 / maxi(n, 1), gpu / maxi(n, 1)]


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(30)
	main.start_run()
	main.traffic.enabled = false
	main.run.cargo[2] = 6
	main.run.cargo[Data.SPICE] = 3
	main.run.paid[2] = 180
	await _wait(3.0) # (the title's glide into the first port)
	for nm: String in names:
		var p := -1
		for i in Data.PLANETS.size():
			if Data.planet_name(i) == nm:
				p = i
		if p < 0:
			print("NO WORLD ", nm)
			continue
		if main.state == Main.S.PORT:
			main.undock()
			await _wait(0.3)
		var c := Data.planet_pos(p)
		var r := Data.planet_radius(p)
		if land:
			# over the planet, riding its orbit, then the drop
			main.ship.position = c + Vector3(0, 0, 1).normalized() * (r + 30.0)
			main.near_planet = p
			main.state = Main.S.FLY
			main._into_orbit(p)
			await _wait(2.5)
			main._start_land(p, 1)
			if skip:
				create_timer(main.land_time * 0.45).timeout.connect(main.skip_land) # (as a tap does)
			if ease:
				await _track("land+ease in %s" % nm, main.land_time + 2.2)
			else:
				await _wait(main.land_time + 0.2)
		else:
			main.ship.position = c + Vector3(1, 0, 0.3).normalized() * (r + 30.0)
			main._dock(p, false)
		main.hud.port.show_tab(tab)
		await _wait(0.4)
		if timing:
			print("TIME %s docked-in ms/frame %s" % [nm, await _ms(1.0)])
		await _wait(2.0)
		await _shot("pv_%s%s" % [nm.to_lower(), "_ships" if tab == 2 else ""])
		if bare:
			main.hud.port.modulate.a = 0.0
			await _frames(2)
			await _shot("pv_%s_bare" % nm.to_lower())
			main.hud.port.modulate.a = 1.0
		if ease:
			var drawn: Transform3D = main.cam.global_transform # (undock snaps the chase camera before anything is drawn)
			main.undock()
			if skip:
				create_timer(main.land_time * 0.45).timeout.connect(main.skip_land)
			await _track("lift-off+ease out %s" % nm, 3.0, drawn)
		if timing:
			print("TIME %s docked ms/frame %s" % [nm, await _ms(2.0)])
	if timing:
		main.undock()
		await _wait(3.0)
		print("TIME flight ms/frame %s" % await _ms(2.0))
	print("DONE")
	quit()


## Follows the camera as drawn, frame by frame, for `sec` s: per frame its move (m) and turn (degrees). A cut is a frame whose
## move or turn is over 3x the larger of its two neighbours' and big enough to see.
func _track(label: String, sec: float, from: Variant = null) -> void:
	var steps: Array = []
	var last: Transform3D = from if from != null else main.cam.global_transform
	var t := Time.get_ticks_msec()
	var dir := "%s/%s" % [out, label.replace(" ", "_").replace("+", "_")]
	if film > 0:
		DirAccess.make_dir_recursive_absolute(dir)
	while (Time.get_ticks_msec() - t < sec * 1000.0) if film <= 0 else (steps.size() < int(sec * 30.0)): # (filming: by frames, at --fixed-fps 30)
		await RenderingServer.frame_post_draw # (the camera as drawn)
		if film > 0 and steps.size() % film == 0:
			root.get_texture().get_image().save_png("%s/f%03d.png" % [dir, steps.size()])
		if film > 0:
			_size_line(steps.size())
		var now: Transform3D = main.cam.global_transform
		var turn := rad_to_deg(last.basis.get_rotation_quaternion().angle_to(now.basis.get_rotation_quaternion()))
		steps.append([now.origin.distance_to(last.origin), turn, main.state])
		last = now
	var cuts := 0
	var mm := 0.0
	var mt := 0.0
	for i in steps.size():
		mm = maxf(mm, steps[i][0])
		mt = maxf(mt, steps[i][1])
		var a: Array = steps[maxi(i - 1, 0)]
		var b: Array = steps[mini(i + 1, steps.size() - 1)]
		var big_m: bool = steps[i][0] > 0.3 and steps[i][0] > 3.0 * maxf(a[0], b[0])
		var big_t: bool = steps[i][1] > 0.6 and steps[i][1] > 3.0 * maxf(a[1], b[1])
		if big_m or big_t:
			cuts += 1
			print("CUT %s frame %d move %.2f turn %.2f (neighbours %.2f/%.2f, %.2f/%.2f) state %d" % [label, i, steps[i][0], steps[i][1], a[0], b[0], a[1], b[1], steps[i][2]])
	var line := ""
	for i in range(0, steps.size(), 4):
		line += "%.1f/%.1f " % [steps[i][0], steps[i][1]]
	print("EASE %s frames %d max move %.2f max turn %.2f cuts %d" % [label, steps.size(), mm, mt, cuts])
	print("STEPS ", line)


## The ship as drawn this frame: its longest side in pixels, where it is on screen (shares of the width and height), its height
## over the ground (m) and whether it is drawn at all.
func _size_line(n: int) -> void:
	var sh := main.ship
	var h := main.ship_half() * main.ship_draw_k
	var vp := main.get_viewport().get_visible_rect().size
	var win := Vector2(DisplayServer.window_get_size())
	var d := maxf((sh.global_position - main.cam.global_position).dot(-main.cam.global_basis.z), 0.01)
	var across := 2.0 * d * tan(deg_to_rad(main.cam.fov) * 0.5) # (portrait: the fov is across)
	var p := main.cam.unproject_position(sh.global_position) / vp
	var i := main._land if main._land >= 0 else main.docked_at
	var alt := sh.position.distance_to(Data.planet_pos(i)) - Data.planet_radius(i) if i >= 0 else -1.0
	print("SHIP %d px %.1f at %.2f,%.2f alt %.2f camd %.1f land %.2f shown %s%s" % [n, 2.0 * maxf(h.x, maxf(h.y, h.z)) / across * win.x, p.x, p.y, alt, d, main._land_t if main._land >= 0 else -1.0, sh.visible and sh.model.visible, " MISSED" if main._land >= 0 and (main.hud.port.get_node("PortView") as PortView).land_missed else ""])
