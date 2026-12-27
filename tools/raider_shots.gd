extends SceneTree
## The pirates' ship in a real fight in open space (scripts/ship_rig.gd): a band of two comes at a ship flying straight.
## Every 2nd frame from a camera riding close in front of the raider on its run (near/), or from the game's own camera
## (--play). Prints RAIDER lines: the channels, draws.
## "$G" --path . --audio-driver Dummy --fixed-fps 60 --position 400,1500 --resolution 640x480 -s res://tools/raider_shots.gd -- --out=<dir> [--play] [--secs=9] [--old-ships]
## --model=house:corith a patrol of that design turned on you instead (Lanes.warship), --every=N a picture every N frames

var out := "user://raider"
var play := false
var secs := 9.0
var model := ""
var every := 2
var big := 1.0 # how much bigger than the pirates' ship
var main: Main
var eye: Camera3D
var star: Pirate


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a == "--play":
			play = true
		elif a.begins_with("--model="):
			model = a.substr(8)
		elif a.begins_with("--every="):
			every = int(a.substr(8))
		elif a.begins_with("--secs="):
			secs = float(a.substr(7))
	DirAccess.make_dir_recursive_absolute(out)
	_run()


func _look() -> void:
	if not is_instance_valid(star):
		return
	eye.make_current()
	var b := star.global_transform.orthonormalized()
	var k := star.global_transform.basis.x.length() * big
	# (its side when it is far, closing on its face as it comes)
	eye.global_position = b * (Vector3(6.2, 2.6, -9.5) * k)
	eye.look_at(b * (Vector3(0, -0.1, -0.6) * k), Vector3.UP)
	eye.near = 0.1


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	for i in 5:
		await process_frame
	main.start_run()
	main.undock()
	main.traffic.enabled = false
	for i in 100:
		await process_frame
	var spot := Vector3(-3200, 0, 2600)
	var pir: Piracy = main.lanes.piracy
	for k in 400:
		var a := k * 2.399
		var p := Vector3(cos(a), 0.0, sin(a)) * (2500.0 + k * 9.0)
		if pir._body_near(p) == Vector3.INF and main.traffic._clear(p, 900.0):
			spot = p
			break
	main.orbit_planet = -1
	main.ship.sphere = false
	main.ship.basis = Basis()
	main.ship.position = spot
	main.ship.heading = 0.6
	main.ship.rotation.y = 0.6
	main._follow_cam(1.0, true)
	main.hud.stick.value = Vector2(0, 0.45)
	main.run.shield = 9999.0
	for i in 60:
		await process_frame
	for j in 2:
		var pr: Pirate
		if model == "":
			pr = Pirate.new()
			pr.setup(Models.fleet(Data.PIRATE_MODEL))
		else:
			pr = main.lanes.warship(model, Lanes.HOUSE_GLOW.get(model.substr(6).capitalize(), Color.WHITE))
			var bs := Main._model_box(pr.model).size
			big = maxf(bs.x, bs.z) / 8.0
		pr.position = main.ship.position + main.ship.forward() * 330.0 + main.ship.right() * (60.0 - 130.0 * j)
		pr.heading = main.ship.heading + PI
		pr.hp = 9999.0
		main.add_child(pr)
		main.pirates.append(pr)
		if j == 0:
			star = pr
	if not play:
		eye = Camera3D.new()
		root.add_child(eye)
		eye.fov = 40
		eye.far = main.cam.far
		eye.cull_mask = main.cam.cull_mask
		main.hud.visible = false
		main.galaxy.lens._layer.visible = false
		RenderingServer.frame_pre_draw.connect(_look)
	var n := 0
	var kick := 0.0
	for i in int(secs * 60.0):
		main.run.shield = 9999.0
		await process_frame
		if not play:
			var ro: Dictionary = main.lanes.piracy.fight._roles.get(star, {})
			if String(ro.get("state", "")) == "wait":
				for q: Pirate in main.pirates:
					if String(main.lanes.piracy.fight._roles.get(q, {}).get("state", "")) == "run":
						star = q
		if is_instance_valid(star) and star.model.has_node("Rig"):
			kick = maxf(kick, star.model.get_node("Rig")._s.recoil[0])
		if i % every == 0:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/f%04d.png" % [out, n])
			n += 1
		if i % 60 == 0 and is_instance_valid(star) and star.model.has_node("Rig"):
			var r: ShipRig = star.model.get_node("Rig")
			print("RAIDER %.1f s attack %.2f recoil %.2f draws %d" % [i / 60.0, r._s.attack[0], r._s.recoil[0],
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
	print("RAIDER done ", n, " biggest kick ", kick)
	quit()
