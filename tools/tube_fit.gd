extends "res://tools/toll_check.gd"
## Does each hull with moving parts fit a highliner's tube, parts at rest and spread as in a fold (ShipRig.show)? Flies
## each through the clearest one and measures, every frame inside it, the farthest any point of the ship as drawn is
## from the tube's axis against the bore. CHECK lines; a still from the chase camera halfway in.
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x844 --fixed-fps 60 -s res://tools/tube_fit.gd -- --out=<dir> [--hulls=Mantle,Regent]


## The farthest point of the ship's meshes from the gate's axis.
func _reach() -> float:
	var g: Dictionary = main.gates.gates[gi]
	var ax: Vector3 = g["axis"]
	var r := 0.0
	for mi: MeshInstance3D in main.ship.model.find_children("*", "MeshInstance3D", true, false):
		if not mi.is_visible_in_tree() or mi.mesh == null or main.ship.glow.is_ancestor_of(mi):
			continue
		var t := mi.global_transform
		for v: Vector3 in _verts(mi.mesh):
			var d: Vector3 = t * v - (g["pos"] as Vector3)
			r = maxf(r, (d - ax * d.dot(ax)).length())
	return r


var _seen := {}


func _verts(m: Mesh) -> PackedVector3Array:
	if not _seen.has(m):
		_seen[m] = m.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	return _seen[m]


func _run() -> void:
	var hulls := ["Mantle", "Regent", "Barge"]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--hulls="):
			hulls = Array(a.substr(8).split(","))
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	for i in 5:
		await process_frame
	main.start_run()
	main.undock()
	main.traffic.enabled = false
	main.traffic.clear()
	main.run.bribes_made = 99
	main.hud.lever.set_lever(1.0)
	for i in 400:
		if main._land < 0:
			break
		await process_frame
	for i in 3:
		await process_frame
	gi = _clearest_gate()
	main.gates.ships[gi >> 1]["until"] = 9999.0
	for h: String in hulls:
		main.run.kind = Data.hull_index(h)
		main.refit_ship()
		for spread: float in [0.0, 1.0]:
			ShipRig.show = {"fold": spread}
			main.run.gold = 5000
			await _away()
			_line_up(300.0)
			for i in 60: # (the parts come to their places)
				await process_frame
			_line_up(60.0)
			var worst := 0.0
			var through := false
			for i in 900:
				var was: Vector3 = main.ship.position
				await process_frame
				if main.state == Main.S.POPUP:
					main.talk.choose(0, true)
					continue
				if main.ship.position.distance_to(was) > 600.0:
					through = true
					break
				var along: float = main.gates._rel(gi, main.ship.position)[0]
				if absf(along) < Gates.HALF and i % 6 == 0:
					worst = maxf(worst, _reach())
				if i == 150:
					await _shot("%s_%d" % [h.to_lower(), int(spread)])
			_check("%s %s" % [h, "spread" if spread > 0.0 else "at rest"], through and worst < Gates.BORE, "through %s, reaches %.1f of the bore's %.1f" % [through, worst, Gates.BORE])
	ShipRig.show = {}
	print("TUBE fails ", fails)
	quit()
