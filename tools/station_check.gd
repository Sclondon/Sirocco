extends SceneTree
## The wheel stations in play (Lanes' outposts, StationWheel): one capital station of each dress and a waystation,
## seen from far, middle and docking distance on the bay side, with their kind, drawn size and the rules checked
## (docking reaches 70 past the rim, the push keeps ships outside it).
##   --change   frames of a live change of hands at docking distance (for a short film)
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x844 -s res://tools/station_check.gd -- --out=<dir> [--change]

var out := "user://station_check"
var change := false
var main
var fails := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a == "--change":
			change = true
	DirAccess.make_dir_recursive_absolute(out)
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, n])


func _check(what: String, ok: bool, note := "") -> void:
	print("CHECK %-28s %s %s" % [what, "ok" if ok else "FAIL", note])
	if not ok:
		fails += 1


func _place(p: Vector3, f: Vector3) -> void:
	main.orbit_planet = -1
	main.ship.sphere = false
	main.ship.basis = Basis()
	main.ship.position = p
	main.ship.heading = atan2(-f.x, -f.z)
	main.ship.rotation.y = main.ship.heading
	main.ship.speed = 0.0
	main._follow_cam(1.0, true)


## Where the bay looks out (the wheel's -Z, flat).
func _bay(o: Dictionary) -> Vector3:
	var w: Node3D = o["wheel"]
	var z := -w.global_transform.basis.z
	z.y = 0.0
	return z.normalized()


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(5)
	main.start_run()
	main.undock()
	main.traffic.enabled = false
	await _frames(5)
	var lanes: Lanes = main.lanes
	# one capital station per dress, and the first waystation
	var pick := {}
	var way := {}
	var count := {"single": 0, "double": 0}
	for o: Dictionary in lanes.outposts:
		if not o.has("wheel"):
			continue
		var w: StationWheel = o["wheel"]
		if o["kind"] == "station":
			count[w.kind] += 1
			var s := int(o["sys"])
			var want := "double" if lanes._great_station(s) else "single"
			_check("kind %s" % Data.system_name(s), w.kind == want, w.kind)
			_check("dress %s" % Data.system_name(s), w.side == StationWheel.side_of(lanes._palette(s)), w.side)
			if not pick.has(w.side):
				pick[w.side] = o
		elif way.is_empty():
			way = o
	print("STATIONS single ", count["single"], " double ", count["double"])
	_check("a waystation", not way.is_empty())
	if change:
		await _film(pick.get("vael", pick.values()[0]))
		print("FAILS %d" % fails)
		quit()
		return
	var list: Array = []
	for side in StationWheel.SIDES:
		if pick.has(side):
			list.append([side, pick[side]])
	if not way.is_empty():
		list.append(["waystation", way])
	for row in list:
		var o: Dictionary = row[1]
		var sp: Vector3 = o["pos"]
		var rim := float(o["rim"])
		var bay := _bay(o)
		# docking reaches 70 past the rim, and only there
		if int(o.get("port", -1)) >= 0: # (a station is its own port since c9b1ac9: Data.station)
			_check("dock in %s" % row[0], lanes.dock_market(sp + bay * (rim + 60.0)) == int(o["port"]))
			_check("no dock far %s" % row[0], lanes.dock_market(sp + bay * (rim + 90.0)) != int(o["port"]))
		# the push keeps a ship outside the rim
		main.ship.sphere = false
		main.orbit_planet = -1
		main.ship.position = sp + bay * (rim * 0.5)
		lanes.push(main.ship, 0.0)
		var dd := Vector2(main.ship.position.x - sp.x, main.ship.position.z - sp.z).length()
		_check("push %s" % row[0], dd >= rim - 0.01, "%.1f of rim %.1f" % [dd, rim])
		for d in [1100.0, 450.0, rim + 55.0]:
			_place(sp + bay * d, -bay)
			await _frames(25)
			var n: Node3D = o["node"]
			print("STATION %s d=%d drawn rim %.1f (true %.1f)" % [row[0], int(d), rim * n.scale.x, rim])
			await _shot("%s_%s" % [row[0], ["far", "mid", "dock"][[1100.0, 450.0, rim + 55.0].find(d)]])
	print("FAILS %d" % fails)
	quit()


## A change of hands at docking distance: frames every 3rd frame through lights out and on (run with --fixed-fps 30).
func _film(o: Dictionary) -> void:
	var sp: Vector3 = o["pos"]
	var bay := _bay(o)
	_place(sp + bay * (float(o["rim"]) + 75.0) + Vector3(0, 0, 0), -bay)
	await _frames(40)
	var w: StationWheel = o["wheel"]
	var to := "karst" if w.side != "karst" else "nacre"
	var k := 0
	for i in 150:
		if i == 30:
			w.dress(to)
		if i % 3 == 0:
			await _shot("change_%03d" % k)
			k += 1
		else:
			await process_frame
	_check("changed to " + to, w.side == to)
