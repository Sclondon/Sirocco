class_name ConsoleScreen
extends SubViewport
## The console's screen (the user, 2026-12-21: "needs a screen so characters can hail you and other info and things
## can be shown there like a scanner maybe"): a small 2D picture drawn here and shown on the centre housing's glass by
## ConsoleModel. Console hands it the touches that land on the glass (`press` / `release`, in this picture's pixels).
##
## - Flying: a scanner (ships round you as blips by kind: pirates red, traders amber, convoys pale, house patrols in
##   their house's colour, your fighters teal; stations teal squares, gates violet diamonds, worlds as rings; the
##   course as an arrow on the rim; your heading is up), the course and days to go (or the world you can dock at), and
##   the readouts: hull, fuel (spice), speed. Controls that found no place on the console (ShipModules: more fitted
##   than the sockets hold) are small buttons down the right.
## - A hail (`hail`, from PopupUI.hail: traders and pirates): the caller's portrait in its colour, the offer as symbol
##   and number lines, and the replies as plates (paying is "-N" on a gold plate, fighting a red plate, as on the old
##   card). The game waits while a hail is open, as it did for the card.
## Look and layout Claude's picks; words kept to names and numbers.

const SIZE := Vector2i(512, 389)
const INK := Color(0.55, 1.0, 0.95)
const DIM := Color(0.3, 0.6, 0.6, 0.6)
const BG_TOP := Color(0.02, 0.07, 0.08)
const BG_LOW := Color(0.01, 0.03, 0.04)
const PIRATE := Color(1.0, 0.3, 0.22)
const TRADER := Color(1.0, 0.75, 0.35)
const CONVOY := Color(1.0, 0.92, 0.78)
const STATION := Color(0.3, 0.95, 0.85)
const GATE := Color(0.75, 0.5, 1.0)
## How far the scanner reaches (m).
const RANGE := 700.0

var main: Main
var hailing := false
var face: Control
var _font: Font
var _icons: Array[Icon] = []
var _hail := {} # icon, color, lines, options
var _plates: Array = [] # [Rect2, option]
var _mods: Array = [] # ShipModules rows shown as buttons
var _mod_rects: Array[Rect2] = []
var _mod_icons: Array[Control] = [] # their symbols, dimmed each frame while the control can't be used
var _held := {} # touch index -> module id (held buttons)
var _pressed := {} # module id -> 0..1 (a flash when pressed)
var _built := ""


func _init() -> void:
	size = SIZE
	disable_3d = true
	transparent_bg = false
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	face = Control.new()
	face.size = Vector2(SIZE)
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


## The modules that found no place on the console, shown as buttons.
func set_modules(rows: Array) -> void:
	_mods = rows
	_built = ""


## A finger came down on the glass at this place (in this picture's pixels). True if it hit something.
func press(index: int, at: Vector2) -> bool:
	if hailing:
		# the whole lower part of the glass answers, split into the plates' columns (big enough for a thumb)
		for p in _plates:
			var r: Rect2 = p[0]
			if at.y > 230.0 and at.x >= r.position.x - 8.0 and at.x <= r.end.x + 8.0:
				if bool(p[1].get("enabled", true)):
					_answer(p[1])
				return true
		return true # (the glass is the hail: a tap elsewhere on it does nothing)
	# the buttons' whole corner of the glass answers, by the nearest button (the targets are small on a phone)
	var near := -1
	var nd := INF
	for k in _mod_rects.size():
		var d := _mod_rects[k].get_center().distance_to(at)
		if at.x > 336.0 and at.y > 222.0 and d < nd:
			nd = d
			near = k
	for k in _mod_rects.size():
		if k == near or _mod_rects[k].grow(6.0).has_point(at):
			var r: Dictionary = _mods[k]
			var id := String(r["id"])
			var h: Dictionary = ShipModules.hooks.get(id, {})
			if h.is_empty() or not (h["can"] as Callable).call():
				return true
			(h["use"] as Callable).call()
			_pressed[id] = 1.0
			if bool(r.get("hold", false)):
				_held[index] = id
			return true
	return false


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
	_mod_rects.clear()
	_mod_icons.clear()
	if hailing:
		var lines: Array = _hail["lines"]
		for k in lines.size():
			var l: Array = lines[k]
			_icon(String(l[0]), Vector2(220, 40 + k * 78), 60, l[2] if l.size() > 2 else Icon.AMBER)
		var opts: Array = _hail["options"]
		var n := opts.size()
		var gap := 14.0
		var w := (SIZE.x - 32.0 - gap * (n - 1)) / maxf(n, 1)
		for k in n:
			var r := Rect2(16.0 + k * (w + gap), 262.0, w, 112.0)
			_plates.append([r, opts[k]])
			var o: Dictionary = opts[k]
			var ik := String(o["icon"])
			var has_text := String(o.get("text", "")) != ""
			var c := Icon.AMBER
			if ik == "coin":
				c = Icon.GOLD
			elif ik == "fire":
				c = Color(1.0, 0.85, 0.75)
			elif ik == "check":
				c = INK
			var isz := 58.0
			var ix := r.position.x + (14.0 if has_text else (r.size.x - isz) * 0.5)
			_icon(ik, Vector2(ix, r.position.y + 22.0), isz + 10.0, c)
		return
	_icon("hull", Vector2(346, 70), 38, INK)
	_icon("fuel", Vector2(346, 122), 38, Data.good_color(Data.SPICE))
	_icon("engine", Vector2(346, 174), 38, INK)
	# (two or fewer: full-height buttons, the bigger target for a thumb on a small phone screen)
	var tall := _mods.size() <= 2
	for k in mini(_mods.size(), 4):
		var r := Rect2(348.0 + (k % 2) * 82.0, 232.0 + (k / 2) * 76.0, 74.0, 146.0 if tall else 68.0)
		_mod_rects.append(r)
		_icon(String(_mods[k]["icon"]), r.get_center() - Vector2(26, 26), 52, INK)
		_mod_icons.append(_icons.back())


# ---------------------------------------------------------------- drawing

func _draw_face() -> void:
	var w := float(SIZE.x)
	var h := float(SIZE.y)
	face.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(w, 0), Vector2(w, h), Vector2(0, h)]),
		PackedColorArray([BG_TOP, BG_TOP, BG_LOW, BG_LOW]))
	if main == null or main.run == null:
		_glass()
		return
	if hailing:
		_draw_hail()
	else:
		_draw_scan()
	_glass()


func _text(at: Vector2, s: String, sz: int, c: Color, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	face.draw_string(_font, at, s, align, width, sz, c)


func _bar(at: Vector2, wide: float, share: float, c: Color) -> void:
	face.draw_rect(Rect2(at, Vector2(wide, 16)), Color(c, 0.15))
	face.draw_rect(Rect2(at, Vector2(wide * clampf(share, 0.0, 1.0), 16)), c)
	face.draw_rect(Rect2(at, Vector2(wide, 16)), Color(c, 0.5), false, 2.0)


func _draw_scan() -> void:
	var run := main.run
	# the top line: the world to dock at, else the course and days to go
	var top := ""
	var top_c := INK
	if main.near_planet >= 0 and main.state == Main.S.FLY:
		top = Data.planet_name(main.near_planet)
		top_c = Icon.AMBER
	elif _goal() != Vector3.INF:
		var d := main.ship.position.distance_to(_goal())
		if main.course >= 0:
			d = maxf(0.0, d - Data.planet_radius(main.course))
		var named := Data.planet_name(main.course) if main.course >= 0 else ""
		top = "%s  %dd" % [named, ceili(d / maxf(run.max_speed(), 1.0) / Main.DAY_SECONDS)]
	if top != "":
		_text(Vector2(16, 48), top, 48, top_c, HORIZONTAL_ALIGNMENT_LEFT, 326)
	# readouts
	_bar(Vector2(392, 82), 104, run.hull / maxf(run.max_hull(), 1.0), PIRATE if run.hull < run.max_hull() * 0.3 else INK)
	_bar(Vector2(392, 134), 104, run.fuel / maxf(run.fuel_max(), 0.01), Data.good_color(Data.SPICE))
	_bar(Vector2(392, 186), 104, main.ship.speed / maxf(run.max_speed() * 1.15, 1.0), INK)
	# overflow module buttons
	for k in _mod_rects.size():
		var r := _mod_rects[k]
		var id := String(_mods[k]["id"])
		var hk: Dictionary = ShipModules.hooks.get(id, {})
		var live: bool = not hk.is_empty() and (hk["can"] as Callable).call()
		# can't be used now (a layer switch in orbit, say): plate, rim and symbol all go dim
		face.draw_rect(r, Color(INK, (0.12 if live else 0.03) + 0.3 * float(_pressed.get(id, 0.0))))
		face.draw_rect(r, Color(INK, 0.8 if live else 0.18), false, 3.0)
		if k < _mod_icons.size() and is_instance_valid(_mod_icons[k]):
			_mod_icons[k].modulate.a = 1.0 if live else 0.22
	_scanner(Vector2(172, 226), 148.0)


# Is this place on the layer flown now? Outposts and gates belong to the nearest system's layer (open space: yes).
func _here(p: Vector3) -> bool:
	var best := -1
	var bd := INF
	for s in Data.SYSTEMS.size():
		var sp := Data.system_pos(s)
		var d := Vector2(p.x - sp.x, p.z - sp.z).length()
		if d < bd:
			bd = d
			best = s
	return best < 0 or bd > Data.system_reach(best) * 1.5 or Data.on_layer(best)


func _scanner(c: Vector2, rad: float) -> void:
	var s := main.ship
	for k in 3:
		face.draw_arc(c, rad * (k + 1) / 3.0, 0.0, TAU, 64, Color(INK, 0.22 if k < 2 else 0.5), 2.0)
	face.draw_line(c + Vector2(0, -rad), c + Vector2(0, rad), Color(INK, 0.12), 1.0)
	face.draw_line(c + Vector2(-rad, 0), c + Vector2(rad, 0), Color(INK, 0.12), 1.0)
	# a slow sweep
	var a := fmod(Time.get_ticks_msec() * 0.0015, TAU)
	for k in 8:
		var b := a - k * 0.06
		face.draw_line(c, c + Vector2(cos(b), sin(b)) * rad, Color(INK, 0.16 * (1.0 - k / 8.0)), 3.0)
	var fwd := s.forward()
	var right := s.right()
	var k_px := rad / RANGE
	var place := func(p: Vector3) -> Vector2:
		var rel := p - s.position
		return Vector2(rel.dot(right), -rel.dot(fwd)) * k_px
	# worlds as rings
	for i in Data.PLANETS.size():
		if not Data.planet_on_layer(i): # (only the layer flown now)
			continue
		var v: Vector2 = place.call(Data.planet_pos(i))
		var r := Data.planet_radius(i) * k_px
		if v.length() - r < rad:
			face.draw_arc(c + v, maxf(r, 3.0), 0.0, TAU, 32, Color(INK, 0.45), 2.0)
	# stations and gates
	if main.lanes:
		for o: Dictionary in main.lanes.outposts:
			var v: Vector2 = place.call(o["pos"])
			if v.length() < rad and _here(o["pos"]):
				face.draw_rect(Rect2(c + v - Vector2(5, 5), Vector2(10, 10)), STATION, false, 2.5)
	if main.gates:
		for gi in main.gates.gates.size():
			var g: Dictionary = main.gates.gates[gi]
			var v: Vector2 = place.call(g["pos"])
			if v.length() < rad and main.gates.on_layer(gi): # (a gate's own layer, not its nearest system's)
				var q := c + v
				face.draw_polyline(PackedVector2Array([q + Vector2(0, -8), q + Vector2(8, 0), q + Vector2(0, 8), q + Vector2(-8, 0), q + Vector2(0, -8)]), GATE, 2.5)
				# its toll beside it (red while shut to you: turned away, or more than you carry)
				_text(q + Vector2(12, 9), "%d" % main.gates.toll(gi), 26, Color(1.0, 0.4, 0.32) if main.gates.is_shut(gi) else Icon.GOLD)
	# ships
	if main.lanes:
		for g: Dictionary in main.lanes.groups:
			var col := TRADER
			match String(g["kind"]):
				"convoy":
					col = CONVOY
				"patrol":
					col = g["members"][0]["col"]
			_blip(c, place.call(g["p"]), rad, col, 5.0)
	if main.traffic:
		for g: Dictionary in main.traffic.groups:
			for p in g["ships"]:
				if is_instance_valid(p):
					_blip(c, place.call(p.position), rad, PIRATE, 5.0)
		for t: Dictionary in main.traffic.traders:
			if is_instance_valid(t["node"]):
				_blip(c, place.call(t["node"].position), rad, TRADER, 5.0)
	for p in main.pirates:
		if is_instance_valid(p):
			_blip(c, place.call(p.position), rad, PIRATE, 6.0)
	if main.wing:
		for f: Dictionary in main.wing.out:
			if is_instance_valid(f["node"]):
				_blip(c, place.call(f["node"].position), rad, STATION, 3.5)
	# the course, as an arrow on the rim
	if _goal() != Vector3.INF:
		var v: Vector2 = place.call(_goal())
		if v.length() > rad * 0.9:
			var d := v.normalized()
			var tip := c + d * (rad + 2.0)
			var n := Vector2(-d.y, d.x)
			face.draw_colored_polygon(PackedVector2Array([tip, tip - d * 18.0 + n * 10.0, tip - d * 18.0 - n * 10.0]), Icon.AMBER)
	# you: heading up
	face.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -11), c + Vector2(8, 8), c + Vector2(0, 4), c + Vector2(-8, 8)]), Color.WHITE)


# Where the course leads now (the map's next gate mouth, the course world or a point), INF with no course.
func _goal() -> Vector3:
	return main.course_point() if main.has_course() else Vector3.INF


func _blip(c: Vector2, v: Vector2, rad: float, col: Color, r: float) -> void:
	if v.length() > rad:
		return
	face.draw_circle(c + v, r + 3.0, Color(col, 0.25))
	face.draw_circle(c + v, r, col)


func _draw_hail() -> void:
	var col: Color = _hail["color"]
	var pirate := String(_hail["icon"]) == "pirate"
	# the portrait: the caller's colour behind a bust, a crest in the corner
	var pr := Rect2(16, 16, 186, 234)
	face.draw_polygon(PackedVector2Array([pr.position, pr.position + Vector2(pr.size.x, 0), pr.end, pr.position + Vector2(0, pr.size.y)]),
		PackedColorArray([Color(col, 0.55), Color(col, 0.55), Color(col * 0.15, 1.0), Color(col * 0.15, 1.0)]))
	var mid := pr.position.x + pr.size.x * 0.5
	var sil := Color(0.02, 0.03, 0.04)
	face.draw_colored_polygon(PackedVector2Array([Vector2(pr.position.x + 8, pr.end.y), Vector2(pr.position.x + 22, 220), Vector2(mid - 30, 196),
		Vector2(mid + 30, 196), Vector2(pr.end.x - 22, 220), Vector2(pr.end.x - 8, pr.end.y)]), sil)
	face.draw_rect(Rect2(mid - 16, 170, 32, 34), sil)
	face.draw_circle(Vector2(mid, 128), 50.0, sil)
	if pirate:
		face.draw_rect(Rect2(mid - 44, 112, 88, 18), Color(col, 0.95)) # a lit visor
	else:
		face.draw_arc(Vector2(mid, 128), 60.0, PI * 1.05, PI * 1.95, 24, Color(col * 0.4, 1.0), 16.0) # a hood
		face.draw_circle(Vector2(mid - 16, 126), 5.0, Color(col, 0.9))
		face.draw_circle(Vector2(mid + 16, 126), 5.0, Color(col, 0.9))
	var cr := pr.position + Vector2(22, 24)
	face.draw_colored_polygon(PackedVector2Array([cr + Vector2(0, -12), cr + Vector2(10, 0), cr + Vector2(0, 12), cr + Vector2(-10, 0)]), col)
	face.draw_rect(pr, Color(col, 0.9), false, 3.0)
	# the offer
	var lines: Array = _hail["lines"]
	for k in lines.size():
		var l: Array = lines[k]
		_text(Vector2(292, 88 + k * 78), String(l[1]), 52, Color.WHITE)
	# the replies
	for p in _plates:
		var r: Rect2 = p[0]
		var o: Dictionary = p[1]
		var ik := String(o["icon"])
		var t := String(o.get("text", ""))
		var on := bool(o.get("enabled", true))
		var plate := Color(0.1, 0.35, 0.34)
		if ik == "coin":
			plate = Color(0.45, 0.32, 0.05) # paying: money goes out
			if t.is_valid_int() and not t.begins_with("-"):
				t = "-" + t
		elif ik == "fire":
			plate = Color(0.55, 0.08, 0.04) # fighting
		elif ik == "cross":
			plate = Color(0.18, 0.2, 0.22)
		if not on:
			plate = plate.darkened(0.6)
		face.draw_rect(r, plate)
		face.draw_rect(r, Color(1, 1, 1, 0.35 if on else 0.1), false, 3.0)
		if t != "":
			_text(Vector2(r.position.x + 92, r.position.y + 74), t, 50, Color.WHITE if on else Color(1, 1, 1, 0.4), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 88)


# Scanlines and a sheen across the glass.
func _glass() -> void:
	var w := float(SIZE.x)
	var h := float(SIZE.y)
	var y := 0.0
	while y < h:
		face.draw_line(Vector2(0, y), Vector2(w, y), Color(0, 0, 0, 0.18), 1.0)
		y += 4.0
	face.draw_colored_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w * 0.45, 0), Vector2(0, h * 0.6)]), Color(1, 1, 1, 0.04))
