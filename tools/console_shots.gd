extends SceneTree
## Stills of the flight console driven by fake touches (several fingers at once), at the window's size.
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x844 -s res://tools/console_shots.gd -- --out=<dir>

var out := "user://console_shots"
var main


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
	var s := DisplayServer.window_get_size()
	var path := "%s/%dx%d_%s.png" % [out, s.x, s.y, name]
	img.save_png(path)
	print("SHOT ", path)


func _touch(index: int, at: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = root.get_final_transform() * at
	e.pressed = pressed
	Input.parse_input_event(e)


func _drag(index: int, at: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = index
	e.position = root.get_final_transform() * at
	Input.parse_input_event(e)


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(20)
	main.start_run()
	await _frames(5)
	main.undock()
	await _frames(90)
	var c: Console = main.hud.console
	print("ORBIT near=", main.near_planet, " orbit=", main.orbit_planet, " strip=", c.strip())
	await _shot("orbit")
	# three fingers: stick pushed right and up, throttle to the top, fire held
	var home := c.point("Stick")
	var px := c.model.px_per_metre()
	_touch(0, home, true)
	await _frames(1)
	_drag(0, home + Vector2(0.5, -0.35) * px)
	_touch(1, c.point("ThrottleHi") + Vector2(0, -10), true)
	_touch(2, c.point("Fire"), true)
	await _frames(12)
	print("TOUCH stick=", main.hud.stick.value, " lever=", main.hud.lever.lever, " fire=", main.hud.fire_btn.held)
	await _shot("three_fingers")
	_touch(0, home, false)
	_touch(1, c.point("ThrottleHi"), false)
	_touch(2, c.point("Fire"), false)
	await _frames(3)
	print("RELEASED stick=", main.hud.stick.value, " lever=", main.hud.lever.lever, " fire=", main.hud.fire_btn.held)
	# the leave key, then the fold lever
	_touch(3, c.point("Leave"), true)
	_touch(3, c.point("Leave"), false)
	await _frames(4)
	await _shot("leave_pressed")
	await _frames(360)
	print("SPHERE ", main.ship.sphere, " orbit=", main.orbit_planet)
	var lever := c.point("FoldLever") + Vector2(0, -0.5) * px
	_touch(4, lever, true)
	_touch(4, lever, false)
	await _frames(14)
	print("FOLD mode=", main.fold.mode)
	await _shot("fold_charging")
	await _frames(60)
	await _shot("folding")
	_touch(5, lever, true)
	_touch(5, lever, false)
	main.run.hull = main.run.max_hull() * 0.2
	await _frames(40)
	print("FOLD after second tap mode=", main.fold.mode)
	await _shot("hull_low")
	_touch(6, c.point("Chart"), true)
	_touch(6, c.point("Chart"), false)
	await _frames(10)
	print("STATE after chart ", main.state)
	await _shot("chart")
	quit()
