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
const GAUGES := {"Hull": Color(1.0, 0.55, 0.15), "Fuel": Color(1.0, 0.9, 0.6), "Fold": Color(0.55, 0.35, 1.0)}
const HULL_LOW := Color(1.0, 0.15, 0.06)
## Keys that are always usable (never dimmed): the chart and the ship viewer.
const ALWAYS := ["Chart", "View"]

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
	for named in ["Chart", "View", "Launch"]:
		var k := _node(named)
		_keys[named] = [k, k.transform]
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
## stands), "Chart", "View", "Launch", "Screen" (the glass's middle).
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
	return {"c": c, "u": at[1] - c, "v": at[2] - c, "points": pts, "uvs": uvs, "index": index}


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
	for k in 5:
		var on := 0.0
		if folding:
			on = 0.75 + 0.25 * sin(t * 9.0 - k * 0.9)
		elif charging:
			on = clampf(charge * 5.0 - k, 0.0, 1.0)
		glow["FoldLamp%dGlow" % (k + 1)] = FOLD_GLOW * on * 1.4
	# the collar's gauges: four segments each, lit by share; the hull's flash red under 30%
	var low := hull < 0.3
	var flash := smoothstep(0.3, 0.7, 0.5 + 0.5 * sin(t * 8.0)) if low else 1.0
	var fold_share := 1.0 if folding else (charge if charging else 0.0)
	for g: String in GAUGES:
		var share: float = {"Hull": hull, "Fuel": fuel, "Fold": fold_share}[g]
		var col: Color = HULL_LOW if g == "Hull" and low else GAUGES[g]
		for k in 4:
			var lit := clampf(roundf((share * 4.0 - k) * 4.0) / 4.0, 0.0, 1.0) # (in quarter steps: a frame drawn only when it shows)
			if g == "Hull" and low:
				lit = maxf(lit, 0.25) * flash
			glow["Gauge%s%d" % [g, k + 1]] = col * 1.3 * lit
		glow["Gauge%sSign" % g] = col * 0.6 * (flash if g == "Hull" and low else 1.0)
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
	if _dirty or now != _last:
		_dirty = false
		draws += 1
		render_target_update_mode = SubViewport.UPDATE_ONCE
	_last = now


## The fold lever knocks against its stop and springs back (it can't be thrown now).
func nudge() -> void:
	_kick = 0.25
