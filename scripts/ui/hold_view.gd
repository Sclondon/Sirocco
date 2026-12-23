class_name HoldView
extends Node3D
## Your ship over the port with its cargo hold open (the user, 2026-12-23, of the trade screen: "we need to make the
## top ui part look like your ship and cargo hold"). The hull you fly, its own model, hangs across the top of the
## screen, seen from under its belly (a standing hull such as the Barge from the side), over the planet below; in
## front of it one hold interior (assets/models/hold/hold.glb, tools/build_hold.py, shared by every hull) stands open
## toward the camera, framed by plating in that ship's own material, so your cargo cards stand in a lit bay. Berth
## lamps along the sill show the hold's size, one per unit (filled lit, coming aboard teal, going down dim); money,
## hold and fuel are read out on a bronze strip in the plating over the bay, previewing the deal.
##
## It is a child of Main's camera (the port's view, PortView, places the camera), drawn in the live world, so the
## planet and its sun are behind it and light it. The trade screen places its cards in card_rect().
## Use: var hv := HoldView.new(); hv.setup(main); hv.set_hull(run.kind); hv.layout(area) each time the screen or
## the area changes; set_readouts(...) when the deal changes; hv.overlay is the readouts' Control (add it over the
## port). hv.visible = false when not docked. Numbers Claude's.

const DEPTH := 30.0 # m from the camera to the bay's opening
const W := 10.0 # the authored opening (tools/build_hold.py)
const H := 4.6
const D := 3.0
const SILL := 1.0 # plating under the opening (authored metres)
const RIB_GAP := 2.0 # authored metres between ribs
const HULL_SPAN := 1.3 # the hull's length against the bay's width, as seen (bow and stern past the jambs)
const BELOW := 0.06 # of the area's height the hull's belly reaches under it
const HULL_TALL := 1.3 # the hull drawn this many times the height from the area's top to its belly, so it wraps the hold
const TILT := -0.15 # rad: a standing hull's belly turned toward the camera (seen a little from below)
const BELLY_DOWN := 0.5 # rad: a lying hull is seen from under its belly, turned this far down toward the planet
const SIDE := 0.1 # of the area's width each side left to the hull's ends (bow and stern beyond the jambs)
const STRIP_FRAC := 0.27 # of the area's height for the plating and readout strip over the bay

const SHINE_LAYER := 1 << 16 # render layer 17: the hull and hold, lit by the planetshine and the bay's light alone

## Draw order of the hold's parts over the hull, back to front.
const ORDER := {"Shell": 1, "Rails": 2, "FloorLight": 2, "Clamp": 3, "Rib": 4, "Lamp": 5, "Door": 6, "Lintel": 7,
	"Sill": 7, "JambL": 7, "JambR": 7, "Strip": 8}

const AMBER := Color(1.0, 0.72, 0.35)
const TEAL := Color(0.35, 1.0, 0.85)
const GONE := Color(0.55, 0.18, 0.1)
const EMPTY := Color(0.09, 0.08, 0.07)

var main: Main
var overlay: Control # the readouts, in screen space
var _kind := -1
var _hull: Node3D
var _bay: Node3D # the hold: its origin the opening's centre, scaled so the opening is H tall
var _parts := {} # name -> MeshInstance3D from the glb
var _ribs: Array[MultiMeshInstance3D] = []
var _berths: MultiMeshInstance3D
var _light: OmniLight3D
var _shine: DirectionalLight3D
var _area := Rect2()
var _card := Rect2()
var _strip := Rect2()
var _stretch := 1.0
var _cap := 0
var _used := 0
var _after := 0
var _labels := {}
var _draw := {} # name -> the MeshInstance3D or MultiMeshInstance3D drawing that part
var _open := 1.0
var _doors: Array[MeshInstance3D] = [] # the upper leaf, then the lower


func setup(m: Main) -> void:
	main = m
	m.cam.add_child(self)
	_bay = Node3D.new()
	add_child(_bay)
	var glb: Node = (load("res://assets/models/hold/hold.glb") as PackedScene).instantiate()
	for c in glb.find_children("*", "MeshInstance3D", true, false):
		_parts[String(c.name)] = c
	for k in ["Shell", "Rails", "FloorLight", "Lintel", "Strip", "Sill", "JambL", "JambR", "Door"]:
		var mi: MeshInstance3D = _parts[k]
		mi.get_parent().remove_child(mi)
		mi.transform = Transform3D.IDENTITY
		_bay.add_child(mi)
		_draw[k] = mi
	for k in ["Rib", "Clamp", "Lamp"]:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = (_parts[k] as MeshInstance3D).mesh
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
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
	# the hold stands inside the hull, so it is drawn over it, back to front (no depth test; the shell has only inward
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
	_set_doors()
	# a warm light inside the bay, so its ribs and floor read and the cards stand in light
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.8, 0.6)
	_light.light_energy = 1.6
	_light.position = Vector3(0, H * 0.3, -D * 0.2)
	_bay.add_child(_light)
	# planetshine: the ships' light comes from above, so the belly over the world would be black against space; the
	# world below lights it, in its colour, and only it (its own render layer)
	_shine = DirectionalLight3D.new()
	_shine.light_cull_mask = SHINE_LAYER
	_shine.light_energy = 0.9
	_shine.basis = Basis.looking_at(Vector3(0.25, 0.75, -0.6))
	add_child(_shine)
	_light.light_cull_mask = SHINE_LAYER
	for c in _bay.find_children("*", "GeometryInstance3D", true, false):
		(c as VisualInstance3D).layers = SHINE_LAYER
	overlay = Control.new()
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.theme = Skins.theme("desert")
	for k in ["money", "money_after", "hold", "fuel"]:
		var l := Label.new()
		overlay.add_child(l)
		_labels[k] = l


## Show hull h (Data.HULLS): its own model behind the hold, the plating round the bay in its material.
func set_hull(h: int) -> void:
	if h == _kind:
		return
	_kind = h
	if _hull != null:
		_hull.queue_free()
	_hull = Models.fleet(String(Data.HULLS[h]["model"]))
	add_child(_hull)
	for c in _hull.find_children("*", "GeometryInstance3D", true, false):
		(c as VisualInstance3D).layers = 1 | SHINE_LAYER # (the ships' far light, and the planetshine)
	# the plating round the opening in the hull's own colour (its texture's mean, a little worn darker; its texture laid on
	# triplanar read as camouflage noise)
	var src := _hull_material(_hull)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.45, 0.4, 0.34)
	if src != null:
		m.albedo_color = _mean_colour(src) * 0.85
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


## Fit the ship and hold into `area` (screen pixels: the trade screen's upper part, readouts and cargo together):
## the strip of plating with the readouts across its top, the bay's opening below, the sill with the berth lamps
## under it, a little of the hull's ends at each side. card_rect() is then where the cards go.
func layout(area: Rect2) -> void:
	_area = area
	if main == null or main.cam == null:
		return
	if main.docked_at >= 0: # the planetshine in the world's colour
		var look := Data.planet_look(main.docked_at)
		var col: Color = look.get("dot", look.get("chart", Color(0.9, 0.8, 0.7)))
		_shine.light_color = col.lerp(Color.WHITE, 0.45)
	var top_h := area.size.y * STRIP_FRAC
	var open_h := (area.size.y - top_h) / (1.0 + SILL / H)
	var side := area.size.x * SIDE
	_card = Rect2(area.position + Vector2(side, top_h), Vector2(area.size.x - side * 2.0, open_h))
	# the opening at DEPTH, from the card rect's corners
	var a := _at(_card.position)
	var b := _at(_card.end)
	var s := absf(a.y - b.y) / H
	var wide := absf(b.x - a.x) / s
	_stretch = wide / W
	_bay.scale = Vector3.ONE * s
	_bay.position = Vector3((a.x + b.x) * 0.5, (a.y + b.y) * 0.5, -DEPTH)
	for k in ["Shell", "Rails", "FloorLight", "Lintel", "Strip", "Sill"]:
		(_parts[k] as MeshInstance3D).scale = Vector3(_stretch, 1, 1)
	(_parts["JambL"] as MeshInstance3D).position.x = -(wide - W) * 0.5
	(_parts["JambR"] as MeshInstance3D).position.x = (wide - W) * 0.5
	_set_doors()
	# ribs, a cradle between each pair and a lamp on each
	var n := maxi(2, int(round(wide / RIB_GAP)) + 1)
	for k in 3:
		var mm := _ribs[k].multimesh
		mm.instance_count = n if k != 1 else n - 1
		for i in mm.instance_count:
			var x := -wide * 0.5 + 0.2 + (wide - 0.4) * (float(i) + (0.5 if k == 1 else 0.0)) / float(n - 1)
			mm.set_instance_transform(i, Transform3D(Basis(), Vector3(x, 0, 0)))
	_light.omni_range = maxf(7.0, wide * 0.6) * s
	_place_hull(s, wide / (1.0 - SIDE * 2.0))
	_lay_berths()
	# the strip's rect on screen, for the readouts (the bronze plate in the lintel: Blender y -0.62 is Godot z 0.62)
	var tl := main.cam.unproject_position(to_global(_bay.transform * Vector3(-wide * 0.5 + 0.3, H * 0.5 + 1.32, 0.62)))
	var br := main.cam.unproject_position(to_global(_bay.transform * Vector3(wide * 0.5 - 0.3, H * 0.5 + 0.28, 0.62)))
	_strip = Rect2(tl, br - tl).abs()
	_lay_readouts()


## The hull's box as drawn, on screen (for checks).
func hull_rect() -> Rect2:
	if _hull == null:
		return Rect2()
	var b := _model_box(_hull)
	var r := Rect2()
	for i in 8:
		var p := main.cam.unproject_position(_hull.global_transform * b.get_endpoint(i))
		r = Rect2(p, Vector2.ZERO) if i == 0 else r.expand(p)
	return r


func card_rect() -> Rect2:
	return _card


func strip_rect() -> Rect2:
	return _strip


## A screen point at the opening's depth, in the camera's (this node's) frame.
func _at(p: Vector2) -> Vector3:
	return main.cam.to_local(main.cam.project_position(p, DEPTH))


## The hull behind the bay: its length `span` (authored metres of the bay, times s) across, nose to the right.
func _place_hull(s: float, span: float) -> void:
	if _hull == null:
		return
	_hull.transform = Transform3D.IDENTITY
	var box := _model_box(_hull)
	var k := span * s * HULL_SPAN / maxf(box.size.z, 0.01)
	var standing := box.size.y > box.size.z
	var yaw := Basis(Vector3.UP, -PI * 0.5) # nose (-Z) to the screen's right
	var basis: Basis
	var deep: float # how far the hull reaches toward the camera from its centre
	if standing:
		basis = Basis(Vector3.RIGHT, TILT) * yaw
		deep = box.size.x * 0.5
	else:
		basis = Basis(Vector3.RIGHT, -(PI * 0.5 - BELLY_DOWN)) * yaw # the belly toward the camera, tipped down
		deep = box.size.y * 0.5 * sin(PI * 0.5 - BELLY_DOWN) + box.size.x * 0.5 * cos(PI * 0.5 - BELLY_DOWN)
	# the hold is inside the hull: its near side (belly, or flank) at the opening, its centre behind; grown by how much
	# further off that centre is, so it spans HULL_SPAN of the area as seen
	var far := DEPTH + deep * k
	k *= far / DEPTH
	far = DEPTH + deep * k
	basis = basis.scaled_local(Vector3.ONE * k)
	var c := box.get_center()
	var mid := _at(_area.get_center()) * (far / DEPTH)
	var at := Vector3(mid.x, mid.y, -far)
	if standing: # its lower end just under the sill
		var low := _at(Vector2(_area.get_center().x, _area.end.y)) * (far / DEPTH)
		at.y = low.y + (c.y - box.position.y) * k * cos(TILT)
	_hull.transform = Transform3D(basis, at - basis * c)
	# then fitted as drawn: at least HULL_SPAN of the bay's width across and HULL_TALL of its height, centred on it, its
	# lower edge a little under the sill,
	# so every hull, lying or standing, is seen to wrap the hold the same way
	var want_y := _area.end.y + _area.size.y * BELOW
	var want_h := (want_y - _area.position.y) * HULL_TALL
	for i in 3:
		var r := hull_rect()
		if r.size.y <= 1.0:
			break
		var f := maxf(want_h / r.size.y, _card.size.x * HULL_SPAN / maxf(r.size.x, 1.0)) # (covers the hold both ways)
		var mid_w := _hull.transform * c
		var t := _hull.transform
		t.basis = t.basis.scaled(Vector3.ONE * f)
		t.origin = mid_w - t.basis * c
		_hull.transform = t
		r = hull_rect()
		var d := -(_hull.transform * c).z / DEPTH # how far off the hull's centre is, against the opening
		var shift := _at(Vector2(_area.get_center().x, want_y)) - _at(Vector2(r.get_center().x, r.end.y))
		_hull.position += Vector3(shift.x, shift.y, 0.0) * d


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
	var r := _strip
	var h := r.size.y
	var fs := int(clampf(h * 0.55, 14.0, 60.0))
	var cols := [["money", 0.06], ["money_after", 0.28], ["hold", 0.48], ["fuel", 0.76]]
	for c in cols:
		var l := _labels[c[0]] as Label
		l.add_theme_font_size_override("font_size", fs)
		l.position = Vector2(r.position.x + r.size.x * float(c[1]), r.position.y + (h - fs * 1.25) * 0.5)


## One berth lamp per unit of capacity in the sill's channel: one row up to 30, two rows past that.
func _lay_berths() -> void:
	var mm := _berths.multimesh
	mm.instance_count = _cap
	if _cap <= 0:
		return
	var wide := W * _stretch
	var rows := 1 if _cap <= 30 else 2
	var per := ceili(float(_cap) / rows)
	var span := wide - 0.6
	var pitch := span / per
	var lw := minf(pitch * 0.72, 0.55)
	var lh := 0.28 if rows == 1 else 0.2
	for i in _cap:
		var r := i / per
		var j := i % per
		var x := -span * 0.5 + pitch * (j + 0.5)
		var z := -H * 0.5 - SILL * (0.5 if rows == 1 else (0.32 + 0.36 * r))
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(lw, lh, 1)), Vector3(x, z, 0.56))) # (authored facing the camera)
	_colour_berths()


## The hold's doors: 0 shut, 1 open (for the landing and lift-off). The berth lamps dim with them.
func set_open(t: float) -> void:
	_open = clampf(t, 0.0, 1.0)
	_set_doors()
	_colour_berths()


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
