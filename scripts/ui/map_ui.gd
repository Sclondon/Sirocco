class_name MapUI
extends Control
## The star chart (the user, 2026-12-21: "The map UI needs to be redone and should show the galaxy and trade routes
## etc and your route if you select a place"): a holo-table over the Milky Way itself.
##   - The backdrop is the galaxy seen from above, baked once from the game's own stars and haze
##     (tools/bake_map.gd -> assets/galaxy/map.png, MAP_SIZE across round MAP_MID), so the systems sit on it exactly.
##   - On it: each system as its star in a ring of its house's colour with the house emblem (the throne and Sol
##     stand out), the three spice worlds with the fuel vial, the trade lanes faint, gate pairs as linked portals,
##     the destinations (black hole, nebulae, pulsar, the dying star, comets), danger as a red tint (Sable), your
##     ship and heading, and the traffic near you as moving dots.
##   - Drag to pan, pinch (or the wheel) to zoom from the whole galaxy down to one system, where it becomes the
##     system chart: orbits, planets, moons, the station.
##   - Tap a system, planet, station or destination to pick it (tap a picked system again to zoom to it): the route
##     is drawn (the fewest days, through gates where they save time; folding legs solid, cruising legs dashed,
##     each gate jump an arc), and a card shows days and the spice it burns against your tank, with a warning when
##     you can't make it, and a set-course key that hands the gate passages and the goal to Main.set_route.
## Look after the console's screen (its ink on dark glass, scanlines, Rajdhani). Layout, glyphs and numbers are
## Claude's picks (2026-12-21).
## Since the user's "rather than being a different screen, it should just zoom out and look down on the real galaxy"
## (2026-12-22) there is no drawn backdrop: opening flies the game's own camera up (MapCamera) and these marks are
## drawn over the real view, placed through that camera. The baked backdrop, grid and scanlines are retired (kept in
## the file, not drawn).

signal picked(i: int) # kept for old callers; the chart now sets routes itself (Main.set_route)
signal closed

const MAP_TEX := "res://assets/galaxy/map.png"
const MAP_MID := Vector2(0.0, 600.0) # the baked picture's middle (world x, z)
const MAP_SIZE := 12400.0 # and its width and height in world units
const INK := Color(0.55, 1.0, 0.95)
const DIM := Color(0.3, 0.6, 0.6, 0.6)
const BG := Color(0.0, 0.006, 0.01)
const GOLD := Color(1.0, 0.82, 0.4)
const FOLD_COL := Color(0.72, 0.52, 1.0)
const CRUISE_COL := Color(1.0, 0.8, 0.45)
const DANGER := Color(1.0, 0.18, 0.12)
const SPAN_MAX := 14000.0 # the furthest out (world units across the short side)
const SPAN_MIN := 260.0 # the closest in
const CRUISE_TAIL := 220.0 # the last stretch of each leg flown at cruise (the fold drops out short of worlds and gates)
const DAY_GOLD := 100.0 # a day of trading in gold, to weigh a tube's toll against the days and spice it saves (a190's estimate)
const FRONTS := 3 # the most front arrows shown (the coordinator: "at most the two or three best chances")

var main: Main
var focus := -1 # kept for old tools: the system the view is nearest when zoomed into one, else -1
var sel := {} # the picked place: {kind, i, pos, name, col, planet, goal}
var route := {} # its route: {legs: [{a, b, fold}], via: [{entry, mid, exit}], days, fuel, gates}
var _tex: Texture2D
var _body: Control
var _card: PanelContainer
var _card_glyph: Control
var _card_name: Label
var _card_fac: Control # the port's faction, its emblem (a picked system shows it in its glyph already)
var _card_rule: RuleMark # the port's rule, if it has one
var _card_want: Control # what the port wants, as symbols, once you have been there (Cards.want, RunState.want_ready)
var _card_port := -1
var _goods_tex := {}
var _days_l: Label
var _fuel_l: Label
var _toll_box: HBoxContainer # the highliners' tolls on the route (the user, 2026-12-22: "The high liners should charge a toll to pass through")
var _toll_l: Label
var _last_box: HBoxContainer # a distress signal's days left
var _last_l: Label
var _warn: Icon
var _fold_i: Icon
var _go: Button
var _go_icon: Icon
var _close: Button
var _home: Button
var _locate: Button
var _market: Button # the galactic market (the user, 2026-12-22: "The market button should be on the map screen instead")
var _vc := Vector2.ZERO # view centre (world x, z)
var _vs := 0.1 # UI units per world unit
var _want_c := Vector2.ZERO
var _want_s := 0.1
var _easing := false
var _touches := {} # index -> position
var _tap_from := Vector2.ZERO
var _tap_ok := false
var _pinch_d := 0.0
var _pinch_mid := Vector2.ZERO
var _hits: Array = [] # [screen point, radius, sel] drawn this frame, last on top
var _k := 1.0 # Skins.zoom: UI units per drawn unit, so lines and text keep their size on wide screens
var _t := 0.0
var _theme: Theme
var _mcam := MapCamera.new() # flies main.cam up to look down on the galaxy, and back
var hidden_kinds := {} # symbol kinds turned off from the legend
var _present := {} # symbol kinds drawn this frame (the legend lists only these)
var _blocked: Array[Rect2] = [] # buttons and panels this frame: names keep out from under them
var _legend_key: Button
var _legend: PanelContainer
var _legend_rows: Array[Button] = []
var _fronts: Array = [] # this frame's best chances (_best_fronts)
var _letters: Array = [] # this frame's order letters: [tap rect, demand index]
var _thief_box := Rect2() # the stolen hand's mark this frame (a tap sets course to it)
var _dcard: DemandCard # an opened order (made on first use)
var _rep: Button # the reputation key, beside the market's

const SPAN_SIGHTS := 5200.0 # plain stars as symbols, sights and gates only from this close in (world units across)
const SPAN_COMETS := 2600.0
const SPAN_TRAFFIC := 2600.0
## The legend's rows, in order: kind and its one or two words.
const LEGEND := [["you", "You"], ["route", "Route"], ["f0", "Ossuren"], ["f1", "Vael"], ["f2", "Karst"], ["f3", "Nacre"], ["f4", "Emperor"], ["neutral", "Neutral"],
	["star", "Unclaimed"], ["front", "Front"], ["order", "Order"], ["spice", "Spice"],
	["world", "World"], ["station", "Station"], ["gate", "Gate"], ["lane", "Trade"],
	["danger", "Danger"], ["ships", "Ships"], ["black_hole", "Black hole"],
	["pulsar", "Pulsar"], ["nebula", "Nebula"], ["dying_star", "Dying star"], ["comet", "Comet"],
	["distress", "Distress signal"]]

## A distress signal (a derelict, or a pirates' trap: never told apart): a red-orange beacon with rings spreading
## out slowly, faded as its days run out. One look for the chart, its card, the legend, the flight marks and the
## radar (`draw_beacon`).
const DISTRESS := Color(1.0, 0.42, 0.14)
const BEACON_PERIOD := 2.4 # seconds for a ring to spread out


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS # (the panel kit's art is 2x, mipmapped)
	_theme = _make_theme()
	if OS.get_cmdline_user_args().has("--territory-test"):
		territory_test = true
	# the territory washes: added light under every mark (deep colours over dark space read as a glow, not a stain)
	_terr_layer = Node2D.new() # (not a Control: scaling one draws it anew)
	_terr_layer.show_behind_parent = true
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_terr_layer.material = add
	_terr_layer.draw.connect(func() -> void: _draw_territory(_terr_layer))
	add_child(_terr_layer)
	_line_layer = Node2D.new()
	_line_layer.show_behind_parent = true # (over the washes, under every mark)
	_line_layer.draw.connect(_draw_lines)
	add_child(_line_layer)
	visibility_changed.connect(func() -> void:
		if not visible and main != null:
			_mute_galaxy(0.0)
		if not visible and _dcard != null:
			_dcard.visible = false)
	theme = _theme
	_body = Control.new()
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_body)
	_close = _key("cross")
	_close.pressed.connect(func() -> void: closed.emit())
	_home = _key("map")
	_home.name = "Home"
	_home.pressed.connect(func() -> void: _ease_to(_open_view()[0], _open_view()[1]))
	_locate = _key("locate")
	_locate.name = "Locate"
	_locate.pressed.connect(func() -> void:
		_ease_to(Vector2(main.ship.position.x, main.ship.position.z), maxf(_vs, _scale_for(2400.0))))
	_market = _key("graph")
	_market.name = "Market"
	_market.pressed.connect(func() -> void: main.hud.open_market())
	# the reputation key: your side's emblem (the race for the throne and your standing with each side)
	_rep = Button.new()
	_rep.name = "Reputation"
	_rep.focus_mode = Control.FOCUS_NONE
	_rep.custom_minimum_size = Vector2(104, 104)
	var rg := Control.new()
	rg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rg.draw.connect(func() -> void:
		var side := int(main.run.get("side")) if main != null and main.run != null and main.run.get("side") != null else 0
		_emblem_on(rg, side, rg.size * 0.5, 66.0))
	_rep.add_child(rg)
	_rep.pressed.connect(func() -> void: main.hud.open_rep())
	_body.add_child(_rep)
	_build_card()
	_build_legend()
	resized.connect(_fit)
	# hidden by anyone (Hud._hide_all too): the camera, console and markers are given back at once
	visibility_changed.connect(func() -> void:
		if not visible:
			_give_back())
	hide()


func _key(icon: String) -> Button:
	var b := Icon.button(icon, Vector2(104, 104), _ui_ink())
	_body.add_child(b)
	return b


## The legend: a key (three small symbols) opens a list of every symbol on the chart now, each with its name, drawn
## by the same _icon_on as the chart. Tapping a row hides or shows that kind (not "you").
func _build_legend() -> void:
	_legend_key = Button.new()
	_legend_key.name = "Legend"
	_legend_key.focus_mode = Control.FOCUS_NONE
	_legend_key.toggle_mode = true
	_legend_key.custom_minimum_size = Vector2(104, 104)
	var g := Control.new()
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	g.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	g.draw.connect(func() -> void:
		var s := g.size
		_icon_on(g, "neutral", s * Vector2(0.32, 0.3), 12.0, _ui_ink())
		_icon_on(g, "station", s * Vector2(0.32, 0.7), 11.0, _ui_ink())
		for y in [0.3, 0.7]:
			g.draw_line(s * Vector2(0.52, y), s * Vector2(0.8, y), Color(_ui_ink(), 0.8), 4.0, true))
	_legend_key.add_child(g)
	_legend_key.toggled.connect(func(on: bool) -> void:
		_legend.visible = on
		_fit())
	_body.add_child(_legend_key)
	_legend = PanelContainer.new()
	_legend.name = "LegendPanel"
	if not Skins.use_v1:
		_legend.theme_type_variation = "Inset" # (the kit's lighter glass well: the full frame is heavy for an overlay)
	_body.add_child(_legend)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_legend.add_child(sc)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	sc.add_child(col)
	for row: Array in LEGEND:
		var kind := String(row[0])
		var b := Button.new()
		b.name = "Row_" + kind
		b.set_meta("kind", kind)
		b.focus_mode = Control.FOCUS_NONE
		b.theme_type_variation = "LegendRow"
		b.custom_minimum_size = Vector2(300, 62)
		var ic := Control.new()
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ic.position = Vector2(8, 3)
		ic.size = Vector2(56, 56)
		ic.draw.connect(func() -> void:
			var c := Color(0.85, 0.9, 1.0)
			match kind:
				"f0", "f1", "f2", "f3", "f4":
					c = _faction_col(int(kind.substr(1)))
				"neutral":
					c = Color(0.85, 0.9, 1.0)
				"order":
					c = GOLD
				"front":
					c = _faction_col(int(main.run.side)) if main != null and main.run != null else GOLD
				"star":
					c = Color(1.0, 0.9, 0.7)
				"world":
					c = INK
				"station":
					c = Color(0.4, 1.0, 0.9)
				"gate":
					c = FOLD_COL
				"pulsar":
					c = Color(0.6, 0.8, 1.0)
				"nebula":
					c = Color(1.0, 0.5, 0.8)
				"dying_star":
					c = Color(0.5, 1.0, 0.8)
				"comet":
					c = Color(0.8, 0.95, 1.0)
				"distress":
					c = DISTRESS
			_icon_on(ic, kind, ic.size * 0.5, 17.0, c, {"faction": int(kind.substr(1))} if kind.begins_with("f") else {}))
		b.add_child(ic)
		var l := Label.new()
		l.text = String(row[1])
		Fonts.use_display(l, 32)
		var lfs := 32 # (the row is 300 wide, the words start at 78: shrink a long one rather than clip it)
		while lfs > 22 and Fonts.display().get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, lfs).x > 300.0 - 78.0 - 8.0:
			lfs -= 1
		l.add_theme_font_size_override("font_size", lfs)
		l.position = Vector2(78, 8)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(l)
		if kind.begins_with("f") and kind.length() == 2 and kind != "f%d" % Data.EMPEROR: # a side: its reputation page (Claude's pick over hiding its wash)
			b.pressed.connect(func() -> void: main.hud.open_rep(int(kind.substr(1))))
		elif kind != "you":
			b.pressed.connect(func() -> void:
				if hidden_kinds.has(kind):
					hidden_kinds.erase(kind)
				else:
					hidden_kinds[kind] = true
				b.modulate.a = 0.4 if hidden_kinds.has(kind) else 1.0
				queue_redraw())
		col.add_child(b)
		_legend_rows.append(b)
	_legend.hide()


## Only the rows for what the chart shows now (or what was turned off, so it can come back).
func _legend_step() -> void:
	if not _legend.visible:
		return
	var n := 0
	for b in _legend_rows:
		var kind := String(b.get_meta("kind"))
		var on := _present.has(kind) or hidden_kinds.has(kind)
		if b.visible != on:
			b.visible = on
			n += 1
	if n > 0:
		_fit()


func _build_card() -> void:
	_card = PanelContainer.new()
	_body.add_child(_card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	_card.add_child(col)
	var r1 := HBoxContainer.new()
	r1.add_theme_constant_override("separation", 14)
	col.add_child(r1)
	_card_glyph = Control.new()
	_card_glyph.custom_minimum_size = Vector2(72, 72)
	_card_glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card_glyph.draw.connect(func() -> void:
		if not sel.is_empty():
			_glyph_on(_card_glyph, sel, _card_glyph.size * 0.5, 30.0))
	r1.add_child(_card_glyph)
	_card_name = Label.new()
	Fonts.use_display(_card_name, 48)
	_card_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_card_name.clip_text = true
	_card_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	r1.add_child(_card_name)
	_card_fac = Control.new()
	_card_fac.custom_minimum_size = Vector2(56, 72)
	_card_fac.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card_fac.draw.connect(func() -> void:
		var f := _port_faction(_card_port)
		if f >= 0:
			_emblem_on(_card_fac, f, _card_fac.size * 0.5, 52.0))
	r1.add_child(_card_fac)
	_card_want = Control.new()
	_card_want.custom_minimum_size = Vector2(88, 72)
	_card_want.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card_want.draw.connect(func() -> void:
		_want_on(_card_want, _card_port, Rect2(Vector2.ZERO, _card_want.size)))
	_card_rule = RuleMark.new() # (a port with a rule says so before you fly there: Cards.RULES)
	_card_rule.custom_minimum_size = Vector2(80, 80)
	_card_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card_rule.hide()
	r1.add_child(_card_rule)
	r1.add_child(_card_want)
	_toll_box = HBoxContainer.new()
	_toll_box.add_theme_constant_override("separation", 8)
	_toll_box.add_child(Icon.make("coin", 48))
	_toll_l = Label.new()
	_toll_l.add_theme_font_size_override("font_size", 44)
	_toll_box.add_child(_toll_l)
	r1.add_child(_toll_box)
	# a distress signal's days left: a fading beacon and the days
	_last_box = HBoxContainer.new()
	_last_box.add_theme_constant_override("separation", 6)
	var lb := Control.new()
	lb.custom_minimum_size = Vector2(44, 52)
	lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lb.draw.connect(func() -> void:
		draw_beacon(lb, lb.size * 0.5, 20.0, 0.3, 0.6))
	_last_box.add_child(lb)
	_last_l = Label.new()
	_last_l.add_theme_font_size_override("font_size", 44)
	_last_l.add_theme_color_override("font_color", DISTRESS.lightened(0.25))
	_last_box.add_child(_last_l)
	_last_box.hide()
	r1.add_child(_last_box)
	var r2 := HBoxContainer.new()
	r2.add_theme_constant_override("separation", 10)
	col.add_child(r2)
	r2.add_child(Icon.make("day", 52))
	_days_l = Label.new()
	_days_l.add_theme_font_size_override("font_size", 44)
	_days_l.custom_minimum_size = Vector2(70, 0)
	r2.add_child(_days_l)
	_fold_i = Icon.make("fold", 48, FOLD_COL)
	r2.add_child(_fold_i)
	r2.add_child(Icon.make("fuel", 52))
	_fuel_l = Label.new()
	_fuel_l.add_theme_font_size_override("font_size", 44)
	_fuel_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r2.add_child(_fuel_l)
	_warn = Icon.make("warn", 52)
	r2.add_child(_warn)
	_go = Button.new()
	_go.name = "SetCourse"
	_go.focus_mode = Control.FOCUS_NONE
	_go.custom_minimum_size = Vector2(160, 100)
	_go_icon = Icon.make("course", 8.0, BG if Skins.use_v1 else Skins.pal("desert")["buy_text"])
	_go_icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_go_icon.offset_left = 0
	_go_icon.offset_right = 0
	_go_icon.offset_top = 14
	_go_icon.offset_bottom = -14
	_go.add_child(_go_icon)
	_go.theme_type_variation = "GoButton"
	_go.pressed.connect(_set_course)
	r2.add_child(_go)
	_card.hide()


## The ink of the chart's own keys: amber on the panel kit's bronze (teal on the retired holo plates).
func _ui_ink() -> Color:
	return INK if Skins.use_v1 else Icon.AMBER


## The chart's keys, card and legend on the panel kit (Skins' theme, desert: the chart is the ship's own, not a
## port's), set course the main teal action; the legend's rows stay flat. The holo plates are kept for --ui-v1.
func _make_theme() -> Theme:
	if Skins.use_v1:
		return _make_theme_v1()
	var t: Theme = Skins.theme("desert").duplicate()
	t.set_color("font_outline_color", "Label", Color(0, 0, 0, 0.8))
	t.set_constant("outline_size", "Label", 6)
	t.set_type_variation("GoButton", "Button")
	for st in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		t.set_stylebox(st, "GoButton", t.get_stylebox(st, "BuyButton"))
	# lit brighter than the kit's plain teal: on the card's dark glass it read dark on dark
	t.set_stylebox("normal", "GoButton", Kit.box("btn_main", Color(1.55, 1.6, 1.55)))
	t.set_stylebox("hover", "GoButton", Kit.box("btn_main", Color(1.75, 1.8, 1.75)))
	t.set_type_variation("LegendRow", "Button")
	var row := StyleBoxFlat.new()
	row.bg_color = Color(0, 0, 0, 0)
	row.set_corner_radius_all(10)
	t.set_stylebox("normal", "LegendRow", row)
	t.set_stylebox("hover", "LegendRow", row)
	var on: StyleBoxFlat = row.duplicate()
	on.bg_color = Color(Icon.AMBER, 0.12)
	t.set_stylebox("pressed", "LegendRow", on)
	t.set_stylebox("focus", "LegendRow", StyleBoxEmpty.new())
	return t


func _make_theme_v1() -> Theme:
	var t := Theme.new()
	t.default_font = Skins.font()
	t.default_font_size = 34
	t.set_color("font_color", "Label", Color(0.85, 1.0, 0.97))
	t.set_color("font_outline_color", "Label", Color(0, 0, 0, 0.8))
	t.set_constant("outline_size", "Label", 6)
	var plate := func(bg: Color, edge: Color, w: int) -> StyleBoxFlat:
		var s := StyleBoxFlat.new()
		s.bg_color = bg
		s.border_color = edge
		s.set_border_width_all(w)
		s.set_corner_radius_all(10)
		s.content_margin_left = 16
		s.content_margin_right = 16
		s.content_margin_top = 10
		s.content_margin_bottom = 10
		return s
	t.set_stylebox("normal", "Button", plate.call(Color(0.03, 0.14, 0.15, 0.9), Color(INK, 0.7), 3))
	t.set_stylebox("hover", "Button", plate.call(Color(0.05, 0.2, 0.21, 0.92), INK, 3))
	t.set_stylebox("pressed", "Button", plate.call(Color(0.1, 0.32, 0.32, 0.95), INK, 3))
	t.set_stylebox("disabled", "Button", plate.call(Color(0.03, 0.08, 0.09, 0.8), Color(INK, 0.25), 2))
	t.set_type_variation("GoButton", "Button")
	t.set_stylebox("normal", "GoButton", plate.call(Color(INK, 0.85), Color(1, 1, 1, 0.9), 3))
	t.set_stylebox("hover", "GoButton", plate.call(Color(INK.lightened(0.2), 0.9), Color.WHITE, 3))
	t.set_stylebox("pressed", "GoButton", plate.call(INK.lightened(0.4), Color.WHITE, 3))
	t.set_stylebox("disabled", "GoButton", plate.call(Color(0.2, 0.3, 0.3, 0.6), Color(INK, 0.25), 2))
	t.set_type_variation("LegendRow", "Button")
	var row: StyleBoxFlat = plate.call(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0)
	t.set_stylebox("normal", "LegendRow", row)
	t.set_stylebox("hover", "LegendRow", row)
	t.set_stylebox("pressed", "LegendRow", plate.call(Color(INK, 0.12), Color(0, 0, 0, 0), 0))
	t.set_stylebox("focus", "LegendRow", StyleBoxEmpty.new())
	var panel: StyleBoxFlat = plate.call(Color(0.01, 0.05, 0.06, 0.92), Color(INK, 0.55), 3)
	panel.set_corner_radius_all(16)
	panel.content_margin_left = 22
	panel.content_margin_right = 22
	panel.content_margin_top = 16
	panel.content_margin_bottom = 16
	panel.shadow_color = Color(INK, 0.12)
	panel.shadow_size = 10
	t.set_stylebox("panel", "PanelContainer", panel)
	return t


# ---------------------------------------------------------------- open, fit, view

## Opens on the whole map (keeping the picked place and its route, if any).
func open() -> void:
	show()
	_fit()
	var f := _open_view()
	_vc = f[0]
	_vs = f[1]
	_easing = false
	_touches.clear()
	if not sel.is_empty():
		_pick(sel, false)
	_mcam.main = main
	_mcam.begin()
	modulate.a = 0.0
	queue_redraw()


## Forgets the picked place, its route and its card (Main.start_run: a new run opens the chart with no pick).
func clear_pick() -> void:
	sel = {}
	route = {}
	if _card != null:
		_card.hide()


## Main.close_map asks first: true while the camera flies back down to the ship (Main.close_map is called again
## when it lands), false when the chart can close now.
func swoop_back() -> bool:
	if not _mcam.engaged:
		return false
	_mcam.back()
	_touches.clear()
	_easing = false
	return true


## The camera exactly as it was, and the console and markers back.
func _give_back() -> void:
	_mcam.release()
	if main == null or main.hud == null:
		return
	if main.hud.console != null:
		main.hud.console.position.y = 0.0
		main.hud.console.modulate.a = 1.0
		main.hud.console.visible = true
	if main.hud.markers != null:
		main.hud.markers.visible = true


## The move up or down: the camera, the chart fading in over it, the console sliding off the bottom.
func _swoop(delta: float) -> void:
	var cam: Camera3D = main.cam
	var side := size.x if cam.keep_aspect == Camera3D.KEEP_WIDTH else size.y
	if _mcam.step(delta, Vector3(_vc.x, 0.0, _vc.y), MapCamera.height_for(side / _vs)):
		_mute_galaxy(0.0)
		main.close_map() # landed back on the ship
		return
	var e := _mcam.ease_t()
	_mute_galaxy(e * (1.0 - _close_in()))
	# the marks come in over the last part of the move up, and go over the first part of the move down
	modulate.a = clampf((e - 0.55) / 0.4, 0.0, 1.0)
	var con: Console = main.hud.console
	if con != null:
		con.visible = _mcam.t < 1.0 # (hidden it takes no touches: it reads them before any button here)
		con.position.y = (con.size.y - con.top()) * 1.15 * e
		con.modulate.a = 1.0 - e
	if main.hud.markers != null:
		main.hud.markers.visible = false


## Taking touches only while the camera is still over the chart (not mid-move).
func _settled() -> bool:
	return _mcam.engaged and _mcam.dir == 0


## Kept for old tools: s >= 0 eases onto system s, -1 back to the whole map.
func zoom(s: int, snap := false) -> void:
	var c: Vector2
	var sc: float
	if s < 0:
		var f := _fit_all()
		c = f[0]
		sc = f[1]
	else:
		var p := Data.system_pos(s)
		c = Vector2(p.x, p.z)
		sc = _scale_for(Data.system_reach(s) * 2.3)
	if snap:
		_vc = c
		_vs = sc
		_easing = false
	else:
		_ease_to(c, sc)
	queue_redraw()


func _fit() -> void:
	_k = Skins.zoom(self)
	_body.scale = Vector2(_k, _k)
	_body.size = size / _k
	var w := _body.size
	_close.position = Vector2(w.x - 104 - 20, 20)
	var wide := w.x > w.y * 1.05
	# two columns of keys: on the left home, locate and the legend; on the right close, the market and reputation
	_home.position = Vector2(20, 20)
	_locate.position = Vector2(20, 20 + 104 + 16)
	_legend_key.position = Vector2(20, 20 + 2 * (104 + 16))
	_market.position = Vector2(w.x - 104 - 20, 20 + 104 + 16)
	_rep.position = Vector2(w.x - 104 - 20, 20 + 2 * (104 + 16))
	_card.custom_minimum_size = Vector2(minf(640.0, w.x * 0.45) if wide else w.x - 40.0, 0)
	_card.reset_size()
	_card.position = Vector2(w.x - _card.size.x - 20, w.y - _card.size.y - 20) if wide else Vector2(20, w.y - _card.size.y - 20)
	# the legend's list: under its key (held sideways: beside the left column, from the top)
	var lx := (20.0 + 104 + 16) if wide else 20.0
	var ly := 20.0 if wide else _legend_key.position.y + 104 + 12
	var bottom := (_card.position.y - 12) if _card.visible and not wide else w.y - 20
	if wide and _card.visible:
		bottom = _card.position.y - 12
	var rows := 0
	for b in _legend_rows:
		if b.visible:
			rows += 1
	_legend.position = Vector2(lx, ly)
	var pad := 8.0 + _legend.get_theme_stylebox("panel").get_minimum_size().y
	_legend.size = Vector2(340, minf(rows * 64.0 + pad, maxf(bottom - ly, 200.0)))


## The opening view: the war, every held province, Corith, Sol and the core on screen (the coordinator, 2026-12-23:
## "open a little closer on the factions, core and Sol", the farthest unclaimed systems left for a pinch out).
func _open_view() -> Array:
	return _fit_all(true)


## Shows faction f's territory: eased to frame every system it holds (from the reputation page's map key).
func show_faction(f: int) -> void:
	var r := Rect2()
	var first := true
	for s in Data.SYSTEMS.size():
		if _fac(s) != f:
			continue
		var p := Data.system_pos(s)
		var q := Rect2(Vector2(p.x, p.z) - Vector2.ONE * _prov_r(s, 1.0), Vector2.ONE * 2.0 * _prov_r(s, 1.0))
		r = q if first else r.merge(q)
		first = false
	if first:
		return
	var room := size - Vector2(300, 300) * _k
	_ease_to(r.get_center(), minf(room.x / r.size.x, room.y / r.size.y))


## The view centre and scale that show every system and the core, clear of the keys and the card.
func _fit_all(war := false) -> Array:
	var r := Rect2(Vector2.ZERO, Vector2.ZERO)
	for s in Data.SYSTEMS.size():
		if war and _fac(s) < 0 and not _is_throne(s):
			continue
		var p := Data.system_pos(s)
		var e := _prov_r(s, 1.0) if war else Data.system_reach(s)
		r = r.expand(Vector2(p.x, p.z) - Vector2.ONE * e)
		r = r.expand(Vector2(p.x, p.z) + Vector2.ONE * e)
	# portrait: under the two columns of keys; sideways: between them
	var wide := size.x > size.y * 1.05
	var top := 0.0 if wide else 380.0 * _k # (centred in the free height under the key columns)
	var room := size - (Vector2(300, 30) if wide else Vector2(30, 30)) * _k - Vector2(0, top)
	var sc := minf(room.x / r.size.x, room.y / r.size.y)
	return [r.get_center() - Vector2(0, top * 0.5 / sc), sc]


## The scale that shows `span` world units across the screen's short side.
func _scale_for(span: float) -> float:
	return minf(size.x, size.y) / span


func _ease_to(c: Vector2, sc: float) -> void:
	_want_c = c
	_want_s = clampf(sc, _scale_for(SPAN_MAX), _scale_for(SPAN_MIN))
	_easing = true


## Where a place shows on the chart: through the camera, so the marks sit on the real view. Behind the camera: far
## off screen.
func _to_screen(p: Vector3) -> Vector2:
	if not _mcam.engaged:
		return size * 0.5 + (Vector2(p.x, p.z) - _vc) * _vs
	if absf(p.y) < 0.01 and _flat():
		return _flat_o + Vector2(p.x, p.z) * _flat_k
	return _project(p)


## Looking straight down (the chart settled), the flown plane lands on the screen as a scale and a shift: read once a
## frame off the camera itself, so thousands of points need no projecting of their own.
var _flat_at := -1
var _flat_ok := false
var _flat_k := 1.0
var _flat_o := Vector2.ZERO
var _inv_at := -1
var _inv := Transform2D.IDENTITY


func _flat() -> bool:
	var f := Engine.get_process_frames()
	if _flat_at != f:
		_flat_at = f
		_flat_ok = _mcam.engaged and _mcam.dir == 0 and _mcam.t >= 1.0
		if _flat_ok:
			var c := Vector3(_vc.x, 0.0, _vc.y)
			var a := _project(c)
			var step := 0.25 * minf(size.x, size.y) / maxf(_vs, 1e-6)
			var b := _project(c + Vector3(step, 0.0, 0.0))
			_flat_k = (b.x - a.x) / step
			_flat_o = a - Vector2(c.x, c.z) * _flat_k
			_flat_ok = _flat_k > 0.0 and a.x > -9e4
	return _flat_ok


## A point as drawn in the world (already at its height) onto the chart.
func _project(q: Vector3) -> Vector2:
	var cam: Camera3D = main.cam
	if cam.is_position_behind(q):
		return Vector2(-1e5, -1e5)
	var f := Engine.get_process_frames()
	if _inv_at != f:
		_inv_at = f
		_inv = get_global_transform_with_canvas().affine_inverse()
	return _inv * cam.unproject_position(q)


func _to_world(sp: Vector2) -> Vector2:
	return _vc + (sp - size * 0.5) / _vs


## 0 on the whole map, 1 on one system: the system chart fades in.
func _close_in() -> float:
	var span := minf(size.x, size.y) / _vs
	return clampf((3200.0 - span) / 1800.0, 0.0, 1.0)


func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	_step_territory(delta)
	_swoop(delta)
	_flat_at = -1 # (the camera has just been placed)
	if not visible:
		return
	_legend_step()
	_distress_step()
	if _easing:
		var k := 1.0 - exp(-delta * 7.0)
		# ease the scale in log space and keep the centre moving with it
		_vs = exp(lerpf(log(_vs), log(_want_s), k))
		_vc = _vc.lerp(_want_c, k)
		if _vc.distance_to(_want_c) * _vs < 0.5 and absf(_vs - _want_s) < _want_s * 0.002:
			_vc = _want_c
			_vs = _want_s
			_easing = false
	var c := _close_in()
	focus = Data.system_at(Vector3(_vc.x, 0.0, _vc.y)) if c > 0.5 else -1
	_step_layers()
	queue_redraw()


# ---------------------------------------------------------------- the layers that stand still
# The washes, and the borders and lanes, are pictures of the world that change only with the war or the legend. Each is
# a layer of its own drawn once and then only moved: a drag shifts it, a pinch scales it (lines up to LINE_STRETCH
# wider or thinner until the pinch rests or passes that, then drawn anew at their width). While the camera swoops
# (not straight down yet) they are drawn every frame. Before (2026-12-26): both every frame, 25 ms of a desktop frame.
const LINE_STRETCH := 1.2
var _line_layer: Node2D
var _terr_sig: Array = []
var _line_sig: Array = []
var _terr_k := 0.0 # the scale and shift each was drawn at
var _terr_o := Vector2.ZERO
var _line_k := 0.0
var _line_o := Vector2.ZERO
var _last_k := 0.0


func _step_layers() -> void:
	_build_provinces()
	if not _flat():
		_terr_sig = []
		_line_sig = []
		for l: Node2D in [_terr_layer, _line_layer]:
			l.position = Vector2.ZERO
			l.scale = Vector2.ONE
			l.queue_redraw()
		return
	var still := absf(_flat_k - _last_k) <= _flat_k * 1e-5
	_last_k = _flat_k
	var ts: Array = [size, _shape_sig]
	var ls: Array = [size, _k, _shape_sig, _shown("lane"), snappedf(_close_in(), 0.05), main.lanes.routes.size() if main.lanes != null else 0]
	for s: int in _prov:
		var e: Dictionary = _terr[s]
		var f := int(_prov[s]["f"])
		var on := _shown("f%d" % f)
		ts.append([on, roundi(float(e["k"]) * 100.0), roundi(float(e["rk"]) * 100.0), (e["col"] as Color).to_rgba32(), (e["rc"] as Color).to_rgba32(), _fac(s)])
		ls.append([f, on, roundi(float(e["k"]) * 50.0)])
	if ts != _terr_sig:
		_terr_sig = ts
		_terr_k = _flat_k
		_terr_o = _flat_o
		_terr_layer.queue_redraw()
	var k := _flat_k / maxf(_line_k, 1e-9)
	var far := (_flat_o - _line_o * k + size * 0.5 * (k - 1.0)).abs() # (how far the drawn middle has gone)
	if ls != _line_sig or k > LINE_STRETCH or k < 1.0 / LINE_STRETCH or (still and absf(k - 1.0) > 1e-4) \
			or far.x > size.x * 0.8 or far.y > size.y * 0.8:
		_line_sig = ls
		_line_k = _flat_k
		_line_o = _flat_o
		k = 1.0
		_line_layer.queue_redraw()
	_terr_layer.scale = Vector2.ONE * (_flat_k / _terr_k)
	_terr_layer.position = _flat_o - _terr_o * (_flat_k / _terr_k)
	_line_layer.scale = Vector2.ONE * k
	_line_layer.position = _flat_o - _line_o * k


func _draw_lines() -> void:
	if main == null or main.run == null:
		return
	RenderingServer.canvas_item_set_custom_rect(_line_layer.get_canvas_item(), true, Rect2(-1e6, -1e6, 2e6, 2e6)) # (a triangle array gives its item no box to
	# cull by: moved up or left, the layer was gone; and a redraw forgets it, so it is set here)
	_batching = true
	_draw_borders()
	_flush(_line_layer)
	_draw_lanes(_close_in(), minf(size.x, size.y) / _vs)
	_flush(_line_layer)
	_batching = false


## Near enough the chart to draw into a layer that may be dragged a screen's width before it is drawn again.
func _by_screen(r: Rect2) -> bool:
	return r.grow(4.0).intersects(Rect2(-size, size * 3.0))


# ---------------------------------------------------------------- touches

func _gui_input(event: InputEvent) -> void:
	if not _settled():
		accept_event()
		return
	if event is InputEventScreenTouch:
		var e := event as InputEventScreenTouch
		if e.pressed:
			_touches[e.index] = e.position
			if _touches.size() == 1:
				_tap_from = e.position
				_tap_ok = true
			else:
				_tap_ok = false
				_pinch_start()
		else:
			if _tap_ok and _touches.size() == 1 and e.position.distance_to(_tap_from) < 24.0 * _k:
				_tap(e.position)
			_touches.erase(e.index)
			if _touches.size() >= 2:
				_pinch_start()
		accept_event()
	elif event is InputEventScreenDrag:
		var e := event as InputEventScreenDrag
		if not _touches.has(e.index):
			return
		_touches[e.index] = e.position
		_easing = false
		if _touches.size() == 1:
			_vc -= e.relative / _vs
			if e.position.distance_to(_tap_from) > 24.0 * _k:
				_tap_ok = false
		else:
			var pts: Array = _touches.values()
			var a: Vector2 = pts[0]
			var b: Vector2 = pts[1]
			var d := a.distance_to(b)
			var mid := (a + b) * 0.5
			if _pinch_d > 1.0:
				_zoom_at(_pinch_mid, d / _pinch_d)
				_vc -= (mid - _pinch_mid) / _vs
			_pinch_d = d
			_pinch_mid = mid
		accept_event()
	elif event is InputEventMouseButton and event.pressed:
		var e := event as InputEventMouseButton
		if e.button_index == MOUSE_BUTTON_WHEEL_UP:
			_easing = false
			_zoom_at(e.position, 1.15)
			accept_event()
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_easing = false
			_zoom_at(e.position, 1.0 / 1.15)
			accept_event()


func _pinch_start() -> void:
	var pts: Array = _touches.values()
	_pinch_d = (pts[0] as Vector2).distance_to(pts[1])
	_pinch_mid = ((pts[0] as Vector2) + (pts[1] as Vector2)) * 0.5


## Zoom by f keeping the world point under `at` where it is.
func _zoom_at(at: Vector2, f: float) -> void:
	var w := _to_world(at)
	_vs = clampf(_vs * f, _scale_for(SPAN_MAX), _scale_for(SPAN_MIN))
	_vc = w - (at - size * 0.5) / _vs


func _tap(at: Vector2) -> void:
	if _thief_box.has_area() and _thief_box.has_point(at): # the thieves with your hand
		_hunt()
		return
	for l: Array in _letters: # an order letter first: it opens
		if (l[0] as Rect2).has_point(at):
			_open_order(int(l[1]))
			return
	var best = null
	var best_d := INF
	for h in _hits:
		var d := (h[0] as Vector2).distance_to(at) - float(h[1])
		if d < 34.0 * _k and d < best_d + 6.0 * _k:
			best_d = minf(best_d, d)
			best = h[2]
	if best == null:
		return
	var s: Dictionary = best
	if not sel.is_empty() and s["kind"] == "system" and sel["kind"] == "system" and s["i"] == sel["i"]:
		zoom(s["i"]) # a second tap on a picked system zooms to it
		return
	_pick(s, true)
	if String(s["kind"]) == "planet": # a world: its lore page, over the chart (the user, 2026-12-25)
		main.hud.open_planet(int(s["i"]))


# ---------------------------------------------------------------- picking and routes

func _pick(s: Dictionary, _user: bool) -> void:
	sel = s
	route = plan(s["goal"])
	_card.show()
	_card_name.text = String(s["name"])
	_card_glyph.queue_redraw()
	_card_port = int(s.get("planet", -1))
	_card_fac.visible = String(s["kind"]) != "system" and _port_faction(_card_port) >= 0
	_card_want.visible = _card_port >= 0 and Data.is_market(_card_port) and main.run != null \
		and _card_port < main.run.visited.size() and main.run.visited[_card_port]
	_card_fac.queue_redraw()
	_card_want.queue_redraw()
	_card_rule.rule = main.run.rule_at(_card_port) if main.run != null and String(s["kind"]) != "system" else ""
	_card_rule.visible = _card_rule.rule != ""
	_days_l.text = str(route["days"])
	var need := float(route["fuel"])
	var have := main.run.fuel if main.run != null else 0.0
	_fuel_l.text = "%s / %d" % [_num(need), floori(have + 0.001)]
	var short := need > have + 0.01
	_fuel_l.modulate = Color(1.0, 0.45, 0.4) if short else Color.WHITE
	var toll := int(route.get("toll", 0))
	_toll_box.visible = toll > 0
	_toll_l.text = str(toll)
	var soon := INF
	for v: Dictionary in route.get("via", []):
		soon = minf(soon, float(v.get("leaves", INF)))
	if soon <= Gates.NEXT_AHEAD: # (a tube on the way leaves soon: its days left beside the toll)
		_toll_l.text = "%d  %dd" % [toll, ceili(soon)]
	var broke := main.run != null and toll > main.run.gold
	_toll_l.modulate = Color(1.0, 0.45, 0.4) if broke else Color.WHITE
	_warn.visible = short or broke
	_fold_i.visible = bool(route["folds"])
	_last_box.visible = String(s["kind"]) == "distress"
	# a signal that falls silent before you could get there: the days in red, the course key dimmed (still usable).
	# (Folding doesn't help: the calendar runs by distance flown, FoldDrive.day_rate.)
	var late := _last_box.visible and int(route["days"]) > ceili(float(s.get("left", 0.0)))
	_days_l.modulate = Color(1.0, 0.45, 0.4) if late else Color.WHITE
	_go.modulate.a = 0.45 if late else 1.0
	if _last_box.visible:
		_last_l.text = "%dd" % ceili(float(s.get("left", 0.0)))
	var same := _is_course(s)
	_go_icon.set_kind("check" if same else "course", BG)
	_go.disabled = same
	_fit.call_deferred()



## Port p's faction now: whoever holds its system (live, _holder).
func _port_faction(p: int) -> int:
	return _fac(Data.planet_system(p)) if p >= 0 and Data.planet_system(p) >= 0 else -1 # (a waystation is nobody's)


## Port p's want as symbols (Cards.want: one faction's cards, a pair of one commodity, a run, matching sets, the spices),
## dimmed while it is sated (RunState.want_ready).
func _want_on(ci: CanvasItem, p: int, box: Rect2) -> void:
	if p < 0 or main.run == null:
		return
	var w := Cards.want(p)
	var a := 1.0 if main.run.want_ready(p) else 0.35
	var h := box.size.y * 0.78
	var cw := h * 0.6
	var mid := box.get_center()
	var ink := Color(INK, a)
	var card := func(c: Vector2, hh: float) -> Rect2:
		var r := Rect2(c - Vector2(cw, hh) * 0.5, Vector2(cw, hh))
		_c_rect(ci, r, Color(PLATE, 0.9 * a))
		_c_rect(ci, r, ink, false, 2.0)
		return r
	match String(w.get("kind", "")):
		"suit": # a fan of that faction's cards
			card.call(mid + Vector2(-cw * 0.35, 0), h)
			var r: Rect2 = card.call(mid + Vector2(cw * 0.35, 0), h)
			_emblem_on(ci, int(w["suit"]), r.get_center(), cw * 0.9, a)
		"rank": # a pair of one good
			card.call(mid + Vector2(-cw * 0.35, 0), h)
			var r: Rect2 = card.call(mid + Vector2(cw * 0.35, 0), h)
			var g := int(Cards.RANK_GOOD[int(w["rank"]) - 2])
			_good_icon(ci, g, r.get_center(), cw * 0.95, a)
		"runs": # three cards stepping up
			for k in 3:
				card.call(mid + Vector2((k - 1) * cw * 0.7, (1 - k) * h * 0.08), h * (0.8 + 0.1 * k))
		"sets": # two alike, side by side
			for k in 2:
				var r: Rect2 = card.call(mid + Vector2((k - 0.5) * cw * 1.15, 0), h)
				_c_circle(ci, r.get_center(), cw * 0.16, ink, true, -1.0, true)
		"faces": # the spices
			var r: Rect2 = card.call(mid, h)
			_good_icon(ci, 1, r.get_center(), cw * 0.95, a)


func _good_icon(ci: CanvasItem, g: int, at: Vector2, size_px: float, a: float) -> void:
	var name := String(Data.GOODS[g]["name"]).to_lower()
	if not _goods_tex.has(name):
		var path := "res://assets/ui/goods/%s.png" % name
		_goods_tex[name] = load(path) if ResourceLoader.exists(path) else null
	var tex: Texture2D = _goods_tex[name]
	if tex != null:
		_c_texture_rect(ci, tex, Rect2(at - Vector2(size_px, size_px) * 0.5, Vector2(size_px, size_px)), false, Color(1, 1, 1, a))
	else:
		_c_circle(ci, at, size_px * 0.2, Color(INK, a), true, -1.0, true)

func _num(v: float) -> String:
	return str(ceili(v)) if v >= 10.0 else "%.1f" % v


func _is_course(s: Dictionary) -> bool:
	if main == null:
		return false
	if int(s["planet"]) >= 0:
		return main.course == int(s["planet"])
	return main.course < 0 and main.course_goal != Vector3.INF and main.course_goal.distance_to(s["goal"]) < 1.0


## Sets a course to planet i the way the chart's set-course key would (gates and a layer change planned by plan()),
## for other screens such as the market panel: main.hud.map.course_to(i).
func course_to(i: int, leave_chart := true) -> void:
	var s := _sel_planet(i)
	var r := plan(s["goal"])
	var via: Array[Dictionary] = []
	for v: Dictionary in r["via"]:
		via.append(v)
	main.set_route(i, s["goal"], via, leave_chart)


## A course set from the market over the chart: set it without leaving the chart, pick it and show the whole route.
func course_on_chart(i: int) -> void:
	var s := _sel_planet(i)
	_pick(s, true)
	var via: Array[Dictionary] = []
	for v: Dictionary in route["via"]:
		via.append(v)
	main.set_route(i, s["goal"], via, false)
	_pick(s, true) # (again, now it is the course: the card shows it set)
	var a := Vector2(main.ship.position.x, main.ship.position.z)
	var b := Vector2((s["goal"] as Vector3).x, (s["goal"] as Vector3).z)
	_ease_to((a + b) * 0.5, _scale_for(maxf(a.distance_to(b) * 1.6, 2400.0)))


func _set_course() -> void:
	if sel.is_empty():
		return
	var via: Array[Dictionary] = []
	for v: Dictionary in route["via"]:
		via.append(v)
	main.set_route(int(sel["planet"]), sel["goal"], via)
	closed.emit()


## The fastest way from the ship to goal: straight, or through one or two highliner pairs where that saves days
## (a passage costs Gates.gate_days) and their spice and tolls are worth it (scored in days, DAY_GOLD gold a day). Legs
## fold where the ship has the drive, except the last CRUISE_TAIL of each (the drive drops out short of worlds and
## gates). {legs, via, days, fuel, folds, toll}. Tubes cost their highliner's toll (Gates.toll): a way whose tolls come
## to more than the gold carried is passed over. A tube that will have left before the ship gets to it, or is under
## way, is no way; each via carries its gate, the stop it was found at (Main replans when it moves on) and the days
## before it leaves (`leaves`, for the card).
func plan(goal: Vector3) -> Dictionary:
	var run := main.run
	var start := main.ship.position
	var speed := maxf(run.max_speed(), 1.0)
	var per_day := speed * Main.DAY_SECONDS
	var gd := main.gates.gate_days if main.gates != null else 2.0
	var mouths: Array = [] # [entry, mid, exit, toll, gate, stop, days left]
	if main.gates != null:
		for i in main.gates.gates.size():
			if not main.gates.still(i, main.gates.stop_of(i)):
				continue
			var g: Dictionary = main.gates.gates[i]
			var ax: Vector3 = g["axis"]
			var left := main.gates.days_left(i) if main.gates.parked(i) else INF
			for sgn in [-1.0, 1.0]:
				var entry: Vector3 = main.gates.entry(i, sgn)
				var exit: Vector3 = g["pos"] + main.gates.offset(i) + ax * sgn * (Gates.HALF + 60.0)
				mouths.append([entry, g["pos"], exit, main.gates.toll(i), i, main.gates.stop_of(i), left])
	var folds := ShipModules.components(run).has("fold")
	var cruise_u := Data.burn(1.0, false, run.kind, 0) / speed
	var fold_mult := main.fold.speed_mult if main.fold != null else 8.0
	var fold_u := Data.burn(0.0, true, run.kind, 0) / (speed * fold_mult)
	# Each way is scored days + (tolls - spice saved x its price) / DAY_GOLD, so a tube is taken only when the days it
	# saves are worth its toll (a190's rule, the coordinator's ask). Spice saved is against the straight way, priced
	# per tank unit at the common grade's base. A way through tubes you can't pay for is no way (the long way instead).
	var gold: int = run.gold if run != null else 0
	var tank_price := float(Data.good_base(Data.SPICES[0])) / maxf(Data.fuel_per(Data.SPICES[0]), 0.01)
	# a leg's cost in score: its days plus its spice in days' gold (cruise for its last CRUISE_TAIL when folding)
	var k_cruise := cruise_u * tank_price / DAY_GOLD + 1.0 / per_day
	var k_fold := (fold_u if folds else cruise_u) * tank_price / DAY_GOLD + 1.0 / per_day
	var tail_l := CRUISE_TAIL if folds else INF
	var leg_cost := func(seg: float) -> float:
		var t := minf(seg, tail_l)
		return t * k_cruise + (seg - t) * k_fold
	var tails: Array[float] = [] # per mouth: from its exit to the goal
	for m in mouths:
		tails.append(leg_cost.call((m[2] as Vector3).distance_to(goal)))
	var best: Array = [] # mouths used
	var best_score: float = leg_cost.call(start.distance_to(goal))
	for ia in mouths.size():
		var a: Array = mouths[ia]
		var t1 := int(a[3])
		if t1 > gold:
			continue
		var ha := start.distance_to(a[0])
		if ha / per_day >= float(a[6]): # (gone before you get there)
			continue
		var head: float = leg_cost.call(ha)
		var c1: float = head + tails[ia] + gd + t1 / DAY_GOLD
		if c1 < best_score - 0.25:
			best_score = c1
			best = [a]
		var ax: Vector3 = a[2]
		for ib in mouths.size():
			var b: Array = mouths[ib]
			if ib == ia or int(b[4]) >> 1 == int(a[4]) >> 1 or t1 + int(b[3]) > gold:
				continue
			var s3 := ax.distance_to(b[0])
			if (ha + s3) / per_day + gd >= float(b[6]):
				continue
			var t3 := minf(s3, tail_l)
			var c2: float = head + t3 * k_cruise + (s3 - t3) * k_fold + tails[ib] + 2.0 * gd + (t1 + int(b[3])) / DAY_GOLD
			if c2 < best_score - 0.25:
				best_score = c2
				best = [a, b]
	var legs: Array = []
	var via: Array = []
	var at := start
	for m in best:
		legs.append({"a": at, "b": m[0]})
		via.append({"entry": m[0], "mid": m[1], "exit": m[2], "toll": m[3], "gate": m[4], "stop": m[5], "leaves": m[6]})
		at = m[2]
	legs.append({"a": at, "b": goal})
	var toll := 0
	for m in best:
		toll += int(m[3])
	var fuel := 0.0
	var dist := 0.0
	for l: Dictionary in legs:
		var seg := (l["a"] as Vector3).distance_to(l["b"])
		dist += seg
		var tail := minf(seg, CRUISE_TAIL) if folds else seg
		l["fold"] = folds and seg > CRUISE_TAIL
		l["tail"] = tail
		fuel += tail * cruise_u + (seg - tail) * fold_u
	return {"legs": legs, "via": via, "days": ceili(dist / per_day + best.size() * gd), "fuel": fuel, "folds": folds and dist > CRUISE_TAIL * legs.size(), "toll": toll}


## The market planet a system's pick leads to: its capital, else its first port, else -1.
static func capital(s: int) -> int:
	var first := -1
	for i in Data.PLANETS.size():
		if Data.planet_system(i) != s or not Data.is_market(i):
			continue
		if bool(Data.PLANETS[i].get("capital", false)):
			return i
		if first < 0:
			first = i
	return first


func _sel_system(s: int) -> Dictionary:
	var cap := capital(s)
	var goal := Data.planet_pos(cap) if cap >= 0 else Data.system_pos(s)
	return {"kind": "system", "i": s, "pos": Data.system_pos(s), "name": Data.system_name(s), "col": _house_col(s),
		"planet": cap, "goal": goal}


func _sel_planet(i: int) -> Dictionary:
	return {"kind": "planet", "i": i, "pos": Data.planet_pos(i), "name": Data.planet_name(i), "col": Data.planet_color(i),
		"planet": i, "goal": Data.planet_pos(i)}


## A picked distress signal keeps its days left; once it has gone silent the pick and its card go.
func _distress_step() -> void:
	if sel.is_empty() or String(sel["kind"]) != "distress":
		return
	for d: Dictionary in distress(main):
		if int(d["id"]) == int(sel["i"]):
			var s := _sel_distress(d)
			sel["left"] = s["left"]
			sel["life_k"] = s["life_k"]
			_last_l.text = "%dd" % ceili(float(s["left"]))
			return
	clear_pick()


## A distress signal as a pick: a stop in open space (planet -1, the planner goes to its point like any other).
func _sel_distress(d: Dictionary) -> Dictionary:
	var life := maxf(float(d.get("life", 1.0)), 0.01)
	var left := maxf(float(d.get("left", 0.0)), 0.0)
	return {"kind": "distress", "i": int(d["id"]), "pos": d["pos"], "name": "Distress signal", "col": DISTRESS,
		"planet": -1, "goal": d["pos"], "left": left, "life_k": clampf(left / life, 0.0, 1.0)}


## The distress signals the player has heard (acd1e's Derelicts, `main.lanes.piracy.wrecks.signals()`: {id, pos,
## left, life} each; never whether it is a trap). Empty while that part is missing.
static func distress(m: Node) -> Array:
	if m == null or m.get("lanes") == null:
		return []
	var pir = m.lanes.get("piracy")
	if pir == null:
		return []
	var w = pir.get("wrecks")
	if w == null or not is_instance_valid(w) or not w.has_method("signals"):
		return []
	return w.signals()


## The signal the course leads to (a point course on its place), else {}.
static func distress_course(m: Node) -> Dictionary:
	if m == null or int(m.course) >= 0 or m.course_goal == Vector3.INF:
		return {}
	for d: Dictionary in distress(m):
		if (d["pos"] as Vector3).distance_to(m.course_goal) < 1.0:
			return d
	return {}


## The beacon: a dark plate, a red-orange core with a hot centre and two rings spreading out from it in a slow
## pulse; `life_k` (days left over its full days) fades it, never under a third so a dying one still reads.
static func draw_beacon(ci: CanvasItem, at: Vector2, r: float, life_k := 1.0, t := -1.0) -> void:
	if t < 0.0:
		t = Time.get_ticks_msec() * 0.001
	var a := lerpf(0.45, 1.0, clampf(life_k, 0.0, 1.0))
	var w := maxf(1.5, r * 0.15)
	for k in 2:
		var f := fposmod(t / BEACON_PERIOD + k * 0.5, 1.0)
		ci.draw_arc(at, r * lerpf(0.6, 1.45, f), 0.0, TAU, 28, Color(DISTRESS, a * (1.0 - f)), w, true)
	ci.draw_circle(at, r * 0.58, Color(0.0, 0.03, 0.045, 0.85 * a), true, -1.0, true)
	ci.draw_circle(at, r * 0.45, Color(DISTRESS, a), true, -1.0, true)
	ci.draw_circle(at, r * 0.2, Color(1.0, 0.9, 0.7, a), true, -1.0, true)


# ---------------------------------------------------------------- drawing

## A system's colour on the chart: its holder's (Data.FACTIONS), or a pale neutral for nobody's.
func _house_col(s: int) -> Color:
	var f := _fac(s)
	return _faction_col(f) if f >= 0 else Color(0.85, 0.9, 1.0)


## A faction's colours are the cards' (GoodsCard.SUITS, so map and cards change together): metal for lines,
## names and symbols over dark, deep for the territory washes.
func _faction_col(f: int) -> Color:
	if f == Data.EMPEROR:
		return Data.EMPEROR_ROW.col
	return GoodsCard.SUITS[f]["metal"]


func _faction_deep(f: int) -> Color: # (lifted a third toward metal: maroon added over space barely showed)
	if f == Data.EMPEROR: # (the Emperor: white-gold on black, lighter than any side even in grey)
		return (Data.EMPEROR_ROW.dark as Color).lerp(Data.EMPEROR_ROW.col, 0.3)
	return (GoodsCard.SUITS[f]["deep"] as Color).lerp(GoodsCard.SUITS[f]["metal"], 0.3)


## A faction's seat (the first of its systems): drawn a little larger than the systems sworn to it.
func _is_seat(s: int) -> bool:
	if Data.system_name(s) == String(Data.EMPEROR_ROW.seat):
		return true
	var f := Data.system_faction(s)
	return f >= 0 and String(Data.FACTIONS[f]["systems"][0]) == Data.system_name(s)


## A system's symbol kind: "f0".."f3" a faction's (the legend's rows), "neutral" the throne and Sol, "star" the rest.
func _sys_kind(s: int) -> String:
	var f := _fac(s)
	if f >= 0:
		return "f%d" % f
	return "neutral" if _is_throne(s) else "star"

# ---------------------------------------------------------------- factions and their territory
# The four factions (Data.FACTIONS: the cards' suits, so a flush hunter sees where to fly). Who holds a system is
# live: `main.run.territory` when the faction rules give it (system -> {"f": holder or -1, "rival": faction pressing
# it or -1, "gain": -1..1, + the rival gaining}), else the start (Data.system_faction). The four seats, Corith and Sol
# never change hands. The chart eases its tints toward what it reads, so a change grows, shrinks and blends.

## `-- --territory-test` (or setting this) shifts a few systems, to see the look before the rules exist.
static var territory_test := false
var _terr := {} # system -> {"col": Color, "k": 0..1, "rc": rival Color, "rk": 0..1}
var _terr_layer: Node2D
static var _glow_tex: GradientTexture2D


## Who holds system s now (-1 nobody).
func _fac(s: int) -> int:
	return int(_holder(s).get("f", -1))


## The live holding of system s: {"f", "rival", "gain"}.
func _holder(s: int) -> Dictionary:
	if Data.imperial_system(s): # the Emperor's (Sol and Corith): always his, never contested
		return {"f": Data.EMPEROR, "rival": -1, "gain": 0.0}
	var start := {"f": Data.system_faction(s), "rival": -1, "gain": 0.0}
	if s < 0 or _is_seat(s) or _is_throne(s):
		return start
	var live = null
	if main != null and main.run != null and "territory" in main.run:
		live = main.run.get("territory")
	if live is Dictionary and (live as Dictionary).has(s):
		var h: Dictionary = (live[s] as Dictionary).duplicate()
		if main.run.has_method("contested_by"): # (only a real front shows: a campaign past its first push, afd3's)
			h["rival"] = main.run.contested_by(s)
		return h
	if territory_test:
		var t := _test_shift()
		if t.has(s):
			return t[s]
	return start


## The test switch's few shifts (names, so it follows the data): a sworn system contested, one changed hands, an
## unclaimed one taken, one taken and still pressed.
func _test_shift() -> Dictionary:
	var out := {}
	var rows := [["Rusk", 0, 2, 0.6], ["Astrel", 3, -1, 0.0], ["Ivren", 1, -1, 0.0], ["Sable", 1, 2, -0.4],
		["Thessa", -1, 3, 0.3]]
	for r: Array in rows:
		for s in Data.SYSTEMS.size():
			if Data.system_name(s) == r[0]:
				out[s] = {"f": r[1], "rival": r[2], "gain": r[3]}
	return out


func _step_territory(delta: float) -> void:
	var k := 1.0 - exp(-delta * 2.5)
	for s in Data.SYSTEMS.size():
		var h := _holder(s)
		var f := int(h["f"])
		var rv := int(h["rival"])
		var e: Dictionary = _terr.get(s, {})
		if e.is_empty():
			e = {"col": _faction_deep(f) if f >= 0 else Color(1, 1, 1, 0), "k": 1.0 if f >= 0 else 0.0,
				"rc": _faction_deep(rv) if rv >= 0 else Color(1, 1, 1, 0), "rk": 0.0}
			_terr[s] = e
		if f >= 0:
			e["col"] = (e["col"] as Color).lerp(_faction_deep(f), k) if float(e["k"]) > 0.01 else _faction_deep(f)
		e["k"] = lerpf(float(e["k"]), 1.0 if f >= 0 else 0.0, k)
		var want_rk := 0.0
		if rv >= 0:
			want_rk = clampf(0.5 + 0.5 * float(h["gain"]), 0.15, 0.85)
			e["rc"] = (e["rc"] as Color).lerp(_faction_deep(rv), k) if float(e["rk"]) > 0.01 else _faction_deep(rv)
		e["rk"] = lerpf(float(e["rk"]), want_rk, k)


static func _glow() -> GradientTexture2D:
	if _glow_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.45, Color(1, 1, 1, 0.55))
		g.add_point(0.75, Color(1, 1, 1, 0.15))
		_glow_tex = GradientTexture2D.new()
		_glow_tex.gradient = g
		_glow_tex.fill = GradientTexture2D.FILL_RADIAL
		_glow_tex.fill_from = Vector2(0.5, 0.5)
		_glow_tex.fill_to = Vector2(1.0, 0.5)
		_glow_tex.width = 128
		_glow_tex.height = 128
	return _glow_tex


## Provinces, as on an old chart: each held system's territory is a slightly irregular outline round it (a few slow
## waves on its radius, fixed per system, so it never shimmers), clipped where it meets a neighbour's so the two
## touch along one shared frontier instead of overlapping (the weighted bisector: a point belongs to whichever system
## it is nearer as a share of their sizes). Worked out in world units, only when a holding or its size changes
## (`_shape_sig`), so a frame only projects the points. The radius grows and shrinks with the eased holding (_terr k).
const PROV_N := 96 # points round each outline
const PROV_MIN := 1000.0 # a province's world radius at least (so far-zoomed provinces still read)
const PROV_K := 2.2 # x the system's reach
var _prov := {} # system -> {"r": PackedFloat32Array (world radius per direction), "own": PackedInt32Array (the
#   system that clipped each direction, -1 none), "f": holder, "dash": contested}
var _shape_sig := -1.0


func _prov_r(s: int, k: float) -> float:
	return maxf(Data.system_reach(s) * PROV_K, PROV_MIN) * (0.6 + 0.4 * k)


## The fixed waviness of system s's outline at angle a (a few sines, phases from its number).
func _prov_wave(s: int, a: float) -> float:
	var h := float((s * 7919 + 104729) % 997) / 997.0 * TAU
	return 1.0 + 0.07 * sin(3.0 * a + h) + 0.045 * sin(5.0 * a + h * 2.3) + 0.025 * sin(9.0 * a + h * 4.1)


var _prov_was := {} # system -> [holder, contested, size] the outlines were made from


func _build_provinces() -> void:
	var sig := 0.0
	var now := {}
	var live: Array = []
	for s in Data.SYSTEMS.size():
		var e: Dictionary = _terr.get(s, {})
		if e.is_empty():
			continue
		var kk := maxf(float(e["k"]), float(e["rk"]))
		if kk < 0.03:
			continue
		var h := _holder(s)
		sig += kk * (s + 1) * 1.37 + float(h["f"]) * (s + 3) * 0.11 + float(h["rival"]) * (s + 5) * 0.07
		live.append([s, Vector2(Data.system_pos(s).x, Data.system_pos(s).z), _prov_r(s, kk), int(h["f"]), int(h["rival"]) >= 0])
		now[s] = [int(h["f"]), int(h["rival"]) >= 0, kk]
	# only when a holding changes or its size moves by a share anyone could see (a front's slow push moved it a hair a
	# tick, and the outlines and the curtains with them, 13 ms on a desktop, were laid again four times a second)
	var same := now.size() == _prov_was.size() and _shape_sig != -1.0
	if same:
		for s: int in now:
			var w: Array = _prov_was.get(s, [])
			if w.is_empty() or w[0] != now[s][0] or w[1] != now[s][1] or absf(float(w[2]) - float(now[s][2])) > 0.01:
				same = false
				break
	if same:
		return
	_prov_was = now
	# (Corith and Sol are the Emperor's provinces now; any other throne-like place would keep a little ground)
	var keep: Array = []
	for s in Data.SYSTEMS.size():
		if _is_throne(s) and not Data.imperial_system(s):
			keep.append([s, Vector2(Data.system_pos(s).x, Data.system_pos(s).z), PROV_MIN * 0.6, -1, false])
	_shape_sig = sig
	_prov.clear()
	for i in live.size():
		var s: int = live[i][0]
		var ci: Vector2 = live[i][1]
		var ri: float = live[i][2]
		var near: Array = []
		for j in live.size():
			if j != i and ci.distance_to(live[j][1]) < (ri + float(live[j][2])) * 1.2:
				near.append(live[j])
		for o: Array in keep:
			if ci.distance_to(o[1]) < (ri + float(o[2])) * 1.2:
				near.append(o)
		var rr := PackedFloat32Array()
		var own := PackedInt32Array()
		rr.resize(PROV_N)
		own.resize(PROV_N)
		for n in PROV_N:
			var a := TAU * n / PROV_N
			var d := Vector2.from_angle(a)
			var t := ri * _prov_wave(s, a)
			var by := -1
			for o: Array in near:
				# first t > 0 where t / ri = |t d - w| / rj: t^2 (1/ri^2 - 1/rj^2) + 2 t (d.w) / rj^2 - |w|^2 / rj^2 = 0
				var w: Vector2 = o[1] - ci
				var rj: float = o[2]
				var qa := 1.0 / (ri * ri) - 1.0 / (rj * rj)
				var qb := 2.0 * d.dot(w) / (rj * rj)
				var qc := -w.length_squared() / (rj * rj)
				var root := INF
				if absf(qa) < 1e-12:
					if qb > 0.0:
						root = -qc / qb
				else:
					var disc := qb * qb - 4.0 * qa * qc
					if disc >= 0.0:
						var sq := sqrt(disc)
						for r0: float in [(-qb - sq) / (2.0 * qa), (-qb + sq) / (2.0 * qa)]:
							if r0 > 0.0 and r0 < root:
								root = r0
				if root < t:
					t = root
					by = o[0]
			rr[n] = t
			own[n] = by
		_prov[s] = {"r": rr, "own": own, "f": live[i][3], "dash": live[i][4], "c": ci}


func _prov_points(s: int, inset_px := 0.0) -> PackedVector2Array:
	var p: Dictionary = _prov[s]
	var c: Vector2 = p["c"]
	if not p.has("w"): # (its outline on the plane, worked out once)
		var w := PackedVector2Array()
		for n in PROV_N:
			w.append(c + Vector2.from_angle(TAU * n / PROV_N) * float(p["r"][n]))
		p["w"] = w
	var out := _plane_points(p["w"])
	if inset_px > 0.0:
		var cs := _to_screen(Vector3(c.x, 0.0, c.y))
		for n in out.size():
			var d := out[n] - cs
			out[n] = cs + d * maxf(0.0, 1.0 - inset_px / maxf(d.length(), 1.0))
	return out


## Many places on the flown plane (x, z) as they show on the chart, as _to_screen would give them one by one. While the
## camera swoops the plane is seen at a slant: the camera's projection is read once and each point is a few sums.
func _plane_points(w: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(w.size())
	if not _mcam.engaged or _flat():
		var k := _flat_k if _mcam.engaged else _vs
		var o := _flat_o if _mcam.engaged else size * 0.5 - _vc * _vs
		for i in w.size():
			out[i] = o + w[i] * k
		return out
	var cam: Camera3D = main.cam
	var m := cam.get_camera_projection() * Projection(cam.get_camera_transform().affine_inverse())
	var vp := cam.get_viewport().get_visible_rect().size
	_project(Vector3.ZERO) # (_inv for this frame)
	for i in w.size():
		var q := w[i]
		var pw := m.x.w * q.x + m.z.w * q.y + m.w.w
		if pw <= cam.near:
			out[i] = Vector2(-1e5, -1e5) # (behind the camera, as _project)
			continue
		out[i] = _inv * Vector2(((m.x.x * q.x + m.z.x * q.y + m.w.x) / pw * 0.5 + 0.5) * vp.x,
			(0.5 - (m.x.y * q.x + m.z.y * q.y + m.w.y) / pw * 0.5) * vp.y)
	return out


## Each province's wash: added light in its faction's deep colour, brighter at the system and fading toward the
## border (a fan of triangles), a contested one leaning to its rival's colour by how far the rival has got. Hidden
## with its faction's legend row.
func _draw_territory(ci: CanvasItem) -> void:
	RenderingServer.canvas_item_set_custom_rect(ci.get_canvas_item(), true, Rect2(-1e6, -1e6, 2e6, 2e6)) # (as _draw_lines)
	var vx := PackedVector2Array()
	var vc := PackedColorArray()
	var ix := PackedInt32Array()
	for s: int in _prov:
		var e: Dictionary = _terr[s]
		var f := _fac(s)
		if f >= 0 and not _shown("f%d" % f):
			continue
		var kk := float(e["k"])
		var rk := float(e["rk"])
		var col: Color = (e["col"] as Color).lerp(e["rc"], rk) if rk > 0.01 else e["col"]
		var a := 0.5 * maxf(kk, rk)
		var c := _to_screen(Data.system_pos(s))
		var pts := _prov_points(s)
		var mid := Color(col, a * 0.75)
		var rim := Color(col, a * 0.3)
		var b := vx.size()
		vx.append(c)
		vc.append(mid)
		vx.append_array(pts)
		for n in PROV_N:
			vc.append(rim)
			ix.append_array([b, b + 1 + n, b + 1 + (n + 1) % PROV_N])
	if not ix.is_empty():
		RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), ix, vx, vc)


## The provinces' borders: a fine engraved double line in the faction's metal, left out where a province meets one
## of its own side (so a side's provinces read as one), dashed round a contested system. Under names, routes and marks.
func _draw_borders() -> void:
	for s: int in _prov:
		var p: Dictionary = _prov[s]
		var f := int(p["f"])
		if f < 0 or not _shown("f%d" % f):
			continue
		var c := _to_screen(Data.system_pos(s))
		var outer := _prov_points(s)
		var box := Rect2(c, Vector2.ZERO)
		for q in outer:
			box = box.expand(q)
		if not _by_screen(box):
			continue
		var kk := float(_terr[s]["k"])
		var col: Color = _faction_col(f)
		for ring in 2: # the line, and a fainter one just inside it (the engraving)
			var pts := outer if ring == 0 else _prov_points(s, 3.0 * _k)
			var run := PackedVector2Array()
			for n in PROV_N + 1:
				var m := n % PROV_N
				var by := int(p["own"][m])
				var skip := by >= 0 and _prov.has(by) and int(_prov[by]["f"]) == f
				var gap := bool(p["dash"]) and (n / 3) % 2 == 1
				if skip or gap:
					if run.size() > 1:
						_c_polyline(self, run, Color(col, (0.8 if ring == 0 else 0.3) * kk), (1.6 if ring == 0 else 1.0) * _k, true)
					run = PackedVector2Array()
				else:
					run.append(pts[m])
			if run.size() > 1:
				_c_polyline(self, run, Color(col, (0.8 if ring == 0 else 0.3) * kk), (1.6 if ring == 0 else 1.0) * _k, true)


## With the chart open and pulled out, the galaxy's own colour eases down (less saturated, a little darker, space
## still black) so the factions' colours are the colour on the map; back on closing. Through the world's environment
## adjustments, no shader change.
func _mute_galaxy(m: float) -> void:
	var env: Environment = main.get_viewport().world_3d.environment if main.get_viewport().world_3d != null else null
	if env == null:
		var we := main.find_child("WorldEnvironment", true, false)
		env = (we as WorldEnvironment).environment if we != null else null
	if env == null:
		return
	env.adjustment_enabled = m > 0.001
	env.adjustment_saturation = lerpf(1.0, 0.85, m) # (the core keeps its warmth)
	env.adjustment_brightness = lerpf(1.0, 0.88, m)
	env.adjustment_contrast = 1.0 # (space stays black)


## A contested system's hexagon: split down the middle, holder left, rival right, each half faintly filled, and a
## arrow in the colour of whoever is gaining, bigger the faster.
func _contest_on(ci: CanvasItem, at: Vector2, r: float, w: float, hold: Dictionary) -> void:
	var f := int(hold.get("f", -1))
	var rv := int(hold.get("rival", -1))
	var hc := _faction_col(f) if f >= 0 else Color(0.85, 0.9, 1.0)
	var rc := _faction_col(rv)
	var h := _poly(at, r, 6, PI / 6.0) # 1 bottom, 4 top
	var left := PackedVector2Array([h[1], h[2], h[3], h[4]])
	var right := PackedVector2Array([h[4], h[5], h[0], h[1]])
	_c_colored_polygon(ci, left, Color(hc, 0.25))
	_c_colored_polygon(ci, right, Color(rc, 0.25))
	_c_polyline(ci, left, hc, w * 1.6, true)
	_c_polyline(ci, right, rc, w * 1.6, true)
	var g := float(hold.get("gain", 0.0))
	var gc := rc if g > 0.0 else hc
	var s := r * (0.42 + 0.25 * absf(g))
	var tip := at + Vector2(-r * 1.15, -r * 1.05) # (top left: the spice flask sits top right)
	_c_colored_polygon(ci, PackedVector2Array([tip + Vector2(0, -s), tip + Vector2(s * 0.85, s * 0.6),
		tip + Vector2(-s * 0.85, s * 0.6)]), Color(gc, 0.6 + 0.4 * absf(g)))


## Faction f's emblem from the cards' atlas (baked in colour: drawn as it is), centred on at, size across.
## The Emperor's (4) is his sun crown from its own texture (GoodsCard.throne_tex).
func _emblem_on(ci: CanvasItem, f: int, at: Vector2, size_px: float, a := 1.0) -> void:
	var tex := GoodsCard.throne_tex() if f == Data.EMPEROR else GoodsCard.atlas()
	if tex == null:
		return
	var rect := Rect2(at - Vector2(size_px, size_px) * 0.5, Vector2(size_px, size_px))
	var src := Rect2(GoodsCard.THRONE_SMALL) if f == Data.EMPEROR else Rect2(GoodsCard.emblem_small_rect(f))
	_c_texture_rect_region(ci, tex, rect, src, Color(1, 1, 1, a))



func _text(at: Vector2, t: String, fs: float, c: Color) -> void:
	var named := not _has_figure(t) # (names in the display face, "12d" and the like in the text face)
	var font := Fonts.display() if named else Fonts.text()
	var f := Fonts.dsize(int(fs * _k)) if named else int(fs * _k)
	var w := 600.0 * _k
	_c_string_outline(self, font, at - Vector2(w * 0.5, 0), t, HORIZONTAL_ALIGNMENT_CENTER, w, f, int(6 * _k), Color(0, 0, 0, 0.85))
	_c_string(self, font, at - Vector2(w * 0.5, 0), t, HORIZONTAL_ALIGNMENT_CENTER, w, f, c)


func _on_screen(p: Vector2, pad: float) -> bool:
	return Rect2(Vector2.ZERO, size).grow(pad).has_point(p)


func _draw() -> void:
	if main == null or main.run == null:
		return
	_batching = true
	_hits.clear()
	_present.clear()
	var ci := _close_in()
	var span := minf(size.x, size.y) / _vs
	# (retired with the drawn screen: the BG fill, the baked galaxy picture MAP_TEX, _grid and _scan, and the first
	# chart's _danger, _lanes, _gates, _route_lines, _wonders, _systems, _system_chart, _traffic, _ship, _selection;
	# kept below, not called. The real galaxy is under the chart now.)
	# Order of importance, last drawn on top: trade lanes, gates, danger, places, your route, the pick, you.
	_blocked.clear()
	for c: Control in [_close, _home, _locate, _market, _rep, _legend_key, _card, _legend]:
		if c.visible:
			_blocked.append(_local_rect(c).grow(6.0 * _k))
	if _lanes_drawn and _shown("lane"): # (the borders and lanes: _line_layer)
		_present["lane"] = true
	_draw_gates(span)
	_flush()
	_draw_danger()
	_flush()
	_fronts = _best_fronts() if _shown("front") else []
	var marks := _marks(ci, span)
	if ci > 0.0:
		_draw_chart(ci, marks)
		_flush()
	for m: Dictionary in marks:
		_draw_mark(m, ci)
	_flush()
	_draw_route()
	_draw_ships(span)
	_draw_pick()
	_flush()
	_draw_orders(marks)
	_draw_stolen()
	_flush()
	_draw_labels(marks)
	_flush()
	_batching = false


# ---------------------------------------------------------------- the chart over the real view (2026-12-22)

## A control's rectangle in this chart's own space.
func _local_rect(c: Control) -> Rect2:
	var r := c.get_global_rect()
	return Rect2(r.position - get_global_rect().position, r.size)


func _shown(kind: String) -> bool:
	return not hidden_kinds.has(kind)


## The symbol kind of a pick or a place: the legend's rows use the same names.
func _kind_of(s: Dictionary) -> String:
	match String(s["kind"]):
		"system":
			return _sys_kind(int(s["i"]))
		"planet":
			return "world"
		"station":
			return "station"
		"wonder":
			return String(Wonders.LIST[int(s["i"])]["kind"])
		"distress":
			return "distress"
	return "star"


func _is_house(s: int) -> bool:
	return s >= 0 and _fac(s) >= 0


func _is_throne(s: int) -> bool:
	return bool(Data.SYSTEMS[s].get("imperial", false)) or bool(Data.SYSTEMS[s].get("sol", false))


## Every place on the shown layer worth a mark at this zoom, with how much it matters (rank 0 first):
## 0 the pick, 1 the throne world, Sol and the core, 2 the houses, 3 other stars and the sights, 4 comets.
## Fewer as the chart pulls out: plain stars and sights only from SPAN_SIGHTS in, comets from SPAN_COMETS.
func _marks(ci: float, span: float) -> Array:
	var out: Array = []
	var spice := Data.spice_worlds()
	for s in Data.SYSTEMS.size():
		var p := _to_screen(Data.system_pos(s))
		if not _on_screen(p, 60.0 * _k):
			continue
		var house := _is_house(s)
		var throne := _is_throne(s)
		var kind := _sys_kind(s)
		if not _shown(kind):
			continue
		var rank := 1 if throne else (2 if house else 3)
		var far := false # (unclaimed systems keep their hexagon all the way out: they are the prizes)
		var r := (lerpf(11.0, 17.0, clampf((7000.0 - span) / 4000.0, 0.0, 1.0)) + (2.0 if throne else 0.0)) * _k
		if kind.begins_with("f"):
			r = maxf(r, 22.0 * _k) # (the emblem reads pulled all the way out)
		elif kind == "star":
			r = maxf(r * 0.8, 11.0 * _k)
		if _is_seat(s):
			r *= 1.2
		if far:
			r = 4.0 * _k
		var has_spice := false
		for i in spice:
			if Data.planet_system(i) == s:
				has_spice = true
		if has_spice and _shown("spice"):
			_present["spice"] = true
		_present[kind] = true
		var sd := _sel_system(s)
		out.append({"p": p, "kind": kind, "r": r, "rank": rank, "col": _house_col(s) if house else Data.SYSTEMS[s]["col"],
			"sel": sd, "faction": _fac(s), "hold": _holder(s), "throne": throne, "far": far,
			"spice": has_spice and _shown("spice"), "label": Data.system_name(s),
			"label_at": 16000.0 if rank <= 2 else 6500.0})
	if main.wonders != null:
		for k in main.wonders.count():
			var kind := String(Wonders.LIST[k]["kind"])
			var core := kind == "black_hole"
			if not _shown(kind):
				continue
			if not core and span > (SPAN_COMETS if kind == "comet" else SPAN_SIGHTS):
				continue
			var p := _to_screen(main.wonders.pos(k))
			if not _on_screen(p, 60.0 * _k):
				continue
			_present[kind] = true
			var s := {"kind": "wonder", "i": k, "pos": main.wonders.pos(k), "name": main.wonders.wonder_name(k),
				"col": main.wonders.color(k), "planet": -1, "goal": main.wonders.pos(k)}
			out.append({"p": p, "kind": kind, "r": 12.0 * _k, "rank": 1 if core else (4 if kind == "comet" else 3),
				"col": main.wonders.color(k), "sel": s, "label": s["name"], "label_at": 9000.0 if core else 3600.0})
	if _shown("distress"):
		for d: Dictionary in distress(main):
			var p := _to_screen(d["pos"])
			if not _on_screen(p, 60.0 * _k):
				continue
			_present["distress"] = true
			var s := _sel_distress(d)
			out.append({"p": p, "kind": "distress", "r": 16.0 * _k, "rank": 3, "col": DISTRESS, "sel": s, "life_k": s["life_k"]})
	if not sel.is_empty():
		for m: Dictionary in out:
			if m.has("sel") and _picked(m["sel"]):
				m["rank"] = 0
				m["label_at"] = INF
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["rank"]) > int(b["rank"]))
	return out


## One place's symbol, and its tap target (never under 30 units).
func _draw_mark(m: Dictionary, ci: float) -> void:
	var p: Vector2 = m["p"]
	var kind := String(m["kind"])
	var sys := kind == "star" or kind == "neutral" or kind.begins_with("f")
	if sys and ci > 0.5:
		# zoomed into a system: the real sun shows; a thin ring round it, the name beside
		var s := int(m["sel"]["i"])
		var rr := maxf(Data.star_radius(s) * _vs * 1.3, 14.0 * _k)
		_c_arc(self, p, rr, 0.0, TAU, 48, Color(m["col"], 0.7 * ci), 2.0 * _k, true)
		m["r"] = rr
	elif m.get("far", false):
		_c_circle(self, p, m["r"], Color(m["col"], 0.8), true, -1.0, true)
	else:
		_icon_on(self, kind, p, m["r"], m["col"], m)
		if m.get("spice", false):
			_icon_on(self, "spice", p + Vector2(m["r"] * 0.95, -m["r"] * 0.95), maxf(m["r"] * 0.55, 8.0 * _k), Color.WHITE)
		if sys and _fronts.has(int(m["sel"]["i"])): # one of your side's best chances: an arrow in its colour pointing in
			_present["front"] = true
			var ar := maxf(m["r"] * 1.0, 18.0 * _k) * (1.0 + 0.08 * sin(_t * 4.0))
			_icon_on(self, "front", p + Vector2(m["r"] + ar, -m["r"] - ar) * 0.78, ar, _faction_col(int(main.run.side)))
	if m.has("sel"):
		_hits.append([p, maxf(m["r"], 30.0 * _k), m["sel"]])


## Your side's best chances, at most FRONTS: systems where selling good hands would push it in
## (RunState.front_open), its pull there highest first (RunState.best_fronts when the rules rank them). Each frame.
var _fronts_at := -INF
var _fronts_kept: Array = []


func _best_fronts() -> Array:
	var run := main.run
	if run == null or not run.has_method("front_open") or int(run.side) < 0:
		return []
	if run.has_method("best_fronts"):
		if _t - _fronts_at > 0.5 or _t < _fronts_at: # (twice a second is plenty)
			_fronts_at = _t
			_fronts_kept = run.call("best_fronts", FRONTS)
		return _fronts_kept
	var out: Array = []
	for s: int in run.territory:
		if run.front_open(s):
			out.append(s)
	out.sort_custom(func(a: int, b: int) -> bool:
		return float(run.territory[a].pull[run.side]) > float(run.territory[b].pull[run.side]))
	return out.slice(0, FRONTS)


## Names, most important first, each where it overlaps no other name, symbol or button; names that don't fit
## are left out. Pulling out drops the lesser ones (label_at: the widest span a name shows at).
func _draw_labels(marks: Array) -> void:
	var span := minf(size.x, size.y) / _vs
	var taken: Array[Rect2] = _blocked.duplicate()
	for m: Dictionary in marks:
		var r: float = m["r"]
		taken.append(Rect2(m["p"] - Vector2(r, r), Vector2(r, r) * 2.0))
	var font := Fonts.display() # (the labels are names)
	var order := marks.duplicate()
	order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["rank"]) < int(b["rank"]))
	for m: Dictionary in order:
		if not m.has("label") or span > float(m["label_at"]):
			continue
		var rank := int(m["rank"])
		var fs := Fonts.dsize(int((32.0 if rank <= 2 else 28.0) * _k))
		var t := String(m["label"])
		var ts := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		var p: Vector2 = m["p"]
		var r: float = m["r"] + 4.0 * _k
		var tries := [p + Vector2(-ts.x * 0.5, r), p + Vector2(r + 2.0 * _k, -ts.y * 0.5), p + Vector2(-r - 2.0 * _k - ts.x, -ts.y * 0.5),
			p + Vector2(-ts.x * 0.5, -r - ts.y)]
		for tl: Vector2 in tries:
			var box := Rect2(tl, ts)
			if not Rect2(Vector2.ZERO, size).encloses(box):
				continue
			var free := true
			for o in taken:
				if o.intersects(box):
					free = false
					break
			if not free:
				continue
			taken.append(box)
			var col: Color = m["col"]
			col = col.lerp(Color.WHITE, 0.5)
			if rank == 0:
				col = GOLD.lightened(0.3)
			elif rank >= 3:
				col = Color(col, 0.85)
			var base := tl + Vector2(0, font.get_ascent(fs))
			_c_string_outline(self, font, base, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, int(7 * _k), Color(0, 0, 0, 0.9))
			_c_string(self, font, base, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
			break


## Trade lanes thin and calm; spice routes in the spice colour; in-system ways only zoomed in.
var _lanes_drawn := false


func _draw_lanes(ci: float, span: float) -> void:
	_lanes_drawn = false
	if main.lanes == null or not _shown("lane"):
		return
	var calm := clampf((span - 2500.0) / 5000.0, 0.0, 1.0) # quieter pulled out
	for r: Dictionary in main.lanes.routes:
		var c := Color(INK, lerpf(0.2, 0.11, calm))
		match String(r["kind"]):
			"lane":
				pass
			"gate":
				c = Color(FOLD_COL, lerpf(0.2, 0.1, calm))
			"spice":
				c = Color(Data.good_color(Data.SPICE), lerpf(0.32, 0.18, calm))
			_:
				if ci <= 0.0:
					continue
				c = Color(INK, 0.12 * ci)
		if not r.has("flat"): # (lanes lie on the plane, and are bent only as they are built: their points once)
			var w := PackedVector2Array()
			for p: Vector3 in r["pts"]:
				w.append(Vector2(p.x, p.z))
			r["flat"] = w
		var pts := _plane_points(r["flat"])
		if bool(r.get("loop", false)) and pts.size() > 1:
			pts.append(pts[0])
		if pts.size() > 1:
			var box := Rect2(pts[0], Vector2.ZERO)
			for q in pts:
				box = box.expand(q)
			if not _by_screen(box):
				continue
			_lanes_drawn = true
			_c_polyline(self, pts, c, 1.4 * _k, true)


## Gate mouths (portal rings) and a faint dashed tie between a pair; only from SPAN_SIGHTS in.
func _draw_gates(span: float) -> void:
	if main.gates == null or not _shown("gate") or span > SPAN_SIGHTS:
		return
	var gs: Array = main.gates.gates
	var sched: Array = main.gates.schedule()
	for i in gs.size():
		var g: Dictionary = gs[i]
		var p := _to_screen(g["pos"])
		var to := int(g["to"])
		var row0: Dictionary = sched[i >> 1]
		if main.gates.moving(i): # on its way: where it is now, its course, days until it opens, what it will link
			var nx0: Dictionary = row0["next"]
			if nx0.is_empty():
				continue
			var qs0 := _to_screen(nx0["pa"] if (i & 1) == 0 else nx0["pb"])
			_dashed(p, qs0, Color(FOLD_COL, 0.55), 1.5 * _k, 6.0 * _k)
			_c_arc(self, qs0, 9.0 * _k, 0.0, TAU, 20, Color(FOLD_COL, 0.6), 2.0 * _k, true)
			if (i & 1) == 0: # (the link it will make, once a pair)
				_dashed(qs0, _to_screen(nx0["pb"]), Color(FOLD_COL, 0.18), 1.5 * _k, 10.0 * _k)
			if not _on_screen(p, 30.0 * _k):
				continue
			_present["gate"] = true
			_icon_on(self, "gate", p, 9.0 * _k, Color(FOLD_COL, 0.7))
			_text(p + Vector2(0.0, 30.0 * _k), "%dd" % ceili(float(row0["eta"])), 22.0, Color(FOLD_COL, 0.9))
			continue
		if not main.gates.here(i):
			continue
		# the link to the partner
		_dashed(p, _to_screen(gs[to]["pos"]), Color(FOLD_COL, 0.22), 1.5 * _k, 10.0 * _k)
		if not _on_screen(p, 30.0 * _k):
			continue
		_present["gate"] = true
		_icon_on(self, "gate", p, 11.0 * _k, FOLD_COL)
		var row: Dictionary = sched[i >> 1]
		if String(row["phase"]) == "parked":
			_text(p + Vector2(0.0, 30.0 * _k), "%dd" % ceili(float(row["days_left"])), 22.0, Color(FOLD_COL, 0.9))
		var nx: Dictionary = row["next"]
		if not nx.is_empty(): # the last few days: where it goes next, faint
			var q: Vector3 = nx["pa"] if (i & 1) == 0 else nx["pb"]
			var qs := _to_screen(q)
			_dashed(p, qs, Color(FOLD_COL, 0.4), 1.5 * _k, 5.0 * _k)
			_c_arc(self, qs, 9.0 * _k, 0.0, TAU, 20, Color(FOLD_COL, 0.5), 2.0 * _k, true)


## Danger: a broken red ring round the worst systems.
func _draw_danger() -> void:
	if not _shown("danger"):
		return
	for s in Data.SYSTEMS.size():
		var dg := Data.system_danger(s)
		if dg <= 1.0:
			continue
		var c := _to_screen(Data.system_pos(s))
		var r := maxf(Data.system_reach(s) * 1.4 * _vs, 30.0 * _k)
		if not _on_screen(c, r):
			continue
		_present["danger"] = true
		_dashed_ring(c, r, Color(DANGER, 0.75), 2.0 * _k)


func _dashed_ring(c: Vector2, r: float, col: Color, w: float) -> void:
	var n := 24
	for k in n:
		var a := TAU * k / n
		_c_arc(self, c, r, a, a + TAU / n * 0.55, 6, col, w, true)


## Zoomed into a system: thin rings on its worlds (the real ones show inside them for the system you are in),
## faint orbits, the stations. Names join the others in _draw_labels.
func _draw_chart(ci: float, marks: Array) -> void:
	for s in Data.SYSTEMS.size():
		var sp := _to_screen(Data.system_pos(s))
		if not _on_screen(sp, Data.system_reach(s) * _vs):
			continue
		var live := s == main.active_system
		for i in Data.PLANETS.size():
			if Data.planet_system(i) != s:
				continue
			var moon := Data.planet_parent(i) >= 0
			var pp := Data.planet_pos(i)
			var oc := Data.planet_pos(Data.planet_parent(i)) if moon else Data.system_pos(s)
			_c_arc(self, _to_screen(oc), (pp - oc).length() * _vs, 0.0, TAU, 96, Color(INK, 0.1 * ci), 1.2 * _k, true)
			# the real world where it is drawn (the system you are in), else where it is
			var p := _project(main.planets[i].global_position) if live else _to_screen(pp)
			var wr := Data.planet_radius(i) * (main.planet_scale(i) if live else 1.0) * _vs
			if not live:
				_c_circle(self, p, maxf(wr, 3.0 * _k), Color(Data.planet_color(i), ci), true, -1.0, true)
			if not _shown("world"):
				continue
			_present["world"] = true
			var rr := maxf(wr + 5.0 * _k, (7.0 if moon else 10.0) * _k)
			_icon_on(self, "world", p, rr, Color(Data.planet_color(i).lerp(INK, 0.4), ci))
			var sel_p := _sel_planet(i)
			_hits.append([p, maxf(rr, 26.0 * _k), sel_p])
			if ci > 0.45:
				marks.append({"p": p, "kind": "world", "r": rr, "rank": 2 if _picked(sel_p) else (4 if moon else 3),
					"col": Color(0.9, 1.0, 0.97) if Data.is_market(i) else Color(0.6, 0.75, 0.75), "label": Data.planet_name(i),
					"label_at": INF})
				if main.course == i:
					_c_arc(self, p, rr + 6.0 * _k, 0.0, TAU, 40, Color(GOLD, ci), 2.5 * _k, true)
	if main.lanes == null or not _shown("station"):
		return
	for o: Dictionary in main.lanes.outposts:
		var kind := String(o["kind"])
		if kind != "station" and kind != "waystation":
			continue
		var p := _to_screen(o["pos"])
		if not _on_screen(p, 30.0 * _k):
			continue
		_present["station"] = true
		_icon_on(self, "station", p, (10.0 if kind == "station" else 7.0) * _k, Color(0.4, 1.0, 0.9, ci))
		# a station is a port of its own (afd3's station ports): tapped, its name and the course key, as for a planet
		var sp := _station_port(o)
		if sp >= 0:
			_hits.append([p, 26.0 * _k, {"kind": "station", "i": sp, "pos": o["pos"], "name": Data.planet_name(sp),
				"col": Color(0.4, 1.0, 0.9), "planet": sp, "goal": Data.planet_pos(sp)}])
			if main.course == sp:
				_c_arc(self, p, 16.0 * _k, 0.0, TAU, 32, Color(GOLD, ci), 2.5 * _k, true)


## The station port id of a Lanes.outposts entry (its "port", else the station Data places there), -1 if none.
func _station_port(o: Dictionary) -> int:
	if o.has("port"):
		return int(o["port"])
	for p in Data.stations():
		if (Data.station(p)["pos"] as Vector3).distance_to(o["pos"]) < 50.0:
			return p
	return -1


## Your route: the brightest line on the chart. Folding legs solid (violet edge), the cruise tail dashed, gate
## jumps a dashed arc, the layer change a ringed chevron.
func _draw_route() -> void:
	if sel.is_empty() or route.is_empty():
		return
	_present["route"] = true
	var legs: Array = route["legs"]
	var via: Array = route["via"]
	var core := Color(1.0, 0.95, 0.8)
	for k in legs.size():
		var l: Dictionary = legs[k]
		var a := _to_screen(l["a"])
		var b := _to_screen(l["b"])
		var seg := (l["a"] as Vector3).distance_to(l["b"])
		var m := a.lerp(b, 1.0 - float(l["tail"]) / maxf(seg, 0.01))
		if bool(l["fold"]):
			_c_line(self, a, m, Color(FOLD_COL, 0.35), 14.0 * _k, true)
			_c_line(self, a, m, Color(GOLD, 0.55), 8.0 * _k, true)
			_c_line(self, a, m, core, 3.5 * _k, true)
		else:
			m = a
		_c_line(self, m, b, Color(GOLD, 0.3), 10.0 * _k, true)
		_dashed(m, b, core, 4.0 * _k, 9.0 * _k)
		var vk := k
		if vk >= 0 and vk < via.size():
			var e := _to_screen(via[vk]["entry"])
			var x := _to_screen(via[vk]["exit"])
			var n := (x - e).orthogonal().normalized() * minf(e.distance_to(x) * 0.25, 160.0 * _k)
			var pts := PackedVector2Array()
			for j in 25:
				var t := j / 24.0
				pts.append(e.lerp(x, t) + n * 4.0 * t * (1.0 - t))
			for j in range(0, 24, 2):
				_c_line(self, pts[j], pts[j + 1], core, 3.0 * _k, true)


## Traffic (zoomed in only) and your ship.
func _draw_ships(span: float) -> void:
	if main.lanes != null and span < SPAN_TRAFFIC and _shown("ships"):
		var ship := main.ship.position
		for g: Dictionary in main.lanes.groups:
			var at: Vector3 = main.lanes._group_frame(g)[0]
			if at.distance_to(ship) > 2600.0:
				continue
			var p := _to_screen(at)
			if not _on_screen(p, 10.0):
				continue
			_present["ships"] = true
			var c := Color(0.85, 0.95, 1.0)
			match String(g["kind"]):
				"spice":
					c = Data.good_color(Data.SPICE)
				"patrol":
					c = INK
			_c_circle(self, p, 3.0 * _k, Color(c, 0.85), true, -1.0, true)
		for pr in main.pirates:
			_c_circle(self, _to_screen(pr.position), 3.5 * _k, DANGER, true, -1.0, true)
	_present["you"] = true
	var p := _to_screen(main.ship.position)
	var f3 := main.ship.forward()
	var f := Vector2(f3.x, f3.z)
	_icon_on(self, "you", p, 17.0 * _k, Color.WHITE, {"dir": f.normalized() if f.length() > 0.01 else Vector2.UP})


## The pick: four gold brackets.
func _draw_pick() -> void:
	if sel.is_empty():
		return
	var p := _to_screen(sel["pos"])
	var r := (30.0 + 3.0 * sin(_t * 4.0)) * _k
	for k in 4:
		var a := TAU * k / 4.0 + PI * 0.25
		_c_arc(self, p, r, a - 0.3, a + 0.3, 10, GOLD, 3.5 * _k, true)


# ---------------------------------------------------------------- the symbol set (map, legend and card)

const PLATE := Color(0.0, 0.03, 0.045, 0.85) # the dark plate behind a symbol: reads over a bright galaxy


func _poly(at: Vector2, r: float, n: int, a0: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for k in n:
		pts.append(at + Vector2.from_angle(a0 + TAU * k / n) * r)
	return pts


func _outline(ci: CanvasItem, pts: PackedVector2Array, c: Color, w: float) -> void:
	var q := pts.duplicate()
	q.append(pts[0])
	_c_polyline(ci, q, c, w, true)


## One symbol, told apart by shape: house (hexagon with its emblem), star (four-point sparkle), spice (flask), world
## (ring), station (diamond), gate (portal rings on a tube), trade lane, your route, layer change (chevron in a
## ring), danger (broken red ring), ships (three dots), other layer (hollow point), you (arrowhead), black hole (dark
## disc in a tilted ring), pulsar (two beams), nebula (cloud), dying star (shells), comet (head and tail).
func _icon_on(ci: CanvasItem, kind: String, at: Vector2, r: float, c: Color, m := {}) -> void:
	var w := maxf(1.5, r * 0.14)
	match kind:
		"f0", "f1", "f2", "f3", "f4", "neutral", "house":
			# a faction's system: a hexagon in its colour with its emblem (the cards' own, so map and cards match); the
			# throne and Sol plain with a gold edge; a contested one split (_contest_on). The houses' strokes
			# (_crest_on) are retired.
			var hex := _poly(at, r, 6, PI / 6.0)
			_c_colored_polygon(ci, hex, PLATE)
			var hold: Dictionary = m.get("hold", {})
			if int(hold.get("rival", -1)) >= 0 and r >= 8.0:
				_contest_on(ci, at, r, w, hold)
			else:
				_outline(ci, hex, c, w)
			if bool(m.get("throne", false)) or (kind == "neutral" and m.is_empty()):
				_outline(ci, _poly(at, r * 1.28, 6, PI / 6.0), GOLD, w * 0.8)
			var f := int(m.get("faction", int(kind.substr(1)) if kind.begins_with("f") else -1))
			if f >= 0 and r >= 8.0:
				_emblem_on(ci, f, at, r * 1.2)
			elif kind != "neutral":
				_c_circle(ci, at, r * 0.3, c, true, -1.0, true)
		"star": # an unclaimed system: a plain hexagon, dimmer than a faction's, its star a dot
			var hx := _poly(at, r, 6, PI / 6.0)
			_c_colored_polygon(ci, hx, PLATE)
			_outline(ci, hx, Color(0.85, 0.82, 0.75, 0.55), maxf(1.2, w * 0.8))
			_c_circle(ci, at, r * 0.22, Color(c, 0.8), true, -1.0, true)
		"spice":
			var sc := Data.good_color(Data.SPICE)
			var fl := PackedVector2Array([at + Vector2(-0.22, -1.0) * r, at + Vector2(0.22, -1.0) * r, at + Vector2(0.22, -0.4) * r,
				at + Vector2(0.7, 0.2) * r, at + Vector2(0.55, 0.9) * r, at + Vector2(-0.55, 0.9) * r, at + Vector2(-0.7, 0.2) * r,
				at + Vector2(-0.22, -0.4) * r])
			_c_colored_polygon(ci, fl, Color(0.08, 0.03, 0.0, 0.9))
			_c_colored_polygon(ci, PackedVector2Array([at + Vector2(-0.6, 0.2) * r, at + Vector2(0.6, 0.2) * r,
				at + Vector2(0.5, 0.82) * r, at + Vector2(-0.5, 0.82) * r]), sc)
			_outline(ci, fl, sc.lightened(0.3), maxf(1.2, w * 0.8))
		"world":
			_c_arc(ci, at, r, 0.0, TAU, 40, c, maxf(1.5, 2.0 * _k), true)
		"station":
			var dm := _poly(at, r, 4, -PI * 0.5)
			_c_colored_polygon(ci, dm, PLATE)
			_outline(ci, dm, c, w)
			_c_circle(ci, at, r * 0.25, c, true, -1.0, true)
		"gate":
			_c_line(ci, at - Vector2(r * 1.1, 0), at + Vector2(r * 1.1, 0), Color(c, 0.7), w, true)
			for x in [-0.45, 0.45]:
				_ell_on(ci, at + Vector2(x * r, 0), Vector2(r * 0.25, 0), Vector2(0, r * 0.8), c, w)
		"lane":
			_c_line(ci, at - Vector2(r * 1.2, r * 0.3), at + Vector2(r * 1.2, -r * 0.3), Color(INK, 0.6), 2.0, true)
		"route":
			_c_line(ci, at - Vector2(r * 1.2, 0), at + Vector2(r * 0.6, 0), Color(GOLD, 0.4), r * 0.5, true)
			_c_line(ci, at - Vector2(r * 1.2, 0), at + Vector2(r * 0.6, 0), Color(1.0, 0.95, 0.8), r * 0.18, true)
			_c_colored_polygon(ci, PackedVector2Array([at + Vector2(r * 1.2, 0), at + Vector2(r * 0.4, -r * 0.45), at + Vector2(r * 0.4, r * 0.45)]), Color(1.0, 0.95, 0.8))
		"danger":
			for k in 12:
				var a := TAU * k / 12.0
				_c_arc(ci, at, r, a, a + TAU / 12.0 * 0.55, 4, DANGER, w, true)
		"ships":
			for q: Vector2 in [Vector2(0, -0.45), Vector2(-0.5, 0.35), Vector2(0.5, 0.35)]:
				_c_circle(ci, at + q * r, r * 0.2, Color(0.85, 0.95, 1.0), true, -1.0, true)
		"order": # a great house's open order: its sealed letter
			DemandLetter.draw_letter(ci, at, r, int(m.get("faction", 0)))
		"front": # an arrow pointing down-left into the system it marks
			var d := Vector2(-1, 1).normalized()
			var sd := Vector2(-d.y, d.x)
			var tip := at + d * r * 0.9
			var head := PackedVector2Array([tip, tip - d * r * 0.9 + sd * r * 0.6, tip - d * r * 0.9 - sd * r * 0.6])
			_c_line(ci, at - d * r * 0.9, tip - d * r * 0.6, Color(0, 0, 0, 0.7), r * 0.5, true)
			_c_line(ci, at - d * r * 0.9, tip - d * r * 0.6, c, r * 0.3, true)
			_c_colored_polygon(ci, head, c)
			_outline(ci, head, Color(0, 0, 0, 0.7), maxf(1.0, w * 0.5))
		"you":
			var f: Vector2 = m.get("dir", Vector2.UP)
			var sd := Vector2(-f.y, f.x)
			_c_circle(ci, at, r * 1.25, Color(INK, 0.18), true, -1.0, true)
			var arrow := PackedVector2Array([at + f * r, at - f * r * 0.6 + sd * r * 0.7, at - f * r * 0.25, at - f * r * 0.6 - sd * r * 0.7])
			_c_colored_polygon(ci, arrow, Color.WHITE)
			_outline(ci, arrow, Color(0, 0, 0, 0.7), maxf(1.0, w * 0.5))
		"black_hole":
			_c_circle(ci, at, r * 0.95, PLATE, true, -1.0, true)
			_ell_on(ci, at, Vector2(r * 1.25, 0), Vector2(0, r * 0.42), Color(1.0, 0.62, 0.25), w)
			_c_circle(ci, at, r * 0.45, Color.BLACK, true, -1.0, true)
			_c_arc(ci, at, r * 0.5, 0.0, TAU, 24, Color(1.0, 0.85, 0.6), w * 0.8, true)
		"pulsar":
			var d := Vector2.from_angle(-PI * 0.3)
			_c_line(ci, at - d * r * 1.2, at + d * r * 1.2, Color(c, 0.85), w * 1.2, true)
			_c_circle(ci, at, r * 0.42, PLATE, true, -1.0, true)
			_c_circle(ci, at, r * 0.28, Color.WHITE, true, -1.0, true)
		"nebula":
			for q in [[-0.45, 0.1, 0.5], [0.35, 0.15, 0.48], [0.0, -0.25, 0.55]]:
				_c_circle(ci, at + Vector2(q[0], q[1]) * r, r * q[2], Color(c, 0.35), true, -1.0, true)
				_c_arc(ci, at + Vector2(q[0], q[1]) * r, r * q[2], 0.0, TAU, 20, Color(c.lightened(0.3), 0.9), w * 0.7, true)
		"dying_star":
			_c_circle(ci, at, r, PLATE, true, -1.0, true)
			_c_arc(ci, at, r, 0.0, TAU, 32, Color(c, 0.9), w * 0.8, true)
			_c_arc(ci, at, r * 0.62, 0.0, TAU, 24, Color(c, 0.9), w * 0.8, true)
			_c_circle(ci, at, r * 0.2, Color.WHITE, true, -1.0, true)
		"distress":
			if ci == self and _batching:
				_flush() # (drawn straight on, after what was batched)
			var lk := float(m.get("life_k", 1.0))
			if m.has("sel"):
				lk = float(m["sel"].get("life_k", lk))
			draw_beacon(ci, at, r, lk, _t)
		"comet":
			var away := Vector2(1, 1).normalized()
			if m.has("sel"):
				var sun := Data.sun_pos()
				var sp3: Vector3 = m["sel"]["pos"]
				away = (Vector2(sp3.x, sp3.z) - Vector2(sun.x, sun.z)).normalized()
			var side := away.orthogonal()
			_c_colored_polygon(ci, PackedVector2Array([at + side * r * 0.35, at + away * r * 1.7, at - side * r * 0.35]), Color(c, 0.6))
			_c_circle(ci, at, r * 0.35, Color.WHITE, true, -1.0, true)
		_:
			_c_circle(ci, at, r * 0.5, c, true, -1.0, true)


## A faint holo grid: rings round the core and spokes, finer as you zoom in.
func _grid() -> void:
	var span := minf(size.x, size.y) / _vs
	var step := pow(10.0, floorf(log(span / 3.0) / log(10.0)))
	var c := Color(INK, 0.07)
	var w := 1.5 * _k
	var o := _to_screen(Vector3.ZERO)
	var far := (size.length() + o.distance_to(size * 0.5)) / _vs
	var r := step
	var n := 0
	while r < far and n < 60:
		if (o - size * 0.5).length() - r * _vs < size.length():
			_c_arc(self, o, r * _vs, 0.0, TAU, 128, c, w, true)
		r += step
		n += 1
	for k in 12:
		var d := Vector2.from_angle(TAU * k / 12.0)
		_c_line(self, o, o + d * far * _vs, c, w)


func _danger() -> void:
	for s in Data.SYSTEMS.size():
		var dg := Data.system_danger(s)
		if dg <= 1.0:
			continue
		var c := _to_screen(Data.system_pos(s))
		var r := Data.system_reach(s) * 1.7 * _vs
		for k in 6:
			var f := 1.0 - k / 6.0
			_c_circle(self, c, r * f, Color(DANGER, 0.05 * (dg - 0.8)), true, -1.0, true)
		_c_arc(self, c, r, 0.0, TAU, 96, Color(DANGER, 0.5), 2.0 * _k, true)


func _lanes(ci: float) -> void:
	if main.lanes == null:
		return
	for r: Dictionary in main.lanes.routes:
		var kind := String(r["kind"])
		var c := Color(INK, 0.22)
		match kind:
			"lane":
				pass
			"gate":
				c = Color(FOLD_COL, 0.22)
			"spice":
				c = Color(Data.good_color(Data.SPICE), 0.3)
			_:
				if ci <= 0.0:
					continue
				c = Color(INK, 0.14 * ci)
		var pts := PackedVector2Array()
		for p: Vector3 in r["pts"]:
			pts.append(_to_screen(p))
		if bool(r.get("loop", false)) and pts.size() > 1:
			pts.append(pts[0])
		if pts.size() > 1:
			_c_polyline(self, pts, c, 2.0 * _k, true)


func _gates() -> void:
	if main.gates == null:
		return
	var gs: Array = main.gates.gates
	for i in gs.size():
		if not main.gates.here(i):
			continue
		var g: Dictionary = gs[i]
		var p := _to_screen(g["pos"])
		var to := int(g["to"])
		if i < to:
			_dashed(p, _to_screen(gs[to]["pos"]), Color(FOLD_COL, 0.35), 2.0 * _k, 14.0 * _k)
		if not _on_screen(p, 40.0 * _k):
			continue
		# the tube along its axis and the portal ring across it
		var ax := Vector2((g["axis"] as Vector3).x, (g["axis"] as Vector3).z).normalized()
		var half := maxf(Gates.HALF * _vs, 10.0 * _k)
		_c_line(self, p - ax * half, p + ax * half, Color(FOLD_COL, 0.8), 5.0 * _k, true)
		var side := Vector2(-ax.y, ax.x)
		var rr := 13.0 * _k
		var pulse := 0.6 + 0.4 * sin(_t * 3.0 + i)
		_c_circle(self, p, rr * 1.6, Color(FOLD_COL, 0.15 * pulse), true, -1.0, true)
		_ellipse(p, ax * rr * 0.45, side * rr, Color(FOLD_COL, 0.95), 3.0 * _k)
		_ellipse(p, ax * rr * 0.25, side * rr * 0.55, Color(1, 1, 1, 0.6 * pulse), 2.0 * _k)


func _ellipse(c: Vector2, a: Vector2, b: Vector2, col: Color, w: float) -> void:
	var pts := PackedVector2Array()
	for k in 33:
		var t := TAU * k / 32.0
		pts.append(c + a * cos(t) + b * sin(t))
	_c_polyline(self, pts, col, w, true)


func _dashed(a: Vector2, b: Vector2, c: Color, w: float, dash: float) -> void:
	var l := a.distance_to(b)
	if l < 1.0:
		return
	var d := (b - a) / l
	var s := 0.0
	var n := 0
	# only the part on the chart (zoomed in, most of a long tie is far off it), the dashes where they would be anyway
	var pad := w + 4.0
	var l1 := l
	for ax in 2:
		if absf(d[ax]) < 1e-6:
			if a[ax] < -pad or a[ax] > size[ax] + pad:
				return
			continue
		var t0 := (-pad - a[ax]) / d[ax]
		var t1 := (size[ax] + pad - a[ax]) / d[ax]
		s = maxf(s, minf(t0, t1))
		l1 = minf(l1, maxf(t0, t1))
	s = floorf(s / (dash * 2.0)) * dash * 2.0
	while s < l1 and n < 400:
		_c_line(self, a + d * s, a + d * minf(s + dash, l), c, w, true)
		s += dash * 2.0
		n += 1


func _route_lines() -> void:
	if sel.is_empty() or route.is_empty():
		return
	var legs: Array = route["legs"]
	var via: Array = route["via"]
	for k in legs.size():
		var l: Dictionary = legs[k]
		var a := _to_screen(l["a"])
		var b := _to_screen(l["b"])
		var seg := (l["a"] as Vector3).distance_to(l["b"])
		var tail := float(l["tail"])
		var m := a.lerp(b, 1.0 - tail / maxf(seg, 0.01))
		if bool(l["fold"]):
			_c_line(self, a, m, Color(FOLD_COL, 0.3), 18.0 * _k, true)
			_c_line(self, a, m, FOLD_COL.lightened(0.2), 7.0 * _k, true)
		else:
			m = a
		_dashed(m, b, CRUISE_COL, 6.0 * _k, 10.0 * _k)
		# a gate jump to the next leg: an arc from the mouth to the far mouth
		if k < via.size():
			var e := _to_screen(via[k]["entry"])
			var x := _to_screen(via[k]["exit"])
			var mid := (e + x) * 0.5
			var n := (x - e).orthogonal().normalized() * minf(e.distance_to(x) * 0.25, 160.0 * _k)
			var pts := PackedVector2Array()
			for j in 25:
				var t := j / 24.0
				pts.append(e.lerp(x, t) + n * 4.0 * t * (1.0 - t))
			for j in range(0, 24, 2):
				_c_line(self, pts[j], pts[j + 1], Color(FOLD_COL, 0.9), 3.0 * _k, true)
			_c_circle(self, mid + n, 6.0 * _k, FOLD_COL)


func _wonders(ci: float) -> void:
	if main.wonders == null:
		return
	for k in main.wonders.count():
		var p := _to_screen(main.wonders.pos(k))
		if not _on_screen(p, 80.0 * _k):
			continue
		var s := {"kind": "wonder", "i": k, "pos": main.wonders.pos(k), "name": main.wonders.wonder_name(k),
			"col": main.wonders.color(k), "planet": -1, "goal": main.wonders.pos(k)}
		_glyph_on(self, s, p, 16.0 * _k)
		_hits.append([p, 22.0 * _k, s])
		if _vs > _scale_for(5200.0) or _picked(s):
			_text(p + Vector2(0, 46 * _k), s["name"], 24, Color(main.wonders.color(k).lightened(0.3), 0.85))


func _systems(ci: float) -> void:
	var spice := Data.spice_worlds()
	for s in Data.SYSTEMS.size():
		var p := _to_screen(Data.system_pos(s))
		if not _on_screen(p, Data.system_reach(s) * _vs + 80.0 * _k):
			continue
		var sd := _sel_system(s)
		var hc := _house_col(s)
		var star: Color = Data.SYSTEMS[s]["col"]
		var big := bool(Data.SYSTEMS[s].get("imperial", false)) or bool(Data.SYSTEMS[s].get("sol", false))
		var rr := (19.0 if big else 15.0) * _k
		# its reach, faint; the star; the house ring and emblem
		_c_arc(self, p, Data.system_reach(s) * _vs, 0.0, TAU, 96, Color(hc, 0.16 + 0.1 * ci), 2.0 * _k, true)
		var star_r := maxf(5.0 * _k, Data.star_radius(s) * _vs)
		_c_circle(self, p, star_r * 2.2, Color(star, 0.18), true, -1.0, true)
		_c_circle(self, p, star_r, star, true, -1.0, true)
		if ci < 0.85:
			var a := 1.0 - ci
			var at := p + Vector2(0, -rr - star_r - 6.0 * _k)
			_c_circle(self, at, rr, Color(0.0, 0.04, 0.05, 0.85 * a), true, -1.0, true)
			_c_arc(self, at, rr, 0.0, TAU, 40, Color(hc, a), 3.0 * _k, true)
			if big:
				_c_arc(self, at, rr + 6.0 * _k, 0.0, TAU, 40, Color(GOLD, a), 3.0 * _k, true)
			var fs := _fac(s)
			if fs >= 0:
				_emblem_on(self, fs, at, rr * 1.3, a)
			for i in spice:
				if Data.planet_system(i) == s:
					_vial(p + Vector2(star_r + 22.0 * _k, 0), 15.0 * _k, a)
			_hits.append([at, rr, sd])
		_hits.append([p, maxf(star_r, 16.0 * _k), sd])
		var label_at := p + Vector2(0, maxf(star_r, 10.0 * _k) + 34.0 * _k)
		_text(label_at, Data.system_name(s), 30 if big else 28, Color(hc.lerp(Color.WHITE, 0.45), 0.95))


## A small chevron pointing up (dir > 0) or down.
func _chevron(at: Vector2, dir: int, r: float, c: Color) -> void:
	var u := Vector2(0, -r) * float(dir)
	_c_polyline(self, PackedVector2Array([at - u + Vector2(-r, 0), at + u, at - u + Vector2(r, 0)]), c, maxf(2.0, r * 0.35), true)


func _system_chart(ci: float) -> void:
	var spice := Data.spice_worlds()
	for s in Data.SYSTEMS.size():
		var sp := _to_screen(Data.system_pos(s))
		if not _on_screen(sp, Data.system_reach(s) * _vs):
			continue
		for i in Data.PLANETS.size():
			if Data.planet_system(i) != s:
				continue
			var pp := Data.planet_pos(i)
			var p := _to_screen(pp)
			var moon := Data.planet_parent(i) >= 0
			var oc := _to_screen(Data.planet_pos(Data.planet_parent(i))) if moon else sp
			_c_arc(self, oc, (pp - (Data.planet_pos(Data.planet_parent(i)) if moon else Data.system_pos(s))).length() * _vs, 0.0, TAU, 96, Color(INK, 0.16 * ci), 1.5 * _k, true)
			var r := maxf((5.0 if moon else 9.0) * _k, Data.planet_radius(i) * _vs)
			var pc := Data.planet_color(i)
			_c_circle(self, p, r + 3.0 * _k, Color(pc, 0.25 * ci), true, -1.0, true)
			_c_circle(self, p, r, Color(pc, ci), true, -1.0, true)
			if main.course == i:
				_c_arc(self, p, r + 9.0 * _k, 0.0, TAU, 40, Color(GOLD, ci), 3.0 * _k, true)
			if spice.has(i):
				_vial(p + Vector2(r + 18.0 * _k, -r * 0.5), 13.0 * _k, ci)
			var sel_p := _sel_planet(i)
			_hits.append([p, r + 6.0 * _k, sel_p])
			if ci > 0.45:
				var c := Color(0.9, 1.0, 0.97) if Data.is_market(i) else Color(0.6, 0.75, 0.75)
				_text(p + Vector2(0, r + (22.0 if moon else 30.0) * _k), Data.planet_name(i), 20 if moon else 26, Color(c, ci))
	# stations (dock for the capital's market) and waystations
	if main.lanes != null:
		for o: Dictionary in main.lanes.outposts:
			var kind := String(o["kind"])
			if kind != "station" and kind != "waystation":
				continue
			var p := _to_screen(o["pos"])
			if not _on_screen(p, 30.0 * _k):
				continue
			var h := (9.0 if kind == "station" else 6.0) * _k
			var col := Color(0.3, 0.95, 0.85, ci)
			_c_colored_polygon(self, PackedVector2Array([p + Vector2(0, -h), p + Vector2(h, 0), p + Vector2(0, h), p + Vector2(-h, 0)]), col)
			if kind == "station":
				var mk := int(o["market"])
				var nm := Data.planet_name(mk) if mk >= 0 else ""
				_hits.append([p, h + 6.0 * _k, {"kind": "station", "i": mk, "pos": o["pos"], "name": nm,
					"col": col, "planet": -1, "goal": o["pos"]}])


func _traffic() -> void:
	if main.lanes == null:
		return
	var ship := main.ship.position
	for g: Dictionary in main.lanes.groups:
		var at: Vector3 = main.lanes._group_frame(g)[0]
		if at.distance_to(ship) > 2600.0:
			continue
		var c := CRUISE_COL
		match String(g["kind"]):
			"patrol":
				c = INK
			"convoy":
				c = Color(1.0, 0.92, 0.78)
			"spice":
				c = Data.good_color(Data.SPICE)
		var p := _to_screen(at)
		_c_circle(self, p, 6.0 * _k, Color(c, 0.25), true, -1.0, true)
		_c_circle(self, p, 3.0 * _k, c, true, -1.0, true)
	for pr in main.pirates:
		var p := _to_screen(pr.position)
		_c_circle(self, p, 4.0 * _k, DANGER, true, -1.0, true)


func _ship() -> void:
	var p := _to_screen(main.ship.position)
	var f3 := main.ship.forward()
	var f := Vector2(f3.x, f3.z)
	f = f.normalized() if f.length() > 0.01 else Vector2.UP
	var side := Vector2(-f.y, f.x)
	var s := 18.0 * _k
	_dashed(p, p + f * 90.0 * _k, Color(INK, 0.6), 2.0 * _k, 8.0 * _k)
	_c_circle(self, p, s * 1.6, Color(INK, 0.12 + 0.08 * sin(_t * 4.0)), true, -1.0, true)
	_c_colored_polygon(self, PackedVector2Array([p + f * s, p - f * s * 0.6 + side * s * 0.65, p - f * s * 0.25, p - f * s * 0.6 - side * s * 0.65]), Color.WHITE)


func _picked(s: Dictionary) -> bool:
	return not sel.is_empty() and sel["kind"] == s["kind"] and sel["i"] == s["i"]


func _selection() -> void:
	if sel.is_empty():
		return
	var p := _to_screen(sel["pos"])
	var r := (34.0 + 4.0 * sin(_t * 4.0)) * _k
	var c := GOLD
	for k in 4: # brackets
		var a := TAU * k / 4.0 + PI * 0.25
		_c_arc(self, p, r, a - 0.35, a + 0.35, 10, c, 4.0 * _k, true)


## Scanlines and a sheen, as on the console's glass.
func _scan() -> void:
	var y := 0.0
	var step := 4.0 * _k
	while y < size.y:
		_c_line(self, Vector2(0, y), Vector2(size.x, y), Color(0, 0, 0, 0.14), 1.0)
		y += step
	_c_colored_polygon(self, PackedVector2Array([Vector2.ZERO, Vector2(size.x * 0.4, 0), Vector2(0, size.y * 0.45)]), Color(INK, 0.03))


# ---------------------------------------------------------------- glyphs

## The pick's symbol on any canvas item (the card uses it too).
func _glyph_on(ci: CanvasItem, s: Dictionary, at: Vector2, r: float) -> void:
	var kind := _kind_of(s)
	var sys := String(s["kind"]) == "system"
	var i := int(s["i"])
	_icon_on(ci, kind, at, r, s["col"], {"faction": _fac(i) if sys else -1, "hold": _holder(i) if sys else {},
		"throne": sys and _is_throne(i), "sel": s})


func _ell_on(ci: CanvasItem, c: Vector2, a: Vector2, b: Vector2, col: Color, w: float) -> void:
	var pts := PackedVector2Array()
	for k in 33:
		var t := TAU * k / 32.0
		pts.append(c + a * cos(t) + b * sin(t))
	_c_polyline(ci, pts, col, w, true)


## The spice vial: a small glowing flask (the fuel symbol).
func _vial(at: Vector2, r: float, a: float) -> void:
	var sp := Data.good_color(Data.SPICE)
	_c_circle(self, at, r * 1.15, Color(sp, 0.2 * a), true, -1.0, true)
	var pts := PackedVector2Array([at + Vector2(-0.2, -1.0) * r, at + Vector2(0.2, -1.0) * r, at + Vector2(0.2, -0.45) * r,
		at + Vector2(0.6, 0.1) * r, at + Vector2(0.6, 0.85) * r, at + Vector2(-0.6, 0.85) * r, at + Vector2(-0.6, 0.1) * r,
		at + Vector2(-0.2, -0.45) * r])
	_c_colored_polygon(self, pts, Color(sp.darkened(0.5), a))
	_c_colored_polygon(self, PackedVector2Array([at + Vector2(-0.5, 0.2) * r, at + Vector2(0.5, 0.2) * r, at + Vector2(0.5, 0.75) * r,
		at + Vector2(-0.5, 0.75) * r]), Color(sp.lightened(0.2), a))


func _crest(house: String, at: Vector2, r: float, c: Color) -> void:
	_crest_on(self, house, at, r, c)


## Each house's emblem (DESIGN.md "Houses"), as a few strokes in its colour. Sol: the sun's old sign.
func _crest_on(ci: CanvasItem, house: String, at: Vector2, r: float, c: Color) -> void:
	var w := maxf(1.5, r * 0.16)
	var P := func(x: float, y: float) -> Vector2: return at + Vector2(x, y) * r
	match house:
		"Vael": # a drop inside a ring
			_c_arc(ci, at, r, 0.0, TAU, 32, c, w, true)
			_c_colored_polygon(ci, PackedVector2Array([P.call(0, -0.6), P.call(0.32, 0.05), P.call(0.25, 0.32), P.call(0, 0.45), P.call(-0.25, 0.32), P.call(-0.32, 0.05)]), c)
		"Ossuren": # a rib arch over a star
			_c_arc(ci, P.call(0, 0.35), r * 0.75, PI, TAU, 20, c, w, true)
			_c_arc(ci, P.call(0, 0.35), r * 0.45, PI, TAU, 16, c, w, true)
			_c_circle(ci, P.call(0, 0.2), r * 0.14, c, true, -1.0, true)
		"Aurelline": # a sunburst crown
			_c_colored_polygon(ci, PackedVector2Array([P.call(-0.7, 0.5), P.call(-0.7, -0.2), P.call(-0.35, 0.1), P.call(0, -0.6), P.call(0.35, 0.1), P.call(0.7, -0.2), P.call(0.7, 0.5)]), c)
		"Karst": # a square anvil
			_c_colored_polygon(ci, PackedVector2Array([P.call(-0.8, -0.45), P.call(0.6, -0.45), P.call(0.8, -0.2), P.call(0.25, -0.05), P.call(0.25, 0.3), P.call(0.55, 0.55), P.call(-0.55, 0.55), P.call(-0.25, 0.3), P.call(-0.25, -0.05), P.call(-0.8, -0.2)]), c)
		"Verdane": # a sprouting seed in a circle
			_c_arc(ci, at, r, 0.0, TAU, 32, c, w, true)
			_c_circle(ci, P.call(0, 0.3), r * 0.25, c, true, -1.0, true)
			_c_line(ci, P.call(0, 0.1), P.call(0, -0.5), c, w, true)
			_c_line(ci, P.call(0, -0.25), P.call(0.35, -0.5), c, w, true)
			_c_line(ci, P.call(0, -0.15), P.call(-0.32, -0.4), c, w, true)
		"Sable": # a closed eye
			_c_arc(ci, P.call(0, -0.5), r * 0.85, PI * 0.2, PI * 0.8, 20, c, w, true)
			for x in [-0.45, 0.0, 0.45]:
				_c_line(ci, P.call(x, 0.32 - absf(x) * 0.2), P.call(x * 1.2, 0.62 - absf(x) * 0.2), c, w * 0.8, true)
		"Rhime": # a six-pointed frost star
			for k in 3:
				var d := Vector2.from_angle(PI * k / 3.0 + PI * 0.5) * r
				_c_line(ci, at - d, at + d, c, w, true)
		"Solenne": # a sun disc with long rays
			_c_circle(ci, at, r * 0.38, c, true, -1.0, true)
			for k in 8:
				var d := Vector2.from_angle(TAU * k / 8.0)
				_c_line(ci, at + d * r * 0.55, at + d * r * (1.05 if k % 2 == 0 else 0.8), c, w * 0.8, true)
		"Rusk": # a broken chain
			_ell_on(ci, P.call(-0.38, 0.12), Vector2(r * 0.36, 0), Vector2(0, r * 0.22), c, w)
			_c_arc(ci, P.call(0.38, -0.12), r * 0.3, -PI * 0.6, PI * 0.9, 16, c, w, true)
		"Lirr": # a faceted crystal
			_c_colored_polygon(ci, PackedVector2Array([P.call(0, -0.95), P.call(0.45, -0.3), P.call(0.3, 0.8), P.call(-0.3, 0.8), P.call(-0.45, -0.3)]), c)
			_c_line(ci, P.call(0, -0.95), P.call(0, 0.8), Color(0, 0, 0, 0.5), w * 0.6, true)
		"Nacre": # a spiral shell
			var pts := PackedVector2Array()
			for k in 40:
				var t := k / 39.0
				pts.append(at + Vector2.from_angle(t * TAU * 2.2) * r * (0.1 + 0.85 * t))
			_c_polyline(ci, pts, c, w, true)
		"Astrel": # an astrolabe ring
			_c_arc(ci, at, r, 0.0, TAU, 32, c, w, true)
			_ell_on(ci, at, Vector2(r, 0), Vector2(0, r * 0.35), c, w * 0.8)
			_c_line(ci, P.call(-0.7, 0.7), P.call(0.7, -0.7), c, w * 0.8, true)
		"Corith": # a crowned eight-pointed star
			var star := PackedVector2Array()
			for k in 16:
				star.append(P.call(0, 0.15) + Vector2.from_angle(TAU * k / 16.0 - PI * 0.5) * r * (0.75 if k % 2 == 0 else 0.32))
			_c_colored_polygon(ci, star, c)
			_c_colored_polygon(ci, PackedVector2Array([P.call(-0.4, -0.65), P.call(-0.2, -0.85), P.call(0, -0.7), P.call(0.2, -0.85), P.call(0.4, -0.65)]), GOLD)
		"Sol": # the sun's old sign
			_c_arc(ci, at, r * 0.85, 0.0, TAU, 32, c, w, true)
			_c_circle(ci, at, r * 0.2, c, true, -1.0, true)
		_:
			_c_circle(ci, at, r * 0.4, c, true, -1.0, true)


# ---------------------------------------------------------------- the great houses' open orders

## Each open order (RunState.demands, up to three) as a small sealed letter in its house's colour at the seat that
## asks (Corith for the throne), up and left of the symbol, clear of the flask (up right), the front arrow and the
## name (the letters are added to _blocked first); glowing while your hand holds the whole set. A tap opens the
## DemandCard, whose key sets course to the nearest port that takes it.
func _draw_orders(marks: Array) -> void:
	_letters.clear()
	var run := main.run
	if run == null or not _shown("order") or not ("demands" in run):
		return
	for i in run.demands.size():
		var d: Dictionary = run.demands[i]
		var f := int(d.faction)
		var seat := _seat_system(f)
		for m: Dictionary in marks:
			if not m.has("sel") or String(m["sel"]["kind"]) != "system" or int(m["sel"]["i"]) != seat:
				continue
			var r: float = m["r"]
			var s := maxf(r * 0.62, 13.0 * _k)
			var at: Vector2 = m["p"] + Vector2(-r * 0.8, -r - s * 1.6) # (above, left of the flask: the name keeps its places)
			var near := run.toward(d) >= 1.0
			if near:
				_c_circle(self, at, s * 1.35, Color(DemandLetter.colours(f)[1], 0.18 + 0.12 * sin(_t * 4.0)), true, -1.0, true)
			_flush() # (DemandLetter draws straight onto the chart)
			DemandLetter.draw_letter(self, at, s, f, 0.0, (0.5 + 0.5 * sin(_t * 4.0)) if near else 0.0)
			var box := Rect2(at - Vector2(s, s * 0.7), Vector2(s, s * 0.7) * 2.0)
			_blocked.append(box)
			_letters.append([box.grow(10.0 * _k), i])
			_present["order"] = true


## The system whose seat takes faction f's orders (-1: the throne, at the Emperor's seat, Sol).
func _seat_system(f: int) -> int:
	for s in Data.SYSTEMS.size():
		if f < 0 and Data.system_name(s) == String(Data.EMPEROR_ROW.seat):
			return s
		if f >= 0 and _is_seat(s) and Data.system_faction(s) == f:
			return s
	return -1


func _open_order(i: int) -> void:
	if _dcard == null:
		_dcard = DemandCard.new()
		_dcard.course = func(p: int) -> void: course_on_chart(p)
		_body.add_child(_dcard)
	_dcard.open(main.run, i, "desert", -1)
	# the key: the port that takes it nearest the ship (DemandCard measures from a docked port; here there is none)
	var f := int(main.run.demands[i].faction)
	var best := -1
	var bd := INF
	for p in Data.markets():
		if RunState.takes(f, p):
			var dd := main.ship.position.distance_to(Data.planet_pos(p))
			if dd < bd:
				bd = dd
				best = p
	_dcard._to = best
	_dcard._go.disabled = best < 0


## The band that took your hand (Piracy.stolen, acd1e's), while it can still be caught: a pirate mark with small
## cards behind it where it is now, its way to the lawless port as a dashed red line, the days left beside the
## mark; a tap sets course to it (FlightOverlay keeps that course on the moving band). Claude's look.
func _draw_stolen() -> void:
	_thief_box = Rect2()
	var pir = main.lanes.piracy if main.lanes != null else null
	if pir == null or (pir.stolen as Dictionary).is_empty():
		return
	var at3: Vector3 = pir.stolen_at()
	if at3 == Vector3.INF:
		return
	var red := Color(1.0, 0.32, 0.25)
	var a := _to_screen(at3)
	var b := _to_screen(pir.stolen.to)
	var L := a.distance_to(b)
	if L > 1.0:
		var dash := 14.0 * _k
		var d := 0.0
		while d < L:
			_c_line(self, a.lerp(b, d / L), a.lerp(b, minf(d + dash, L) / L), Color(red, 0.85), 3.0 * _k, true)
			d += dash * 2.0
		_c_arc(self, b, 12.0 * _k, 0.0, TAU, 24, Color(red, 0.9), 2.5 * _k, true)
	var s := 22.0 * _k
	# its cards, fanned behind the mark
	for i in 3:
		var t := (float(i) - 1.0) * 0.32
		var c := a + Vector2(s * 1.05, -s * 0.35)
		var w := Vector2(s * 0.48, s * 0.72)
		var corners := PackedVector2Array()
		for q: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			corners.append(c + (q * w).rotated(t) + Vector2(s * 0.25 * (i - 1), 0))
		_c_colored_polygon(self, corners, Color(0.1, 0.08, 0.06))
		corners.append(corners[0])
		_c_polyline(self, corners, Icon.GOLD, 2.0 * _k, true)
	# the mark: a skull on a red disc, pulsing
	_c_circle(self, a, s * (0.95 + 0.08 * sin(_t * 4.0)), Color(red, 0.9), true, -1.0, true)
	_c_circle(self, a + Vector2(0, -s * 0.16), s * 0.5, Color(0.08, 0.04, 0.03), true, -1.0, true)
	_c_rect(self, Rect2(a + Vector2(-s * 0.3, s * 0.12), Vector2(s * 0.6, s * 0.4)), Color(0.08, 0.04, 0.03))
	_c_circle(self, a + Vector2(-s * 0.2, -s * 0.18), s * 0.13, red, true, -1.0, true)
	_c_circle(self, a + Vector2(s * 0.2, -s * 0.18), s * 0.13, red, true, -1.0, true)
	# days left
	var left := maxi(0, ceili(float(pir.stolen.until) - main.run.day))
	var txt := "%dd" % left
	var font := Skins.font()
	var fs := int(30.0 * _k)
	var tp := a + Vector2(-font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x * 0.5, s * 1.0 + fs)
	_c_string_outline(self, font, tp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, int(6 * _k), Color(0, 0, 0, 0.85))
	_c_string(self, font, tp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, red)
	_thief_box = Rect2(a - Vector2(s, s) * 1.3, Vector2(s, s) * 2.6)
	_blocked.append(_thief_box)


## Set course to the thieves where they are now; the overlay keeps it on them as they fly.
func _hunt() -> void:
	var pir = main.lanes.piracy if main.lanes != null else null
	if pir == null:
		return
	var at3: Vector3 = pir.stolen_at()
	if at3 == Vector3.INF:
		return
	main.set_route(-1, at3, [] as Array[Dictionary])
	if main.hud.overlay != null:
		main.hud.overlay.hunting = true


# ---------------------------------------------------------------- one draw per stage (2026-12-23)
# In Compatibility 2D every draw_circle, draw_arc, draw_polyline and draw_colored_polygon is its own draw call (a39bb
# measured ~527 for this canvas). While `_batching` (inside _draw), the chart's own shapes are gathered as triangles
# with per-vertex colours and drawn once per stage by `_flush` (RenderingServer.canvas_item_add_triangle_array: one
# draw), and its text and textures wait until after that stage's shapes (`_later`), so glyphs and atlas quads batch
# too. Order inside a stage: all shapes, then all text and textures in the order asked. Lines and arcs get a 1 px
# feather each side when antialiased, filled circles a feather ring. Something else drawing onto the chart (Icon,
# DemandLetter) must `_flush()` first. Other canvases (the legend's icons) draw directly as before. Claude's pick
# after the usual practice (batch untextured geometry into one mesh per layer).
var _batching := false
var _bv := PackedVector2Array()
var _bcol := PackedColorArray()
var _later: Array[Callable] = []


var _bi := PackedInt32Array()


func _flush(ci: CanvasItem = self) -> void:
	if not _bi.is_empty():
		RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), _bi, _bv, _bcol)
	_bv = PackedVector2Array()
	_bcol = PackedColorArray()
	_bi = PackedInt32Array()
	var l := _later
	_later = []
	for c: Callable in l:
		c.call()


func _tri(a: Vector2, b: Vector2, c: Vector2, ca: Color, cb: Color, cc: Color) -> void:
	var n := _bv.size()
	_bv.append_array([a, b, c])
	_bcol.append_array([ca, cb, cc])
	_bi.append_array([n, n + 1, n + 2])


func _quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2, ca: Color, cb: Color, cc: Color, cd: Color) -> void:
	var n := _bv.size()
	_bv.append_array([a, b, c, d])
	_bcol.append_array([ca, cb, cc, cd])
	_bi.append_array([n, n + 1, n + 2, n, n + 2, n + 3])


## A line through pts: each point gives two points either side of it (mitred, capped so sharp turns don't spike) and,
## antialiased, two more a pixel out at no alpha; the pieces share them. No calls inside the loop: the chart puts
## thousands of points through here (it was a call a triangle, 40,000 a frame zoomed in: most of the chart's time).
func _b_polyline(pts: PackedVector2Array, col: Color, width: float, aa: bool) -> void:
	var n := pts.size()
	if n < 2:
		return
	var w := maxf(width, 1.0) * 0.5
	var o := w + 1.0
	var clear := Color(col, 0.0)
	var cc := PackedColorArray([clear, col, col, clear] if aa else [col, col])
	var base := _bv.size()
	var d0 := Vector2.ZERO
	for i in n:
		var p := pts[i]
		var d1 := (pts[i + 1] - p).normalized() if i < n - 1 else Vector2.ZERO
		var d := d0 + d1
		if d.length_squared() < 1e-6:
			d = d1 if d1 != Vector2.ZERO else d0
		d = d.normalized()
		var k := d.dot(d1 if d1 != Vector2.ZERO else d0)
		var m := Vector2(-d.y, d.x) / clampf(absf(k), 0.5, 1.0) * (-1.0 if k < 0.0 else 1.0)
		d0 = d1
		if aa:
			_bv.append(p + m * o)
			_bv.append(p + m * w)
			_bv.append(p - m * w)
			_bv.append(p - m * o)
		else:
			_bv.append(p + m * w)
			_bv.append(p - m * w)
		_bcol.append_array(cc)
	if aa:
		for i in n - 1:
			var a := base + i * 4
			_bi.append_array([a, a + 4, a + 5, a, a + 5, a + 1, a + 1, a + 5, a + 6, a + 1, a + 6, a + 2, a + 2, a + 6, a + 7, a + 2, a + 7, a + 3])
	else:
		for i in n - 1:
			var a := base + i * 2
			_bi.append_array([a, a + 2, a + 3, a, a + 3, a + 1])


func _b_arc_pts(c: Vector2, r: float, a0: float, a1: float, n: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	n = maxi(n, 2)
	for i in n:
		var a := lerpf(a0, a1, float(i) / float(n - 1))
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	return pts


func _b_circle(c: Vector2, r: float, col: Color, filled: bool, width: float, aa: bool) -> void:
	var n := clampi(int(r * 0.6) + 10, 12, 64)
	if not filled:
		_b_polyline(_b_arc_pts(c, r, 0.0, TAU, n + 1), col, width, aa)
		return
	var base := _bv.size()
	var clear := Color(col, 0.0)
	_bv.append(c)
	_bcol.append(col)
	for i in n: # (the rim, and a pixel out at no alpha)
		var d := Vector2.from_angle(TAU * i / n)
		_bv.append(c + d * r)
		_bv.append(c + d * (r + 1.0))
		_bcol.append(col)
		_bcol.append(clear)
	for i in n:
		var a := base + 1 + i * 2
		var b := base + 1 + ((i + 1) % n) * 2
		_bi.append_array([base, a, b])
		if aa:
			_bi.append_array([a, a + 1, b + 1, a, b + 1, b])


func _b_poly(pts: PackedVector2Array, col: Color) -> void:
	if pts.size() < 3:
		return
	var tris := Geometry2D.triangulate_polygon(pts)
	if tris.is_empty(): # (a twisted outline: fan it, as the GPU would have)
		for i in range(1, pts.size() - 1):
			_tri(pts[0], pts[i], pts[i + 1], col, col, col)
		return
	for i in range(0, tris.size(), 3):
		_tri(pts[tris[i]], pts[tris[i + 1]], pts[tris[i + 2]], col, col, col)


## The wrappers every chart drawing goes through: batched when drawing onto the chart in _draw (or a layer of it in its
## own draw: _layer), else drawn directly.
func _c_circle(ci: CanvasItem, c: Vector2, r: float, col: Color, filled := true, width := -1.0, aa := false) -> void:
	if ci == self and _batching:
		_b_circle(c, r, col, filled, width, aa)
	else:
		ci.draw_circle(c, r, col, filled, width, aa)


func _c_arc(ci: CanvasItem, c: Vector2, r: float, a0: float, a1: float, n: int, col: Color, width := -1.0, aa := false) -> void:
	if ci == self and _batching:
		_b_polyline(_b_arc_pts(c, r, a0, a1, n), col, width, aa)
	else:
		ci.draw_arc(c, r, a0, a1, n, col, width, aa)


func _c_line(ci: CanvasItem, a: Vector2, b: Vector2, col: Color, width := -1.0, aa := false) -> void:
	if ci == self and _batching:
		_b_polyline(PackedVector2Array([a, b]), col, width, aa)
	else:
		ci.draw_line(a, b, col, width, aa)


func _c_polyline(ci: CanvasItem, pts: PackedVector2Array, col: Color, width := -1.0, aa := false) -> void:
	if ci == self and _batching:
		_b_polyline(pts, col, width, aa)
	else:
		ci.draw_polyline(pts, col, width, aa)


func _c_colored_polygon(ci: CanvasItem, pts: PackedVector2Array, col: Color) -> void:
	if ci == self and _batching:
		_b_poly(pts, col)
	else:
		ci.draw_colored_polygon(pts, col)


func _c_rect(ci: CanvasItem, r: Rect2, col: Color, filled := true, width := -1.0, aa := false) -> void:
	if ci == self and _batching:
		if filled:
			_quad(r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y), col, col, col, col)
		else:
			_b_polyline(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y), r.position]), col, width, aa)
	else:
		ci.draw_rect(r, col, filled, width, aa)


func _c_primitive(ci: CanvasItem, pts: PackedVector2Array, cols: PackedColorArray, uvs: PackedVector2Array) -> void:
	if ci == self and _batching and pts.size() == 3 and cols.size() == 3:
		_tri(pts[0], pts[1], pts[2], cols[0], cols[1], cols[2])
	else:
		ci.draw_primitive(pts, cols, uvs)


func _c_texture_rect_region(ci: CanvasItem, tex: Texture2D, r: Rect2, src: Rect2, mod := Color.WHITE) -> void:
	if ci == self and _batching:
		_later.append(draw_texture_rect_region.bind(tex, r, src, mod))
	else:
		ci.draw_texture_rect_region(tex, r, src, mod)


func _c_texture_rect(ci: CanvasItem, tex: Texture2D, r: Rect2, tile: bool, mod := Color.WHITE) -> void:
	if ci == self and _batching:
		_later.append(draw_texture_rect.bind(tex, r, tile, mod))
	else:
		ci.draw_texture_rect(tex, r, tile, mod)


func _c_string(ci: CanvasItem, font: Font, at: Vector2, t: String, align := HORIZONTAL_ALIGNMENT_LEFT, w := -1.0, fs := 16, col := Color.WHITE) -> void:
	if ci == self and _batching:
		_later.append(draw_string.bind(font, at, t, align, w, fs, col))
	else:
		ci.draw_string(font, at, t, align, w, fs, col)


func _c_string_outline(ci: CanvasItem, font: Font, at: Vector2, t: String, align := HORIZONTAL_ALIGNMENT_LEFT, w := -1.0, fs := 16, size := 1, col := Color.WHITE) -> void:
	if ci == self and _batching:
		_later.append(draw_string_outline.bind(font, at, t, align, w, fs, size, col))
	else:
		ci.draw_string_outline(font, at, t, align, w, fs, size, col)


static func _has_figure(t: String) -> bool:
	for ch in t:
		if ch >= "0" and ch <= "9":
			return true
	return false
