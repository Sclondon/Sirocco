class_name ConsoleModel
extends SubViewport
## The flight console as a 3D model: one carved desk across the bottom of the screen (assets/models/console_v4.glb,
## built by tools/build_console_v4.py, which lists its parts; the user approved it 2026-12-23), seen from above through
## the glb's own camera (ConsoleEye), in a little world of its own. This moves its parts (the stick leans, the fold
## lever flips up, fire and the keys sink), lights its lamps (the collar's hull, fuel and fold segments, the fold
## lamps, the keys' symbols, the fire dome), shows the fitted modules or their blank covers (`fit`, from ShipModules),
## and says where each part is drawn (`point`, `glass`), so Console can match touches to parts through the same
## camera. The round glass is not drawn here: Console lays ConsoleScreen's picture over it in 2D (`glass`), so the
## screen can change every frame without drawing the desk again.
##
## Decision (Claude's pick, after Gulp's panel): a SubViewport with its own World3D and a clear background, shown as a
## texture by a Control. It is drawn only when something on it moves or lights (`show_state` asks for one frame), not
## every frame. Its picture is at most RENDER_PIXELS pixels, MSAA off, scaled up to the strip: on a 3x phone that keeps
## the console within its memory share (a39bb968bb09ec517's measure: ~8 MB in all, render target included). The paint
## is the baked atlas drawn by the one unshaded console shader (shaders/console.gdshader), so the little world needs no
## lights; every glowing part has its own copy of the material for its `glow`.
##
## Held sideways (`split`): the upright view is drawn and cut at the two seams of the centre shelf (SEAM_L, SEAM_R);
## the helm goes to the left corner, the rack to the right and the centre to the middle, the view open between. Cutting
## one picture (not moving parts) keeps each part's perspective as it is upright.

const MODEL := "res://assets/models/console_v4.glb"
const ATLAS := "res://assets/console/console_v4_atlas.png"
const SHADER := "res://shaders/console.gdshader"
## The strip's width over its height as the glb's camera frames it (CAM_ASPECT in the builder).
const ASPECT := 390.0 / 200.0
## Where the centre shelf's seams are (Godot: x, up, -y of Blender), for the sideways cut.
const SEAM_L := Vector3(-1.5, 0.3, -0.3)
const SEAM_R := Vector3(1.5, 0.3, -0.3)
## The most pixels the 3D picture has (it is scaled up past that): ~800 x 450.
const RENDER_PIXELS := 360000
const SHINE := {"ceramic": 0.12, "bronze": 0.6}
## How far the stick leans pushed right over (radians), how far fire and the keys sink (m, along their normals).
const STICK_LEAN := 0.38
const FIRE_SINK := 0.07
const KEY_SINK := 0.05
## Light colours (added over the paint).
const FIRE_REST := Color(0.55, 0.07, 0.02)
const FIRE_HELD := Color(1.3, 0.33, 0.08)
const FOLD_GLOW := Color(0.55, 0.35, 1.0)
const KEY_GLOW := Color(0.1, 0.45, 0.42)
## The gauge tubes over the fold lever (tools/build_console_v4.py "Tanks"): the shield, large, and fuel (the spice).
const TANK_COL := {"Shield": Color(0.42, 0.78, 1.0)} # (fuel is the bubble: FuelBubble, drawn in 2D)
const TANK_LOW := Color(1.0, 0.12, 0.06)
## Held sideways the panel is drawn TANKS_WIDE about the place where the screen's right edge crosses its face
## (TANKS_EDGE m right of its pivot, the builder's TANK_EDGE), so its left edge clears the seam and the bubble stays on
## screen (the panel runs on past the edge since 2026-12-23).
const TANKS_WIDE := 0.86
const TANKS_EDGE := 2.12
var _tanks: Node3D
var _tanks_rest := Transform3D()
const HULL_LOW := Color(1.0, 0.15, 0.06)
## Keys that are always usable (never dimmed): the chart and the ship viewer.
const ALWAYS := ["Chart", "View", "Ship"]

var split := false
var cut_l := 0.0 # the seams in the strip, upright (canvas units)
var cut_r := 0.0
var _model: Node3D
var _camera: Camera3D
var _stick: Node3D
var _fire: Node3D
var _fire_rest := Transform3D()
var _lever: Node3D
var _lo := Vector3.ZERO
var _hi := Vector3.ZERO
var _screen: MeshInstance3D
var _keys := {} # name -> [node, rest transform]
var _glows := {} # part name -> [ShaderMaterial, ...]
var _view := Vector2.ZERO # the upright view's size (canvas units)
var _strip := Vector2.ZERO # the strip's size (canvas units)
var _kick := 0.0
var _last := {} # what was drawn last: a key per part, so a frame is drawn only when one changes
var _dirty := true
## Frames asked for so far (for checks: the desk is drawn only when something on it changed).
var draws := 0
## The leave plate left of the radar (tools/build_console_v4.py "Plate", at the back of the helm shelf): moved between
## PlateLo (folded under the desk) and PlateHi (standing); the shutter over its slot opens first. While it stands, the
## part above the strip is drawn by a second small picture (_top: the same world, a camera with the desk camera's lens
## shifted up over the strip's whole width), updated only when the desk draws and only while the plate is out.
const SHUTTER_OPEN := -1.83 # radians about the hinge
const PLATE_SINK := 0.07    # m it gives when pressed
const PLATE_LIT := Color(1.0, 0.62, 0.2) * 1.5
const TOP_K := 0.36         # the picture above the strip: this share of the strip's height (held sideways TOP_K_WIDE)
const TOP_K_WIDE := 0.56
const PLATE_WIDE := 1.82    # held sideways the desk is drawn small: the plate stands this much larger (52 px or more)
## Held sideways the plate and the ledger are each drawn by a small picture of their own (SOLO: their meshes on an
## extra render layer the desk's cameras leave out then): the plate stands just left of the radar's piece (SOLO_GAP
## canvas units off it), level with where it stands upright; the ledger is drawn LEDGER_WIDE about the screen's left
## edge (LEDGER_EDGE m left of its pivot), drawn under the desk where it stands, so it may run past the helm's piece
## into the open view (the coordinator, 2026-12-23: digits ~10 px or more held sideways).
const SOLO := {"Plate": 1 << 1, "Ledger": 1 << 2}
const SOLO_GAP := 4.0
const LEDGER_WIDE := 2.0
const LEDGER_EDGE := -2.15
var _solo := {} # name -> {vp, cam, rect (view units), at (strip units: where rect's corner is drawn)}
var _ledger: Node3D
var _ledger_rest := Transform3D()
var _plate: Node3D
var _plate_lo := Transform3D()
var _plate_hi := Transform3D()
var _shutter: Node3D
var _shutter_rest := Transform3D()
var _plate_pos := 0.0
var _top: SubViewport
var _top_cam: Camera3D
var _top_rect := Rect2() # in the upright view (canvas units): above the strip, its whole width


func _init() -> void:
	own_world_3d = true
	transparent_bg = true
	msaa_3d = Viewport.MSAA_DISABLED
	render_target_update_mode = SubViewport.UPDATE_ONCE
	_model = (load(MODEL) as PackedScene).instantiate()
	add_child(_model)
	_camera = _model.find_children("*", "Camera3D", true, false)[0] as Camera3D
	_camera.keep_aspect = Camera3D.KEEP_HEIGHT # (glTF carries the vertical field of view)
	_camera.current = true
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_CLEAR_COLOR
	add_child(world)
	_stick = _node("Stick")
	_fire = _node("Fire")
	_fire_rest = _fire.transform
	_lever = _node("FoldLever")
	_lo = _node("FoldLo").position
	_hi = _node("FoldHi").position
	_lever.position = _lo
	_screen = _node("Screen") as MeshInstance3D
	_screen.visible = false # (Console draws the screen's picture over it)
	for named in ["Chart", "View", "Ship", "Launch"]:
		var k := _node(named)
		_keys[named] = [k, k.transform]
	_plate = _node("Plate")
	if _plate != null:
		_plate_hi = _node("PlateHi").transform
		_plate_lo = _node("PlateLo").transform
		_plate.transform = _plate_lo
		_shutter = _node("PlateShutter")
		_shutter_rest = _shutter.transform
	_tanks = _node("Tanks")
	if _tanks != null:
		_tanks_rest = _tanks.transform
	_ledger = _node("Ledger")
	if _ledger != null:
		_ledger_rest = _ledger.transform
	for named: String in SOLO:
		var n := _node(named)
		if n == null:
			continue
		for mi: VisualInstance3D in n.find_children("*", "VisualInstance3D", true, false):
			mi.layers = int(SOLO[named]) # (only its own layer: a camera sees what shares any bit with its mask)
		var vp := SubViewport.new()
		vp.transparent_bg = true
		vp.msaa_3d = Viewport.MSAA_DISABLED
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		vp.size = Vector2i(2, 2)
		var cam := Camera3D.new()
		cam.projection = Camera3D.PROJECTION_FRUSTUM
		cam.keep_aspect = Camera3D.KEEP_WIDTH
		cam.cull_mask = int(SOLO[named])
		vp.add_child(cam)
		add_child(vp)
		cam.current = true
		_solo[named] = {"vp": vp, "cam": cam, "rect": Rect2(), "at": Vector2.ZERO}
	_top = SubViewport.new() # (no world of its own: it shares this one)
	_top.transparent_bg = true
	_top.msaa_3d = Viewport.MSAA_DISABLED
	_top.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_top.size = Vector2i(2, 2)
	_top_cam = Camera3D.new()
	_top_cam.projection = Camera3D.PROJECTION_FRUSTUM
	_top_cam.keep_aspect = Camera3D.KEEP_WIDTH
	_top.add_child(_top_cam)
	add_child(_top)
	_top_cam.current = true
	_paint()


func _node(named: String) -> Node3D:
	return _model.find_child(named, true, false) as Node3D


# One material per paint for most parts; every glowing part (names ending Glow or Sign, the gauge segments) its own.
func _paint() -> void:
	var shader: Shader = load(SHADER)
	var atlas: Texture2D = load(ATLAS)
	var shared := {}
	for mesh: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		if mesh == _screen:
			continue
		var own := mesh.name.ends_with("Glow") or mesh.name.ends_with("Sign") or mesh.name.begins_with("Gauge")
		var tank := String(mesh.name).trim_prefix("Gauge").trim_suffix("Glow")
		for s in mesh.mesh.get_surface_count():
			var named := mesh.mesh.surface_get_material(s).resource_name
			var m: ShaderMaterial = shared.get(named)
			if m == null or own:
				m = ShaderMaterial.new()
				m.shader = shader
				m.set_shader_parameter(&"atlas", atlas)
				m.set_shader_parameter(&"shine", SHINE.get(named, 0.3))
				if not own:
					shared[named] = m
			mesh.set_surface_override_material(s, m)
			if own:
				(_glows.get_or_add(String(mesh.name), []) as Array).append(m)
			if TANK_COL.has(tank) and _node("Tank%sLo" % tank) != null: # (its level: the shader's cut, set once in the tree)
				_fills.append([m, mesh, _node("Tank%sLo" % tank), _node("Tank%sHi" % tank)])


## Is there a part of this name (a module ShipModules can fit)?
func has_part(named: String) -> bool:
	return _node(named) != null


## Shows the modules fitted (socket name -> ShipModules row) and blank covers on the sockets left empty.
func fit(slots: Dictionary) -> void:
	var shown := {}
	for socket: String in slots:
		shown[String(slots[socket]["part"])] = true
	for kind: String in ShipModules.SOCKETS:
		for socket: String in ShipModules.SOCKETS[kind]:
			var cover := _node("Blank" + socket)
			if cover:
				cover.visible = not slots.has(socket)
	for r in ShipModules.rows():
		var part := String(r.get("part", ""))
		if part != "" and has_part(part):
			_node(part).visible = shown.has(part)
	_dirty = true


## Lays the view out for a strip of screen (canvas units) and the pixels a canvas unit has. Upright the strip is the
## view; held sideways (`wide`) the view is drawn at the strip's height and cut into three.
func lay_out(strip: Vector2, px_per_unit: float, wide: bool) -> void:
	if strip.x < 2.0 or strip.y < 2.0:
		return
	var view := Vector2(strip.y * ASPECT, strip.y) if wide else strip
	var px := view * px_per_unit
	px *= minf(1.0, sqrt(RENDER_PIXELS / maxf(px.x * px.y, 1.0)))
	var want := Vector2i(maxi(int(px.x), 16), maxi(int(px.y), 16))
	if strip == _strip and view == _view and want == size and split == wide:
		return
	_strip = strip
	_view = view
	split = wide
	size = want
	_dirty = true
	cut_l = _flat(SEAM_L).x
	cut_r = _flat(SEAM_R).x
	if _tanks != null:
		_tanks.transform = _tanks_rest.scaled_local(Vector3.ONE * (TANKS_WIDE if split else 1.0))
		if split:
			_tanks.position.x += (1.0 - TANKS_WIDE) * TANKS_EDGE
	if _ledger != null:
		_ledger.transform = _ledger_rest.scaled_local(Vector3.ONE * (LEDGER_WIDE if split else 1.0))
		if split:
			_ledger.position.x += (1.0 - LEDGER_WIDE) * LEDGER_EDGE
	var mask := 0xFFFFF
	if split:
		for named: String in _solo:
			mask &= ~int(SOLO[named])
	_camera.cull_mask = mask
	_top_cam.cull_mask = mask
	_lay_top()
	_lay_solo()


# The picture above the strip: its whole width (the plate on the left, the gauges on the right), TOP_K
# of the strip high, through a camera with the desk camera's own lens shifted, so its foot meets the strip's top
# exactly. Drawn only when the desk is.
func _lay_top() -> void:
	if _plate == null:
		return
	var k := Vector2(size) / _view
	var e := ceilf(_view.y * (TOP_K_WIDE if split else TOP_K))
	_top_rect = Rect2(0.0, -e, _view.x, e)
	var want := Vector2i(maxi(int(_top_rect.size.x * k.x), 8), maxi(int(e * k.y), 8))
	_top.size = want
	var near := _camera.near
	var p := 2.0 * near * tan(deg_to_rad(_camera.fov) * 0.5) / float(size.y) # (near-plane metres a pixel)
	_top_cam.global_transform = _camera.global_transform
	_top_cam.near = near
	_top_cam.far = _camera.far
	_top_cam.size = want.x * p
	_top_cam.frustum_offset = Vector2((want.x * 0.5 - size.x * 0.5) * p, (size.y * 0.5 + want.y * 0.5) * p)


# Held sideways: each SOLO part's picture framed on its boxes as drawn (the plate's at rest and standing, so it never
# outgrows its picture), and where that picture goes in the strip.
func _lay_solo() -> void:
	for named: String in _solo:
		var sd: Dictionary = _solo[named]
		var vp: SubViewport = sd["vp"]
		if not split:
			vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
			sd["rect"] = Rect2()
			continue
		var n := _node(named)
		var poses: Array = [n.transform]
		if named == "Plate":
			poses = [_plate_tf(0.0, 0.0), _plate_tf(1.0, 0.0)]
		var keep := n.transform
		var r := Rect2()
		var first := true
		for t: Transform3D in poses:
			n.transform = t
			for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
				var box := mi.global_transform * mi.get_aabb()
				for i in 8:
					var q := _flat(box.get_endpoint(i))
					r = Rect2(q, Vector2.ZERO) if first else r.expand(q)
					first = false
		n.transform = keep
		r = r.grow(2.0)
		if named == "Plate": # (the disc and a little of its stem: the stand below would hang in the open view)
			var body := _node("PlateBody") as MeshInstance3D
			n.transform = _plate_tf(1.0, 0.0)
			var bb := Rect2()
			var box := body.global_transform * body.get_aabb()
			for i in 8:
				var q := _flat(box.get_endpoint(i))
				bb = Rect2(q, Vector2.ZERO) if i == 0 else bb.expand(q)
			n.transform = keep
			r.size.y = minf(r.size.y, bb.end.y + bb.size.y * 0.2 - r.position.y)
		sd["rect"] = r
		if named == "Plate": # (its right edge SOLO_GAP short of the radar's piece)
			sd["at"] = Vector2(_strip.x * 0.5 - (cut_r - cut_l) * 0.5 - SOLO_GAP - r.size.x, r.position.y)
		else:
			sd["at"] = r.position
		var k := Vector2(size) / _view
		var want := Vector2i(maxi(int(r.size.x * k.x), 4), maxi(int(r.size.y * k.y), 4))
		vp.size = want
		var cam: Camera3D = sd["cam"]
		var near := _camera.near
		var p := 2.0 * near * tan(deg_to_rad(_camera.fov) * 0.5) / float(size.y)
		cam.global_transform = _camera.global_transform
		cam.near = near
		cam.far = _camera.far
		cam.size = want.x * p
		var c := r.get_center() * k
		cam.frustum_offset = Vector2((c.x - size.x * 0.5) * p, (size.y * 0.5 - c.y) * p)
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE


## Held sideways, the SOLO pictures: [[texture, rect in the strip (canvas units), drawn over the desk]].
func solo_pieces() -> Array:
	var out := []
	if not split:
		return out
	for named: String in _solo:
		var sd: Dictionary = _solo[named]
		var r: Rect2 = sd["rect"]
		if r.has_area():
			out.append([(sd["vp"] as SubViewport).get_texture(), Rect2(sd["at"], r.size), named == "Plate"])
	return out


## Held sideways, the plate's mount: [the foot of its cut stems (strip units), the radar piece's left edge x, the plate's width], or [] —
## Console draws a short bronze arm between them, so the plate is held by the radar's piece, not standing in the air.
func plate_mount() -> Array:
	if not split or not _solo.has("Plate"):
		return []
	var sd: Dictionary = _solo["Plate"]
	var r: Rect2 = sd["rect"]
	if not r.has_area():
		return []
	var at: Vector2 = sd["at"]
	return [at + Vector2(r.size.x * 0.5, r.size.y), _strip.x * 0.5 - (cut_r - cut_l) * 0.5, r.size.x]


# A SOLO part's place drawn as moved (held sideways), or null if it has none.
func _solo_shift(named: String) -> Vector2:
	if not split or not _solo.has(named):
		return Vector2.ZERO
	var sd: Dictionary = _solo[named]
	return (sd["at"] as Vector2) - (sd["rect"] as Rect2).position


func _plate_tf(pos: float, pressed: float) -> Transform3D:
	var o := _plate_lo.origin.lerp(_plate_hi.origin, pos)
	var b := _plate_lo.basis.get_rotation_quaternion().slerp(_plate_hi.basis.get_rotation_quaternion(), clampf(pos, 0.0, 1.0))
	var n := Vector3(0.0, 0.46, 0.89) # (its face's normal, toward the camera)
	return Transform3D(Basis(b).scaled(Vector3.ONE * (PLATE_WIDE if split else 1.0)), o - n * PLATE_SINK * pressed)


## The plate: pos 0 folded .. 1 standing (a little past while it overshoots), the shutter 0 shut .. 1 open, its face
## 0 dark .. 1 lit, pressed 0..1. Draws a frame only when it changed.
func show_plate(pos: float, shutter: float, face: float, pressed: float, near := 1.0, far := 1.0) -> void:
	if _plate == null:
		return
	var t := _plate_tf(pos, pressed)
	var sh := _shutter_rest * Transform3D(Basis(Vector3.RIGHT, SHUTTER_OPEN * shutter), Vector3.ZERO)
	var was_up := _plate_pos > 0.0
	var lit := Vector3(snappedf(face, 0.01), snappedf(near, 0.01), snappedf(far, 0.01))
	if t.is_equal_approx(_plate.transform) and sh.is_equal_approx(_shutter.transform) and typeof(_last.get("plate_face")) == TYPE_VECTOR3 and _last["plate_face"] == lit:
		return
	_plate.transform = t
	_shutter.transform = sh
	_plate_pos = pos
	_last["plate_face"] = lit
	for m: ShaderMaterial in _glows.get("PlateGlow", []):
		m.set_shader_parameter(&"glow", PLATE_LIT * face * near)
	for m: ShaderMaterial in _glows.get("PlateDimGlow", []): # (the far chevron, as FlightGlyphs.LEAVE draws it)
		m.set_shader_parameter(&"glow", PLATE_LIT * face * 0.55 * far)
	if (pos > 0.0) != was_up:
		_lay_top()
	_dirty = true
	render_target_update_mode = SubViewport.UPDATE_ONCE
	draws += 1
	_dirty = false
	_top.render_target_update_mode = SubViewport.UPDATE_ONCE
	_draw_solo()


## The picture above the strip (the plate, the gauges): [[texture, region (its pixels), rect in the strip (canvas
## units)]], held sideways one for each piece (as `pieces`).
func top_pieces() -> Array:
	if _plate == null and _tanks == null:
		return []
	var r := _top_rect
	var tex := _top.get_texture()
	var k := float(_top.size.x) / maxf(r.size.x, 1.0)
	var ph := float(_top.size.y)
	if not split:
		return [[tex, Rect2(0.0, 0.0, _top.size.x, ph), r]]
	var out := []
	for p in [[0.0, cut_l, 0.0], [cut_l, cut_r, _strip.x * 0.5 - (cut_r - cut_l) * 0.5],
			[cut_r, _view.x, _strip.x - (_view.x - cut_r)]]:
		out.append([tex, Rect2(p[0] * k, 0.0, (p[1] - p[0]) * k, ph), Rect2(p[2], r.position.y, p[1] - p[0], r.size.y)])
	return out


## The gauge tubes: per tube ("Shield", "Fuel") [level 0..1, kept 0..1 (fuel: what stays after the set course's fold),
## colour, brightness]; crack 0..1 the shield's glass crack lit. Sets the shader only; show_state draws.
func show_tanks(tubes: Dictionary, crack: float) -> void:
	for f: Array in _fills: # (the tubes' axes in their meshes' own space: now that the model is in the tree)
		var inv := (f[1] as Node3D).global_transform.affine_inverse()
		var a: Vector3 = inv * (f[2] as Node3D).global_position
		(f[0] as ShaderMaterial).set_shader_parameter(&"fill_a", a)
		(f[0] as ShaderMaterial).set_shader_parameter(&"fill_d", inv * (f[3] as Node3D).global_position - a)
	_fills.clear()
	for nm: String in tubes:
		var row: Array = tubes[nm]
		for m: ShaderMaterial in _glows.get("Gauge%sGlow" % nm, []):
			m.set_shader_parameter(&"fill", float(row[0]))
			m.set_shader_parameter(&"fill_keep", float(row[1]))
		_tank_glow["Gauge%sGlow" % nm] = (row[2] as Color) * float(row[3])
		_tank_glow["Gauge%sSign" % nm] = (row[2] as Color) * 0.7 * clampf(float(row[3]), 0.3, 1.5)
		_tank_glow["k" + nm] = Vector2(snappedf(row[0], 0.004), snappedf(row[1], 0.004))
	_tank_glow["GaugeCrackGlow"] = TANK_LOW * 1.6 * crack
	var ck := _node("GaugeCrackGlow")
	if ck != null and ck.visible != (crack > 0.0): # (the crack is there only while the shield is down)
		ck.visible = crack > 0.0
		_dirty = true


var _tank_glow := {}
## The tank is dry (no fold): the fold lever's lamps stay out; otherwise they keep a faint idle glow.
var fold_dead := false
var _fills: Array = [] # [material, mesh, lo, hi] waiting for the tree


## The plate's face as drawn (strip canvas units; above the strip it is negative): its touch area.
func plate_rect() -> Rect2:
	var mi := _node("PlateBody") as MeshInstance3D
	if mi == null:
		return Rect2()
	var box := mi.global_transform * mi.get_aabb()
	var r := Rect2(_flat(box.position), Vector2.ZERO)
	for i in 8:
		r = r.expand(_flat(box.get_endpoint(i)))
	if split: # (held sideways: where its own picture is drawn)
		r.position += _solo_shift("Plate")
		return r
	var c := r.get_center()
	r.position += _piece(c) - c
	return r


# A place in the little world as drawn in the upright view (canvas units).
func _flat(p: Vector3) -> Vector2:
	return _camera.unproject_position(p) * (_view / Vector2(size))


## A place in the little world as drawn in the strip (canvas units from the strip's corner): held sideways, moved
## with its piece.
func to_strip(p: Vector3) -> Vector2:
	return _piece(_flat(p))


func _piece(q: Vector2) -> Vector2:
	if split:
		if q.x > cut_r:
			q.x = _strip.x - (_view.x - q.x)
		elif q.x > cut_l:
			q.x += _strip.x * 0.5 - (cut_r + cut_l) * 0.5
	return q


## The pieces to draw: [[region of the picture (its pixels), rect in the strip (canvas units)]].
func pieces() -> Array:
	if not split:
		return [[Rect2(Vector2.ZERO, Vector2(size)), Rect2(Vector2.ZERO, _strip)]]
	var k := Vector2(size) / _view
	var out := []
	for p in [[0.0, cut_l, 0.0], [cut_l, cut_r, _strip.x * 0.5 - (cut_r - cut_l) * 0.5],
			[cut_r, _view.x, _strip.x - (_view.x - cut_r)]]:
		out.append([Rect2(p[0] * k.x, 0.0, (p[1] - p[0]) * k.x, size.y), Rect2(p[2], 0.0, p[1] - p[0], _strip.y)])
	return out


## Where the rack begins in the strip (canvas units): its seam, or held sideways its piece's left edge.
func rack_x() -> float:
	return _strip.x - (_view.x - cut_r) if split else cut_r


## Is this place across the strip (canvas units) on the desk? Held sideways the view between the pieces is open.
func on_desk(x: float) -> bool:
	for p in pieces():
		var r: Rect2 = p[1]
		if x >= r.position.x and x <= r.end.x:
			return true
	return false


## A part's place in the strip (its pivot): "Stick", "Fire", "FoldLo", "FoldHi", "FoldGrip" (the lever's grip as it
## stands), "Chart", "View", "Ship", "Launch", "Screen" (the glass's middle).
func point(named: String) -> Vector2:
	match named:
		"Stick":
			return to_strip(_stick.global_position)
		"StickTop":
			var grip := _node("StickGrip") as MeshInstance3D
			var box := grip.global_transform * grip.get_aabb()
			return to_strip(box.get_center() + Vector3(0, box.size.y * 0.5, 0))
		"Fire":
			return to_strip(_fire.get_parent_node_3d().global_transform * _fire_rest.origin)
		"FoldLo", "FoldHi":
			return to_strip(_lever.get_parent_node_3d().to_global(_lo if named == "FoldLo" else _hi))
		"FoldGrip":
			var g := _node("FoldGrip") as MeshInstance3D
			return to_strip(g.global_transform * g.get_aabb().get_center())
		"Screen":
			return glass()["c"]
		_:
			if _keys.has(named):
				var k: Node3D = _keys[named][0]
				return to_strip(k.get_parent_node_3d().global_transform * (_keys[named][1] as Transform3D).origin)
			var n := _node(named) # (any other part or marker: "Bubble", "BubbleRim")
			if n != null and named.begins_with("Ledger"): # (held sideways drawn in its own picture, where it stands)
				return _flat(n.global_position)
			if n != null:
				return to_strip(n.global_position)
	return Vector2.ZERO


## The grip of the fold lever at rest and thrown (strip places), for the lever's touch band.
func lever_band() -> Array:
	var at := _lever.position
	var out := []
	for p in [_lo, _hi]:
		_lever.position = p
		out.append(point("FoldGrip"))
	_lever.position = at
	return out


## How many canvas units a metre of the desk is, near the middle.
func px_per_metre() -> float:
	return _flat(Vector3(-0.5, 0.2, 0.0)).distance_to(_flat(Vector3(0.5, 0.2, 0.0)))


## The round glass as drawn: its middle `c`, `u` and `v` (the strip offsets of the glass's right and lower rims from
## the middle, so a point's place on the glass is c + u x s + v x t for s, t in -1..1), and its triangles (`points`,
## `uvs`, `index`) for drawing ConsoleScreen's picture on it.
func glass() -> Dictionary:
	var arr := _screen.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var index: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var xf := _screen.global_transform
	var pts := PackedVector2Array()
	for v in verts:
		pts.append(to_strip(xf * v))
	# the middle and the rims from the UVs (0..1 across the disc)
	var c := Vector2.ZERO
	var best := [INF, INF, INF]
	var at := [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
	for i in uvs.size():
		var d := [uvs[i].distance_to(Vector2(0.5, 0.5)), uvs[i].distance_to(Vector2(1.0, 0.5)), uvs[i].distance_to(Vector2(0.5, 1.0))]
		for k in 3:
			if d[k] < best[k]:
				best[k] = d[k]
				at[k] = pts[i]
	c = at[0]
	# the glass's own rim as drawn: its outermost vertices in order round the disc, and their middle (the dome's top
	# is not it: seen from above, the raised middle sits off the rim's centre)
	var far := 0.0
	for q in uvs:
		far = maxf(far, q.distance_to(Vector2(0.5, 0.5)))
	var ring := []
	for i in uvs.size():
		var o := uvs[i] - Vector2(0.5, 0.5)
		if o.length() >= far - 0.002:
			ring.append([o.angle(), pts[i]])
	ring.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var rim := PackedVector2Array()
	var rc := Vector2.ZERO
	for k in ring.size():
		if k > 0 and absf(float(ring[k][0]) - float(ring[k - 1][0])) < 0.0001:
			continue # (a seam's doubled vertex)
		rim.append(ring[k][1])
		rc += ring[k][1]
	if rim.size() > 0:
		rc /= rim.size()
	return {"c": c, "u": at[1] - c, "v": at[2] - c, "points": pts, "uvs": uvs, "index": index, "rim": rim, "rim_c": rc}


## Moves the parts and lights the lamps; draws one frame only if something changed. stick: x right, y up (-1..1);
## lever 0 at rest (down) .. 1 thrown (up); charge 0..1 while the drive charges; hull, fuel 0..1; keys: name ->
## [lit, pressed 0..1].
func show_state(stick: Vector2, lever: float, fire: bool, charging: bool, charge: float, folding: bool,
		hull: float, fuel: float, keys: Dictionary, delta: float) -> void:
	var ease := 1.0 - exp(-22.0 * delta)
	var t := Time.get_ticks_msec() * 0.001
	_stick.rotation.x = lerpf(_stick.rotation.x, -stick.y * STICK_LEAN, ease)
	_stick.rotation.z = lerpf(_stick.rotation.z, -stick.x * STICK_LEAN, ease)
	_kick *= exp(-14.0 * delta)
	if _kick < 0.002:
		_kick = 0.0
	_lever.position = _lo.lerp(_hi, clampf(lever + _kick, -0.06, 1.0))
	var sink := FIRE_SINK if fire else 0.0
	_fire.transform = _fire_rest.translated_local(Vector3(0, -sink, 0))
	var glow := {"FireGlow": FIRE_HELD * (1.0 + 0.25 * sin(t * 30.0)) if fire else FIRE_REST}
	for named: String in _tank_glow:
		if _tank_glow[named] is Color:
			glow[named] = _tank_glow[named]
	for k in 5:
		var on := 0.0
		if folding:
			on = 0.75 + 0.25 * sin(t * 9.0 - k * 0.9)
		elif charging:
			on = clampf(charge * 5.0 - k, 0.0, 1.0)
		elif not fold_dead:
			on = 0.12 # (ready: a faint glow; dry: dark)
		glow["FoldLamp%dGlow" % (k + 1)] = FOLD_GLOW * on * 1.4
	for named: String in keys:
		if not _keys.has(named):
			continue
		var lit: bool = keys[named][0] or ALWAYS.has(named)
		var pressed: float = keys[named][1]
		var k: Node3D = _keys[named][0]
		k.transform = (_keys[named][1] as Transform3D).translated_local(Vector3(0, -KEY_SINK * pressed, 0))
		# a usable key's symbol glows teal (brighter while pressed); one that can't be used now stays dull bronze
		glow[named + "Glow"] = KEY_GLOW * (1.0 + pressed) if lit else Color.BLACK
		if (keys[named] as Array).size() > 2: # (parts of the key's symbol lit on their own: the overlay key's)
			for part: String in keys[named][2]:
				glow[part] = (keys[named][2][part] as Color) * (1.0 + pressed)
	# draw a frame only when something moved or lit
	var now := {"s": _stick.rotation.snappedf(0.002), "l": _lever.position.snappedf(0.002), "f": sink}
	for named: String in glow:
		now[named] = (glow[named] as Color).to_rgba32() # (8 bits a channel: what the picture can show)
		if not _last.has(named) or _last[named] != now[named]:
			for m: ShaderMaterial in _glows.get(named, []):
				m.set_shader_parameter(&"glow", glow[named])
	for named: String in keys:
		now["k" + named] = snappedf(float(keys[named][1]), 0.01)
	for nm: String in TANK_COL:
		now["t" + nm] = _tank_glow.get("k" + nm, Vector2.ZERO)
	now["plate_face"] = _last.get("plate_face", Vector3(-1, -1, -1)) # (show_plate's: face, near, far)
	if _dirty or now != _last:
		_dirty = false
		draws += 1
		render_target_update_mode = SubViewport.UPDATE_ONCE
		_top.render_target_update_mode = SubViewport.UPDATE_ONCE
		_draw_solo()
	_last = now


func _draw_solo() -> void:
	if split:
		for named: String in _solo:
			(_solo[named]["vp"] as SubViewport).render_target_update_mode = SubViewport.UPDATE_ONCE


## The fold lever knocks against its stop and springs back (it can't be thrown now).
func nudge() -> void:
	_kick = 0.25
