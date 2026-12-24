extends SceneTree
## Buying a component level (hold, shield, engine, guns, tank) by touch, docked: the desk's shipyard key, the shipyard
## page's ship key, the ship viewer's engine marker, its buy key; then the viewer's close and back to the shipyard. Fake
## fingers only. Prints YARD lines and "YARD fails N"; with --out=<dir> stills of the shipyard and the open viewer.
## (Release 5 lost this: the new shipyard page had no way to the viewer.)
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x638 -s res://tools/yard_upgrade_check.gd -- [--out=<dir>]

var out := ""
var fails := 0
var main: Main
var port: PortUI


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	if out != "":
		DirAccess.make_dir_recursive_absolute(out)
	_run()


func _check(what: String, ok: bool, more := "") -> void:
	print("YARD %s %s %s" % ["ok  " if ok else "FAIL", what, more])
	if not ok:
		fails += 1


func _touch(at: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = 0
	e.position = root.get_final_transform() * at
	e.pressed = pressed
	Input.parse_input_event(e)


func _tap(at: Vector2) -> void:
	_touch(at, true)
	await _frames(2)
	_touch(at, false)
	await _frames(6)


## What takes a tap at a (a control's path, or nothing).
func _under(a: Vector2) -> String:
	var m := InputEventMouseMotion.new()
	m.position = root.get_final_transform() * a
	Input.parse_input_event(m)
	await _frames(2)
	var c := root.gui_get_hovered_control()
	return str(c.get_path()) if c != null else "nothing"


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _wait(sec: float) -> void:
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < sec * 1000.0:
		await process_frame


func _shot(name: String) -> void:
	if out == "":
		return
	await RenderingServer.frame_post_draw
	var sz := DisplayServer.window_get_size()
	root.get_texture().get_image().save_png("%s/%dx%d_%s.png" % [out, sz.x, sz.y, name])
	print("SHOT ", name)


func _end() -> void:
	print("YARD fails %d" % fails)
	quit()


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(30)
	main.start_run()
	main.traffic.enabled = false
	await _wait(3.0)
	port = main.hud.port
	var run := main.run
	_check("docked at a planet", main.state == Main.S.PORT and not Data.is_station(port.planet), "port %d" % port.planet)
	run.gold = 20000
	port.refresh()
	await _frames(4)
	# the shipyard by the desk's key (or the old tab)
	var desk := port.get_node_or_null("TradeDesk") as TradeDesk
	if desk != null:
		await _tap(desk.get_global_transform_with_canvas() * desk.symbol_at("KeyYard"))
	else:
		port.show_tab(1)
	await _wait(0.8)
	_check("shipyard shown", port.tab == 1, "tab %d" % port.tab)
	await _shot("shipyard")
	var page: Control = port._yards[0] if not port._yards.is_empty() else port._parts
	var key := page.find_child("Viewer", true, false) as Control
	_check("ship key there", key != null and key.is_visible_in_tree())
	if key == null or not key.is_visible_in_tree():
		_end()
		return
	_check("ship key thumb-sized", key.get_global_rect().size.x >= 90.0 * page.get_global_transform().get_scale().x * 0.9, str(key.get_global_rect().size))
	await _tap(key.get_global_rect().get_center())
	await _wait(0.6)
	var viewer: ShipViewer = main.hud.viewer
	_check("the viewer opens docked", viewer.visible and viewer.docked, "" if viewer.visible else await _under(key.get_global_rect().get_center()))
	var mark := viewer.find_child("Mark_engine", true, false) as Control
	_check("engine marker there", mark != null and mark.is_visible_in_tree())
	if mark != null:
		await _tap(mark.get_global_rect().get_center())
		await _wait(0.4)
	_check("engine picked", viewer.focus == "engine", viewer.focus)
	var g0 := run.gold
	var l0 := int(run.levels["engine"])
	var cost := run.upgrade_cost("engine")
	var buy := viewer.find_child("Upgrade", true, false) as Control
	_check("buy key shown", buy != null and buy.is_visible_in_tree() and cost > 0, "cost %d" % cost)
	if buy != null:
		await _tap(buy.get_global_rect().get_center())
		await _wait(0.4)
	_check("gold falls by the cost", run.gold == g0 - cost, "%d -> %d" % [g0, run.gold])
	_check("engine level rises", int(run.levels["engine"]) == l0 + 1, "%d -> %d" % [l0, int(run.levels["engine"])])
	await _shot("viewer")
	var close := viewer.find_child("Close", true, false) as Control
	if close != null:
		await _tap(close.get_global_rect().get_center())
		await _wait(0.6)
	_check("viewer closed, back on the shipyard", not viewer.visible and port.visible and port.tab == 1, "tab %d" % port.tab)
	# the ships page's gauges read the new level (speed: the third)
	port.show_tab(2)
	await _wait(0.5)
	if not port._yards.is_empty():
		var s: YardDesk = port._yards[1]
		var mine := int(Data.hull_stat(run.kind, "speed") + 9 * int(run.levels["engine"]))
		_check("ships page reads the new speed", s._gauges.vals.size() == 4 and int(s._gauges.vals[2][1]) == mine, "%s vs %d" % [str(s._gauges.vals[2]) if s._gauges.vals.size() > 2 else "-", mine])
	_end()
