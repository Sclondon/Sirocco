extends RefCounted
## A modular ship as data: a list of parts, each on a socket of its parent (DESIGN.md "Shipyard: modular ships").
## Saved as JSON: {"name", "parts": [{"id", "part", "parent", "socket", "twin"}]}. Transforms are worked out from
## the joints, never stored, so a part rebuilt in Blender moves its children with it.
##   child = parent * socket * F * plug^-1      F: a half turn about the socket's ref, so the plug faces the socket
##   left twin (_L) = the right placement reflected across the parent's own x = 0

const Parts := preload("res://shipyard/scripts/parts.gd")
const SPOT := 0.08 # sockets (and a plug) closer than this share one place: one part per place
const F := Transform3D(Basis(Vector3(0, 0, 1), PI), Vector3.ZERO)

var ship_name := ""
var nodes := {} # id -> {part, parent, socket, twin, xf}
var next_id := 0


func is_empty() -> bool:
	return nodes.is_empty()


func root_id() -> int:
	for id in nodes:
		if nodes[id]["parent"] < 0:
			return id
	return -1


func to_dict() -> Dictionary:
	var list := []
	for id in nodes:
		var n: Dictionary = nodes[id]
		list.append({"id": id, "part": n["part"], "parent": n["parent"], "socket": n["socket"], "twin": n["twin"]})
	return {"name": ship_name, "parts": list}


func from_dict(d: Dictionary) -> void:
	nodes.clear()
	next_id = 0
	ship_name = String(d.get("name", ""))
	var pending: Array = d.get("parts", []).duplicate()
	# parents before children, whatever order the file lists them
	var guard := 0
	while not pending.is_empty() and guard < 1000:
		guard += 1
		var e: Dictionary = pending.pop_front()
		var id := int(e["id"])
		var par := int(e["parent"])
		if par >= 0 and not nodes.has(par):
			pending.append(e)
			continue
		nodes[id] = {"part": String(e["part"]), "parent": par, "socket": String(e.get("socket", "")),
			"twin": int(e.get("twin", -1)), "xf": Transform3D.IDENTITY}
		next_id = maxi(next_id, id + 1)
		nodes[id]["xf"] = _place(id)


func load_file(path: String) -> bool:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return false
	var d = JSON.parse_string(f.get_as_text())
	if typeof(d) != TYPE_DICTIONARY:
		return false
	from_dict(d)
	return true


func save_file(path: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(to_dict(), "\t"))


func _place(id: int) -> Transform3D:
	var n: Dictionary = nodes[id]
	if n["parent"] < 0:
		return Transform3D.IDENTITY
	return xf_for(n["part"], n["parent"], n["socket"])


## Where a part would sit on that socket of a placed part, ship space.
func xf_for(part: String, parent: int, sname: String) -> Transform3D:
	var par: Dictionary = nodes[parent]
	var P: Transform3D = par["xf"]
	var plug: Transform3D = Parts.info(part)["plug"]["xf"]
	var s := Parts.socket(par["part"], sname)
	if s["side"] == "L":
		var r := Parts.socket(par["part"], s["twin"])
		return P * Transform3D(Basis.from_scale(Vector3(-1, 1, 1)), Vector3.ZERO) * r["xf"] * F * plug.affine_inverse()
	return P * s["xf"] * F * plug.affine_inverse()


const CLASH_CELLS := 3 # filled cells of a part inside another before it counts as running into it


## How many of a part's filled cells, placed at xf, lie inside other parts (not counting its own collar, which
## sits in the parent's cap on purpose, nor the parts listed in skip).
func overlap(part: String, xf: Transform3D, skip: Array = []) -> int:
	var v: Dictionary = Parts.info(part)["vox"]
	if v.is_empty():
		return 0
	var pxf: Transform3D = xf * Parts.info(part)["plug"]["xf"]
	var keep := _keep(part)
	var slab: Vector2 = _slab(part)
	var box: AABB = xf * v["box"]
	var others := []
	for id in nodes:
		if id in skip:
			continue
		var ov: Dictionary = Parts.info(nodes[id]["part"])["vox"]
		if ov.is_empty():
			continue
		var ob: AABB = nodes[id]["xf"] * ov["box"]
		if ob.intersects(box):
			others.append([nodes[id]["xf"].affine_inverse(), ov, ob, nodes[id]["xf"] * Parts.info(nodes[id]["part"])["plug"]["xf"],
				_keep(nodes[id]["part"]), _slab(nodes[id]["part"])])
	if others.is_empty():
		return 0
	var hits := 0
	for c in v["cells"]:
		var p: Vector3 = xf * c
		if _at_joint(p, pxf, keep, slab):
			continue
		for o in others:
			if not (o[2] as AABB).grow(0.01).has_point(p):
				continue
			if _at_joint(p, o[3], o[4], o[5]):
				continue # at the other part's own joint: it meets its parent there on purpose
			if Parts.solid_at(o[1], o[0] * p):
				hits += 1
				break
	return hits


## Close to a joint: round it (a collar sitting in its parent), or in a thin slab across a flush joint, where two
## cut hulls meet face to face and the grid's cells straddle the seam.
static func _at_joint(p: Vector3, plug: Transform3D, keep: float, slab: Vector2) -> bool:
	var d := p - plug.origin
	if d.length() < keep:
		return true
	var along := d.dot(plug.basis.y.normalized())
	return along > slab.x and along < slab.y and d.length() < 2.6


## The slab round a joint's plane (distances along the plug's out, which points into the parent): the spine's
## joints are flush hull sections, so a thin slab both ways; side and top parts sink SINK (0.3 m) into the skin
## they plug into, so only that depth on the parent's side (a slab both ways excused a pod lying right beside
## another on the same flank).
func _slab(part: String) -> Vector2:
	if Parts.info(part)["plug"]["type"] in ["cockpit", "body", "engine"]:
		return Vector2(-0.35, 0.35)
	return Vector2(-0.1, 0.5)


## How far round a part's plug its collar and neck reach into the part it is plugged into.
func _keep(part: String) -> float:
	if not Parts.info(part)["plug"]["type"] in ["cockpit", "body", "engine"]:
		return 0.5 # side and top parts have no collar, only their sunk root (the slab below)
	return {"S": 0.42, "M": 0.72, "L": 1.12}[Parts.info(part)["plug"]["size"]] * 1.35 + 0.3


## True when the part fits on that socket without running into anything (and its mirrored twin too, with mirror).
func room(part: String, parent: int, sname: String, mirror: bool) -> bool:
	if overlap(part, xf_for(part, parent, sname)) >= CLASH_CELLS:
		return false
	if mirror:
		var m := mirror_of(parent, sname)
		if not m.is_empty() and overlap(part, xf_for(part, m[0], m[1])) >= CLASH_CELLS:
			return false
	return true


## Pairs of placed parts that run into each other: [[id, id, cells]].
func clashes() -> Array:
	var out := []
	for id in nodes:
		var n := overlap(nodes[id]["part"], nodes[id]["xf"], [id])
		if n >= CLASH_CELLS:
			out.append([id, nodes[id]["part"], n])
	return out


## Where a socket of a placed part is, in ship space.
func socket_xf(id: int, s: Dictionary) -> Transform3D:
	return nodes[id]["xf"] * s["xf"]


## True when nothing stands on that socket's place: no child there, and not the place the part itself plugs in.
func socket_free(id: int, sname: String) -> bool:
	var n: Dictionary = nodes[id]
	var s := Parts.socket(n["part"], sname)
	var at: Vector3 = s["xf"].origin
	if n["parent"] >= 0 and at.distance_to(Parts.info(n["part"])["plug"]["xf"].origin) < SPOT:
		return false
	for cid in nodes:
		var c: Dictionary = nodes[cid]
		if c["parent"] == id:
			var cs := Parts.socket(n["part"], c["socket"])
			if cs["xf"].origin.distance_to(at) < SPOT:
				return false
	return true


## Open sockets the part fits: [[part node id, socket dict]].
func open_for(part: String) -> Array:
	var out := []
	for id in nodes:
		for s in Parts.info(nodes[id]["part"])["sockets"]:
			if Parts.fits(part, s) and socket_free(id, s["name"]):
				out.append([id, s])
	return out


func _add(part: String, parent: int, sname: String) -> int:
	var id := next_id
	next_id += 1
	nodes[id] = {"part": part, "parent": parent, "socket": sname, "twin": -1, "xf": Transform3D.IDENTITY}
	nodes[id]["xf"] = _place(id)
	return id


## The socket a mirrored copy goes on: [node, socket name], or [] when the place is on the centre line.
func mirror_of(parent: int, sname: String) -> Array:
	var s := Parts.socket(nodes[parent]["part"], sname)
	if s["side"] != "":
		return [parent, s["twin"]]
	var t: int = nodes[parent]["twin"]
	if t >= 0 and nodes.has(t):
		return [t, sname]
	return []


## Put a part on; with mirror, its twin goes on the mirrored place too. Returns the new ids.
func attach(part: String, parent: int, sname: String, mirror: bool) -> Array:
	if parent < 0:
		nodes.clear()
		return [_add(part, -1, "")]
	var a := _add(part, parent, sname)
	var ids := [a]
	if mirror:
		var m := mirror_of(parent, sname)
		if not m.is_empty() and socket_free(m[0], m[1]):
			var b := _add(part, m[0], m[1])
			nodes[a]["twin"] = b
			nodes[b]["twin"] = a
			ids.append(b)
	return ids


## Take a part off with everything on it; with mirror, its twin as well.
func remove(id: int, mirror: bool) -> void:
	if not nodes.has(id):
		return
	var t: int = nodes[id]["twin"]
	_remove_tree(id)
	if mirror and t >= 0 and nodes.has(t):
		_remove_tree(t)
	elif t >= 0 and nodes.has(t):
		nodes[t]["twin"] = -1


func _remove_tree(id: int) -> void:
	for cid in nodes.keys():
		if nodes.has(cid) and nodes[cid]["parent"] == id:
			_remove_tree(cid)
	var t: int = nodes[id]["twin"]
	if t >= 0 and nodes.has(t):
		nodes[t]["twin"] = -1
	nodes.erase(id)


## The ship's numbers in the game's stat names.
func stats() -> Dictionary:
	var st := {"hold": 0.0, "tank": 0.0, "hull": 0.0, "guns": 0.0, "burn": 0.0, "speed": 0.0, "mass": 0.0, "thrust": 0.0}
	for id in nodes:
		var p: Dictionary = Parts.PARTS[nodes[id]["part"]]
		for k in ["hold", "tank", "hull", "guns", "burn", "mass", "thrust"]:
			st[k] += float(p.get(k, 0.0))
	st["speed"] = 0.0 if st["mass"] <= 0.0 else minf(70.0, 46.0 * st["thrust"] / st["mass"])
	return st


func tris() -> int:
	var t := 0
	for id in nodes:
		t += int(Parts.info(nodes[id]["part"])["tris"])
	return t


## The finished ship as ONE mesh (one surface, the shared material): one draw call in play.
func merged_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	var all := []
	all.resize(Mesh.ARRAY_MAX)
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var u := PackedVector2Array()
	var ix := PackedInt32Array()
	for id in nodes:
		var a := Parts.baked_arrays(nodes[id]["part"], nodes[id]["xf"])
		var base := v.size()
		v.append_array(a[Mesh.ARRAY_VERTEX])
		n.append_array(a[Mesh.ARRAY_NORMAL])
		u.append_array(a[Mesh.ARRAY_TEX_UV])
		for i in a[Mesh.ARRAY_INDEX]:
			ix.append(base + i)
	all[Mesh.ARRAY_VERTEX] = v
	all[Mesh.ARRAY_NORMAL] = n
	all[Mesh.ARRAY_TEX_UV] = u
	all[Mesh.ARRAY_INDEX] = ix
	return Parts.mesh_of(all)


## Engine glow rows in ship space, one per engine part (for EngineGlow.setup).
func glow_rows() -> Array:
	var out := []
	for id in nodes:
		var p: Dictionary = Parts.PARTS[nodes[id]["part"]]
		if not p.has("glow"):
			continue
		var row: Dictionary = p["glow"].duplicate()
		var noz := []
		for g in Parts.info(nodes[id]["part"])["glows"]:
			noz.append(nodes[id]["xf"] * g)
		row["nozzles"] = noz
		out.append(row)
	return out


func muzzles() -> Array:
	var out := []
	for id in nodes:
		for m in Parts.info(nodes[id]["part"])["muzzles"]:
			out.append(nodes[id]["xf"] * m)
	return out


## The ship's box, ship space.
func bounds() -> AABB:
	var box := AABB()
	var first := true
	for id in nodes:
		var vs: PackedVector3Array = Parts.info(nodes[id]["part"])["arrays"][Mesh.ARRAY_VERTEX]
		var xf: Transform3D = nodes[id]["xf"]
		for i in range(0, vs.size(), 3):
			var p := xf * vs[i]
			if first:
				box = AABB(p, Vector3.ZERO)
				first = false
			else:
				box = box.expand(p)
	return box
