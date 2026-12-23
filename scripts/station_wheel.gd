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
## The holder's logo on the crest over the bay (markers HeadEmblem, -Aim, -Up from the builder): the four sides'
## crests (GoodsCard.crest_rect, SUITS order), the Emperor's for Corith, none for neutral. Its mip levels drawn under
## ~48 px are the simple figure instead (GoodsCard.figure_rect), so from far the bold shape reads, with no switch:
## the filtering crossfades. On a dark slab cut to the cartouche's own outline.
const EMBLEM_SUIT := {"ossuren": 0, "vael": 1, "karst": 2, "nacre": 3, "corith": GoodsCard.LOGO_EMPEROR}
const EMBLEM_SIZE := 4.6    # the crest's square cell, metres at scale 1 (the cartouche fills ~0.92 of it; the crest's face is ~5 wide, 4.4 down)
const EMBLEM_GLOW := 7.0    # the lit bed behind it, metres across
const EMBLEM_PX := 256      # the crest's texture (the 160 px crest upscaled; ~160 px is the most it is drawn); mip 2 (64) the last crest, mip 3 (32) on the figure
static var emblem_fig_from := 3  # (a var so tools can try other crossovers before the first emblem is made)
const EMBLEM_FIG_K := 0.78  # the figure's share of the cell

static var _part_meshes := {}  # name -> Mesh
static var _markers := {}      # name -> [position, scale]
static var _mats := {}      # side -> StandardMaterial3D
static var _dress := {}     # side -> {part name: Mesh}
static var _emblems := {}   # side -> ImageTexture (null: none)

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
var _emblem: MeshInstance3D
var _emblem_bed: MeshInstance3D
var _emblem_disc: MeshInstance3D
static var _disc: Texture2D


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
	_build_emblem(head)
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


## The side's logo (GoodsCard's logos atlas), kept per side: the crest in the large mip levels, the figure from
## emblem_fig_from down (the same cell, the figure centred at EMBLEM_FIG_K of it).
static func emblem_tex(s: String) -> Texture2D:
	if _emblems.has(s):
		return _emblems[s]
	var t: Texture2D = null
	var src := GoodsCard.logo_tex()
	if EMBLEM_SUIT.has(s) and src != null:
		var atlas := src.get_image()
		var k: int = EMBLEM_SUIT[s]
		var crest := atlas.get_region(GoodsCard.crest_rect(k))
		crest.clear_mipmaps()
		crest.resize(EMBLEM_PX, EMBLEM_PX, Image.INTERPOLATE_CUBIC)  # (soft edges when big on screen)
		crest.generate_mipmaps()
		var fig_px := int(EMBLEM_PX * EMBLEM_FIG_K)
		var fig := atlas.get_region(GoodsCard.figure_rect(k))
		fig.clear_mipmaps()
		fig.resize(fig_px, fig_px, Image.INTERPOLATE_CUBIC)
		var cell := Image.create(EMBLEM_PX, EMBLEM_PX, false, Image.FORMAT_RGBA8)
		cell.blit_rect(fig, Rect2i(Vector2i.ZERO, fig.get_size()), Vector2i.ONE * ((EMBLEM_PX - fig_px) / 2))
		cell.generate_mipmaps()
		var data := crest.get_data()
		var cut := crest.get_mipmap_offset(emblem_fig_from)
		var tail := cell.get_data().slice(cut)
		data = data.slice(0, cut)
		data.append_array(tail)
		t = ImageTexture.create_from_image(Image.create_from_data(EMBLEM_PX, EMBLEM_PX, true, Image.FORMAT_RGBA8, data))
	_emblems[s] = t
	return t


## The dark slab behind the logo: the cartouche's own outline (read off the first crest: inside its frame line),
## grown a little, soft-edged, white (alpha) in the same cell as the crest. Made once.
static func _disc_tex() -> Texture2D:
	if _disc == null:
		var src := GoodsCard.logo_tex()
		if src == null:
			return null
		var r := GoodsCard.crest_rect(0)
		var a := src.get_image().get_region(r)
		a.clear_mipmaps()
		a.convert(Image.FORMAT_RGBA8)
		var ab := a.get_data()
		var n := r.size.x
		# outside = reached from the border through clear pixels; the slab is everything else
		var out := PackedByteArray()
		out.resize(n * n)
		var todo: Array[int] = []
		for i in n:
			todo.append_array([i, (n - 1) * n + i, i * n, i * n + n - 1])
		while not todo.is_empty():
			var p: int = todo.pop_back()
			if out[p] == 1 or ab[p * 4 + 3] > 89:
				continue
			out[p] = 1
			var x := p % n
			var y := p / n
			if x > 0: todo.append(p - 1)
			if x < n - 1: todo.append(p + 1)
			if y > 0: todo.append(p - n)
			if y < n - 1: todo.append(p + n)
		# distance from the slab (3-4 chamfer, two passes), to grow it a few px with a soft edge
		var dist := PackedFloat32Array()
		dist.resize(n * n)
		for p in n * n:
			dist[p] = 0.0 if out[p] == 0 else 999.0
		for y in n:
			for x in n:
				var p := y * n + x
				if x > 0: dist[p] = minf(dist[p], dist[p - 1] + 1.0)
				if y > 0:
					dist[p] = minf(dist[p], dist[p - n] + 1.0)
					if x > 0: dist[p] = minf(dist[p], dist[p - n - 1] + 1.4)
					if x < n - 1: dist[p] = minf(dist[p], dist[p - n + 1] + 1.4)
		for y in range(n - 1, -1, -1):
			for x in range(n - 1, -1, -1):
				var p := y * n + x
				if x < n - 1: dist[p] = minf(dist[p], dist[p + 1] + 1.0)
				if y < n - 1:
					dist[p] = minf(dist[p], dist[p + n] + 1.0)
					if x < n - 1: dist[p] = minf(dist[p], dist[p + n + 1] + 1.4)
					if x > 0: dist[p] = minf(dist[p], dist[p + n - 1] + 1.4)
		const GROW := 3.0  # px of the 160 cell past the frame line
		var px := PackedByteArray()
		px.resize(n * n * 4)
		px.fill(255)
		for p in n * n:
			px[p * 4 + 3] = int(240.0 * clampf((GROW + 1.0 - dist[p]) / 1.5, 0.0, 1.0))
		var img := Image.create_from_data(n, n, false, Image.FORMAT_RGBA8, px)
		img.resize(256, 256, Image.INTERPOLATE_CUBIC)
		img.generate_mipmaps()
		_disc = ImageTexture.create_from_image(img)
	return _disc


func _build_emblem(head: Node3D) -> void:
	if not _markers.has("HeadEmblem"):
		return
	var at: Vector3 = _markers["HeadEmblem"][0]
	var n: Vector3 = (_markers["HeadEmblemAim"][0] - at).normalized()
	var up: Vector3 = (_markers["HeadEmblemUp"][0] - at).normalized()
	var b := Basis(up.cross(n).normalized(), up, n)   # the quad faces +Z = out of the crest
	# a glow of the side's light round a dark slab, the logo on the slab: it reads on any body colour
	for k in 3:
		var mi := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2.ONE * [EMBLEM_GLOW, EMBLEM_SIZE, EMBLEM_SIZE][k]
		mi.mesh = q
		mi.transform = Transform3D(b, at + n * (0.02 + 0.03 * k))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		if k == 0:
			# the lit bed: the glow sprite added, in the side's window light (Fx's flat additive setup)
			m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			m.albedo_texture = load("res://assets/fx/glow.png")
			m.no_depth_test = false
			m.disable_receive_shadows = true
			_emblem_bed = mi
		elif k == 1:
			m.albedo_texture = _disc_tex()
			m.albedo_color = Color(0.05, 0.045, 0.04)
			_emblem_disc = mi
		else:
			_emblem = mi
		mi.material_override = m
		mi.name = ["EmblemBed", "EmblemDisc", "Emblem"][k]
		head.add_child(mi)
	_dress_emblem()


func _dress_emblem() -> void:
	if _emblem == null:
		return
	var t := emblem_tex(side)
	_emblem.visible = t != null
	_emblem_bed.visible = t != null
	_emblem_disc.visible = t != null
	if t == null:
		return
	(_emblem.material_override as StandardMaterial3D).albedo_texture = t
	var e: Image = (material(side).emission_texture as Texture2D).get_image() if material(side).emission_texture else null
	var c := Color(1.0, 0.85, 0.6)
	if e != null:
		# the brightest texel of the side's glow swatches stands for its window light
		var best := 0.0
		for y in range(0, e.get_height(), 4):
			for x in range(0, e.get_width(), 4):
				var p := e.get_pixel(x, y)
				if p.get_luminance() > best:
					best = p.get_luminance()
					c = p
	(_emblem_bed.material_override as StandardMaterial3D).albedo_color = Color(c.r, c.g, c.b) * 0.9


func _swap(s: String) -> void:
	side = s
	_dress_emblem()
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
		if _emblem != null:
			_emblem.transparency = 0.0
			_emblem_bed.transparency = 0.0
		return
	# lights flicker as they die and catch as they come back
	var k := 1.0 - _dim
	var flick := 1.0 if _dim < 0.15 or _dim > 0.95 else (0.55 + 0.45 * sin(Time.get_ticks_msec() * 0.045))
	_dim_mat.emission_energy_multiplier = material(side).emission_energy_multiplier * k * flick
	if _emblem != null:
		_emblem.transparency = 1.0 - k * flick
		_emblem_bed.transparency = 1.0 - k * flick
