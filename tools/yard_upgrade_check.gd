extends SceneTree
## The shipyard page by touch, docked: a ship part and a trading part bought from the tray (plate, accept), the ship turned
## by a drag, the two parts put in the other order by a drag along the slots, one sold back; no ship key and no level on
## sale; then the ships page's gauges and, in flight, the ship viewer with the fitted parts. Fake fingers only. Prints YARD
## lines and "YARD fails N"; with --out=<dir> stills.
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
	run.gold = 60000
	run.parts.assign(["s_engine"])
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
	var page: YardDesk = port._yards[0]
	_check("no ship key", page.find_child("Viewer", true, false) == null)
	run.parts.clear()
	var s0 := run.shield_max()
	var ids := run.all_offers(port.planet)
	print("YARD offers ", ids, " slots ", run.part_slots())
	_check("the start port sells a shield", ids.has("s_shield"))
	var trade := ""
	for id in ids:
		if not Cards.PARTS[id].has("ship") and trade == "":
			trade = id
	await _buy(page, desk, "s_shield")
	_check("shield up", is_equal_approx(run.shield_max(), s0 + 40.0 * (RunState.SHIELD_BUILD_K if run.my_trait() == "build" else 1.0)), "%d -> %d" % [s0, run.shield_max()])
	var other := trade if trade != "" else ids[ids.size() - 1]
	page.pick("buy:" + other)
	await _wait(0.9)
	await _shot("on_offer") # (a ship part fitted, another part picked)
	page.pick("buy:" + other)
	await _buy(page, desk, other)
	# the ship turned by a drag
	var y0 := page._spin.rotation.y
	await _drag(page, page._view.get_rect().get_center(), page._view.get_rect().get_center() + Vector2(120, 0))
	_check("a drag turns the ship", absf(page._spin.rotation.y - y0) > 0.5, "%.2f" % (page._spin.rotation.y - y0))
	# the order by a drag along the slots
	var was := run.parts.duplicate()
	var at := page.slot_spots()
	await _drag(page, at[0], at[1])
	_check("a drag swaps the order", run.parts.size() == 2 and run.parts[0] == was[1] and run.parts[1] == was[0], "%s -> %s" % [was, run.parts])
	# a tap picks, accept sells; first a still of the shield's place
	at = page.slot_spots()
	var k := run.parts.find("s_shield")
	await _tap(page.get_global_transform_with_canvas() * (at[k] as Vector2))
	await _wait(1.2)
	_check("a tap picks a fitted part", page._sel == "sell:s_shield", page._sel)
	await _shot("fitted")
	var g0 := run.gold
	await _tap(desk.get_global_transform_with_canvas() * (desk._round_at["KeyAccept"] as Vector2))
	await _wait(0.3)
	_check("accept sells it", not run.parts.has("s_shield") and run.gold > g0, "%d -> %d" % [g0, run.gold])
	run.parts.assign(["s_shield", "s_engine2", "s_guns2", "s_hold"].slice(0, run.part_slots()))
	run.shield = run.shield_max()
	page.leave()
	await _wait(0.6)
	await _shot("full")
	# a hold your cards need stays
	while run.hand.size() < run.capacity():
		run.hand.append(run.hand[0])
	_check("a hold in use can't be sold", not run.parts.has("s_hold") or not run.can_sell_part("s_hold"))
	port.show_tab(2)
	await _wait(0.5)
	var s: YardDesk = port._yards[1]
	_check("ships page reads the parts", int(s._gauges.vals[2][1]) == int(run.max_speed()), "%s vs %d" % [str(s._gauges.vals[2]), run.max_speed()])
	# in flight
	main.hud.open_viewer()
	main.hud.viewer.close()
	main.undock()
	await _wait(4.0)
	main.hud.open_viewer()
	await _wait(0.5)
	var vw: ShipViewer = main.hud.viewer
	_check("the viewer opens in flight, paused", vw.visible and paused and not vw.docked)
	await _tap(vw._row.get_global_transform_with_canvas() * (vw._row.spots()[1] as Vector2))
	await _wait(1.2)
	_check("a tap shows a part", vw.focus == run.parts[1], vw.focus)
	await _shot("flight")
	vw.close()
	_check("closing goes on", not paused)
	_end()


func _drag(page: Control, a: Vector2, b: Vector2) -> void:
	var xf := page.get_global_transform_with_canvas()
	_touch(xf * a, true)
	await _frames(2)
	var last := a
	for i in 8:
		var q := a.lerp(b, (i + 1) / 8.0)
		var e := InputEventScreenDrag.new()
		e.index = 0
		e.position = root.get_final_transform() * (xf * q)
		e.relative = root.get_final_transform().basis_xform(xf.basis_xform(q - last))
		Input.parse_input_event(e)
		last = q
		await _frames(1)
	_touch(xf * b, false)
	await _frames(6)


## Buys part id by its plate and the accept key.
func _buy(page: YardDesk, desk: TradeDesk, id: String) -> void:
	var run := main.run
	var plate: Control = null
	for p: Control in page._plates:
		if p.visible and p.id == id:
			plate = p
	_check("plate there: " + id, plate != null)
	if plate == null:
		return
	_check("plate thumb-sized", plate.size.y >= 90.0, str(plate.size))
	await _tap(plate.get_global_transform_with_canvas() * (plate.size * 0.5))
	await _wait(0.3)
	var g := run.gold
	await _tap(desk.get_global_transform_with_canvas() * (desk._round_at["KeyAccept"] as Vector2))
	await _wait(0.4)
	_check("bought " + id, run.parts.has(id) and run.gold == g - run.part_price(id), "%d -> %d" % [g, run.gold])
