class_name MarketPanel
extends Control
## The galactic market (the user, 2026-12-22: "there needs to be some kind of galactic market place panel, where you
## can see market place graphs of the economy"). Full screen over the game, like the ship viewer: opened only from
## the star chart's graph key (Hud.open_market; the user, 2026-12-23: "the market button should be on the map screen").
## Phone portrait first.
##
## Top: a key per good (its colour, name and, if you carry it, how many) and an overview key. The overview lists
## every good, the biggest risers over OVERVIEW_DAYS first, the biggest fallers last, each with its 30-day line. A
## good: its galaxy-wide price (the mean over every port) as a large line graph over a span you pick, the price now
## and how it moved; below, every port's price, best first (dearest first when you carry it, to sell; cheapest
## otherwise), with its own 30-day line and how many days away. Tapping a port adds its line to the graph (up to
## three, told apart by dash as well as colour); its course key sets it as your destination (the chart's planner).
## Touching the graph shows that day's prices.
## Data: RunState.history (MarketHistory), today's point the live price, so the graph's end is the shop's price.
## Prices are seen live everywhere (Claude's pick, the coordinator's default: the panel is there to show the economy).
## The frame is the panel kit's (Kit "frame", tinted by the market's skin), the graph sits in a glass well. Layout,
## spans and the picks above are Claude's.
##
## Built only while the star chart is open (its one way in), in the chart's own opening frame, and freed with it
## (Hud.market_panel; 2026-12-23, for memory: its controls held about 9 MB from the start). Only the span picked is
## kept between openings.

signal closed

const SPANS := [30, 90, 0] # days shown; 0 = everything kept
const OVERVIEW_DAYS := 14 # the change the overview ranks by
const SPARK_DAYS := 30
const MAX_LINES := 3
# lines: the galaxy-wide price in the primary ink, then up to three ports in the validated dark-surface slots
# (dataviz reference palette: blue, orange, aqua; the first three pass all-pairs), each with its own dash
const INK := Color("#efefef")
const INK2 := Color("#9c9c9c")
const GRID := Color("#303030")
const AXIS := Color("#474747")
const SURFACE := Color("#191919")
const SLOTS := [Color("#338ced"), Color("#e76624"), Color("#00a888")]
const DASHES := [0, 1, 2] # solid, dashed, dotted

var main: Main
var good := -1 # -1 the overview
static var span := 30 # (kept between openings: the panel itself is freed on close)
var lines: Array[int] = [] # ports added to the graph
var sell_first := false
var skin := "desert"

var _paused_game := false
var _body: Control
var _panel: PanelContainer
var _keys: Array[Button] = []
var _over_key: Button
var _close: Button
var _overview: VBoxContainer
var _over_rows: Array[Dictionary] = []
var _detail: VBoxContainer
# held sideways the panel runs in two columns (keys and the graph left, the lists right); _layout moves the pieces
var _col: VBoxContainer
var _wide: HBoxContainer
var _left: VBoxContainer
var _right: VBoxContainer
var _keys_row: Control
var _over_scroll: ScrollContainer
var _dl: VBoxContainer # the good's head, spans and graph when sideways
var _dr: VBoxContainer # its port list when sideways
var _d_parts: Array[Control] = [] # head, spans, graph well, sort row, port list (in that order)
var _well: PanelContainer
var _is_wide := false
var _name_l: Label
var _price_l: Label
var _move_icon: Icon
var _move_l: Label
var _carry_l: Label
var _span_btns: Array[Button] = []
var _graph: MarketGraph
var _sort_btn: Button
var _sort_l: Label
var _port_list: VBoxContainer
var _port_rows := {} # planet -> row dict
var _days := {} # planet -> days away (worked out when opened)
var _seen_day := -1


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS # (the panel kit's art is 2x, mipmapped)
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# light enough that the world behind shows through the see-through glass, as at the port (was 0.7)
	dim.color = Color(0, 0, 0, 0.7 if Skins.use_v1 else 0.3)
	add_child(dim)
	_body = Control.new()
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_body)
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", _frame())
	_body.add_child(_panel)
	_col = VBoxContainer.new()
	_col.add_theme_constant_override("separation", 14)
	_panel.add_child(_col)
	_keys_row = _build_keys()
	_col.add_child(_keys_row)
	_overview = _build_overview()
	_over_scroll = ScrollContainer.new()
	_over_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_over_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_overview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_over_scroll.add_child(_overview)
	_col.add_child(_over_scroll)
	_detail = _build_detail()
	_col.add_child(_detail)
	_d_parts.assign(_detail.get_children())
	_wide = HBoxContainer.new()
	_wide.add_theme_constant_override("separation", 24)
	for side in 2:
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 14)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_wide.add_child(v)
	_left = _wide.get_child(0)
	_right = _wide.get_child(1)
	_dl = VBoxContainer.new()
	_dl.add_theme_constant_override("separation", 10)
	_dl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_dr = VBoxContainer.new()
	_dr.add_theme_constant_override("separation", 10)
	_dr.size_flags_vertical = Control.SIZE_EXPAND_FILL
	resized.connect(_fit)
	hide()


## The panel's frame: the kit's, in the skin's ceramic. (The flat box it replaced is kept below, unused.)
func _frame() -> StyleBox:
	if Skins.use_v1:
		return _frame_v1()
	return Kit.box("frame", Skins.pal(skin)["tint"], false, skin)


func _frame_v1() -> StyleBox:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(SURFACE, 0.97)
	sb.border_color = Color(1.0, 0.8, 0.5, 0.35)
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(18)
	sb.set_content_margin_all(18)
	return sb


func _label(fs: int, c := INK, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", c)
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


# ---------------------------------------------------------------- the goods keys

func _build_keys() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(grid)
	_over_key = _key("graph", "", Icon.AMBER)
	_over_key.pressed.connect(func() -> void: pick(-1))
	grid.add_child(_over_key)
	for g in Data.GOODS.size():
		var b := _key("good", String(Data.GOODS[g]["name"]), Data.good_color(g), g)
		b.pressed.connect(func() -> void: pick(g))
		b.visible = not Data.GOODS[g].get("retired", false) # (Parts: no card, never traded)
		grid.add_child(b)
		_keys.append(b)
	_close = Icon.button("cross", Vector2(96, 96))
	_close.name = "Close"
	_close.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_close.pressed.connect(close)
	row.add_child(_close)
	return row


## The good's baked picture (tools/bake_goods_icons.gd: its trade-screen model, front-on), else its coloured diamond.
func _good_pic(g: int, px: float) -> Control: # (pic_path: "" when it has none)
	var path := pic_path(g)
	if path == "":
		return Icon.make("good", px, Data.good_color(g))
	var t := TextureRect.new()
	t.texture = load(path)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = Vector2(px, px)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


static func pic_path(g: int) -> String:
	var path := "res://assets/ui/goods/%s.png" % String(Data.GOODS[g]["name"]).to_lower()
	return path if ResourceLoader.exists(path) else ""


func _key(icon: String, name_: String, c: Color, g := -1) -> Button:
	var b := Button.new()
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(88, 112)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	var ic: Control = _good_pic(g, 60) if g >= 0 else Icon.make(icon, 56 if name_ != "" else 72, c)
	ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(ic)
	if name_ != "":
		var l := _label(32, INK, HORIZONTAL_ALIGNMENT_CENTER)
		l.text = name_
		v.add_child(l)
	# a count badge when it is in the hold
	var badge := _label(32, Color(0.1, 0.07, 0.03), HORIZONTAL_ALIGNMENT_CENTER)
	var bb := StyleBoxFlat.new()
	bb.bg_color = Icon.GOLD
	bb.set_corner_radius_all(14)
	bb.set_content_margin_all(2)
	bb.content_margin_left = 8
	bb.content_margin_right = 8
	badge.add_theme_stylebox_override("normal", bb)
	badge.position = Vector2(4, 2)
	badge.hide()
	b.add_child(badge)
	b.set_meta("badge", badge)
	return b


# ---------------------------------------------------------------- the overview

func _build_overview() -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var head := HBoxContainer.new()
	head.add_child(_fixed(Control.new(), 64))
	var n := _label(32, INK2)
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(n)
	var sp := _label(32, INK2, HORIZONTAL_ALIGNMENT_CENTER)
	sp.text = "%dd" % SPARK_DAYS
	head.add_child(_fixed(sp, 110))
	head.add_child(_fixed(Control.new(), 100))
	var ch := _label(32, INK2, HORIZONTAL_ALIGNMENT_RIGHT)
	ch.text = "%dd" % OVERVIEW_DAYS
	head.add_child(_fixed(ch, 140))
	v.add_child(head)
	for g in Data.GOODS.size():
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0, 88)
		b.pressed.connect(func() -> void: pick(g))
		var row := HBoxContainer.new()
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		row.offset_left = 8
		row.offset_right = -18 # (clear of the slot's rim)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 8)
		b.add_child(row)
		var ic := _good_pic(g, 64)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(_fixed(ic, 64))
		var name_l := _label(34)
		name_l.text = String(Data.GOODS[g]["name"])
		name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name_l)
		var spark := Spark.new()
		spark.color = Data.good_color(g)
		row.add_child(_fixed(spark, 110))
		var price_l := _label(34, INK, HORIZONTAL_ALIGNMENT_RIGHT)
		row.add_child(_fixed(price_l, 100))
		var move := HBoxContainer.new()
		move.alignment = BoxContainer.ALIGNMENT_END
		var mi := Icon.make("tri_up", 30, INK)
		mi.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		move.add_child(mi)
		var ml := _label(34, INK, HORIZONTAL_ALIGNMENT_RIGHT)
		move.add_child(ml)
		row.add_child(_fixed(move, 140))
		b.visible = not Data.GOODS[g].get("retired", false)
		v.add_child(b)
		_over_rows.append({"button": b, "good": g, "spark": spark, "price": price_l, "icon": mi, "move": ml, "name": name_l})
	return v


## Portrait: one column (keys, then the overview or the good). Sideways: keys and the good's head, spans and graph on
## the left, the overview or the port list on the right, each list scrolling, so nothing runs off the bottom.
func _layout(wide: bool) -> void:
	if wide == _is_wide and _panel.get_child_count() > 0 and _panel.get_child(0) == (_wide if wide else _col):
		return
	_is_wide = wide
	var root: Control = _wide if wide else _col
	for c in _panel.get_children():
		_panel.remove_child(c)
	_panel.add_child(root)
	var put := func(n: Control, p: Control) -> void:
		if n.get_parent() != null:
			n.get_parent().remove_child(n)
		p.add_child(n)
	if wide:
		put.call(_keys_row, _left)
		put.call(_dl, _left)
		put.call(_over_scroll, _right)
		put.call(_dr, _right)
		for i in 3:
			put.call(_d_parts[i], _dl)
		for i in range(3, 5):
			put.call(_d_parts[i], _dr)
		_well.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_graph.custom_minimum_size.y = 160
	else:
		put.call(_keys_row, _col)
		put.call(_over_scroll, _col)
		put.call(_detail, _col)
		for i in 5:
			put.call(_d_parts[i], _detail)
		_well.size_flags_vertical = Control.SIZE_FILL
		_graph.custom_minimum_size.y = 430
	if visible:
		refresh()


func _fixed(c: Control, w: float) -> Control:
	c.custom_minimum_size.x = w
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


# ---------------------------------------------------------------- one good

func _build_detail() -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	_name_l = _label(40)
	head.add_child(_name_l)
	_carry_l = _label(34, Icon.GOLD)
	head.add_child(_carry_l)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(gap)
	_price_l = _label(56)
	head.add_child(_price_l)
	_move_icon = Icon.make("tri_up", 34, INK)
	_move_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(_move_icon)
	_move_l = _label(34)
	head.add_child(_move_l)
	v.add_child(head)
	var spans := HBoxContainer.new()
	spans.add_theme_constant_override("separation", 8)
	for s: int in SPANS:
		var b := Button.new()
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.text = ("%dd" % s) if s > 0 else "All"
		b.custom_minimum_size = Vector2(120, 88)
		b.pressed.connect(func() -> void: set_span(s))
		spans.add_child(b)
		_span_btns.append(b)
	v.add_child(spans)
	_graph = MarketGraph.new()
	_graph.custom_minimum_size = Vector2(0, 430)
	_well = PanelContainer.new() # (the kit's glass well round the graph)
	_well.theme_type_variation = "Inset"
	_well.add_child(_graph)
	v.add_child(_well)
	var sort_row := HBoxContainer.new()
	sort_row.add_theme_constant_override("separation", 10)
	_sort_btn = Icon.button("tri_down", Vector2(96, 88))
	_sort_btn.pressed.connect(func() -> void:
		sell_first = not sell_first
		refresh())
	sort_row.add_child(_sort_btn)
	_sort_l = _label(34, INK2)
	_sort_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sort_row.add_child(_sort_l)
	var dh := _label(32, INK2, HORIZONTAL_ALIGNMENT_CENTER)
	dh.text = "%dd" % SPARK_DAYS
	sort_row.add_child(_fixed(dh, 100))
	sort_row.add_child(_fixed(Control.new(), 90 + 80 + 96 + 32))
	v.add_child(sort_row)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	_port_list = VBoxContainer.new()
	_port_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_port_list.add_theme_constant_override("separation", 6)
	scroll.add_child(_port_list)
	# (the port rows, about half the panel, are made when a good is first shown: _refresh_good)
	return v


func _make_port_row(p: int) -> Dictionary:
	var b := Button.new()
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 100)
	b.pressed.connect(func() -> void: toggle_line(p))
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 8
	row.offset_right = -8
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	b.add_child(row)
	var key := LineKey.new()
	row.add_child(_fixed(key, 48))
	var name_l := _label(34)
	name_l.text = Data.planet_name(p)
	name_l.clip_text = true
	name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name_l)
	var spark := Spark.new()
	row.add_child(_fixed(spark, 100))
	var price_l := _label(36, INK, HORIZONTAL_ALIGNMENT_RIGHT)
	row.add_child(_fixed(price_l, 90))
	var days_l := _label(32, INK2, HORIZONTAL_ALIGNMENT_RIGHT)
	row.add_child(_fixed(days_l, 80))
	var go := Icon.button("course", Vector2(96, 96))
	go.pressed.connect(func() -> void: set_course(p))
	row.add_child(go)
	_port_list.add_child(b)
	return {"button": b, "key": key, "spark": spark, "price": price_l, "days": days_l, "go": go, "name": name_l}


# ---------------------------------------------------------------- opening and closing

## Opens on good g (-1: the overview). In flight it pauses the game, like the ship viewer.
func open(g: int, s: String) -> void:
	skin = s
	theme = Skins.theme(s)
	_panel.add_theme_stylebox_override("panel", _frame())
	good = g
	lines.clear()
	_days.clear()
	show()
	_fit()
	if main.state != Main.S.PORT and not get_tree().paused:
		get_tree().paused = true
		_paused_game = true
	_work_out_days()
	if good >= 0:
		sell_first = main.run.cargo[good] > 0
	refresh()


func close() -> void:
	hide()
	if _paused_game:
		get_tree().paused = false
		_paused_game = false
	closed.emit() # (Hud frees it unless the chart is open: Hud.market_panel)


## The layout not in use (the column upright, or the two sides sideways) is out of the tree: free it with the panel.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for n: Node in [_col, _wide, _dl, _dr, _detail]:
			if is_instance_valid(n) and n.get_parent() == null:
				n.free()


func _fit() -> void:
	if not is_inside_tree():
		return
	var k := Skins.zoom(self)
	_body.scale = Vector2(k, k)
	_body.size = size / k
	var w := _body.size
	_layout(w.x > w.y)
	if not _is_wide: # the graph gives up height on short screens, so the port list keeps room
		_graph.custom_minimum_size.y = clampf(w.y - 1000.0, 200.0, 430.0)
	var pw := minf(w.x - 8.0, 1600.0 if _is_wide else 900.0)
	_panel.position = Vector2((w.x - pw) * 0.5, 4)
	_panel.custom_minimum_size = Vector2(pw, w.y - 8)
	_panel.size = _panel.custom_minimum_size


## Days away for every port, by the chart's own planner (gates and layer changes included) when it is there.
func _work_out_days() -> void:
	var map: MapUI = main.hud.map if main.hud != null else null
	var per_day := maxf(main.run.max_speed(), 1.0) * Main.DAY_SECONDS
	for p in Data.markets():
		if map != null:
			var r: Dictionary = map.plan(Data.planet_pos(p))
			_days[p] = int(r["days"])
		else:
			_days[p] = ceili(main.ship.position.distance_to(Data.planet_pos(p)) / per_day)


func pick(g: int) -> void:
	if g != good:
		lines.clear()
		_graph.hover = -1
		if g >= 0:
			sell_first = main.run.cargo[g] > 0
	good = g
	refresh()


func set_span(s: int) -> void:
	span = s
	_graph.hover = -1
	refresh()


func toggle_line(p: int) -> void:
	if lines.has(p):
		lines.erase(p)
	else:
		if lines.size() >= MAX_LINES:
			lines.remove_at(0)
		lines.append(p)
	refresh()


func set_course(p: int) -> void:
	if main.hud != null and main.hud.map != null and main.hud.map.visible:
		close() # opened from the chart: back to it, the route shown
		main.hud.map.course_on_chart(p)
		return
	if main.hud != null and main.hud.map != null:
		main.hud.map.course_to(p)
	else:
		main.set_route(p, Data.planet_pos(p), [])
	refresh()


func _process(_delta: float) -> void:
	if not visible or main == null or main.run == null:
		return
	# a new day (docked, time can still pass): keep the numbers live
	if floori(main.run.day) != _seen_day:
		refresh()


# ---------------------------------------------------------------- filling in

func refresh() -> void:
	var run := main.run
	if run == null or run.history == null:
		return
	_seen_day = floori(run.day)
	var h := run.history
	_over_key.set_pressed_no_signal(good < 0)
	for g in _keys.size():
		_keys[g].set_pressed_no_signal(g == good)
		var badge: Label = _keys[g].get_meta("badge")
		badge.visible = run.cargo[g] > 0
		badge.text = str(run.cargo[g])
	_over_scroll.visible = good < 0
	_detail.visible = good >= 0 and not _is_wide
	_dl.visible = good >= 0 and _is_wide
	_dr.visible = good >= 0 and _is_wide
	if good < 0:
		_refresh_overview(run, h)
	else:
		_refresh_good(run, h)


func _refresh_overview(run: RunState, h: MarketHistory) -> void:
	var order: Array = []
	for r: Dictionary in _over_rows:
		order.append([h.change(run, int(r["good"]), OVERVIEW_DAYS), r])
	order.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) > float(b[0]))
	for k in order.size():
		var ch: float = order[k][0]
		var r: Dictionary = order[k][1]
		var g: int = r["good"]
		_overview.move_child(r["button"], k + 1)
		var s := h.galaxy_live(run, g)
		(r["spark"] as Spark).set_values(_tail(s, SPARK_DAYS))
		(r["price"] as Label).text = str(roundi(s[s.size() - 1]))
		_set_move(r["icon"], r["move"], ch)
		(r["name"] as Label).text = String(Data.GOODS[g]["name"]) + (("  x" + str(run.cargo[g])) if run.cargo[g] > 0 else "")


func _set_move(icon: Icon, l: Label, ch: float) -> void:
	var pct := roundi(ch * 100.0)
	icon.set_kind("tri_up" if pct > 0 else ("tri_down" if pct < 0 else "minus"), INK)
	l.text = "%d%%" % absi(pct)


func _tail(s: PackedFloat32Array, n: int) -> PackedFloat32Array:
	return s.slice(maxi(0, s.size() - n))


func _refresh_good(run: RunState, h: MarketHistory) -> void:
	var g := good
	var gal := h.galaxy_live(run, g)
	_name_l.text = String(Data.GOODS[g]["name"])
	_carry_l.text = ("x%d" % run.cargo[g]) if run.cargo[g] > 0 else ""
	_price_l.text = str(roundi(gal[gal.size() - 1]))
	var shown := span if span > 0 else gal.size()
	_set_move(_move_icon, _move_l, h.change(run, g, mini(shown, gal.size() - 1)))
	for k in _span_btns.size():
		_span_btns[k].set_pressed_no_signal(int(SPANS[k]) == span)
	# the graph: the galaxy-wide line, then the ports added
	var series: Array = [{"v": gal, "col": INK, "dash": 0, "w": 6.0, "name": "Galaxy"}]
	for k in lines.size():
		var p := lines[k]
		series.append({"v": h.port_live(run, p, g), "col": SLOTS[k], "dash": DASHES[k], "w": 4.5, "name": Data.planet_name(p)})
	_graph.show_series(series, h.first_day, span)
	# the ports, best first
	(_sort_btn.get_meta("icon") as Icon).set_kind("tri_up" if sell_first else "tri_down", Icon.AMBER)
	_sort_l.text = "Sell" if sell_first else "Buy"
	if _port_rows.is_empty():
		for p in Data.markets():
			_port_rows[p] = _make_port_row(p)
	var ports: Array[int] = []
	for p: int in _port_rows:
		ports.append(p)
	ports.sort_custom(func(a: int, b: int) -> bool:
		var pa := run.price(a, g)
		var pb := run.price(b, g)
		return pa > pb if sell_first else pa < pb)
	var paid := run.avg_paid(g)
	for k in ports.size():
		var p := ports[k]
		var r: Dictionary = _port_rows[p]
		_port_list.move_child(r["button"], k)
		# to buy, only the ports that sell it (each sells six kinds at most, Data.stock); to sell, every port buys
		(r["button"] as Control).visible = sell_first or Data.sells(p, g)
		var pr := run.price(p, g)
		var li := lines.find(p)
		(r["button"] as Button).set_pressed_no_signal(li >= 0)
		(r["key"] as LineKey).set_line(SLOTS[li] if li >= 0 else Color(0, 0, 0, 0), DASHES[li] if li >= 0 else 0)
		var sp: Spark = r["spark"]
		sp.color = SLOTS[li] if li >= 0 else INK2
		sp.set_values(_tail(h.port_live(run, p, g), SPARK_DAYS))
		var pl: Label = r["price"]
		pl.text = str(pr)
		# what you carry: a sale here above what you paid shows gold
		pl.add_theme_color_override("font_color", Icon.GOLD if run.cargo[g] > 0 and pr > paid else INK)
		(r["days"] as Label).text = "%dd" % int(_days.get(p, 0))
		var go: Button = r["go"]
		(go.get_meta("icon") as Icon).set_kind("course", Icon.GOLD if main.course == p else Icon.AMBER)


# ---------------------------------------------------------------- small drawn parts

## A small line of the last days, scaled to its own range.
class Spark:
	extends Control
	var values := PackedFloat32Array()
	var color := Color.WHITE

	func set_values(v: PackedFloat32Array) -> void:
		values = v
		queue_redraw()

	func _draw() -> void:
		if values.size() < 2:
			return
		var lo := values[0]
		var hi := values[0]
		for x in values:
			lo = minf(lo, x)
			hi = maxf(hi, x)
		var pad := 10.0
		var r := maxf(hi - lo, maxf(hi * 0.02, 1.0))
		var mid := (hi + lo) * 0.5
		var pts := PackedVector2Array()
		for i in values.size():
			var x := pad + (size.x - pad * 2.0) * i / float(values.size() - 1)
			var y := size.y * 0.5 - (values[i] - mid) / r * (size.y - pad * 2.0)
			pts.append(Vector2(x, y))
		draw_polyline(pts, color, 3.0, true)
		draw_circle(pts[pts.size() - 1], 5.0, color)


## The sample of a port's line (its colour and dash), shown on its row once it is on the graph.
class LineKey:
	extends Control
	var color := Color(0, 0, 0, 0)
	var dash := 0

	func set_line(c: Color, d: int) -> void:
		color = c
		dash = d
		queue_redraw()

	func _draw() -> void:
		if color.a <= 0.0:
			draw_arc(size * 0.5, 14.0, 0.0, TAU, 24, Color(1, 1, 1, 0.3), 3.0, true)
			return
		var y := size.y * 0.5
		MarketGraph.pattern_line(self, PackedVector2Array([Vector2(2, y), Vector2(size.x - 2, y)]), color, 5.0, dash)
