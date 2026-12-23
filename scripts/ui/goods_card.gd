class_name GoodsCard
extends Control
## A goods card on the trade screen, after a tarot card (the user, 2026-12-22: "The item cards need to look more like
## space tarot cards"): a deep night ground, a fine double border with worked corners, an arched window where the
## good's turning model stands (drawn over it by the trade screen's HoloStage: `window_rect()`), an engraved scene
## behind the model that is the good's own (the three spices a suite growing richer by grade), a name plate at the
## foot, the price under it, an eye at the head. All art is ONE baked picture, assets/ui/cards/cards.png
## (tools/bake_cards.gd); names, prices and counts are drawn here in the game's font. The metal lines take the
## world's colour (`metal`: sand gold, icy silver, steel).
##   set good, state, metal, price, price_color, count (0 hides), moved (0 hides), then place the model in window_rect()

enum { NORMAL, PENDING, DRAGGED, SHORT }

const PATH := "res://assets/ui/cards/cards.png"
const FONT := preload("res://assets/fonts/Rajdhani-Bold.ttf")
## Atlas layout, texels. One card is 216 x 360: 2x a 108 px card on a 390-wide phone.
const CARD := Vector2i(216, 360)
const LINES := Rect2i(0, 0, 216, 360) # the engraved frame (white: tinted by `metal`)
const GROUND := Rect2i(216, 0, 216, 360) # the dark card itself
const GLOW := Rect2i(432, 0, 108, 180) # the frame's lines blurred, covering GLOW_K x the card
const GLOW_K := 1.2
const SCENE := Vector2i(184, 228) # one good's scene, stretched over the window
const SLOTS := 12 # scenes: Data.GOODS 0-8, then the crate (any other good)
const CRATE := 9
## Where things sit, as fractions of the card (agreed with the trade screen)
const WIN := Rect2(0.08, 0.07, 0.84, 0.63) # the picture window (an arch)
const PLATE := Rect2(0.09, 0.72, 0.82, 0.14) # the name plate
const PRICE := Rect2(0.0, 0.86, 1.0, 0.11)
const COUNT := Rect2(0.04, 0.02, 0.26, 0.10) # top left: how many you hold
const MOVED := Rect2(0.70, 0.02, 0.26, 0.10) # top right: how many are in the deal
const GOLD := Color(1.0, 0.8, 0.5) # the desert's metal; glass worlds Color(0.8, 0.9, 1.0), iron Color(0.78, 0.8, 0.84)
const TEAL := Color(0.45, 0.97, 0.87)

var good := 0:
	set(v):
		good = v
		queue_redraw()
var state := NORMAL:
	set(v):
		state = v
		queue_redraw()
var metal := GOLD:
	set(v):
		metal = v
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

static var _tex: Texture2D
static var _badge: StyleBoxFlat


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


## The picture window in this card's own coordinates: stand the good's model in it.
func window_rect() -> Rect2:
	return Rect2(size * WIN.position, size * WIN.size)


## Where to stand good g's hologram in this card, for `HoloStage.place(i, card.position + spot[0], spot[1])`.
## Each model is fitted by its own size (read from its glb once): its foot near the window's floor, at most
## MODEL_TALL of the window high and MODEL_WIDE of it across while it turns, so tall ones (Relics, Glass) stand
## lower than the scene's sky and its eye or sun stays in view.
const MODEL_FOOT := 0.9 # foot, down the window
const MODEL_TALL := 0.5
const MODEL_WIDE := 0.8
const MODEL_MAX := 0.62 # HoloStage size, in window heights, never larger than this
static var _model_box := {}


func model_spot(g: int) -> Array:
	var w := window_rect()
	var b := model_box(g)
	var drawn := 0.85 # HoloStage draws a model `size` x 0.85 world units per unit
	var s := w.size.y * MODEL_MAX
	s = minf(s, w.size.y * MODEL_TALL / (drawn * maxf(b.y, 0.1)))
	s = minf(s, w.size.x * MODEL_WIDE / (drawn * maxf(Vector2(b.x, b.z).length(), 0.1)))
	var foot := w.position.y + w.size.y * MODEL_FOOT
	return [Vector2(w.get_center().x, foot - s * 0.42), s] # HoloStage stands the foot 0.42 x size under the centre


## A good's model size (width, height, depth) in its own units.
static func model_box(g: int) -> Vector3:
	if _model_box.has(g):
		return _model_box[g]
	var path := "res://assets/models/goods/%s.glb" % String(Data.GOODS[g].name).to_lower() if g >= 0 and g < Data.GOODS.size() else ""
	if path == "" or not ResourceLoader.exists(path):
		path = "res://assets/models/goods/crate.glb"
	var n: Node3D = (load(path) as PackedScene).instantiate()
	var box := AABB()
	var first := true
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		var t := Transform3D()
		var p: Node = mi
		while p != n and p != null:
			t = (p as Node3D).transform * t
			p = p.get_parent()
		box = (t * mi.get_aabb()) if first else box.merge(t * mi.get_aabb())
		first = false
	n.free()
	_model_box[g] = box.size
	return box.size


static func atlas() -> Texture2D:
	if _tex == null and ResourceLoader.exists(PATH):
		var img: Image = (load(PATH) as Image).duplicate()
		img.generate_mipmaps()
		_tex = ImageTexture.create_from_image(img)
	return _tex


static func scene_rect(slot: int) -> Rect2i:
	if slot < 2:
		return Rect2i(540 + slot * SCENE.x, 0, SCENE.x, SCENE.y)
	var k := slot - 2
	return Rect2i((k % 5) * SCENE.x, CARD.y + (k / 5) * SCENE.y, SCENE.x, SCENE.y)


static func slot_for(g: int) -> int:
	return g if g >= 0 and g < CRATE else CRATE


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
	draw_texture_rect_region(tex, window_rect(), scene_rect(slot_for(good)), sc)
	var lc := metal * dim * (1.45 if lit else 1.0)
	lc.a = 1.0
	draw_texture_rect_region(tex, Rect2(Vector2.ZERO, s), LINES, lc)
	_text(s, dim)


func _text(s: Vector2, dim: Color) -> void:
	var row: Dictionary = Data.GOODS[good] if good >= 0 and good < Data.GOODS.size() else {"name": "Cargo"}
	var fs := maxi(12, roundi(s.y * 0.1))
	var name := String(row.name)
	var grade := int(row.get("grade", 0))
	var ink := metal.lightened(0.6) * dim
	ink.a = 1.0
	var shade := Color(0.01, 0.015, 0.04, 0.85)
	# the name, shrunk to fit the plate, with the spice grade as small lozenges after it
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
	if count > 0:
		_badge_at(Rect2(s * COUNT.position, s * COUNT.size), str(count), ink, fs)
	if moved != 0:
		_badge_at(Rect2(s * MOVED.position, s * MOVED.size), ("+%d" if moved > 0 else "%d") % moved, TEAL, fs)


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
