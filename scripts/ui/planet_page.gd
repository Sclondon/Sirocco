class_name PlanetPage
extends Control
## A world's lore page (the user, 2026-12-25: "make it so when you click on a planet it opens up its lore page", then
## "The lore page should looke like the video we made"): the Guild Archive terminal of that video
## (FrontRangeInstituteGames/GuildArchive, scripts/terminal.gd and look.gd), live in the game. Opened by a tap on a
## planet or moon on the star chart (MapUI._tap -> Hud.open_planet).
##   - The world builds up from below in a ticked ring; its name, system and lore come in Guild script, and a cyan
##     scan line crosses the page and turns them into English. A tap brings it all in at once.
##   - The system's worlds down the left, as the video's list of entries: tap one, or the chevrons, for its page.
##   - The lines and words are drawn into a picture of their own and shown through the CRT shader (glow, scanlines,
##     colour fringes, a rolling band, glitch bursts), added onto dark glass.
##   - Under the lore, the days, the spice and the set-course key of the chart's own card, so a tap on a planet still
##     leads to a course.
## The lore is scripts/lore.gd. Changed from the video for the game: the script turns sooner (a page is opened to be
## read) and doesn't turn back, no callouts, no bulge or bloom over the whole screen (they need a copy of it).
## Measures are design units: the page is 1080 wide upright, as the video. Built when opened and freed when closed.

const AMBER := Color(1.0, 0.64, 0.26)
const SAND := Color(0.95, 0.86, 0.68)
const DIM := Color(1.0, 0.64, 0.26, 0.58)
const CYAN := Color(0.42, 0.9, 1.0)
const GLASS := Color(0.055, 0.042, 0.03)
const DEEP := Color(0.012, 0.009, 0.007)
const RED := Color(1.0, 0.36, 0.26)
const LIGHT := Vector3(-0.55, 0.5, 0.67)
const CRT := {"scan_k": 0.5, "fringe_px": 3.0, "glow": 1.1, "roll": 0.2, "flicker": 1.0, "tear": 0.07}

# the clock (seconds into an entry)
const FORM := Vector2(0.0, 0.8)
const TYPE := Vector2(0.1, 0.6)
const SWEEP := Vector2(1.1, 2.6)
const LEAVE := 0.3 # the world breaking up before the next one
const PERIOD := 15.0
const TURN := 36.0 # seconds a turn
const REACH := 1.45 # half the world's view, in its radii

const NAME_SIZE := 104
const SUB_SIZE := 46
const LORE_SIZE := 50 # (a tall phone has room for more: LORE_TALL)
const LORE_TALL := 58
const LORE_LINE := 1.24 # a line's height in letter sizes
const GLOBE_R := 42.0
const ROWS := 5 # worlds shown in the list at once

var main: Main
var planet := -1
var worlds: Array[int] = [] # the system's
var p := 0.0
var _t := 0.0
var _leave := -1.0
var _next := -1
var _paused_game := false
var _map_was := Color.WHITE

var _u := 1.0 # this control's units to a design unit
var _page := Vector2(1080, 1920) # the page in design units
var _wide := false
var _x0 := 60.0 # the text column
var _x1 := 1020.0
var _name_y := 158.0
var _c := Vector2(610, 700) # the world's middle and radius
var _r := 300.0
var _px := 1.0 # screen pixels to a design unit
var _list_x := 112.0
var _list_top := 400.0
var _step := 132.0
var _log := Rect2()
var _close_r := Rect2()
var _go_r := Rect2()

var _back: Control
var _planet_vp: SubViewport
var _planet_tr: TextureRect
var _front_vp: SubViewport
var _front: Control
var _front_tr: TextureRect
var _crt: ShaderMaterial
var _pivot: Node3D
var _spin: Node3D
var _surf: ShaderMaterial
var _sky: ShaderMaterial
var _air: ShaderMaterial
var _sky_mesh: MeshInstance3D
var _air_mesh: MeshInstance3D
var _ring: MeshInstance3D
var _ring_mat: StandardMaterial3D
var _globes: Array[ColorRect] = []
var _icons := {} # day, fuel, toll, warn, go

var _name: Words
var _sub: Words
var _lore: Words
var _kept: Words

static var _halo: Texture2D


## A block of text laid out once in its English font; each letter is drawn hidden, as its Guild rune fitted into the
## letter's box (nothing moves when it turns), or in English. After GuildArchive's guild_text.gd.
class Words:
	var chars: Array = [] # {c, pos (baseline left), adv}
	var font: Font
	var size: int
	var lines := 1

	func _init(text: String, f: Font, sz: int, at: Vector2, room := 1e9, line_h := 0.0) -> void:
		font = f
		size = sz
		var space := f.get_char_size(32, sz).x
		var x := 0.0
		var y := 0.0
		for word in text.split(" ", false):
			var ww := 0.0
			for k in word.length():
				ww += f.get_char_size(word.unicode_at(k), sz).x
			if x > 0.0 and x + ww > room:
				x = 0.0
				y += line_h
				lines += 1
			for k in word.length():
				var code := word.unicode_at(k)
				var adv := f.get_char_size(code, sz).x
				chars.append({"c": code, "pos": at + Vector2(x, y), "adv": adv})
				x += adv
			x += space

	## fn(ch) -> (0 rune, 1 English, 2 English lit by the scan; alpha)
	func draw(ci: CanvasItem, col: Color, fn: Callable) -> void:
		for ch: Dictionary in chars:
			var st: Vector2 = fn.call(ch)
			if st.y <= 0.0:
				continue
			var c := Color(CYAN if st.x > 1.5 else col, col.a * st.y)
			var code: int = ch.c
			if st.x < 0.5 and RuneText._letter(code):
				var up := String.chr(code).to_upper()
				var w := RuneText.GUILD.get_char_size(up.unicode_at(0), size).x
				var k := minf(1.0, ch.adv * 0.96 / maxf(w, 1.0))
				ci.draw_set_transform(ch.pos + Vector2((ch.adv - w * k) * 0.5, 0.0), 0.0, Vector2(k, k))
				ci.draw_char(RuneText.GUILD, Vector2.ZERO, up, size, c)
				ci.draw_set_transform_matrix(Transform2D.IDENTITY)
			else:
				ci.draw_char(font, ch.pos, String.chr(code), size, c)


func _init(m: Main, i: int) -> void:
	main = m
	planet = i


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	for i in Data.PLANETS.size():
		if Data.planet_system(i) == Data.planet_system(planet):
			worlds.append(i)
	_build()
	resized.connect(_fit)
	_load(planet)
	# the chart behind is not drawn (it can't be hidden: that gives its camera back) and holds still
	_map_was = main.hud.map.modulate
	main.hud.map.modulate = Color(1, 1, 1, 0)
	if not get_tree().paused:
		get_tree().paused = true
		_paused_game = true
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.15)


func close() -> void:
	if is_queued_for_deletion():
		return
	hide()
	main.hud.map.modulate = _map_was
	if _paused_game:
		get_tree().paused = false
		_paused_game = false
	queue_free()


## Another world of this system: the one shown breaks up, then its page comes in.
func go_to(i: int) -> void:
	if i != planet:
		_next = i
		_leave = 0.0


# ---------------------------------------------------------------- building

func _build() -> void:
	_back = Control.new()
	_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_back.draw.connect(_draw_back)
	add_child(_back)
	for i in worlds:
		var g := ColorRect.new()
		g.mouse_filter = Control.MOUSE_FILTER_IGNORE
		g.size = Vector2.ONE * GLOBE_R * 2.0
		var gm := ShaderMaterial.new()
		gm.shader = preload("res://shaders/archive/globe.gdshader")
		gm.set_shader_parameter("surface", Models.tier_tex("res://assets/planets/%s_surface.png" % Data.planet_key(i), 0))
		g.material = gm
		_back.add_child(g)
		_globes.append(g)
	# the world, on a clear view of its own laid over the glass
	_planet_vp = SubViewport.new()
	_planet_vp.own_world_3d = true
	_planet_vp.transparent_bg = true
	_planet_vp.msaa_3d = Viewport.MSAA_2X
	_planet_vp.size = Vector2i(2, 2)
	_planet_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_planet_vp)
	var cam := Camera3D.new()
	cam.fov = 30.0
	cam.position = Vector3(0, 0, REACH / tan(deg_to_rad(15.0)))
	_planet_vp.add_child(cam)
	_pivot = Node3D.new()
	_pivot.rotation_degrees = Vector3(16.0, 0.0, -12.0)
	_planet_vp.add_child(_pivot)
	_spin = Node3D.new()
	_pivot.add_child(_spin)
	_surf = ShaderMaterial.new()
	_surf.shader = preload("res://shaders/archive/planet.gdshader")
	_sky = ShaderMaterial.new()
	_sky.shader = preload("res://shaders/archive/clouds.gdshader")
	_air = ShaderMaterial.new()
	_air.shader = preload("res://shaders/archive/air.gdshader")
	_ball(_spin, _surf, 1.0)
	_sky_mesh = _ball(_spin, _sky, 1.012)
	_air_mesh = _ball(_pivot, _air, 1.07)
	for m: ShaderMaterial in [_surf, _sky, _air]:
		m.set_shader_parameter("light_dir", LIGHT)
	_planet_tr = TextureRect.new()
	_planet_tr.texture = _planet_vp.get_texture()
	_planet_tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_planet_tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pm := CanvasItemMaterial.new()
	pm.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	_planet_tr.material = pm
	add_child(_planet_tr)
	# the lines and words, through the CRT
	_front_vp = SubViewport.new()
	_front_vp.transparent_bg = true
	_front_vp.disable_3d = true
	_front_vp.size = Vector2i(2, 2)
	_front_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_front_vp)
	_front = Control.new()
	_front.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_front.draw.connect(_draw_front)
	_front_vp.add_child(_front)
	for k: String in ["day", "fuel", "toll", "warn", "go"]:
		var ic := Icon.make({"toll": "coin", "go": "course"}.get(k, k), 76.0, RED if k == "warn" else AMBER)
		ic.size = Vector2(76, 76)
		_front.add_child(ic)
		_icons[k] = ic
	_front_tr = TextureRect.new()
	_front_tr.texture = _front_vp.get_texture()
	_front_tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_front_tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crt = ShaderMaterial.new()
	_crt.shader = preload("res://shaders/archive/crt.gdshader")
	for k: String in CRT:
		_crt.set_shader_parameter(k, CRT[k])
	_crt.set_shader_parameter("period", PERIOD)
	_front_tr.material = _crt
	add_child(_front_tr)
	if _halo == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.45, Color(1, 1, 1, 0.55))
		var gt := GradientTexture2D.new()
		gt.gradient = g
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(1.0, 0.5)
		gt.width = 128
		gt.height = 128
		_halo = gt


func _ball(to: Node3D, m: Material, r: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = Models.unit_sphere(64, 32)
	mi.material_override = m
	mi.scale = Vector3.ONE * r
	to.add_child(mi)
	return mi


## Puts world i on the page and starts its clock.
func _load(i: int) -> void:
	planet = i
	p = 0.0
	_leave = -1.0
	_next = -1
	var look := Data.planet_look(i)
	var key := Data.planet_key(i)
	var rim: Color = (look["dot"] as Color) * 0.45
	if float(look.get("atmo_k", 0.0)) > 0.0 and look.has("atmo"):
		rim = look["atmo"]
	_surf.set_shader_parameter("surface", load("res://assets/planets/%s_surface.png" % key))
	_surf.set_shader_parameter("rim_col", rim)
	_air.set_shader_parameter("air_col", rim)
	_air_mesh.visible = float(look.get("atmo_k", 0.0)) > 0.0 # (no air, no glow)
	var lava := String(look.get("liquid", "")) == "lava"
	_surf.set_shader_parameter("glow_col", Color(look.get("glow", Color(1.0, 0.4, 0.1)), 1.1 if lava else 0.0))
	var cover := float(look.get("clouds", 0.0))
	_sky_mesh.visible = cover > 0.0
	_sky.set_shader_parameter("clouds", load("res://assets/planets/%s_clouds.png" % key) if cover > 0.0 else null)
	_sky.set_shader_parameter("cover", cover)
	_sky.set_shader_parameter("cloud_col", look.get("cloud_col", Color.WHITE))
	_sky.set_shader_parameter("cloud_k", 0.8)
	# a ring: the game's own band, taken off its model, the world drawn smaller so the ring fits the view
	if _ring != null:
		_ring.queue_free()
		_ring = null
	var k := 1.0
	var row: Array = Data.PLANETS[i].get("ring", [])
	if row.size() == 3:
		k = minf(1.0, 1.36 / float(row[1]))
		var model := Models.planet(i)
		Models.set_maps(model, true)
		for n in model.get_children():
			if n.name == "Ring":
				_ring = n
		model.remove_child(_ring)
		model.free()
		_ring_mat = _ring.get_active_material(0)
		_ring.scale = Vector3.ONE / Data.planet_radius(i)
		_pivot.add_child(_ring)
	_pivot.scale = Vector3.ONE * k
	for m: ShaderMaterial in [_surf, _sky, _air]:
		m.set_shader_parameter("radius", k)
	_fit()


## The way there, from the chart's card (MapUI._pick has just filled it): [icon, words, colour].
func _way() -> Array:
	var map := main.hud.map
	var out := [["day", map._days_l.text, SAND if map._days_l.modulate == Color.WHITE else RED],
		["fuel", map._fuel_l.text, SAND if map._fuel_l.modulate == Color.WHITE else RED]]
	if map._toll_box.visible:
		out.append(["toll", map._toll_l.text, SAND if map._toll_l.modulate == Color.WHITE else RED])
	if map._warn.visible:
		out.append(["warn", "", RED])
	return out


# ---------------------------------------------------------------- layout

func _fit() -> void:
	if _front == null or size.x < 2.0 or size.y < 2.0:
		return
	_wide = size.x > size.y * 1.2
	_u = minf(size.y / 1080.0, size.x / 2000.0) if _wide else minf(size.x / 1080.0, size.y / 1700.0)
	_page = size / _u
	var w := _page.x
	var h := _page.y
	var ox := 0.0 if _wide else (w - 1080.0) * 0.5 # (a squat window: the column in the middle)
	_close_r = Rect2((w if _wide else ox + 1080.0) - 60.0 - 96.0, 48.0, 96, 96)
	_x0 = maxf(1130.0, w * 0.5) if _wide else ox + 60.0
	_x1 = w - 60.0 if _wide else ox + 1020.0
	var bottom := h - 60.0
	var lore_x := _x0 + 42.0
	var ls := LORE_TALL if not _wide and h > 2000.0 else LORE_SIZE
	_lore = Words.new(Lore.of(planet), Fonts.archive_text(), ls, Vector2.ZERO, _x1 - lore_x - 40.0, ls * LORE_LINE)
	var lh := _lore.lines * ls * LORE_LINE + 78.0
	_go_r = Rect2(_x1 - 250.0, bottom - 124.0, 250.0, 124.0)
	if _wide:
		_log = Rect2(_x0, minf(360.0, _go_r.position.y - 40.0 - lh), _x1 - _x0, lh)
		_c = Vector2((190.0 + _x0) * 0.5 + 20.0, h * 0.5)
		_r = minf(h * 0.5 - 150.0, (_x0 - 190.0) * 0.5 - 130.0)
		_list_x = 110.0
	else:
		_log = Rect2(_x0, _go_r.position.y - 36.0 - lh, _x1 - _x0, lh)
		var top := _name_y + (190.0 if _rule() != "" else 110.0)
		_c = Vector2(ox + 610.0, (top + _log.position.y) * 0.5)
		_r = minf((_log.position.y - top) * 0.5 - 104.0, 318.0)
		_list_x = ox + 116.0
	for ch: Dictionary in _lore.chars:
		ch.pos += Vector2(lore_x, _log.position.y + 78.0)
	var nm := Data.planet_name(planet).to_upper()
	var room := _close_r.position.x - 30.0 - _x0
	var ns := NAME_SIZE
	while ns > 40 and Fonts.archive_name().get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, ns).x > room:
		ns -= 2
	_name = Words.new(nm, Fonts.archive_name(), ns, Vector2(_x0, _name_y))
	var s := Data.planet_system(planet)
	_sub = Words.new(("%s · %s" % [Data.system_name(s), Data.system_real(s)]).to_upper(), Fonts.archive_label(), SUB_SIZE, Vector2(_x0 + 4.0, _name_y + 66.0))
	_kept = Words.new("LOG", Fonts.archive_label(), 34, Vector2(_log.position.x + 330.0, _log.position.y - 14.0))
	var n := _rows().size()
	_step = minf(132.0, (_r * 2.0 + 120.0) / maxf(n, 1.0))
	_list_top = _c.y - (n - 1) * _step * 0.5
	# the pictures at the screen's own pixels
	var px := _u * get_viewport().get_final_transform().get_scale().x
	_px = px
	_back.scale = Vector2(_u, _u)
	_back.size = _page
	_front_vp.size = Vector2i((_page * px).ceil())
	_front.scale = Vector2(px, px)
	_front.size = _page
	_front_tr.size = size
	var d := _r * REACH * 2.0
	_planet_vp.size = Vector2i.ONE * maxi(2, ceili(d * px))
	_planet_tr.position = (_c - Vector2(d, d) * 0.5) * _u
	_planet_tr.size = Vector2(d, d) * _u
	_crt.set_shader_parameter("unit", px)
	_crt.set_shader_parameter("read", Vector4(_log.position.x / w, _log.position.y / h, _log.end.x / w, 1.0)) # the lore and the figures: hardly fringed
	_crt.set_shader_parameter("scan_px", maxf(3.0, 7.0 * px))
	_place_list()
	# the way there
	for ic: Icon in _icons.values():
		ic.visible = false
	var x := _x0
	for e: Array in _way():
		var ic: Icon = _icons[e[0]]
		ic.position = Vector2(x, _go_r.get_center().y - 38.0)
		ic.visible = true
		x += 88.0
		if e[1] != "":
			x += Fonts.archive_label().get_string_size(e[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 56).x + 34.0
	var go: Icon = _icons["go"]
	go.set_kind("check" if _is_course() else "course", AMBER)
	go.size = Vector2(104, 104)
	go.position = _go_r.get_center() - Vector2(52, 52)
	go.visible = true
	_apply()


## The port's rule here (Cards.RULES), "" none: its plaque and words stand under the name.
func _rule() -> String:
	return main.run.rule_at(planet) if main.run != null else ""


func _is_course() -> bool:
	return main.hud.map._go.disabled


## The worlds in the list now: up to ROWS of the system's, round the one shown.
func _rows() -> Array[int]:
	var at := clampi(worlds.find(planet) - ROWS / 2, 0, maxi(0, worlds.size() - ROWS))
	return worlds.slice(at, at + ROWS)


func _row_at(k: int) -> Vector2:
	return Vector2(_list_x, _list_top + k * _step)


func _place_list() -> void:
	var rows := _rows()
	for j in worlds.size():
		var k := rows.find(worlds[j])
		_globes[j].visible = k >= 0
		if k >= 0:
			_globes[j].position = _row_at(k) - _globes[j].size * 0.5


# ---------------------------------------------------------------- the clock

func _process(delta: float) -> void:
	_t += delta
	p += delta
	if _leave >= 0.0:
		_leave += delta
		if _leave >= LEAVE:
			var map := main.hud.map
			map._pick(map._sel_planet(_next), true)
			_load(_next)
			return
	_apply()


func _apply() -> void:
	_spin.rotation.y = TAU * _t / TURN
	var form := smoothstep(0.0, 1.0, _ramp(p, FORM))
	var unform := clampf(_leave / LEAVE, 0.0, 1.0) if _leave >= 0.0 else 0.0
	for m: ShaderMaterial in [_surf, _sky, _air]:
		m.set_shader_parameter("form", form)
		m.set_shader_parameter("unform", unform)
	if _ring != null:
		_ring_mat.albedo_color.a = form * (1.0 - unform)
	var d := _r * REACH * 2.0
	_surf.set_shader_parameter("scan_px", (_scan_x() - _c.x + d * 0.5) / d * _planet_vp.size.x)
	_surf.set_shader_parameter("scan_on", _scan_on())
	_sky.set_shader_parameter("drift", _t / 90.0)
	var g := _glitch()
	_crt.set_shader_parameter("t", fposmod(_t, PERIOD))
	_crt.set_shader_parameter("glitch", g.x)
	_crt.set_shader_parameter("gseed", g.y)
	_crt.set_shader_parameter("gy", Vector2(0.0, g.z))
	for j in _globes.size():
		if _globes[j].visible:
			(_globes[j].material as ShaderMaterial).set_shader_parameter("turn", fposmod(_t / PERIOD + j * 0.17, 1.0))
	_back.queue_redraw()
	_front.queue_redraw()


static func _ramp(x: float, ab: Vector2) -> float:
	return clampf((x - ab.x) / (ab.y - ab.x), 0.0, 1.0)


func _scan_x() -> float:
	return lerpf(-10.0, _page.x + 10.0, smoothstep(0.0, 1.0, _ramp(p, SWEEP))) if p >= SWEEP.x and p <= SWEEP.y else -1000.0


func _scan_on() -> float:
	var k := _ramp(p, SWEEP)
	return minf(1.0, minf(k, 1.0 - k) * 12.0)


## A glitch burst now: (strength, seed, the bottom of the torn part as a share of the page). Once the words can be read
## the bursts are rare and stay off the lore.
func _glitch() -> Vector3:
	if _leave >= 0.0:
		return Vector3(sin(PI * clampf(_leave / LEAVE, 0.0, 1.0)), floorf(_leave * 24.0), 1.0)
	for g: Vector2 in [Vector2(0.75, 0.16), Vector2(SWEEP.y + 0.1, 0.12)]:
		if p >= g.x and p < g.x + g.y:
			return Vector3(sin(PI * (p - g.x) / g.y), g.x * 7.0 + floorf(p * 24.0), 1.0 if p < SWEEP.x else _calm())
	var q := fposmod(p - SWEEP.y, 6.5) - 6.3
	if p > SWEEP.y and q > 0.0:
		return Vector3(sin(PI * q / 0.2), floorf(p * 24.0), _calm())
	return Vector3(0, 0, 1)


func _calm() -> float:
	return (_name_y + 80.0 if _wide else _log.position.y - 24.0) / _page.y


static func _h(a: float, b: float) -> float:
	return fposmod(sin(a * 12.9898 + b * 78.233) * 43758.5453, 1.0)


func _letter(ch: Dictionary) -> Vector2:
	var pos: Vector2 = ch.pos
	var at := TYPE.x + (TYPE.y - TYPE.x) * clampf(pos.y / _page.y, 0.0, 1.0) + pos.x / _page.x * 0.12
	var a := clampf((p - at) / 0.1, 0.0, 1.0)
	if _leave >= 0.0:
		return Vector2(0, a * (1.0 - _leave / LEAVE))
	if p < SWEEP.x:
		return Vector2(0, a)
	if p <= SWEEP.y:
		var d := _scan_x() - pos.x - float(ch.adv) * 0.5
		return Vector2(0.0 if d < 0.0 else (2.0 if d < 70.0 else 1.0), a)
	# a letter of the heading slips back into script now and then, many in a burst; never the lore, which is being read
	if pos.y < _name_y + 80.0:
		var g := _glitch()
		var salt := pos.x * 0.131 + pos.y * 0.717
		if (g.x > 0.0 and _h(salt, g.y) < 0.3) or _h(salt, floorf(p * 5.0)) < 0.007:
			return Vector2(0, a)
	return Vector2(1, a)


# ---------------------------------------------------------------- drawing

func _line(ci: CanvasItem, a: Vector2, b: Vector2, c: Color, w := 3.0) -> void:
	ci.draw_line(a, b, c, maxf(w, 1.2 / _px), true)


func _arc(ci: CanvasItem, r: float, a0: float, a1: float, col: Color) -> void:
	ci.draw_arc(_c, r, deg_to_rad(a0), deg_to_rad(a1), maxi(8, int(absf(a1 - a0) / 2.0)), col, maxf(3.0, 1.2 / _px), true)


func _hex(ci: CanvasItem, c: Vector2, r: float) -> void:
	var pts := PackedVector2Array()
	for k in 7:
		pts.append(c + Vector2.from_angle(deg_to_rad(60.0 * k + 30.0)) * r)
	ci.draw_polyline(pts, AMBER, 3.0, true)


func _chevron(ci: CanvasItem, c: Vector2, d: float, col: Color) -> void:
	ci.draw_polyline(PackedVector2Array([c + Vector2(-22, -10 * d), c + Vector2(0, 10 * d), c + Vector2(22, -10 * d)]), col, 4.0, true)


## A plate with two corners cut, as the log's.
func _plate(r: Rect2, ch: float) -> PackedVector2Array:
	return PackedVector2Array([r.position + Vector2(0, ch), r.position + Vector2(ch, 0), Vector2(r.end.x, r.position.y),
		r.end - Vector2(0, ch), r.end - Vector2(ch, 0), Vector2(r.position.x, r.end.y), r.position + Vector2(0, ch)])


## The dark glass, the glow behind the world.
func _draw_back() -> void:
	_back.draw_rect(Rect2(Vector2.ZERO, _page), DEEP)
	var g := _page.length() * 0.62
	_back.draw_texture_rect(_halo, Rect2(_page * 0.5 - Vector2(g, g), Vector2(g, g) * 2.0), false, Color(GLASS, 0.9))
	var form := _ramp(p, FORM) * (1.0 if _leave < 0.0 else clampf(1.0 - _leave / LEAVE, 0.0, 1.0))
	var hr := _r * 1.75
	_back.draw_texture_rect(_halo, Rect2(_c - Vector2(hr, hr), Vector2(hr, hr) * 2.0), false,
		Color(AMBER, 0.22 * (0.85 + 0.15 * sin(TAU * _t / 3.75)) * form))
	_back.draw_colored_polygon(_plate(_log, 36.0).slice(0, 6), Color(0, 0, 0, 0.35))


func _draw_front() -> void:
	var ci := _front
	# corner brackets
	var s := Rect2(Vector2.ZERO, _page).grow(-22.0)
	for x: float in [s.position.x, s.end.x]:
		for y: float in [s.position.y, s.end.y]:
			_line(ci, Vector2(x, y), Vector2(x + (70.0 if x < 100.0 else -70.0), y), AMBER)
			_line(ci, Vector2(x, y), Vector2(x, y + (70.0 if y < 100.0 else -70.0)), AMBER)
	# the heading
	_name.draw(ci, SAND, _letter)
	_sub.draw(ci, AMBER, _letter)
	var ry := _name_y + 90.0
	_line(ci, Vector2(_x0, ry), Vector2(_x1 - 9.0, ry), DIM, 2.0)
	_line(ci, Vector2(_x0, ry), Vector2(_x0 + 250.0, ry), AMBER, 4.0)
	_hex(ci, Vector2(_x1, ry), 9.0)
	# the ring round the world
	for k in 4:
		_arc(ci, _r + 26.0, 90.0 * k + 12.0, 90.0 * k + 78.0, DIM)
	var drift := fposmod(_t / PERIOD, 1.0) * 5.0
	for k in 72:
		var v := Vector2.from_angle(deg_to_rad(k * 5.0 + drift))
		var long := k % 6 == 0
		if absf(v.y) > 0.93 and not long:
			continue
		_line(ci, _c + v * (_r + 44.0), _c + v * (_r + (62.0 if long else 53.0)), AMBER if long else DIM, 3.0 if long else 2.0)
	for k in 4:
		_hex(ci, _c + Vector2.from_angle(PI * 0.5 * k) * (_r + 72.0), 10.0)
	_arc(ci, _r + 88.0, 160, 200, AMBER)
	_arc(ci, _r + 88.0, -20, 20, AMBER)
	_arc(ci, _r + 88.0, 247, 293, DIM)
	# the scan line
	var on := _scan_on()
	if on > 0.0 and p >= SWEEP.x and p <= SWEEP.y:
		var sx := _scan_x()
		_line(ci, Vector2(sx, 40.0), Vector2(sx, _page.y - 40.0), Color(CYAN, 0.12 * on), 16.0)
		_line(ci, Vector2(sx, 40.0), Vector2(sx, _page.y - 40.0), Color(CYAN, 0.85 * on), 3.0)
	# the system's worlds
	var rows := _rows()
	if worlds.size() > 1:
		var top := _row_at(0)
		var bot := _row_at(rows.size() - 1)
		_line(ci, top + Vector2(-GLOBE_R - 20.0, -_step * 0.5), bot + Vector2(-GLOBE_R - 20.0, _step * 0.5), DIM, 2.0)
		if worlds.size() > ROWS:
			_chevron(ci, top - Vector2(0, _step * 0.5 + 26.0), -1.0, AMBER)
			_chevron(ci, bot + Vector2(0, _step * 0.5 + 26.0), 1.0, AMBER)
	for k in rows.size():
		var gc := _row_at(k)
		var here := rows[k] == (planet if _next < 0 else _next)
		ci.draw_arc(gc, GLOBE_R + 7.0, 0, TAU, 40, AMBER if here else DIM, 3.0 if here else 2.0, true)
		if here:
			var b := GLOBE_R + 16.0
			for sx: float in [-1.0, 1.0]:
				ci.draw_polyline(PackedVector2Array([gc + Vector2(sx * (b - 14.0), -b), gc + Vector2(sx * b, -b),
					gc + Vector2(sx * b, b), gc + Vector2(sx * (b - 14.0), b)]), AMBER, 3.0, true)
	# the log
	ci.draw_polyline(_plate(_log, 36.0), DIM, 3.0, true)
	_line(ci, _log.position + Vector2(36, 0), _log.position + Vector2(300, 0), AMBER, 4.0)
	for k in 7:
		var hx := _log.end.x - 60.0 - k * 18.0
		_line(ci, Vector2(hx, _log.position.y + 14), Vector2(hx + 10, _log.position.y + 2), DIM)
	_kept.draw(ci, Color(AMBER, 0.8), func(_ch: Dictionary) -> Vector2: return Vector2(0, 1))
	_lore.draw(ci, SAND, _letter)
	# the way there and the keys
	var f := Fonts.archive_label()
	if _rule() != "":
		RuleMark.draw(ci, _rule(), Rect2(_x0, _name_y + 88.0, 84.0, 84.0))
		ci.draw_string(f, Vector2(_x0 + 102.0, _name_y + 143.0), String(Cards.RULES[_rule()].say), HORIZONTAL_ALIGNMENT_LEFT, -1, 38, AMBER)
	for e: Array in _way():
		if e[1] != "":
			ci.draw_string(f, (_icons[e[0]] as Icon).position + Vector2(88, 57), e[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 56, e[2])
	var set_ := _is_course()
	if not set_:
		ci.draw_colored_polygon(_plate(_go_r, 28.0).slice(0, 6), Color(AMBER, 0.14))
	ci.draw_polyline(_plate(_go_r, 28.0), DIM if set_ else AMBER, 4.0, true)
	ci.draw_polyline(_plate(_close_r, 22.0), AMBER, 3.0, true)
	var q := _close_r.grow(-30.0)
	_line(ci, q.position, q.end, AMBER, 6.0)
	_line(ci, Vector2(q.end.x, q.position.y), Vector2(q.position.x, q.end.y), AMBER, 6.0)


# ---------------------------------------------------------------- touches

## Where a part of the page is in this control's own units (for the checks too).
func spot(at: Vector2) -> Vector2:
	return at * _u


func _gui_input(e: InputEvent) -> void:
	if not (e is InputEventScreenTouch and e.pressed):
		return
	accept_event()
	var at: Vector2 = e.position / _u
	if _close_r.grow(30.0).has_point(at):
		close()
		return
	if _leave >= 0.0:
		return
	if _go_r.grow(14.0).has_point(at):
		if not _is_course():
			var map := main.hud.map
			close()
			map._set_course()
		return
	var rows := _rows()
	if absf(at.x - _list_x) < 84.0:
		for k in rows.size():
			if absf(at.y - _row_at(k).y) < _step * 0.5:
				go_to(rows[k])
				return
		if worlds.size() > ROWS:
			for d: int in [-1, 1]:
				var y := _row_at(0 if d < 0 else rows.size() - 1).y + d * (_step * 0.5 + 26.0)
				if absf(at.y - y) < 60.0:
					go_to(worlds[posmod(worlds.find(planet) + d, worlds.size())])
					return
	p = maxf(p, SWEEP.y) # anywhere else: all of it at once
