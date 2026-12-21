class_name Skins
## The trade screens' local looks (the user, 2026-12-21: a bazaar that "needs to reflect the local to some
## degree"). A skin is a Theme built from baked pictures in assets/ui/skins/<skin>/ (tools/bake_ui.gd: a 9-patch
## frame, a stall bay, plain/buy/sell button plates, a tiling pattern, a valance strip) plus a small palette for
## text and the hologram projectors. Colour lives in the pictures; nothing here is a shader.

const NAMES := ["desert", "glass", "iron"]

## Which skin each system's markets wear, by system name (the house that holds it). Claude's first mapping from the
## house colours in DESIGN.md; systems not listed (and any new ones) wear the desert bazaar.
const SYSTEM_SKIN := {
	"Vael": "glass", "Nacre": "glass", "Lirr": "glass", "Rhime": "glass",
	"Karst": "iron", "Rusk": "iron", "Sable": "iron",
}

const PAL := {
	"desert": {"text": Color(1.0, 0.92, 0.78), "dim": Color(0.82, 0.68, 0.5), "glow": Color(1.0, 0.72, 0.3),
		"buy_text": Color(0.22, 0.12, 0.04), "sell_text": Color(1.0, 0.9, 0.75), "cheap": Color(0.6, 1.0, 0.5),
		"dear": Color(1.0, 0.5, 0.38), "bar": Color(0.95, 0.68, 0.3), "bar_back": Color(0.22, 0.13, 0.07)},
	"glass": {"text": Color(0.9, 1.0, 1.0), "dim": Color(0.6, 0.82, 0.84), "glow": Color(0.45, 0.95, 1.0),
		"buy_text": Color(0.95, 1.0, 1.0), "sell_text": Color(0.1, 0.2, 0.25), "cheap": Color(0.55, 1.0, 0.6),
		"dear": Color(1.0, 0.55, 0.5), "bar": Color(0.5, 0.95, 0.95), "bar_back": Color(0.05, 0.18, 0.2)},
	"iron": {"text": Color(0.95, 0.92, 0.88), "dim": Color(0.65, 0.62, 0.6), "glow": Color(1.0, 0.55, 0.15),
		"buy_text": Color(0.12, 0.06, 0.0), "sell_text": Color(1.0, 0.88, 0.7), "cheap": Color(0.6, 1.0, 0.45),
		"dear": Color(1.0, 0.42, 0.3), "bar": Color(1.0, 0.6, 0.15), "bar_back": Color(0.12, 0.12, 0.13)},
}

const FONT_PATH := "res://assets/fonts/Rajdhani-Bold.ttf"
const BASE_FONT := 34 # UI units; 18 px on a 390-wide phone (UI is 720 units across)

static var _themes := {}
static var _font: Font


static func for_planet(p: int) -> String:
	if p < 0 or p >= Data.PLANETS.size():
		return "desert"
	var s := int(Data.PLANETS[p]["system"])
	return for_system(s)


static func for_system(s: int) -> String:
	if s < 0 or s >= Data.SYSTEMS.size():
		return "desert"
	return String(SYSTEM_SKIN.get(String(Data.SYSTEMS[s]["name"]), "desert"))


static func pal(skin: String) -> Dictionary:
	return PAL.get(skin, PAL["desert"])


static func font() -> Font:
	if _font == null:
		_font = load(FONT_PATH)
	return _font


static func tex(skin: String, name: String) -> Texture2D:
	return load("res://assets/ui/skins/%s/%s.png" % [skin, name])


static func box(skin: String, name: String, margin: float, content: float, tint := Color.WHITE) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = tex(skin, name)
	sb.texture_margin_left = margin
	sb.texture_margin_right = margin
	sb.texture_margin_top = margin
	sb.texture_margin_bottom = margin
	sb.set_content_margin_all(content)
	sb.modulate_color = tint
	return sb


## How much the trade screens are scaled up so text stays readable: the UI is laid out for 720 units across a
## portrait phone; held sideways the height rules and the units shrink to ~0.3 px. Scale up to at least 0.5 px.
static func zoom(c: CanvasItem) -> float:
	var px := c.get_viewport().get_final_transform().get_scale().x
	if px <= 0.0:
		return 1.0
	return maxf(1.0, 0.5 / px)


static func theme(skin: String) -> Theme:
	if _themes.has(skin):
		return _themes[skin]
	var p := pal(skin)
	var t := Theme.new()
	t.default_font = font()
	t.default_font_size = BASE_FONT
	var dark := Color(0.55, 0.55, 0.55)
	var off := Color(0.45, 0.45, 0.45, 0.7)
	for v in [["Button", "btn", p["text"]], ["BuyButton", "btn_buy", p["buy_text"]], ["SellButton", "btn_sell", p["sell_text"]]]:
		var type: String = v[0]
		var img: String = v[1]
		if type != "Button":
			t.set_type_variation(type, "Button")
		t.set_stylebox("normal", type, box(skin, img, 22, 12))
		t.set_stylebox("hover", type, box(skin, img, 22, 12, Color(1.1, 1.1, 1.1)))
		t.set_stylebox("pressed", type, box(skin, img, 22, 12, dark))
		t.set_stylebox("hover_pressed", type, box(skin, img, 22, 12, dark))
		t.set_stylebox("disabled", type, box(skin, img, 22, 12, off))
		t.set_stylebox("focus", type, StyleBoxEmpty.new())
		t.set_color("font_color", type, v[2])
		t.set_color("font_pressed_color", type, v[2])
		t.set_color("font_hover_color", type, v[2])
		t.set_color("font_disabled_color", type, (v[2] as Color).darkened(0.3))
	# a tab: the open one is lit up, the others dimmed
	t.set_type_variation("Tab", "Button")
	t.set_stylebox("normal", "Tab", box(skin, "btn", 22, 12, Color(0.7, 0.7, 0.7)))
	t.set_stylebox("hover", "Tab", box(skin, "btn", 22, 12, Color(0.8, 0.8, 0.8)))
	t.set_stylebox("pressed", "Tab", box(skin, "btn", 22, 12, Color(1.5, 1.35, 1.15)))
	t.set_stylebox("hover_pressed", "Tab", box(skin, "btn", 22, 12, Color(1.5, 1.35, 1.15)))
	t.set_stylebox("focus", "Tab", StyleBoxEmpty.new())
	# a stall bay: a button that stays lit while its good is picked
	t.set_type_variation("Bay", "Button")
	t.set_stylebox("normal", "Bay", box(skin, "bay", 26, 10))
	t.set_stylebox("hover", "Bay", box(skin, "bay", 26, 10))
	t.set_stylebox("pressed", "Bay", box(skin, "bay", 26, 10, Color(1.6, 1.45, 1.25)))
	t.set_stylebox("hover_pressed", "Bay", box(skin, "bay", 26, 10, Color(1.6, 1.45, 1.25)))
	t.set_stylebox("disabled", "Bay", box(skin, "bay", 26, 10, off))
	t.set_stylebox("focus", "Bay", StyleBoxEmpty.new())
	t.set_stylebox("panel", "PanelContainer", box(skin, "frame", 40, 26))
	t.set_type_variation("BayPanel", "PanelContainer")
	t.set_stylebox("panel", "BayPanel", box(skin, "bay", 26, 16))
	t.set_stylebox("panel", "Panel", StyleBoxEmpty.new())
	t.set_color("font_color", "Label", p["text"])
	t.set_color("font_outline_color", "Label", Color(0, 0, 0, 0.75))
	t.set_constant("outline_size", "Label", 6)
	var pb_bg := StyleBoxFlat.new()
	pb_bg.bg_color = p["bar_back"]
	pb_bg.set_corner_radius_all(6)
	var pb_fill := StyleBoxFlat.new()
	pb_fill.bg_color = p["bar"]
	pb_fill.set_corner_radius_all(6)
	t.set_stylebox("background", "ProgressBar", pb_bg)
	t.set_stylebox("fill", "ProgressBar", pb_fill)
	_themes[skin] = t
	return t
