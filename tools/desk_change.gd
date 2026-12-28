extends SceneTree
## The change of desk (DeskSwap): the flight desk sinking as the trade desk rises when a landing or docking ends, and back
## again on leaving. Lands with real fake touches off: the landing itself is started, everything after runs as in play.
## --film: every frame of both ways into <out>/in and <out>/out (run with --fixed-fps 30). --time: the longest frames round
## the change, vsync off. --taps: presses thrown at it while it runs. --sounds: which effects play for a sale and a refusal.
## --at=<planet> or --station: where; --tab=1: leave from the shipyard page.
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x844 --fixed-fps 30 -s res://tools/desk_change.gd -- --out=<dir> --film

var out := "user://desk_change"
var at := "Ochre"
var tab := 0
var opts: PackedStringArray
var main: Main
var port: PortUI
var fails := 0


func _initialize() -> void:
	opts = OS.get_cmdline_user_args()
	for a in opts:
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--at="):
			at = a.substr(5)
		elif a.begins_with("--tab="):
			tab = int(a.substr(6))
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _secs(s: float) -> void: # (game seconds, so it holds at --fixed-fps)
	var t := 0.0
	while t < s:
		await process_frame
		t += root.get_process_delta_time()


func _ok(what: String, good: bool) -> void:
	if not good:
		fails += 1
	print("%s %s" % ["ok  " if good else "FAIL", what])


func _touch(p: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = 0
	e.position = root.get_final_transform() * p
	e.pressed = down
	Input.parse_input_event(e)


func _tap(p: Vector2) -> void:
	_touch(p, true)
	await process_frame
	await process_frame
	_touch(p, false)
	await process_frame


func _film(dir: String, frames: int) -> void:
	DirAccess.make_dir_recursive_absolute(out + "/" + dir)
	for i in frames:
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%s/f%03d.png" % [out, dir, i])
		var sw = main.hud.get("swap")
		print("FRAME %s %d state %d port %s console %s swap %s" % [dir, i, main.state, port.visible, main.hud.console.is_visible_in_tree(),
			"%.2f" % float(sw.k) if sw != null else "-"])


## Frame times (ms) for `sec`, vsync off: the five longest and when they came.
func _times(label: String, sec: float) -> void:
	var list: Array = []
	var t0 := Time.get_ticks_usec()
	var last := t0
	while Time.get_ticks_usec() - t0 < sec * 1e6:
		await process_frame
		var now := Time.get_ticks_usec()
		list.append([(now - last) / 1000.0, (now - t0) / 1e6, main.state])
		last = now
	var n := list.size()
	list.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var s := ""
	for r: Array in list.slice(0, 5):
		s += "  %.1f ms at %.2f s (%s)" % [r[0], r[1], "port" if int(r[2]) == Main.S.PORT else "flight"]
	print("TIME %s: %d frames;%s" % [label, n, s])


func _go() -> int:
	var p := -1
	if opts.has("--station"):
		for q in Data.ports():
			if Data.is_station(q):
				p = q
				break
		var so := StationDock.outpost_for(main, p)
		var pos: Vector3 = Data.station(p)["pos"]
		main.ship.position = pos + Vector3(0, 0, 90)
		main.ship.sphere = false
		main.state = Main.S.FLY
		main._scale_systems()
		await _frames(30)
		main.near_planet = p
		so = StationDock.outpost_for(main, p)
		if so.is_empty():
			print("NO STATION")
			return -1
		main.dock_near()
		return p
	for i in Data.PLANETS.size():
		if Data.planet_name(i) == at:
			p = i
	main.ship.position = Data.planet_pos(p) + Vector3(0, 0, Data.planet_radius(p) + 30.0)
	main.near_planet = p
	main.state = Main.S.FLY
	main._into_orbit(p)
	await _secs(2.5)
	main._start_land(p, 1)
	return p


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(30)
	Sound.me.tool = true
	main.start_run()
	main.traffic.enabled = false
	port = main.hud.port
	await _secs(3.0)
	main.undock()
	main.skip_land()
	await _secs(1.5)
	port.tab = tab
	main.run.gold = 1234
	for round in 2 if opts.has("--time") else 1:
		if opts.has("--time"):
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		var p: int = await _go()
		if p < 0:
			break
		if opts.has("--film"):
			while main.state != Main.S.PORT and (main._land < 0 or main._land_t < 0.97) and not (main.station_dock != null and main.station_dock.active() and main.station_dock._t > StationDock.DOCK_TIME - 0.08):
				await process_frame
			await _film("in", 48)
		elif opts.has("--time"):
			while (main._land >= 0 and main._land_t < 0.75) or (main.station_dock != null and main.station_dock.active() and main.station_dock._t < 1.6):
				await process_frame
			await _times("landing's end and entrance %d" % round, 2.2)
		else:
			while main.state != Main.S.PORT:
				await process_frame
		if opts.has("--taps"):
			await _taps()
		await _secs(1.5)
		if opts.has("--sounds"):
			await _sounds(p)
		if tab != 0:
			port._leave_b.pressed.emit()
		else:
			port._exchange._on_deny()
		if opts.has("--film"):
			await _film("out", 45)
		elif opts.has("--time"):
			await _times("leaving %d" % round, 2.0)
		else:
			await _secs(2.0)
		_ok("in flight again, the port hidden, the flight desk in place", main.state == Main.S.FLY and not port.visible
			and main.hud.console.is_visible_in_tree() and absf(main.hud.console.position.y) < 0.01)
		await _secs(2.5)
	print("DONE fails %d" % fails)
	quit()


## Presses while the desks change: none may reach either desk; after it the first tap on a key works.
func _taps() -> void:
	var con := main.hud.console
	var vs := root.get_visible_rect().size
	var n := 0
	while main.hud.swap.k < 0.8: # (over the stick, chart, fire, and where the trade desk's page keys will be)
		await _tap(Vector2(vs.x * [0.15, 0.4, 0.85, 0.5][n % 4], vs.y * 0.93))
		n += 1
	print("%d taps while the desks moved" % n)
	_ok("still docked, no box or chart opened by the sinking desk", main.state == Main.S.PORT and port.visible and not main.hud.map.visible
		and not (main.hud.viewer != null and main.hud.viewer.visible))
	_ok("the trade page still open", port.tab == 0)
	while main.hud.get("swap") != null and main.hud.swap.busy():
		await process_frame
	var hook: DeskHook = port.get_node("DeskHook")
	_ok("the flight desk is gone", not con.is_visible_in_tree())
	_ok("the trade desk is in place", absf(hook.desk.position.y) < 0.01)
	if not Data.is_station(port.planet):
		var k := hook.desk.get_global_transform() * hook.desk.symbol_at("KeyYard")
		await _tap(k)
		await _frames(2)
		_ok("the shipyard key works at once", port.tab == 1)
		await _tap(hook.desk.get_global_transform() * hook.desk.symbol_at("KeyTrade") + Vector2(0, 14))
		await _frames(2)
		_ok("and the trade key", port.tab == 0)


func _sounds(p: int) -> void:
	var ex := port._exchange
	var hook: DeskHook = port.get_node("DeskHook")
	Sound.me.trace = true
	Sound.me.muted = false # (in this run only: not saved)
	Sound.me._unlocked = true
	Sound.me._apply()
	main.run.hand.append(Cards.make(1, 4))
	main.run.hand_from.append([-1, 0, 10])
	ex.refresh()
	await _frames(3)
	print("SALE")
	ex.deal_cards([main.run.hand.size() - 1])
	await _secs(1.0)
	var g0 := main.run.gold
	print("  can accept %s" % (not ex._ok_b.disabled))
	await _tap(hook.desk.get_global_transform() * hook.desk.symbol_at("KeyAccept"))
	await _secs(1.5)
	_ok("the sale went through", main.run.gold > g0)
	print("REFUSED")
	main.run.gold = 0
	ex.take.append(0)
	ex.refresh()
	ex._requote(false)
	await _secs(1.0)
	print("  can accept %s, why %s" % [not ex._ok_b.disabled, ex._q.get("why", "")])
	await _tap(hook.desk.get_global_transform() * hook.desk.symbol_at("KeyAccept"))
	await _secs(1.0)
	_ok("nothing bought", main.run.gold == 0)
	print("END SOUNDS")
	ex.clear()
	main.run.gold = 1234
	await _secs(0.8)
