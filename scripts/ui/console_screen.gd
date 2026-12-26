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
## - Its screens (the user, 2026-12-23: "Tapping the radar screen when no event is happening should toggle it between a
##   radar, the time / days counter, and any other useful screens"): a tap on the glass in open flight shows the next
##   (`tap`): RADAR the scanner; DAYS the day large over "/150" in a ring filling like a clock; COURSE the course world
##   (or with none the nearest port, in teal), days away and a bearing arrow round the rim, heading up; WAR the four
##   factions' emblems with the systems each holds, yours ringed. A 0.2 s burst of static between them, dots at the
##   glass's foot for which is up. In a fight it shows the radar (`fight`) and goes back after. Five quick taps that
##   start on DAYS open the dev panel (the top strip's old way in). The page is kept through landings and the run.
## - A hail (`hail`, from PopupUI.hail: unused since the encounter box, kept): the caller's portrait in its colour at
##   the top, the offer as symbol and number lines, the replies as plates along the bottom.
## Amber on near-black, after the approved console's glass. Look and layout Claude's picks; words kept to names and
## numbers.

## The glass is a shallow dome (the user, 2026-12-23: "The radar screen needs to be slightly bubbled"): the model's
## Screen mesh bulges and its UVs pull toward the rim as a lens would (the builder's DOME_K), so the picture swells
## gently in the middle; `dome` maps a place on the flat glass (-1..1) to the picture the same way, for touches.
const DOME_K := 0.2


static func dome(g: Vector2) -> Vector2:
	return g * (1.0 - DOME_K * (1.0 - g.length_squared()))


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
## The scanner fills the glass, centred (the user, 2026-12-23: "Remove the text label on the radar screen": the
## name and days over it are gone; the land symbol's ring is SCAN_R + 10, an even margin to the glass's rim).
const SCAN_C := Vector2(256, 256)
const SCAN_R := 190.0
const MOD_R := 36.0
enum { RADAR, DAYS, COURSE, WAR }
const PAGES := 4
const SWAP := 0.2 # s of static between screens
const TAP_QUICK := 0.6 # s between taps that count as one run (the dev panel's five)
const DOTS_Y := 424.0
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
var dock_press := 0.0 # (Console's, 0..1 just pressed: the land symbol runs quicker and brighter)
var _land_t := 0.0 # (seconds since the land symbol showed: its loop starts from the top)
var page := RADAR
## Set by Console each frame: a fight is on (the radar shows, taps don't turn the page).
var fight := false
var _swap := 0.0
var _taps := 0
var _tap_t := -10.0
var _taps_from := RADAR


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
	_font = Fonts.text()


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


## A tap on the glass with nothing else to do there: the next screen; five quick taps that started on DAYS open the
## dev panel (the page goes back to DAYS). False when a tap may not turn the page now.
func tap() -> bool:
	if hailing or fight:
		return false
	var now := Time.get_ticks_msec() * 0.001
	if now - _tap_t > TAP_QUICK:
		_taps = 0
		_taps_from = page
	_tap_t = now
	_taps += 1
	if _taps >= 5 and _taps_from == DAYS:
		_taps = 0
		page = DAYS
		_swap = SWAP
		if main != null and main.hud != null:
			main.hud.toggle_dev()
		return true
	page = (page + 1) % PAGES
	_swap = SWAP
	return true


## The screen showing now (RADAR in a fight).
func shown_page() -> int:
	return RADAR if fight else page


func step(delta: float) -> void:
	_swap = maxf(0.0, _swap - delta)
	_land_t = _land_t + delta * (1.0 + 1.2 * minf(1.0, dock_press * 3.0)) if dock_k > 0.0 else 0.0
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
	_still_layers()
	if main != null and main.run != null:
		if hailing and _hail.is_empty():
			hailing = false # (never a hail page with no hail on it)
		if hailing:
			_draw_hail()
		else:
			# Each part drawn by its own call, the plain ones first: a script error stops only the call it happens
			# in, so whatever the marks and pages meet (a freed ship, an odd course), the sweep and the land key
			# still draw and the player can always land (a158's release run, 2026-12-23: the glass went black).
			_draw_base()
			_b.flush(face)
			_draw_scan()
			_b.flush(face)
			_draw_dock()
	if _dome == null: # (the glass never changes: its own layer over the page and under the icons, drawn once)
		_dome = Control.new()
		_dome.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_dome.size = Vector2(SIZE)
		_dome.draw.connect(_glass)
		face.add_child(_dome)
		face.move_child(_dome, 0)


var _dome: Control
var _track: Control
var _rings: Control


# What never changes, each on a layer drawn once: the dark glass, the speed arc's track, the radar's rings under the page,
# the dome over it.
func _still_layers() -> void:
	if _track == null:
		var under: Array[Callable] = [_draw_under, _draw_track, _draw_rings]
		var made: Array[Control] = []
		for k in 3:
			var l := Control.new()
			l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			l.show_behind_parent = true
			l.size = Vector2(SIZE)
			l.draw.connect(under[k])
			face.add_child(l)
			face.move_child(l, k)
			made.append(l)
		_under = made[0]
		_track = made[1]
		_rings = made[2]
	var page := main != null and main.run != null and not (hailing and not _hail.is_empty())
	_track.visible = page
	_rings.visible = page and shown_page() == RADAR


var _under: Control


func _draw_under() -> void:
	_under.draw_rect(Rect2(Vector2.ZERO, Vector2(SIZE)), Color(0.02, 0.016, 0.01))
	_under.draw_circle(Vector2(SIZE) * 0.5, 250.0, BG)


func _draw_track() -> void:
	_track.draw_arc(Vector2(256, 256), 232.0, PI * 0.82, PI * 1.18, 24, Color(INK, 0.18), 10.0, true)


func _draw_rings() -> void:
	var c := SCAN_C
	var rad := SCAN_R
	for k in 3:
		_b.arc(c, rad * (k + 1) / 3.0, 0.0, TAU, 64, Color(INK, 0.22 if k < 2 else 0.45), 2.0, true)
	_b.line(PackedVector2Array([c + Vector2(0, -rad), c + Vector2(0, rad)]), Color(INK, 0.12), 1.5)
	_b.line(PackedVector2Array([c + Vector2(-rad, 0), c + Vector2(rad, 0)]), Color(INK, 0.12), 1.5)
	_b.flush(_rings)


var _b := ShapeBatch.new()


# The speed arc and, on the radar, its rings and sweep: nothing here reads the world but the ship's speed.
func _draw_base() -> void:
	var share := clampf(main.ship.speed / maxf(main.run.max_speed() * 1.15, 1.0), 0.0, 1.0)
	var a0 := PI * 1.18
	var a1 := PI * 0.82
	if share > 0.01:
		_b.arc(Vector2(256, 256), 232.0, a1, lerpf(a1, a0, share), 24, INK, 10.0, true)
	if shown_page() == RADAR:
		_sweep(SCAN_C, SCAN_R)


func _text(at: Vector2, s: String, sz: int, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0, f: Font = null) -> void:
	face.draw_string(f if f != null else _font, at, s, align, width, sz, col)


func _draw_scan() -> void:
	_draw_mods()
	match shown_page():
		DAYS:
			_draw_days()
		COURSE:
			_draw_course()
		WAR:
			_draw_war()
		_:
			_scanner(SCAN_C, SCAN_R)
			_b.flush(face)
	_draw_swap()
	_draw_dots()


# The overflow module buttons.
func _draw_mods() -> void:
	for k in mini(_mod_at.size(), _mods.size()):
		var id := String(_mods[k]["id"])
		var hk: Dictionary = ShipModules.hooks.get(id, {})
		var live: bool = not hk.is_empty() and (hk["can"] as Callable).is_valid() and (hk["can"] as Callable).call()
		face.draw_circle(_mod_at[k], MOD_R, Color(INK, (0.12 if live else 0.03) + 0.3 * float(_pressed.get(id, 0.0))))
		face.draw_arc(_mod_at[k], MOD_R, 0.0, TAU, 32, Color(INK, 0.8 if live else 0.18), 3.0, true)
		if k < _mod_icons.size() and is_instance_valid(_mod_icons[k]):
			_mod_icons[k].modulate.a = 1.0 if live else 0.22


# ---------------------------------------------------------------- the other screens

# The day: large, "/150" small after it, a ring round filling clockwise from the top like a clock, a tick each 10 days.
func _draw_days() -> void:
	var run := main.run
	var total := float(RunState.days_total)
	var share := clampf((run.day - 1.0) / maxf(total, 1.0), 0.0, 1.0)
	var c := SCAN_C
	var r := SCAN_R - 6.0
	face.draw_arc(c, r, 0.0, TAU, 96, Color(INK, 0.16), 14.0, true)
	if share > 0.001:
		face.draw_arc(c, r, -PI * 0.5, -PI * 0.5 + TAU * share, maxi(8, int(96 * share)), INK, 14.0, true)
	var n := int(total / 10.0)
	for k in n:
		var a := -PI * 0.5 + TAU * k / n
		var d := Vector2.from_angle(a)
		face.draw_line(c + d * (r - 22.0), c + d * (r - 12.0), Color(INK, 0.5 if k % 5 == 0 else 0.25), 3.0, true)
	var a_now := -PI * 0.5 + TAU * share
	face.draw_circle(c + Vector2.from_angle(a_now) * r, 11.0, Color(1.0, 0.95, 0.8))
	var day := "%d" % int(run.day)
	var big := 170
	var w := _font.get_string_size(day, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x
	var tail := "/%d" % int(total)
	var tw := _font.get_string_size(tail, HORIZONTAL_ALIGNMENT_LEFT, -1, 54).x
	var x := c.x - (w + tw) * 0.5
	_text(Vector2(x, c.y + 58.0), day, big, Color(1.0, 0.88, 0.66))
	_text(Vector2(x + w + 4.0, c.y + 58.0), tail, 54, Color(INK, 0.7))


# Where to: the course world (else the nearest port, in teal), its name, days away large, an arrow on the rim turning
# to its bearing (heading up, as the scanner).
func _draw_course() -> void:
	var run := main.run
	var ship := main.ship
	var has := main.has_course()
	var target := Vector3.INF
	var named := ""
	var col := INK
	var d := 0.0
	if has:
		target = main.course_point()
		var known: bool = main.course >= 0 and (main.course < Data.PLANETS.size() or Data.is_station(main.course)) # (stations are ports)
		named = Data.planet_name(main.course) if known else ""
		d = ship.position.distance_to(target)
		if known:
			d = maxf(0.0, d - Data.planet_radius(main.course))
	else:
		var p := main.nearest_port()
		col = STATION
		if p >= 0 and p < Data.PLANETS.size():
			target = Data.planet_pos(p)
			named = Data.planet_name(p)
			d = maxf(0.0, ship.position.distance_to(target) - Data.planet_radius(p))
	var c := SCAN_C
	face.draw_arc(c, SCAN_R, 0.0, TAU, 96, Color(col, 0.3), 2.0, true)
	face.draw_arc(c, SCAN_R - 24.0, 0.0, TAU, 96, Color(col, 0.12), 2.0, true)
	if target != Vector3.INF:
		var v := target - ship.position
		var a := atan2(-v.dot(ship.forward()), v.dot(ship.right()))
		var dir := Vector2.from_angle(a)
		var side := Vector2(-dir.y, dir.x)
		var tip := c + dir * (SCAN_R + 2.0)
		var back := c + dir * (SCAN_R - 40.0)
		face.draw_colored_polygon(PackedVector2Array([tip, back + side * 22.0, c + dir * (SCAN_R - 28.0), back - side * 22.0]), col)
		face.draw_line(c + dir * 70.0, back, Color(col, 0.3), 3.0, true)
	var days := "%d" % ceili(d / maxf(run.max_speed(), 1.0) / Main.DAY_SECONDS)
	var big := 120
	var w := _font.get_string_size(days, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x
	var dw := _font.get_string_size("d", HORIZONTAL_ALIGNMENT_LEFT, -1, 54).x
	_text(Vector2(c.x - (w + dw) * 0.5, c.y + 62.0), days, big, Color(1.0, 0.88, 0.66))
	_text(Vector2(c.x - (w + dw) * 0.5 + w + 2.0, c.y + 62.0), "d", 54, Color(INK, 0.7))
	var df := Fonts.display() # (the name in the display face, the days in the text face)
	var sz := Fonts.dsize(54)
	while sz > 30 and df.get_string_size(named, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x > 280.0:
		sz -= 4
	_text(Vector2(c.x - 140.0, c.y - 62.0), named, sz, col, HORIZONTAL_ALIGNMENT_CENTER, 280.0, df)


# The war: the four factions' emblems (the card suits) in a square, each with the systems it holds, yours ringed.
func _draw_war() -> void:
	var tex := GoodsCard.atlas()
	var counts := [0, 0, 0, 0]
	for sy in Data.SYSTEMS.size():
		var f := Data.system_faction(sy)
		if f >= 0 and f < 4:
			counts[f] += 1
	var c := SCAN_C
	for f in 4:
		var cell := c + Vector2(-95.0 if f % 2 == 0 else 95.0, -80.0 if f < 2 else 62.0)
		var at := cell + Vector2(-32.0, 0.0) # (the emblem's middle; its count to its right)
		var col: Color = Data.FACTIONS[f]["col"]
		if f == main.run.side:
			face.draw_circle(at, 60.0, Color(col, 0.16))
			face.draw_arc(at, 60.0, 0.0, TAU, 48, Color(col, 0.95), 5.0, true)
		if tex != null:
			var src := Rect2(GoodsCard.emblem_rect(f))
			var e := 100.0
			face.draw_texture_rect_region(tex, Rect2(at - Vector2(e, e) * 0.5, Vector2(e, e)), src)
		_text(Vector2(cell.x + 34.0, cell.y + 24.0), "%d" % counts[f], 68, col)


# Static between screens: bright bands that thin out over SWAP.
func _draw_swap() -> void:
	if _swap <= 0.0:
		return
	var k := _swap / SWAP
	var seed_ := int(Time.get_ticks_msec() / 33)
	for i in 22:
		var h := fposmod(sin(float(seed_ * 31 + i * 17)) * 43758.5, 1.0)
		var y := 40.0 + 432.0 * fposmod(h * 7.13 + i * 0.047, 1.0)
		face.draw_rect(Rect2(40.0, y, 432.0, 3.0 + 10.0 * h), Color(INK.lerp(Color.WHITE, 0.5), 0.35 * k * h))
	face.draw_circle(SCAN_C, 250.0, Color(BG, 0.5 * k))


# Which screen is up: a dot each at the glass's foot, the one showing lit.
func _draw_dots() -> void:
	if fight:
		return
	for k in PAGES:
		var at := Vector2(256.0 + (k - (PAGES - 1) * 0.5) * 24.0, DOTS_Y)
		if k == page:
			face.draw_circle(at, 7.0, Color(1.0, 0.9, 0.7))
		else:
			face.draw_circle(at, 5.0, Color(INK, 0.35))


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
	FlightGlyphs.draw(face, FlightGlyphs.LAND, Rect2(c - Vector2(s, s) * 0.5, Vector2(s, s)),
		Color(STATION.lerp(Color.WHITE, 0.35 * minf(1.0, dock_press * 3.0)), e), FlightGlyphs.loop(_land_t, 1.4))


static var WEDGE := PackedInt32Array(range(42))


# The radar's rings and its slow sweep (a fading wedge behind the bright line).
func _sweep(c: Vector2, rad: float) -> void:
	# a slow sweep: a fading wedge behind the bright line
	var a := fmod(Time.get_ticks_msec() * 0.0015, TAU)
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	for i in 14:
		var col := Color(INK, 0.16 * (1.0 - i / 14.0))
		pts.append(c)
		pts.append(c + Vector2.from_angle(a - 0.06 * (i + 1)) * rad)
		pts.append(c + Vector2.from_angle(a - 0.06 * i) * rad)
		for n in 3:
			cols.append(col)
	_b.flush(face)
	RenderingServer.canvas_item_add_triangle_array(face.get_canvas_item(), WEDGE, pts, cols)
	_b.line(PackedVector2Array([c, c + Vector2.from_angle(a) * rad]), Color(INK, 0.7), 2.5, true)


# The radar's marks (its rings and sweep are _sweep's, drawn first).
func _scanner(c: Vector2, rad: float) -> void:
	var s := main.ship
	var fwd := s.forward()
	var right := s.right()
	var k_px := rad / RANGE
	var place := func(p: Vector3) -> Vector2:
		var rel := p - s.position
		return Vector2(rel.dot(right), -rel.dot(fwd)) * k_px
	# worlds as rings
	var me := s.position
	for i in Data.PLANETS.size():
		var pp := Data.planet_pos(i)
		var reach := RANGE + Data.planet_radius(i)
		if absf(pp.x - me.x) > reach or absf(pp.z - me.z) > reach: # (most of the map: not worth turning)
			continue
		var v: Vector2 = place.call(pp)
		var r := Data.planet_radius(i) * k_px
		if v.length() - r < rad:
			_b.arc(c + v, maxf(r, 3.0), 0.0, TAU, 32, Color(INK, 0.45), 2.0)
	# stations and gates
	if main.lanes:
		for o: Dictionary in main.lanes.outposts:
			var op: Vector3 = o["pos"]
			if absf(op.x - me.x) > RANGE or absf(op.z - me.z) > RANGE:
				continue
			var v: Vector2 = place.call(op)
			if v.length() < rad:
				_b.rect(Rect2(c + v - Vector2(6, 6), Vector2(12, 12)), STATION, false, 3.0)
	if main.gates:
		for gi in main.gates.gates.size():
			var g: Dictionary = main.gates.gates[gi]
			var v: Vector2 = place.call(g["pos"])
			if v.length() < rad and main.gates.here(gi):
				var q := c + v
				_b.line(PackedVector2Array([q + Vector2(0, -9), q + Vector2(9, 0), q + Vector2(0, 9), q + Vector2(-9, 0), q + Vector2(0, -9)]), GATE, 3.0)
				# its toll beside it (red while shut to you: turned away, or more than you carry)
				_b.flush(face)
				_text(q + Vector2(13, 10), "%d" % main.gates.toll(gi), 30, Color(1.0, 0.4, 0.32) if main.gates.is_shut(gi) else Icon.GOLD)
	# ships
	if main.lanes:
		for g: Dictionary in main.lanes.groups:
			var gp: Vector3 = g["p"]
			if absf(gp.x - me.x) > RANGE or absf(gp.z - me.z) > RANGE:
				continue
			var col := TRADER
			match String(g["kind"]):
				"convoy":
					col = CONVOY
				"patrol":
					if not (g["members"] as Array).is_empty():
						col = g["members"][0].get("col", TRADER)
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
	# derelicts near you (acd1e's Derelicts.nearby): a small dim mark breathing slowly, a cross in a ring; never told
	# apart as a trap
	var wr = null
	if main.lanes and "piracy" in main.lanes and main.lanes.piracy != null and "wrecks" in main.lanes.piracy:
		wr = main.lanes.piracy.wrecks
	if wr != null:
		var breath := 0.5 + 0.25 * sin(Time.get_ticks_msec() * 0.003)
		for w: Dictionary in wr.nearby():
			var v: Vector2 = place.call(w["pos"])
			if v.length() > rad:
				continue
			var q := c + v
			_b.arc(q, 9.0, 0.0, TAU, 16, Color(CONVOY, breath), 2.5, true)
			_b.line(PackedVector2Array([q + Vector2(-5, -5), q + Vector2(5, 5)]), Color(CONVOY, breath), 2.0, true)
			_b.line(PackedVector2Array([q + Vector2(5, -5), q + Vector2(-5, 5)]), Color(CONVOY, breath), 2.0, true)
	# the band that stole your hand (Piracy.stolen): a red mark with a small card behind it, on the rim when out of range
	var pz = main.lanes.piracy if main.lanes and "piracy" in main.lanes else null
	if pz != null and not pz.stolen.is_empty():
		var sh = pz.stolen.get("ship")
		var at: Vector3 = (sh as Node3D).position if is_instance_valid(sh) and sh is Node3D else pz.stolen_at()
		if at != Vector3.INF:
			var v: Vector2 = place.call(at)
			var pulse := 0.75 + 0.25 * sin(Time.get_ticks_msec() * 0.006)
			if v.length() > rad - 14.0:
				v = v.normalized() * (rad - 14.0)
			var q := c + v
			_b.flush(face)
			face.draw_set_transform(q + Vector2(9, -6), 0.25, Vector2.ONE * 1.4)
			face.draw_rect(Rect2(Vector2(-7, -10), Vector2(14, 20)), Color(0.95, 0.9, 0.8, 0.85))
			face.draw_rect(Rect2(Vector2(-7, -10), Vector2(14, 20)), Color(PIRATE, 0.9), false, 2.0)
			face.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			_b.circle(q, 17.0, Color(PIRATE, 0.3 * pulse))
			_b.circle(q, 11.0, Color(PIRATE, pulse))
	# the course, as an arrow on the rim
	if _goal() != Vector3.INF:
		var v: Vector2 = place.call(_goal())
		var sos := MapUI.distress_course(main) if main.course_via.is_empty() else {} # a distress signal: its beacon
		if v.length() > rad * 0.9:
			var d := v.normalized()
			var tip := c + d * (rad + 4.0)
			var n := Vector2(-d.y, d.x)
			_b.poly(PackedVector2Array([tip, tip - d * 24.0 + n * 13.0, tip - d * 24.0 - n * 13.0]),
				STATION if sos.is_empty() else MapUI.DISTRESS)
		elif not sos.is_empty():
			_b.flush(face)
			MapUI.draw_beacon(face, c + v, 16.0, clampf(float(sos.get("left", 0.0)) / maxf(float(sos.get("life", 1.0)), 0.01), 0.0, 1.0))
	# you: heading up
	_b.poly(PackedVector2Array([c + Vector2(0, -15), c + Vector2(11, 11), c + Vector2(0, 5), c + Vector2(-11, 11)]), Color.WHITE)


# Where the course leads now (the map's next gate mouth, the course world or a point), INF with no course.
func _goal() -> Vector3:
	return main.course_point() if main.has_course() else Vector3.INF


func _blip(c: Vector2, v: Vector2, rad: float, col: Color, r: float) -> void:
	if v.length() > rad:
		return
	_b.circle(c + v, r + 4.0, Color(col, 0.25))
	_b.circle(c + v, r, col)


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


# Faint scanlines, the dome's light (a soft highlight up and left, a thin bright crescent along that edge) and its
# shading (darker toward the rim, as a curved glass is).
func _glass() -> void:
	var y := 0.0
	while y < SIZE.y:
		_b.line(PackedVector2Array([Vector2(0, y), Vector2(SIZE.x, y)]), Color(0, 0, 0, 0.16), 1.5)
		y += 5.0
	var c := Vector2(256, 256)
	for k in 8: # darker toward the rim, as the glass curves away
		_b.arc(c, 250.0 - k * 8.0, 0.0, TAU, 96, Color(0, 0, 0, 0.08 + 0.045 * (7 - k)), 9.0, true)
	# the curved highlight along the upper left: a band following the rim, brightest in its middle, fading at its ends
	for k in 7:
		var w := 1.0 - absf(k - 3.0) / 3.5
		var a0 := PI * (1.02 + 0.025 * absf(k - 3.0))
		var a1 := PI * (1.48 - 0.025 * absf(k - 3.0))
		_b.arc(c, 214.0 - k * 6.0, a0, a1, 40, Color(1, 0.97, 0.9, 0.05 + 0.09 * w), 7.0, true)
	_b.arc(c, 226.0, PI * 1.1, PI * 1.4, 32, Color(1, 0.98, 0.92, 0.32), 4.0, true)
	for k in 4: # a soft glow inside the band
		_b.circle(Vector2.ZERO, 82.0 - k * 16.0, Color(1, 0.96, 0.88, 0.03 + 0.012 * k), Transform2D(-0.75, Vector2(1.0, 0.42), 0.0, c + Vector2(-100, -112)))
	# a soft reflection low on the right
	for k in 4:
		_b.arc(c, 218.0 - k * 7.0, PI * 0.12, PI * 0.36, 32, Color(0.85, 0.92, 1.0, 0.035 + 0.02 * (3 - absf(k - 1.5))), 7.0, true)
	_b.arc(c, 250.0, 0.0, TAU, 96, Color(0, 0, 0, 0.55), 12.0, true)
	_b.flush(_dome)
