extends SceneTree
## The land ring round the radar glass (Console._draw_collar): in orbit after undocking, the glass turned land key;
## stills of the whole screen and the glass close up (3x) at the breath's dimmest and brightest, the pulse at its
## start and end, and pressed. Prints RING lines: the ring's points against the glass rim (must be inside it).
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x638 -s res://tools/land_ring_shots.gd -- --out=<dir>

var out := "user://land_ring_shots"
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


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png("%s/%s_full.png" % [out, name])
	var rim: PackedVector2Array = c._glass.get("rim", PackedVector2Array())
	var box := Rect2(c.strip().position + c._glass["c"], Vector2.ZERO)
	for q in rim:
		box = box.expand(c.strip().position + q)
	if rim.is_empty(): # (before the rim was kept: the glass's own points)
		for q: Vector2 in c._glass["points"]:
			box = box.expand(c.strip().position + q)
	box = box.grow(box.size.x * 0.45)
	var k := float(img.get_width()) / c.get_viewport_rect().size.x
	var r := Rect2i(Rect2(box.position * k, box.size * k)).intersection(Rect2i(Vector2i.ZERO, img.get_size()))
	var crop := img.get_region(r)
	crop.resize(r.size.x * 3, r.size.y * 3, Image.INTERPOLATE_NEAREST)
	crop.save_png("%s/%s_close.png" % [out, name])
	print("SHOT ", name)


## Waits until the breath (sin of the clock, as Console._draw_collar) is near its low or high.
func _breath(high: bool) -> void:
	for i in 400:
		var s := sin(Time.get_ticks_msec() * 0.004)
		if (s > 0.97) if high else (s < -0.97):
			return
		await process_frame


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(5)
	main.start_run()
	main.undock()
	main.traffic.enabled = false
	c = main.hud.console
	for i in 240:
		await process_frame
		if c._dock_k >= 1.0 and c._dock_pulse < 0.0:
			break
	print("RING dock_on %s dock_k %.2f orbit %d" % [c.dock_on, c._dock_k, main.orbit_body])
	await _breath(false)
	await _shot("dim")
	await _breath(true)
	await _shot("bright")
	c._dock_pulse = 0.0
	await _shot("pulse_start")
	c._dock_pulse = 1.15
	await _shot("pulse_end")
	c._dock_press = 1.0
	await _shot("pressed")
	quit()
