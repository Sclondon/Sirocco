class_name HoldView
extends Node3D
## Your ship over the port with its cargo hold open (the user, 2026-12-23, of the trade screen: "we need to make the
## top ui part look like your ship and cargo hold"). v2, after the coordinator's notes on v1 (a box of a bay over a
## hidden hull): the whole ship you fly, its own model and texture, seen side on across the top of the screen, nose
## right, engines glowing left, a little from below; a slim strip of readouts (money, hold, fuel, with the header's
## icons) on its spine; along its belly the cargo doors stand open onto a small lit bay (assets/models/hold/hold.glb,
## tools/build_hold.py, one interior shared by every hull, framed in that ship's colour) with a row of berth lamps on
## the sill, one per unit of the hold (filled amber, coming aboard teal, going down dim red); under it a rail, and
## your cargo cards hang from it on slim clamps in the light falling from the bay. So: strip, ship, cards, deal line.
##
## It is a child of Main's camera (PortView places the camera), drawn in the live world in front of the docked
## planet. The trade screen owns the cards: it lays them in card_rect() at card_size(), scrolls them along the rail
## itself, and tells this where they are with set_hangers(). Use: var hv := HoldView.new(); hv.setup(main);
## hv.set_hull(run.kind); hv.layout(area) when the screen or the area changes (area: canvas units, everything above
## the deal line); set_readouts(...) when the deal changes; add hv.overlay over the port; set_open(t) for the
## landing; hv.visible = false when not docked. Numbers Claude's.

const DEPTH := 150.0 # m from the camera to the ship's middle: far enough that the near flank is not drawn much bigger than the far one
const W := 10.0 # the authored opening (tools/build_hold.py)
const H := 4.6
const D := 3.0
const SILL := 1.0 # plating under the opening (authored metres)
const RIB_GAP := 2.0 # authored metres between ribs, before the bay is scaled

const STRIP_H := 0.072 # the readout strip's height, of the area's width
const STRIP_W := 0.84 # its width, of the area's
const STRIP_SINK := 0.5 # of the strip's height that sits over the ship's spine
const SHIP_SPAN := 0.97 # the ship's length, of the area's width
const SHIP_MAX := 0.46 # at most this much of the area's height
const SIDE_TILT := 0.05 # rad: seen a little from below
const BAY_LEN := 0.5 # the bay's opening, of the ship's length as drawn
const BAY_TALL := 0.24 # its height, of the ship's height as drawn
const BAY_UP := 0.07 # its sill's foot over the belly line, of the ship's height
const HANG := 0.03 # the clamps' drop from the rail to a card's top, of the area's width
const MARGIN := 0.02 # the rail's and cards' inset from the area's sides, of its width
const CARD_MIN := 0.42 # the cards keep at least this much of the area's height, tucking up into the bay if need be
const CARD_ASPECT := 0.6 # a card's width over its height (3:5)

const SHINE_LAYER := 1 << 16 # render layer 17: the ship and hold, lit by their own key light, planetshine and bay light
const BAY_LAYER := 1 << 17 # render layer 18: the bay's inside, lit by its own lamp alone (the ship's key light washed it white)

## Draw order of the hold's parts over the hull, back to front (the hold is cut into the hull: no depth test).
const ORDER := {"Shell": 1, "Rails": 2, "FloorLight": 2, "Clamp": 3, "Rib": 4, "Lamp": 5, "Door": 6, "Lintel": 7,
	"Sill": 7, "JambL": 7, "JambR": 7, "Strip": 8, "HangRail": 8, "Hanger": 9}

const AMBER := Color(1.0, 0.72, 0.35)
const TEAL := Color(0.35, 1.0, 0.85)
const GONE := Color(0.55, 0.18, 0.1)
const EMPTY := Color(0.09, 0.08, 0.07)

var main: Main
var overlay: Control # the readout strip, in canvas units
var _kind := -1
var _hull: Node3D # the ship's root (Models.fleet), turned side on
var _glow: EngineGlow
var _pts := PackedVector3Array() # a sample of the hull's vertices, in the root's frame: its outline as drawn
var _standing := false
var _bay: Node3D # the hold: its origin the opening's centre, scaled so the opening is H tall
var _rail: Node3D # the rail and its clamps: origin the rail's top centre, same scale as the bay
var _parts := {} # name -> MeshInstance3D from the glb
var _draw := {} # name -> the MeshInstance3D or MultiMeshInstance3D drawing that part
var _ribs: Array[MultiMeshInstance3D] = []
var _hangers: MultiMeshInstance3D
var _berths: MultiMeshInstance3D
var _doors: Array[MeshInstance3D] = [] # the upper leaf, then the lower
var _spill: MeshInstance3D # the light falling from the bay onto the cards
var _light: OmniLight3D
var _key: DirectionalLight3D
var _shine: DirectionalLight3D
var _area := Rect2()
var _ship := Rect2() # the ship as drawn
var _card := Rect2()
var _railr := Rect2()
var _strip := Rect2()
var _bay_w := 1.0 # the bay's opening, authored metres across (W x _stretch)
var _stretch := 1.0
var _s := 1.0 # metres a bay metre is drawn
var _view := Basis() # turns what faces +Z to face the camera along the line of sight to the ship
var _cap := 0
var _used := 0
var _after := 0
var _open := 1.0
var _hang_x := PackedFloat32Array()
var _labels := {}
var _strip_box: PanelContainer


func setup(m: Main) -> void:
	main = m
	m.cam.add_child(self)
	_bay = Node3D.new()
	add_child(_bay)
	_rail = Node3D.new()
	add_child(_rail)
	var glb: Node = (load("res://assets/models/hold/hold.glb") as PackedScene).instantiate()
	for c in glb.find_children("*", "MeshInstance3D", true, false):
		_parts[String(c.name)] = c
	for k in ["Shell", "Rails", "FloorLight", "Lintel", "Strip", "Sill", "JambL", "JambR", "Door", "HangRail"]:
		var mi: MeshInstance3D = _parts[k]
		mi.get_parent().remove_child(mi)
		mi.transform = Transform3D.IDENTITY
		(_rail if k == "HangRail" else _bay).add_child(mi)
		_draw[k] = mi
	(_parts["Strip"] as MeshInstance3D).visible = false # (v1's bronze plate: the readouts sit on the spine now)
	for k in ["Rib", "Clamp", "Lamp", "Hanger"]:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = (_parts[k] as MeshInstance3D).mesh
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		if k == "Hanger":
			_rail.add_child(mmi)
			_hangers = mmi
		else:
			_bay.add_child(mmi)
			_ribs.append(mmi)
		_draw[k] = mmi
	var bm := MultiMesh.new()
	bm.transform_format = MultiMesh.TRANSFORM_3D
	bm.use_colors = true
	var lamp := StandardMaterial3D.new()
	lamp.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lamp.vertex_color_use_as_albedo = true
	bm.mesh = (_parts["Berth"] as MeshInstance3D).mesh.duplicate()
	bm.mesh.surface_set_material(0, lamp)
	_berths = MultiMeshInstance3D.new()
	_berths.multimesh = bm
	_bay.add_child(_berths)
	glb.free()
	# the hold is cut into the hull, so it is drawn over it, back to front (no depth test; the shell has only inward
	# faces, and the plating round the opening covers what of the inside would show past it)
	for k in ORDER:
		var mi: GeometryInstance3D = _draw[k]
		var mesh: Mesh = (mi as MeshInstance3D).mesh if mi is MeshInstance3D else (mi as MultiMeshInstance3D).multimesh.mesh
		mesh = mesh.duplicate()
		for s in mesh.get_surface_count():
			var mat := (mesh.surface_get_material(s) as BaseMaterial3D).duplicate() as BaseMaterial3D
			_over(mat, int(ORDER[k]))
			mesh.surface_set_material(s, mat)
		if mi is MeshInstance3D:
			(mi as MeshInstance3D).mesh = mesh
		else:
			(mi as MultiMeshInstance3D).multimesh.mesh = mesh
	_over(lamp, 9)
	# the bay doors: two leaves of the one Door part, the upper turned over; each rolls up into its edge (set_open)
	var lower: MeshInstance3D = _parts["Door"]
	var upper := lower.duplicate() as MeshInstance3D
	_bay.add_child(upper)
	_doors = [upper, lower]
	# the bay's own light, and the glow it spills down over the cards (Fx's flat additive setup: no new program)
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.8, 0.6)
	_light.light_energy = 2.6
	_light.position = Vector3(0, H * 0.3, -D * 0.2)
	_bay.add_child(_light)
	_spill = MeshInstance3D.new()
	_spill.mesh = QuadMesh.new()
	_spill.material_override = Fx.card_mat("glow", Color(1.0, 0.72, 0.42) * 0.22)
	add_child(_spill)
	# the ship's light: a key from the upper front, as on the ships page, and planetshine from below in the world's
	# colour; only the ship and hold take them (their own render layer), so the world's lights don't move with the view
	_key = DirectionalLight3D.new()
	_key.light_cull_mask = SHINE_LAYER
	_key.light_energy = 0.4
	_key.light_color = Color(1.0, 0.95, 0.88)
	_key.basis = Basis.looking_at(Vector3(0.45, -0.55, -0.7))
	add_child(_key)
	_shine = DirectionalLight3D.new()
	_shine.light_cull_mask = SHINE_LAYER
	_shine.light_energy = 0.45
	_shine.basis = Basis.looking_at(Vector3(-0.2, 0.8, -0.55))
	add_child(_shine)
	_light.light_cull_mask = BAY_LAYER
	for c in find_children("*", "GeometryInstance3D", true, false):
		var inside := false
		for k in ["Shell", "Rails", "FloorLight", "Clamp", "Rib", "Lamp"]:
			inside = inside or c == _draw[k]
		(c as VisualInstance3D).layers = BAY_LAYER if inside else SHINE_LAYER
	_build_strip()


## The readout strip: money (and the deal's change), hold, fuel, each with the port header's icon.
func _build_strip() -> void:
	overlay = Control.new()
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.theme = Skins.theme("desert")
	overlay.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_strip_box = PanelContainer.new()
	_strip_box.theme_type_variation = "Inset"
	_strip_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(_strip_box)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	_strip_box.add_child(row)
	for g in [["coin", ["money", "money_after"]], ["crate", ["hold"]], ["fuel", ["fuel"]]]:
		var grp := HBoxContainer.new()
		grp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grp.alignment = BoxContainer.ALIGNMENT_CENTER
		grp.add_theme_constant_override("separation", 6)
		row.add_child(grp)
		var ic := Icon.make(String(g[0]), 34)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		grp.add_child(ic)
		_labels["icon_" + String(g[0])] = ic
		for k in g[1]:
			var l := Label.new()
			l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			grp.add_child(l)
			_labels[k] = l


## Show hull h (Data.HULLS): its own model, side on, its engines lit, the bay's plating in its colour.
func set_hull(h: int) -> void:
	if h == _kind:
		return
	_kind = h
	if _hull != null:
		_hull.queue_free()
	var model := String(Data.HULLS[h]["model"])
	_hull = Models.fleet(model)
	add_child(_hull)
	for c in _hull.find_children("*", "GeometryInstance3D", true, false):
		(c as VisualInstance3D).layers = SHINE_LAYER
	_pts.clear() # its outline, sampled before the glow is hung on it
	for c in _hull.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		var to := _hull.global_transform.affine_inverse() * mi.global_transform
		for s in mi.mesh.get_surface_count():
			var v: PackedVector3Array = mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
			for i in range(0, v.size(), 3):
				_pts.append(to * v[i])
	var box := _model_box(_hull)
	_standing = box.size.y > box.size.z
	_glow = EngineGlow.new()
	_hull.get_child(0).add_child(_glow)
	_glow.setup(Data.engine_for(model))
	_glow.power = 0.35
	# the plating round the opening in the hull's own colour (its texture's mean, a little worn darker; its texture laid on
	# triplanar read as camouflage noise)
	var src := _hull_material(_hull)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.45, 0.4, 0.34)
	if src != null:
		m.albedo_color = _mean_colour(src) * 0.8
	m.metallic = 0.45
	m.roughness = 0.55
	_over(m, int(ORDER["Lintel"]))
	for k in ["Lintel", "Sill", "JambL", "JambR"]:
		(_parts[k] as MeshInstance3D).material_override = m
	var dm := m.duplicate() as StandardMaterial3D # the doors draw just before the plating, over the bay
	dm.render_priority = int(ORDER["Door"])
	for d in _doors:
		d.material_override = dm
	if _area.size != Vector2.ZERO:
		layout(_area)


static func _mean_colour(m: StandardMaterial3D) -> Color:
	var c := m.albedo_color
	if m.albedo_texture == null:
		return c
	var img := m.albedo_texture.get_image()
	if img == null:
		return c
	if img.is_compressed():
		img.decompress()
	img.resize(1, 1, Image.INTERPOLATE_BILINEAR)
	return img.get_pixel(0, 0) * c


## Drawn over everything before it (the hull), at draw place `order` among the hold's parts.
static func _over(m: BaseMaterial3D, order: int) -> void:
	m.no_depth_test = true
	m.render_priority = order


func _hull_material(n: Node) -> StandardMaterial3D:
	for c in n.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			var m := mi.get_active_material(s)
			if m is StandardMaterial3D:
				return m
	return null


## Fit everything into `area` (canvas units: the trade screen's part above the deal line): the strip at the top,
## the ship under it, the cards below on the rail.
func layout(area: Rect2) -> void:
	_area = area
	if main == null or main.cam == null or _hull == null:
		return
	if main.docked_at >= 0: # the planetshine in the world's colour
		var look := Data.planet_look(main.docked_at)
		var col: Color = look.get("dot", look.get("chart", Color(0.9, 0.8, 0.7)))
		_shine.light_color = col.lerp(Color.WHITE, 0.45)
	var w := area.size.x
	var strip_h := w * STRIP_H
	var aim := _at(Vector2(area.get_center().x, area.position.y + area.size.y * SHIP_MAX * 0.5))
	_view = Basis(Quaternion(Vector3.BACK, -aim.normalized())) # the ship and hold face the line of sight to them, not the
	# camera's axis: they hang well above it, and square to the axis they were seen from below
	_place_ship(area.position.y + strip_h * (1.0 - STRIP_SINK))
	var ship_h := _ship.size.y
	# the bay along the belly: its sill's foot just over the lowest line the hull keeps under the bay's whole length
	var bay_w := _ship.size.x * BAY_LEN
	var cx := _ship.get_center().x
	var belly := _belly(cx - bay_w * 0.5, cx + bay_w * 0.5)
	var foot := belly - ship_h * BAY_UP
	var open_h := ship_h * BAY_TALL
	var sill_h := open_h * SILL / H
	var top := foot - sill_h - open_h
	var a := _at(Vector2(cx - bay_w * 0.5, top))
	var b := _at(Vector2(cx + bay_w * 0.5, top + open_h))
	_s = absf(a.y - b.y) / H
	_bay_w = absf(b.x - a.x) / _s
	_stretch = _bay_w / W
	_bay.basis = _view.scaled_local(Vector3.ONE * _s)
	_bay.position = Vector3((a.x + b.x) * 0.5, (a.y + b.y) * 0.5, -DEPTH)
	for k in ["Shell", "Rails", "FloorLight", "Lintel", "Strip", "Sill"]:
		(_parts[k] as MeshInstance3D).scale = Vector3(_stretch, 1, 1)
	(_parts["JambL"] as MeshInstance3D).position.x = -(_bay_w - W) * 0.5
	(_parts["JambR"] as MeshInstance3D).position.x = (_bay_w - W) * 0.5
	_set_doors()
	var n := maxi(2, int(round(_bay_w / RIB_GAP)) + 1) # ribs, a cradle between each pair and a lamp on each
	for k in 3:
		var mm := _ribs[k].multimesh
		mm.instance_count = n if k != 1 else n - 1
		for i in mm.instance_count:
			var x := -_bay_w * 0.5 + 0.2 + (_bay_w - 0.4) * (float(i) + (0.5 if k == 1 else 0.0)) / float(n - 1)
			mm.set_instance_transform(i, Transform3D(Basis(), Vector3(x, 0, 0)))
	_light.omni_range = maxf(7.0, _bay_w * 0.6) * _s
	_lay_berths()
	# the rail under the belly and the cards hanging from it; tucked up into the bay when the room below is short
	var m := w * MARGIN
	var hang := w * HANG
	var rail_y := maxf(foot, belly) + 2.0
	var card_top := rail_y + hang
	var min_h := area.size.y * CARD_MIN
	if area.end.y - card_top < min_h:
		card_top = area.end.y - min_h
		rail_y = card_top - hang
	_card = Rect2(area.position.x + m, card_top, w - m * 2.0, area.end.y - card_top)
	_railr = Rect2(area.position.x + m, rail_y, w - m * 2.0, hang)
	var ra := _at(Vector2(_railr.position.x, rail_y))
	var rb := _at(Vector2(_railr.end.x, rail_y))
	_rail.basis = _view.scaled_local(Vector3.ONE * _s)
	_rail.position = Vector3((ra.x + rb.x) * 0.5, ra.y, -DEPTH)
	(_parts["HangRail"] as MeshInstance3D).scale = Vector3(absf(rb.x - ra.x) / _s / W, 1, 1)
	_lay_hangers()
	# the bay's light falling on the cards
	var sa := _at(Vector2(cx - bay_w * 0.8, foot))
	var sb := _at(Vector2(cx + bay_w * 0.8, area.end.y))
	(_spill.mesh as QuadMesh).size = Vector2(absf(sb.x - sa.x), absf(sb.y - sa.y) * 1.3)
	_spill.position = Vector3((sa.x + sb.x) * 0.5, sa.y - absf(sb.y - sa.y) * 0.45, -DEPTH - 2.0)
	# the strip over the spine
	_strip = Rect2(area.get_center().x - w * STRIP_W * 0.5, area.position.y, w * STRIP_W, strip_h)
	_lay_readouts()


## Turn and size the ship side on, nose right, its length SHIP_SPAN of the area across but under SHIP_MAX of its
## height, its top at `top_y`. A standing hull (the Barge, a tower) is laid along: its top to the right, its engines
## up (seen standing, its foot was a narrow wedge under a tower that ran off the screen).
func _place_ship(top_y: float) -> void:
	var box := _model_box(_hull)
	var c := box.get_center()
	var yaw := Basis(Vector3.UP, -PI * 0.5) # nose (-Z) to the screen's right, its right flank toward the camera
	var lay := Basis(Vector3.BACK, -PI * 0.5) if _standing else Basis()
	_hull.transform = Transform3D(_view * Basis(Vector3.RIGHT, -SIDE_TILT) * lay * yaw, Vector3.ZERO) # facing the line of sight
	_hull.position = Vector3(0, 0, -DEPTH) - _hull.basis * c
	for i in 3: # fit as drawn: the length and the height cap, then the place
		var r := hull_rect()
		var f := minf(_area.size.x * SHIP_SPAN / maxf(r.size.x, 1.0), _area.size.y * SHIP_MAX / maxf(r.size.y, 1.0))
		var mid := _hull.transform * c
		_hull.basis = _hull.basis.scaled(Vector3.ONE * f)
		_hull.position = mid - _hull.basis * c
		for j in 3: # (moved at DEPTH's scale; a nearer part moves more on screen, so a few passes settle it)
			r = hull_rect()
			var shift := _at(Vector2(_area.get_center().x, top_y)) - _at(Vector2(r.get_center().x, r.position.y))
			_hull.position += Vector3(shift.x, shift.y, 0.0)
	_ship = hull_rect()


## The highest of the hull's lowest points over x0..x1 on screen (so a bay there stays inside the hull's outline).
func _belly(x0: float, x1: float) -> float:
	var cols := 10
	var low := PackedFloat32Array()
	low.resize(cols)
	low.fill(-1e9)
	var t := _hull.global_transform
	for p in _pts:
		var q := main.cam.unproject_position(t * p)
		if q.x < x0 or q.x > x1:
			continue
		var i := clampi(int((q.x - x0) / (x1 - x0) * cols), 0, cols - 1)
		low[i] = maxf(low[i], q.y)
	var out := 1e9
	for v in low:
		if v > -1e8:
			out = minf(out, v)
	return out if out < 1e8 else _ship.end.y


## The ship as drawn, on screen (canvas units).
## The ship as drawn, on screen (canvas units). below: only the part of the hull under that height in its own frame
## (for fitting a standing hull by its foot).
func hull_rect(below := INF) -> Rect2:
	if _hull == null or _pts.is_empty():
		return Rect2()
	var t := _hull.global_transform
	var r := Rect2()
	var first := true
	for p in _pts:
		if p.y > below:
			continue
		var q := main.cam.unproject_position(t * p)
		r = Rect2(q, Vector2.ZERO) if first else r.expand(q)
		first = false
	return r


## Where the cards go: the row under the rail, down to the area's foot.
func card_rect() -> Rect2:
	return _card


## One card's size for that row (3:5, the row's height).
func card_size() -> Vector2:
	return Vector2(_card.size.y * CARD_ASPECT, _card.size.y)


## The rail: its span across, from its top to where the clamps hold a card's top edge.
func rail_rect() -> Rect2:
	return _railr


func strip_rect() -> Rect2:
	return _strip


## The cards' centres across (canvas units), as the trade screen has them now (scrolled, overlapping): a clamp rides
## the rail over each one on the rail; others have none. Cheap enough to call every frame of a scroll.
func set_hangers(xs: PackedFloat32Array) -> void:
	_hang_x = xs
	_lay_hangers()


func _lay_hangers() -> void:
	var mm := _hangers.multimesh
	var keep := PackedFloat32Array()
	for x in _hang_x:
		if x >= _railr.position.x + 8.0 and x <= _railr.end.x - 8.0:
			keep.append(x)
	mm.instance_count = keep.size()
	var k := clampf(card_size().x / 160.0, 0.5, 1.6) # the jaw about a third of a card across
	for i in keep.size():
		var p := _at(Vector2(keep[i], _railr.position.y))
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(k, 1, 1)), Vector3((p.x - _rail.position.x) / _s, 0, 0)))


## A screen point at the ship's depth, in the camera's (this node's) frame.
func _at(p: Vector2) -> Vector3:
	return main.cam.to_local(main.cam.project_position(p, DEPTH))


func _model_box(n: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for c in n.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		var t := Transform3D.IDENTITY
		var p: Node = mi
		while p != n and p != null:
			t = (p as Node3D).transform * t
			p = p.get_parent()
		var b: AABB = t * mi.get_aabb()
		out = b if first else out.merge(b)
		first = false
	return out


## The hold's numbers: used now, used after the deal on the table, capacity; money now and after, fuel.
func set_readouts(money: int, money_after: int, money_ok: bool, used: int, used_after: int, cap: int, fuel: float, fuel_max: float) -> void:
	_used = used
	_after = used_after
	if cap != _cap:
		_cap = cap
		_lay_berths()
	else:
		_colour_berths()
	(_labels["money"] as Label).text = _thousands(money)
	var dm := money_after - money
	var ma := _labels["money_after"] as Label
	ma.text = "" if dm == 0 else ("%+d" % dm)
	ma.visible = dm != 0
	ma.modulate = Color(1.0, 0.4, 0.3) if not money_ok else (Color(0.5, 1.0, 0.6) if dm > 0 else Color(1.0, 0.55, 0.4))
	(_labels["hold"] as Label).text = "%d/%d" % [used_after, cap]
	(_labels["hold"] as Label).modulate = TEAL if used_after != used else Color.WHITE
	(_labels["fuel"] as Label).text = "%d/%d" % [roundi(fuel), roundi(fuel_max)]
	_lay_readouts()


static func _thousands(v: int) -> String:
	var s := str(absi(v))
	var o := ""
	while s.length() > 3:
		o = "," + s.substr(s.length() - 3) + o
		s = s.substr(0, s.length() - 3)
	return ("-" if v < 0 else "") + s + o


func _lay_readouts() -> void:
	if overlay == null or _strip.size == Vector2.ZERO:
		return
	var fs := int(clampf(_strip.size.y * 0.62, 26.0, 60.0))
	for k in ["money", "money_after", "hold", "fuel"]:
		(_labels[k] as Label).add_theme_font_size_override("font_size", fs)
	for k in ["icon_coin", "icon_crate", "icon_fuel"]:
		(_labels[k] as Control).custom_minimum_size = Vector2.ONE * fs
	_strip_box.position = _strip.position
	_strip_box.size = _strip.size
	_strip_box.custom_minimum_size = _strip.size


## One berth lamp per unit of capacity along the sill: one row up to 40, two rows past that.
func _lay_berths() -> void:
	var mm := _berths.multimesh
	mm.instance_count = _cap
	if _cap <= 0:
		return
	var rows := 1 if _cap <= 40 else 2
	var per := ceili(float(_cap) / rows)
	var span := _bay_w - 0.6
	var pitch := span / per
	var lw := minf(pitch * 0.72, 0.55)
	var lh := 0.36 if rows == 1 else 0.26
	for i in _cap:
		var r := i / per
		var j := i % per
		var x := -span * 0.5 + pitch * (j + 0.5)
		var z := -H * 0.5 - SILL * (0.5 if rows == 1 else (0.3 + 0.4 * r))
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(lw, lh, 1)), Vector3(x, z, 0.56))) # (authored facing the camera)
	_colour_berths()


## The hold's doors: 0 shut, 1 open (for the landing and lift-off). The berth lamps and the spilled light dim with them.
func set_open(t: float) -> void:
	_open = clampf(t, 0.0, 1.0)
	_set_doors()
	_colour_berths()
	_spill.visible = _open > 0.01
	_spill.transparency = 1.0 - _open
	_light.light_energy = 2.6 * _open


func _set_doors() -> void:
	if _doors.is_empty():
		return
	var shut := 1.0 - _open
	for i in 2:
		var d := _doors[i]
		d.visible = shut > 0.001
		var up := i == 0
		# a leaf's mesh runs from its edge (y 0) to H/2: the upper leaf turned over, hung from the top, the lower from the
		# bottom, each drawn shut x its length so it rolls into its edge
		d.transform = Transform3D(Basis(Vector3.BACK, PI if up else 0.0).scaled(Vector3(_stretch, shut, 1.0)),
			Vector3(0, H * 0.5 if up else -H * 0.5, 0))


func _colour_berths() -> void:
	var mm := _berths.multimesh
	for i in mm.instance_count:
		var c := EMPTY
		if i < mini(_used, _after):
			c = AMBER
		elif i < _after:
			c = TEAL # coming aboard
		elif i < _used:
			c = GONE # going down to the planet
		mm.set_instance_color(i, EMPTY.lerp(c, _open))
