extends SceneTree
## The shield gauge (ShieldBand) in orbit, as the user sees it: stills full, half, low, just hit and empty (whole
## screen and the desk's middle at 2x), and with --clip about 4 s at 30 fps of hits draining it and the recharge
## (out/clip/%04d.png, the desk's middle). Run with --fixed-fps 30 for the clip.
## --low: low (0.15) at its beat's dimmest and brightest (the brightest and darkest of 24 frames, 0.8 s), over the
## orbit's planet and over black space between two systems: low_<planet|space>_<dim|bright>_full / _desk.png.
## For a sharper picture of the 390x638 layout, run at 550x900 (the same shape, 1.41x the pixels).
## "$G" --path . --audio-driver Dummy --fixed-fps 30 --position 400,1500 --resolution 390x638 -s res://tools/shield_gauge_shots.gd -- --out=<dir> [--clip|--low]

var out := "user://shield_gauge_shots"
var main: Main
var c: Console
var clip := false
var low := false
var _n := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a == "--clip":
			clip = true
		elif a == "--low":
			low = true
	DirAccess.make_dir_recursive_absolute(out + "/clip")
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _middle(img: Image) -> Image:
	var k := float(img.get_width()) / c.get_viewport_rect().size.x
	var gc: Vector2 = (c.strip().position + c._glass["c"]) * k
	var w := int(img.get_width() * 0.62)
	var h := int(w * 0.62)
	var r := Rect2i(int(gc.x) - w / 2, int(gc.y) - int(h * 0.62), w, h).intersection(Rect2i(Vector2i.ZERO, img.get_size()))
	var crop := img.get_region(r)
	crop.resize(r.size.x * 2, r.size.y * 2, Image.INTERPOLATE_NEAREST)
	return crop


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png("%s/%s_full.png" % [out, name])
	_middle(img).save_png("%s/%s_desk.png" % [out, name])
	print("SHOT ", name)


func _grab() -> void:
	await RenderingServer.frame_post_draw
	_middle(root.get_texture().get_image()).save_png("%s/clip/%04d.png" % [out, _n])
	_n += 1


func _hold(level: float, n: int) -> void:
	c.band.force = level
	for i in n:
		await process_frame
		if clip:
			await _grab()


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(5)
	main.start_run()
	main.undock()
	main.traffic.enabled = false
	c = main.hud.console
	await _frames(150)
	if low:
		await _hold(0.15, 60)
		await _beat("planet")
		main.ship.position = (Data.system_pos(0) + Data.system_pos(1)) * 0.5
		for i in 2:
			await _frames(40)
			_calm()
		await _hold(0.15, 60)
		await _beat("space")
		quit()
		return
	if clip:
		await _hold(1.0, 15)
		await _hold(0.72, 14)
		await _hold(0.46, 14)
		await _hold(0.2, 20)
		# the recharge: the share climbing back (the band's own ease follows it)
		for i in 55:
			c.band.force = minf(1.0, 0.2 + 0.8 * float(i) / 50.0)
			await process_frame
			await _grab()
		await _hold(1.0, 4)
		print("CLIP frames ", _n)
		quit()
		return
	await _hold(1.0, 40)
	await _shot("full")
	await _hold(0.5, 60)
	await _shot("half")
	await _hold(0.15, 60)
	await _shot("low")
	await _hold(1.0, 60)
	c.band.force = 0.6
	await _frames(2)
	await _shot("hit")
	await _hold(0.0, 70)
	await _shot("empty")
	quit()


func _calm() -> void:
	if "offer" in main.run:
		main.run.set("offer", {})
	var tb = main._talk()
	if tb != null and tb.is_open():
		tb.choose(1, true)


## The beat's dimmest and brightest of 24 frames, by the red in the desk's middle.
func _beat(where: String) -> void:
	var best := {}
	for i in 24:
		await process_frame
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		var m := _middle(img)
		var sum := 0.0
		for y in range(0, m.get_height(), 3):
			for x in range(0, m.get_width(), 3):
				sum += m.get_pixel(x, y).r
		if not best.has("lo") or sum < best["lo"][0]:
			best["lo"] = [sum, img, m]
		if not best.has("hi") or sum > best["hi"][0]:
			best["hi"] = [sum, img, m]
	for k in [["lo", "dim"], ["hi", "bright"]]:
		var b: Array = best[k[0]]
		(b[1] as Image).save_png("%s/low_%s_%s_full.png" % [out, where, k[1]])
		(b[2] as Image).save_png("%s/low_%s_%s_desk.png" % [out, where, k[1]])
		print("SHOT low ", where, " ", k[1], " ", b[0])
