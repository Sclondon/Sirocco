class_name StationWheel
extends Node3D
## The wheel station (v3, tools/build_station_wheel.py): one family everyone knows at a glance, dressed by whoever
## holds the system. "single" (ring radius 15) for most systems' stations and the waystations (smaller, by `scale`),
## "double" (a second, smaller wheel behind turning the other way; the whole drawn 4/3, ring radius 20) for the great
## stations. The rings turn about the axis; spindle, docking head and crown stay still. The axis runs along local Z,
## the docking bay faces -Z.
##   var st := StationWheel.make("single", "karst")   # then add_child(st); st.dress("vael") for a live change
## Shared: one parts glb (both bodies), one 512 px tiling detail map, one material per side (its palette); only the
## dress a station wears is loaded. A change of dress plays as the lights going out and coming on in the new colour.

const PARTS := "res://assets/models/stations/wheel/wheel_parts.glb"
const DRESS := "res://assets/models/stations/wheel/wheel_dress_%s.glb"
const PALETTES := "res://assets/models/stations/wheel/pal_%s"  # (the wheel's own muted palettes, 64 px)
const DETAIL := "res://assets/models/stations/wheel/wheel_detail.png"
const SIDES := ["ossuren", "vael", "karst", "nacre", "corith", "neutral"]
const RADIUS := {"single": 15.0, "double": 20.0}   # outer ring radius as drawn at scale 1
const DOUBLE_K := 4.0 / 3.0                        # the double's layout is built at the single's size
const SPIN := 0.035                                # ring turn, radians a second (a turn in ~3 min)
const DIM_TIME := 0.5                              # lights out, then on again, each this long

static var _part_meshes := {}  # name -> Mesh
static var _markers := {}      # name -> [position, scale]
static var _mats := {}      # side -> StandardMaterial3D
static var _dress := {}     # side -> {part name: Mesh}

var kind := "single"
var side := "neutral"
var rings: Array[Node3D] = []
var _still: Node3D
var _dress_nodes: Array[MeshInstance3D] = []
var _all: Array[MeshInstance3D] = []
var _next := ""            # a dress waiting for the lights to go out
var _dim := 0.0            # 0 lit .. 1 dark
var _dim_dir := 0
var _dim_mat: StandardMaterial3D


static func make(k: String, s: String) -> StationWheel:
	var w := StationWheel.new()
	w.kind = k
	w.side = s if SIDES.has(s) else "neutral"
	w.name = "StationWheel"
	w._build()
	return w


## The palette a system's holder wears: the faction (four seats), Corith, else neutral (Lanes._palette's names).
static func side_of(palette: String) -> String:
	return palette if SIDES.has(palette) else "neutral"


static func material(s: String) -> StandardMaterial3D:
	if _mats.has(s):
		return _mats[s]
	var m := StandardMaterial3D.new()
	m.resource_name = "wheel_" + s
	m.albedo_texture = load(PALETTES % (s + ".png"))
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	m.roughness = 0.75
	m.vertex_color_use_as_albedo = true   # the baked shade (ambient occlusion, 0.3-1)
	m.emission_enabled = true
	m.emission = Color.BLACK
	m.emission_texture = load(PALETTES % (s + "_emit.png"))
	m.emission_energy_multiplier = 1.6
	m.detail_enabled = true
	m.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
	m.detail_uv_layer = BaseMaterial3D.DETAIL_UV_2
	m.detail_albedo = load(DETAIL)
	m.uv2_triplanar = true
	m.uv2_scale = Vector3.ONE / 8.0     # the detail map is 8 m of plating
	_mats[s] = m
	return m


static func _load_parts() -> void:
	if not _part_meshes.is_empty():
		return
	var root := (load(PARTS) as PackedScene).instantiate()
	for n in root.find_children("*", "Node3D", true, false):
		if n is MeshInstance3D:
			_part_meshes[n.name] = n.mesh
		else:
			_markers[n.name] = [n.position, n.scale]
	root.free()


static func _mesh(root: Node, n: String) -> Mesh:
	var mi := root.find_child(n, true, false) as MeshInstance3D
	return mi.mesh if mi else null


static func _dress_meshes(s: String) -> Dictionary:
	if not _dress.has(s):
		var root := (load(DRESS % s) as PackedScene).instantiate()
		_dress[s] = {"DressRing": _mesh(root, "DressRing"), "DressHead": _mesh(root, "DressHead"),
			"DressCrown": _mesh(root, "DressCrown")}
		root.free()
	return _dress[s]


func _marker(n: String) -> Array:
	return _markers[n]


func _piece(parent: Node3D, mesh: Mesh, n: String, dress := false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = n
	mi.mesh = mesh
	mi.material_override = material(side)
	parent.add_child(mi)
	_all.append(mi)
	if dress:
		_dress_nodes.append(mi)
	return mi


func _build() -> void:
	_load_parts()
	var pre := "S_" if kind == "single" else "D_"
	var body := Node3D.new()
	body.name = "Body"
	if kind == "double":
		body.scale = Vector3.ONE * DOUBLE_K
	add_child(body)
	var d := _dress_meshes(side)
	var names := ["S_Ring"] if kind == "single" else ["D_RingA", "D_RingB"]
	for n in names:
		var m := _marker(n)
		var r := Node3D.new()
		r.name = n.substr(2)
		r.position = m[0]
		r.scale = m[1]
		body.add_child(r)
		_piece(r, _part_meshes["Ring"], "Ring")
		_piece(r, _part_meshes["RingBeacons"], "Beacons")
		_piece(r, d["DressRing"], "DressRing", true)
		rings.append(r)
	_still = Node3D.new()
	_still.name = "Still"
	body.add_child(_still)
	_piece(_still, _part_meshes["Spindle" if kind == "single" else "SpindleLong"], "Spindle")
	var head := Node3D.new()
	head.name = "Head"
	head.position = _marker(pre + "Head")[0]
	_still.add_child(head)
	_piece(head, _part_meshes["Head"], "Head")
	_piece(head, _part_meshes["HeadBeacons"], "Beacons")
	_piece(head, d["DressHead"], "DressHead", true)
	var seat := Node3D.new()
	seat.name = "Seat"
	seat.position = _marker(pre + "Seat")[0]
	_still.add_child(seat)
	_piece(seat, d["DressCrown"], "DressCrown", true)
	# rings start at a random turn so neighbouring stations don't turn in step
	for i in rings.size():
		rings[i].rotation.z = randf() * TAU


## Outer ring radius as drawn (before this node's own scale).
func radius() -> float:
	return RADIUS[kind]


## Turn the rings: the front one with the clock, the back one the other way, a little faster.
func spin(delta: float) -> void:
	for i in rings.size():
		rings[i].rotation.z = wrapf(rings[i].rotation.z + delta * SPIN * (1.0 if i == 0 else -1.3), 0.0, TAU)
	if _dim_dir != 0:
		_step_dim(delta)


## Change who holds it. live: the lights go out, the dress and colours change in the dark, the lights come on.
func dress(s: String, live := true) -> void:
	s = side_of(s)
	if s == side and _next == "":
		return
	if not live or not is_inside_tree() or not is_visible_in_tree():
		_swap(s)
		return
	_next = s
	if _dim_dir == 0:
		_dim_mat = material(side).duplicate()
		_set_mat(_dim_mat)
	_dim_dir = 1


func _set_mat(m: Material) -> void:
	for mi in _all:
		mi.material_override = m


func _swap(s: String) -> void:
	side = s
	var d := _dress_meshes(s)
	for mi in _dress_nodes:
		mi.mesh = d[mi.name]
	if _dim_dir == 0:
		_set_mat(material(s))


func _step_dim(delta: float) -> void:
	_dim = clampf(_dim + _dim_dir * delta / DIM_TIME, 0.0, 1.0)
	if _dim >= 1.0 and _dim_dir > 0:
		# dark: change the dress and palette, then light up again in the new colour
		var e := _dim_mat.emission_energy_multiplier
		_swap(_next)
		_next = ""
		_dim_mat = material(side).duplicate()
		_dim_mat.emission_energy_multiplier = e
		_set_mat(_dim_mat)
		_dim_dir = -1
	elif _dim <= 0.0 and _dim_dir < 0:
		_dim_dir = 0
		_dim_mat = null
		_set_mat(material(side))
		return
	# lights flicker as they die and catch as they come back
	var k := 1.0 - _dim
	var flick := 1.0 if _dim < 0.15 or _dim > 0.95 else (0.55 + 0.45 * sin(Time.get_ticks_msec() * 0.045))
	_dim_mat.emission_energy_multiplier = material(side).emission_energy_multiplier * k * flick
