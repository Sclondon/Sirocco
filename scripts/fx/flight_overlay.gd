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
## Cost: routes and course as before (built once; a strip); the curtains one ArrayMesh rebuilt each frame from
## the provinces near the ship (a few hundred quads), the tint one quad; all StandardMaterial3D, unshaded, added, no
## depth write, textures made in code: no new shader, no full-screen pass.
## Look and numbers Claude's picks.

enum { OFF, ROUTES, TERRITORY, BOTH }
const Y := -3.0 # just under the ships' plane
const ROUTE_W := 3.5 # half width of a route's line
const PERIOD := 70.0 # a dot every this far along a route
const DOT_SPEED := 45.0 # how fast the dots run (units a second)
const H_MIN := 45.0 # a curtain's height: rises and falls between these along it and over time
const H_MAX := 140.0
const SUB := 2 # the outline is subdivided this many times a step along a curve (no corners)
const DASH := 4 # a contested curtain is broken into pieces this many outline steps long
const END_FADE := 160.0 # every end of a curtain fades out along it over this
const ROOT := 22.0 # a curtain's foot runs softly down this far into the haze
const SKIRT := 30.0 # the glow on the plane either side of a curtain's foot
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
	_curtain_mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER # close to the camera it dissolves
	_curtain_mat.distance_fade_min_distance = 15.0
	_curtain_mat.distance_fade_max_distance = 230.0
	_tint_mat = _material(_disc_texture(), false)
	_tint_mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA # none near the ship, toward the horizon
	_tint_mat.distance_fade_min_distance = 250.0
	_tint_mat.distance_fade_max_distance = 1800.0
	_tint_mat.vertex_color_use_as_albedo = false
	_course_mat = _material(null, false)
	_routes = MeshInstance3D.new()
	_curtains = MeshInstance3D.new()
	_curtains.mesh = ArrayMesh.new()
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
	_run_notes(delta)
	var map: MapUI = main.hud.map if main.hud != null else null
	# the provinces: kept current while the chart is closed (it steps them itself while open)
	_check -= delta
	if map != null and _check <= 0.0:
		_check = 0.25
		if not map.visible:
			map._step_territory(0.25)
		map._build_provinces()
		if shows_territory() and absf(map._shape_sig - _sig) > 0.0005: # (laid only for curtains that show)
			_lay_walls(map)
		_note_crossing(map)
		_take_war()
		_keep_hunt()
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
		var want := Color(_deep(_here), 0.09) if _here >= 0 else Color(_tint_col, 0.0)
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
## edge, its radii smoothed and the outline subdivided along a Catmull-Rom curve (`SUB` a step, so no corners show);
## which steps are drawn (not between provinces of one side, gaps where contested), how far each point is from the
## nearest end of its run (`edge`, so every end fades out along the curtain), the contested pieces, distance along
## for the rays.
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
		var dash := bool(p["dash"])
		var r := PackedFloat32Array()
		for n in N:
			r.append(maxf(float(p["r"][n]) - INSIDE, 0.0))
		for pass_i in 2: # soften the outline's little waves
			var sm := PackedFloat32Array()
			for n in N:
				sm.append((r[(n + N - 1) % N] + 2.0 * r[n] + r[(n + 1) % N]) * 0.25)
			r = sm
		var corner := PackedVector2Array()
		for n in N:
			corner.append(c + Vector2.from_angle(TAU * n / N) * r[n])
		var keep_n := PackedByteArray()
		for n in N:
			var by := int(p["own"][n])
			var same := by >= 0 and map._prov.has(by) and int(map._prov[by]["f"]) == f
			keep_n.append(0 if same or (dash and (n / DASH) % 2 == 1) else 1)
		var M := N * SUB
		var pts := PackedVector2Array()
		var keep := PackedByteArray()
		var piece := PackedInt32Array()
		for i in M + 1:
			var n := (i / SUB) % N
			var t := float(i % SUB) / SUB
			pts.append(_catmull(corner[(n + N - 1) % N], corner[n], corner[(n + 1) % N], corner[(n + 2) % N], t))
			if i < M:
				keep.append(keep_n[n])
				piece.append(n / DASH)
		var u := PackedFloat32Array()
		var r_max := 0.0
		for i in M + 1:
			u.append(0.0 if i == 0 else u[i - 1] + pts[i].distance_to(pts[i - 1]) / RAY)
			r_max = maxf(r_max, pts[i].distance_to(c))
		# each point's distance along the outline to the nearest end of its run (two passes round, each way)
		var edge := PackedFloat32Array()
		edge.resize(M)
		edge.fill(INF)
		for i in M:
			if keep[i] == 0 or keep[(i + M - 1) % M] == 0:
				edge[i] = 0.0
		for dir: int in [1, -1]:
			for k in 2 * M:
				var i := posmod(k * dir, M)
				var j := posmod(i - dir, M)
				var step := pts[i].distance_to(pts[j]) if dir > 0 else pts[i].distance_to(pts[i + 1])
				edge[i] = minf(edge[i], edge[j] + step)
		edge.append(edge[0])
		_walls.append({"f": f, "c": c, "pts": pts, "keep": keep, "u": u, "r_max": r_max, "dash": dash,
			"edge": edge, "piece": piece, "kk": float(map._terr[s]["k"]) if map._terr.has(s) else 1.0})


static func _catmull(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, t: float) -> Vector2:
	var t2 := t * t
	var t3 := t2 * t
	return 0.5 * ((2.0 * p1) + (p2 - p0) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (3.0 * p1 - p0 - 3.0 * p2 + p3) * t3)


## The curtains near the ship, rebuilt each frame (they ripple) as one indexed ArrayMesh from packed arrays (cheap
## in script: each outline point is worked out once). Each point gives six vertices: a soft root sunk into the haze,
## the foot, a third up, the top (swaying, rising and falling along the curtain and over time), and a glow on the
## plane either side of the foot; brightest at the foot, nothing at the top. Every end fades out along the curtain
## over `END_FADE` (`edge`), contested pieces each flicker slowly, and the camera's near fade (dithered in the
## material) dissolves panes close by instead of cutting them.
func _draw_curtains() -> void:
	var mesh: ArrayMesh = _curtains.mesh
	mesh.clear_surfaces()
	quads = 0
	var at := Vector2(main.ship.position.x, main.ship.position.z)
	var t := _clock
	var reach2 := REACH * REACH
	var vx := PackedVector3Array()
	var cl := PackedColorArray()
	var uv := PackedVector2Array()
	var ix := PackedInt32Array()
	for w: Dictionary in _walls:
		var c: Vector2 = w["c"]
		if at.distance_to(c) - float(w["r_max"]) > REACH:
			continue
		var f := int(w["f"])
		var col: Color = _metal(f).lerp(Color.WHITE, 0.15)
		var k := float(w["kk"]) * (OWN_K if f == main.run.side else 1.0)
		var pts: PackedVector2Array = w["pts"]
		var keep: PackedByteArray = w["keep"]
		var us: PackedFloat32Array = w["u"]
		var edge: PackedFloat32Array = w["edge"]
		var piece: PackedInt32Array = w["piece"]
		var dash := bool(w["dash"])
		var end_fade := END_FADE * (0.55 if dash else 1.0)
		var vb := PackedInt32Array()
		vb.resize(pts.size())
		vb.fill(-1)
		for i in keep.size():
			if keep[i] == 0:
				continue
			var fl := 1.0
			if dash: # contested: each broken piece flickers slowly on its own clock
				fl = 0.45 + 0.55 * (0.5 + 0.5 * sin(t * 1.3 + float(piece[i]) * 2.1))
			var ok := true
			for j in [i, i + 1]:
				if vb[j] >= 0:
					continue
				var q := pts[j]
				var d2 := at.distance_squared_to(q)
				if d2 > reach2:
					ok = false
					break
				var g := k * fl * (1.0 - smoothstep(REACH * 0.5, REACH, sqrt(d2))) * smoothstep(0.0, end_fade, edge[j])
				var out := (q - c).normalized()
				var wave := 0.5 + 0.3 * sin(q.x * 0.011 + t * 0.45) * cos(q.y * 0.009 - t * 0.31) \
					+ 0.2 * sin(q.x * 0.027 - q.y * 0.023 + t * 0.7)
				var h := lerpf(H_MIN, H_MAX, clampf(wave, 0.0, 1.0))
				var sw := SWAY * sin(q.x * 0.021 + q.y * 0.017 + t * 0.8)
				var u := us[j]
				vb[j] = vx.size()
				vx.append(Vector3(q.x, Y - ROOT, q.y)) # +0 root
				vx.append(Vector3(q.x, Y, q.y)) # +1 foot
				vx.append(Vector3(q.x + out.x * sw * 0.35, Y + h * 0.3, q.y + out.y * sw * 0.35)) # +2
				vx.append(Vector3(q.x + out.x * sw, Y + h, q.y + out.y * sw)) # +3 top
				vx.append(Vector3(q.x + out.x * SKIRT, Y, q.y + out.y * SKIRT)) # +4 glow outside
				vx.append(Vector3(q.x - out.x * SKIRT, Y, q.y - out.y * SKIRT)) # +5 glow inside
				cl.append(Color(col, 0.0))
				cl.append(Color(col, g))
				cl.append(Color(col, 0.55 * g))
				cl.append(Color(col, 0.0))
				cl.append(Color(col, 0.0))
				cl.append(Color(col, 0.0))
				uv.append(Vector2(u, 1.0))
				uv.append(Vector2(u, 1.0))
				uv.append(Vector2(u, 0.7))
				uv.append(Vector2(u, 0.0))
				uv.append(Vector2(u, 1.0))
				uv.append(Vector2(u, 1.0))
			if not ok:
				continue
			var a := vb[i]
			var b := vb[i + 1]
			for r in [[0, 1], [1, 2], [2, 3], [1, 4], [1, 5]]: # three bands up, the glow either side
				var lo: int = r[0]
				var hi: int = r[1]
				ix.append_array([a + lo, b + lo, b + hi, a + lo, b + hi, a + hi])
			quads += 5
	if ix.is_empty():
		return
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vx
	arr[Mesh.ARRAY_COLOR] = cl
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = ix
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mesh.surface_set_material(0, _curtain_mat)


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


## Which side's ground the ship is in (a province's outline, as drawn); on crossing into a side's ground, the
## shimmer on the curtains, the horizon's tint turns, and a passing note (its emblem and name) in the note row. The
## same frontier (either way) gives no note again within NOTE_AGAIN seconds.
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
	if first or from == f:
		return
	_flash = 1.0
	var key := "%d|%d" % [mini(from, f), maxi(from, f)]
	var now := _now()
	if _noted.has(key) and now - float(_noted[key]) < NOTE_AGAIN:
		return
	_noted[key] = now
	_push({"kind": "cross", "f": f})


# ---------------------------------------------------------------- the note row
# Every passing note in flight goes through here (Hud.toast forwards to push_toast; the reputation panel's standing
# changes to push_standing; crossings and the war's news from this file), into the HUD's toast column, AT MOST TWO
# lines at once (the coordinator, 2026-12-23, after four stood at once in a robbery):
#   the call line (top): warnings ("warn" icon: patrol, shield down, hunters, the thieves' port) shown at once and
#     alone (the note line hides under a warning), and speech (a line of words from a ship near you) for a moment;
#   the note line: one at a time, each NOTE_SHOW s, faded, then NOTE_GAP: crossings, the war's news, standing as
#     symbols, gold and goods. Gold and goods of one kind waiting are summed into one; standing changes wait while
#     a fight is on and are joined per side (the first step before, the last after) and shown when it ends; a
#     standing given in words (RunState's "<Side>: <step>" news) is dropped, the symbols say it.
# A new crossing replaces a crossing; news waits and is dropped after NEWS_STALE. War news is symbols (winner,
# arrow, system, loser dimmed) from `run.war_events` (afd3's), only what matters here: taken or broke where your
# side wins or loses or near you, held only when your side holds or attacks, a campaign's start never. Claude's picks.
const NOTE_SHOW := 2.6
const NOTE_FADE := 0.5
const NOTE_GAP := 0.6
const NEWS_STALE := 14.0
const NEWS_NEAR := 3000.0 # news of a system within this of the ship is shown whoever's it is
const NOTE_H := 72.0
const CALL_SHOW := 2.4 # a warning or a spoken line on the call line
const SAY_STALE := 3.0 # a spoken line not shown by then is dropped (it was about that moment)
const FIGHT_QUIET := 4.0 # a fight is over this long after the last shot, hit or victim

var _queue: Array = [] # the note line's waiting notes: {kind, ..., t}
var _note_t := 0.0 # time left of the note on show (its fade the last NOTE_FADE), then the gap below 0
var _calls: Array = [] # the call line's waiting lines
var _call: Control
var _call_t := 0.0
var _fight_seen := -100.0
var projector: NoticeProjector # (made on first use, in the HUD's flight layer)
var hunting := false # the course is on the band with your stolen hand (the chart's tap): kept on it as it flies
var _hunt_at := Vector3.INF


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func _push(item: Dictionary) -> void:
	item["t"] = _now()
	match String(item["kind"]):
		"cross":
			_queue = _queue.filter(func(q: Dictionary) -> bool: return String(q["kind"]) != "cross")
			if is_instance_valid(_note) and String(_note.get_meta("kind", "")) == "cross":
				_note.queue_free() # (the later crossing replaces the earlier at once)
				_note = null
				_note_t = 0.0
			_queue.push_front(item)
		"standing": # joined with one waiting for the same side
			for q: Dictionary in _queue:
				if String(q["kind"]) == "standing" and int(q["f"]) == int(item["f"]):
					q["now"] = item["now"]
					q["t"] = item["t"]
					return
			_queue.append(item)
		"toast": # "+40" and "+25" of one icon waiting become "+65"
			var n := _signed(String(item["text"]))
			if n != 0:
				for q: Dictionary in _queue:
					if String(q["kind"]) == "toast" and String(q["icon"]) == String(item["icon"]) and _signed(String(q["text"])) != 0 \
							and String(q["text"]).trim_prefix("+").trim_prefix("-").lstrip("0123456789") == String(item["text"]).trim_prefix("+").trim_prefix("-").lstrip("0123456789"):
						var sum := _signed(String(q["text"])) + n
						var rest := String(item["text"]).trim_prefix("+").trim_prefix("-").lstrip("0123456789")
						q["text"] = ("+%d" % sum if sum > 0 else "%d" % sum) + rest
						q["t"] = item["t"]
						return
			_queue.append(item)
		_:
			_queue.append(item)


## The leading signed whole number of a note ("+40", "-1", "+3 Salt"), 0 if none.
static func _signed(t: String) -> int:
	if t.length() < 2 or not (t[0] == "+" or t[0] == "-") or not t[1].is_valid_int():
		return 0
	var digits := t.substr(1).rstrip(t.substr(1).lstrip("0123456789"))
	var v := int(t.substr(1, digits.length()))
	return v if t[0] == "+" else -v


## Hud.toast lands here: a warning to the call line at once, a spoken line to the call line, the rest to the note line.
## Since the notice projector (2026-12-23, the user: "The only thing up top should be a little projector model, and
## it projects little hologram popup notifications, for any of the world notifications"; the coordinator's rulings):
## everything goes to it except a trader's spoken plea ("ship" icon with words), which stays on the call line.
## Warnings urgent (Shield down cuts in, short); money and goods summed (`push_sum`); a money loss shows no card (the
## money panel flashes it: tolls paid, restock); a bare icon gets its word.
func push_toast(icon: String, text: String, c: Color) -> void:
	if icon == "map" and _standing_words(text):
		return
	var pj := _pj()
	if pj != null:
		var n := _signed(text)
		if n != 0 and icon in ["coin", "good", "check", "ship"]:
			if icon == "coin" and n < 0:
				return # (the money panel shows it)
			var rest := text.substr(1).lstrip("0123456789")
			if rest == "" and icon == "ship":
				rest = " fighter" # (main's fighter_lost: "-1")
			elif rest == "" and icon == "check":
				rest = " card" # (piracy's scoop: "+1")
			pj.push_sum(icon, n, rest, c)
			return
		if icon == "ship" and text != "": # (a spoken line: on the projector too, since the toast column went with the top strip)
			pj.push_line(icon, text, c, {"rank": 2, "stale": SAY_STALE})
			return
		var words := text
		if words == "":
			words = {"pirate": "Pirates", "check": "Clear"}.get(icon, "")
		if icon == "warn":
			for p in Data.PLANETS.size():
				if Data.planet_name(p) == text:
					words = "Thieves fly to %s" % text # (piracy's stolen hand: only the port's name was given)
					break
			if text == "Shield down":
				pj.push_line(icon, words, c, {"urgent": true, "cut": true, "hold": 1.2, "stale": 2.0})
			else:
				pj.push_line(icon, words, c, {"urgent": true, "stale": 8.0})
			return
		pj.push_line(icon, words, c, {"rank": 3 if icon == "pirate" else 2, "stale": NEWS_STALE})
		return
	if icon == "warn":
		_calls = _calls.filter(func(q: Dictionary) -> bool: return String(q["kind"]) == "warn")
		_calls.push_front({"kind": "warn", "icon": icon, "text": text, "c": c, "t": _now()})
		if is_instance_valid(_call) and String(_call.get_meta("kind", "")) != "warn":
			_call.queue_free() # (a warning comes at once: a spoken line on show gives way)
			_call = null
			_call_t = 0.0
		return
	if text.length() > 14 and text.contains(" "):
		_calls.append({"kind": "say", "icon": icon, "text": text, "c": c, "t": _now()})
		return
	_push({"kind": "toast", "icon": icon, "text": text, "c": c})


## A standing change (the reputation panel's): shown as its symbols, joined with others of that side.
func push_standing(f: int, old: int, now: int) -> void:
	_push({"kind": "standing", "f": f, "old": old, "now": now})


func _standing_words(t: String) -> bool:
	var i := t.find(": ")
	if i < 0:
		return false
	var side := t.substr(0, i)
	var step := t.substr(i + 2)
	if not (step in RunState.REP_STEPS):
		return false
	for f in Data.FACTIONS.size():
		if String(Data.FACTIONS[f].name) == side:
			return true
	return false


## A fight is on: you fired on someone, a shield took a hit, or the hand is leaving; over FIGHT_QUIET after.
func _fighting() -> bool:
	var pir = main.lanes.piracy if main.lanes != null else null
	var on := false
	if pir != null:
		on = not pir.ships().is_empty() or not (pir.get("_down") as Dictionary).is_empty() \
			or float(pir.get("_now")) - float(pir.get("_shield_hit")) < 1.0
	if not main.pirates.is_empty():
		on = true
	if on:
		_fight_seen = _now()
	return _now() - _fight_seen < FIGHT_QUIET


## While hunting, move the free course onto where the band is now; stop when it is caught, gone or the course changed.
func _keep_hunt() -> void:
	if not hunting:
		return
	var pir = main.lanes.piracy if main.lanes != null else null
	if pir == null or (pir.stolen as Dictionary).is_empty() or main.course >= 0 or main.course_goal == Vector3.INF \
			or (_hunt_at != Vector3.INF and main.course_goal.distance_to(_hunt_at) > 1.0): # (another course was set)
		hunting = false
		_hunt_at = Vector3.INF
		return
	var sh = pir.stolen.ship
	var at: Vector3 = (sh as Node3D).position if sh != null and is_instance_valid(sh) else pir.stolen_at()
	if at == Vector3.INF:
		return
	main.course_goal = at
	_hunt_at = at


## The war's events since last time, kept if they matter to the player.
func _take_war() -> void:
	var ev = main.run.get("war_events")
	if not (ev is Array) or (ev as Array).is_empty():
		return
	var side := int(main.run.side)
	for e: Dictionary in ev:
		var kind := String(e.get("kind", ""))
		var s := int(e.get("s", -1))
		var to := int(e.get("to", -1))
		var from := int(e.get("from", -1))
		if s < 0:
			continue
		var mine := to == side or from == side
		var near := Data.system_pos(s).distance_to(main.ship.position) < NEWS_NEAR
		if (kind == "taken" or kind == "broke") and (mine or near):
			_push({"kind": kind, "s": s, "to": to, "from": from})
		elif kind == "held" and mine:
			_push({"kind": kind, "s": s, "to": to, "from": from})
	(ev as Array).clear()


func _run_notes(delta: float) -> void:
	if main.hud == null or main.hud.toasts == null:
		return
	var fight := _fighting()
	var now := _now()
	# the call line
	if is_instance_valid(_call):
		_call_t -= delta
		_call.modulate.a = clampf(_call_t / NOTE_FADE, 0.0, 1.0)
		if _call_t <= 0.0:
			_call.queue_free()
			_call = null
	if not is_instance_valid(_call):
		while not _calls.is_empty():
			var c: Dictionary = _calls.pop_front()
			if String(c["kind"]) == "say" and now - float(c["t"]) > SAY_STALE:
				continue
			_call = _line(c)
			main.hud.toasts.add_child(_call)
			main.hud.toasts.move_child(_call, 0)
			_call_t = CALL_SHOW + NOTE_FADE
			break
	var warned := is_instance_valid(_call) and String(_call.get_meta("kind", "")) == "warn"
	# the projector: the next note goes when nothing waits there (so these rules still pick and drop)
	var pj := _pj()
	if pj != null:
		if pj.waiting() > 0:
			return
		for i in _queue.size():
			var q: Dictionary = _queue[i]
			var kind := String(q["kind"])
			if kind == "standing" and fight:
				continue
			_queue.remove_at(i)
			var stale := 4.0 if kind == "cross" else (NEWS_STALE if kind in ["taken", "broke", "held"] else 30.0)
			if kind != "standing" and now - float(q["t"]) > stale:
				return
			if kind == "standing" and int(q["old"]) == int(q["now"]):
				return
			_show(q)
			return
		return
	# the note line (hidden, its clock held, under a warning)
	if is_instance_valid(_note):
		_note.visible = not warned
		if warned:
			return
		_note_t -= delta
		_note.modulate.a = clampf(_note_t / NOTE_FADE, 0.0, 1.0)
		if _note_t <= 0.0:
			_note.queue_free()
			_note = null
			_note_t = -NOTE_GAP
		return
	if warned:
		return
	if _note_t < 0.0:
		_note_t += delta
		return
	for i in _queue.size():
		var q: Dictionary = _queue[i]
		var kind := String(q["kind"])
		if kind == "standing" and fight:
			continue # (waits for the fight's end)
		_queue.remove_at(i)
		var stale := 4.0 if kind == "cross" else (NEWS_STALE if kind in ["taken", "broke", "held"] else 30.0)
		if kind != "standing" and now - float(q["t"]) > stale:
			return # (dropped; the next comes next frame)
		if kind == "standing" and int(q["old"]) == int(q["now"]):
			return # (a fight's ups and downs came to nothing)
		_show(q)
		return


## A call line: its icon and words, never wider than the screen (words wrap to a second row at most).
func _line(c: Dictionary) -> Control:
	var room := _room()
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.set_meta("kind", String(c["kind"]))
	row.add_child(Icon.make(String(c["icon"]), 48, c["c"]))
	var t := String(c["text"])
	if t != "":
		var l := Label.new()
		l.text = t
		var said := String(c["kind"]) == "say" # (a spoken line in the text face; a notice in the display face)
		if said:
			l.add_theme_font_size_override("font_size", 34)
		else:
			Fonts.use_display(l, 34)
		l.add_theme_color_override("font_color", Color(0.95, 0.9, 0.8) if String(c["kind"]) == "say" else c["c"])
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
		l.add_theme_constant_override("outline_size", 8)
		var w := (Skins.font() if said else Fonts.display()).get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 34 if said else Fonts.dsize(34)).x
		if w > room - 60.0:
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.max_lines_visible = 2
			l.custom_minimum_size.x = room - 60.0
		row.add_child(l)
	return row


## The notice projector, made on first use in the HUD's flight layer (null without a HUD: tools).
func _pj() -> NoticeProjector:
	if projector == null or not is_instance_valid(projector):
		if main == null or main.hud == null or main.hud.flight == null:
			return null
		projector = NoticeProjector.new()
		projector.main = main
		main.hud.flight.add_child(projector)
	return projector


## A note's parts and colour on the projector: the symbols plus the few words that say what happened.
func _projector_parts(q: Dictionary) -> Array:
	var plain := Color(0.95, 0.9, 0.8)
	match String(q["kind"]):
		"cross":
			var f := int(q["f"])
			return [[["emblem", f, 1.0], ["text", ("Imperial space" if f == Data.EMPEROR else "%s space" % _holder_name(f)), _metal(f)]], _metal(f)]
		"taken":
			var to := int(q["to"])
			return [[["emblem", to, 1.0], ["text", "%s took %s" % [_holder_name(to), Data.system_name(int(q["s"]))], _metal(to)]], _metal(to)]
		"broke":
			var from := int(q["from"])
			var c := _metal(from) if from >= 0 else plain
			return [[["emblem", from, 0.6], ["text", "%s lost %s" % [_holder_name(from) if from >= 0 else "?", Data.system_name(int(q["s"]))], plain]], c]
		"held":
			var to := int(q["to"])
			return [[["emblem", to, 1.0], ["shield", _metal(to)], ["text", "%s held %s" % [_holder_name(to), Data.system_name(int(q["s"]))], _metal(to)]], _metal(to)]
		"standing":
			var f := int(q["f"])
			var up := int(q["now"]) > int(q["old"])
			var steps: Array = RunState.REP_STEPS
			var step := String(steps[clampi(int(q["now"]), 0, steps.size() - 1)]) if q["now"] is int else str(q["now"])
			var cc := Color(0.5, 0.95, 0.6) if up else Color(1.0, 0.4, 0.3)
			return [[["emblem", f, 1.0], ["caret", up, cc], ["text", "%s: %s" % [_holder_name(f), step], _metal(f)]], _metal(f)]
	return [[["text", str(q), plain]], plain]


func _room() -> float:
	return main.hud.toasts.get_viewport_rect().size.x / maxf(main.hud.toasts.get_global_transform().get_scale().x, 0.01) - 24.0


## A note as parts laid out in a row: an emblem (holder, alpha), a mark (arrow, shield, icon) or a name.
func _show(q: Dictionary) -> void:
	var pj := _pj()
	if pj != null: # (on the projector: the same symbols with a few words, so they read without knowing the emblems)
		var pp := _projector_parts(q)
		pj.push(pp[0], pp[1], {"rank": 2 if String(q["kind"]) == "cross" else 3, "stale": NEWS_STALE})
		return
	var parts: Array = []
	match String(q["kind"]):
		"cross":
			var f := int(q["f"])
			parts = [["emblem", f, 1.0], ["text", _holder_name(f), _metal(f)]]
		"taken": # the winner, an arrow, the system, the loser dimmed
			parts = [["emblem", int(q["to"]), 1.0], ["arrow", _metal(int(q["to"]))], ["text", Data.system_name(int(q["s"])), Color(0.95, 0.9, 0.8)]]
			if int(q["from"]) >= 0:
				parts.append(["emblem", int(q["from"]), 0.35])
		"broke": # the loser dimmed, an arrow, the system (now nobody's)
			parts = [["emblem", int(q["from"]), 0.35], ["arrow", Color(0.85, 0.82, 0.75)], ["text", Data.system_name(int(q["s"])), Color(0.85, 0.82, 0.75)]]
		"held": # the holder, a shield, the system, the attacker dimmed
			parts = [["emblem", int(q["to"]), 1.0], ["shield", _metal(int(q["to"]))], ["text", Data.system_name(int(q["s"])), Color(0.95, 0.9, 0.8)]]
			if int(q["from"]) >= 0:
				parts.append(["emblem", int(q["from"]), 0.35])
		"standing": # the reputation panel draws its own: emblem, caret, the new step's moon
			var n: Control = main.hud.rep.make_note(int(q["f"]), int(q["old"]), int(q["now"]))
			n.set_meta("kind", "standing")
			main.hud.toasts.add_child(n)
			_note = n
			_note_t = NOTE_SHOW + NOTE_FADE
			return
		"toast": # gold, goods and the like: Hud.toast's icon and number
			var row := _line({"kind": "toast", "icon": q["icon"], "text": q["text"], "c": q["c"]})
			main.hud.toasts.add_child(row)
			_note = row
			_note_t = NOTE_SHOW + NOTE_FADE
			return
	var note := Control.new()
	note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	note.set_meta("kind", String(q["kind"]))
	var font := Fonts.display() # (a notice)
	var fs := Fonts.dsize(40)
	var emb := 56.0
	var gap := 12.0
	var w := 28.0
	for p: Array in parts:
		w += (emb if p[0] == "emblem" else (34.0 if p[0] != "text" else font.get_string_size(String(p[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)) + gap
	var room := _room()
	var k := minf(1.0, room / w) # (never wider than the screen: the whole row scales down)
	note.custom_minimum_size = Vector2(minf(w, room), NOTE_H * k)
	var rf := f_deep_for(parts)
	note.draw.connect(_draw_note.bind(note, parts, w, k, rf))
	main.hud.toasts.add_child(note)
	_note = note
	_note_t = NOTE_SHOW + NOTE_FADE


func _draw_note(note: Control, parts: Array, w: float, k: float, rf: Color) -> void:
		var font := Fonts.display()
		var fs := Fonts.dsize(40)
		var emb := 56.0
		var gap := 12.0
		var x := (note.size.x - w * k) * 0.5
		var cy := note.size.y * 0.5
		note.draw_rect(Rect2(x, 4.0 * k, w * k, note.size.y - 8.0 * k), Color(rf, 0.72))
		x += 14.0 * k
		for p: Array in parts:
			match String(p[0]):
				"emblem":
					var f := int(p[1])
					if f >= 0:
						var tex := GoodsCard.throne_tex() if f == Data.EMPEROR else GoodsCard.atlas()
						var src := Rect2(GoodsCard.THRONE_SMALL) if f == Data.EMPEROR else Rect2(GoodsCard.emblem_small_rect(f))
						if tex != null:
							note.draw_texture_rect_region(tex, Rect2(Vector2(x, cy - emb * k * 0.5), Vector2(emb, emb) * k), src, Color(1, 1, 1, float(p[2])))
					x += (emb + gap) * k
				"arrow":
					var c: Color = p[1]
					var a := Vector2(x + 4.0 * k, cy)
					var b := Vector2(x + 30.0 * k, cy)
					note.draw_line(a, b - Vector2(6.0 * k, 0), c, 4.0 * k, true)
					note.draw_colored_polygon(PackedVector2Array([b, b + Vector2(-11, -8) * k, b + Vector2(-11, 8) * k]), c)
					x += (34.0 + gap) * k
				"shield":
					var c: Color = p[1]
					var o := Vector2(x + 17.0 * k, cy)
					var sh := PackedVector2Array([o + Vector2(-12, -14) * k, o + Vector2(12, -14) * k, o + Vector2(12, 0) * k,
						o + Vector2(0, 15) * k, o + Vector2(-12, 0) * k])
					note.draw_colored_polygon(sh, Color(c, 0.85))
					x += (34.0 + gap) * k
				"text":
					var t := String(p[1])
					var at := Vector2(x, cy + fs * k * 0.36)
					note.draw_string_outline(font, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, int(fs * k), int(6 * k), Color(0, 0, 0, 0.8))
					note.draw_string(font, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, int(fs * k), p[2])
					x += (font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, int(fs * k)).x + gap * k)


## The note's backing: the deep colour of its first holder (neutral dark if none).
static func f_deep_for(parts: Array) -> Color:
	for p: Array in parts:
		if p[0] == "emblem" and int(p[1]) >= 0:
			return _deep(int(p[1]))
	return Color(0.1, 0.09, 0.08)


static func _holder_name(f: int) -> String:
	return "Emperor" if f == Data.EMPEROR else String(GoodsCard.SUITS[f]["name"])


## A holder's light colour and its deep one: the four sides' card colours, the Emperor's white-gold on near-black.
static func _metal(f: int) -> Color:
	return Data.EMPEROR_ROW.col if f == Data.EMPEROR else GoodsCard.SUITS[f]["metal"]


static func _deep(f: int) -> Color:
	return Data.EMPEROR_ROW.dark if f == Data.EMPEROR else GoodsCard.SUITS[f]["deep"]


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
