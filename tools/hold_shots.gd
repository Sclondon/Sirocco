extends SceneTree
## Stills of HoldView (your ship and its open hold over the port) with the trade screen's real cards, for hulls named.
## Until the trade screen hooks it up, this tool puts it over the header and the hold half itself and hides their
## frames. --hulls=Drifter,Barge (default), --out=<dir>, --time (frame times with and without).
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x844 -s res://tools/hold_shots.gd -- --out=<dir>

var out := "user://hold_shots"
var hulls: Array = ["Drifter", "Barge"]
var timing := false
var main: Main


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--hulls="):
			hulls = Array(a.substr(8).split(","))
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


func _screen_rect(c: Control) -> Rect2:
	var t := c.get_global_transform_with_canvas()
	return Rect2(t * Vector2.ZERO, t.basis_xform(c.size))


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	for i in 30:
		await process_frame
	main.start_run()
	main.traffic.enabled = false
	await _wait(3.0) # (the title's glide into the first port)
	var port: PortUI = main.hud.port
	var ex = port._exchange
	var hv := HoldView.new()
	hv.setup(main)
	var layer := CanvasLayer.new()
	layer.layer = 5
	main.add_child(layer)
	layer.add_child(hv.overlay)
	var header: Control = port._header
	var hold: Control = ex._cols[0]["scroll"]
	var hold_panel: Control = ex._cols[0]["panel"]
	for hull: String in hulls:
		for h in Data.HULLS.size():
			if Data.HULLS[h]["name"] == hull and main.run.kind != h:
				main.run.gold += main.run.hull_cost(h) + 100
				main.buy_hull(h)
		main.run.cargo[2] = 6
		main.run.cargo[Data.SPICE] = 3
		main.run.cargo[4] = 2
		port.refresh()
		await _wait(0.5)
		hv.set_hull(main.run.kind)
		var area := _screen_rect(header).merge(_screen_rect(hold))
		hv.layout(area)
		var r: RunState = main.run
		var used := r.capacity() - r.space()
		hv.set_readouts(r.gold, r.gold - 240, true, used, used + 3, r.capacity(), r.fuel, r.fuel_max())
		header.self_modulate.a = 0.0
		for c in header.get_children():
			(c as CanvasItem).visible = false
		hold_panel.self_modulate.a = 0.0
		await _wait(0.6)
		print("HOLD %s area %s card %s strip %s hull %s %s" % [hull, area, hv.card_rect(), hv.strip_rect(), hv.hull_rect(), hv._hull.transform])
		await _shot("hold_%s" % hull.to_lower())
		port.modulate.a = 0.0 # (the ship and hold alone)
		await _wait(0.1)
		await _shot("hold_%s_bare" % hull.to_lower())
		hv._bay.visible = false # (the hull alone)
		await _wait(0.1)
		await _shot("hold_%s_hull" % hull.to_lower())
		hv._bay.visible = true
		hv.set_open(0.4) # (the doors part way)
		await _wait(0.1)
		await _shot("hold_%s_doors" % hull.to_lower())
		hv.set_open(1.0)
		port.modulate.a = 1.0
		if timing:
			print("TIME %s with ms/frame %s" % [hull, await _ms(2.0)])
			hv.visible = false
			hv.overlay.visible = false
			print("TIME %s without ms/frame %s" % [hull, await _ms(2.0)])
			hv.visible = true
			hv.overlay.visible = true
	print("DONE")
	quit()
