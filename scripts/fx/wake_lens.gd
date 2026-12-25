class_name WakeLens
extends Node
## The ship's wake, at any speed, bends what is behind it and draws nothing of its own (the user, 2026-12-23: "the wake
## just looks red and blue rather than refractive"; 2026-12-22: "the wake needs to look more like a distortion in space
## time rather than white stuff"), the usual distortion-buffer way: the wake's mesh (Galaxy._build_ribbons) is drawn as
## a slope picture into a small SubViewport from the play camera's place (its own World3D, so no other camera or render
## layer is touched), and a rect on a CanvasLayer under the HUD reads the finished 3D picture shifted by it
## (lens_composite.gdshader). It is on whenever there is a wake, so it is kept cheap: the rect, and the copy of the
## screen it reads (a BackBufferCopy with a rect), cover only the wake's box on the screen; with no wake, or none in
## view, the viewport stops updating and both are hidden. Both shaders are drawn for a few frames at start so the first
## wake doesn't stall on a compile. The player's ship, pirates and fighters are masks (no shift on or from them).
## Built by Galaxy.build. Look and numbers Claude's.

const SCALE := 0.33 # the slope picture's size, a share of the UI's (a quarter lost the ripples close behind the ship on a phone)
const CONSOLE_SOLID := 0.5 # below this share of the console's strip its desk hides everything (upright; sideways the desk is split)
const MAX_MASKS := 8
const MAX_LINES := 4 # strips kept unbent (beams), see _lines
const RANGE_FOLD := 0.1 # the largest shift the slope picture holds, a share of the screen
const RANGE_SMALL := 0.035 # and while only the small wake is drawn (finer steps in its 8 bits)

var galaxy: Galaxy
var main: Node
var _vp: SubViewport
var _cam: Camera3D
var _inst: MeshInstance3D
var _lens_mat: ShaderMaterial
var _layer: CanvasLayer
var _copy: BackBufferCopy
var _rect: ColorRect
var _mat: ShaderMaterial
var _warm := 3 # frames drawn at start to compile both shaders


func setup(g: Galaxy, mesh: Mesh, base: float, spread: float, wide: float) -> void:
	galaxy = g
	main = g.get_parent()
	process_priority = 1000 # after Main has moved the camera this frame
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.world_3d = World3D.new()
	_vp.transparent_bg = true
	_vp.msaa_3d = Viewport.MSAA_DISABLED
	_vp.size = Vector2i(64, 64)
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp)
	_cam = Camera3D.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.glow_enabled = false
	_cam.environment = env
	_vp.add_child(_cam)
	_cam.current = true
	_lens_mat = ShaderMaterial.new()
	_lens_mat.shader = load("res://scripts/fx/wake_lens.gdshader")
	_lens_mat.set_shader_parameter("ribbon_base", base)
	_lens_mat.set_shader_parameter("ribbon_spread", spread)
	_lens_mat.set_shader_parameter("ribbon_wide", wide)
	_inst = MeshInstance3D.new()
	_inst.mesh = mesh
	_inst.material_override = _lens_mat
	_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_inst.extra_cull_margin = 16384.0 # (the mesh is rebuilt every frame; never culled by a stale box)
	_vp.add_child(_inst)
	_layer = CanvasLayer.new()
	_layer.layer = 0 # under the HUD (layer 1), over the 3D picture
	add_child(_layer)
	_copy = BackBufferCopy.new() # (its rect is all of the screen the renderer copies; without it, the whole of it)
	_copy.copy_mode = BackBufferCopy.COPY_MODE_RECT
	_layer.add_child(_copy)
	_rect = ColorRect.new()
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://scripts/fx/lens_composite.gdshader")
	_mat.set_shader_parameter("slope_tex", _vp.get_texture())
	_rect.material = _mat
	_layer.add_child(_rect)


func _process(_delta: float) -> void:
	if _vp == null:
		return
	var vp := get_viewport()
	var c := vp.get_camera_3d()
	var sz := vp.get_visible_rect().size
	var rng := RANGE_FOLD if galaxy.big_wave() else RANGE_SMALL
	var box := Rect2()
	if c != null and _warm > 0:
		box = Rect2(Vector2.ZERO, sz)
	elif c != null and galaxy.lens_on():
		box = _box(c, sz)
	var on := box.size.x >= 1.0 and box.size.y >= 1.0
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	_rect.visible = on
	_copy.visible = on
	if not on:
		if main.get("state") == Main.S.PORT and _vp.size != Vector2i(16, 16): # (docked: the slope picture goes, 3 MB
			_vp.size = Vector2i(16, 16) # held sideways; sized again the first frame there is a wake)
		return
	_warm = maxi(_warm - 1, 0)
	_rect.position = box.position
	_rect.size = box.size
	# what it can read from. The Compatibility renderer takes this rect as it is: in the picture's own pixels,
	# not the UI's units (Godot 4.8, RasterizerCanvasGLES3: the stretch and the node's transform are ignored)
	var src := box.grow(rng * maxf(sz.x, sz.y) + 4.0).intersection(Rect2(Vector2.ZERO, sz))
	var px := Vector2((vp as Window).size if vp is Window else (vp as SubViewport).size) / sz
	_copy.rect = Rect2(src.position * px, src.size * px)
	_lens_mat.set_shader_parameter("range", rng)
	_mat.set_shader_parameter("range", rng)
	_mat.set_shader_parameter("ui_size", sz)
	_vp.size = Vector2i(maxi(16, int(sz.x * SCALE)), maxi(16, int(sz.y * SCALE)))
	_cam.global_transform = c.global_transform
	_cam.projection = c.projection
	_cam.fov = c.fov
	_cam.size = c.size
	_cam.near = c.near
	_cam.far = c.far
	_cam.keep_aspect = c.keep_aspect
	_cam.h_offset = c.h_offset
	_cam.v_offset = c.v_offset
	_masks(c, sz)


## How far down the screen the wake shows: over the solid lower half of the flight console it does not.
func _foot(sz: Vector2) -> float:
	var hud = main.get("hud") if main != null else null
	var con = hud.get("console") if hud != null else null
	if con == null or not con.is_visible_in_tree() or con.wide():
		return sz.y
	var s: Rect2 = con.strip()
	return minf(s.position.y + s.size.y * CONSOLE_SOLID, sz.y)


## The wake's box on the screen: its two edges projected (every third section, and none too faint to bend), clipped at
## the camera's near plane and at _foot (the small wake runs out there, spreading wide past it).
func _box(c: Camera3D, sz: Vector2) -> Rect2:
	var foot := _foot(sz)
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	var fwd := -c.global_transform.basis.z
	var eye := c.global_position + fwd * (c.near + 0.5)
	for line: PackedVector3Array in galaxy.wake_edges:
		for k in line.size() - 1:
			var a := line[k]
			var b := line[k + 1]
			var da := (a - eye).dot(fwd)
			var db := (b - eye).dot(fwd)
			if da <= 0.0 and db <= 0.0:
				continue
			if da < 0.0:
				a = a.lerp(b, da / (da - db))
			elif db < 0.0:
				b = b.lerp(a, db / (db - da))
			var sa := c.unproject_position(a)
			var sb := c.unproject_position(b)
			if sa.y > foot and sb.y > foot:
				continue
			if sa.y > foot:
				sa = sa.lerp(sb, (sa.y - foot) / (sa.y - sb.y))
			elif sb.y > foot:
				sb = sb.lerp(sa, (sb.y - foot) / (sb.y - sa.y))
			lo = lo.min(sa).min(sb)
			hi = hi.max(sa).max(sb)
	if lo.x > hi.x:
		return Rect2()
	return Rect2(lo, hi - lo).grow(6.0).intersection(Rect2(0.0, 0.0, sz.x, foot))


## Screen ellipses fitted to the player's ship (its box's eight corners as drawn), pirates and fighters: no shift on
## them and none read from them, and nothing more, so the wake right beside the hull still bends.
func _masks(c: Camera3D, sz: Vector2) -> void:
	var list: Array[Vector4] = []
	var fit := func(n: Node3D, half: Vector3) -> void:
		if list.size() >= MAX_MASKS or n == null or not is_instance_valid(n) or not n.is_visible_in_tree():
			return
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		var t := n.global_transform.orthonormalized()
		for i in 8:
			var q := t * Vector3(half.x * (1 if i & 1 else -1), half.y * (1 if i & 2 else -1), half.z * (1 if i & 4 else -1))
			if c.is_position_behind(q):
				return
			var s := c.unproject_position(q)
			lo = lo.min(s)
			hi = hi.max(s)
		var r := (hi - lo) * 0.5 * 1.0 # (an ellipse round a box reaches its corners only at about 1.41: the box's own
		# corners are mostly tapering hull, so a little over the half-sizes holds the hull)
		if r.x < 1.0 or r.y < 1.0:
			return
		var m := (lo + hi) * 0.5
		list.append(Vector4(m.x / sz.x, m.y / sz.y, r.x, r.y))
	if main != null:
		var ship = main.get("ship")
		if ship != null:
			var half: Vector3 = main.call("ship_half") if main.has_method("ship_half") else Vector3.ONE * 5.0
			fit.call(ship, half)
		var pirates = main.get("pirates")
		if pirates is Array:
			for p in pirates:
				fit.call(p, Vector3(4.0, 2.0, 5.0))
		var wing = main.get("wing")
		if wing != null and wing.get("out") is Array:
			for f in wing.out: # (entries are dictionaries: the fighter is their "node", freed ones skipped)
				var fn = f.get("node") if f is Dictionary else f
				if is_instance_valid(fn) and fn is Node3D:
					fit.call(fn, Vector3(2.0, 1.0, 2.5))
		# the hand towed behind the ship (CardTow.screen_cards, as drawn last frame): bent, a card tore along a crest
		# (a highliner's wide swell rolls under the ship). One mask a card while there is room, else one round them all.
		var lanes = main.get("lanes")
		var tow = lanes.get("tow") if lanes != null else null
		if tow != null and tow.get("screen_cards") is Array and not (tow.screen_cards as Array).is_empty():
			var cards: Array = tow.screen_cards
			var each := cards.size() <= MAX_MASKS - list.size()
			var lo := Vector2(INF, INF)
			var hi := Vector2(-INF, -INF)
			for e: Dictionary in cards:
				var p: Vector2 = e["pos"]
				var h := (e["size"] as Vector2).length() * 0.5 # (a card turned any way stays inside this round)
				if each:
					list.append(Vector4(p.x / sz.x, p.y / sz.y, h * 1.1, h * 1.1))
				lo = lo.min(p - Vector2.ONE * h)
				hi = hi.max(p + Vector2.ONE * h)
			if not each and list.size() < MAX_MASKS:
				var m := (lo + hi) * 0.5
				var r := (hi - lo) * 0.5 * 1.42
				list.append(Vector4(m.x / sz.x, m.y / sz.y, r.x, r.y))
	var arr := PackedVector4Array()
	arr.resize(MAX_MASKS)
	for i in list.size():
		arr[i] = list[i]
	_mat.set_shader_parameter("masks", arr)
	_mat.set_shader_parameter("mask_count", list.size())
	_lines(c, sz)


## Long thin things standing out of the plane across the wake (the Crab Pulsar's beams, Wonders.beams): screen
## strips from end to end, as wide as drawn, with no shift on or from them, as the ships. Bent, a beam broke where it
## crossed a crest (the coordinator's still, 2026-12-23).
func _lines(c: Camera3D, sz: Vector2) -> void:
	var segs := PackedVector4Array()
	var wide := PackedFloat32Array()
	segs.resize(MAX_LINES)
	wide.resize(MAX_LINES)
	var n := 0
	var long: Array = [_exhaust()] # [one end, the other, half width], in the world
	var w = main.get("wonders") if main != null else null
	if w != null and w.get("beams") is Array:
		for b in w.beams:
			if is_instance_valid(b) and b.is_visible_in_tree():
				var t: Transform3D = b.global_transform
				long.append([t.origin, t * Vector3(0, 0, 1), t.basis.x.length() * 0.5]) # (a plume's width, a cross of two cards)
	for l: Array in long:
		if n >= MAX_LINES or l.is_empty():
			continue
		var a: Vector3 = l[0]
		var e: Vector3 = l[1]
		var near_end := c.global_position + (-c.global_transform.basis.z) * (c.near + 0.5)
		# clip the strip to the camera's front side (a beam can run past it)
		var fwd := -c.global_transform.basis.z
		var da := (a - near_end).dot(fwd)
		var de := (e - near_end).dot(fwd)
		if da < 0.0 and de < 0.0:
			continue
		if da < 0.0:
			a = a.lerp(e, da / (da - de))
		elif de < 0.0:
			e = e.lerp(a, de / (de - da))
		var sa := c.unproject_position(a)
		var se := c.unproject_position(e)
		var half: float = l[2] # drawn as wide as at the nearer end
		var pn := a if da < de else e
		var px := (c.unproject_position(pn + c.global_transform.basis.x * half) - c.unproject_position(pn)).length()
		segs[n] = Vector4(sa.x / sz.x, sa.y / sz.y, se.x / sz.x, se.y / sz.y)
		wide[n] = clampf(px, 2.0, 60.0) + 3.0
		n += 1
	_mat.set_shader_parameter("lines", segs)
	_mat.set_shader_parameter("line_w", wide)
	_mat.set_shader_parameter("line_count", n)


## The ship's exhaust as one strip, all its nozzles' plumes together (EngineGlow): bent, a fold's long fire bowed out
## into wings either side of it. Empty with no plume drawn.
func _exhaust() -> Array:
	var ship = main.get("ship") if main != null else null
	var glow = ship.get("glow") if ship != null else null
	if glow == null or not glow.is_visible_in_tree() or glow._parts.is_empty():
		return []
	var a := Vector3.ZERO
	var e := Vector3.ZERO
	for p: Array in glow._parts:
		var t: Transform3D = p[2].global_transform
		a += t.origin / glow._parts.size()
		e += t * Vector3(0, 0, 1) / glow._parts.size()
	var half := 0.0
	for p: Array in glow._parts:
		var t: Transform3D = p[2].global_transform
		half = maxf(half, t.origin.distance_to(a) + t.basis.x.length() * 0.35)
	return [a, e, half]
