extends SceneTree
## Pictures of the main screens at the window's size.
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x844 -s res://tests/shots.gd -- --out=<dir>

var out := "user://shots"
var tag := ""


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


func _run() -> void:
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(30)
	await _shot("title")
	main.start_run()
	await _frames(10)
	await _shot("port_market")
	main.hud.port.show_tab(1)
	await _frames(5)
	await _shot("port_yard")
	main.run.gold += 4000
	main.hud.port.show_tab(2)
	await _frames(20)
	await _shot("port_hulls")
	main.run.gold -= 4000
	main.hud.port.show_tab(0)
	main.undock()
	main.hud.lever.set_lever(0.8)
	await _frames(90)
	await _shot("flight")
	main.dev_encounter(0)
	await _frames(10)
	await _shot("pirates_card")
	main.hud.popup.choose(1)
	main.hud.fire_btn.held = true
	await _frames(100)
	await _shot("fight")
	main.hud.fire_btn.held = false
	main.open_map()
	await _frames(5)
	await _shot("map")
	main.hud.map.zoom(0)
	await _frames(40)
	await _shot("map_system")
	main.close_map()
	main.dev_encounter(2)
	await _frames(5)
	await _shot("trader")
	main.hud.popup.choose(1)
	await _frames(60)
	await _shot("trader_away")
	var before: Array = [main.run.capacity(), main.run.max_hull(), main.run.max_speed(), main.run.gun_damage()]
	for i in 6:
		main.dev_next_hull()
	print("HULL ", main.run.kind, " ", before, " -> ", [main.run.capacity(), main.run.max_hull(), main.run.max_speed(), main.run.gun_damage()])
	await _frames(60)
	await _shot("flight_regent")
	main.end_run()
	await _frames(5)
	await _shot("end")
	quit()
