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
## relics"): each rank is one good (RANK_GOODS, 2 Water ... 10 Relics, the spices the courts, A Carmine), the suit is the faction it comes from
## (one of four houses, SUITS) and colours the whole card (its metal, small jewels, the emblem under the rank); the frame
## grows richer by rank (plain 2-9, more at 10, courts J Q K with a crown over the head, the Ace grandest). `deal()`
## sets all of it.

enum { NORMAL, PENDING, DRAGGED, SHORT }

const PATH := "res://assets/ui/cards/cards.png"
static var FONT: Font = Fonts.text() # (TEXT; names take Fonts.display())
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
## The two niches built into the frame's top corners (card texels): left holds the rank over a small emblem, right the
## faction's emblem in a roundel. The frame's lines run into them; the scene never shows behind them.
const NICHE_L := Rect2(11, 11, 50, 110)
const NICHE_R := Rect2(155, 11, 50, 110)
const NUM := Vector2i(48, 48) # engraved numerals 2-10 J Q K A and the joker's star (NUM_AT, slot = rank - 2; 13 joker)
const NUM_AT := Vector2i(216, 592)
const NUM_ON := Rect2(12, 22, 48, 48) # where the numeral sits: centred where the right niche's roundel is, so the pair balances
const EMB := Vector2i(52, 52) # the engraved faction emblems, in colour (EMB_AT, by SUITS index)
const EMB_AT := Vector2i(216, 644)
const EMB_ON := Rect2(160, 26, 40, 40) # in the right niche's roundel
const EMB_SMALL := Vector2i(32, 32) # bold small emblems, in colour, for 12-20 px (under the rank; the chart)
const EMB_SMALL_AT := Vector2i(500, 644)
const EMB_SMALL_ON := Rect2(22, 74, 28, 28) # under the rank, hung on the left pendant: only while `covered`
const EMB_SMALL_BED := Rect2(19, 71, 34, 34) # the dark card drawn again under it (hides the pendant's star there)
## Scenes by good name; a good not listed shows the window's plain night.
## (2026-12-23, the final deck: Organics, Xenon and Carmine took the places of the retired Parts, Medicine and Gold;
## their scenes stay in the baker, not baked.)
const SCENES := ["Water", "Ochre", "Ore", "Silk", "Organics", "Glass", "Relics", "Amaranth", "Cerule", "Joker", "Salt",
		"Labor", "Xenon", "Solferine"]
## Playing-card suits (2026-12-23: "The suit should instead be the faction, maybe lets make only 4 factions"): four
## houses and the joker. THE ONE TABLE to change them: a suit's name, its frame metal and its jewels' accent here,
## its emblem in tools/bake_cards.gd `_emblem` (by the same index), then rebake. Emblems from DESIGN.md's houses.
enum { SUIT_A, SUIT_B, SUIT_C, SUIT_D, SUIT_JOKER }
const SUIT_COUNT := 5
## Coloured foil with a lit edge (the user, 2026-12-23: "The blue should be deeper, and the pink more purple, the red
## more maroon"): deep: the house's own deep colour (the ground and plate wash, the emblems' bodies); metal: a lighter
## tone of the same hue for the thin lines, numerals and name, so they read on the near-black card; accent: the
## jewels and the emblems' second metal; tint: deep at the wash's strength (alpha). Parted by lightness as well as
## hue (metal brightness: Ossuren 0.77, Nacre 0.76, Vael 0.48, Karst 0.4; Ossuren and Nacre part by hue, gold against lilac, in every view), so maroon and purple, and blue and
## purple, stay apart in greyscale and red-green; the emblems' shapes carry the rest.
const SUITS := [
	{"name": "Ossuren", "metal": Color(0.95, 0.75, 0.36), "accent": Color(1.0, 0.84, 0.42), "deep": Color(0.62, 0.43, 0.1),
		"tint": Color(0.62, 0.43, 0.1, 0.16)}, # old gold: a rib arch over a star
	{"name": "Vael", "metal": Color(0.32, 0.48, 0.98), "accent": Color(0.84, 0.88, 0.96), "deep": Color(0.06, 0.15, 0.6),
		"tint": Color(0.06, 0.15, 0.6, 0.3)}, # sapphire, silver jewels: a drop in a ring
	{"name": "Karst", "metal": Color(0.78, 0.3, 0.33), "accent": Color(1.0, 0.46, 0.16), "deep": Color(0.36, 0.03, 0.07),
		"tint": Color(0.36, 0.03, 0.07, 0.36), "steel": true}, # maroon on black steel, an ember of orange: an anvil
	{"name": "Nacre", "metal": Color(0.88, 0.7, 1.0), "accent": Color(1.0, 0.95, 0.9), "deep": Color(0.34, 0.1, 0.55),
		"tint": Color(0.34, 0.1, 0.55, 0.3)}, # amethyst, pearl jewels: a shell
	{"name": "Joker", "metal": Color(1.0, 0.76, 0.66), "accent": Color(1.0, 0.24, 0.3), "deep": Color(0.4, 0.1, 0.1),
		"tint": Color(0, 0, 0, 0)}, # contraband
]
## The final deck (the user, 2026-12-23: "Replace parts with salt", "Instead of medicine it should be organics, and
## instead of gold it should be xenon", the new spice Carmine the Ace; the same order as Cards.RANK_GOOD).
const RANK_GOODS := {2: "Water", 3: "Labor", 4: "Salt", 5: "Ore", 6: "Glass", 7: "Silk", 8: "Organics", 9: "Xenon",
		10: "Relics", 11: "Ochre", 12: "Amaranth", 13: "Cerule", 14: "Solferine"}
## Where things sit, as fractions of the card (agreed with the trade screen)
const WIN := Rect2(0.08, 0.07, 0.84, 0.63) # the picture window (an arch)
const PLATE := Rect2(0.09, 0.72, 0.82, 0.14) # the name plate
const PRICE := Rect2(0.0, 0.86, 1.0, 0.11)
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
var tint := Color(0, 0, 0, 0): # the suit's wash over the ground and plate (none while clear)
	set(v):
		tint = v
		queue_redraw()
var steel := false: # a steel name plate under the wash (Karst)
	set(v):
		steel = v
		queue_redraw()
## Under another card in an overlapped row (its right side hidden, so the top-right emblem with it): the small emblem
## fades in under the rank, so a fanned hand still shows every card's house and no card ever shows it twice
## (the user, 2026-12-23: "Why do they have the suit twice"). Set it on every card but the last or raised one.
var covered := false:
	set(v):
		if v == covered:
			return
		covered = v
		if _fade:
			_fade.kill()
		if is_inside_tree():
			_fade = create_tween()
			_fade.tween_property(self, "covered_k", 1.0 if v else 0.0, 0.18)
		else:
			covered_k = 1.0 if v else 0.0
var covered_k := 0.0: # the small emblem's fade, 0..1
	set(v):
		covered_k = v
		queue_redraw()
var _fade: Tween
var price := 0:
	set(v):
		price = v
		queue_redraw()
var price_text := "": # drawn in place of the price, without the coin (the swap view's dash for a card it won't bid on)
	set(v):
		price_text = v
		queue_redraw()
var bare := false: # no name or price (the start screen's dealt fan: the face alone)
	set(v):
		bare = v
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
## A treated card's finish over the art (Cards.treat: 1 gilded, 2 wild, 3 volatile; the user, 2026-12-26: treated cards,
## "you'd see it on the card"). The approved look stays under it: gilded has a burnished gold rim, a gold numeral and
## frame and slanting leaf over the face. Wild: a harlequin of lozenges in the four houses' colours over the face, and
## all four houses' emblems where the one stood. Volatile: the card cracked through, embers in the cracks, its rim
## broken into teeth. So each has its own shape (bands, lozenges, cracks) as well as its colour. No shader and no picture:
## coloured lines and polygons. The towed cards' shader (tow_card.gdshader) draws the same: keep the two in step.
var treat := 0:
	set(v):
		if v != treat:
			treat = v
			queue_redraw()
var title := "": # a name in place of the good's (the joker's "Contraband")
	set(v):
		title = v
		queue_redraw()

## Face down: the back (Gust on the dunes, the user's pick 2026-12-23), baked by tools/bake_backs.gd at a card's
## atlas size. `face_down` shows it at once; `flip(down, secs)` turns the card over about its middle (it narrows to an
## edge, swaps faces there, widens again) and returns the Tween. `showing_back()` says which face is drawn now, for
## whoever hides the card's hologram while the back shows.
const BACK_PATH := "res://assets/ui/cards/back.png"
var face_down := false:
	set(v):
		face_down = v
		_turn = 1.0 if v else 0.0
		if _flip_tw:
			_flip_tw.kill()
		queue_redraw()
var _turn := 0.0 # 0 face up .. 1 face down; past 0.5 the back is drawn
var _flip_tw: Tween

static var _tex: Texture2D
static var _back: Texture2D
static var _badge: StyleBoxFlat

## Who wears the house colour (the user, 2026-12-23: "Not every element of the cards should be the faction color";
## they picked the middle of four looks, the others retired): on house cards (suits 0-3) numeral and name ivory, frame,
## rules and crowns the deck's aged gold, the ground the house's fading to near black in the middle, the plate and both
## niche heads the house's; the emblem keeps its colours. The joker and goods cards keep `metal`.
const AGED_GOLD := Color(0.86, 0.69, 0.42)
const COURT_GOLD := Color(1.0, 0.82, 0.5)
const IVORY := Color(0.97, 0.92, 0.82)
const COIN_GOLD := Color(1.0, 0.86, 0.52)


func _housed() -> bool:
	return suit >= 0 and suit < SUIT_JOKER


## The Emperor's emblem (the throne: a fifth holder on the map, no cards): its own small picture, not in the atlas
## (no room there). Draw `throne_tex()` with THRONE_BIG (engraved, as emblem_rect) or THRONE_SMALL (bold, as
## emblem_small_rect). White-gold, one colour. Baked by tools/bake_throne.gd.
const THRONE_PATH := "res://assets/ui/cards/throne.png"
const THRONE_SIZE := Vector2i(88, 52)
const THRONE_BIG := Rect2i(0, 0, 52, 52)
const THRONE_SMALL := Rect2i(56, 0, 32, 32)
static var _throne: Texture2D


## The faction logos (the user's yes, 2026-12-23, to art/concept/logos/logos_v1_gemini.jpeg, redrawn as our own
## shapes by tools/logo_art.gd, baked by tools/bake_logos.gd): k 0-3 the factions (SUITS order), LOGO_EMPEROR the
## Emperor. The crest (the mark in its scalloped cartouche) from ~48 px up: banners, stations, the start pick,
## reputation, large pop-ups. The figure (the main shape alone, bolder) for anything smaller; the cards atlas's emblem
## slots and throne.png hold the same figures, so emblem_rect / emblem_small_rect / throne_tex give it too.
const LOGO_PATH := "res://assets/ui/logos/logos.png"
const LOGO_ATLAS := Vector2i(832, 296)
const CREST_PX := 160
const FIGURE_PX := 128
const LOGO_EMPEROR := 4
static var _logos: Texture2D


static func logo_tex() -> Texture2D:
	if _logos == null and ResourceLoader.exists(LOGO_PATH):
		var img: Image = (load(LOGO_PATH) as Image).duplicate()
		img.generate_mipmaps()
		_logos = ImageTexture.create_from_image(img)
	return _logos


static func crest_rect(k: int) -> Rect2i:
	return Rect2i(k * (CREST_PX + 4), 0, CREST_PX, CREST_PX)


static func figure_rect(k: int) -> Rect2i:
	return Rect2i(k * (FIGURE_PX + 4), CREST_PX + 4, FIGURE_PX, FIGURE_PX)


## Draws logo k (0-3 a faction, LOGO_EMPEROR the Emperor) square in r: the crest or the figure.
static func draw_logo(ci: CanvasItem, r: Rect2, k: int, crest: bool, mod := Color.WHITE) -> void:
	var t := logo_tex()
	if t != null and k >= 0 and k <= LOGO_EMPEROR:
		ci.draw_texture_rect_region(t, r, Rect2(crest_rect(k) if crest else figure_rect(k)), mod)


static func throne_tex() -> Texture2D:
	if _throne == null and ResourceLoader.exists(THRONE_PATH):
		var img: Image = (load(THRONE_PATH) as Image).duplicate()
		img.generate_mipmaps()
		_throne = ImageTexture.create_from_image(img)
	return _throne


static func back_tex() -> Texture2D:
	if _back == null and ResourceLoader.exists(BACK_PATH):
		var img: Image = (load(BACK_PATH) as Image).duplicate()
		img.generate_mipmaps()
		_back = ImageTexture.create_from_image(img)
	return _back


func showing_back() -> bool:
	return _turn > 0.5


func flip(down := not face_down, secs := 0.35) -> Tween:
	if _flip_tw:
		_flip_tw.kill()
	face_down = down # (sets _turn: put it back to where the turn starts from)
	_turn = 0.0 if down else 1.0
	_flip_tw = create_tween()
	_flip_tw.tween_method(func(t: float) -> void:
		_turn = t
		queue_redraw(), _turn, 1.0 if down else 0.0, secs).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	return _flip_tw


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
		tint = SUITS[s].tint
		steel = SUITS[s].get("steel", false)


## The good's name as shown and as its model and scene are found by.
func good_name() -> String:
	if kind != "":
		return kind
	if suit == SUIT_JOKER:
		return "Joker"
	return String(Data.GOODS[good].name) if good >= 0 and good < Data.GOODS.size() else "Cargo"


## The model's file name (assets/models/goods/<name>.glb), the crate for a good without one.
func model_name() -> String:
	var g := good_name()
	if not _model_of.has(g): # (asked for every card, every frame: the file is looked for once)
		var n := g.to_lower()
		_model_of[g] = n if ResourceLoader.exists("res://assets/models/goods/%s.glb" % n) else "crate"
	return _model_of[g]


static var _model_of := {}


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
## The four spices are glass marbles (tools/build_goods.py MARBLES, shaders/marble.gdshader), the picture itself:
## they stand bigger than the other goods.
const MARBLES := ["ochre", "amaranth", "cerule", "solferine"]
const MARBLE_TALL := 0.56 # (0.66 hid the scene's sun behind the ball)
const MARBLE_MAX := 0.9
static var _model_box := {}


func model_spot(g := -1) -> Array:
	var w := window_rect()
	var n := model_name()
	if kind == "" and suit != SUIT_JOKER and g >= 0 and g < Data.GOODS.size():
		n = String(Data.GOODS[g].name).to_lower()
	var b := model_box_named(n)
	var drawn := 0.85 # HoloStage draws a model `size` x 0.85 world units per unit
	var ball := MARBLES.has(n) # a spice in glass: it stands bigger
	var s := w.size.y * (MARBLE_MAX if ball else MODEL_MAX)
	s = minf(s, w.size.y * (MARBLE_TALL if ball else MODEL_TALL) / (drawn * maxf(b.y, 0.1)))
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


## A faction's engraved emblem (in colour; 0-3 the SUITS, 4 the joker).
static func emblem_rect(k: int) -> Rect2i:
	return Rect2i(EMB_AT + Vector2i(k * (EMB.x + 4), 0), EMB)


## The bold small version of the same, made to read at 12-20 px.
static func emblem_small_rect(k: int) -> Rect2i:
	return Rect2i(EMB_SMALL_AT + Vector2i(k * (EMB_SMALL.x + 4), 0), EMB_SMALL)


## The ship parts' engraved symbols (PartPlate), white on clear, 64 texels square, in the atlas's spare corners: five
## down the right of the first scene row, four beside the small emblems, four right of the lower scene rows (a fifth
## scene in those rows would need them moved). The four charters share "charter", a scroll under a wax seal whose
## middle (CHARTER_EMB, a share of the symbol's square) is left clear for the faction's emblem.
const SYMBOL := Vector2i(64, 64)
const SYMBOLS := ["feeder", "wheel", "fence", "haggler", "collector", "berths", "broker", "mill", "reliquary", "mirror",
		"patron", "charter", "empty"]
const CHARTER_EMB := Rect2(0.33, 0.39, 0.34, 0.34)


static func symbol_rect(part: String) -> Rect2i:
	var i := SYMBOLS.find(part)
	if i < 0:
		return Rect2i()
	if i < 5:
		return Rect2i(Vector2i(956, 362 + i * 70), SYMBOL)
	if i < 9:
		return Rect2i(Vector2i(684 + (i - 5) * 66, 650), SYMBOL)
	return Rect2i(Vector2i(944, 726 + (i - 9) * 68), SYMBOL)


## An engraved numeral: slot rank - 2 (0 is "2" ... 12 is "A"), 13 the joker's star.
static func numeral_rect(slot: int) -> Rect2i:
	return Rect2i(NUM_AT + Vector2i(slot * (NUM.x + 2), 0), NUM)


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
	var m := Transform2D.IDENTITY
	if state == DRAGGED: # lifted: a little bigger and tilted about its middle
		m = Transform2D(deg_to_rad(-4.0), Vector2.ONE * 1.06, 0.0, s * 0.5) * Transform2D(0.0, -s * 0.5)
	if _turn > 0.0 and _turn < 1.0: # turning over: narrowed about the middle
		m = m * Transform2D(0.0, Vector2(maxf(absf(cos(_turn * PI)), 0.02), 1.0), 0.0, s * 0.5) * Transform2D(0.0, -s * 0.5)
	if m != Transform2D.IDENTITY:
		draw_set_transform_matrix(m)
	if lit:
		var g := Color(metal.r, metal.g, metal.b, 0.95 if state == DRAGGED else 0.75)
		draw_texture_rect_region(tex, Rect2(-s * (GLOW_K - 1.0) * 0.5, s * GLOW_K), GLOW, g)
	if showing_back():
		var bt := back_tex()
		if bt:
			draw_texture_rect(bt, Rect2(Vector2.ZERO, s), false, dim)
			return
	draw_texture_rect_region(tex, Rect2(Vector2.ZERO, s), GROUND, Color.WHITE)
	var housed := _housed()
	var washed := tint.a > 0.0
	if washed:
		_wash(s, dim)
	var sc := Color.WHITE.lerp(metal, 0.45 if suit < 0 else (0.0 if housed else 0.2)) * dim
	if lit:
		sc = sc * 1.2
	if treat == 1:
		sc = sc * Color(1.2, 1.02, 0.66)
	sc.a = 1.0
	var slot := SCENES.find(good_name())
	if slot >= 0:
		draw_texture_rect_region(tex, window_rect(), scene_rect(slot), sc)
		# the niches are solid: the dark card again over the scene there (and the suit's wash)
		var k := s / Vector2(CARD)
		for n: Rect2 in [NICHE_L, NICHE_R]:
			var at := Rect2(n.position * k, n.size * k)
			draw_texture_rect_region(tex, at, Rect2(Vector2(GROUND.position) + n.position, n.size), Color.WHITE)
			if washed:
				var wc := Color(tint.r, tint.g, tint.b, tint.a) * dim
				wc.a = tint.a
				draw_rect(at, wc)
	if housed:
		_niches(s, dim)
	var fm := metal
	if housed:
		fm = COURT_GOLD if rank >= 11 else AGED_GOLD
	if treat == 1:
		fm = LEAF
		_leaf(s, dim)
	elif treat == 2:
		_harlequin(s, dim)
	elif treat == 3:
		_cracks(s, dim)
	var lc := fm * dim * (1.45 if lit else 1.0)
	lc.a = 1.0
	draw_texture_rect_region(tex, Rect2(Vector2.ZERO, s), frame_rect(), lc)
	if rank >= 11:
		draw_texture_rect_region(tex, Rect2(s * CROWN_ON.position, s * CROWN_ON.size), crown_rect(rank - 11), lc)
	if treat > 0:
		_rim(s, dim)
	_jewels(s, dim)
	var nc := lc
	if housed:
		nc = (LEAF if treat == 1 else IVORY) * dim * (1.3 if lit else 1.0)
		nc.a = 1.0
	_marks(s, nc, dim * (1.25 if lit else 1.0))
	if not bare:
		_text(s, dim)


const LEAF := Color(1.0, 0.84, 0.42) # gold leaf


## Gold leaf over the whole face, art and all (under the frame's lines, numeral and name): a warm wash, strongest at the
## top left, and slanting bands of light with a bright middle. The rim alone was too easy to miss: a set's outline and the
## hand's quiet marks are gold too.
func _leaf(s: Vector2, dim: Color) -> void:
	var k := s / Vector2(CARD)
	var x0 := 9.0
	var x1 := CARD.x - 9.0
	var g := Color(LEAF.r, LEAF.g, LEAF.b) * Color(dim.r, dim.g, dim.b)
	var wash := PackedVector2Array([Vector2(x0, 9.0) * k, Vector2(x1, 9.0) * k, Vector2(x1, CARD.y - 9.0) * k, Vector2(x0, CARD.y - 9.0) * k])
	draw_polygon(wash, PackedColorArray([Color(g, 0.42), Color(g, 0.2), Color(g, 0.36), Color(g, 0.18)]))
	var top := func(v: float) -> float: return clampf(v, 9.0, CARD.y - 9.0)
	var lift := 92.0
	for b: Array in [[96.0, 46.0, 0.5, 0.75], [208.0, 22.0, 0.4, 0.6], [330.0, 34.0, 0.4, 0.55]]: # [middle at the left edge, half height, strength, its bright middle's]
		var y: float = b[0]
		for part: Array in [[float(b[1]), float(b[2]), g], [float(b[1]) * 0.28, float(b[3]), g.lerp(Color.WHITE, 0.45)]]:
			var h: float = part[0]
			var c := Color(part[2], part[1])
			var e := Color(c, 0.0)
			var pts := PackedVector2Array([Vector2(x0, top.call(y - h)), Vector2(x1, top.call(y - h - lift)), Vector2(x1, top.call(y - lift)), Vector2(x0, top.call(y)),
				Vector2(x1, top.call(y + h - lift)), Vector2(x0, top.call(y + h))])
			for i in pts.size():
				pts[i] *= k
			RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), PackedInt32Array([0, 1, 2, 0, 2, 3, 3, 2, 4, 3, 4, 5]), pts,
				PackedColorArray([e, e, c, c, e, e]))


const LOZENGE := Vector2(54, 72) # texels: four across, five down


## Wild: lozenges over the face, each in a house's colour, a thin light line round each.
func _harlequin(s: Vector2, dim: Color) -> void:
	var k := s / Vector2(CARD)
	for y in 5:
		for x in 4:
			var c := (Vector2(x, y) + Vector2(0.5, 0.5)) * LOZENGE
			var h := LOZENGE * 0.5 - Vector2(1.5, 2.0)
			var m: Color = SUITS[(x + y * 2 + y / 2) % 4].metal
			var pts := PackedVector2Array([c + Vector2(0, -h.y), c + Vector2(h.x, 0), c + Vector2(0, h.y), c + Vector2(-h.x, 0)])
			for i in 4:
				pts[i] = pts[i].clamp(Vector2(9, 9), Vector2(CARD) - Vector2(9, 9)) * k
			draw_colored_polygon(pts, Color(m.r * dim.r, m.g * dim.g, m.b * dim.b, 0.3))
			pts.append(pts[0])
			draw_polyline(pts, Color(m.lightened(0.35) * dim, 0.7), 1.6 * k.x, true)


const CRACKS := [[Vector2(9, 150), Vector2(40, 172), Vector2(62, 156), Vector2(95, 198), Vector2(122, 186), Vector2(152, 230), Vector2(207, 212)],
	[Vector2(62, 156), Vector2(72, 126), Vector2(104, 104), Vector2(98, 66), Vector2(124, 9)], [Vector2(40, 172), Vector2(26, 214), Vector2(46, 262), Vector2(30, 351)],
	[Vector2(152, 230), Vector2(170, 268), Vector2(150, 306), Vector2(172, 351)]] # (texels; the shader has the same points)


## Volatile: the card cracked through, embers glowing in the cracks.
func _cracks(s: Vector2, dim: Color) -> void:
	var k := s / Vector2(CARD)
	for w: Array in [[11.0, Color(0.02, 0.0, 0.0, 0.85)], [6.5, Color(1.0, 0.3, 0.06, 0.95)], [2.4, Color(1.3, 1.0, 0.55, 1.0)]]:
		for line: Array in CRACKS:
			var pts := PackedVector2Array()
			for q: Vector2 in line:
				pts.append(q * k)
			var c: Color = w[1]
			draw_polyline(pts, Color(c.r * dim.r, c.g * dim.g, c.b * dim.b, c.a), float(w[0]) * k.x, true)


## The treated card's rim, just inside the card's edge: burnished gold catching the light at two corners; four houses'
## colours a quarter each (wild); embers broken into teeth (volatile).
func _rim(s: Vector2, dim: Color) -> void:
	var k := s / Vector2(CARD)
	var r := Rect2(Vector2(4.5, 4.5), Vector2(CARD) - Vector2(9, 9))
	var rad := 9.0
	var cs := [Vector2(r.end.x - rad, r.position.y + rad), Vector2(r.end.x - rad, r.end.y - rad),
			Vector2(r.position.x + rad, r.end.y - rad), Vector2(r.position.x + rad, r.position.y + rad)]
	var pts := PackedVector2Array()
	for c in 4:
		var a0 := -PI * 0.5 + PI * 0.5 * c
		for i in 5:
			pts.append(cs[c] + Vector2.from_angle(a0 + PI * 0.5 * i / 4.0) * rad)
		var next: Vector2 = cs[(c + 1) % 4] + Vector2.from_angle(a0 + PI * 0.5) * rad
		for i in range(1, 6): # (points along the edge, for the colours to run)
			pts.append((cs[c] + Vector2.from_angle(a0 + PI * 0.5) * rad).lerp(next, i / 6.0))
	pts.append(pts[0])
	var cols := PackedColorArray()
	for q in pts:
		var u := (q.x / CARD.x + q.y / CARD.y) * 0.5 # 0 top left .. 1 bottom right
		var col := LEAF
		match treat:
			1:
				col = Color(0.72, 0.48, 0.16).lerp(Color(1.35, 1.22, 0.86), pow(0.5 + 0.5 * cos(u * TAU * 2.0 + 0.5), 2.0))
			2:
				col = SUITS[(0 if q.x < CARD.x * 0.5 else 1) + (0 if q.y < CARD.y * 0.5 else 2)].metal
			3:
				col = Color(1.0, 0.24, 0.08).lerp(Color(1.3, 0.75, 0.25), 0.5 + 0.5 * cos(u * TAU * 5.0))
		col = col * dim
		col.a = 1.0
		cols.append(col)
	if treat == 3:
		for i in range(1, pts.size() - 1, 2): # (every other point bitten in toward the middle)
			pts[i] += (Vector2(CARD) * 0.5 - pts[i]).sign() * (Vector2(7, 0) if pts[i].y > 14.0 and pts[i].y < CARD.y - 14.0 else Vector2(0, 7))
	for i in pts.size():
		pts[i] *= k
	draw_polyline(pts, Color(0.02, 0.015, 0.02, 0.9), 12.0 * k.x, true)
	draw_polyline_colors(pts, cols, 7.5 * k.x, true)


## The rank and faction in their niches: engraved numerals in the frame's metal (lit with it), the emblems in colour.
func _marks(s: Vector2, lc: Color, ec: Color) -> void:
	var k := s / Vector2(CARD)
	var tex := atlas()
	ec.a = 1.0
	if suit == SUIT_JOKER:
		draw_texture_rect_region(tex, Rect2(NUM_ON.position * k, NUM_ON.size * k), numeral_rect(13), lc)
	elif rank >= 2 and rank <= 14:
		draw_texture_rect_region(tex, Rect2(NUM_ON.position * k, NUM_ON.size * k), numeral_rect(rank - 2), lc)
	if suit >= 0 and suit < SUIT_COUNT:
		if covered_k > 0.0: # under another card: the house under the rank, on a bed of the dark card
			var bed := Rect2(EMB_SMALL_BED.position * k, EMB_SMALL_BED.size * k)
			draw_texture_rect_region(tex, bed, Rect2(Vector2(GROUND.position) + EMB_SMALL_BED.position, EMB_SMALL_BED.size), Color(1, 1, 1, covered_k))
			if tint.a > 0.0:
				draw_rect(bed, Color(tint.r, tint.g, tint.b, tint.a * covered_k))
			var sc := ec
			sc.a = covered_k
			_emblem(Rect2(EMB_SMALL_ON.position * k, EMB_SMALL_ON.size * k), true, sc)
		_emblem(Rect2(EMB_ON.position * k, EMB_ON.size * k), false, ec)


## The house's emblem; a wild card shows all four, its own first.
func _emblem(r: Rect2, small: bool, col: Color) -> void:
	if treat != 2 or suit >= SUIT_JOKER:
		draw_texture_rect_region(atlas(), r, emblem_small_rect(suit) if small else emblem_rect(suit), col)
		return
	r = r.grow(r.size.x * 0.12)
	for i in 4:
		var q := Rect2(r.position + r.size * Vector2(0.5 * (i % 2), 0.5 * (i / 2)), r.size * 0.5)
		draw_texture_rect_region(atlas(), q.grow(q.size.x * 0.06), emblem_small_rect((suit + i) % 4), col)


## The suit's wash: faint over the whole dark ground (inside its rounded edge), stronger in the name plate.
func _wash(s: Vector2, dim: Color) -> void:
	var k := s / Vector2(CARD)
	var col := Color(tint.r, tint.g, tint.b) * dim
	col.a = tint.a
	var body := PackedVector2Array()
	var r := Rect2(Vector2(5, 5), Vector2(CARD) - Vector2(10, 10))
	var rad := 9.0
	var cs := [Vector2(r.end.x - rad, r.position.y + rad), Vector2(r.end.x - rad, r.end.y - rad),
			Vector2(r.position.x + rad, r.end.y - rad), Vector2(r.position.x + rad, r.position.y + rad)]
	for c in 4:
		for i in 7:
			var a := -PI * 0.5 + PI * 0.5 * c + PI * 0.5 * i / 6.0
			body.append((cs[c] + Vector2(cos(a), sin(a)) * rad) * k)
	if _housed(): # the house's ground stronger at the edges, fading to near black in the middle
		col.a = minf(tint.a * 1.4, 0.45)
		draw_colored_polygon(body, col)
		var mid := Vector2(CARD) * Vector2(0.5, 0.46) * k
		var fan := PackedVector2Array([mid])
		var fc := PackedColorArray([Color(0.01, 0.01, 0.02, 0.85)])
		for i in 33:
			var a := TAU * i / 32.0
			fan.append(mid + Vector2(cos(a) * CARD.x * 0.46, sin(a) * CARD.y * 0.44) * k)
			fc.append(Color(0.01, 0.01, 0.02, 0.0))
		var fi := PackedInt32Array()
		for i in 32:
			fi.append_array([0, i + 1, i + 2])
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), fi, fan, fc)
	else:
		draw_colored_polygon(body, col)
	var p := Rect2(Vector2(CARD) * PLATE.position, Vector2(CARD) * PLATE.size).grow(-2.0)
	var n := p.size.y * 0.5
	var plate := PackedVector2Array([Vector2(p.position.x, p.get_center().y), Vector2(p.position.x + n, p.position.y),
			Vector2(p.end.x - n, p.position.y), Vector2(p.end.x, p.get_center().y), Vector2(p.end.x - n, p.end.y),
			Vector2(p.position.x + n, p.end.y)])
	for i in plate.size():
		plate[i] *= k
	var pc := (Color(0.35, 0.36, 0.4) if steel else Color(tint.r, tint.g, tint.b)) * dim # the house's deep colour (Karst: steel)
	pc.a = 0.25 if steel else 0.5
	draw_colored_polygon(plate, pc)


## The two corner niches filled with the house's deep colour: what an overlapped hand still shows.
func _niches(s: Vector2, dim: Color) -> void:
	var k := s / Vector2(CARD)
	var d: Color = SUITS[suit].deep
	var col := Color(d.r, d.g, d.b) * dim
	col.a = 0.6
	for n: Rect2 in [NICHE_L, NICHE_R]:
		# the head of the niche only (round the numeral or roundel), ending in a point above the pendant
		var r := Rect2(n.position + Vector2(2, 2), Vector2(n.size.x - 4.0, n.size.y * 0.62))
		var foot := r.position.y + r.size.y * 0.78
		var poly := PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), Vector2(r.end.x, foot),
				Vector2(r.get_center().x, r.end.y), Vector2(r.position.x, foot)])
		for i in poly.size():
			poly[i] *= k
		draw_colored_polygon(poly, col)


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
	var fs := maxi(12, roundi(s.y * 0.1 * Fonts.step())) # (the display face a step over the old size: the fit below keeps it on the plate)
	var nf := Fonts.display() # (the name in the display face; price and counts in the text face)
	var name := title if title != "" else good_name()
	# the spice grade as small lozenges after the name (not on playing cards: the rank says it)
	var grade := 0 if title != "" or rank > 0 else int(row.get("grade", 0))
	var ink := (IVORY if _housed() else metal.lightened(0.6)) * dim
	ink.a = 1.0
	var shade := Color(0.01, 0.015, 0.04, 0.85)
	var pcol := COIN_GOLD if _housed() and price_color == Color(1, 0.96, 0.9) else price_color
	# the name, shrunk to fit the plate
	var room := s.x * PLATE.size.x * 0.84
	var pip := fs * 0.2
	var w := nf.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var extra := grade * pip * 2.6 + (pip if grade > 0 else 0.0)
	while fs > 10 and w + extra > room:
		fs -= 1
		pip = fs * 0.2
		w = nf.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		extra = grade * pip * 2.6 + (pip if grade > 0 else 0.0)
	var cy := s.y * (PLATE.position.y + PLATE.size.y * 0.5)
	var x0 := (s.x - w - extra) * 0.5
	var base := cy + (nf.get_ascent(fs) - nf.get_descent(fs)) * 0.5 - fs * 0.06
	draw_string_outline(nf, Vector2(x0, base), name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, maxi(2, fs / 8), shade)
	draw_string(nf, Vector2(x0, base), name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)
	for k in grade:
		var c := Vector2(x0 + w + pip * 1.9 + k * pip * 2.6, cy)
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, -pip * 1.3), c + Vector2(pip, 0), c + Vector2(0, pip * 1.3), c + Vector2(-pip, 0)]), ink)
	# the price: a coin and the number
	var pf := maxi(11, roundi(s.y * 0.1 * 0.95))
	var pt := str(price) if price_text == "" else price_text
	var pw := FONT.get_string_size(pt, HORIZONTAL_ALIGNMENT_LEFT, -1, pf).x
	var r := pf * 0.26 if price_text == "" else 0.0
	var py := s.y * (PRICE.position.y + PRICE.size.y * 0.5)
	var px := (s.x - pw - r * 2.6) * 0.5
	var coin := Color.WHITE * dim
	coin.a = 1.0
	if r > 0.0: # the coin model (Icon.draw_coin); the drawn coin before it was a gold disc with a ring
		Icon.draw_coin(self, Vector2(px + r, py), r, coin)
	var pc := pcol * dim
	pc.a = 1.0
	var pb := py + (FONT.get_ascent(pf) - FONT.get_descent(pf)) * 0.5 - pf * 0.06
	draw_string_outline(FONT, Vector2(px + r * 2.6, pb), pt, HORIZONTAL_ALIGNMENT_LEFT, -1, pf, maxi(2, pf / 8), shade)
	draw_string(FONT, Vector2(px + r * 2.6, pb), pt, HORIZONTAL_ALIGNMENT_LEFT, -1, pf, pc)
	# not a playing card: how many you hold in the left niche, the deal's +n/-n in the right one
	var k := s / Vector2(CARD)
	if rank == 0 and suit != SUIT_JOKER and count > 0:
		_niche_text(Rect2(NUM_ON.position * k, NUM_ON.size * k), str(count), ink, shade)
	if moved != 0:
		_niche_text(Rect2(EMB_ON.position * k, EMB_ON.size * k), ("+%d" if moved > 0 else "%d") % moved, TEAL, shade)


func _niche_text(r: Rect2, t: String, col: Color, shade: Color) -> void:
	var f := maxi(10, roundi(r.size.y * 0.62))
	var w := FONT.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, f).x
	while f > 9 and w > r.size.x * 1.05:
		f -= 1
		w = FONT.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, f).x
	var b := r.get_center().y + (FONT.get_ascent(f) - FONT.get_descent(f)) * 0.5 - f * 0.06
	draw_string_outline(FONT, Vector2(r.get_center().x - w * 0.5, b), t, HORIZONTAL_ALIGNMENT_LEFT, -1, f, maxi(2, f / 8), shade)
	draw_string(FONT, Vector2(r.get_center().x - w * 0.5, b), t, HORIZONTAL_ALIGNMENT_LEFT, -1, f, col)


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
