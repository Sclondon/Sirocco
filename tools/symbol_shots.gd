extends SceneTree
## The land and leave symbols moving (FlightGlyphs.draw's t): in orbit after undocking both show, the land symbol on
## the glass and the leave plate beside it. Six stills through a loop, then three held pressed (quicker, brighter).
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x844 -s res://tools/symbol_shots.gd -- --out=<dir>

var out := "user://symbol_shots"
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


func _calm() -> void:
	if "offer" in main.run:
		main.run.set("offer", {})
	var tb = main._talk()
	if tb != null and tb.is_open():
		tb.choose(1, true)


# The plate and the glass, twice as large.
func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var k := root.get_final_transform().get_scale().x
	var g := c.glass_centre() * k
	var r := c.glass_radius() * k
	var box := Rect2(g.x - r * 3.4, g.y - r * 1.5, r * 4.6, r * 2.7).intersection(Rect2(Vector2.ZERO, img.get_size()))
	var crop := img.get_region(Rect2i(box))
	crop.resize(int(box.size.x) * 2, int(box.size.y) * 2, Image.INTERPOLATE_NEAREST)
	crop.save_png("%s/%s.png" % [out, name])


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(20)
	main.start_run()
	main.traffic.enabled = false
	await _frames(5)
	main.undock()
	for i in 3:
		await _frames(40)
		_calm()
	await _frames(200)
	c = main.hud.console
	print("dock_on=%s plate_on=%s" % [c.dock_on, c.plate_on])
	# a loop of the land symbol is 1.4 s, the leave's 1.5: six stills 0.25 s apart
	for i in 6:
		await _shot("loop_%d" % i)
		await _frames(15)
	for i in 3:
		for f in 8:
			c._dock_press = 1.0
			c._plate_press = 1.0
			await process_frame
		await _shot("pressed_%d" % i)
	print("DONE")
	quit()
