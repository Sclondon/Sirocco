extends SceneTree
## Strong sets one card short (scripts/ui/near_sets.gd): stills and fake-finger checks in the trade tray (the ghosts,
## the glint on the planet's cards, a take that completes one), the hand in flight (plain and sets view, a tap on a
## ghost) and the swap view's glint on a trader's row. Prints NEAR lines and "NEAR fails N".
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x844 -s res://tools/near_sets_shots.gd -- --out=<dir>

var out := "user://near_sets_shots"
var fails := 0
var main: Main


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	_run()


func _c(s: int, r: int) -> int:
	return Cards.make(s, r)


## Three 7s, 4-5-6-7 of Vael (a straight flush one short), J Q K (the four spices one short).
func _hand() -> Array:
	return [_c(0, 7), _c(2, 7), _c(1, 7), _c(1, 4), _c(1, 5), _c(1, 6), _c(3, 11), _c(0, 12), _c(2, 13)]


func _set_hand(h: Array) -> void:
	var run := main.run
	run.hand.clear()
	run.hand_from.clear()
	for c in h:
		run.hand.append(c)
		run.hand_from.append([-1, -10.0, 0])
	run.levels["hold"] = 3


func _tag() -> String:
	var s := root.get_visible_rect().size
	return "%dx%d" % [int(s.x), int(s.y)]


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s_%s.png" % [out, _tag(), name])


func _check(what: String, ok: bool, more := "") -> void:
	print("NEAR %s %s %s" % ["ok  " if ok else "FAIL", what, more])
	if not ok:
		fails += 1


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _wait(sec: float) -> void:
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < sec * 1000.0:
		await process_frame


func _touch(at: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = 0
	e.position = root.get_final_transform() * at
	e.pressed = pressed
	Input.parse_input_event(e)


func _tap(a: Vector2) -> void:
	_touch(a, true)
	await _frames(2)
	_touch(a, false)
	await _frames(4)


func _shown(list: Array) -> int:
	return list.filter(func(g: Control) -> bool: return g.visible).size()


func _glint(g: Control) -> bool:
	var gl: Control = g.get_node_or_null("Glint")
	return gl != null and gl.visible


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(30)
	main.start_run()
	main.traffic.enabled = false
	await _wait(3.0)
	var port: PortUI = main.hud.port
	var ex: TradeExchange = port._exchange
	TradeExchange._sets_shown = true
	ex.show_sets(false)
	var run := main.run
	# --- the trade tray
	_set_hand(_hand())
	var p := port.planet
	run.tables[p] = [_c(2, 14), _c(0, 8), _c(3, 2), _c(1, 9), _c(3, 7), _c(0, 10)]
	run._sync()
	ex.clear()
	port.refresh()
	ex.enter(TradeExchange.ENTER_TIME)
	await _wait(TradeExchange.ENTER_TIME + 0.4)
	ex.finish()
	await _wait(0.5)
	var kinds: Array = ex._draws.map(func(d: Dictionary) -> String: return String(d.kind))
	_check("tray: the best two draws", kinds == ["court", "run5"], str(kinds))
	_check("tray: two ghosts", _shown(ex._ghosts) == 2, str(_shown(ex._ghosts)))
	_check("tray: the Ace glints (the four spices)", _glint(ex._tcards[0]))
	_check("tray: the 8 glints (the run)", _glint(ex._tcards[1]))
	_check("tray: the 2 and the third draw's 7 do not", not _glint(ex._tcards[2]) and not _glint(ex._tcards[4]))
	# a ghost stands beside its fellows: the court's after the K, the run's after the last of 4-5-6-7
	var g0: Control = ex._ghosts[0]
	var k_tile: Control = ex._hcards[ex._order.find(8)] # (the K)
	_check("tray: the spices' ghost right of the K", g0.get_global_rect().position.x > k_tile.get_global_rect().position.x,
		"%.0f vs %.0f" % [g0.get_global_rect().position.x, k_tile.get_global_rect().position.x])
	_check("tray: ghosts inside the screen", ex._ghosts.all(func(g: Control) -> bool:
		return not g.visible or root.get_visible_rect().encloses(g.get_global_rect().grow(-1.0))))
	await _shot("tray")
	# taking the Ace completes the four spices: its ghost goes, the next draw shows, the Ace's glint goes with it
	await _tap(ex._tcards[0].get_global_rect().get_center())
	await _wait(0.6)
	kinds = ex._draws.map(func(d: Dictionary) -> String: return String(d.kind))
	_check("tray: taking the Ace completes it", ex.take.has(0) and not kinds.has("court") and kinds.size() == 2, str(kinds))
	_check("tray: the Ace no longer glints", not _glint(ex._tcards[0]))
	await _shot("tray_take")
	await _wait(TradeExchange.KEY_LOCK + 0.1)
	await _tap(ex._clear_b.get_global_rect().get_center())
	await _wait(0.5)
	# --- the hand in flight
	main.undock()
	await _frames(20)
	main.orbit_planet = -1
	main.orbit_body = -1
	main.orbit_star = -1
	main.set("_orbit_t", 0.0)
	main.set("_leaving", -1)
	main.set("_ride", -1)
	main.ship.sphere = false
	main.ship.basis = Basis()
	main.ship.position = Vector3(2600, 0, 5500)
	main.ship.heading = atan2(-1.0, -0.3)
	main.ship.rotation.y = main.ship.heading
	main.ship.speed = main.ship.max_speed
	main.hud.lever.set_lever(1.0)
	main.hud.show_flight()
	_set_hand(_hand())
	await _frames(30)
	await _wait(4.0) # (the line settles straight behind the ship)
	var hv: HandView = main.hud.hand_view
	var tow: CardTow = main.lanes.tow
	if tow.screen_cards.is_empty():
		_check("flight: the line is drawn", false)
	else:
		var vr := root.get_visible_rect().grow(-40.0)
		var pick: Dictionary = tow.screen_cards[tow.screen_cards.size() / 2]
		for e: Dictionary in tow.screen_cards: # (the card on screen nearest the middle: held sideways the line can swing off the edge)
			if vr.has_point(e.pos) and (not vr.has_point(pick.pos) or (e.pos as Vector2).distance_to(vr.get_center()) < (pick.pos as Vector2).distance_to(vr.get_center())):
				pick = e
		print("NEAR tap the line at %s, can open %s, state %d" % [str(pick.pos), hv.can_open(), main.state])
		await _tap(pick.pos)
		await _wait(0.6)
		_check("flight: the hand opens", hv.open)
		_check("flight: two ghosts, quiet", _shown(hv._ghosts) == 2 and not (hv._ghosts[0] as NearSets.Ghost).strong, str(_shown(hv._ghosts)))
		await _shot("flight")
		var sk := hv.get_global_transform_with_canvas() * (hv._sets_b.position + hv._sets_b.size * 0.5)
		await _tap(sk)
		await _wait(0.6)
		var names: Array = hv._labels.map(func(l: Label) -> String: return l.text)
		_check("flight: sets view names the draws", hv.sets_on and names.has("Four spices") and names.has("Straight flush"), str(names))
		_check("flight: the ghosts strong", _shown(hv._ghosts) == 2 and (hv._ghosts[0] as NearSets.Ghost).strong)
		var on_screen: bool = hv._ghosts.all(func(g: Control) -> bool:
			return not g.visible or root.get_visible_rect().encloses(g.get_global_rect().grow(-1.0)))
		_check("flight: ghosts inside the screen", on_screen)
		await _shot("flight_sets")
		# a tap on a ghost's visible strip leaves the hand open
		var gh: Control = hv._ghosts[mini(1, hv._ghosts.size() - 1)] if not hv._ghosts.is_empty() else hv
		var at := hv.get_global_transform_with_canvas() * (gh.position + Vector2(gh.size.x * 0.15, gh.size.y * 0.3))
		await _tap(at)
		await _wait(0.3)
		_check("flight: a tap on a ghost does nothing", hv.open and hv._raised < 0)
		# closing hides them
		await _tap(Vector2(root.get_visible_rect().size.x * 0.5, 40.0))
		await _wait(0.8)
		_check("flight: closed, no ghosts", not hv.open and _shown(hv._ghosts) == 0)
	# --- the swap view: a trader's row
	var lt: LaneTraders = main.run.traders
	if lt == null or lt.list.is_empty():
		_check("swap: a trader", false)
	else:
		(lt.list[0] as Dictionary).hand = [_c(3, 14), _c(2, 9), _c(0, 3)]
		(lt.list[0] as Dictionary).paid = [900, 200, 40]
		(lt.list[0] as Dictionary).cap = 7
		var sv := SwapView.open_for(main, 0, "trader", 2)
		await _wait(0.8)
		_check("swap: the Ace glints", _glint(sv._tcards[0]) and not _glint(sv._tcards[1]) and _glint(sv._tcards[2]),
			"%s %s %s" % [_glint(sv._tcards[0]), _glint(sv._tcards[1]), _glint(sv._tcards[2])])
		await _shot("swap")
		sv.close()
		await _frames(4)
	print("NEAR fails %d" % fails)
	quit()
