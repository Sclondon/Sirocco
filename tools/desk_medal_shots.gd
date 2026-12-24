extends SceneTree
## The desk keys' medallions (DeskMedal): stills of the trade page with a deal (accept lit), the sets list open (sets
## lit), the shipyard page (its ship key) and the leave key, into <out>/; MEDAL lines give each key's medallion size
## in canvas units and in screen pixels.
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x638 -s res://tools/desk_medal_shots.gd -- --out=<dir>

var out := "user://desk_medals"
var main: Main
var port: PortUI
var ex: TradeExchange


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _wait(sec: float) -> void:
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < sec * 1000.0:
		await process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("SHOT ", name)


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(30)
	main.start_run()
	main.traffic.enabled = false
	await _wait(3.0)
	port = main.hud.port
	ex = port._exchange
	TradeExchange._sets_shown = true
	ex.show_sets(false)
	await _wait(1.0)
	var d := port.get_node_or_null("TradeDesk") as TradeDesk
	var tag := "%dx%d" % [DisplayServer.window_get_size().x, DisplayServer.window_get_size().y]
	var px := root.get_final_transform().get_scale().x
	for k: String in d._icons:
		var m: Control = d._icons[k]
		print("MEDAL %s %s side %.0f units, %.0f px here, %.0f px on a 3x 390-wide phone" % [tag, k, m.size.x, m.size.x * px, m.size.x * 1170.0 / root.get_visible_rect().size.x])
	await _shot("%s_trade" % tag)
	ex.deal_cards([0])
	await _wait(1.2)
	ex._finish_build()
	await _wait(0.4)
	await _shot("%s_deal" % tag)
	ex.clear()
	await _wait(0.4)
	port.show_tab(1)
	await _wait(1.5)
	await _shot("%s_yard" % tag)
	port.show_tab(0)
	await _wait(0.5)
	print("DONE")
	quit()
