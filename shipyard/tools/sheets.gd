extends SceneTree
## Picture sheets and joint checks for the shipyard (Claude's check tool, not part of the game).
##   godot --audio-driver Dummy --path . --position 400,1500 --resolution 800x800 -s res://shipyard/tools/sheets.gd -- --out=<dir>
## Writes <out>/parts_sheet.png (every part, three-quarter view), parts_sides.png (each part front, left, back,
## top, below), ships_sheet.png (each example ship from three sides), and prints, per example ship, the joints
## (gap between plug and socket, how square they meet) and any part pokes into another (points of one part's skin
## that lie inside another part's skin, away from their shared collar).

const Parts := preload("res://shipyard/scripts/parts.gd")
const ShipPlan := preload("res://shipyard/scripts/ship_plan.gd")

var cam: Camera3D
var holder: Node3D
var out_dir := "user://"


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.substr(6)
	_run.call_deferred()


func _run() -> void:
	var w := Node3D.new()
	root.add_child(w)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.09, 0.085, 0.09)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.35, 0.34, 0.33)
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	w.add_child(we)
	var B := load("res://shipyard/scripts/builder.gd")
	B._lights(w)
	cam = Camera3D.new()
	cam.fov = 30.0
	w.add_child(cam)
	holder = Node3D.new()
	w.add_child(holder)
	await process_frame
	var cell := root.get_visible_rect().size
	# every part, three-quarter view
	var shots := []
	for p in Parts.ORDER:
		_show_part(p)
		shots.append(await _shot(-28.0, 35.0 if Parts.PARTS[p]["kind"] == "engine" else -140.0))
	_save_grid(shots, 5, out_dir + "/parts_sheet.png")
	# each part from five sides
	shots.clear()
	for p in Parts.ORDER:
		_show_part(p)
		for v in [[0.0, 180.0], [0.0, 90.0], [0.0, 0.0], [-89.0, 0.0], [89.0, 0.0]]:
			shots.append(await _shot(v[0], v[1], 0.5))
	_save_grid(shots, 5, out_dir + "/parts_sides.png")
	# the example ships
	shots.clear()
	var d := DirAccess.open("res://shipyard/ships/")
	var files := Array(d.get_files())
	files.sort()
	for f in files:
		if not f.ends_with(".json"):
			continue
		var plan := ShipPlan.new()
		plan.load_file("res://shipyard/ships/" + f)
		_check(plan, f.get_basename())
		_show_plan(plan)
		for v in [[-22.0, -145.0], [0.0, 90.0], [-35.0, 30.0]]:
			shots.append(await _shot(v[0], v[1], 1.0, true))
	_save_grid(shots, 3, out_dir + "/ships_sheet.png")
	quit()


func _clear() -> void:
	for c in holder.get_children():
		c.free()


func _show_part(p: String) -> void:
	_clear()
	var mi := MeshInstance3D.new()
	mi.mesh = Parts.mesh_of(Parts.baked_arrays(p, Transform3D.IDENTITY))
	holder.add_child(mi)


func _show_plan(plan) -> void:
	_clear()
	var mi := MeshInstance3D.new()
	mi.mesh = plan.merged_mesh()
	holder.add_child(mi)
	for row in plan.glow_rows():
		var g := EngineGlow.new()
		holder.add_child(g)
		g.setup(row)
		g.power = 0.5


func _shot(pitch: float, yaw: float, pad := 1.0, glow := false) -> Image:
	var bb := AABB()
	var first := true
	for c in holder.get_children():
		if c is MeshInstance3D:
			var a: AABB = (c as MeshInstance3D).get_aabb()
			bb = a if first else bb.merge(a)
			first = false
	var r := bb.size.length() * 0.5
	var b := Basis.from_euler(Vector3(deg_to_rad(pitch), deg_to_rad(yaw), 0))
	cam.position = bb.get_center() + b * Vector3(0, 0, r / sin(deg_to_rad(15.0)) * (0.82 if pad >= 1.0 else 0.9))
	var up := Vector3.UP if absf(pitch) < 80.0 else Vector3(0, 0, -1)
	cam.look_at(bb.get_center(), up)
	await process_frame
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func _save_grid(shots: Array, cols: int, path: String) -> void:
	var s: Vector2i = shots[0].get_size()
	var rows := ceili(shots.size() / float(cols))
	var img := Image.create(s.x * cols, s.y * rows, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.09, 0.085, 0.09))
	for i in shots.size():
		var im: Image = shots[i]
		im.convert(Image.FORMAT_RGBA8)
		img.blit_rect(im, Rect2i(Vector2i.ZERO, s), Vector2i((i % cols) * s.x, (i / cols) * s.y))
	img.save_png(path)
	print("SHEET ", path, " ", img.get_size())


## Joints meet exactly (plug on socket, faces opposite), and no part's skin pokes into another's.
func _check(plan, name: String) -> void:
	var worst_gap := 0.0
	var worst_dot := -1.0
	var tms := {}
	var pts := {}
	for id in plan.nodes:
		var n: Dictionary = plan.nodes[id]
		var a := Parts.baked_arrays(n["part"], n["xf"])
		tms[id] = Parts.mesh_of(a).generate_triangle_mesh()
		pts[id] = a[Mesh.ARRAY_VERTEX]
		if n["parent"] < 0:
			continue
		var par: Dictionary = plan.nodes[n["parent"]]
		var s := Parts.socket(par["part"], n["socket"])
		var sx: Transform3D = plan.socket_xf(n["parent"], s)
		var px: Transform3D = n["xf"] * Parts.info(n["part"])["plug"]["xf"]
		worst_gap = maxf(worst_gap, sx.origin.distance_to(px.origin))
		var so := sx.basis.y.normalized()
		var po := px.basis.y.normalized()
		if n["xf"].basis.determinant() < 0.0:
			po = (n["xf"].basis * Parts.info(n["part"])["plug"]["xf"].basis.y).normalized()
		worst_dot = maxf(worst_dot, so.dot(po))
	var pokes := []
	for a_id in plan.nodes:
		var plug_at: Vector3 = (plan.nodes[a_id]["xf"] * Parts.info(plan.nodes[a_id]["part"])["plug"]["xf"]).origin
		for b_id in plan.nodes:
			if a_id == b_id:
				continue
			var inside := 0
			var vs: PackedVector3Array = pts[a_id]
			for i in range(0, vs.size(), 2):
				var p: Vector3 = vs[i]
				# the collar and neck sit in the parent's pad on purpose
				if plan.nodes[a_id]["parent"] == b_id and p.distance_to(plug_at) < 1.35:
					continue
				if plan.nodes[b_id]["parent"] == a_id:
					var cplug: Vector3 = (plan.nodes[b_id]["xf"] * Parts.info(plan.nodes[b_id]["part"])["plug"]["xf"]).origin
					if p.distance_to(cplug) < 1.35:
						continue
				if _inside(tms[b_id], p):
					inside += 1
			if inside > 0:
				pokes.append("%s#%d in %s#%d: %d pts" % [plan.nodes[a_id]["part"], a_id, plan.nodes[b_id]["part"], b_id, inside])
	print("SHIP %-8s parts %2d tris %5d  joint gap max %.4f m  facing dot max %.3f (want -1)  pokes %d" % [
		name, plan.nodes.size(), plan.tris(), worst_gap, worst_dot, pokes.size()])
	for p in pokes:
		print("   POKE ", p)


## Inside a closed skin: a line out of the point crosses it an odd number of times (two lines must agree).
func _inside(tm: TriangleMesh, p: Vector3) -> bool:
	var votes := 0
	for dir in [Vector3(0.577, 0.577, 0.577), Vector3(-0.31, 0.84, -0.44)]:
		var at := p
		var hits := 0
		while hits < 60:
			var h: Dictionary = tm.intersect_ray(at, dir)
			if h.is_empty():
				break
			hits += 1
			at = h["position"] + dir * 0.002
		votes += hits % 2
	return votes == 2
