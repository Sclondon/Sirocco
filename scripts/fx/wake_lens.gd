class_name WakeLens
extends Node
## The fold wake bends what is behind it (the user, 2026-12-22: "the wake needs to look more like a distortion in space
## time rather than white stuff"), the usual distortion-buffer way: the wake ribbon's slope is drawn into a small
## off-screen picture from the play camera's place (a SubViewport with its own World3D, so no other camera or render
## layer is touched, sharing the ribbon's mesh), and a full-screen pass on a CanvasLayer under the HUD reads the
## finished 3D picture shifted by it (lens_composite.gdshader). Both run only while the ribbon is drawn; otherwise the
## viewport stops updating and the pass is hidden, so there is no copy and no cost. Both shaders are drawn for a couple
## of frames at start so their first fold doesn't stall on a compile. The player's ship, pirates and fighters are masks
## (no shift on or from them). Built by Galaxy.build. Look and numbers Claude's.

const SCALE := 0.25 # the slope picture's size, a share of the screen's
const MAX_MASKS := 8
const MAX_LINES := 4 # strips kept unbent (beams), see _lines
const PROBE_AT := 40 # the ribbon frame on which the slope picture is read back once

var galaxy: Galaxy
var main: Node
var _vp: SubViewport
var _cam: Camera3D
var _inst: MeshInstance3D
var _lens_mat: ShaderMaterial
var _layer: CanvasLayer
var _rect: ColorRect
var _mat: ShaderMaterial
var _warm := 3 # frames drawn at start to compile both shaders
var _probe := 0 # read the slope picture back once, to learn whether the renderer writes it as sRGB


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
	_rect = ColorRect.new()
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://scripts/fx/lens_composite.gdshader")
	_mat.set_shader_parameter("slope_tex", _vp.get_texture())
	_rect.material = _mat
	_layer.add_child(_rect)


func _process(_delta: float) -> void:
	if _vp == null:
		return
	var on := galaxy.lens_on() or _warm > 0 # (folds and highliners only: the small wake keeps to the ribbon)
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	_rect.visible = on
	if not on:
		return
	_warm = maxi(_warm - 1, 0)
	var vp := get_viewport()
	var c := vp.get_camera_3d()
	if c == null:
		return
	var sz := vp.get_visible_rect().size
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
	if _probe <= PROBE_AT:
		_check_srgb()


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
		var r := (hi - lo) * 0.5 * 1.12 # (an ellipse round a box reaches its corners only at about 1.41: the box's own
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
	var w = main.get("wonders") if main != null else null
	if w != null and w.get("beams") is Array:
		for b in w.beams:
			if n >= MAX_LINES or not is_instance_valid(b) or not b.is_visible_in_tree():
				continue
			var t: Transform3D = b.global_transform
			var a: Vector3 = t.origin
			var e: Vector3 = t * Vector3(0, 0, 1)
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
			# its drawn half width: the plume's width (the scale's x, a cross of two cards) at the nearer end
			var half: float = t.basis.x.length() * 0.5
			var pn := a if da < de else e
			var px := (c.unproject_position(pn + c.global_transform.basis.x * half) - c.unproject_position(pn)).length()
			segs[n] = Vector4(sa.x / sz.x, sa.y / sz.y, se.x / sz.x, se.y / sz.y)
			wide[n] = clampf(px, 2.0, 40.0) + 3.0
			n += 1
	_mat.set_shader_parameter("lines", segs)
	_mat.set_shader_parameter("line_w", wide)
	_mat.set_shader_parameter("line_count", n)


## Some renderers write the 3D picture as sRGB (it would warp the stored shift); read a pixel holding 0.5 once and
## tell the shader to undo it if so. (Before any ribbon is drawn the picture is empty; the probe waits for one.)
func _check_srgb() -> void:
	if not galaxy._ribbon.is_visible_in_tree() or DisplayServer.get_name() == "headless":
		return # (headless: there is no picture to read, and asking printed an engine error every frame)
	_probe += 1
	if _probe < PROBE_AT:
		return
	_probe = PROBE_AT # (tries again next frame if nothing is covered yet)
	var img := _vp.get_texture().get_image()
	if img == null:
		return
	# down the ribbon's middle the shift is about nil: its stored red is 0.5, or ~0.735 if written through sRGB
	var w := img.get_width()
	var h := img.get_height()
	for y in range(h - 1, 0, -1):
		var px := img.get_pixel(w / 2, y)
		if px.a > 0.9:
			var lin := px.r > 0.66 and px.r < 0.8
			_lens_mat.set_shader_parameter("linear_out", lin)
			print("WakeLens: slope probe r=%.3f g=%.3f a=%.3f at y %d, sRGB write: %s" % [px.r, px.g, px.a, y, lin])
			_probe = 1 << 20
			return
