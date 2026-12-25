class_name DeskMedal
extends Control
## The desk keys' symbols: the medallions of the picture the user approved (art/concept/desk_icons/
## desk_icons_v1_gemini.jpeg), cut out whole by tools/cut_desk_medals.gd into one atlas (assets/ui/desk_medals.png):
## teal glyph, green disc, bronze frame with its four points; nothing redrawn (the user, 2026-12-24, on the live build:
## "the buttons icons seem like you srent using the actual concept icons you made"). "blank" is the disc and frame with
## no glyph, for the leave key's arrow and the shipyard's ship key (`glyph`: an Icon kind drawn on it in the glyphs'
## teal). Lit, pressed and off are brightness only (modulate, set by the owner). Replaced DeskGlyphs (code redraws,
## retired in scripts/ui/retired/desk_glyphs.gd.txt).

const ORDER := ["yard", "trade", "ships", "accept", "sets", "sort", "blank"]
const TEX := preload("res://assets/ui/desk_medals.png")
const CELL := 256.0
const PAD := 3.0
## The frame's thick ring (its outer edge, without the points) as a share of the medallion's half width: a round key's
## bronze rim is sized to it, so on those keys the medallion is the key's face (no ring inside a ring).
const FRAME_K := 0.8
const GLYPH := Color(0.18, 0.88, 0.78) # the glyphs' teal, read off the picture

var kind := "blank"
var glyph := "" # Icon kind over a blank's disc


static func make(k: String, g := "") -> DeskMedal:
	var m := DeskMedal.new()
	m.kind = k
	m.glyph = g
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return m


## Its size for a frame circle of radius r (canvas units).
static func side_for_frame(r: float) -> float:
	return 2.0 * r / FRAME_K


func _ready() -> void:
	resized.connect(_fit)
	if glyph != "" and kind == "blank":
		var ic := Icon.make(glyph, 8.0, GLYPH)
		ic.name = "Glyph"
		add_child(ic)
	_fit()


func _fit() -> void:
	var ic := get_node_or_null("Glyph") as Control
	if ic != null:
		var s := minf(size.x, size.y)
		ic.custom_minimum_size = Vector2.ZERO
		ic.size = Vector2(s, s) * 0.44
		ic.position = (size - ic.size) * 0.5
	queue_redraw()


func _draw() -> void:
	var i := maxi(0, ORDER.find(kind))
	var s := minf(size.x, size.y)
	var r := Rect2((size - Vector2(s, s)) * 0.5, Vector2(s, s))
	draw_texture_rect_region(TEX, r, Rect2(i * CELL + PAD, PAD, CELL - PAD * 2.0, CELL - PAD * 2.0))
