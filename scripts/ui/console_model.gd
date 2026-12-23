class_name ConsoleModel
extends SubViewport
## The flight console as a 3D model: assets/models/console.glb, built by tools/build_console.py (which lists its
## parts), in a little world of its own, drawn clear-backed along the bottom of the screen by Console, which also
## takes the touches. This lays the three housings out for the screen and moves their parts: the stick leans, the
## fold lever slides down its channel, the fire button and the keys sink, lamps light. The centre housing's screen
## shows a texture handed in (`set_screen`: ConsoleScreen's viewport). The rack's sockets show the fitted modules or
## their blank covers (`fit`, from ShipModules).
##
## Decision (Claude's pick, after Gulp's panel, Gulp/docs/notes/panel-title-ui.md): a SubViewport with its own
## World3D and a clear background, shown as a texture by a Control: the usual Godot way to put 3D things in a 2D
## interface. The viewport covers only the strip of screen the console stands in. The paint is one baked picture
## drawn by one unshaded shader (shaders/console.gdshader), so the little world needs no lights; lamps, keys and the
## lit strips glow through that one material's `glow`, and the screen is the same shader reading the screen's picture.
##
## The camera looks straight at the housings' faces from far off (EYE) with a narrow lens: the faces sit where a flat
## panel would and only what stands out of them leans with the view. `to_screen` is that camera's sum, so touches are
## matched to parts without asking the engine.

const MODEL := "res://assets/models/console.glb"
const ATLAS := "res://assets/console/console_atlas.png"
const SHADER := "res://shaders/console.gdshader"
## tools/build_console.py's numbers (its CONSOLE line): change both.
const SIDE_WIDE := 2.05
const SIDE_TALL := 2.4
const MID_WIDE := 2.9
const MID_TALL := 3.2
const SCREEN_W := 2.5
const SCREEN_LO := 0.95
const SCREEN_HI := 2.85
const FACE := -0.02
## Pixels of a layout unit to a metre of the model.
const METRE := 100.0
## How far off the camera is (m): far enough that it is nearly flat.
const EYE := 40.0
## The gap kept between housings and at the screen's edges (m).
const GAP := 0.06
## How far the housings stand up off the screen's bottom edge (m): clear of it on every screen, browser frames and
## phone home bars included (the first live build sat flush and its foot was cut off at 1568x778).
const LIFT := 0.14
## How far the stick leans pushed right over (radians), how far the fire button and keys sink (m).
const STICK_LEAN := 0.5
const FIRE_SINK := 0.13
const KEY_SINK := 0.09
## Each paint's shine (glossy shells, bright chrome) and the lit strips' own light.
const PAINTS := {"shell": 0.55, "plate": 0.25, "trim": 0.45, "chrome": 0.9, "rubber": 0.05, "sand": 0.15,
	"amber": 0.0, "teal": 0.0, "glass": 0.9, "key": 0.35, "cap": 0.5}
const NEON := {"amber": Color(0.55, 0.28, 0.06), "teal": Color(0.08, 0.4, 0.38)}

## Lamp colours (added light) for each state.
const FOLD_GLOW := Color(0.55, 0.35, 1.0)
const HULL_GLOW := Color(1.0, 0.12, 0.05)
const KEY_GLOW := Color(0.1, 0.45, 0.42)
const FIRE_GLOW := Color(0.6, 0.18, 0.04)
## Keys that are always usable (never dimmed).
const ALWAYS := ["Dock", "Leave"] # (the chart and viewer keys since the swap: always lit)

var helm: Node3D
var rack: Node3D
var centre: Node3D
var scale_now := 1.0
var _model: Node3D
var _camera: Camera3D
var _stick: Node3D
var _fire: Node3D
var _fire_rest := Vector3.ZERO
var _lever: Node3D
var _lo := Vector3.ZERO
var _hi := Vector3.ZERO
var _screen: MeshInstance3D
var _keys := {} # name -> [node, rest position]
var _glows := {} # name -> [ShaderMaterial, ...]: the lamps, keys and fire button, each with its own copy
var _for := Vector2.ZERO
var _px := 1.0
var _kick := 0.0

static var _paints := {}


static func paints() -> Dictionary:
	if _paints.is_empty():
		var shader: Shader = load(SHADER)
		var atlas: Texture2D = load(ATLAS)
		for named: String in PAINTS:
			var m := ShaderMaterial.new()
			m.shader = shader
			m.set_shader_parameter(&"atlas", atlas)
			m.set_shader_parameter(&"shine", PAINTS[named])
			m.set_shader_parameter(&"glow", NEON.get(named, Color.BLACK))
			_paints[named] = m
	return _paints


func _init() -> void:
	own_world_3d = true
	transparent_bg = true
	msaa_3d = Viewport.MSAA_2X
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_camera = Camera3D.new()
	_camera.near = 1.0
	_camera.far = EYE * 2.0
	add_child(_camera)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_CLEAR_COLOR
	add_child(world)
	_model = (load(MODEL) as PackedScene).instantiate()
	add_child(_model)
	helm = _model.find_child("Helm")
	rack = _model.find_child("Rack")
	centre = _model.find_child("Centre")
	_stick = _model.find_child("Stick")
	_fire = _model.find_child("Fire")
	_fire_rest = _fire.position
	_lever = _model.find_child("FoldLever")
	_hi = (_model.find_child("FoldHi") as Node3D).position
	_lo = (_model.find_child("FoldLo") as Node3D).position
	_screen = _model.find_child("Screen") as MeshInstance3D
	for named in ["Dock", "Leave", "Chart", "View", "Launch"]:
		var k := _model.find_child(named) as Node3D
		_keys[named] = [k, k.position]
	_paint(_model)
	for named in ["HullLamp", "FoldLamp1", "FoldLamp2", "FoldLamp3", "FoldLamp4", "FoldLamp5", "Dock", "Leave", "Chart", "View", "Launch", "Fire"]:
		_glows[named] = _own_glow(_model.find_child(named) as Node3D)


func _paint(model: Node3D) -> void:
	var all := paints()
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for s in mesh.mesh.get_surface_count():
			var named := mesh.mesh.surface_get_material(s).resource_name
			if all.has(named):
				mesh.set_surface_override_material(s, all[named])


# Gives the glowing surfaces (lamp glass, a key's teal symbol, the fire cap) under a node their own copy.
func _own_glow(node: Node3D) -> Array:
	var out := []
	for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		for s in mesh.mesh.get_surface_count():
			var named := mesh.mesh.surface_get_material(s).resource_name
			if named in ["glass", "cap", "teal"]:
				var m := (paints()[named] as ShaderMaterial).duplicate() as ShaderMaterial
				mesh.set_surface_override_material(s, m)
				out.append(m)
	return out


## Draws this picture on the screen (the same unshaded shader as the paint, reading the screen's picture).
func set_screen(tex: Texture2D) -> void:
	var m := ShaderMaterial.new()
	m.shader = load(SHADER)
	m.set_shader_parameter(&"atlas", tex)
	m.set_shader_parameter(&"shine", 0.35)
	_screen.set_surface_override_material(0, m)


## Hides a key's built-in symbol (its "<key>Sign<n>" strokes), for a key whose symbol Console draws over it.
func hide_signs(key: String) -> void:
	var k := _model.find_child(key) as Node3D
	if k == null:
		return
	for n: Node in k.find_children(key + "Sign*", "", true, false):
		(n as Node3D).visible = false


## Is there a 3D part of this name (a module ShipModules can fit)?
func has_part(named: String) -> bool:
	return _model.find_child(named) != null


## Shows the modules fitted (socket name -> ShipModules row) and blank covers on the sockets left empty.
func fit(slots: Dictionary) -> void:
	var shown := {}
	for socket: String in slots:
		shown[String(slots[socket]["part"])] = true
	for kind: String in ShipModules.SOCKETS:
		for socket: String in ShipModules.SOCKETS[kind]:
			var cover := _model.find_child("Blank" + socket) as Node3D
			if cover:
				cover.visible = not slots.has(socket)
	for r in ShipModules.rows():
		var part := String(r.get("part", ""))
		if part != "" and has_part(part):
			(_model.find_child(part) as Node3D).visible = shown.has(part)


## Lays the housings out in a strip of screen (pixels) for a layout unit (pixels): the helm against the left edge,
## the rack against the right, the centre housing midway (or, on a wide screen, beside the rack). Narrower than the three side by side (a portrait phone),
## all three shrink together to fit.
func lay_out(strip: Vector2, unit: float) -> void:
	if strip == _for or strip.x < 2.0 or strip.y < 2.0:
		return
	_for = strip
	size = Vector2i(strip)
	_px = unit * METRE
	var wide := strip.x / _px
	var tall := strip.y / _px
	scale_now = minf(1.0, wide / need_wide())
	var s := scale_now
	for h: Node3D in [helm, rack, centre]:
		h.scale = Vector3.ONE * s
	helm.position = Vector3(-wide * 0.5 + (GAP + SIDE_WIDE * 0.5) * s, LIFT, 0.0)
	rack.position = Vector3(wide * 0.5 - (GAP + SIDE_WIDE * 0.5) * s, LIFT, 0.0)
	# on a wide screen the centre housing stands beside the rack, not in the middle, where it would hide the ship
	centre.position = Vector3(0.0, LIFT, 0.0)
	if wide > need_wide() * 1.6:
		centre.position.x = rack.position.x - (SIDE_WIDE * 0.5 + GAP * 2.0 + MID_WIDE * 0.5) * s
	_camera.position = Vector3(0.0, tall * 0.5, EYE)
	_camera.fov = rad_to_deg(2.0 * atan(tall * 0.5 / EYE))


static func need_wide() -> float:
	return SIDE_WIDE * 2.0 + MID_WIDE + GAP * 4.0


## Where a place in the little world (m) is in the strip (pixels).
func to_screen(at: Vector3) -> Vector2:
	var eye := _camera.position
	var k := eye.z / maxf(eye.z - at.z, 0.01)
	return Vector2(_for.x * 0.5 + (at.x - eye.x) * k * _px, _for.y * 0.5 - (at.y - eye.y) * k * _px)


## A part's place in the strip (its pivot, on the face).
func point(named: String) -> Vector2:
	match named:
		"Stick":
			return to_screen(_stick.global_position)
		"Fire":
			return to_screen(_fire.get_parent_node_3d().to_global(_fire_rest))
		"FoldHi":
			return to_screen(_lever.get_parent_node_3d().to_global(_hi))
		"FoldLo":
			return to_screen(_lever.get_parent_node_3d().to_global(_lo))
		"FoldLever":
			return to_screen(_lever.global_position)
		_:
			if _keys.has(named):
				return to_screen((_keys[named][0] as Node3D).get_parent_node_3d().to_global(_keys[named][1]))
	return Vector2.ZERO


## A housing's rectangle in the strip ("Helm", "Rack", "Centre"), or the screen's ("Screen").
func rect_of(named: String) -> Rect2:
	if named == "Screen":
		var z := -(FACE - 0.075) # (Blender's -Y is Godot's +Z)
		var a := to_screen(centre.to_global(Vector3(-SCREEN_W * 0.5, SCREEN_HI, z)))
		var b := to_screen(centre.to_global(Vector3(SCREEN_W * 0.5, SCREEN_LO, z)))
		return Rect2(a, b - a)
	var h: Node3D = {"Helm": helm, "Rack": rack, "Centre": centre}[named]
	var w := (MID_WIDE if h == centre else SIDE_WIDE) * 0.5
	var t := MID_TALL if h == centre else SIDE_TALL
	var a := to_screen(h.to_global(Vector3(-w, t, 0.0)))
	var b := to_screen(h.to_global(Vector3(w, 0.0, 0.0)))
	return Rect2(a, b - a)


## Pixels of the strip to a metre of the housings' faces.
func px_per_metre() -> float:
	return _px * scale_now


## Moves the parts and lights the lamps. stick: x right, y up (-1..1); lever: the fold lever, 0 at rest (down) .. 1 up (engaged);
## fire held; charge 0..1 while the drive charges, `folding` once it runs; keys: name -> [lit, pressed 0..1].
func show_state(stick: Vector2, lever: float, fire: bool, charging: bool, charge: float, folding: bool,
		hull_low: bool, keys: Dictionary, delta: float) -> void:
	var ease := 1.0 - exp(-22.0 * delta)
	var t := Time.get_ticks_msec() * 0.001
	_stick.rotation.x = lerpf(_stick.rotation.x, -stick.y * STICK_LEAN, ease)
	_stick.rotation.y = lerpf(_stick.rotation.y, stick.x * STICK_LEAN, ease)
	_kick *= exp(-14.0 * delta)
	_lever.position = _lo.lerp(_hi, clampf(lever + _kick, -0.06, 1.0)) # (rests down, flips UP to fold: the user, "The fold jump switch should flip up not down")
	_fire.position = _fire.position.lerp(_fire_rest + Vector3(0, 0, -FIRE_SINK if fire else 0.0), 1.0 - exp(-40.0 * delta))
	_set_glow("Fire", FIRE_GLOW * (1.0 + 0.4 * sin(t * 30.0)) if fire else Color.BLACK)
	for k in 5:
		var on := 0.0
		if folding:
			on = 0.75 + 0.25 * sin(t * 9.0 - k * 0.9)
		elif charging:
			on = clampf(charge * 5.0 - k, 0.0, 1.0)
		_set_glow("FoldLamp%d" % (k + 1), FOLD_GLOW * on * 1.6)
	var flash := 0.0
	if hull_low:
		flash = smoothstep(0.3, 0.7, 0.5 + 0.5 * sin(t * 8.0))
	_set_glow("HullLamp", HULL_GLOW * (0.15 + 1.6 * flash) if hull_low else Color.BLACK)
	for named: String in keys:
		var lit: bool = keys[named][0] or ALWAYS.has(named)
		var pressed: float = keys[named][1]
		var k: Node3D = _keys[named][0]
		k.position = (_keys[named][1] as Vector3) + Vector3(0, 0, -KEY_SINK * pressed)
		# a usable key's symbol glows teal (brighter while pressed); one that can't be used now goes dark
		_set_glow(named, KEY_GLOW * (1.0 + 0.15 * sin(t * 3.0) + pressed) if lit else Color.BLACK)
		for m: ShaderMaterial in _glows.get(named, []):
			m.set_shader_parameter(&"tint", Color.WHITE if lit else Color(0.25, 0.27, 0.3))


## The fold lever knocks against its stop and springs back (it can't be thrown now).
func nudge() -> void:
	_kick = 0.25


func _set_glow(named: String, c: Color) -> void:
	for m: ShaderMaterial in _glows.get(named, []):
		m.set_shader_parameter(&"glow", c)
