extends SceneTree
## Stills of every panel, for old-beside-new sheets of the panel kit: title, the port (market, ships) in a desert,
## glass and iron port, the ship viewer, the galactic market (overview and one good), flight's top bar, the star
## chart and the end-of-run card. Add `-- --ui-v1` for the retired wood theme.
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x844 -s res://tools/panel_shots.gd -- --out=<dir> [--ui-v1] [--only=a,b]

var out := "user://panel_shots"
var only: Array[String] = []
var main: Main


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a == "--ui-v1":
			Skins.use_v1 = true
		elif a.begins_with("--only="):
			for s in a.substr(7).split(","):
				only.append(s)
	DirAccess.make_dir_recursive_absolute(out)
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _want(name: String) -> bool:
	return only.is_empty() or name in only


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var s := DisplayServer.window_get_size()
	var path := "%s/%dx%d_%s.png" % [out, s.x, s.y, name]
	img.save_png(path)
	print("SHOT ", path)


func _planet_in(skin: String) -> int:
	for p in Data.markets():
		if Skins.for_planet(p) == skin:
			return p
	return -1


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(40)
	if _want("title"):
		await _shot("title")
	main.start_run()
	main.traffic.enabled = false
	main.run.cargo[2] = 6
	main.run.cargo[Data.SPICE] = 3
	main.run.paid[2] = 180
	await _frames(150) # (the glide from the title to the dock)
	var port: PortUI = main.hud.port
	for skin in ["desert", "glass", "iron"]:
		var p := _planet_in(skin)
		if p < 0 or not (_want("port_" + skin) or _want("ships_" + skin)):
			continue
		main.docked_at = p
		port.open(p)
		port.show_tab(0)
		await _frames(20)
		await _shot("port_" + skin)
		if _want("ships_" + skin):
			port.show_tab(2)
			await _frames(20)
			await _shot("ships_" + skin)
			port.show_tab(0)
	if _want("viewer"):
		main.hud.open_viewer()
		await _frames(30)
		await _shot("viewer")
		main.hud.viewer.close()
		main.hud.show_port(main.docked_at)
		await _frames(5)
	if _want("market"):
		main.hud.open_market(-1)
		await _frames(15)
		await _shot("market_over")
		main.hud.market.pick(2)
		await _frames(15)
		await _shot("market_good")
		main.hud.market.close()
		await _frames(5)
	main.undock()
	await _frames(120)
	if _want("flight"):
		await _shot("flight")
	if _want("map"):
		main.open_map()
		await _frames(110)
		await _shot("map")
		var map: MapUI = main.hud.map
		map._legend_key.button_pressed = true
		await _frames(20)
		await _shot("map_legend")
		map._legend_key.button_pressed = false
		for h in map._hits:
			if String(h[2]["kind"]) == "system":
				map._pick(h[2], true)
				break
		await _frames(20)
		await _shot("map_card")
		main.close_map()
		await _frames(110)
	if _want("end"):
		main.end_run()
		await _frames(20)
		await _shot("end")
	quit()
