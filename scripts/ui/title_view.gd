class_name TitleView
extends Control
## The title screen as a live scene from the game: the home world huge in the lower view, your ship small in front
## of it where the run starts, the galaxy and sky behind, its star just off the edge lighting it from the side; a
## slow camera drift. Play glides the camera from this view to the start's dock view (no cut), then the port opens.
## Built by Hud (it is Hud.title); Main calls step() on the title and while docked (main.title_view).
## Words on screen: none but the title art. Layout, framing and numbers are Claude's picks.

const TITLE_ART := preload("res://assets/ui/title/title.png") # tools/build_title.py: redo the name there
const GLIDE_TIME := 1.8 # s, title view to the dock view
const PORT_FADE := 0.35 # s, the port fading in at the glide's end

## The camera looks down on the ship from above the plane with the screen's up pointing away from the planet, so
## the world lies across the lower view, its limb under the ship, and its star (on the plane, square to that) lights
## it from one side just off the edge: half the globe lit, the terminator running up the screen.
var cam_dist := 3.0 # camera from the look point, in planet radii (far, with a long lens: the ship small, the world huge)
var cam_tilt := 34.0 # degrees from straight down, leaning out past the ship
var look_in := 0.38 # the look point: this far in from the ship toward the planet, in planet radii
var look_in_wide := 0.05 # the same on a wide screen: the ship sits lower, clear of the title
var cam_side := 32.0 # degrees round toward the night side: the terminator curves and the lit world is a broad crescent
var cam_fov := 25.0 # degrees across a portrait screen (high on a wide one)
var title_night := 0.25 # the home world's dark side on the title, times its own (ground night_fill, clouds night): a hard terminator
var drift := 1.0 # the slow camera drift's size
var sun_energy := 1.4 # a title-only light along the star's rays (the omni light alone left the day side dim), faded out on the glide

var main: Main
var best_label: Label
var _art: TextureRect
var _play: Button
var _best_row: HBoxContainer
var _t := 0.0
var _glide := -1.0 # >= 0 while gliding into play
var _from: Transform3D
var _from_look: Vector3
var _to: Transform3D
var _to_look: Vector3
var _sun: DirectionalLight3D


func setup(m: Main) -> void:
	main = m
	main.set("title_view", self) # (Main's hook: it calls step() on the title and while docked)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_art = TextureRect.new()
	_art.texture = TITLE_ART
	_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_art)
	_play = Icon.button("play", Vector2(176, 176), Color(1.0, 0.86, 0.62))
	_play.name = "Play"
	style_button(_play)
	_play.pressed.connect(_on_play)
	add_child(_play)
	_best_row = HBoxContainer.new()
	_best_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_best_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_best_row.add_child(Icon.make("star", 40, Icon.GOLD))
	best_label = Label.new()
	best_label.add_theme_font_size_override("font_size", 36)
	best_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.7, 0.85))
	_best_row.add_child(best_label)
	add_child(_best_row)
	_sun = DirectionalLight3D.new()
	_sun.light_cull_mask = 3 # (ships and planets)
	_sun.light_color = (Data.SYSTEMS[Data.planet_system(0)]["col"] as Color).lerp(Color.WHITE, 0.45)
	add_child(_sun)
	resized.connect(_layout)
	visibility_changed.connect(func() -> void:
		if is_visible_in_tree():
			open())
	_layout()


## The look of the title's buttons, in one place (the panel look is not settled): a dark glass disc with a thin
## warm ring.
static func style_button(b: Button) -> void:
	var n := StyleBoxFlat.new()
	n.bg_color = Color(0.06, 0.04, 0.05, 0.45)
	n.border_color = Color(1.0, 0.82, 0.55, 0.75)
	n.set_border_width_all(3)
	n.set_corner_radius_all(999)
	n.anti_aliasing = true
	var h := n.duplicate() as StyleBoxFlat
	h.bg_color = Color(0.2, 0.12, 0.06, 0.6)
	h.border_color = Color(1.0, 0.9, 0.7, 1.0)
	var p := h.duplicate() as StyleBoxFlat
	p.bg_color = Color(0.4, 0.24, 0.1, 0.7)
	for k in ["normal", "focus"]:
		b.add_theme_stylebox_override(k, n)
	b.add_theme_stylebox_override("hover", h)
	b.add_theme_stylebox_override("pressed", p)


func _layout() -> void:
	var vp := size
	if vp.x <= 0.0:
		return
	var portrait := vp.y > vp.x
	var aspect := float(TITLE_ART.get_width()) / TITLE_ART.get_height()
	var w := vp.x * (0.9 if portrait else 0.42)
	var h := w / aspect
	_art.position = Vector2((vp.x - w) * 0.5, vp.y * (0.1 if portrait else 0.06))
	_art.size = Vector2(w, h)
	var s := clampf(minf(vp.x, vp.y) / 720.0, 0.55, 1.2) # (the UI's 720-unit phone width)
	var b := 176.0 * s
	_play.custom_minimum_size = Vector2(b, b)
	_play.size = Vector2(b, b)
	_play.position = Vector2((vp.x - b) * 0.5, vp.y * (0.76 if portrait else 0.7) - b * 0.5)
	_best_row.size = Vector2(vp.x, 48 * s)
	_best_row.position = Vector2(0, _play.position.y + b + 18 * s)
	_best_row.scale = Vector2.ONE * maxf(s, 0.75)
	_best_row.pivot_offset = Vector2(vp.x * 0.5, 0)


## Where the run starts: beside the home world, out along its orbit, nose away from it (as Main.start_run docks).
func _start_place() -> Array:
	var c := Data.planet_pos(0)
	var home := c - Data.system_pos(Data.planet_system(0))
	var out := Vector3(-home.z, 0.0, home.x).normalized()
	return [c + out * (Data.planet_radius(0) + 30.0), out, -home.normalized()]


## Shows the ship at the start place and the camera on it.
func open() -> void:
	if main == null:
		return
	_glide = -1.0
	var sp := _start_place()
	main.ship.position = sp[0]
	main.ship.heading = atan2(-sp[1].x, -sp[1].z)
	main.ship.rotation = Vector3(0, main.ship.heading, 0)
	main.ship.speed = 0.0
	main.ship.show()
	step(0.0)


## The title camera at time t: (camera transform, look point).
func _title_cam(t: float) -> Array:
	var sp := _start_place()
	var p: Vector3 = sp[0]
	var out: Vector3 = sp[1]
	var to_star: Vector3 = sp[2]
	var r := Data.planet_radius(0)
	# a very slow drift: the lean, a turn about the look point and the distance each wander a little
	var tilt := deg_to_rad(cam_tilt + sin(t * 0.031 + 1.3) * 4.0 * drift)
	var turn := sin(t * 0.045) * 0.09 * drift
	var dist := r * cam_dist * (1.0 + sin(t * 0.06) * 0.04 * drift)
	var look := p - out * r * (look_in if size.y > size.x else look_in_wide)
	var o := out.rotated(Vector3.UP, turn)
	var v := (Vector3.UP * cos(tilt) + o * sin(tilt)).rotated(o, -deg_to_rad(cam_side) * signf(o.cross(Vector3.UP).dot(to_star)))
	var pos := look + v * dist
	var tr := Transform3D(Basis.IDENTITY, pos).looking_at(look, o)
	tr.basis = tr.basis.rotated(tr.basis.z.normalized(), sin(t * 0.04 + 0.6) * 0.03 * drift).orthonormalized()
	return [tr, look]


func step(delta: float) -> void:
	if main == null:
		return
	_t += delta
	if main.state == Main.S.TITLE:
		var sp := _start_place()
		# the ship idles: a slow bob and roll
		main.ship.position = sp[0] + Vector3.UP * sin(_t * 0.7) * 0.35
		main.ship.rotation = Vector3(sin(_t * 0.5) * 0.015, main.ship.heading, sin(_t * 0.37) * 0.03)
		var tc := _title_cam(_t)
		main.cam.global_transform = tc[0]
		main.cam.fov = cam_fov
		main.cam.keep_aspect = Camera3D.KEEP_WIDTH if size.y > size.x else Camera3D.KEEP_HEIGHT
		_set_night(title_night)
		_sun.visible = true
		_sun.light_energy = sun_energy
		_sun.global_basis = Basis.looking_at(-(sp[2] as Vector3), Vector3.UP)
		return
	if _glide < 0.0:
		if _sun.visible: # (left the title some other way, e.g. the bot: put the home world back as it was)
			_sun.visible = false
			_set_night(1.0)
		return
	_glide += delta
	var u := clampf(_glide / GLIDE_TIME, 0.0, 1.0)
	var e := u * u * u * (u * (u * 6.0 - 15.0) + 10.0) # (smootherstep: starts and ends at rest)
	var p := main.ship.position
	var a := _from.origin - p
	var b := _to.origin - p
	var axis := a.cross(b)
	var off: Vector3
	if axis.length() < 1e-3:
		off = a.lerp(b, e)
	else:
		var ang := a.normalized().angle_to(b.normalized())
		off = a.normalized().rotated(axis.normalized(), ang * e) * lerpf(a.length(), b.length(), e)
	main.cam.global_position = p + off
	main.cam.fov = lerpf(cam_fov, _to_fov, e)
	var qa := _from.basis.get_rotation_quaternion()
	var qb := _to.basis.get_rotation_quaternion()
	main.cam.global_basis = Basis(qa.slerp(qb, e))
	_set_night(lerpf(title_night, 1.0, e))
	_sun.light_energy = sun_energy * (1.0 - e)
	_sun.visible = e < 1.0
	var port := main.hud.port
	if _glide >= GLIDE_TIME:
		main.cam.global_transform = _to
		port.visible = true
		port.modulate.a = clampf((_glide - GLIDE_TIME) / PORT_FADE, 0.0, 1.0)
		if port.modulate.a >= 1.0:
			_glide = -1.0
	else:
		port.visible = false


var _to_fov := 62.0
var _night0 := {} # each of the home world's materials: [its night uniform, its own value]


## The title darkens the home world's night side, ground (planet.gdshader night_fill) and clouds (clouds.gdshader
## night), by k times their own; eased back on the glide into play.
func _set_night(k: float) -> void:
	if _night0.is_empty():
		for mi: MeshInstance3D in main.planets[0].find_children("*", "MeshInstance3D", true, false):
			for sm in [mi.material_override, mi.get_active_material(0)]:
				if not (sm is ShaderMaterial) or sm.shader == null:
					continue
				var u := "night_fill" if sm.shader.resource_path.ends_with("planet.gdshader") \
						else ("night" if sm.shader.resource_path.ends_with("clouds.gdshader") else "")
				if u == "" or _night0.has(sm):
					continue
				var v0: Variant = sm.get_shader_parameter(u)
				if v0 == null:
					v0 = RenderingServer.shader_get_parameter_default(sm.shader.get_rid(), u)
				_night0[sm] = [u, float(v0)]
	for sm: ShaderMaterial in _night0:
		sm.set_shader_parameter(_night0[sm][0], _night0[sm][1] * k)


func _on_play() -> void:
	_from = main.cam.global_transform
	_from_look = _title_cam(_t)[1]
	main.start_run() # docks at the start place and puts the camera on its dock view
	if main.state != Main.S.PORT:
		return
	_to = main.cam.global_transform
	_to_fov = main.cam.fov
	_to_look = _to.origin - _to.basis.z * (_to.origin - main.ship.position).length()
	main.cam.global_transform = _from
	main.hud.port.visible = false
	main.hud.port.modulate.a = 0.0
	_glide = 0.0
