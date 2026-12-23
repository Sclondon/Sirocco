extends SceneTree
## The fuel bubble and the shield tube on the console's gauge panel: enlarged stills at full, half and nearly empty, and
## four in a row through a hard turn (the slosh); the ledger (money and cards) as it is and at its widest case.
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x844 -s res://tools/bubble_shots.gd -- --out=<dir>

var out := "user://bubble_shots"
var main: Main
var c: Console


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


# The panel, from the shield tube to the screen's right edge, three times larger.
func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var k := root.get_final_transform().get_scale().x
	var b := c.bubble
	var r := b.radius * k
	var at := b.get_global_transform_with_canvas() * (b.size * 0.5)
	at *= k
	var x0 := clampi(int(at.x - r * 4.2), 0, img.get_width() - 1)
	var y0 := clampi(int(at.y - r * 2.0), 0, img.get_height() - 1)
	var w := img.get_width() - x0
	var h := mini(int(r * 3.6), img.get_height() - y0)
	var crop := img.get_region(Rect2i(x0, y0, w, h))
	crop.resize(w * 3, h * 3, Image.INTERPOLATE_NEAREST)
	var s := DisplayServer.window_get_size()
	crop.save_png("%s/%dx%d_bubble_%s.png" % [out, s.x, s.y, name])


# The radar with the shield band, three times larger.
func _band_shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var k := root.get_final_transform().get_scale().x
	var b := c.band
	var r := Rect2(b.get_global_transform_with_canvas().origin * k, b.size * k).grow(10.0 * k)
	r.size.y += c.glass_radius() * 2.0 * k
	r = r.intersection(Rect2(Vector2.ZERO, img.get_size()))
	var crop := img.get_region(Rect2i(r))
	crop.resize(int(r.size.x) * 3, int(r.size.y) * 3, Image.INTERPOLATE_NEAREST)
	var s := DisplayServer.window_get_size()
	crop.save_png("%s/%dx%d_band_%s.png" % [out, s.x, s.y, name])


# The ledger panel, three times larger.
func _ledger_shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var k := root.get_final_transform().get_scale().x
	var l := c.ledger
	var r := Rect2(l.get_global_transform_with_canvas().origin * k, l.size * k).grow(14.0 * k)
	r = r.intersection(Rect2(Vector2.ZERO, img.get_size()))
	var crop := img.get_region(Rect2i(r))
	crop.resize(int(r.size.x) * 3, int(r.size.y) * 3, Image.INTERPOLATE_NEAREST)
	var s := DisplayServer.window_get_size()
	crop.save_png("%s/%dx%d_ledger_%s.png" % [out, s.x, s.y, name])
	print("LEDGER %s shows '%s' '%s'" % [name, l.shown(0), l.shown(1)])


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
	main.ship.position = (Data.system_pos(0) + Data.system_pos(1)) * 0.5 # (open space: nothing to meet)
	await _frames(30)
	var run: RunState = main.run
	for lv in [[1.0, "full"], [0.5, "half"], [0.07, "low"]]:
		run.fuel = run.fuel_max() * float(lv[0])
		c.band.force = float(lv[0])
		await _frames(240)
		await _shot(lv[1])
		await _band_shot(lv[1])
		var wl := root.get_texture().get_image()
		var wsz := DisplayServer.window_get_size()
		wl.save_png("%s/%dx%d_whole_%s.png" % [out, wsz.x, wsz.y, lv[1]])
		print("BUBBLE %s level %.3f" % [lv[1], c.bubble._level])
	for bl: float in [0.75, 0.5, 0.25]:
		c.band.force = bl
		await _frames(150)
		await _band_shot("%d" % int(bl * 100))
	c.band.force = -1.0
	await _ledger_shot("live")
	c.ledger.force = ["123456", "12/12"]
	await _frames(40)
	await _ledger_shot("widest")
	c.ledger.force = ["99999", "12/12"]
	await _frames(40)
	await _ledger_shot("five")
	# the coin behind the money: face on, half turned, edge on, behind a short and the widest sum
	for sum: String in ["405", "123456"]:
		c.ledger.force = [sum, "3/7"]
		for tf: Array in [[0.0, "face"], [0.125, "half"], [0.25, "edge"]]:
			c.ledger._coin._turn = float(tf[0]) + 0.001
			await _frames(1)
			await _ledger_shot("coin_%s_%s" % [sum, tf[1]])
	c.ledger.force = []
	if "--coin-clip" in OS.get_cmdline_user_args():
		# 5 s at 10 frames a second: turning, money in at 1 s, money out at 3 s
		DirAccess.make_dir_recursive_absolute(out + "/coin_clip")
		var base := out
		out = base + "/coin_clip"
		for f in 50:
			if f == 10:
				run.gold += 120
			if f == 30:
				run.gold -= 80
			if f == 20:
				c.ledger._count -= 1 # (as if a card came in)
			if f == 40:
				c.ledger._shake = 1.0 # (as if the hold filled)
			await _frames(6)
			await _ledger_shot("%03d" % f)
		out = base
	var whole := root.get_texture().get_image()
	var ws := DisplayServer.window_get_size()
	whole.save_png("%s/%dx%d_whole.png" % [out, ws.x, ws.y])
	run.fuel = run.fuel_max() * 0.55
	await _frames(200)
	# a hard turn: the stick held right, four stills 0.13 s apart, then let go
	var home := c.point("Stick")
	var px := c.model.px_per_metre()
	_touch(0, home, true)
	await _frames(2)
	_drag(0, home + Vector2(0.5, -0.4) * px)
	await _frames(12)
	for i in 4:
		await _shot("turn%d" % i)
		await _frames(8)
	_touch(0, home, false)
	await _frames(20)
	await _shot("let_go")
	print("DONE")
	quit()
