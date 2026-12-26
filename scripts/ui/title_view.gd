class_name TitleView
extends Control
## The title screen as a live scene from the game: a world huge in the lower view, a different one every time (the
## user, 2026-12-26: "the main menu should be a random planet every time, with ships coming and going"; draw_world,
## TitleShips), the galaxy and sky behind, its star just off the edge lighting it from the side; a slow camera drift. Play glides the camera from this view to the start's dock view (no cut), then the port opens.
## Built by Hud (it is Hud.title); Main calls step() on the title and while docked (main.title_view).
## Words on screen: none but the title art. Layout, framing and numbers are Claude's picks.

## The carved name (tools/build_title.py: redo the name there). Loaded while the title shows and let go when it hides:
## a 1979x690 picture held for the whole run was 5.2 MB of GPU memory in play (the memory pass, 2026-12-23).
const TITLE_ART_PATH := "res://assets/ui/title/title.png"
const TITLE_ASPECT := 1979.0 / 690.0
const GLIDE_TIME := 1.8 # s, title view to the dock view
const PORT_FADE := 0.35 # s, the port fading in at the glide's end

## The view: from well above Zahra near its terminator, looking down across it toward the galaxy's core: the planet a
## broad curve filling the width with its markings, dunes and clouds clear, the star low off one side drawing a
## curved shadow line and a lit rim of air, the galaxy behind. The planet's size is game logic, so the ship is drawn
## small instead (ship_k) and grows back to true size on the glide into play. Placed by the camera: a set distance
## down the view, so it sits at the same place on every screen.
var spot_lean := 6.0 # degrees the camera's spot leans from the planet's top toward its star (the shadow line's place)
var star_off := 42.0 # degrees the star stands off the view's middle at least (out of a portrait picture)
var star_off_wide := 62.0 # (on a wide screen)
var star_off_max := 78.0 # and at most (more, and the near face is dark)
var cam_alt := 24.0 # the camera over the ground, m (portrait)
var cam_alt_wide := 14.0 # (lower on a wide screen: its view is shallower, so the horizon must dip less to sit under the galaxy band)
var look_pitch := 31.0 # degrees the camera looks down from level (portrait)
var look_pitch_wide := 21.0 # (a wide screen's view is shallower)
var ship_dist := 26.0 # the ship down the view, m
var ship_rise := 9.0 # degrees the ship sits above the view's middle
var ship_k := 0.2 # the ship's drawn size on the title (1 = as in play)
var ship_yaw := 32.0 # degrees the ship's nose is turned off the view, so its side and engines show
var ship_glow := 1.4 # its engine glow on the title (power; 1 = full thrust)
var sphere_segments := 256 # the home world's sphere on the title, round the equator (play draws 64): a smooth limb
var cam_fov := 52.0 # degrees across a portrait screen (high on a wide one: cam_fov_wide)
var cam_fov_wide := 64.0
var title_night := 0.25 # the home world's dark side on the title, times its own (ground night_fill, clouds night): a hard terminator
var drift := 1.0 # the slow camera drift's size
var sun_energy := 1.4 # a title-only light along the star's rays (the omni light alone left the day side dim), faded out on the glide

## The title is drawn from every world but these: maps too soft to stand this close to (the small moons, Mercury, Tolt,
## Gorse, Scree), Venus (blank from here), and the throne's system and Tamar (the galaxy's heart turns their sky pale behind the name).
const LEFT_OUT: Array[String] = ["Mercury", "Moon", "Io", "Europa", "Ganymede", "Callisto", "Sennet", "Pell", "Sleet", "Tolt",
	"Gorse", "Scree", "Venus", "Aurel", "Regalia", "Crest", "Bastion", "Tamar"]
const LAST_PATH := "user://title.cfg" # the last world shown, so it is never the same one twice running

var main: Main
var world := 0 # the title's own world this time (home goes back to it when the choosing screen closes)
var ships: TitleShips
var home := 0 # the world the title stands over (the choosing screen moves it to each side's home world)
var pick: StartPick # (FactionPick before 2026-12-23: retired, kept)
var best_label: Label
var _art: TextureRect
var _play: Button
var _best_row: HBoxContainer
var _t := 0.0
var _glide := -1.0 # >= 0 while gliding into play
var _from: Transform3D
var _to: Transform3D
var _sun: DirectionalLight3D


func setup(m: Main) -> void:
	main = m
	process_priority = 100 # (after Lanes: see _process)
	main.set("title_view", self) # (Main's hook: it calls step() on the title and while docked)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_art = TextureRect.new()
	_art.texture = load(TITLE_ART_PATH)
	_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_art)
	_play = Icon.button("play", Vector2(176, 176), Color(1.0, 0.86, 0.62) if Skins.use_v1 else Skins.pal("desert")["buy_text"])
	_play.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS # (the panel kit's art is 2x, mipmapped)
	_play.name = "Play"
	style_button(_play)
	_play.pressed.connect(_open_pick)
	add_child(_play)
	pick = StartPick.new()
	add_child(pick)
	pick.setup(self)
	pick.back.connect(_close_pick)
	pick.chosen.connect(_on_chosen)
	_best_row = HBoxContainer.new()
	_best_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_best_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_best_row.add_child(Icon.make("star", 40, Icon.GOLD))
	best_label = Label.new()
	best_label.add_theme_font_size_override("font_size", 36)
	best_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.7, 0.85))
	best_label.add_theme_constant_override("outline_size", 10) # (read over the pale worlds too)
	best_label.add_theme_color_override("font_outline_color", Color(0.05, 0.03, 0.05, 0.6))
	_best_row.add_child(best_label)
	add_child(_best_row)
	_sun = DirectionalLight3D.new()
	_sun.light_cull_mask = 3 # (ships and planets)
	_sun.light_color = (Data.SYSTEMS[Data.planet_system(home)]["col"] as Color).lerp(Color.WHITE, 0.45)
	add_child(_sun)
	ships = TitleShips.new()
	ships.view = self
	main.add_child(ships)
	resized.connect(_layout)
	visibility_changed.connect(func() -> void:
		if is_visible_in_tree():
			if _art.texture == null:
				_art.texture = load(TITLE_ART_PATH)
			draw_world()
		else:
			ships.clear()
			_art.texture = null)
	_layout()


## The look of the title's buttons, in one place: the panel kit's round button in teal glass (play is the main
## action). The dark disc with a warm ring it replaced is kept for --ui-v1.
static func style_button(b: Button) -> void:
	if not Skins.use_v1:
		# scaled whole, not nine-sliced, so it stays a circle at any size
		var disc := func(tint: Color) -> StyleBoxTexture:
			var sb := Kit.box("round_main", tint)
			sb.set_texture_margin_all(0)
			return sb
		b.add_theme_stylebox_override("normal", disc.call(Color.WHITE))
		b.add_theme_stylebox_override("hover", disc.call(Color(1.12, 1.12, 1.12)))
		b.add_theme_stylebox_override("pressed", disc.call(Color(0.75, 0.8, 0.8)))
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		return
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
	var aspect := TITLE_ASPECT
	var w := vp.x * (0.9 if portrait else 0.42)
	var h := w / aspect
	_art.position = Vector2((vp.x - w) * 0.5, vp.y * (0.1 if portrait else 0.035))
	_art.size = Vector2(w, h)
	var s := clampf(minf(vp.x, vp.y) / 720.0, 0.55, 1.2) # (the UI's 720-unit phone width)
	var b := 176.0 * s
	_play.custom_minimum_size = Vector2(b, b)
	_play.size = Vector2(b, b)
	_play.position = Vector2((vp.x - b) * 0.5, vp.y * (0.76 if portrait else 0.8) - b * 0.5)
	_best_row.size = Vector2(vp.x, 48 * s)
	_best_row.position = Vector2(0, _play.position.y + b + 18 * s)
	_best_row.scale = Vector2.ONE * maxf(s, 0.75)
	_best_row.pivot_offset = Vector2(vp.x * 0.5, 0)


## Where the run starts: beside the home world, out along its orbit, nose away from it (as Main.start_run docks).
func _start_place() -> Array:
	var c := Data.planet_pos(home)
	var rel := c - Data.system_pos(Data.planet_system(home))
	var out := Vector3(-rel.z, 0.0, rel.x).normalized()
	return [c + out * (Data.planet_radius(home) + 30.0), out, -rel.normalized()]


## Stands the title over another world than last time, with its own ships.
func draw_world() -> void:
	var cf := ConfigFile.new()
	cf.load(LAST_PATH)
	var last := String(cf.get_value("title", "world", ""))
	var from: Array[int] = []
	for i in Data.PLANETS.size():
		var n := String(Data.PLANETS[i]["name"])
		if n != last and n not in LEFT_OUT:
			from.append(i)
	world = from.pick_random()
	cf.set_value("title", "world", String(Data.PLANETS[world]["name"]))
	cf.save(LAST_PATH)
	if home == world:
		open()
	else:
		set_home(world)
	ships.begin()


## Main draws only this world of its system while the title shows (its sisters' maps are not read); -1 once it is gone.
func only_world() -> int:
	return home if main.state == Main.S.TITLE else -1


## Puts the ship (unseen until the glide) over the title spot and the camera on it.
func open() -> void:
	if main == null:
		return
	_glide = -1.0
	var sp := _start_place()
	main.ship.heading = atan2(-sp[1].x, -sp[1].z)
	main.ship.speed = 0.0
	step(0.0)


## The title's ship and camera at time t: [ship transform (scaled by ship_k), camera transform].
func _title_pose(t: float) -> Array:
	var c := Data.planet_pos(home)
	var r := Data.planet_radius(home)
	var sk := r / 60.0 # (the view is laid out over a 60 m world: every other is framed the same)
	var to_star: Vector3 = _start_place()[2]
	var u := (Vector3.UP * cos(deg_to_rad(spot_lean)) + to_star * sin(deg_to_rad(spot_lean))).normalized()
	var core := Vector3(-c.x, 0.0, -c.z).normalized() # (Sagittarius A* is the map's origin)
	var v := (core - u * core.dot(u)).normalized()
	# turned from the core until the star stands off to one side: ahead it glared behind the name, behind us the face
	# we look over was its night (Zahra's star stands about 50 degrees off)
	var lit := (to_star - u * to_star.dot(u)).normalized()
	var off := v.signed_angle_to(lit, u)
	var wide := size.x >= size.y
	var want := clampf(absf(off), deg_to_rad(star_off_wide if wide else star_off), deg_to_rad(star_off_max)) * (1.0 if off >= 0.0 else -1.0)
	v = v.rotated(u, off - want)
	# a very slow drift: the view turns a little about the spot and the camera eases up and down
	v = v.rotated(u, sin(t * 0.045) * 0.05 * drift)
	var side := v.cross(u).normalized()
	var cp := c + u * (r + sk * (cam_alt if size.y > size.x else cam_alt_wide) * (1.0 + sin(t * 0.06) * 0.04 * drift))
	var pitch := deg_to_rad((look_pitch if size.y > size.x else look_pitch_wide) + sin(t * 0.031 + 1.3) * 0.8 * drift)
	var fwd := v.rotated(side, -pitch)
	var cb := Basis.looking_at(fwd, u)
	var p := cp + v.rotated(side, -pitch + deg_to_rad(ship_rise)) * ship_dist * sk + u * sin(t * 0.7) * 0.06
	var f := v.rotated(u, deg_to_rad(ship_yaw + sin(t * 0.21) * 2.0))
	var sb := Basis.looking_at(f, u).rotated(f, sin(t * 0.37) * 0.04).scaled(Vector3.ONE * ship_k * sk)
	return [Transform3D(sb, p), Transform3D(cb, cp)]


## The home world's satellites and station are left out of the title (one kept drifting through the frame beside the small
## ship). Lanes shows them again each frame it finds them hidden, so this runs after it (process_priority) and
## stops when the title closes.
func _process(_delta: float) -> void:
	if main == null or main.lanes == null or not (main.state == Main.S.TITLE or _glide >= 0.0):
		return
	var c := Data.planet_pos(home)
	for o in main.lanes.outposts:
		var n: Node3D = o.get("node")
		if n != null and (o["pos"] as Vector3).distance_to(c) < 400.0:
			n.visible = false


## A point between a and b about the home world's centre (so a path between two places over it never cuts it).
func _round(a: Vector3, b: Vector3, e: float) -> Vector3:
	var c := Data.planet_pos(home)
	var da := a - c
	var db := b - c
	var axis := da.cross(db)
	if axis.length() < 1e-4:
		return a.lerp(b, e)
	return c + da.normalized().rotated(axis.normalized(), da.normalized().angle_to(db.normalized()) * e) \
			* lerpf(da.length(), db.length(), e)


func step(delta: float) -> void:
	if main == null:
		return
	_t += delta
	if main.state == Main.S.TITLE:
		var pose := _title_pose(_t)
		main.ship.transform = pose[0]
		main.ship.visible = false # (TitleShips' come and go instead; yours flies in on the glide)
		if main.ship.glow:
			main.ship.glow.power = ship_glow
		main.cam.global_transform = pose[1]
		var portrait := size.y > size.x
		main.cam.fov = cam_fov if portrait else cam_fov_wide
		main.cam.keep_aspect = Camera3D.KEEP_WIDTH if portrait else Camera3D.KEEP_HEIGHT
		_set_night(title_night)
		_fine_sphere(true)
		_sun.visible = true
		_sun.light_energy = sun_energy
		_sun.global_basis = Basis.looking_at(-(_start_place()[2] as Vector3), Vector3.UP)
		if ships.visible:
			ships.step(delta)
		return
	if _glide < 0.0:
		if _sun.visible: # (left the title some other way, e.g. the bot: put the home world back as it was)
			_sun.visible = false
			_set_night(1.0)
			_fine_sphere(false)
		return
	_glide += delta
	var u := clampf(_glide / GLIDE_TIME, 0.0, 1.0)
	var e := u * u * u * (u * (u * 6.0 - 15.0) + 10.0) # (smootherstep: starts and ends at rest)
	# the ship flies from the title spot to the start place, growing to its true size; the camera comes round with it
	var sq := _ship_from.basis.get_rotation_quaternion().slerp(_ship_to.basis.get_rotation_quaternion(), e)
	var k := lerpf(_ship_from.basis.get_scale().x, 1.0, e)
	main.ship.transform = Transform3D(Basis(sq).scaled(Vector3.ONE * k), _round(_ship_from.origin, _ship_to.origin, e))
	main.cam.global_position = main._keep_out(_round(_from.origin, _to.origin, e), 2.0)
	main.cam.fov = lerpf(_from_fov, _to_fov, e)
	var qa := _from.basis.get_rotation_quaternion()
	var qb := _to.basis.get_rotation_quaternion()
	main.cam.global_basis = Basis(qa.slerp(qb, e))
	_set_night(lerpf(title_night, 1.0, e))
	_sun.light_energy = sun_energy * (1.0 - e)
	_sun.visible = e < 1.0
	var port := main.hud.port
	if _glide >= GLIDE_TIME:
		main.cam.global_transform = _to
		main.ship.transform = _ship_to
		_fine_sphere(false)
		port.visible = true
		port.modulate.a = clampf((_glide - GLIDE_TIME) / PORT_FADE, 0.0, 1.0)
		if port.modulate.a >= 1.0:
			_glide = -1.0
	else:
		port.visible = false


var _to_fov := 62.0
var _from_fov := 42.0
var _ship_from: Transform3D
var _ship_to: Transform3D
var _night0 := {} # each of the home world's materials: [its night uniform, its value, its own setting (null if unset)]
var _night_read := false


func _exit_tree() -> void:
	# (leaving early, mid-title or mid-glide: the home world's shared materials and spheres back as they were)
	if not _night0.is_empty():
		_set_night(1.0)
	_fine_sphere(false)
var _spheres := {} # the home world's sphere instances on the title -> the mesh each had


## The home world drawn with a finer sphere on the title (a smooth limb), its own put back once play starts. The
## spheres are Models.unit_sphere, shared by every body (scaled per instance), so each instance is given a finer
## shared one rather than the shared mesh being changed.
func _fine_sphere(on: bool) -> void:
	if on and _spheres.is_empty():
		for mi: MeshInstance3D in main.planets[home].find_children("*", "MeshInstance3D", true, false):
			var sm := mi.mesh as SphereMesh
			if sm == null:
				continue
			var k := float(sphere_segments) / float(sm.radial_segments)
			if k > 1.0:
				_spheres[mi] = sm
				mi.mesh = Models.unit_sphere(sphere_segments, int(sm.rings * k))
	elif not on and not _spheres.is_empty():
		for mi: MeshInstance3D in _spheres:
			if is_instance_valid(mi):
				mi.mesh = _spheres[mi]
		_spheres.clear()


## The title darkens the home world's night side, ground (planet.gdshader night_fill) and clouds (clouds.gdshader
## night), by k times their own; eased back on the glide into play.
func _set_night(k: float) -> void:
	if not _night_read: # (read once: a material whose value can't be read, e.g. headless, is left alone)
		_night_read = true
		for mi: MeshInstance3D in main.planets[home].find_children("*", "MeshInstance3D", true, false):
			for sm in [mi.material_override, mi.get_active_material(0)]:
				if not (sm is ShaderMaterial) or sm.shader == null:
					continue
				var u := "night_fill" if sm.shader.resource_path.ends_with("planet.gdshader") \
						else ("night" if sm.shader.resource_path.ends_with("clouds.gdshader") else "")
				if u == "" or _night0.has(sm):
					continue
				var own: Variant = sm.get_shader_parameter(u) # (null: the shader's default is used)
				var v0: Variant = own
				if v0 == null:
					v0 = RenderingServer.shader_get_parameter_default(sm.shader.get_rid(), u)
				if not (v0 is float or v0 is int):
					continue
				_night0[sm] = [u, float(v0), own]
	for sm: ShaderMaterial in _night0:
		var row: Array = _night0[sm]
		# k 1 puts back exactly what the material had, unset included
		sm.set_shader_parameter(row[0], row[2] if k == 1.0 else row[1] * k)


## Play opens the choosing screen over the title.
func _open_pick() -> void:
	_art.hide()
	_play.hide()
	_best_row.hide()
	ships.hide() # (held where they are till it closes)
	pick.open()


func _close_pick() -> void:
	pick.close()
	set_home(world)
	ships.show()
	_art.show()
	_play.show()
	_best_row.show()


## Chosen: start world p and hull h (StartPick saved both; the side is p's system's). The screen already stands over p,
## so the run starts docked there and the glide goes from this view down to it. The title art stays hidden.
func _on_chosen(p: int, _h: int) -> void:
	var f := Data.start_side(p)
	if f >= 0 and f < 4:
		FactionPick.save_side(f) # (the old side file, still read by the faction screen kept retired)
	main.ship.visible = true # (the pick hid it; the glide flies it down)
	set_home(p)
	_on_play()
	if main.run != null and main.state == Main.S.PORT:
		pick.deal_hand(main.run.hand) # the hand out of the world while the view glides down; the pick closes itself
	else:
		pick.close()


## Back to the choosing screen (a restart at the end of a run): the title scene, then the picker over it.
func reopen_pick() -> void:
	open()
	_open_pick()


## A tap or click during the glide into play skips to its end (the port then fades in as usual).
func _input(e: InputEvent) -> void:
	if _glide < 0.0 or _glide >= GLIDE_TIME:
		return
	if (e is InputEventScreenTouch and e.pressed) or (e is InputEventMouseButton and e.pressed):
		_glide = GLIDE_TIME
		if pick.visible and pick.page == 2: # (the same tap skips the deal over it: handled here, the pick never sees it)
			pick._skip_deal()
		get_viewport().set_input_as_handled()


## The choosing screen draws its own world, so behind it the title's home system is left out (only the galaxy and the
## stars stay): every drawn part of its planets is put on no render layer (Main sets layers once, at build, and
## its visible each frame, so layers are the hook), and put back when off.
var _hidden := {} # VisualInstance3D -> its layers
var _hide_on := false


func hide_home(on: bool) -> void:
	_hide_on = on
	for v: VisualInstance3D in _hidden:
		if is_instance_valid(v):
			v.layers = _hidden[v]
	_hidden.clear()
	if not on or main == null:
		return
	var s := Data.planet_system(home)
	var roots: Array[Node] = [main.stars[s]] # (its sun too: held sideways it hung beside the chosen ship like a moon)
	for i in main.planets.size():
		if Data.planet_system(i) == s:
			roots.append(main.planets[i])
	for r in roots:
		for v: VisualInstance3D in r.find_children("*", "VisualInstance3D", true, false):
			_hidden[v] = v.layers
			v.layers = 0


## Stands the title over world i instead: the old world's night and sphere put back, the light and layer moved.
func set_home(i: int) -> void:
	if i == home:
		return
	if _hide_on:
		hide_home(false)
		_hide_on = true
	if not _night0.is_empty():
		_set_night(1.0)
	_fine_sphere(false)
	_night0.clear()
	_night_read = false
	home = i
	_sun.light_color = (Data.SYSTEMS[Data.planet_system(home)]["col"] as Color).lerp(Color.WHITE, 0.45)
	open()
	if _hide_on:
		hide_home(true)


func _on_play() -> void:
	_from = main.cam.global_transform
	_from_fov = main.cam.fov
	_ship_from = main.ship.transform
	main.start_run() # docks at the start place and puts the camera on its dock view
	if main.state != Main.S.PORT:
		return
	_to = main.cam.global_transform
	_to_fov = main.cam.fov
	_ship_to = main.ship.transform
	main.cam.global_transform = _from
	main.ship.transform = _ship_from
	main.hud.port.visible = false
	main.hud.port.modulate.a = 0.0
	_glide = 0.0
