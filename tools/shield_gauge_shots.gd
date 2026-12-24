extends SceneTree
## The shield gauge (ShieldBand) in orbit, as the user sees it: stills full, half, low, just hit and empty (whole
## screen and the desk's middle at 2x), and with --clip about 4 s at 30 fps of hits draining it and the recharge
## (out/clip/%04d.png, the desk's middle). Run with --fixed-fps 30 for the clip.
## "$G" --path . --audio-driver Dummy --fixed-fps 30 --position 400,1500 --resolution 390x638 -s res://tools/shield_gauge_shots.gd -- --out=<dir> [--clip]

var out := "user://shield_gauge_shots"
var main: Main
var c: Console
var clip := false
var _n := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a == "--clip":
			clip = true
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
