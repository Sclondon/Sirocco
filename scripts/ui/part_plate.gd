class_name PartPlate
extends Control
## A ship part as a card of its own kind (the coordinator's brief, 2026-12-23: "in the tarot family but clearly another
## kind: a wide or square arcana plate with its own engraved symbol, name and one line of effect"). Wide: the kit's slot
## plate at half weight, an engraved roundel with the part's symbol at the left, its name and its line (Cards.PARTS
## "say") beside. Empty: a dim plate with an empty roundel (a free slot). The roundel alone (`draw_roundel`) stands on
## the cargo tray's rim on the trade page.
## Symbols are baked in the cards atlas (below); a charter is one seal with its faction's small emblem in it. Look
## Claude's picks.

const SYMBOLS := ["feeder", "wheel", "fence", "haggler", "collector", "charter", "berths", "broker", "mill", "reliquary",
	"mirror", "patron", "empty"]
## The baked symbols (a8452ca, 2026-12-23) are in the cards atlas: `GoodsCard.symbol_rect(name)` (white on clear, 64
## texels). The code-drawn engravings below are the stand-ins, kept for a name the atlas lacks.
const BRONZE := Color(0.93, 0.7, 0.38)
const INK := Color(1.0, 0.88, 0.62)
const SHIP_INK := Color(0.62, 0.84, 1.0) # the ship parts' symbols (Cards.PARTS "ship"), apart from the trading parts at a glance
var FONT: Font = Fonts.text() # (the line; the name in Fonts.display())

var id := "" # a Cards.PARTS id, "" for an empty slot
var skin := "desert"
var picked := false
var _bg: Panel
var _skin_was := ""


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	custom_minimum_size = Vector2(0, 128)
	_bg = Panel.new()
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg.scale = Vector2(0.5, 0.5)
	_bg.show_behind_parent = true
	add_child(_bg)
	resized.connect(func() -> void: _bg.size = size * 2.0)


func set_part(id_: String, skin_: String, picked_ := false) -> void:
	id = id_
	skin = skin_ if skin_ != "" else "desert"
	picked = picked_
	var key := "%s|%s" % [skin, picked]
	if key != _skin_was:
		_skin_was = key
		_bg.add_theme_stylebox_override("panel", Kit.box("slot_on" if picked else "slot", Color.WHITE, false, skin))
	modulate.a = 0.55 if id == "" else 1.0
	queue_redraw()


func _draw() -> void:
	var h := size.y
	var r := h * 0.36
	var c := Vector2(18.0 + r, h * 0.5)
	draw_roundel(self, id, c, r, 1.0)
	if id == "":
		return
	var row: Dictionary = Cards.PARTS[id]
	var x := c.x + r + 18.0
	var w := size.x - x - 16.0
	draw_string(Fonts.display(), Vector2(x, h * 0.4), String(row.name), HORIZONTAL_ALIGNMENT_LEFT, w, Fonts.dsize(40), INK)
	_wrap(String(row.say), Vector2(x, h * 0.4 + 36.0), w, 32, Color(0.86, 0.8, 0.7))


func _wrap(t: String, at: Vector2, w: float, fs: int, col: Color) -> void:
	var line := ""
	var y := at.y
	for word in t.split(" "):
		var next := word if line == "" else line + " " + word
		if FONT.get_string_size(next, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > w and line != "":
			draw_string(FONT, Vector2(at.x, y), line, HORIZONTAL_ALIGNMENT_LEFT, w, fs, col)
			y += fs * 0.95
			line = word
		else:
			line = next
	draw_string(FONT, Vector2(at.x, y), line, HORIZONTAL_ALIGNMENT_LEFT, w, fs, col)


## The part's engraved roundel on any canvas item: dark glass in a bronze ring, the symbol in ink. `lit` 0..1 brightens
## it (a part adding to a sale on the trade page).
static func draw_roundel(ci: CanvasItem, pid: String, c: Vector2, r: float, alpha := 1.0, lit := 0.0) -> void:
	var ring := BRONZE.lerp(Color(1, 0.95, 0.8), lit)
	ring.a = alpha
	if lit > 0.0:
		ci.draw_circle(c, r * (1.0 + 0.3 * lit), Color(1.0, 0.7, 0.35, 0.4 * lit * alpha), true, -1.0, true)
	ci.draw_circle(c, r, Color(0.03, 0.03, 0.06, 0.85 * alpha), true, -1.0, true)
	ci.draw_arc(c, r - 1.5, 0.0, TAU, 48, ring, maxf(2.0, r * 0.07), true)
	ci.draw_arc(c, r * 0.82, 0.0, TAU, 48, Color(ring, 0.35 * alpha), 1.5, true)
	var ink := SHIP_INK.lerp(Color.WHITE, lit * 0.3) if pid.begins_with("s_") else INK.lerp(Color.WHITE, lit)
	ink.a = alpha
	draw_symbol(ci, pid, c, r * 0.62, ink)


## The symbol alone, centred on c, about 2s across.
static func draw_symbol(ci: CanvasItem, pid: String, c: Vector2, s: float, col: Color) -> void:
	var w := maxf(2.0, s * 0.11)
	var tex := GoodsCard.atlas()
	var key := "charter" if pid.begins_with("charter_") else (pid if pid != "" else "empty")
	var at := GoodsCard.symbol_rect(key)
	if at.size.x > 0 and tex != null:
		var box := Rect2(c - Vector2(s, s), Vector2(s, s) * 2.0)
		ci.draw_texture_rect_region(tex, box, at, col)
		if key == "charter": # the faction's emblem, in its own colour, in the seal
			var e := GoodsCard.CHARTER_EMB
			ci.draw_texture_rect_region(tex, Rect2(box.position + box.size * e.position, box.size * e.size),
					GoodsCard.emblem_small_rect(int(pid.substr(8))), Color(1, 1, 1, col.a))
		return
	match key:
		"charter":
			if tex != null:
				var k := int(pid.substr(8))
				ci.draw_texture_rect_region(tex, Rect2(c - Vector2(s, s) * 0.9, Vector2(s, s) * 1.8), GoodsCard.emblem_rect(k), Color(1, 1, 1, col.a))
		"feeder": # a vial with a flame over it
			ci.draw_rect(Rect2(c + Vector2(-s * 0.3, -s * 0.1), Vector2(s * 0.6, s * 0.95)), col, false, w)
			ci.draw_line(c + Vector2(-s * 0.42, -s * 0.1), c + Vector2(s * 0.42, -s * 0.1), col, w, true)
			ci.draw_polyline(PackedVector2Array([c + Vector2(-s * 0.22, -s * 0.3), c + Vector2(-s * 0.05, -s * 0.95),
				c + Vector2(0.05 * s, -s * 0.55), c + Vector2(s * 0.22, -s * 0.8), c + Vector2(s * 0.2, -s * 0.3)]), col, w, true)
		"wheel": # a wheel of six spokes
			ci.draw_arc(c, s * 0.9, 0.0, TAU, 40, col, w, true)
			ci.draw_arc(c, s * 0.25, 0.0, TAU, 20, col, w, true)
			for k in 6:
				var d := Vector2.from_angle(k * TAU / 6.0)
				ci.draw_line(c + d * s * 0.25, c + d * s * 0.9, col, w, true)
		"fence": # a shield over a coin
			ci.draw_polyline(PackedVector2Array([c + Vector2(-s * 0.75, -s * 0.85), c + Vector2(s * 0.75, -s * 0.85),
				c + Vector2(s * 0.7, s * 0.1), c + Vector2(0, s * 0.95), c + Vector2(-s * 0.7, s * 0.1),
				c + Vector2(-s * 0.75, -s * 0.85)]), col, w, true)
			ci.draw_arc(c + Vector2(0, -s * 0.1), s * 0.3, 0.0, TAU, 24, col, w, true)
		"haggler": # balance scales
			ci.draw_line(c + Vector2(0, -s * 0.9), c + Vector2(0, s * 0.8), col, w, true)
			ci.draw_line(c + Vector2(-s * 0.85, -s * 0.6), c + Vector2(s * 0.85, -s * 0.6), col, w, true)
			ci.draw_line(c + Vector2(-s * 0.5, s * 0.8), c + Vector2(s * 0.5, s * 0.8), col, w, true)
			for sx: float in [-1.0, 1.0]:
				var top := c + Vector2(sx * s * 0.75, -s * 0.6)
				ci.draw_line(top, top + Vector2(-s * 0.25, s * 0.6), col, w * 0.7, true)
				ci.draw_line(top, top + Vector2(s * 0.25, s * 0.6), col, w * 0.7, true)
				ci.draw_arc(top + Vector2(0, s * 0.6), s * 0.27, 0.0, PI, 12, col, w, true)
		"collector": # three cards fanned
			for k in 3:
				var xf := Transform2D((k - 1) * 0.35, c + Vector2(0, s * 0.25))
				var pts := PackedVector2Array([Vector2(-s * 0.32, -s), Vector2(s * 0.32, -s), Vector2(s * 0.32, 0.05 * s),
					Vector2(-s * 0.32, 0.05 * s), Vector2(-s * 0.32, -s)])
				ci.draw_colored_polygon(xf * pts.slice(0, 4), Color(0.03, 0.03, 0.06, col.a))
				ci.draw_polyline(xf * pts, col, w, true)
		"berths": # three open berths
			for k in 3:
				var x := (k - 1) * s * 0.62
				ci.draw_polyline(PackedVector2Array([c + Vector2(x - s * 0.24, -s * 0.5), c + Vector2(x - s * 0.24, s * 0.5),
					c + Vector2(x + s * 0.24, s * 0.5), c + Vector2(x + s * 0.24, -s * 0.5)]), col, w, true)
			ci.draw_line(c + Vector2(-s * 0.95, s * 0.75), c + Vector2(s * 0.95, s * 0.75), col, w, true)
		"broker": # two arrows trading places
			for sy: float in [-1.0, 1.0]:
				var a := c + Vector2(-s * 0.85 * sy, sy * s * 0.35)
				var b := c + Vector2(s * 0.85 * sy, sy * s * 0.35)
				ci.draw_line(a, b, col, w, true)
				ci.draw_line(b, b + Vector2(-s * 0.3 * sy, -s * 0.25), col, w, true)
				ci.draw_line(b, b + Vector2(-s * 0.3 * sy, s * 0.25), col, w, true)
		"mill": # a millstone
			ci.draw_arc(c, s * 0.9, 0.0, TAU, 40, col, w, true)
			ci.draw_arc(c, s * 0.22, 0.0, TAU, 20, col, w, true)
			for k in 8:
				var d := Vector2.from_angle(k * TAU / 8.0 + 0.2)
				ci.draw_line(c + d * s * 0.3, c + d.rotated(0.35) * s * 0.85, col, w * 0.8, true)
		"reliquary": # an arch with an eye in it
			ci.draw_arc(c + Vector2(0, -s * 0.2), s * 0.6, PI, TAU, 20, col, w, true)
			ci.draw_line(c + Vector2(-s * 0.6, -s * 0.2), c + Vector2(-s * 0.6, s * 0.85), col, w, true)
			ci.draw_line(c + Vector2(s * 0.6, -s * 0.2), c + Vector2(s * 0.6, s * 0.85), col, w, true)
			ci.draw_line(c + Vector2(-s * 0.85, s * 0.85), c + Vector2(s * 0.85, s * 0.85), col, w, true)
			ci.draw_arc(c + Vector2(0, s * 0.2), s * 0.32, PI * 1.15, PI * 1.85, 12, col, w, true)
			ci.draw_arc(c + Vector2(0, -s * 0.18), s * 0.32, PI * 0.15, PI * 0.85, 12, col, w, true)
			ci.draw_circle(c + Vector2(0, s * 0.01), s * 0.1, col, true, -1.0, true)
		"mirror": # two triangles mirrored across a line
			ci.draw_line(c + Vector2(0, -s * 0.95), c + Vector2(0, s * 0.95), col, w, true)
			for sx: float in [-1.0, 1.0]:
				ci.draw_polyline(PackedVector2Array([c + Vector2(sx * s * 0.18, -s * 0.6), c + Vector2(sx * s * 0.85, s * 0.6),
					c + Vector2(sx * s * 0.18, s * 0.6), c + Vector2(sx * s * 0.18, -s * 0.6)]), col, w, true)
		"patron": # a crown over a spiral (the ear of the great)
			var pts := PackedVector2Array()
			for k in 40:
				var t := k / 39.0
				pts.append(c + Vector2(0, s * 0.3) + Vector2.from_angle(t * TAU * 1.6) * s * (0.08 + 0.5 * t))
			ci.draw_polyline(pts, col, w, true)
			ci.draw_polyline(PackedVector2Array([c + Vector2(-s * 0.6, -s * 0.45), c + Vector2(-s * 0.6, -s * 0.95),
				c + Vector2(-s * 0.3, -s * 0.7), c + Vector2(0, -s * 1.0), c + Vector2(s * 0.3, -s * 0.7),
				c + Vector2(s * 0.6, -s * 0.95), c + Vector2(s * 0.6, -s * 0.45), c + Vector2(-s * 0.6, -s * 0.45)]), col, w, true)
		# the special parts (2026-12-26), drawn in code (the baked symbols' atlas has no room)
		"ledger": # an open book with rising lines
			ci.draw_polyline(PackedVector2Array([c + Vector2(0, -s * 0.55), c + Vector2(-s * 0.9, -s * 0.75), c + Vector2(-s * 0.9, s * 0.6),
				c + Vector2(0, s * 0.8), c + Vector2(s * 0.9, s * 0.6), c + Vector2(s * 0.9, -s * 0.75), c + Vector2(0, -s * 0.55), c + Vector2(0, s * 0.8)]), col, w, true)
			for k in 3:
				ci.draw_line(c + Vector2(s * (0.24 + 0.22 * k), s * 0.45), c + Vector2(s * (0.24 + 0.22 * k), s * (0.2 - 0.27 * k)), col, w, true)
		"streak": # a chain of three links
			for k in 3:
				ci.draw_arc(c + Vector2((k - 1) * s * 0.55, (1 - k) * s * 0.3), s * 0.36, 0.0, TAU, 28, col, w * 1.2, true)
		"furnace": # an arched mouth with a flame
			ci.draw_arc(c + Vector2(0, -s * 0.05), s * 0.82, PI, TAU, 28, col, w, true)
			ci.draw_polyline(PackedVector2Array([c + Vector2(-s * 0.82, -s * 0.05), c + Vector2(-s * 0.82, s * 0.8), c + Vector2(s * 0.82, s * 0.8),
				c + Vector2(s * 0.82, -s * 0.05)]), col, w, true)
			ci.draw_polyline(PackedVector2Array([c + Vector2(-s * 0.35, s * 0.8), c + Vector2(-s * 0.42, s * 0.25), c + Vector2(-s * 0.12, s * 0.42),
				c + Vector2(s * 0.05, -s * 0.45), c + Vector2(s * 0.24, s * 0.3), c + Vector2(s * 0.42, s * 0.1), c + Vector2(s * 0.35, s * 0.8)]), col, w, true)
		"ballast": # a weight on a ring
			ci.draw_arc(c + Vector2(0, -s * 0.6), s * 0.27, 0.0, TAU, 24, col, w, true)
			ci.draw_polyline(PackedVector2Array([c + Vector2(-s * 0.4, -s * 0.3), c + Vector2(s * 0.4, -s * 0.3), c + Vector2(s * 0.85, s * 0.8),
				c + Vector2(-s * 0.85, s * 0.8), c + Vector2(-s * 0.4, -s * 0.3)]), col, w, true)
		"trio": # a key with three teeth
			ci.draw_arc(c + Vector2(-s * 0.55, 0), s * 0.36, 0.0, TAU, 28, col, w, true)
			ci.draw_line(c + Vector2(-s * 0.19, 0), c + Vector2(s * 0.95, 0), col, w, true)
			for k in 3:
				ci.draw_line(c + Vector2(s * (0.36 + 0.28 * k), 0), c + Vector2(s * (0.36 + 0.28 * k), s * 0.42), col, w, true)
		"hoard": # a vault door
			ci.draw_rect(Rect2(c - Vector2(s, s) * 0.85, Vector2(s, s) * 1.7), col, false, w)
			ci.draw_arc(c, s * 0.45, 0.0, TAU, 32, col, w, true)
			for k in 4:
				var d := Vector2.from_angle(k * PI * 0.5 + PI * 0.25)
				ci.draw_line(c + d * s * 0.2, c + d * s * 0.68, col, w, true)
		"finisher": # a brush stroke over a card
			ci.draw_rect(Rect2(c + Vector2(-s * 0.7, -s * 0.85), Vector2(s * 1.0, s * 1.7)), col, false, w)
			ci.draw_line(c + Vector2(-s * 0.35, s * 0.4), c + Vector2(s * 0.9, -s * 0.75), col, w * 2.4, true)
		"gap": # a bridge over a gap
			ci.draw_arc(c + Vector2(0, s * 0.45), s * 0.7, PI, TAU, 28, col, w, true)
			ci.draw_line(c + Vector2(-s * 0.95, -s * 0.4), c + Vector2(s * 0.95, -s * 0.4), col, w, true)
			for sx: float in [-1.0, 1.0]:
				ci.draw_line(c + Vector2(sx * s * 0.95, s * 0.45), c + Vector2(sx * s * 0.6, s * 0.45), col, w * 1.6, true)
		"relay": # a dish passing it on to the right
			ci.draw_arc(c + Vector2(-s * 0.4, 0), s * 0.42, 0.0, TAU, 28, col, w, true)
			ci.draw_circle(c + Vector2(-s * 0.4, 0), s * 0.14, col, true, -1.0, true)
			for k in 2:
				ci.draw_arc(c + Vector2(-s * 0.4, 0), s * (0.8 + 0.4 * k), -PI * 0.22, PI * 0.22, 14, col, w, true)
		"shill": # two hands of cards meeting
			for sx: float in [-1.0, 1.0]:
				ci.draw_rect(Rect2(c + Vector2(sx * s * 0.42 - s * 0.34, -s * 0.6 + sx * s * 0.12), Vector2(s * 0.68, s * 1.1)), col, false, w)
			ci.draw_circle(c, s * 0.2, col, true, -1.0, true)
		"s_shield", "s_shield2":
			_shape(ci, [[-0.7, -0.75], [0.7, -0.75], [0.65, 0.1], [0, 0.9], [-0.65, 0.1], [-0.7, -0.75]], c, s, col, w)
			if key.ends_with("2"):
				_shape(ci, [[-0.36, -0.42], [0.36, -0.42], [0.33, 0.04], [0, 0.46], [-0.33, 0.04], [-0.36, -0.42]], c, s, col, w)
		"s_guns", "s_guns2": # barrels, a muzzle band on each
			for x: float in ([-0.55, 0.0, 0.55] if key.ends_with("2") else [-0.32, 0.32]):
				_shape(ci, [[x - 0.17, 0.8], [x - 0.17, -0.8], [x + 0.17, -0.8], [x + 0.17, 0.8], [x - 0.17, 0.8]], c, s, col, w)
				_shape(ci, [[x - 0.17, -0.45], [x + 0.17, -0.45]], c, s, col, w)
		"s_engine", "s_engine2": # a nozzle and its flame
			_shape(ci, [[-0.35, -0.85], [0.35, -0.85], [0.6, -0.15], [-0.6, -0.15], [-0.35, -0.85]], c, s, col, w)
			_shape(ci, [[-0.32, 0.1], [0, 0.9], [0.32, 0.1]], c, s, col, w)
			if key.ends_with("2"):
				_shape(ci, [[-0.75, 0.1], [-0.6, 0.6], [-0.42, 0.45]], c, s, col, w)
				_shape(ci, [[0.75, 0.1], [0.6, 0.6], [0.42, 0.45]], c, s, col, w)
		"s_hold": # a card in an open hold
			_shape(ci, [[-0.85, -0.05], [-0.85, 0.8], [0.85, 0.8], [0.85, -0.05]], c, s, col, w)
			_shape(ci, [[-0.38, 0.5], [-0.38, -0.85], [0.38, -0.85], [0.38, 0.5], [-0.38, 0.5]], c, s, col, w)
		"s_tank": # a round tank, half full
			ci.draw_arc(c, s * 0.8, 0.0, TAU, 40, col, w, true)
			ci.draw_arc(c, s * 0.42, 0.25, PI - 0.25, 20, col, w * 2.6, true)
			_shape(ci, [[-0.78, 0.02], [0.78, 0.02]], c, s, col, w)
		_: # an empty slot: a dashed ring
			for k in 12:
				var a0 := k * TAU / 12.0
				ci.draw_arc(c, s * 0.75, a0, a0 + TAU / 24.0, 4, Color(col, col.a * 0.6), w, true)


static func _shape(ci: CanvasItem, pts: Array, c: Vector2, s: float, col: Color, w: float) -> void:
	var out := PackedVector2Array()
	for q: Array in pts:
		out.append(c + Vector2(q[0], q[1]) * s)
	ci.draw_polyline(out, col, w, true)
