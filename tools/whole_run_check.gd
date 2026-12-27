extends SceneTree
## One run from the menu and back by fake touches, for a build with everything in it: a side picked and launched, a
## treated card dealt to the port's table bought and sold, a heavy part taking a light one's slot in the shipyard, a port's
## rule on the chart's card, a real landing at another world and its lift-off, the end card and the menu again.
##   "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x844 -s res://tools/whole_run_check.gd -- [--side=1] [--out=<dir>]
## Prints RUN ok/FAIL lines and "RUN fails N". (tools/start_touch.gd checks the start screen itself.)

var side := 0
var out := ""
var fails := 0
var main: Main
var port: PortUI
var ex: TradeExchange


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--side="):
			side = int(a.substr(7))
		elif a.begins_with("--out="):
			out = a.substr(6)
			DirAccess.make_dir_recursive_absolute(out)
	_run()


func _check(what: String, ok: bool, more := "") -> void:
	print("RUN %s %s %s" % ["ok  " if ok else "FAIL", what, more])
	if not ok:
		fails += 1


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _wait(sec: float) -> void:
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < sec * 1000.0:
		await process_frame


func _until(what: Callable, sec: float) -> bool:
	var t := Time.get_ticks_msec()
	while not what.call():
		if Time.get_ticks_msec() - t > sec * 1000.0:
			return false
		await process_frame
	return true


func _shot(name: String) -> void:
	if out == "":
		return
	await RenderingServer.frame_post_draw
	var z := DisplayServer.window_get_size()
	root.get_texture().get_image().save_png("%s/%dx%d_%s.png" % [out, z.x, z.y, name])


func _tap(at: Vector2) -> void:
	for on in [true, false]:
		var e := InputEventScreenTouch.new()
		e.index = 0
		e.position = root.get_final_transform() * at
		e.pressed = on
		Input.parse_input_event(e)
		await _frames(3)


func _tap_c(c: Control) -> void:
	await _tap(c.get_global_transform_with_canvas() * (c.size * 0.5))


func _key(k: String) -> Vector2:
	var d := port.get_node_or_null("TradeDesk") as TradeDesk
	return d.get_global_transform_with_canvas() * (d._round_at[k] as Vector2 if d._round_at.has(k) else d.symbol_at(k))


func _run() -> void:
	var cfg := FileAccess.get_file_as_bytes(StartPick.START_CFG) # (the player's last pick, put back at the end)
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _wait(2.0)
	main.traffic.enabled = false
	# the menu, a side, launch
	var t: TitleView = main.hud.title
	var pick: StartPick = t.pick
	await _tap_c(t._play)
	await _wait(0.8)
	_check("play opens the sides", pick.visible and pick.page == 0)
	for k in 4:
		if pick.side == side:
			break
		await _tap_c(pick._right)
		await _wait(0.9)
	_check("side %d by the arrow" % side, pick.side == side)
	await _tap_c(pick._next)
	await _wait(0.6)
	await _tap_c(pick._next)
	_check("launched at its seat", await _until(func() -> bool: return main.state == Main.S.PORT, 6.0) and main.run.side == side and Data.planet_name(main.docked_at) == RunState.HOMES[side], "" if main.run == null else Data.planet_name(main.docked_at))
	await _tap(root.get_visible_rect().size * 0.5)
	await _wait(3.5)
	port = main.hud.port
	ex = port._exchange
	ex.show_sets(false)
	TradeExchange._sets_shown = true
	var run := main.run
	_check("... eleven ports have a rule, none here", run.port_rules.size() == 11 and run.rule_at(port.planet) == "")

	# a treated card off the table, sold at the next world
	run.gold = 9000
	run.parts.clear()
	var tb: Array = run.tables[port.planet]
	tb[0] = Cards.treated(int(tb[0]), Cards.GILD)
	var card: int = tb[0]
	port.refresh()
	await _wait(0.6)
	ex.finish()
	await _frames(6)
	_check("the table's gilded card wears its finish", ex._tcards[0].treat == Cards.GILD)
	await _tap_c(ex._tcards[0])
	await _wait(1.2)
	await _tap(_key("KeyAccept"))
	await _wait(1.2)
	_check("bought", run.hand.has(card), str(run.hand))
	await _shot("trade")

	# the heavy shield for the light one
	run.parts.assign(["s_shield"])
	for d in 60:
		if run.ship_offers(port.planet).has("s_shield2"):
			break
		run.day += 12.0
	var day := run.day
	port.refresh()
	await _tap(_key("KeyYard"))
	await _wait(1.0)
	var yard: YardDesk = port._yards[0]
	for p: Control in yard._plates:
		if p.visible and p.id == "s_shield2":
			await _tap_c(p)
	await _wait(0.6)
	await _shot("yard")
	var g0 := run.gold
	var cost := run.swap_price("s_shield2")
	await _tap(_key("KeyAccept"))
	await _wait(0.5)
	_check("the heavy shield takes the light one's slot", Array(run.parts) == ["s_shield2"] and run.gold == g0 - cost, "%s, paid %d on day %d" % [run.parts, g0 - run.gold, day])
	run.day = 5.0
	run.gold = 9000

	# lift off, the chart, a port with a rule
	await _tap(_key("KeyLeave"))
	if port.is_visible_in_tree() and main.state == Main.S.PORT:
		await _wait(0.6)
		await _tap(_key("KeyLeave"))
	_check("lift-off", await _until(func() -> bool: return main.state == Main.S.FLY and main._land < 0, 12.0), "state %d" % main.state)
	await _wait(1.0)
	_check("... the ship is back", main.ship.visible and main.ship.model.is_visible_in_tree())
	await _shot("flight")
	main.open_map()
	await _wait(1.0)
	var ruled: int = run.port_rules.keys()[0]
	main.hud.map._pick(main.hud.map._sel_planet(ruled), true)
	await _wait(0.4)
	_check("the chart's card shows the rule", main.hud.map._card_rule.is_visible_in_tree() and main.hud.map._card_rule.rule == run.rule_at(ruled), "%s: %s" % [Data.planet_name(ruled), run.rule_at(ruled)])
	await _shot("chart")
	main.close_map()
	await _wait(0.6)

	# a landing at another world of this side's or the nearest
	var to := -1
	for p in Data.markets():
		if p != main.docked_at and run.rule_at(p) == "" and Data.planet_faction(p) == side and (to < 0 or Data.planet_pos(p).distance_to(Data.planet_pos(main.docked_at)) < Data.planet_pos(to).distance_to(Data.planet_pos(main.docked_at))):
			to = p
	var c := Data.planet_pos(to)
	var away: Vector3 = c - Data.system_pos(Data.planet_system(to))
	away.y = 0.0
	main._exit_sphere()
	main._ride = -1
	main.orbit_body = -1
	main.ship.sphere = false
	main.ship.position = c + away.normalized() * (Data.planet_radius(to) + 20.0)
	main.ship.speed = 0.0
	_check("in orbit of %s" % Data.planet_name(to), await _until(func() -> bool: return main.ship.sphere and main.orbit_ease() >= 1.0, 20.0))
	main.near_planet = to
	main.dock_near()
	_check("the landing plays", main._land == to)
	var sizes: Array = []
	while main._land >= 0:
		sizes.append(main.land_size())
		await process_frame
	var falls := true
	for i in range(1, sizes.size()):
		falls = falls and sizes[i] <= sizes[i - 1] + 0.0001
	_check("... the ship only ever shrinks, to nothing", falls and sizes.size() > 3 and float(sizes[-1]) < 0.05, "%d frames" % sizes.size())
	_check("... and docks", await _until(func() -> bool: return main.state == Main.S.PORT, 5.0) and main.docked_at == to)
	await _wait(2.5)
	if port.tab != 0: # (it opens on the page you last left from: the shipyard)
		await _tap(_key("KeyTrade"))
		await _wait(1.2)
	ex.finish()
	await _shot("docked")
	var k := run.hand.find(card)
	_check("the gilded card still in the hand", k >= 0 and Cards.treat(run.hand[k]) == Cards.GILD)
	g0 = run.gold
	await _tap(ex._hcards[ex._order.find(k)].get_global_transform_with_canvas() * (ex._hcards[ex._order.find(k)].size * Vector2(0.14, 0.5)))
	await _wait(2.2)
	var sale := int(ex._q.get("net", 0))
	await _shot("sale")
	_check("the value stands at the quote", ex._pay_l.text == "+%d" % sale, ex._pay_l.text)
	await _tap(_key("KeyAccept"))
	await _wait(1.2)
	_check("sold", not run.hand.has(card) and run.gold == g0 + sale, "+%d" % (run.gold - g0))
	await _wait(0.6)
	await _tap(_key("KeyLeave"))
	_check("lift-off again", await _until(func() -> bool: return main.state == Main.S.FLY and main._land < 0, 12.0), "state %d" % main.state)
	await _wait(0.6)

	# the end, and the menu
	main.best = 1 << 40 # (nothing of this run is kept: not the best score, not a ship's progress)
	run.earned = 0
	main.end_run()
	await _wait(1.5)
	_check("the end card", main.state == Main.S.END or main.state == Main.S.POPUP, "state %d" % main.state)
	var keys := main.hud.popup.find_children("*", "BaseButton", true, false).filter(func(b: Control) -> bool: return b.is_visible_in_tree())
	if keys.is_empty():
		_check("a restart key on the end card", false)
		main.restart()
	else:
		await _tap_c(keys[-1])
	await _wait(1.0)
	_check("the menu again, on your side", main.state == Main.S.TITLE and pick.visible and pick.side == side)
	await _tap_c(pick._back)
	await _wait(0.8)
	_check("... and back to its first page", not pick.visible and t._play.is_visible_in_tree())
	await _shot("menu")
	if cfg.is_empty():
		DirAccess.remove_absolute(StartPick.START_CFG)
	else:
		FileAccess.open(StartPick.START_CFG, FileAccess.WRITE).store_buffer(cfg)
	print("RUN fails %d" % fails)
	quit()
