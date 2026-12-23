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
	var par: Dictionary = nodes[n["parent"]]
	var P: Transform3D = par["xf"]
	var plug: Transform3D = Parts.info(n["part"])["plug"]["xf"]
	var s := Parts.socket(par["part"], n["socket"])
	if s["side"] == "L":
		var r := Parts.socket(par["part"], s["twin"])
		return P * Transform3D(Basis.from_scale(Vector3(-1, 1, 1)), Vector3.ZERO) * r["xf"] * F * plug.affine_inverse()
	return P * s["xf"] * F * plug.affine_inverse()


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
	var u2 := PackedVector2Array()
	var ix := PackedInt32Array()
	for id in nodes:
		var a := Parts.baked_arrays(nodes[id]["part"], nodes[id]["xf"])
		var base := v.size()
		v.append_array(a[Mesh.ARRAY_VERTEX])
		n.append_array(a[Mesh.ARRAY_NORMAL])
		u.append_array(a[Mesh.ARRAY_TEX_UV])
		u2.append_array(a[Mesh.ARRAY_TEX_UV2])
		for i in a[Mesh.ARRAY_INDEX]:
			ix.append(base + i)
	all[Mesh.ARRAY_VERTEX] = v
	all[Mesh.ARRAY_NORMAL] = n
	all[Mesh.ARRAY_TEX_UV] = u
	all[Mesh.ARRAY_TEX_UV2] = u2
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
