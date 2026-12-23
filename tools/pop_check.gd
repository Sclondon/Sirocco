extends SceneTree
## Ships popping in and out (the user, 2026-12-22: "ships often pop in an out of existence, they should instead just
## shrink when they get too far away"). Flies a run and, every frame, works out how many pixels each other ship
## covers on screen (its model or its speck, whichever is bigger): lane ships, pirates (roaming, met, leaving),
## traders, wrecks, fighters. A POP is a ship on screen that goes from more than LIMIT px to nothing (or the other
## way) in one frame. Legs: along a busy lane out of the home system, a fold, a fight and the pirates paid off, the
## Barge's fighters out and then a fold. Prints the pops of each leg and a total.
## "$G" --path . --audio-driver Dummy --fixed-fps 60 --position 400,1500 --resolution 390x844 -s res://tools/pop_check.gd
##   -- [--sheet=<dir>]   (with --sheet: also frames of one lane ship arriving and leaving, then quits)

const LIMIT := 3.0

var main
var prev := {} # key -> px, on screen last frame
var pops := 0
var leg_pops := 0
var sheet := ""
var _ids := 0
var _skip := 3 # frames not compared (after the tool moves the ship or makes ships on purpose)
var kills := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--sheet="):
			sheet = a.substr(8)
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame
		_measure()


func _px(p: Vector3, r: float) -> float:
	var cam: Camera3D = main.cam
	if cam.is_position_behind(p):
		return -1.0
	var a := cam.unproject_position(p)
	var vp: Vector2 = root.get_visible_rect().size
	if a.x < 0.0 or a.y < 0.0 or a.x > vp.x or a.y > vp.y:
		return -1.0
	var b := cam.unproject_position(p + cam.global_transform.basis.x * r)
	return (b - a).length() * 2.0


func _put(cur: Dictionary, key: String, p: Vector3, r: float, kind: String) -> void:
	var px := _px(p, r)
	if px < 0.0:
		cur[key] = [-1.0, kind, p]
		return
	if cur.has(key) and float(cur[key][0]) >= px:
		return
	cur[key] = [px, kind, p]


func _measure() -> void:
	if main.state != Main.S.FLY and main.state != Main.S.POPUP:
		prev.clear()
		return
	var cur := {}
	var lanes: Lanes = main.lanes
	# lane ships: model and speck together, one key per ship
	for b in lanes._buckets.values():
		var buf: PackedFloat32Array = b["buf"]
		var list: Array = b["list"]
		for j in list.size():
			var m: Dictionary = list[j][1]
			if not m.has("_key"):
				_ids += 1
				m["_key"] = "lane%d" % _ids
			var key: String = m["_key"]
			var sz := buf[j * 12]
			var p := Vector3(buf[j * 12 + 3], buf[j * 12 + 7], buf[j * 12 + 11])
			var gg: Dictionary = list[j][0]
			var info := " %s on %s %.0f/%.0f near %s dock %.2f" % [gg["kind"], lanes.routes[gg["route"]]["kind"], gg["d"], lanes.routes[gg["route"]]["len"], gg["near"], float(m.get("dock", 1.0))]
			if sz > 0.0:
				_put(cur, key, p, sz * 0.3, "lane speck" + info + (" far-lead r%.2f" % lanes._reach if not list[j][0]["near"] else " r%.2f" % lanes._reach))
			var n: Node3D = m["node"]
			if n != null and n.visible and bool(n.get_meta("thru", false)):
				cur[key] = [-1.0, "lane model through a gate", n.global_position] # (drawn for the portal's view only)
			elif n != null and n.visible:
				_put(cur, key, n.global_position, 4.0 * n.scale.x, "lane model")
			if not cur.has(key):
				var at: Vector3 = m.get("dp", m["pos"])
				_put(cur, key, at, 0.0, "lane none" + info)
	var ships: Array = []
	for g in main.traffic.groups:
		ships.append_array(g["ships"])
	ships.append_array(main.pirates)
	for o in main.traffic._going:
		ships.append(o["node"])
	for p in ships:
		if not is_instance_valid(p):
			continue
		var key := "pirate%d" % p.get_instance_id()
		var bcn := p.get_node_or_null("Beacon") as Node3D
		var got := false
		if bcn != null and bcn.visible and p.visible:
			_put(cur, key, p.global_position, bcn.scale.x * 0.3, "pirate speck")
			got = true
		if p.model != null and p.model.visible and p.visible and p.model.scale.x > 0.002:
			_put(cur, key, p.global_position, 4.0 * p.model.scale.x, "pirate model")
			got = true
		if not got:
			_put(cur, key, p.global_position, 0.0, "pirate none")
	for d in main.derelicts:
		_put(cur, "wreck%d" % d.get_instance_id(), d.global_position, 2.5 * d.scale.x if d.visible else 0.0, "wreck")
	for f in main.wing.out:
		var n: Node3D = f["node"]
		_put(cur, "ftr%d" % n.get_instance_id(), n.global_position, 2.0 * n.scale.x if n.visible else 0.0, "fighter")
	for o in main.wing._going:
		var n: Node3D = o["node"]
		if is_instance_valid(n):
			_put(cur, "ftr%d" % n.get_instance_id(), n.global_position, 2.0 * n.scale.x, "fighter")
	if _skip > 0:
		_skip -= 1
		for key in cur.keys():
			_seen[key] = true
		prev.clear()
		for key in cur.keys():
			if float(cur[key][0]) >= 0.0:
				prev[key] = cur[key]
		return
	# compare: a ship on screen both frames that jumps between nothing and more than LIMIT px, or one that was
	# drawn and is gone (freed) while still on screen
	for key in prev.keys():
		var was: float = prev[key][0]
		if not cur.has(key):
			if was > LIMIT and key.begins_with("pirate") and String(prev[key][1]) == "pirate model":
				kills += 1 # (shot down: it explodes, as it should)
			elif was > LIMIT:
				_pop("out (freed)", key, was, 0.0, prev[key])
			continue
		var now: float = cur[key][0]
		if now < 0.0:
			continue # gone off screen
		if (was > LIMIT and now == 0.0) or (was == 0.0 and now > LIMIT):
			_pop("out" if now == 0.0 else "in", key, was, now, [now, String(prev[key][1]) + " then " + String(cur[key][1]), prev[key][2]])
	for key in cur.keys():
		if not prev.has(key) and float(cur[key][0]) > LIMIT and _seen.has(key) == false:
			_pop("in (new)", key, 0.0, cur[key][0], cur[key])
	for key in cur.keys():
		_seen[key] = true
	prev.clear()
	for key in cur.keys():
		if float(cur[key][0]) >= 0.0:
			prev[key] = cur[key]


var _seen := {}


func _pop(how: String, key: String, was: float, now: float, e: Array) -> void:
	pops += 1
	leg_pops += 1
	if pops <= 40:
		var p: Vector3 = e[2]
		print("POP %s %s (%s) %.1f -> %.1f px, %.0f m from the ship" % [how, key, e[1], was, now,
			p.distance_to(main.ship.position)])


func _leg(name: String) -> void:
	print("LEG %s: %d pops" % [name, leg_pops])
	leg_pops = 0


func _place(pos: Vector3, f: Vector3) -> void:
	main.orbit_planet = -1
	main.ship.sphere = false
	main.ship.basis = Basis()
	main.ship.position = pos
	main.ship.heading = atan2(-f.x, -f.z)
	main.ship.rotation.y = main.ship.heading
	main._follow_cam(1.0, true)
	prev.clear()
	_skip = 2


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	for i in 10:
		await process_frame
	main.start_run()
	for h in Data.HULLS.size():
		if Data.HULLS[h]["name"] == "Barge":
			main.run.gold += main.run.hull_cost(h) + 100
			main.buy_hull(h)
	main.undock()
	await _frames(10)
	main.leave_orbit()
	main.hud.stick.value = Vector2(0, 1)
	await _frames(150)
	# the busiest lane out of the home system: start beside its capital, fly along it
	var lanes: Lanes = main.lanes
	var home := Data.planet_system(0)
	var best := -1
	var most := -1
	for ri in lanes.routes.size():
		var r: Dictionary = lanes.routes[ri]
		if r["kind"] != "lane" or int(r["layer"]) != Data.current_layer:
			continue
		var n := 0
		for g in lanes.groups:
			if int(g["route"]) == ri:
				n += 1
		if int(r["sys"]) == home:
			n += 10
		if n > most:
			most = n
			best = ri
	var r: Dictionary = lanes.routes[best]
	var pts: Array[Vector3] = r["pts"]
	if sheet != "":
		await _sheet(r)
		quit()
		return
	var a: Vector3 = lanes._at(r, 260.0)[0]
	var f: Vector3 = lanes._at(r, 260.0)[1]
	_place(a + Vector3(-f.z, 0, f.x) * 40.0, f)
	main.wing.launch()
	await _frames(1500)
	_leg("lane at cruise, fighters out")
	main.wing.recall()
	await _frames(240)
	_leg("fighters home")
	main.fold.toggle()
	await _frames(600)
	main.fold.toggle()
	await _frames(200)
	_leg("fold along the lane and out")
	# a fight, then the pirates paid off
	main.traffic.dev_spawn(0)
	_skip = 3 # (the dev key makes them close by on purpose)
	await _frames(5)
	main._resume()
	_skip = 2
	main.wing.launch()
	await _frames(400)
	_leg("fight, fighters out")
	for p in main.pirates:
		p.leaving = true
	await _frames(600)
	_leg("pirates leave")
	main.fold.toggle()
	await _frames(300)
	_leg("fold with fighters out (stowed)")
	main.fold.toggle()
	await _frames(120)
	# a wreck salvaged
	main.traffic.dev_spawn(1)
	_skip = 3
	main.hud.stick.value = Vector2(0, 0.6)
	await _frames(400)
	_leg("wreck")
	print("POPS TOTAL ", pops, "  (pirates shot down near: ", kills, ")")
	quit()


## Frames of one lane ship arriving (coming at the ship from far off) and leaving (flying away).
func _sheet(r: Dictionary) -> void:
	var lanes: Lanes = main.lanes
	DirAccess.make_dir_recursive_absolute(sheet)
	main.traffic.enabled = false
	main.traffic.clear()
	# a group on this route: park 60 m off its way, 950 m ahead of it, and turn to keep it in view as it comes and goes
	var g: Dictionary = {}
	var best := INF
	for gg in lanes.groups:
		var rr: Dictionary = lanes.routes[gg["route"]]
		if rr["kind"] != "lane" or gg["kind"] != "convoy" or gg["chase"] != null or int(gg["layer"]) != Data.current_layer:
			continue
		var mid := absf(float(gg["d"]) / float(rr["len"]) - 0.35) # (early on its lane, so it has the lane ahead of it)
		if float(rr["len"]) > 2500.0 and mid < best:
			best = mid
			g = gg
	var ahead: float = float(g["d"]) + float(g["dir"]) * 900.0
	var at2: Array = lanes._at(lanes.routes[g["route"]], ahead)
	var gf: Vector3 = (at2[1] as Vector3) * float(g["dir"])
	var spot: Vector3 = (at2[0] as Vector3) + Vector3(-gf.z, 0, gf.x) * 70.0
	main.hud.stick.value = Vector2.ZERO
	_place(spot, -gf)
	main.ship.speed = 0.0
	var m: Dictionary = g["members"][0]
	var k := 0
	for shot in 90:
		await _frames(50)
		var at: Vector3 = m.get("dp", m["pos"])
		var to: Vector3 = at - main.ship.position
		main.ship.heading = atan2(-to.x, -to.z) - 0.12 # (a little off, so the carrier doesn't hide it)
		main.ship.rotation.y = main.ship.heading
		main._follow_cam(1.0, true)
		await process_frame
		await RenderingServer.frame_post_draw
		var d := at.distance_to(main.ship.position)
		if root.get_camera_3d().is_position_behind(at):
			print("behind ", d)
			continue
		var sp: Vector2 = root.get_camera_3d().unproject_position(at)
		print("at ", sp, " ", d)
		var img := root.get_texture().get_image()
		var box := Rect2i(Vector2i.ZERO, img.get_size()) # (the whole frame: the sheet is cropped afterwards)
		if shot == 25:
			img.save_png("%s/full_%dm.png" % [sheet, int(d)])
			var nn: Node3D = m["node"]
			if nn != null:
				print("NODE at ", nn.global_position, " dp ", at, " vis ", nn.is_visible_in_tree(), " scale ", nn.scale, " sp ", sp, " layers ", (nn.find_children("*", "VisualInstance3D", true, false)[0] as VisualInstance3D).layers, " parent ", nn.get_parent())
			print("node ", m["node"], " near ", g["near"], " lf ", g.get("lf"), " ke ", g.get("ke"), " dock ", m.get("dock"), " cap ", m.get("cap"), " kind ", g["kind"], " model ", m["model"])
		img.get_region(box).save_png("%s/f%02d_%04dm.png" % [sheet, k, int(d)])
		k += 1
	print("SHEET pops during it: ", pops)
