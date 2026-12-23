class_name ConsoleScreen
extends SubViewport
## The console's round radar glass (the user, 2026-12-21: "needs a screen so characters can hail you and other info
## and things can be shown there like a scanner maybe"; round since console v4): a small 2D picture drawn here, laid
## over the glass by Console (ConsoleModel.glass). Console hands it the touches that land on the glass (`press` /
## `release`, in this picture's units: SIZE across, the glass's circle filling it).
##
## - Flying: a scanner (ships round you as blips by kind: pirates red, traders amber, convoys pale, house patrols in
##   their house's colour, your fighters teal; stations teal squares, gates violet diamonds with their tolls, worlds as
##   rings; the course as an arrow on the rim; your heading is up), over it the world you can dock at or the course and
##   days to go, a speed arc on the left rim. Hull, fuel and fold are the lamps on the collar round the glass
##   (ConsoleModel), not drawn here. Controls that found no place on the desk (ShipModules: more fitted than the
##   sockets hold) are round buttons along the bottom.
## - A hail (`hail`, from PopupUI.hail: unused since the encounter box, kept): the caller's portrait in its colour at
##   the top, the offer as symbol and number lines, the replies as plates along the bottom.
## Amber on near-black, after the approved console's glass. Look and layout Claude's picks; words kept to names and
## numbers.

## The picture's units (the glass's circle is SIZE across); drawn at RES pixels (a 3x phone shows the glass ~370 px
## across, so RES is enough, at 0.6 MB).
const SIZE := Vector2i(512, 512)
const RES := 384
const INK := Color(1.0, 0.68, 0.25)
const BG := Color(0.05, 0.035, 0.02)
const PIRATE := Color(1.0, 0.3, 0.22)
const TRADER := Color(1.0, 0.82, 0.45)
const CONVOY := Color(1.0, 0.94, 0.82)
const STATION := Color(0.3, 0.95, 0.85)
const GATE := Color(0.75, 0.5, 1.0)
## How far the scanner reaches (m).
const RANGE := 700.0
## The scanner's middle and radius, the module buttons' radius (picture units).
const SCAN_C := Vector2(256, 300)
const SCAN_R := 166.0
const MOD_R := 36.0
const TOP_SIZE := 69 # (the place name and days over the scanner: half again the 46 it was, for phones)
const TOP_W := 330.0

var main: Main
var hailing := false
var face: Control
var _font: Font
var _icons: Array[Icon] = []
var _hail := {} # icon, color, lines, options
var _plates: Array = [] # [Rect2, option]
var _mods: Array = [] # ShipModules rows shown as buttons
var _mod_at: Array[Vector2] = []
var _mod_icons: Array[Control] = [] # their symbols, dimmed each frame while the control can't be used
var _held := {} # touch index -> module id (held buttons)
var _pressed := {} # module id -> 0..1 (a flash when pressed)
var _built := ""
## The glass as the dock key (Console._step_dock): 0..1 how far the scanner has closed into the dock symbol, and
## the seconds into its one pulse (-1 none).
var dock_k := 0.0
var dock_pulse := -1.0


func _init() -> void:
	size = Vector2i(RES, RES)
	disable_3d = true
	transparent_bg = false
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	face = Control.new()
	face.size = Vector2(SIZE)
	face.scale = Vector2.ONE * float(RES) / SIZE.x
	face.draw.connect(_draw_face)
	add_child(face)
	_font = load("res://assets/fonts/Rajdhani-Bold.ttf")


## Opens a hail on the screen. As PopupUI.open: lines [[icon, text, colour?]], options [{icon, text?, enabled?, do}].
func hail(icon: String, color: Color, lines: Array, options: Array) -> void:
	_hail = {"icon": icon, "color": color, "lines": lines, "options": options}
	hailing = true
	_built = ""


## For the bot and tests: answer the hail with option i (or the last usable one).
func choose(i: int) -> void:
	if not hailing:
		return
	var opts: Array = _hail["options"]
	if i < opts.size() and bool(opts[i].get("enabled", true)):
		_answer(opts[i])
	elif opts.size() > 0:
		_answer(opts[opts.size() - 1])


func _answer(o: Dictionary) -> void:
	hailing = false
	_hail = {}
	_built = ""
	(o["do"] as Callable).call()


## The modules that found no place on the desk, shown as buttons.
func set_modules(rows: Array) -> void:
	_mods = rows
	_built = ""


## A finger came down on the glass at this place (picture units). True if it hit something.
func press(index: int, at: Vector2) -> bool:
	if hailing:
		# the lower band answers, split into the plates' columns
		for p in _plates:
			var r: Rect2 = p[0]
			if at.y > r.position.y - 30.0 and at.x >= r.position.x - 8.0 and at.x <= r.end.x + 8.0:
				if bool(p[1].get("enabled", true)):
					_answer(p[1])
				return true
		return true # (the glass is the hail: a tap elsewhere on it does nothing)
	# the buttons' band along the bottom answers by the nearest button
	var near := -1
	var nd := INF
	for k in _mod_at.size():
		var d := _mod_at[k].distance_to(at)
		if d < MOD_R * 1.8 and d < nd:
			nd = d
			near = k
	if near < 0:
		return false
	var r: Dictionary = _mods[near]
	var id := String(r["id"])
	var h: Dictionary = ShipModules.hooks.get(id, {})
	if h.is_empty() or not (h["can"] as Callable).call():
		return true
	(h["use"] as Callable).call()
	_pressed[id] = 1.0
	if bool(r.get("hold", false)):
		_held[index] = id
	return true


func release(index: int) -> void:
	if _held.has(index):
		var h: Dictionary = ShipModules.hooks.get(_held[index], {})
		if not h.is_empty() and (h["up"] as Callable).is_valid():
			(h["up"] as Callable).call()
		_held.erase(index)


func release_all() -> void:
	for i in _held.keys():
		release(i)


func step(delta: float) -> void:
	for k in _pressed.keys():
		_pressed[k] = maxf(0.0, _pressed[k] - delta * 3.0)
	var key := "%s|%d|%s" % [hailing, _mods.size(), str(_mods.map(func(r: Dictionary) -> String: return r["id"]))]
	if key != _built:
		_built = key
		_lay_out()
	face.queue_redraw()


# ---------------------------------------------------------------- layout (the icons are child controls)

func _icon(k: String, at: Vector2, sz: float, c: Color) -> void:
	var i := Icon.make(k, sz, c)
	i.position = at
	i.size = Vector2(sz, sz)
	face.add_child(i)
	_icons.append(i)


func _lay_out() -> void:
	for i in _icons:
		i.queue_free()
	_icons.clear()
	_plates.clear()
	_mod_at.clear()
	_mod_icons.clear()
	if hailing:
		var lines: Array = _hail["lines"]
		for k in mini(lines.size(), 2):
			var l: Array = lines[k]
			_icon(String(l[0]), Vector2(128, 262 + k * 58), 48, l[2] if l.size() > 2 else INK)
		var opts: Array = _hail["options"]
		var n := opts.size()
		var gap := 10.0
		var w := (330.0 - gap * (n - 1)) / maxf(n, 1)
		for k in n:
			var r := Rect2(91.0 + k * (w + gap), 386.0, w, 84.0)
			_plates.append([r, opts[k]])
			var o: Dictionary = opts[k]
			var ik := String(o["icon"])
			var c := INK
			if ik == "coin":
				c = Icon.GOLD
			elif ik == "fire":
				c = Color(1.0, 0.85, 0.75)
			elif ik == "check":
				c = STATION
			var has_text := String(o.get("text", "")) != ""
			var isz := 50.0
			var ix := r.position.x + (8.0 if has_text else (r.size.x - isz) * 0.5)
			_icon(ik, Vector2(ix, r.position.y + 17.0), isz, c)
		return
	# overflow module buttons: round, along the bottom of the glass
	var n := mini(_mods.size(), 4)
	for k in n:
		var at := Vector2(256.0 + (k - (n - 1) * 0.5) * MOD_R * 2.3, 470.0 - absf(k - (n - 1) * 0.5) * 14.0)
		_mod_at.append(at)
		_icon(String(_mods[k]["icon"]), at - Vector2(24, 24), 48, INK)
		_mod_icons.append(_icons.back())


# ---------------------------------------------------------------- drawing

func _draw_face() -> void:
	var c := Vector2(SIZE) * 0.5
	face.draw_rect(Rect2(Vector2.ZERO, Vector2(SIZE)), Color(0.02, 0.016, 0.01))
	face.draw_circle(c, 250.0, BG)
	if main != null and main.run != null:
		if hailing:
			_draw_hail()
		else:
			_draw_scan()
	_glass()


func _text(at: Vector2, s: String, sz: int, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	face.draw_string(_font, at, s, align, width, sz, col)


func _draw_scan() -> void:
	var run := main.run
	# the top line: the world to dock at, else the course and days to go (a name and a number, no more)
	var top := ""
	var top_c := INK
	if main.near_planet >= 0 and main.state == Main.S.FLY:
		top = Data.planet_name(main.near_planet)
		top_c = STATION
	elif _goal() != Vector3.INF:
		var d := main.ship.position.distance_to(_goal())
		if main.course >= 0:
			d = maxf(0.0, d - Data.planet_radius(main.course))
		var named := Data.planet_name(main.course) if main.course >= 0 else ""
		var days := "%dd" % ceili(d / maxf(run.max_speed(), 1.0) / Main.DAY_SECONDS)
		top = ("%s  %s" % [named, days]) if named != "" else days
		if _font.get_string_size(top, HORIZONTAL_ALIGNMENT_LEFT, -1, TOP_SIZE).x > TOP_W:
			top = named # (too long with the days: the name alone; the chart has the days)
	if top != "":
		var sz := TOP_SIZE
		while sz > 44 and _font.get_string_size(top, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x > TOP_W:
			sz -= 4
		_text(Vector2(256.0 - TOP_W * 0.5, 112), top, sz, top_c, HORIZONTAL_ALIGNMENT_CENTER, TOP_W)
	# speed: an arc up the left rim
	var share := clampf(main.ship.speed / maxf(run.max_speed() * 1.15, 1.0), 0.0, 1.0)
	var a0 := PI * 1.18
	var a1 := PI * 0.82
	face.draw_arc(Vector2(256, 256), 232.0, a1, a0, 24, Color(INK, 0.18), 10.0, true)
	if share > 0.01:
		face.draw_arc(Vector2(256, 256), 232.0, a1, lerpf(a1, a0, share), 24, INK, 10.0, true)
	# overflow module buttons
	for k in _mod_at.size():
		var id := String(_mods[k]["id"])
		var hk: Dictionary = ShipModules.hooks.get(id, {})
		var live: bool = not hk.is_empty() and (hk["can"] as Callable).call()
		face.draw_circle(_mod_at[k], MOD_R, Color(INK, (0.12 if live else 0.03) + 0.3 * float(_pressed.get(id, 0.0))))
		face.draw_arc(_mod_at[k], MOD_R, 0.0, TAU, 32, Color(INK, 0.8 if live else 0.18), 3.0, true)
		if k < _mod_icons.size() and is_instance_valid(_mod_icons[k]):
			_mod_icons[k].modulate.a = 1.0 if live else 0.22
	_scanner(SCAN_C, SCAN_R)
	_draw_dock()


## Is this place on the glass (screen units) one of the overflow module buttons?
func on_module(at: Vector2) -> bool:
	for p in _mod_at:
		if p.distance_to(at) < MOD_R * 1.8:
			return true
	return false


# The scanner closing into the dock symbol: a sweep round from the top covering it, then the symbol large in teal on
# a teal glow, a soft breath, one pulse going out as it turns.
func _draw_dock() -> void:
	if dock_k <= 0.0:
		return
	var c := SCAN_C
	var r := SCAN_R + 10.0
	var e := smoothstep(0.0, 1.0, dock_k)
	if e >= 0.999:
		face.draw_circle(c, r, BG)
	else:
		var pts := PackedVector2Array([c])
		for i in 49:
			var a := -PI * 0.5 + TAU * e * i / 48.0
			pts.append(c + Vector2(cos(a), sin(a)) * r)
		face.draw_colored_polygon(pts, BG)
	var breath := 0.8 + 0.2 * sin(Time.get_ticks_msec() * 0.004)
	face.draw_circle(c, r, Color(STATION, 0.13 * e * breath))
	face.draw_arc(c, r, 0.0, TAU, 64, Color(STATION, 0.85 * e), 6.0, true)
	if dock_pulse >= 0.0:
		var p := dock_pulse / 1.2
		face.draw_arc(c, r * (1.0 + 0.3 * p), 0.0, TAU, 64, Color(STATION, 0.6 * (1.0 - p)), 8.0 * (1.0 - p) + 1.0, true)
	var s := r * 1.35 * (0.55 + 0.45 * e)
	FlightGlyphs.draw(face, FlightGlyphs.LAND, Rect2(c - Vector2(s, s) * 0.5, Vector2(s, s)), Color(STATION, e))


func _scanner(c: Vector2, rad: float) -> void:
	var s := main.ship
	for k in 3:
		face.draw_arc(c, rad * (k + 1) / 3.0, 0.0, TAU, 64, Color(INK, 0.22 if k < 2 else 0.45), 2.0, true)
	face.draw_line(c + Vector2(0, -rad), c + Vector2(0, rad), Color(INK, 0.12), 1.5)
	face.draw_line(c + Vector2(-rad, 0), c + Vector2(rad, 0), Color(INK, 0.12), 1.5)
	# a slow sweep: a fading wedge behind the bright line
	var a := fmod(Time.get_ticks_msec() * 0.0015, TAU)
	for i in 14:
		var pts := PackedVector2Array([c, c + Vector2.from_angle(a - 0.06 * (i + 1)) * rad, c + Vector2.from_angle(a - 0.06 * i) * rad])
		face.draw_colored_polygon(pts, Color(INK, 0.16 * (1.0 - i / 14.0)))
	face.draw_line(c, c + Vector2.from_angle(a) * rad, Color(INK, 0.7), 2.5, true)
	var fwd := s.forward()
	var right := s.right()
	var k_px := rad / RANGE
	var place := func(p: Vector3) -> Vector2:
		var rel := p - s.position
		return Vector2(rel.dot(right), -rel.dot(fwd)) * k_px
	# worlds as rings
	for i in Data.PLANETS.size():
		var v: Vector2 = place.call(Data.planet_pos(i))
		var r := Data.planet_radius(i) * k_px
		if v.length() - r < rad:
			face.draw_arc(c + v, maxf(r, 3.0), 0.0, TAU, 32, Color(INK, 0.45), 2.0)
	# stations and gates
	if main.lanes:
		for o: Dictionary in main.lanes.outposts:
			var v: Vector2 = place.call(o["pos"])
			if v.length() < rad:
				face.draw_rect(Rect2(c + v - Vector2(6, 6), Vector2(12, 12)), STATION, false, 3.0)
	if main.gates:
		for gi in main.gates.gates.size():
			var g: Dictionary = main.gates.gates[gi]
			var v: Vector2 = place.call(g["pos"])
			if v.length() < rad and main.gates.here(gi):
				var q := c + v
				face.draw_polyline(PackedVector2Array([q + Vector2(0, -9), q + Vector2(9, 0), q + Vector2(0, 9), q + Vector2(-9, 0), q + Vector2(0, -9)]), GATE, 3.0)
				# its toll beside it (red while shut to you: turned away, or more than you carry)
				_text(q + Vector2(13, 10), "%d" % main.gates.toll(gi), 30, Color(1.0, 0.4, 0.32) if main.gates.is_shut(gi) else Icon.GOLD)
	# ships
	if main.lanes:
		for g: Dictionary in main.lanes.groups:
			var col := TRADER
			match String(g["kind"]):
				"convoy":
					col = CONVOY
				"patrol":
					col = g["members"][0]["col"]
			_blip(c, place.call(g["p"]), rad, col, 6.0)
	if main.traffic:
		for g: Dictionary in main.traffic.groups:
			for p in g["ships"]:
				if is_instance_valid(p):
					_blip(c, place.call(p.position), rad, PIRATE, 6.0)
		for t: Dictionary in main.traffic.traders:
			if is_instance_valid(t["node"]):
				_blip(c, place.call(t["node"].position), rad, TRADER, 6.0)
	for p in main.pirates:
		if is_instance_valid(p):
			_blip(c, place.call(p.position), rad, PIRATE, 7.0)
	if main.wing:
		for f: Dictionary in main.wing.out:
			if is_instance_valid(f["node"]):
				_blip(c, place.call(f["node"].position), rad, STATION, 4.5)
	# the band that stole your hand (Piracy.stolen): a red mark with a small card behind it, on the rim when out of range
	var pz = main.lanes.piracy if main.lanes and "piracy" in main.lanes else null
	if pz != null and not pz.stolen.is_empty():
		var sh = pz.stolen.get("ship")
		var at: Vector3 = sh.position if is_instance_valid(sh) else pz.stolen_at()
		if at != Vector3.INF:
			var v: Vector2 = place.call(at)
			var pulse := 0.75 + 0.25 * sin(Time.get_ticks_msec() * 0.006)
			if v.length() > rad - 14.0:
				v = v.normalized() * (rad - 14.0)
			var q := c + v
			face.draw_set_transform(q + Vector2(9, -6), 0.25, Vector2.ONE * 1.4)
			face.draw_rect(Rect2(Vector2(-7, -10), Vector2(14, 20)), Color(0.95, 0.9, 0.8, 0.85))
			face.draw_rect(Rect2(Vector2(-7, -10), Vector2(14, 20)), Color(PIRATE, 0.9), false, 2.0)
			face.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			face.draw_circle(q, 17.0, Color(PIRATE, 0.3 * pulse))
			face.draw_circle(q, 11.0, Color(PIRATE, pulse))
	# the course, as an arrow on the rim
	if _goal() != Vector3.INF:
		var v: Vector2 = place.call(_goal())
		if v.length() > rad * 0.9:
			var d := v.normalized()
			var tip := c + d * (rad + 4.0)
			var n := Vector2(-d.y, d.x)
			face.draw_colored_polygon(PackedVector2Array([tip, tip - d * 24.0 + n * 13.0, tip - d * 24.0 - n * 13.0]), STATION)
	# you: heading up
	face.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -15), c + Vector2(11, 11), c + Vector2(0, 5), c + Vector2(-11, 11)]), Color.WHITE)


# Where the course leads now (the map's next gate mouth, the course world or a point), INF with no course.
func _goal() -> Vector3:
	return main.course_point() if main.has_course() else Vector3.INF


func _blip(c: Vector2, v: Vector2, rad: float, col: Color, r: float) -> void:
	if v.length() > rad:
		return
	face.draw_circle(c + v, r + 4.0, Color(col, 0.25))
	face.draw_circle(c + v, r, col)


func _draw_hail() -> void:
	var col: Color = _hail["color"]
	var pirate := String(_hail["icon"]) == "pirate"
	# signal rings and the portrait in its round frame at the top: the caller's colour behind a bust
	for k in [0.62, 0.78, 0.92]:
		face.draw_arc(Vector2(256, 256), 250.0 * k, 0.0, TAU, 96, Color(INK, 0.25 - k * 0.15), 3.0, true)
	var pc := Vector2(256, 140)
	var pr := 96.0
	face.draw_circle(pc, pr, Color(col * 0.25, 1.0))
	face.draw_circle(pc + Vector2(0, -20), pr * 0.7, Color(col, 0.35))
	var sil := Color(0.02, 0.016, 0.01)
	var head := pc + Vector2(0, -8)
	face.draw_colored_polygon(PackedVector2Array([pc + Vector2(-70, pr * 0.75), pc + Vector2(-50, 50), pc + Vector2(-22, 38),
		pc + Vector2(22, 38), pc + Vector2(50, 50), pc + Vector2(70, pr * 0.75)]), sil)
	face.draw_circle(head, 36.0, sil)
	if pirate:
		face.draw_rect(Rect2(head.x - 32, head.y - 8, 64, 13), Color(col, 0.95)) # a lit visor
	else:
		face.draw_arc(head, 44.0, PI * 1.05, PI * 1.95, 24, Color(col * 0.45, 1.0), 12.0) # a hood
		face.draw_circle(head + Vector2(-12, -2), 4.5, Color(col, 0.9))
		face.draw_circle(head + Vector2(12, -2), 4.5, Color(col, 0.9))
	face.draw_arc(pc, pr, 0.0, TAU, 64, Color(col, 0.9), 4.0, true)
	# the offer
	var lines: Array = _hail["lines"]
	for k in mini(lines.size(), 2):
		var l: Array = lines[k]
		_text(Vector2(190, 302 + k * 58), String(l[1]), 46, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT, 200)
	# the replies
	for p in _plates:
		var r: Rect2 = p[0]
		var o: Dictionary = p[1]
		var ik := String(o["icon"])
		var t := String(o.get("text", ""))
		var on := bool(o.get("enabled", true))
		var plate := Color(0.35, 0.22, 0.06)
		if ik == "coin":
			plate = Color(0.45, 0.32, 0.05) # paying: money goes out
			if t.is_valid_int() and not t.begins_with("-"):
				t = "-" + t
		elif ik == "fire":
			plate = Color(0.55, 0.08, 0.04) # fighting
		elif ik == "cross":
			plate = Color(0.18, 0.16, 0.14)
		if not on:
			plate = plate.darkened(0.6)
		face.draw_rect(r, plate)
		face.draw_rect(r, Color(1, 1, 1, 0.35 if on else 0.1), false, 3.0)
		if t != "":
			_text(Vector2(r.position.x + 62, r.position.y + 56), t, 40, Color.WHITE if on else Color(1, 1, 1, 0.4), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 64)


# Faint scanlines and a sheen across the glass, and its dark rim.
func _glass() -> void:
	var y := 0.0
	while y < SIZE.y:
		face.draw_line(Vector2(0, y), Vector2(SIZE.x, y), Color(0, 0, 0, 0.16), 1.5)
		y += 5.0
	face.draw_colored_polygon(PackedVector2Array([Vector2(60, 90), Vector2(250, 12), Vector2(330, 20), Vector2(70, 200)]), Color(1, 0.95, 0.85, 0.05))
	face.draw_arc(Vector2(256, 256), 250.0, 0.0, TAU, 96, Color(0, 0, 0, 0.55), 12.0, true)
