class_name FlightOverlay
extends Node3D
## Trade routes and territory shown in the world while you fly (the user, 2026-12-23: "There should be a way to
## toggle on a trade route and territory overlay while you fly around"). One key steps through off, trade routes,
## territory, both (`cycle`; the console's overlay key, O on keys); the setting stays (saved in user://settings.cfg).
##
## Everything lies flat just under the flight plane, seen from the chase camera, and fades out in orbit, landing,
## by a highliner's tube, docked, on the chart and in encounters.
##   - Trade routes: the real lanes (Lanes.routes, as bent; patrol loops left out) as soft lines of light with dots
##     running along them, brighter near you and fading out with distance; spice routes in spice orange, highliner
##     links violet. Your course stands out as a gold line to the next point of it.
##   - Territory: the chart's provinces (MapUI._prov, the same shapes and places) as a thin double line of light in
##     the faction's metal, left out between provinces of one side and dashed round a contested system, with a faint
##     band of its colour just inside, none close to the ship.
## Crossing into another side's ground gives a passing note (its emblem and name) whether the overlay is on or not:
## where you are matters to the war at all times (Claude's pick).
## Cost: three meshes (routes, borders, course) on StandardMaterial3D, unshaded, added, no depth write, the dots by
## scrolling the routes' texture (no new shader, no full-screen pass); the strip texture is made in code (64x16).
## Systems far off are drawn shrunk (Main._scale_systems) but lanes and borders are true places, as the chart's are.
## Look and numbers Claude's picks.

enum { OFF, ROUTES, TERRITORY, BOTH }
const Y := -3.0 # just under the ships' plane
const ROUTE_W := 3.5 # half width of a route's line
const PERIOD := 70.0 # a dot every this far along a route
const DOT_SPEED := 45.0 # how fast the dots run (units a second)
const LINE_W := 4.5 # half width of a border's line
const INSET := 16.0 # the second, fainter border line, inside
const BAND := 160.0 # the faint colour band inside a border
const SAVE := "user://settings.cfg"

static var mode := -1 # (-1: not read from SAVE yet)

var main: Main
var _routes: MeshInstance3D
var _borders: MeshInstance3D
var _course: MeshInstance3D
var _route_mat: StandardMaterial3D
var _line_mat: StandardMaterial3D
var _band_mat: StandardMaterial3D
var _course_mat: StandardMaterial3D
var _vis := 0.0 # eased: 0 in orbit, landing, tubes, docked, chart, encounters
var _sig := -INF # the provinces' shape signature the borders were built from
var _check := 0.0
var _here := -2 # the faction whose ground the ship is in (-1 nobody's; -2 not known yet)


func _ready() -> void:
	if mode < 0:
		var cf := ConfigFile.new()
		mode = int(cf.get_value("overlay", "mode", OFF)) if cf.load(SAVE) == OK else OFF
	var strip := _strip_texture()
	_route_mat = _material(strip, true)
	_route_mat.uv1_scale = Vector3(1, 1, 1)
	_line_mat = _material(null, false)
	_band_mat = _material(null, false)
	_band_mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA # none close to the ship (the camera)
	_band_mat.distance_fade_min_distance = 60.0
	_band_mat.distance_fade_max_distance = 420.0
	_course_mat = _material(null, false)
	_routes = MeshInstance3D.new()
	_borders = MeshInstance3D.new()
	_course = MeshInstance3D.new()
	_course.mesh = ImmediateMesh.new()
	for mi: MeshInstance3D in [_routes, _borders, _course]:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		mi.extra_cull_margin = 16384.0 # (one mesh over the whole galaxy: never culled by its box)
		add_child(mi)
	_course.material_override = _course_mat


func _material(tex: Texture2D, fade_far: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	m.disable_receive_shadows = true
	if tex != null:
		m.albedo_texture = tex
		m.texture_repeat = true
	if fade_far: # brighter near you, gone with distance (min > max: fades out going away)
		m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
		m.distance_fade_min_distance = 2600.0
		m.distance_fade_max_distance = 500.0
	return m


## The routes' strip: across, a soft line; along, a faint core with one bright soft dot in each period.
static func _strip_texture() -> ImageTexture:
	var w := 64
	var h := 16
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for x in w:
		var u := (x + 0.5) / w
		var dot := exp(-pow((u - 0.5) / 0.07, 2.0))
		for y in h:
			var v := absf((y + 0.5) / h * 2.0 - 1.0)
			var across := pow(1.0 - v, 2.0)
			var core := pow(1.0 - v, 6.0)
			var a := clampf(0.28 * across + 0.9 * dot * across + 0.25 * core, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## The next mode (off, routes, territory, both), kept for next time.
func cycle() -> void:
	set_mode((mode + 1) % 4)


func set_mode(m: int) -> void:
	mode = clampi(m, OFF, BOTH)
	var cf := ConfigFile.new()
	cf.load(SAVE)
	cf.set_value("overlay", "mode", mode)
	cf.save(SAVE)
	if main != null and main.hud != null and main.hud.console != null:
		main.hud.console.queue_redraw()


func shows_routes() -> bool:
	return mode == ROUTES or mode == BOTH


func shows_territory() -> bool:
	return mode == TERRITORY or mode == BOTH


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and (e as InputEventKey).physical_keycode == KEY_O \
			and main != null and main.state == Main.S.FLY:
		cycle()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if main == null or main.run == null or main.ship == null:
		return
	var flying := main.state == Main.S.FLY and main._ride < 0 and main._land < 0 \
		and not (main.gates != null and main.gates.near_tube(main.ship.position))
	_vis = move_toward(_vis, 1.0 if flying else 0.0, delta * 2.5)
	var map: MapUI = main.hud.map if main.hud != null else null
	# the provinces: kept current while the chart is closed (it steps them itself while open)
	_check -= delta
	if map != null and _check <= 0.0:
		_check = 0.5
		if not map.visible:
			map._step_territory(0.5)
		map._build_provinces()
		if shows_territory() and absf(map._shape_sig - _sig) > 0.0005:
			_build_borders(map)
		_note_crossing(map)
	# routes
	var r_on := shows_routes() and _vis > 0.0 and main.lanes != null
	if r_on and _routes.mesh == null:
		_build_routes()
	_routes.visible = r_on
	if r_on:
		_route_mat.albedo_color = Color(1, 1, 1, 0.6 * _vis)
		_route_mat.uv1_offset.x = fposmod(_route_mat.uv1_offset.x - delta * DOT_SPEED / PERIOD, 1.0)
	# territory
	var t_on := shows_territory() and _vis > 0.0 and _borders.mesh != null
	_borders.visible = t_on
	if t_on:
		_line_mat.albedo_color = Color(1, 1, 1, 0.95 * _vis)
		_band_mat.albedo_color = Color(1, 1, 1, 0.16 * _vis)
	_draw_course(r_on)


func _build_routes() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r: Dictionary in main.lanes.routes:
		var kind := String(r["kind"])
		if kind == "loop":
			continue
		var c := Color(1.0, 0.86, 0.6)
		match kind:
			"spice":
				c = Data.good_color(Data.SPICE).lightened(0.15)
			"gate":
				c = Color(0.75, 0.55, 1.0)
			"local":
				c = Color(0.85, 0.8, 0.7, 0.7)
		var pts: Array = r["pts"]
		var cum: PackedFloat32Array = r["cum"]
		for k in range(pts.size() - 1):
			var a: Vector3 = pts[k]
			var b: Vector3 = pts[k + 1]
			var d := b - a
			d.y = 0.0
			if d.length() < 0.01:
				continue
			var n := Vector3(-d.z, 0.0, d.x).normalized() * ROUTE_W
			var ua := cum[k] / PERIOD
			var ub := cum[k + 1] / PERIOD
			var y := Vector3(0, Y, 0)
			_quad(st, Vector3(a.x, 0, a.z) + y - n, Vector3(a.x, 0, a.z) + y + n, Vector3(b.x, 0, b.z) + y + n,
				Vector3(b.x, 0, b.z) + y - n, c, c, Vector2(ua, 0), Vector2(ua, 1), Vector2(ub, 1), Vector2(ub, 0))
	_routes.mesh = st.commit()
	_routes.material_override = _route_mat


## Two triangles a b c, a c d, each colour and uv per corner (a, b at one end; c, d at the other).
static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, ca: Color, cc: Color,
		ua := Vector2.ZERO, ub := Vector2.ZERO, uc := Vector2.ZERO, ud := Vector2.ZERO) -> void:
	for v: Array in [[a, ca, ua], [b, ca, ub], [c, cc, uc], [a, ca, ua], [c, cc, uc], [d, cc, ud]]:
		st.set_color(v[1])
		st.set_uv(v[2])
		st.add_vertex(v[0])


## The provinces' borders as the chart draws them, in world places: a double line in the faction's metal (skipped
## between provinces of one side, dashed round a contested system) and a faint band of its colour inside.
func _build_borders(map: MapUI) -> void:
	_sig = map._shape_sig
	var lines := SurfaceTool.new()
	lines.begin(Mesh.PRIMITIVE_TRIANGLES)
	var band := SurfaceTool.new()
	band.begin(Mesh.PRIMITIVE_TRIANGLES)
	var any := false
	var N: int = MapUI.PROV_N
	for s: int in map._prov:
		var p: Dictionary = map._prov[s]
		var f := int(p["f"])
		if f < 0:
			continue
		var c2: Vector2 = p["c"]
		var c := Vector3(c2.x, Y, c2.y)
		var metal: Color = GoodsCard.SUITS[f]["metal"]
		var deep: Color = (GoodsCard.SUITS[f]["deep"] as Color).lerp(metal, 0.35)
		var kk := float(map._terr[s]["k"]) if map._terr.has(s) else 1.0
		for n in N:
			var m := (n + 1) % N
			var by := int(p["own"][n])
			if by >= 0 and map._prov.has(by) and int(map._prov[by]["f"]) == f:
				continue
			var dash := bool(p["dash"]) and (n / 2) % 2 == 1
			var da := Vector3(cos(TAU * n / N), 0.0, sin(TAU * n / N))
			var db := Vector3(cos(TAU * m / N), 0.0, sin(TAU * m / N))
			var ra := float(p["r"][n])
			var rb := float(p["r"][m])
			if not dash:
				for ring in 2: # the line, and a fainter one just inside it
					var o := 0.0 if ring == 0 else INSET
					var w := LINE_W if ring == 0 else LINE_W * 0.6
					var col := Color(metal, (1.0 if ring == 0 else 0.4) * kk)
					_quad(lines, c + da * (ra - o - w), c + da * (ra - o + w), c + db * (rb - o + w), c + db * (rb - o - w), col, col)
			var cin := Color(deep, 0.0)
			var cout := Color(deep, 0.9 * kk)
			_quad(band, c + da * ra, c + da * maxf(ra - BAND, 0.0), c + db * maxf(rb - BAND, 0.0), c + db * rb, cout, cin)
			any = true
	if not any:
		_borders.mesh = null
		return
	var mesh := lines.commit()
	mesh = band.commit(mesh)
	mesh.surface_set_material(0, _line_mat)
	mesh.surface_set_material(1, _band_mat)
	_borders.mesh = mesh


## Your course: a gold line from the ship to the next point of it (a tube's mouth, else the goal).
func _draw_course(on: bool) -> void:
	var im: ImmediateMesh = _course.mesh
	im.clear_surfaces()
	_course.visible = on and main.has_course()
	if not _course.visible:
		return
	var a := main.ship.position
	var b := main.course_point()
	var d := b - a
	d.y = 0.0
	if d.length() < 30.0:
		_course.visible = false
		return
	var n := Vector3(-d.z, 0.0, d.x).normalized() * 3.5
	var y := Vector3(0, Y + 0.5, 0)
	a = Vector3(a.x, 0, a.z) + y + d.normalized() * 20.0
	b = Vector3(b.x, 0, b.z) + y
	_course_mat.albedo_color = Color(1, 1, 1, 0.9 * _vis)
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var gold := Color(1.0, 0.8, 0.3)
	for v: Array in [[a - n, Color(gold, 0.0)], [a + n, Color(gold, 0.0)], [a.lerp(b, 0.05) - n, gold],
			[a.lerp(b, 0.05) + n, gold], [b - n, gold], [b + n, gold]]:
		im.surface_set_color(v[1])
		im.surface_add_vertex(v[0])
	im.surface_end()


## Which side's ground the ship is in (a province's outline, as drawn); on crossing into a side's ground, a passing
## note with its emblem and name.
func _note_crossing(map: MapUI) -> void:
	if main.state != Main.S.FLY:
		return
	var at := Vector2(main.ship.position.x, main.ship.position.z)
	var f := -1
	var N: int = MapUI.PROV_N
	for s: int in map._prov:
		var p: Dictionary = map._prov[s]
		var c: Vector2 = p["c"]
		var d := at - c
		var n := int(round(fposmod(d.angle(), TAU) / TAU * N)) % N
		if d.length() < float(p["r"][n]):
			f = int(p["f"])
			break
	if f == _here:
		return
	var first := _here == -2
	_here = f
	if first or f < 0 or main.hud == null or main.hud.toasts == null:
		return
	var note := Control.new()
	note.custom_minimum_size = Vector2(320, 72)
	note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var nm := String(GoodsCard.SUITS[f]["name"])
	note.draw.connect(func() -> void:
		var font := Skins.font()
		var tw := font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x
		var x0 := (note.size.x - (64.0 + 14.0 + tw)) * 0.5
		var cy := note.size.y * 0.5
		note.draw_rect(Rect2(x0 - 14.0, 4.0, 64.0 + 14.0 + tw + 28.0, note.size.y - 8.0), Color(GoodsCard.SUITS[f]["deep"], 0.7))
		var tex := GoodsCard.atlas()
		if tex != null:
			note.draw_texture_rect_region(tex, Rect2(Vector2(x0, cy - 30.0), Vector2(60, 60)), Rect2(GoodsCard.emblem_small_rect(f)))
		note.draw_string_outline(font, Vector2(x0 + 78.0, cy + 14.0), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, 6, Color(0, 0, 0, 0.8))
		note.draw_string(font, Vector2(x0 + 78.0, cy + 14.0), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, GoodsCard.SUITS[f]["metal"]))
	main.hud.toasts.add_child(note)
	var tw := note.create_tween()
	tw.tween_interval(2.4)
	tw.tween_property(note, "modulate:a", 0.0, 0.6)
	tw.tween_callback(note.queue_free)


## The overlay key's symbol, for the console: two routes crossing over a border line; lit parts by mode (routes
## and the border).
static func draw_symbol(ci: CanvasItem, c: Vector2, s: float, m: int, on_col: Color, off_col: Color) -> void:
	var rc := on_col if (m == ROUTES or m == BOTH) else off_col
	var tc := on_col if (m == TERRITORY or m == BOTH) else off_col
	var w := maxf(2.0, s * 0.11)
	# the border: a dashed line across the bottom
	for k in 4:
		var x := -0.9 + k * 0.5
		ci.draw_line(c + Vector2(x, 0.55) * s, c + Vector2(x + 0.3, 0.55) * s, tc, w, true)
	# two routes crossing, each a gentle curve with a dot on it
	var a := PackedVector2Array()
	var b := PackedVector2Array()
	for k in 9:
		var t := k / 8.0
		a.append(c + Vector2(lerpf(-0.85, 0.85, t), lerpf(0.25, -0.75, t) - 0.25 * sin(t * PI)) * s)
		b.append(c + Vector2(lerpf(-0.85, 0.85, t), lerpf(-0.75, 0.25, t) - 0.25 * sin(t * PI)) * s)
	ci.draw_polyline(a, rc, w, true)
	ci.draw_polyline(b, rc, w, true)
	ci.draw_circle(a[2], w * 1.3, rc, true, -1.0, true)
	ci.draw_circle(b[6], w * 1.3, rc, true, -1.0, true)
