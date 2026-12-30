class_name Skins
## The trade screens' local looks (the user, 2026-12-21: a bazaar that "needs to reflect the local to some
## degree"). A skin is a Theme built from baked pictures in assets/ui/skins/<skin>/ (tools/bake_ui.gd: a 9-patch
## frame, a stall bay, plain/buy/sell button plates, a tiling pattern, a valance strip) plus a small palette for
## text and the hologram projectors. Colour lives in the pictures; nothing here is a shader.
##
## Since 2026-12-22 every skin is drawn with ONE panel kit (Kit, the approved guild concept: ceramic, bronze, glass,
## amber), and a market reflects its local world only by "tint" (the ceramic's colour and light), "back" (the
## backdrop's light) and "glow" (the accent): desert warm sand, glass cool and pale with silver-blue light, iron dark
## grey with hazard orange. The wood, glass and iron pictures (assets/ui/skins/) are retired: theme_v1 still builds
## them, nothing calls it.

const NAMES := ["desert", "glass", "iron"]

## Which skin each system's markets wear, by system name (the house that holds it). Claude's first mapping from the
## house colours in DESIGN.md; systems not listed (and any new ones) wear the desert bazaar.
const SYSTEM_SKIN := {
	"Vael": "glass", "Nacre": "glass", "Astrel": "glass", "Rhime": "glass",
	"Karst": "iron", "Rusk": "iron", "Sable": "iron", "Lirr": "iron",
}

## Amber on dark everywhere; teal (buy_text, on the main-action glass) only for the chosen or confirming thing.
const PAL := {
	"desert": {"text": Color(1.0, 0.84, 0.56), "dim": Color(0.74, 0.62, 0.44), "glow": Color(1.0, 0.72, 0.3),
		"buy_text": Color(0.85, 1.0, 0.95), "sell_text": Color(1.0, 0.84, 0.56), "cheap": Color(0.62, 0.95, 0.5),
		"dear": Color(1.0, 0.5, 0.38), "bar": Color(1.0, 0.7, 0.32), "bar_back": Color(0.08, 0.065, 0.05),
		"tint": Color(1.0, 0.97, 0.9), "back": Color(1.0, 0.92, 0.8)},
	"glass": {"text": Color(1.0, 0.88, 0.66), "dim": Color(0.7, 0.68, 0.62), "glow": Color(0.62, 0.84, 1.0),
		"buy_text": Color(0.85, 1.0, 0.95), "sell_text": Color(1.0, 0.88, 0.66), "cheap": Color(0.6, 0.95, 0.55),
		"dear": Color(1.0, 0.52, 0.45), "bar": Color(1.0, 0.76, 0.42), "bar_back": Color(0.07, 0.07, 0.07),
		"tint": Color.WHITE, "metal": Color.WHITE, "back": Color(1.1, 1.1, 1.15)},
	"iron": {"text": Color(1.0, 0.8, 0.5), "dim": Color(0.68, 0.6, 0.5), "glow": Color(1.0, 0.55, 0.15),
		"buy_text": Color(0.85, 1.0, 0.95), "sell_text": Color(1.0, 0.8, 0.5), "cheap": Color(0.62, 0.95, 0.45),
		"dear": Color(1.0, 0.42, 0.3), "bar": Color(1.0, 0.62, 0.2), "bar_back": Color(0.07, 0.065, 0.06),
		"tint": Color.WHITE, "metal": Color.WHITE, "back": Color(1.05, 1.05, 1.05)},
}

## Fonts come from `Fonts` (scripts/ui/fonts.gd): TEXT is the theme default, DISPLAY on buttons and the "Display" label.
const BASE_FONT := 34 # UI units; 18 px on a 390-wide phone (UI is 720 units across)

static var _themes := {}
## A dev switch for before-and-after pictures: run with `-- --ui-v1` to build the retired wood theme instead.
static var use_v1 := OS.get_cmdline_user_args().has("--ui-v1")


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


## The TEXT face (Fonts.text()); kept for the callers that read it.
static func font() -> Font:
	return Fonts.text()


## The page backdrop ("pattern") is the kit's dark tile now; tint it with the skin's "back" (PortUI does).
## Other names load the retired pictures.
static func tex(skin: String, name: String) -> Texture2D:
	if name == "pattern" and not use_v1:
		return Kit.back(skin)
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


## The kit theme. Variations: Button (bronze), BuyButton (the main action: teal glass), SellButton (bronze), Tab
## (dim bronze, the open one with the amber line), Bay / BayPanel (a glass slot; Bay lit while picked), SlotLit
## (the lit slot), Inset (a glass well), PanelContainer (the ceramic frame), RoundButton, Seal (the approve seal: teal
## when it can be pressed, bronze when not), ProgressBar, HSeparator (the divider).
## Drops every skin's theme and kit art but `keep`'s (PortUI.free_pages). What still uses one keeps it alive.
static func forget(keep: Array) -> void:
	for k in _themes.keys():
		if not keep.has(k):
			_themes.erase(k)
	Kit.forget(keep)


static func theme(skin: String) -> Theme:
	if _themes.has(skin):
		return _themes[skin]
	if use_v1:
		_themes[skin] = theme_v1(skin)
		return _themes[skin]
	var p := pal(skin)
	var tint: Color = p["tint"]
	var metal: Color = p.get("metal", Color.WHITE) # the bronze pieces' shift: gunmetal blue at glass ports, steel at iron
	var t := Theme.new()
	t.default_font = font()
	t.default_font_size = BASE_FONT
	t.set_font("font", "Button", Fonts.display()) # (its variations, BuyButton, Tab, Bay..., inherit it)
	t.set_type_variation("Display", "Label") # names, planet names, headings
	t.set_font("font", "Display", Fonts.display())
	var hover := Color(1.08, 1.06, 1.02)
	var dim := Color(0.72, 0.68, 0.64)
	for v in [["Button", "btn", p["text"]], ["BuyButton", "btn_main", p["buy_text"]], ["SellButton", "btn", p["sell_text"]]]:
		var type: String = v[0]
		var img: String = v[1]
		if type != "Button":
			t.set_type_variation(type, "Button")
		var m := metal if img == "btn" else Color.WHITE
		t.set_stylebox("normal", type, Kit.box(img, m, false, skin))
		t.set_stylebox("hover", type, Kit.box(img, hover * m, false, skin))
		t.set_stylebox("pressed", type, Kit.box("btn_down", metal, false, skin) if img == "btn" else Kit.box(img, Color(0.75, 0.8, 0.8), false, skin))
		t.set_stylebox("hover_pressed", type, t.get_stylebox("pressed", type))
		t.set_stylebox("disabled", type, Kit.box("btn_off", Color.WHITE, false, skin))
		t.set_stylebox("focus", type, StyleBoxEmpty.new())
		t.set_color("font_color", type, v[2])
		t.set_color("font_pressed_color", type, v[2])
		t.set_color("font_hover_color", type, v[2])
		t.set_color("font_disabled_color", type, (v[2] as Color).darkened(0.45))
	t.set_type_variation("Tab", "Button")
	t.set_stylebox("normal", "Tab", Kit.box("btn", dim * metal, false, skin))
	t.set_stylebox("hover", "Tab", Kit.box("btn", Color(0.85, 0.82, 0.78) * metal, false, skin))
	t.set_stylebox("pressed", "Tab", Kit.box("tab_on", metal, false, skin))
	t.set_stylebox("hover_pressed", "Tab", Kit.box("tab_on", metal, false, skin))
	t.set_stylebox("disabled", "Tab", Kit.box("btn_off", Color.WHITE, false, skin))
	t.set_stylebox("focus", "Tab", StyleBoxEmpty.new())
	t.set_type_variation("Bay", "Button")
	t.set_stylebox("normal", "Bay", Kit.box("slot", metal, false, skin))
	t.set_stylebox("hover", "Bay", Kit.box("slot", hover * metal, false, skin))
	t.set_stylebox("pressed", "Bay", Kit.box("slot_on", metal, false, skin))
	t.set_stylebox("hover_pressed", "Bay", Kit.box("slot_on", metal, false, skin))
	t.set_stylebox("disabled", "Bay", Kit.box("slot", dim * metal, false, skin))
	t.set_stylebox("focus", "Bay", StyleBoxEmpty.new())
	t.set_type_variation("RoundButton", "Button")
	t.set_stylebox("normal", "RoundButton", Kit.box("round", metal, false, skin))
	t.set_stylebox("hover", "RoundButton", Kit.box("round", hover * metal, false, skin))
	t.set_stylebox("pressed", "RoundButton", Kit.box("round", Color(0.7, 0.66, 0.62), false, skin))
	t.set_stylebox("hover_pressed", "RoundButton", Kit.box("round", Color(0.7, 0.66, 0.62), false, skin))
	t.set_stylebox("disabled", "RoundButton", Kit.box("round", Color(0.5, 0.48, 0.46), false, skin))
	t.set_stylebox("focus", "RoundButton", StyleBoxEmpty.new())
	t.set_type_variation("Seal", "Button")
	t.set_stylebox("normal", "Seal", Kit.box("seal_on", tint, false, skin))
	t.set_stylebox("hover", "Seal", Kit.box("seal_on", tint * hover, false, skin))
	t.set_stylebox("pressed", "Seal", Kit.box("seal_on", tint * Color(0.75, 0.8, 0.8), false, skin))
	t.set_stylebox("hover_pressed", "Seal", Kit.box("seal_on", tint * Color(0.75, 0.8, 0.8), false, skin))
	t.set_stylebox("disabled", "Seal", Kit.box("seal", tint, false, skin))
	t.set_stylebox("focus", "Seal", StyleBoxEmpty.new())
	t.set_stylebox("panel", "PanelContainer", Kit.box("frame", tint, false, skin))
	t.set_type_variation("BayPanel", "PanelContainer")
	t.set_stylebox("panel", "BayPanel", Kit.box("slot", metal, false, skin))
	t.set_type_variation("SlotLit", "PanelContainer")
	t.set_stylebox("panel", "SlotLit", Kit.box("slot_on", metal, false, skin))
	t.set_type_variation("Inset", "PanelContainer")
	t.set_stylebox("panel", "Inset", Kit.box("inset", metal, false, skin))
	t.set_stylebox("panel", "Panel", StyleBoxEmpty.new())
	t.set_color("font_color", "Label", p["text"])
	t.set_color("font_outline_color", "Label", Color(0, 0, 0, 0.75))
	t.set_constant("outline_size", "Label", 6)
	t.set_stylebox("background", "ProgressBar", Kit.box("bar_back", Color.WHITE, false, skin))
	t.set_stylebox("fill", "ProgressBar", Kit.box("bar_fill", Color.WHITE, true, skin))
	t.set_stylebox("separator", "HSeparator", Kit.box("divider", tint, false, skin))
	t.set_constant("separation", "HSeparator", 16)
	_themes[skin] = t
	return t


## Retired (2026-12-22): the wood / glass / iron bazaar theme from the baked skin pictures. Kept, not called.
static func theme_v1(skin: String) -> Theme:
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
	return t
