extends SceneTree
## The wheel stations (scripts/station_wheel.gd) in the game's own light, before they are hooked into Lanes: a
## capital's station model is swapped for a wheel in place (so the outposts' shrink still applies), and stills taken.
##   --pair    the single in one dress beside the double, close (default)
##   --range   the chase camera at far, middle and docking distance from the single and the double
##   --dresses every dress on the single, close
##   --change  a live change of dress, frames through lights out and on
##   --emblems each side's logo on the crest near, at docking, middling and far, one sheet (--fig=N the mip level
##             the figure takes over from, StationWheel.emblem_fig_from)
## "$G" --path . --audio-driver Dummy --fixed-fps 30 --position 400,1500 --resolution 430x900 -s res://tools/wheel_shots.gd -- --out=<dir> [--side=ossuren] [--at=ossuren]

var out := "user://wheel_shots"
var side := "ossuren"
var at := "karst"     # whose capital to stand them by (its system's light)
var mode := "pair"
var main
var wheels: Array[StationWheel] = []


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--side="):
			side = a.substr(7)
		elif a.begins_with("--at="):
			at = a.substr(5)
		elif a.begins_with("--fig="):
			StationWheel.emblem_fig_from = int(a.substr(6))
		elif a.begins_with("--"):
			mode = a.substr(2)
	DirAccess.make_dir_recursive_absolute(out)
	_run()


func _process(delta: float) -> bool:
	for w in wheels:
		if is_instance_valid(w):
			w.spin(delta)
	return false


func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, n])
	print("SHOT ", n)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _place(p: Vector3, f: Vector3) -> void:
	main.orbit_planet = -1
	main.ship.sphere = false
	main.ship.basis = Basis()
	main.ship.position = p
	main.ship.heading = atan2(-f.x, -f.z)
	main.ship.rotation.y = main.ship.heading
	main.ship.speed = 0.0
	main.hud.lever.set_lever(0.0)
	main._follow_cam(1.0, true)


## Swap the outpost's model for a wheel; returns the wheel.
func _wheel_into(o: Dictionary, kind: String, s: String) -> StationWheel:
	var n: Node3D = o["node"]
	for c in n.get_children():
		c.visible = false
	var w := StationWheel.make(kind, s)
	n.add_child(w)
	o["spin"] = 0.0
	n.rotation = Vector3.ZERO
	wheels.append(w)
	return w


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(5)
	main.start_run()
	main.undock()
	main.traffic.enabled = false
	var lanes: Lanes = main.lanes
	var o := {}
	for x in lanes.outposts:
		if x["kind"] == "station" and lanes._palette(int(x["sys"])) == at:
			o = x
			break
	if o.is_empty():
		for x in lanes.outposts:
			if x["kind"] == "station":
				o = x
				break
	var sp: Vector3 = o["pos"]
	print("AT ", Data.SYSTEMS[int(o["sys"])]["name"], " ", sp)
	# the star's way, so shots are taken from the lit side
	var sun := (Data.system_pos(int(o["sys"])) - sp)
	sun.y = 0.0
	sun = sun.normalized()
	var w := _wheel_into(o, "single", side)
	match mode:
		"pair":
			var d := StationWheel.make("double", side)
			lanes.add_child(d)
			wheels.append(d)
			# the camera looks across the sun's rays (light raking from one side), the pair side by side before it
			var view := sun.rotated(Vector3.UP, 1.05)
			var side_v := view.cross(Vector3.UP).normalized()
			d.position = sp - side_v * 72.0
			var mid := sp - side_v * 36.0
			for x in [o["node"], d]:
				(x as Node3D).look_at((x as Node3D).global_position + view.rotated(Vector3.UP, -0.55), Vector3.UP)
			_place(mid + view * 140.0, -view)
			await _frames(30)
			main.set_process(false)
			main.ship.visible = false
			var shots := [[view * 118.0 + Vector3(0, 30, 0), mid], [view.rotated(Vector3.UP, -2.3) * 118.0 + Vector3(0, 40, 0), mid],
				[sp - mid + view.rotated(Vector3.UP, -0.4) * 44.0 + Vector3(0, 9, 0), sp]]
			for k in shots.size():
				main.cam.global_position = mid + shots[k][0]
				main.cam.look_at(shots[k][1], Vector3.UP)
				await _frames(4)
				await _shot("pair_%s_%d" % [side, k])
		"compare":
			# beside the player's carrier and a house ship, at docking distance and so far off the station is ~40 px
			var hs: Node3D = Models.house_ship(String(Data.HOUSE_SHIPS["Vael"]["model"] if side == "vael" else Data.HOUSE_SHIPS.values()[0]["model"]))
			lanes.add_child(hs)
			var view := sun.rotated(Vector3.UP, 0.75)
			(o["node"] as Node3D).look_at(sp + view.rotated(Vector3.UP, -0.5), Vector3.UP)
			var side_v := view.cross(Vector3.UP).normalized()
			hs.position = sp + view * 34.0 + side_v * 22.0 + Vector3(0, 3, 0)
			hs.look_at(hs.position - side_v, Vector3.UP)
			var dk := sp + view * 48.0
			_place(dk, (sp - dk).normalized())
			await _frames(40)
			await _shot("cmp_dock_%s" % side)
			for d in [260.0, 700.0]:
				var far: Vector3 = sp + view * float(d)
				_place(far, (sp - far).normalized())
				hs.position = sp + view * 34.0 + side_v * 22.0
				await _frames(40)
				await _shot("cmp_far%d_%s" % [int(d), side])
		"dresses":
			_place(sp + sun * 90.0, -sun)
			await _frames(30)
			main.set_process(false)
			main.ship.visible = false
			(o["node"] as Node3D).look_at(sp + sun.rotated(Vector3.UP, 0.9), Vector3.UP)
			for s in StationWheel.SIDES:
				w.dress(s, false)
				main.cam.global_position = sp + sun.rotated(Vector3.UP, 0.3) * 62.0 + Vector3(0, 20, 0)
				main.cam.look_at(sp, Vector3.UP)
				await _frames(3)
				await _shot("dress_%s" % s)
		"range":
			for kind in ["single", "double"]:
				if kind == "double":
					w.queue_free()
					wheels.erase(w)
					w = _wheel_into(o, "double", side)
				(o["node"] as Node3D).look_at(sp + sun.rotated(Vector3.UP, 0.7), Vector3.UP)
				var rim := w.radius()
				for r in [["far", 700.0], ["mid", 240.0], ["dock", 45.0]]:
					var dir := sun.rotated(Vector3.UP, 0.5)
					var p := sp + dir * (rim + float(r[1]))
					_place(p, (sp - p).normalized())
					await _frames(20)
					await _shot("%s_%s_%s" % [kind, r[0], side])
		"emblems":
			# each side's logo on the crest (Corith on the double, a neutral waystation-style single), near, at docking
			# distance and far, the camera on the ship's place (so the outposts' shrink applies), one sheet
			var sheet := Image.create(6 * 240, 5 * 240, false, Image.FORMAT_RGBA8)
			var col := 0
			for s in ["ossuren", "vael", "karst", "nacre", "corith", "neutral"]:
				w.queue_free()
				wheels.erase(w)
				w = _wheel_into(o, "double" if s == "corith" else "single", s)
				(o["node"] as Node3D).look_at(sp + sun.rotated(Vector3.UP, 0.4), Vector3.UP)
				await _frames(2)
				var em := w.find_child("Emblem", true, false) as Node3D
				var ec: Vector3 = em.global_position if em != null else sp
				var en: Vector3 = em.global_basis.z.normalized() if em != null else -sun
				var row := 0
				for r in [["near", 16.0 * w.radius() / 15.0], ["dock", w.radius() + 60.0], ["mid", 250.0], ["far", 600.0]]:
					var dir := en.rotated(Vector3.UP, 0.35)
					var cp: Vector3 = ec + dir * float(r[1]) + Vector3(0, float(r[1]) * 0.15, 0)
					_place(Vector3(cp.x, 0, cp.z), -dir)
					main.ship.visible = false
					await _frames(3)
					main.set_process(false)
					main.cam.global_position = cp
					main.cam.look_at(ec, Vector3.UP)
					await _frames(6)
					await _shot("emb_%s_%s" % [s, r[0]])
					var img := root.get_texture().get_image()
					img.convert(Image.FORMAT_RGBA8)
					var c := img.get_size() / 2   # (the camera looks at the emblem)
					var px := 0.0
					if em != null:
						px = (main.cam.unproject_position(ec + em.global_basis.x * StationWheel.EMBLEM_SIZE * 0.5)
								- main.cam.unproject_position(ec - em.global_basis.x * StationWheel.EMBLEM_SIZE * 0.5)).length()
					print("EMB %s %s %.1f px" % [s, r[0], px])
					var crop := img.get_region(Rect2i(c.x - 120, c.y - 120, 240, 240))
					sheet.blit_rect(crop, Rect2i(0, 0, 240, 240), Vector2i(col * 240, row * 240))
					if r[0] == "dock":   # and the same 3x, pixels kept, to judge what reads
						var z := img.get_region(Rect2i(c.x - 40, c.y - 40, 80, 80))
						z.resize(240, 240, Image.INTERPOLATE_NEAREST)
						row += 1
						sheet.blit_rect(z, Rect2i(0, 0, 240, 240), Vector2i(col * 240, row * 240))
					main.set_process(true)
					row += 1
				col += 1
			sheet.save_png("%s/emblems_sheet.png" % out)
			print("SHEET ", out)
		"change":
			_place(sp + sun * 90.0, -sun)
			await _frames(30)
			main.set_process(false)
			main.ship.visible = false
			(o["node"] as Node3D).look_at(sp + sun.rotated(Vector3.UP, 0.9), Vector3.UP)
			main.cam.global_position = sp + sun.rotated(Vector3.UP, 0.3) * 62.0 + Vector3(0, 20, 0)
			main.cam.look_at(sp, Vector3.UP)
			await _frames(3)
			w.dress("vael" if side != "vael" else "karst")
			for i in 8:
				await _frames(4)
				await _shot("change_%d" % i)
	quit()
