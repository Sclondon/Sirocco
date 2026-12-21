class_name ConsoleModel
extends SubViewport
## The flight console as a 3D model (the user, 2026-12-20: "The controls need to be an interactive spaceship controls
## kinda like the gulp mobile controls"): assets/models/console.glb, built by tools/build_console.py (which lists its
## parts), in a little world of its own, drawn clear-backed along the bottom of the screen by Console, which also
## takes the touches. This lays the three housings out for the screen and moves their parts: the stick leans, the
## throttle slides, the fire button and the keys sink, the fold lever swings over, lamps light, the needle turns.
##
## Decision (Claude's pick, after Gulp's panel, Gulp/docs/notes/panel-title-ui.md): a SubViewport with its own
## World3D and a clear background, shown as a texture by a Control: the usual Godot way to put 3D things in a 2D
## interface (the alternatives: a second camera on a render layer of the main world, which the scene's light, fog
## and sky would reach; or parenting the model to the chase camera, which the fold's FOV squeeze would stretch). The
## viewport covers only the strip of screen the console stands in, not the whole screen, so a phone fills fewer
## pixels. The paint is one baked picture drawn by one unshaded shader (shaders/console.gdshader), so the little
## world needs no lights; lamps and keys get their own copies of that one material to glow.
##
## The camera looks straight at the housings' faces from far off (EYE) with a narrow lens: the faces sit where a flat
## panel would and only what stands out of them leans with the view. `to_screen` is that camera's sum, so touches are
## matched to parts without asking the engine.

const MODEL := "res://assets/models/console.glb"
const ATLAS := "res://assets/console/console_atlas.png"
const SHADER := "res://shaders/console.gdshader"
## tools/build_console.py's numbers (its CONSOLE line): change both.
const SIDE_WIDE := 2.45
const SIDE_TALL := 2.5
const MID_WIDE := 1.95
const MID_TALL := 2.35
const LEVER_REST := 0.62
const LEVER_ON := -0.62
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
## Each material's shine (bare metal shines).
const PAINTS := {"paint": 0.15, "metal": 0.1, "steel": 0.55, "rust": 0.2, "stripe": 0.1, "rubber": 0.05, "bone": 0.1,
	"ink": 0.0, "key": 0.15, "cap": 0.3, "lamp": 0.6}

## Lamp colours (added light) for each state.
const FOLD_GLOW := Color(0.55, 0.35, 1.0)
const HULL_GLOW := Color(1.0, 0.12, 0.05)
const KEY_GLOW := Color(0.55, 0.32, 0.08)
const FIRE_GLOW := Color(0.6, 0.18, 0.04)

var helm: Node3D
var engine: Node3D
var centre: Node3D
var scale_now := 1.0
var _camera: Camera3D
var _stick: Node3D
var _throttle: Node3D
var _lo := Vector3.ZERO
var _hi := Vector3.ZERO
var _fire: Node3D
var _fire_rest := Vector3.ZERO
var _lever: Node3D
var _needle: Node3D
var _keys := {} # name -> [node, rest position]
var _glows := {} # name -> [ShaderMaterial, ...]: the lamps, keys and fire button, each with its own copy
var _for := Vector2.ZERO
var _px := 1.0
var _lever_turn := LEVER_REST
var _flip := 0.0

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
	var model: Node3D = (load(MODEL) as PackedScene).instantiate()
	add_child(model)
	helm = model.find_child("Helm")
	engine = model.find_child("Engine")
	centre = model.find_child("Centre")
	_stick = model.find_child("Stick")
	_throttle = model.find_child("Throttle")
	_lo = (model.find_child("ThrottleLo") as Node3D).position
	_hi = (model.find_child("ThrottleHi") as Node3D).position
	_fire = model.find_child("Fire")
	_fire_rest = _fire.position
	_lever = model.find_child("FoldLever")
	_needle = model.find_child("NeedleSpeed")
	for named in ["Dock", "Leave", "Chart", "Launch"]:
		var k := model.find_child(named) as Node3D
		_keys[named] = [k, k.position]
	_paint(model)
	for named in ["HullLamp", "FoldLamp1", "FoldLamp2", "FoldLamp3", "FoldLamp4", "FoldLamp5", "Dock", "Leave", "Chart", "Launch", "Fire"]:
		_glows[named] = _own_glow(model.find_child(named) as Node3D)


func _paint(model: Node3D) -> void:
	var all := paints()
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for s in mesh.mesh.get_surface_count():
			var named := mesh.mesh.surface_get_material(s).resource_name
			if all.has(named):
				mesh.set_surface_override_material(s, all[named])


# Gives the glowing surfaces (lamp glass, key caps, the fire cap) under a node their own copy of the paint.
func _own_glow(node: Node3D) -> Array:
	var out := []
	for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		for s in mesh.mesh.get_surface_count():
			var named := mesh.mesh.surface_get_material(s).resource_name
			if named in ["lamp", "key", "cap"]:
				var m := (paints()[named] as ShaderMaterial).duplicate() as ShaderMaterial
				mesh.set_surface_override_material(s, m)
				out.append(m)
	return out


## Lays the housings out in a strip of screen (pixels) for a layout unit (pixels): the helm against the left edge,
## the engine against the right, the centre housing midway. Narrower than the three side by side (a portrait phone
## a little under 720 units wide), all three shrink together to fit.
func lay_out(strip: Vector2, unit: float) -> void:
	if strip == _for or strip.x < 2.0 or strip.y < 2.0:
		return
	_for = strip
	size = Vector2i(strip)
	_px = unit * METRE
	var wide := strip.x / _px
	var tall := strip.y / _px
	var need := SIDE_WIDE * 2.0 + MID_WIDE + GAP * 4.0
	scale_now = minf(1.0, wide / need)
	var s := scale_now
	var foot := LIFT
	for h: Node3D in [helm, engine, centre]:
		h.scale = Vector3.ONE * s
	helm.position = Vector3(-wide * 0.5 + (GAP + SIDE_WIDE * 0.5) * s, foot, 0.0)
	engine.position = Vector3(wide * 0.5 - (GAP + SIDE_WIDE * 0.5) * s, foot, 0.0)
	centre.position = Vector3(0.0, foot, 0.0)
	_camera.position = Vector3(0.0, tall * 0.5, EYE)
	_camera.fov = rad_to_deg(2.0 * atan(tall * 0.5 / EYE))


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
		"FoldLever":
			return to_screen(_lever.global_position)
		"ThrottleLo":
			return to_screen(engine.to_global(_lo))
		"ThrottleHi":
			return to_screen(engine.to_global(_hi))
		"Throttle":
			return to_screen(_throttle.global_position)
		_:
			if _keys.has(named):
				return to_screen((_keys[named][0] as Node3D).get_parent_node_3d().to_global(_keys[named][1]))
	return Vector2.ZERO


## A housing's rectangle in the strip.
func rect_of(named: String) -> Rect2:
	var h: Node3D = {"Helm": helm, "Engine": engine, "Centre": centre}[named]
	var w := (MID_WIDE if h == centre else SIDE_WIDE) * 0.5
	var t := MID_TALL if h == centre else SIDE_TALL
	var a := to_screen(h.to_global(Vector3(-w, t, 0.0)))
	var b := to_screen(h.to_global(Vector3(w, 0.0, 0.0)))
	return Rect2(a, b - a)


## Pixels of the strip to a metre of the housings' faces.
func px_per_metre() -> float:
	return _px * scale_now


## Moves the parts and lights the lamps. stick: x right, y up (-1..1); throttle 0..1; fire held; fold: 0 off, the
## charge 0..1 while it charges, `folding` once it runs; speed 0..1 for the needle; keys: name -> [lit, pressed 0..1].
func show_state(stick: Vector2, throttle: float, fire: bool, fold_on: bool, charge: float, folding: bool,
		speed: float, hull_low: bool, keys: Dictionary, delta: float) -> void:
	var ease := 1.0 - exp(-22.0 * delta)
	var t := Time.get_ticks_msec() * 0.001
	_stick.rotation.x = lerpf(_stick.rotation.x, -stick.y * STICK_LEAN, ease)
	_stick.rotation.y = lerpf(_stick.rotation.y, stick.x * STICK_LEAN, ease)
	_throttle.position = _throttle.position.lerp(_lo.lerp(_hi, clampf(throttle, 0.0, 1.0)), ease)
	_fire.position = _fire.position.lerp(_fire_rest + Vector3(0, 0, -FIRE_SINK if fire else 0.0), 1.0 - exp(-40.0 * delta))
	_set_glow("Fire", FIRE_GLOW * (1.0 + 0.4 * sin(t * 30.0)) if fire else Color.BLACK)
	# the fold lever is thrown hard and fast, with a little overshoot, and comes back as smartly
	var want := LEVER_ON if fold_on else LEVER_REST
	_flip += (want - _lever_turn) * 900.0 * delta
	_flip *= exp(-40.0 * delta)
	_lever_turn = clampf(_lever_turn + _flip * delta, LEVER_ON - 0.06, LEVER_REST + 0.06)
	_lever.rotation.z = _lever_turn
	for k in 5:
		var on := 0.0
		if folding:
			on = 0.75 + 0.25 * sin(t * 9.0 - k * 0.9)
		elif fold_on:
			on = clampf(charge * 5.0 - k, 0.0, 1.0)
		_set_glow("FoldLamp%d" % (k + 1), FOLD_GLOW * on * 1.6)
	var flash := 0.0
	if hull_low:
		flash = smoothstep(0.3, 0.7, 0.5 + 0.5 * sin(t * 8.0))
	_set_glow("HullLamp", HULL_GLOW * (0.15 + 1.6 * flash) if hull_low else Color.BLACK)
	_needle.rotation.z = lerpf(_needle.rotation.z, lerpf(2.2, -2.2, clampf(speed, 0.0, 1.0)), ease)
	for named: String in keys:
		var lit: bool = keys[named][0]
		var pressed: float = keys[named][1]
		var k: Node3D = _keys[named][0]
		k.position = (_keys[named][1] as Vector3) + Vector3(0, 0, -KEY_SINK * pressed)
		_set_glow(named, KEY_GLOW * (0.75 + 0.25 * sin(t * 3.0)) if lit else Color.BLACK)
		# (a key that can't be used now is dimmed; the chart key is always live, never dimmed)
		for m: ShaderMaterial in _glows.get(named, []):
			m.set_shader_parameter(&"tint", Color.WHITE if lit or named == "Chart" else Color(0.5, 0.47, 0.45))


## The fold lever knocks against its stop and springs back (it can't be thrown now).
func nudge() -> void:
	_flip -= 2.5


func _set_glow(named: String, c: Color) -> void:
	for m: ShaderMaterial in _glows.get(named, []):
		m.set_shader_parameter(&"glow", c)
