extends SceneTree
## Stills of HoldView (your ship and its open hold over the port) with the trade screen's real cards, for hulls named.
## Until the trade screen hooks it up, this tool puts it over the header and the hold half itself and hides their
## frames. --hulls=Drifter,Barge (default), --out=<dir>, --time (frame times with and without).
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x844 -s res://tools/hold_shots.gd -- --out=<dir>

var out := "user://hold_shots"
var hulls: Array = ["Drifter", "Barge", "Mantle"]
var hand := 0
var cards: Array[GoodsCard] = []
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
		var hr := _screen_rect(header)
		var deal := _screen_rect(ex._strip_row)
		var area := Rect2(hr.position, Vector2(hr.size.x, deal.position.y - hr.position.y))
		hv.layout(area)
		var r: RunState = main.run
		var used := r.capacity() - r.space()
		hv.set_readouts(r.gold, r.gold - 240, true, used, used + 3, r.capacity(), r.fuel, r.fuel_max())
		header.modulate.a = 0.0
		hold_panel.modulate.a = 0.0
		# a hand on the rail, as the trade screen will hang it: --hand=N cards (default the cargo's kinds), overlapping
		for c in cards:
			c.queue_free()
		cards.clear()
		var goods: Array = []
		for g in Data.GOODS.size():
			if r.cargo[g] > 0:
				goods.append(g)
		while goods.size() < hand:
			goods.append(goods.size() % Data.GOODS.size())
		var cs := hv.card_size()
		var cr := hv.card_rect()
		var step := minf(cs.x + 10.0, (cr.size.x - cs.x) / maxf(goods.size() - 1, 1))
		var x0 := cr.get_center().x - (step * (goods.size() - 1) + cs.x) * 0.5
		var xs := PackedFloat32Array()
		for i in goods.size():
			var c := GoodsCard.new()
			c.good = goods[i]
			c.count = r.cargo[goods[i]]
			c.price = 100
			c.position = Vector2(x0 + step * i, cr.position.y)
			c.size = cs
			layer.add_child(c)
			cards.append(c)
			xs.append(c.position.x + cs.x * 0.5)
		hv.set_hangers(xs)
		await _wait(0.6)
		print("HOLD %s area %s card %s size %s rail %s ship %s xf %s" % [hull, area, cr, cs, hv.rail_rect(), hv._ship, hv._hull.transform])
		var pb := AABB(hv._pts[0], Vector3.ZERO)
		for p in hv._pts:
			pb = pb.expand(p)
		print("PTS %d %s" % [hv._pts.size(), pb])
		var o3 := main.cam.global_transform * Vector3(0, 0, -150)
		var ux := main.cam.global_transform.basis.x
		var uy := main.cam.global_transform.basis.y
		print("UNP o %s x10 %s y10 %s scale %s" % [main.cam.unproject_position(o3), main.cam.unproject_position(o3 + ux * 10.0), main.cam.unproject_position(o3 + uy * 10.0), main.cam.global_transform.basis.get_scale()])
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
