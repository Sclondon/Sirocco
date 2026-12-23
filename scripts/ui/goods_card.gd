class_name GoodsCard
extends Control
## A goods card on the trade screen, after a tarot card (the user, 2026-12-22: "The item cards need to look more like
## space tarot cards"): a deep night ground, a fine double border with worked corners, an arched window where the
## good's turning model stands (drawn over it by the trade screen's HoloStage: `window_rect()`), an engraved scene
## behind the model that is the good's own, a name plate at the foot, the price under it, an eye at the head. All art
## is ONE baked picture, assets/ui/cards/cards.png (tools/bake_cards.gd); names, prices and counts are drawn here in
## the game's font. The metal lines take the world's colour (`metal`: sand gold, icy silver, steel, green-gold).
##   set good (or kind), state, metal, price, price_color, count (0 hides), moved (0 hides), then place the model in
##   window_rect() (model_spot)
## As a playing card (the user, 2026-12-23: "A 2 is a low value common commodity, higher are rarer like gold or
## relics"): each rank is one good (RANK_GOODS, 2 Water ... A Relics), the suit is the faction it comes from
## (one of four houses, SUITS) and colours the whole card (its metal, small jewels, the emblem under the rank); the frame
## grows richer by rank (plain 2-9, more at 10, courts J Q K with a crown over the head, the Ace grandest). `deal()`
## sets all of it.

enum { NORMAL, PENDING, DRAGGED, SHORT }

const PATH := "res://assets/ui/cards/cards.png"
const FONT := preload("res://assets/fonts/Rajdhani-Bold.ttf")
## Atlas layout, texels (1024 x 1176). One card is 216 x 360: 2x a 108 px card on a 390-wide phone.
const ATLAS := Vector2i(1024, 1176)
const CARD := Vector2i(216, 360)
const LINES := Rect2i(0, 0, 216, 360) # the engraved frame, plain (white: tinted by `metal`)
const GROUND := Rect2i(216, 0, 216, 360) # the dark card itself
const FRAME_TEN := Rect2i(432, 0, 216, 360) # a second inner border, beads, plate stars
const FRAME_ACE := Rect2i(648, 0, 216, 360) # the court frame and more: rays round the arch, heavy border, corner fans
const FRAME_COURT := Rect2i(0, 360, 216, 360) # the ten's and a pointed canopy over the arch, pillars, no head eye
const GLOW := Rect2i(864, 0, 108, 180) # the frame's lines blurred, covering GLOW_K x the card
const GLOW_K := 1.2
const CROWN := Vector2i(80, 56) # the head pieces of J, Q, K, A, over the card's top (CROWN_AT)
const CROWN_AT := [Vector2i(864, 184), Vector2i(944, 184), Vector2i(864, 244), Vector2i(944, 244)]
const CROWN_ON := Rect2(0.29, -0.07, 0.42, 0.177) # where a crown sits on the card (it rises past the top edge)
const SCENE := Vector2i(184, 228) # one good's scene, stretched over the window
## Scenes by good name; a good not listed shows the window's plain night.
const SCENES := ["Water", "Spice", "Ore", "Silk", "Parts", "Glass", "Relics", "Rose", "Azure", "Joker", "Salt",
		"Grain", "Medicine", "Gold"]
## Playing-card suits (2026-12-23: "The suit should instead be the faction, maybe lets make only 4 factions"): four
## houses and the joker. THE ONE TABLE to change them: a suit's name, its frame metal and its jewels' accent here,
## its emblem in tools/bake_cards.gd `_emblem` (by the same index), then rebake. Emblems from DESIGN.md's houses.
enum { SUIT_A, SUIT_B, SUIT_C, SUIT_D, SUIT_JOKER }
const SUIT_COUNT := 5
const SUITS := [
	{"name": "Ossuren", "metal": Color(1.0, 0.86, 0.6), "accent": Color(1.0, 0.72, 0.25)}, # warm bone and gold: a rib arch over a star
	{"name": "Vael", "metal": Color(0.78, 0.95, 0.95), "accent": Color(0.2, 0.9, 0.82)}, # sea teal and silver: a drop in a ring
	{"name": "Karst", "metal": Color(0.7, 0.72, 0.76), "accent": Color(1.0, 0.45, 0.12)}, # black steel, hazard orange: an anvil
	{"name": "Nacre", "metal": Color(1.0, 0.9, 0.92), "accent": Color(1.0, 0.5, 0.45)}, # mother-of-pearl, coral, sea green: a shell
	{"name": "Joker", "metal": Color(1.0, 0.76, 0.66), "accent": Color(1.0, 0.24, 0.3)}, # contraband
]
const EMBLEM_SIZE := 64
const EMBLEM_AT := Vector2i(952, 360) # a column, one every 68 texels down
const RANKS := ["", "", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K", "A"] # by rank 2-14
const RANK_GOODS := {2: "Water", 3: "Salt", 4: "Ore", 5: "Grain", 6: "Glass", 7: "Parts", 8: "Silk", 9: "Medicine",
		10: "Gold", 11: "Spice", 12: "Rose", 13: "Azure", 14: "Relics"}
const RANK_AT := Rect2(0.025, 0.015, 0.25, 0.3) # top left (inside the left 30%: what shows in a fanned hand)
## Where things sit, as fractions of the card (agreed with the trade screen)
const WIN := Rect2(0.08, 0.07, 0.84, 0.63) # the picture window (an arch)
const PLATE := Rect2(0.09, 0.72, 0.82, 0.14) # the name plate
const PRICE := Rect2(0.0, 0.86, 1.0, 0.11)
const COUNT := Rect2(0.04, 0.02, 0.26, 0.10) # top left: how many you hold
const MOVED := Rect2(0.70, 0.02, 0.26, 0.10) # top right: how many are in the deal
const GOLD := Color(1.0, 0.8, 0.5) # the desert's metal; glass worlds Color(0.8, 0.9, 1.0), iron Color(0.78, 0.8, 0.84)
const TEAL := Color(0.45, 0.97, 0.87)
## The frame's jewels (card texels): the four corner lozenges, the keystone, the plate's ends; lit in the suit's accent
const JEWELS := [[Vector2(11, 11), 3.4], [Vector2(205, 11), 3.4], [Vector2(205, 349), 3.4], [Vector2(11, 349), 3.4],
		[Vector2(108, 20.5), 2.6], [Vector2(25, 284.4), 2.4], [Vector2(191, 284.4), 2.4]]

var good := 0:
	set(v):
		good = v
		queue_redraw()
var kind := "": # the good by name (Data.GOODS row or one of RANK_GOODS); "" = Data.GOODS[good]
	set(v):
		kind = v
		queue_redraw()
var state := NORMAL:
	set(v):
		state = v
		queue_redraw()
var metal := GOLD:
	set(v):
		metal = v
		queue_redraw()
var accent := Color(0, 0, 0, 0): # the jewels' colour (none while clear)
	set(v):
		accent = v
		queue_redraw()
var price := 0:
	set(v):
		price = v
		queue_redraw()
var price_color := Color(1, 0.96, 0.9):
	set(v):
		price_color = v
		queue_redraw()
var count := 0:
	set(v):
		count = v
		queue_redraw()
var moved := 0:
	set(v):
		moved = v
		queue_redraw()
## As a playing card: rank 2-14 (11 J, 12 Q, 13 K, 14 A; 0 = not a playing card, the count badge instead) and suit
## (SUIT_*; SUIT_JOKER draws the joker's scene and the name `title`).
var rank := 0:
	set(v):
		rank = v
		queue_redraw()
var suit := -1:
	set(v):
		suit = v
		queue_redraw()
var title := "": # a name in place of the good's (the joker's "Contraband")
	set(v):
		title = v
		queue_redraw()

static var _tex: Texture2D
static var _badge: StyleBoxFlat


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


## Make this a playing card: suit and rank pick the good, the metal, the jewels and the frame. A joker is
## deal(SUIT_JOKER, 0): contraband.
func deal(s: int, r: int) -> void:
	suit = s
	rank = r
	kind = "" if s == SUIT_JOKER else String(RANK_GOODS.get(r, ""))
	title = "Contraband" if s == SUIT_JOKER else ""
	if s >= 0 and s < SUIT_COUNT:
		metal = SUITS[s].metal
		accent = SUITS[s].accent


## The good's name as shown and as its model and scene are found by.
func good_name() -> String:
	if kind != "":
		return kind
	if suit == SUIT_JOKER:
		return "Joker"
	return String(Data.GOODS[good].name) if good >= 0 and good < Data.GOODS.size() else "Cargo"


## The model's file name (assets/models/goods/<name>.glb), the crate for a good without one.
func model_name() -> String:
	var n := good_name().to_lower()
	return n if ResourceLoader.exists("res://assets/models/goods/%s.glb" % n) else "crate"


## The picture window in this card's own coordinates: stand the good's model in it.
func window_rect() -> Rect2:
	return Rect2(size * WIN.position, size * WIN.size)


## Where to stand this card's hologram, for `HoloStage.place(i, card.position + spot[0], spot[1])` (g: a
## Data.GOODS index, used only when the card has no `kind`; -1 = the card's own good).
## Each model is fitted by its own size (read from its glb once): its foot near the window's floor, at most
## MODEL_TALL of the window high and MODEL_WIDE of it across while it turns, so tall ones (Relics, Glass) stand
## lower than the scene's sky and its eye or sun stays in view.
const MODEL_FOOT := 0.9 # foot, down the window
const MODEL_TALL := 0.5
const MODEL_WIDE := 0.8
const MODEL_MAX := 0.62 # HoloStage size, in window heights, never larger than this
static var _model_box := {}


func model_spot(g := -1) -> Array:
	var w := window_rect()
	var n := model_name()
	if kind == "" and suit != SUIT_JOKER and g >= 0 and g < Data.GOODS.size():
		n = String(Data.GOODS[g].name).to_lower()
	var b := model_box_named(n)
	var drawn := 0.85 # HoloStage draws a model `size` x 0.85 world units per unit
	var s := w.size.y * MODEL_MAX
	s = minf(s, w.size.y * MODEL_TALL / (drawn * maxf(b.y, 0.1)))
	s = minf(s, w.size.x * MODEL_WIDE / (drawn * maxf(Vector2(b.x, b.z).length(), 0.1)))
	var foot := w.position.y + w.size.y * MODEL_FOOT
	return [Vector2(w.get_center().x, foot - s * 0.42), s] # HoloStage stands the foot 0.42 x size under the centre


## A good's model size (width, height, depth) in its own units, by Data.GOODS index.
static func model_box(g: int) -> Vector3:
	return model_box_named(String(Data.GOODS[g].name).to_lower() if g >= 0 and g < Data.GOODS.size() else "crate")


static func model_box_named(n: String) -> Vector3:
	if _model_box.has(n):
		return _model_box[n]
	var path := "res://assets/models/goods/%s.glb" % n
	if not ResourceLoader.exists(path):
		path = "res://assets/models/goods/crate.glb"
	var root: Node3D = (load(path) as PackedScene).instantiate()
	var box := AABB()
	var first := true
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var t := Transform3D()
		var p: Node = mi
		while p != root and p != null:
			t = (p as Node3D).transform * t
			p = p.get_parent()
		box = (t * mi.get_aabb()) if first else box.merge(t * mi.get_aabb())
		first = false
	root.free()
	_model_box[n] = box.size
	return box.size


static func atlas() -> Texture2D:
	if _tex == null and ResourceLoader.exists(PATH):
		var img: Image = (load(PATH) as Image).duplicate()
		img.generate_mipmaps()
		_tex = ImageTexture.create_from_image(img)
	return _tex


## Scene slot k's place: four beside the court frame, then two rows of five.
static func scene_rect(slot: int) -> Rect2i:
	if slot < 4:
		return Rect2i(216 + slot * SCENE.x, 360, SCENE.x, SCENE.y)
	var k := slot - 4
	return Rect2i((k % 5) * SCENE.x, 720 + (k / 5) * SCENE.y, SCENE.x, SCENE.y)


static func emblem_rect(k: int) -> Rect2i:
	return Rect2i(EMBLEM_AT + Vector2i(0, k * (EMBLEM_SIZE + 4)), Vector2i(EMBLEM_SIZE, EMBLEM_SIZE))


static func crown_rect(k: int) -> Rect2i:
	return Rect2i(CROWN_AT[k], CROWN)


## The frame for a rank: plain 2-9, the ten's, the courts', the Ace's.
func frame_rect() -> Rect2i:
	if rank == 14:
		return FRAME_ACE
	if rank >= 11:
		return FRAME_COURT
	if rank == 10 or suit == SUIT_JOKER:
		return FRAME_TEN
	return LINES


func _draw() -> void:
	var tex := atlas()
	if tex == null:
		return
	var s := size
	var lit := state == PENDING or state == DRAGGED
	var dim := Color(0.5, 0.5, 0.55) if state == SHORT else Color.WHITE
	if state == DRAGGED: # lifted: a little bigger and tilted about its middle
		draw_set_transform_matrix(Transform2D(deg_to_rad(-4.0), Vector2.ONE * 1.06, 0.0, s * 0.5) * Transform2D(0.0, -s * 0.5))
	if lit:
		var g := Color(metal.r, metal.g, metal.b, 0.95 if state == DRAGGED else 0.75)
		draw_texture_rect_region(tex, Rect2(-s * (GLOW_K - 1.0) * 0.5, s * GLOW_K), GLOW, g)
	draw_texture_rect_region(tex, Rect2(Vector2.ZERO, s), GROUND, Color.WHITE)
	var sc := Color.WHITE.lerp(metal, 0.45) * dim
	if lit:
		sc = sc * 1.2
	sc.a = 1.0
	var slot := SCENES.find(good_name())
	if slot >= 0:
		draw_texture_rect_region(tex, window_rect(), scene_rect(slot), sc)
	var lc := metal * dim * (1.45 if lit else 1.0)
	lc.a = 1.0
	draw_texture_rect_region(tex, Rect2(Vector2.ZERO, s), frame_rect(), lc)
	if rank >= 11:
		draw_texture_rect_region(tex, Rect2(s * CROWN_ON.position, s * CROWN_ON.size), crown_rect(rank - 11), lc)
	_jewels(s, dim)
	_text(s, dim)


## Small lozenges of the suit's colour on the frame's corners, keystone and plate ends (and the crown's heart).
func _jewels(s: Vector2, dim: Color) -> void:
	if accent.a <= 0.0:
		return
	var k := s / Vector2(CARD)
	var col := accent * dim
	col.a = 1.0
	var list: Array = JEWELS.duplicate()
	if rank >= 11:
		list.remove_at(4) # the keystone is under the crown; the crown has its own
		list.append([Vector2(108, CARD.y * (CROWN_ON.position.y + CROWN_ON.size.y * 0.62)), 4.2])
	for j: Array in list:
		var c: Vector2 = j[0] * k
		var r: float = j[1] * k.x
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r * 1.3), c + Vector2(r, 0), c + Vector2(0, r * 1.3), c + Vector2(-r, 0)]), col)


func _text(s: Vector2, dim: Color) -> void:
	var row: Dictionary = Data.GOODS[good] if kind == "" and good >= 0 and good < Data.GOODS.size() else {}
	var fs := maxi(12, roundi(s.y * 0.1))
	var name := title if title != "" else good_name()
	# the spice grade as small lozenges after the name (not on playing cards: the rank says it)
	var grade := 0 if title != "" or rank > 0 else int(row.get("grade", 0))
	var ink := metal.lightened(0.6) * dim
	ink.a = 1.0
	var shade := Color(0.01, 0.015, 0.04, 0.85)
	# the name, shrunk to fit the plate
	var room := s.x * PLATE.size.x * 0.84
	var pip := fs * 0.2
	var w := FONT.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var extra := grade * pip * 2.6 + (pip if grade > 0 else 0.0)
	while fs > 10 and w + extra > room:
		fs -= 1
		pip = fs * 0.2
		w = FONT.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		extra = grade * pip * 2.6 + (pip if grade > 0 else 0.0)
	var cy := s.y * (PLATE.position.y + PLATE.size.y * 0.5)
	var x0 := (s.x - w - extra) * 0.5
	var base := cy + (FONT.get_ascent(fs) - FONT.get_descent(fs)) * 0.5 - fs * 0.06
	draw_string_outline(FONT, Vector2(x0, base), name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, maxi(2, fs / 8), shade)
	draw_string(FONT, Vector2(x0, base), name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)
	for k in grade:
		var c := Vector2(x0 + w + pip * 1.9 + k * pip * 2.6, cy)
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, -pip * 1.3), c + Vector2(pip, 0), c + Vector2(0, pip * 1.3), c + Vector2(-pip, 0)]), ink)
	# the price: a coin and the number
	var pf := maxi(11, roundi(fs * 0.95))
	var pt := str(price)
	var pw := FONT.get_string_size(pt, HORIZONTAL_ALIGNMENT_LEFT, -1, pf).x
	var r := pf * 0.26
	var py := s.y * (PRICE.position.y + PRICE.size.y * 0.5)
	var px := (s.x - pw - r * 2.6) * 0.5
	var coin := Color(1.0, 0.78, 0.35) * dim
	coin.a = 1.0
	draw_circle(Vector2(px + r, py), r, coin, true, -1.0, true)
	draw_circle(Vector2(px + r, py), r * 0.55, Color(0.35, 0.22, 0.08), false, maxf(1.0, r * 0.22), true)
	var pc := price_color * dim
	pc.a = 1.0
	var pb := py + (FONT.get_ascent(pf) - FONT.get_descent(pf)) * 0.5 - pf * 0.06
	draw_string_outline(FONT, Vector2(px + r * 2.6, pb), pt, HORIZONTAL_ALIGNMENT_LEFT, -1, pf, maxi(2, pf / 8), shade)
	draw_string(FONT, Vector2(px + r * 2.6, pb), pt, HORIZONTAL_ALIGNMENT_LEFT, -1, pf, pc)
	if rank > 0 or suit == SUIT_JOKER:
		_rank(s, ink, shade, dim)
	elif count > 0:
		_badge_at(Rect2(s * COUNT.position, s * COUNT.size), str(count), ink, fs)
	if moved != 0:
		_badge_at(Rect2(s * MOVED.position, s * MOVED.size), ("+%d" if moved > 0 else "%d") % moved, TEAL, fs)


## The rank top left, as on a playing card, its suit's emblem under it, on a soft dark pool so both read over the
## frame's corner work; all inside the left 30% of the card, the strip a fanned hand shows. A joker has no rank: its
## emblem alone.
func _rank(s: Vector2, ink: Color, shade: Color, dim: Color) -> void:
	var r := Rect2(s * RANK_AT.position, Vector2(s.x * RANK_AT.size.x, s.y * RANK_AT.size.y))
	var cx := r.get_center().x
	var pool := Color(0.01, 0.012, 0.03, 0.8)
	draw_circle(Vector2(cx, r.position.y + r.size.y * 0.45), r.size.x * 0.66, Color(pool, 0.35), true, -1.0, true)
	draw_circle(Vector2(cx, r.position.y + r.size.y * 0.45), r.size.x * 0.52, Color(pool, 0.55), true, -1.0, true)
	var t: String = RANKS[rank] if rank >= 2 and rank < RANKS.size() else ""
	var fs := maxi(12, roundi(s.y * (0.165 if t.length() < 2 else 0.135)))
	var base := r.position.y + FONT.get_ascent(fs) * 0.9
	if t != "":
		var w := FONT.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var rc := ink.lerp(Color(1, 1, 1), 0.3)
		draw_string_outline(FONT, Vector2(cx - w * 0.5, base), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, maxi(2, fs / 6), shade)
		draw_string(FONT, Vector2(cx - w * 0.5, base), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, rc)
	if suit >= 0 and suit < SUIT_COUNT:
		var e := s.y * 0.15
		var top := base + fs * 0.1 if t != "" else r.position.y + r.size.y * 0.2
		var col := Color.WHITE * dim
		col.a = 1.0
		draw_texture_rect_region(atlas(), Rect2(cx - e * 0.5, top, e, e), emblem_rect(suit), col)


func _badge_at(r: Rect2, t: String, col: Color, fs: int) -> void:
	if _badge == null:
		_badge = StyleBoxFlat.new()
		_badge.bg_color = Color(0.015, 0.02, 0.05, 0.92)
		_badge.anti_aliasing = true
	_badge.border_color = Color(col.r, col.g, col.b, 0.9)
	var bw := maxi(1, roundi(r.size.y * 0.06))
	_badge.set_border_width_all(bw)
	_badge.set_corner_radius_all(roundi(r.size.y * 0.5))
	var f := maxi(10, roundi(fs * 0.85))
	var w := FONT.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, f).x
	var box := Rect2(r.position, Vector2(maxf(r.size.y * 1.3, w + r.size.y * 0.7), r.size.y))
	if r.position.x > size.x * 0.5: # the right-hand badge grows leftward
		box.position.x = r.end.x - box.size.x
	draw_style_box(_badge, box)
	var b := box.get_center().y + (FONT.get_ascent(f) - FONT.get_descent(f)) * 0.5 - f * 0.06
	draw_string(FONT, Vector2(box.get_center().x - w * 0.5, b), t, HORIZONTAL_ALIGNMENT_LEFT, -1, f, col)
