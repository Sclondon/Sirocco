class_name FlightOverlay
extends Node3D
## Trade routes and territory shown in the world while you fly (the user, 2026-12-23: "There should be a way to
## toggle on a trade route and territory overlay while you fly around"). One key steps through off, trade routes,
## territory, both (`cycle`; the console's overlay key, O on keys); the setting stays (saved in user://settings.cfg).
## Fades out in orbit, landing, by a highliner's tube, docked, on the chart and in encounters.
##   - Trade routes: the real lanes (Lanes.routes, as bent; patrol loops left out) lying flat just under the plane as
##     soft lines of light with dots running along them, brighter near you and fading out with distance; spice
##     routes in spice orange, highliner links violet. Your course stands out as a gold line to the next point of it.
##   - Territory: the chart's provinces (MapUI._prov, the same shapes and places) as curtains of light standing on
##     their borders, like an aurora (the coordinator, 2026-12-23, after lines lying flat read as slivers at the
##     horizon): the faction's colour, brightest at the foot, fading out 60-120 up, rippling, rays drifting along;
##     left out between provinces of one side, broken and slowly flickering round a contested system. Each province
##     stands its own curtain a little inside its edge, so on a shared frontier two stand back to back. Only within
##     `REACH` of the ship (two or three at once), your own side's faint; gone close to the camera, so flying
##     through is a brief shimmer. While inside a side's land the horizon is tinted toward its colour (`_tint`).
## Crossing into another side's ground gives a passing note (its emblem and name) whether the overlay is on or not:
## one at a time (a new one replaces the last), never again for the same frontier within `NOTE_AGAIN` seconds.
## Cost: routes and course as before (built once; a strip); the curtains one ImmediateMesh rebuilt each frame from
## the provinces near the ship (a few hundred quads), the tint one quad; all StandardMaterial3D, unshaded, added, no
## depth write, textures made in code: no new shader, no full-screen pass.
## Look and numbers Claude's picks.

enum { OFF, ROUTES, TERRITORY, BOTH }
const Y := -3.0 # just under the ships' plane
const ROUTE_W := 3.5 # half width of a route's line
const PERIOD := 70.0 # a dot every this far along a route
const DOT_SPEED := 45.0 # how fast the dots run (units a second)
const H_MIN := 60.0 # a curtain's height: rises and falls between these along it and over time
const H_MAX := 120.0
const SWAY := 9.0 # how far a curtain's top ripples to and fro
const INSIDE := 5.0 # each province's curtain stands this far inside its edge (two back to back on a frontier)
const REACH := 1500.0 # curtains are seen within this of the ship, fading from half of it
const OWN_K := 0.35 # your own side's curtains, this bright
const RAY := 70.0 # the rays' texture repeats every this far along a curtain
const NOTE_AGAIN := 20.0 # seconds before the same frontier gives a note again
const SAVE := "user://settings.cfg"

static var mode := -1 # (-1: not read from SAVE yet)

var main: Main
var _routes: MeshInstance3D
var _curtains: MeshInstance3D
var _tint: MeshInstance3D
var _course: MeshInstance3D
var _route_mat: StandardMaterial3D
var _curtain_mat: StandardMaterial3D
var _tint_mat: StandardMaterial3D
var _course_mat: StandardMaterial3D
var _vis := 0.0 # eased: 0 in orbit, landing, tubes, docked, chart, encounters
var _sig := -INF # the provinces' shape signature the curtains were laid from
var _walls: Array = [] # one per held province: {f, c, pts (outline, inset), keep, dash, u, r_max, kk}
var _check := 0.0
var _here := -2 # the faction whose ground the ship is in (-1 nobody's; -2 not known yet)
var _last_f := -1 # the last faction's ground the ship was in
var _noted := {} # "a|b" frontier -> time of its last note
var _note: Control
var _flash := 0.0 # a crossing's shimmer, 1 -> 0
var _tint_col := Color(0, 0, 0, 0)
var _clock := 0.0
var quads := 0 # curtain quads drawn last frame (for checks)


func _ready() -> void:
	if mode < 0:
		var cf := ConfigFile.new()
		mode = int(cf.get_value("overlay", "mode", OFF)) if cf.load(SAVE) == OK else OFF
	_route_mat = _material(_strip_texture(), true)
	_curtain_mat = _material(_ray_texture(), false)
	_curtain_mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA # thin, then gone, close to the camera
	_curtain_mat.distance_fade_min_distance = 12.0
	_curtain_mat.distance_fade_max_distance = 150.0
	_tint_mat = _material(_disc_texture(), false)
	_tint_mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA # none near the ship, toward the horizon
	_tint_mat.distance_fade_min_distance = 250.0
	_tint_mat.distance_fade_max_distance = 1800.0
	_tint_mat.vertex_color_use_as_albedo = false
	_course_mat = _material(null, false)
	_routes = MeshInstance3D.new()
	_curtains = MeshInstance3D.new()
	_curtains.mesh = ImmediateMesh.new()
	_curtains.material_override = _curtain_mat
	_tint = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(7000, 7000)
	q.orientation = PlaneMesh.FACE_Y
	_tint.mesh = q
	_tint.material_override = _tint_mat
	_course = MeshInstance3D.new()
	_course.mesh = ImmediateMesh.new()
	for mi: MeshInstance3D in [_routes, _curtains, _tint, _course]:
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


## The curtains' rays: soft upright streaks of uneven brightness and width along u (tiling), a little brighter in a
## band near the foot (v 1 is the foot). The fade up is in the vertex colours.
static func _ray_texture() -> ImageTexture:
	var w := 128
	var h := 32
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for x in w:
		var u := (x + 0.5) / w
		var ray := 0.5 + 0.22 * sin(u * TAU * 3.0) + 0.16 * sin(u * TAU * 7.0 + 1.3) + 0.12 * sin(u * TAU * 13.0 + 0.4)
		for y in h:
			var v := (y + 0.5) / h
			var foot := 0.75 + 0.25 * smoothstep(0.7, 1.0, v)
			img.set_pixel(x, y, Color(1, 1, 1, clampf(ray * foot, 0.0, 1.0)))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## The horizon tint's disc: clear in the middle, soft at the rim.
static func _disc_texture() -> ImageTexture:
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for x in n:
		for y in n:
			var d := Vector2(x + 0.5 - n * 0.5, y + 0.5 - n * 0.5).length() / (n * 0.5)
			img.set_pixel(x, y, Color(1, 1, 1, clampf(1.0 - smoothstep(0.75, 1.0, d), 0.0, 1.0)))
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
	_clock = fposmod(_clock + delta, 3600.0)
	var flying := main.state == Main.S.FLY and main._ride < 0 and main._land < 0 \
		and not (main.gates != null and main.gates.near_tube(main.ship.position))
	_vis = move_toward(_vis, 1.0 if flying else 0.0, delta * 2.5)
	_flash = move_toward(_flash, 0.0, delta / 1.2)
	var map: MapUI = main.hud.map if main.hud != null else null
	# the provinces: kept current while the chart is closed (it steps them itself while open)
	_check -= delta
	if map != null and _check <= 0.0:
		_check = 0.25
		if not map.visible:
			map._step_territory(0.25)
		map._build_provinces()
		if absf(map._shape_sig - _sig) > 0.0005:
			_lay_walls(map)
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
	var t_on := shows_territory() and _vis > 0.0
	_curtains.visible = t_on
	_tint.visible = t_on
	if t_on:
		_draw_curtains()
		_curtain_mat.albedo_color = Color(1, 1, 1, (0.85 + 0.6 * _flash) * _vis)
		_curtain_mat.uv1_offset.x = fposmod(_curtain_mat.uv1_offset.x + delta * (0.04 + 0.5 * _flash), 1.0)
		var want := Color(GoodsCard.SUITS[_here]["deep"], 0.09) if _here >= 0 else Color(_tint_col, 0.0)
		_tint_col = _tint_col.lerp(want, 1.0 - exp(-delta * 1.5))
		_tint_mat.albedo_color = Color(_tint_col, _tint_col.a * _vis)
		_tint.position = Vector3(main.ship.position.x, Y - 2.0, main.ship.position.z)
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


## The curtains' feet, from the chart's provinces in world places: each held province's outline a little inside its
## edge, which steps are drawn (not between provinces of one side), contested or not, distance along for the rays.
func _lay_walls(map: MapUI) -> void:
	_sig = map._shape_sig
	_walls.clear()
	var N: int = MapUI.PROV_N
	for s: int in map._prov:
		var p: Dictionary = map._prov[s]
		var f := int(p["f"])
		if f < 0:
			continue
		var c: Vector2 = p["c"]
		var pts := PackedVector2Array()
		var keep := PackedByteArray()
		var u := PackedFloat32Array()
		var r_max := 0.0
		for n in N + 1:
			var a := TAU * (n % N) / N
			var r := maxf(float(p["r"][n % N]) - INSIDE, 0.0)
			r_max = maxf(r_max, r)
			pts.append(c + Vector2(cos(a), sin(a)) * r)
			u.append(0.0 if n == 0 else u[n - 1] + pts[n].distance_to(pts[n - 1]) / RAY)
			if n < N:
				var by := int(p["own"][n])
				keep.append(0 if by >= 0 and map._prov.has(by) and int(map._prov[by]["f"]) == f else 1)
		_walls.append({"f": f, "c": c, "pts": pts, "keep": keep, "u": u, "r_max": r_max, "dash": bool(p["dash"]),
			"kk": float(map._terr[s]["k"]) if map._terr.has(s) else 1.0})


## The curtains near the ship, rebuilt each frame (they ripple): three rows a step (foot, a third up, top), the top
## swaying and rising and falling along the curtain and over time; brightest at the foot, nothing at the top.
func _draw_curtains() -> void:
	var im: ImmediateMesh = _curtains.mesh
	im.clear_surfaces()
	quads = 0
	var at := Vector2(main.ship.position.x, main.ship.position.z)
	var t := _clock
	var began := false
	for w: Dictionary in _walls:
		var c: Vector2 = w["c"]
		if at.distance_to(c) - float(w["r_max"]) > REACH:
			continue
		var f := int(w["f"])
		var col: Color = GoodsCard.SUITS[f]["metal"]
		col = col.lerp(Color.WHITE, 0.15)
		var k := float(w["kk"]) * (OWN_K if f == main.run.side else 1.0)
		var pts: PackedVector2Array = w["pts"]
		var keep: PackedByteArray = w["keep"]
		var us: PackedFloat32Array = w["u"]
		var dash := bool(w["dash"])
		for n in keep.size():
			if keep[n] == 0 or (dash and (n / 3) % 2 == 1):
				continue
			var a := pts[n]
			var b := pts[n + 1]
			var d := at.distance_to((a + b) * 0.5)
			if d > REACH:
				continue
			var fade := 1.0 - smoothstep(REACH * 0.5, REACH, d)
			var fl := 1.0
			if dash: # contested: each broken piece flickers slowly on its own clock
				fl = 0.45 + 0.55 * (0.5 + 0.5 * sin(t * 1.3 + float(n / 3) * 2.1))
			var g := k * fade * fl
			if g < 0.01:
				continue
			if not began:
				im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
				began = true
			var ends: Array = []
			for e: Array in [[a, us[n]], [b, us[n + 1]]]:
				var q: Vector2 = e[0]
				var out := (q - c).normalized()
				var h := lerpf(H_MIN, H_MAX, 0.5 + 0.5 * sin(q.x * 0.011 + t * 0.45) * cos(q.y * 0.009 - t * 0.31))
				var sway := out * SWAY * sin(q.x * 0.021 + q.y * 0.017 + t * 0.8)
				var foot := Vector3(q.x, Y, q.y)
				ends.append([foot, foot + Vector3(sway.x * 0.35, h * 0.3, sway.y * 0.35),
					foot + Vector3(sway.x, h, sway.y), float(e[1])])
			var rows := [[0, 1.0 * g, 1.0], [1, 0.55 * g, 0.7], [2, 0.0, 0.0]]
			for r in 2:
				var lo: Array = rows[r]
				var hi: Array = rows[r + 1]
				var c_lo := Color(col, lo[1])
				var c_hi := Color(col, hi[1])
				var a0: Vector3 = ends[0][lo[0]]
				var a1: Vector3 = ends[0][hi[0]]
				var b0: Vector3 = ends[1][lo[0]]
				var b1: Vector3 = ends[1][hi[0]]
				var ua: float = ends[0][3]
				var ub: float = ends[1][3]
				for v: Array in [[a0, c_lo, Vector2(ua, lo[2])], [b0, c_lo, Vector2(ub, lo[2])], [b1, c_hi, Vector2(ub, hi[2])],
						[a0, c_lo, Vector2(ua, lo[2])], [b1, c_hi, Vector2(ub, hi[2])], [a1, c_hi, Vector2(ua, hi[2])]]:
					im.surface_set_color(v[1])
					im.surface_set_uv(v[2])
					im.surface_add_vertex(v[0])
			quads += 2
	if began:
		im.surface_end()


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
## note with its emblem and name, the shimmer on the curtains, and the horizon's tint turns. One note at a time (a
## new one replaces the last); the same frontier (either way) gives none again within NOTE_AGAIN seconds.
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
	if f < 0:
		return
	var from := _last_f
	_last_f = f
	if first or from == f or main.hud == null or main.hud.toasts == null:
		return
	_flash = 1.0
	var key := "%d|%d" % [mini(from, f), maxi(from, f)]
	var now := Time.get_ticks_msec() / 1000.0
	if _noted.has(key) and now - float(_noted[key]) < NOTE_AGAIN:
		return
	_noted[key] = now
	if is_instance_valid(_note):
		_note.queue_free()
	var note := Control.new()
	_note = note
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
