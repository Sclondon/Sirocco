extends SceneTree
## Stills of HoldView (your ship and its open hold over the port) as the trade page shows it (PortUI's own), for
## hulls named. --hulls=Drifter,Barge,Mantle (default), --hand=N kinds of cargo (default 3), --out=<dir>, --time
## (frame times with and without the scene).
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x844 -s res://tools/hold_shots.gd -- --out=<dir>

var out := "user://hold_shots"
var hulls: Array = ["Drifter", "Barge", "Mantle"]
var hand := 3
var timing := false
var main: Main


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--hulls="):
			hulls = Array(a.substr(8).split(","))
		elif a.begins_with("--hand="):
			hand = int(a.substr(7))
		elif a == "--time":
			timing = true
	DirAccess.make_dir_recursive_absolute(out)
	if timing:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	_run()


func _wait(sec: float) -> void:
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < sec * 1000.0:
		await process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var s := DisplayServer.window_get_size()
	var path := "%s/%dx%d_%s.png" % [out, s.x, s.y, name]
	img.save_png(path)
	print("SHOT ", path)
	var top := img.get_region(Rect2i(0, 0, s.x, int(s.y * 0.4))) # the scene alone, twice the size
	top.resize(top.get_width() * 2, top.get_height() * 2, Image.INTERPOLATE_LANCZOS)
	top.save_png(path.replace(".png", "_top.png"))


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
	for i in 30:
		await process_frame
	main.start_run()
	main.traffic.enabled = false
	await _wait(3.0) # (the title's glide into the first port)
	var port: PortUI = main.hud.port
	for hull: String in hulls:
		for h in Data.HULLS.size():
			if Data.HULLS[h]["name"] == hull and main.run.kind != h:
				main.run.gold += main.run.hull_cost(h) + 100
				main.buy_hull(h)
		var r: RunState = main.run
		for g in Data.GOODS.size():
			r.cargo[g] = 0
		var room := r.capacity()
		for k in hand:
			var g := (k * 5 + 2) % Data.GOODS.size()
			var n := mini(2, room)
			r.cargo[g] += n
			room -= n
		port.refresh()
		await _wait(0.8)
		var hv: HoldView = port._holdv
		if hv == null or not hv.visible:
			print("HOLD %s: the scene is off" % hull)
			continue
		hv.set_readouts(r.gold, r.gold - 240, true, r.capacity() - r.space(), r.capacity() - r.space() + 3, r.capacity(), r.fuel, r.fuel_max())
		await _wait(0.3)
		print("HOLD %s area %s card %s rail %s ship %s (%.0f%% of the width)" % [hull, port._holdv_area, hv.card_rect(),
			hv.rail_rect(), hv._ship, hv._ship.size.x / maxf(port._holdv_area.size.x, 1.0) * 100.0])
		await _shot("hold_%s" % hull.to_lower())
		port.modulate.a = 0.0 # (the ship and hold alone)
		await _wait(0.1)
		await _shot("hold_%s_bare" % hull.to_lower())
		port.modulate.a = 1.0
		hv.set_open(0.4) # (the doors part way)
		await process_frame
		await _shot("hold_%s_doors" % hull.to_lower())
		hv.set_open(1.0)
		if timing:
			print("TIME %s with ms/frame %s" % [hull, await _ms(2.0)])
			hv.visible = false
			hv.overlay.visible = false
			print("TIME %s without ms/frame %s" % [hull, await _ms(2.0)])
			hv.visible = true
			hv.overlay.visible = true
	print("DONE")
	quit()
