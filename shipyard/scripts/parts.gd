extends RefCounted
## The shipyard's part kit: stats as data, and each part's mesh and joints read from its glb
## (shipyard/parts/<id>.glb, cut out of the fleet ships by shipyard/tools/build_cut_parts.py). Not used by the game yet.
##
## Joints (DESIGN.md "Shipyard: modular ships"): every part has one plug (Node3D "<id>__plug_<type>_<size>")
## and sockets ("<id>__sock_<type>_<size>_<n>[_R]"); basis.y points OUT of the part, basis.z is its ref (up or
## forward). A plug fits a socket of the same type and size. Right-hand sockets (_R) get a left twin (_L) here, by
## reflection, so mirrored pairs always match.

const DIR := "res://shipyard/parts/"
const KINDS := ["body", "engine", "weapon", "cockpit", "wing", "utility"]

## Stats in the game's names: hold, tank, hull, guns, burn (spice a day at full thrust); speed comes from
## thrust over mass (Ship.speed()). Numbers are Claude's picks, sized so a ship of 6-10 parts lands in the
## fleet's range (hold 20-90, tank 10-24, hull 100-200, speed 30-58, guns 8-18).
const PARTS := {
	# cut from the Drifter (dune_ship), the Lancer (twin_hull_gunship), the Regent (imperial) and the pirates' ship
	# (harkonnen); wings from the Mantle (flying_wing_dropship), pods from the pirates' ship; guns modelled
	"dune_nose": {"kind": "cockpit", "mass": 6.0, "hull": 25, "guns": 4},
	"twin_nose": {"kind": "cockpit", "mass": 8.0, "hull": 30, "guns": 10},
	"imp_nose": {"kind": "cockpit", "mass": 9.0, "hull": 40, "guns": 6},
	"dune_body": {"kind": "body", "mass": 26.0, "hold": 22, "tank": 8, "hull": 60, "guns": 4},
	"twin_body": {"kind": "body", "mass": 28.0, "hold": 20, "tank": 9, "hull": 80, "guns": 8},
	"imp_body": {"kind": "body", "mass": 40.0, "hold": 45, "tank": 14, "hull": 100, "guns": 6},
	"dune_engine": {"kind": "engine", "mass": 10.0, "thrust": 46.0, "burn": 1.2,
		"glow": {"style": "flare", "col": Color(1.0, 0.55, 0.16), "core": Color(1.0, 0.9, 0.6), "size": 0.28, "len": 3.2}},
	"twin_engine": {"kind": "engine", "mass": 10.0, "thrust": 50.0, "burn": 1.3,
		"glow": {"style": "pulse", "col": Color(0.85, 0.3, 1.0), "core": Color(1.0, 0.85, 1.0), "size": 0.24, "len": 3.3}},
	"imp_engine": {"kind": "engine", "mass": 12.0, "thrust": 60.0, "burn": 1.6,
		"glow": {"style": "jet", "col": Color(1.0, 0.85, 0.5), "core": Color(1.0, 1.0, 0.92), "size": 0.24, "len": 3.3}},
	"hark_nose": {"kind": "cockpit", "mass": 8.0, "hull": 35, "guns": 6},
	"hark_body": {"kind": "body", "mass": 48.0, "hold": 40, "tank": 14, "hull": 120, "guns": 6},
	"hark_engine": {"kind": "engine", "mass": 12.0, "thrust": 58.0, "burn": 1.5,
		"glow": {"style": "jet", "col": Color(1.0, 0.16, 0.08), "core": Color(1.0, 0.7, 0.5), "size": 0.36, "len": 3.6}},
	# side parts (plug side_M, on the bodies' flanks; the builder puts them on in mirrored pairs)
	"wing_delta": {"kind": "wing", "mass": 7.0, "hull": 18, "tank": 3},
	"hark_pod": {"kind": "utility", "mass": 10.0, "hold": 12, "hull": 22},
	# guns (plug top_S, sunk into the bodies' backs)
	"gun_rail": {"kind": "weapon", "mass": 3.0, "guns": 7},
	"gun_eye": {"kind": "weapon", "mass": 3.0, "guns": 5},
	"gun_hatch": {"kind": "weapon", "mass": 4.0, "guns": 9},
}
const ORDER := ["dune_body", "twin_body", "imp_body", "hark_body", "dune_nose", "twin_nose", "imp_nose", "hark_nose",
	"dune_engine", "twin_engine", "imp_engine", "hark_engine", "wing_delta", "hark_pod", "gun_rail", "gun_eye",
	"gun_hatch"]

static var _cache := {}
static var _mat: StandardMaterial3D = null


## Everything about one part: {id, kind, stats, arrays (mesh arrays, part space), tris, plug {type, size, xf},
## sockets [{name, type, size, xf, side ("", "R", "L"), twin}], glows [Vector3], muzzles [Transform3D]}.
static func info(id: String) -> Dictionary:
	if _cache.has(id):
		return _cache[id]
	var scene: PackedScene = load(DIR + id + ".glb")
	var root := scene.instantiate()
	var mi: MeshInstance3D = _find_mesh(root)
	var d := {"id": id, "kind": PARTS[id]["kind"], "stats": PARTS[id], "sockets": [], "glows": [], "muzzles": [],
		"plug": {}}
	d["arrays"] = mi.mesh.surface_get_arrays(0)
	d["tris"] = (d["arrays"][Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	for c in mi.get_children():
		var n := String(c.name)
		var cut := n.find("__")
		if cut < 0:
			continue
		var tag := n.substr(cut + 2)
		var xf: Transform3D = (c as Node3D).transform
		var bits := tag.split("_")
		if tag.begins_with("plug_"):
			d["plug"] = {"type": bits[1], "size": bits[2], "xf": xf}
		elif tag.begins_with("sock_"):
			var right := tag.ends_with("_R")
			var s := {"name": tag, "type": bits[1], "size": bits[2], "xf": xf, "side": "R" if right else "", "twin": ""}
			d["sockets"].append(s)
			if right:
				var lname := tag.substr(0, tag.length() - 1) + "L"
				s["twin"] = lname
				d["sockets"].append({"name": lname, "type": bits[1], "size": bits[2], "xf": mirror_frame(xf),
					"side": "L", "twin": tag})
		elif tag.begins_with("glow_"):
			d["glows"].append(xf.origin)
		elif tag.begins_with("muzzle_"):
			d["muzzles"].append(xf)
	root.free()
	d["vox"] = _load_vox(id)
	_cache[id] = d
	return d


## The part's solid as a grid (shipyard/parts/<id>.vox.json, written by build_parts.py): {origin, dims, cell,
## bytes, cells (centres of the filled cells, part space), box (AABB)}.
static func _load_vox(id: String) -> Dictionary:
	var f := FileAccess.open(DIR + id + ".vox.json", FileAccess.READ)
	if f == null:
		return {}
	var j: Dictionary = JSON.parse_string(f.get_as_text())
	var o := Vector3(j["origin"][0], j["origin"][1], j["origin"][2])
	var dims := Vector3i(int(j["dims"][0]), int(j["dims"][1]), int(j["dims"][2]))
	var cell := float(j["cell"])
	var bytes := Marshalls.base64_to_raw(j["bits"])
	var cells := PackedVector3Array()
	for k in dims.x * dims.y * dims.z:
		if bytes[k >> 3] & (1 << (k & 7)):
			var ix := k % dims.x
			var iy := (k / dims.x) % dims.y
			var iz := k / (dims.x * dims.y)
			cells.append(o + (Vector3(ix, iy, iz) + Vector3(0.5, 0.5, 0.5)) * cell)
	return {"origin": o, "dims": dims, "cell": cell, "bytes": bytes, "cells": cells,
		"box": AABB(o, Vector3(dims) * cell)}


## Is a point (part space) inside the part's solid?
static func solid_at(v: Dictionary, p: Vector3) -> bool:
	var q: Vector3 = (p - v["origin"]) / float(v["cell"])
	var i := Vector3i(floori(q.x), floori(q.y), floori(q.z))
	var dims: Vector3i = v["dims"]
	if i.x < 0 or i.y < 0 or i.z < 0 or i.x >= dims.x or i.y >= dims.y or i.z >= dims.z:
		return false
	var k := i.x + dims.x * (i.y + dims.y * i.z)
	return (v["bytes"][k >> 3] & (1 << (k & 7))) != 0


static func _find_mesh(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D:
		return n
	for c in n.get_children():
		var m := _find_mesh(c)
		if m != null:
			return m
	return null


## The frame of a socket's left twin: the right one seen in a mirror across x = 0, kept a proper rotation.
static func mirror_frame(xf: Transform3D) -> Transform3D:
	var m := Basis.from_scale(Vector3(-1, 1, 1))
	return Transform3D(m * xf.basis * m, m * xf.origin)


## Which way to look at a part on its own (yaw in degrees, nose -z): at its outside, not its cut faces.
static func view_yaw(id: String) -> float:
	return {"body": 110.0, "cockpit": 145.0, "engine": 35.0, "wing": 100.0, "utility": 100.0, "weapon": 140.0}.get(
		PARTS[id]["kind"], 140.0)


static func socket(id: String, sname: String) -> Dictionary:
	for s in info(id)["sockets"]:
		if s["name"] == sname:
			return s
	return {}


static func fits(id: String, s: Dictionary) -> bool:
	var p: Dictionary = info(id)["plug"]
	return not p.is_empty() and p["type"] == s["type"] and p["size"] == s["size"]


## The one material every part shares: the fleet ships' own colour and normal maps packed in one atlas.
static func material() -> StandardMaterial3D:
	if _mat == null:
		var m := StandardMaterial3D.new()
		m.albedo_texture = load(DIR + "parts_albedo.png")
		m.normal_enabled = true
		m.normal_texture = load(DIR + "parts_normal.png")
		m.roughness = 0.8
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_mat = m
	return _mat


## A part's mesh arrays carried into ship space by xf, winding turned back where xf mirrors.
static func baked_arrays(id: String, xf: Transform3D) -> Array:
	var src: Array = info(id)["arrays"]
	var vs: PackedVector3Array = src[Mesh.ARRAY_VERTEX]
	var ns: PackedVector3Array = src[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = src[Mesh.ARRAY_TEX_UV]
	var ix: PackedInt32Array = src[Mesh.ARRAY_INDEX]
	var nb := xf.basis.inverse().transposed()
	var ov := PackedVector3Array()
	var on := PackedVector3Array()
	ov.resize(vs.size())
	on.resize(vs.size())
	for i in vs.size():
		var p := xf * vs[i]
		var n := (nb * ns[i]).normalized()
		ov[i] = p
		on[i] = n
	var oi := ix.duplicate()
	if xf.basis.determinant() < 0.0:
		for t in range(0, oi.size(), 3):
			var k := oi[t + 1]
			oi[t + 1] = oi[t + 2]
			oi[t + 2] = k
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = ov
	out[Mesh.ARRAY_NORMAL] = on
	out[Mesh.ARRAY_TEX_UV] = uv.duplicate()
	out[Mesh.ARRAY_INDEX] = oi
	return out


static func mesh_of(arrays: Array) -> ArrayMesh:
	# tangents for the normal map, worked out after the part is placed (so mirrored parts come out right)
	var st := SurfaceTool.new()
	st.create_from_arrays(arrays)
	st.generate_tangents()
	var m := st.commit()
	m.surface_set_material(0, material())
	return m
