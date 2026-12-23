class_name Hud
extends CanvasLayer
## All the screens: title, flight controls and readouts, port, map, encounter cards, dev panel.
## Laid out for a portrait phone first (720 wide); stretches to landscape and desktop.

var main: Main
var root: Control
var flight: Control
## What the flight controls ask for (Main reads these), set by the console's stick, throttle and fire button.
var stick := ControlState.new()
var lever := ControlState.new()
var fire_btn := ControlState.new()
## The flight controls: a 3D cockpit console along the bottom of the screen (scripts/ui/console.gd).
var console: Console
## The hand opened in flight by a tap on the towed line (HandView, the trade screen's owner's).
var hand_view: HandView
## Retired with the flat controls (see _build_flat_controls): dock, leave and chart are keys on the console now.
var dock_btn: Button
var leave_btn: Button
var map_btn: Button
var day_label: Label
var gold_label: Label
var cargo_label: Label
var hull_bar: ProgressBar
var markers: Markers
var toasts: VBoxContainer
var port: PortUI
var popup: PopupUI
var map: MapUI
var overlay: FlightOverlay # trade routes and territory in the world while flying (the console's overlay key, O)
var title: Control
var best_label: Label
var dev: DevPanel
var flash_rect: ColorRect
var top_bar: PanelContainer
var viewer: ShipViewer
var market: MarketPanel
var rep: ReputationPanel
var view_btn: Button
var _taps := 0
var _tap_time := 0.0


static func make_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 30
	var line := Color(0.9, 0.62, 0.3)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.13, 0.085, 0.06, 0.92)
	normal.border_color = line
	normal.set_border_width_all(3)
	normal.set_corner_radius_all(18)
	normal.set_content_margin_all(8)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.22, 0.14, 0.09, 0.95)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.55, 0.3, 0.12, 0.95)
	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = Color(0.1, 0.08, 0.07, 0.6)
	disabled.border_color = Color(0.4, 0.32, 0.25, 0.6)
	for k in ["normal", "hover", "pressed", "disabled", "focus", "hover_pressed"]:
		var sb: StyleBox = normal
		match k:
			"hover":
				sb = hover
			"pressed", "hover_pressed":
				sb = pressed
			"disabled":
				sb = disabled
			"focus":
				sb = StyleBoxEmpty.new()
		t.set_stylebox(k, "Button", sb)
	t.set_color("font_color", "Button", Color(1, 0.9, 0.75))
	t.set_color("font_disabled_color", "Button", Color(0.6, 0.5, 0.4))
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color(0.07, 0.045, 0.035, 0.96)
	panel.border_color = line
	panel.set_border_width_all(3)
	panel.set_corner_radius_all(22)
	panel.set_content_margin_all(22)
	t.set_stylebox("panel", "PanelContainer", panel)
	var bgp := StyleBoxFlat.new()
	bgp.bg_color = Color(0.06, 0.04, 0.03, 0.97)
	t.set_stylebox("panel", "Panel", bgp)
	t.set_color("font_color", "Label", Color(1, 0.9, 0.78))
	var pb_bg := StyleBoxFlat.new()
	pb_bg.bg_color = Color(0.2, 0.12, 0.08)
	pb_bg.set_corner_radius_all(8)
	var pb_fill := StyleBoxFlat.new()
	pb_fill.bg_color = Color(0.95, 0.62, 0.28)
	pb_fill.set_corner_radius_all(8)
	t.set_stylebox("background", "ProgressBar", pb_bg)
	t.set_stylebox("fill", "ProgressBar", pb_fill)
	return t


static func place(c: Control, anchor: Vector2, offset: Vector2, sz: Vector2) -> void:
	c.anchor_left = anchor.x
	c.anchor_right = anchor.x
	c.anchor_top = anchor.y
	c.anchor_bottom = anchor.y
	c.offset_left = offset.x
	c.offset_top = offset.y
	c.offset_right = offset.x + sz.x
	c.offset_bottom = offset.y + sz.y


func setup(m: Main) -> void:
	main = m
	root = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = make_theme()
	add_child(root)
	_build_flight()
	# (no top strip: the user, 2026-12-23, "Thought I told you to removed the panel up top?"; only the notice projector
	# hangs there. Money, cards, days, the ship key and the dev panel's five taps are on the console. _build_top is
	# retired, not called; top_bar stays null, which every reader checks)
	hand_view = HandView.new()
	hand_view.name = "HandView"
	hand_view.main = m
	add_child(hand_view)
	port = PortUI.new()
	port.main = m
	root.add_child(port)
	port.hide()
	map = MapUI.new()
	map.main = m
	root.add_child(map)
	map.picked.connect(func(i: int) -> void: main.set_course(i))
	map.closed.connect(func() -> void: main.close_map())
	overlay = FlightOverlay.new()
	overlay.main = m
	m.add_child.call_deferred(overlay)
	popup = PopupUI.new()
	root.add_child(popup)
	viewer = ShipViewer.new()
	viewer.main = m
	root.add_child(viewer)
	# (the galactic market is built when opened and freed when closed: market_panel)
	rep = ReputationPanel.new()
	rep.main = m
	rep.show_territory.connect(func(f: int) -> void: map.show_faction(f))
	root.add_child(rep)
	_build_title()
	flash_rect = ColorRect.new()
	flash_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash_rect.color = Color(1.0, 0.25, 0.1, 0.0)
	root.add_child(flash_rect)
	if DevPanel.on_at_start():
		_build_dev()


## The dev panel is built the first time it is asked for (2026-12-23, for memory: its sliders held about 3 MB),
## or at start when it shows from the start (the editor, --dev).
func _build_dev() -> void:
	dev = DevPanel.new()
	dev.main = main
	root.add_child(dev)


func toggle_dev() -> void:
	if dev == null:
		_build_dev()
	dev.toggle()


func _unhandled_key_input(event: InputEvent) -> void:
	if dev == null and event.is_action_pressed("dev"): # (once built, the panel takes its own key)
		toggle_dev()
		get_viewport().set_input_as_handled()


## The galactic market, built if it isn't open (it frees itself when closed), where it always stood among the screens:
## just under the factions' panel.
func market_panel(skin := "desert") -> MarketPanel:
	if market == null:
		market = MarketPanel.new()
		market.main = main
		market.theme = Skins.theme(skin) # (before it enters the tree: theming every control again on open was ~20 ms)
		root.add_child(market)
		root.move_child(market, rep.get_index())
		market.tree_exiting.connect(func() -> void: market = null)
	return market


## RETIRED (2026-12-23), not called: the top strip (day, money, hold, the ship viewer key). See setup.
func _build_top() -> void:
	top_bar = PanelContainer.new()
	top_bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top_bar.offset_bottom = 92
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.04, 0.03, 0.75)
	sb.set_content_margin_all(12)
	if not Skins.use_v1:
		# the panel kit: its keys and hull bar, an amber line under the strip (the full frame is too heavy for a bar)
		top_bar.theme = Skins.theme("desert")
		top_bar.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		sb.border_color = Color(Icon.AMBER, 0.55)
		sb.border_width_bottom = 2
		sb.bg_color = Color(0.03, 0.025, 0.02, 0.8)
	top_bar.add_theme_stylebox_override("panel", sb)
	root.add_child(top_bar)
	var row := HBoxContainer.new()
	# kept narrow enough for 720 units (a portrait phone) with both keys: the market key was pushed off the edge
	row.add_theme_constant_override("separation", 4)
	top_bar.add_child(row)
	var day_box := HBoxContainer.new()
	day_box.mouse_filter = Control.MOUSE_FILTER_STOP
	day_box.gui_input.connect(_on_day_input)
	day_box.add_child(Icon.make("day", 40))
	day_label = Label.new()
	day_box.add_child(day_label)
	row.add_child(day_box)
	row.add_child(_spacer())
	row.add_child(Icon.make("coin", 40))
	gold_label = Label.new()
	row.add_child(gold_label)
	row.add_child(_spacer())
	row.add_child(Icon.make("crate", 40))
	cargo_label = Label.new()
	row.add_child(cargo_label)
	row.add_child(_spacer())
	# no hull any more (the user, 2026-12-23: "I think you should only have a shield gauge its just about protecting the
	# cards"): the shield is a gauge on the desk (Console); the bar is kept, hidden, for old callers
	var hull_icon := Icon.make("hull", 40)
	hull_icon.visible = false
	row.add_child(hull_icon)
	hull_bar = ProgressBar.new()
	hull_bar.show_percentage = false
	hull_bar.custom_minimum_size = Vector2(40, 26)
	hull_bar.size_flags_stretch_ratio = 6.0 # takes most of the spare width (the spacers share the rest)
	hull_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hull_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(hull_bar)
	hull_bar.visible = false
	# the ship viewer (until the console has a key for it)
	view_btn = Icon.button("ship", Vector2(96, 92))
	view_btn.name = "ShipView"
	view_btn.pressed.connect(func() -> void: open_viewer())
	row.add_child(view_btn)
	# (the galactic market's key is on the star chart now: the user, 2026-12-22, "The market button should be on the
	# map screen instead")


func _spacer() -> Control:
	var s := Control.new()
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return s


func _build_flight() -> void:
	flight = Control.new()
	flight.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flight.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(flight)
	markers = Markers.new()
	markers.main = main
	markers.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flight.add_child(markers)
	console = Console.new()
	console.main = main
	console.stick = stick
	console.lever = lever
	console.fire = fire_btn
	flight.add_child(console)
	toasts = VBoxContainer.new()
	toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toasts.alignment = BoxContainer.ALIGNMENT_BEGIN
	place(toasts, Vector2(0.5, 0), Vector2(-200, 226), Vector2(400, 300))
	toasts.visible = false # (retired with the strip: every note goes to the notice projector; kept for old callers)
	flight.add_child(toasts)


## RETIRED (2026-12-20), not called: the flat on-screen controls (TouchPad stick, lever and fire button; the dock,
## leave and chart buttons) that the console replaced. Kept, unused, as the house rule asks.
func _build_flat_controls() -> void:
	var stick_pad := TouchPad.new()
	stick_pad.mode = TouchPad.Mode.STICK
	place(stick_pad, Vector2(0, 1), Vector2(24, -324), Vector2(280, 280))
	flight.add_child(stick_pad)
	var lever_pad := TouchPad.new()
	lever_pad.mode = TouchPad.Mode.LEVER
	place(lever_pad, Vector2(1, 1), Vector2(-134, -400), Vector2(110, 360))
	flight.add_child(lever_pad)
	var fire_pad := TouchPad.new()
	fire_pad.mode = TouchPad.Mode.HOLD
	place(fire_pad, Vector2(1, 1), Vector2(-344, -244), Vector2(196, 196))
	flight.add_child(fire_pad)
	dock_btn = Icon.button_text("dock", "", Vector2(320, 104))
	place(dock_btn, Vector2(0.5, 0), Vector2(-214, 108), Vector2(320, 104))
	dock_btn.pressed.connect(func() -> void: main.dock_near())
	flight.add_child(dock_btn)
	leave_btn = Icon.button("launch", Vector2(104, 104))
	place(leave_btn, Vector2(0.5, 0), Vector2(118, 108), Vector2(104, 104))
	leave_btn.pressed.connect(func() -> void: main.leave_orbit())
	flight.add_child(leave_btn)
	map_btn = Icon.button("map", Vector2(100, 100))
	place(map_btn, Vector2(1, 0), Vector2(-124, 108), Vector2(100, 100))
	map_btn.pressed.connect(func() -> void: main.open_map())
	flight.add_child(map_btn)


## The title: a live scene from the game with carved title art (scripts/ui/title_view.gd).
func _build_title() -> void:
	var tv := TitleView.new()
	root.add_child(tv)
	tv.setup(main)
	title = tv
	best_label = tv.best_label


## Retired, unused: the first title (the name in the UI font over the galaxy, a play button and the best score).
func _build_title_v1() -> void:
	title = Control.new()
	title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(title)
	var col := VBoxContainer.new()
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 40)
	title.add_child(col)
	var name_l := Label.new()
	name_l.text = "SIROCCO"
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_l.add_theme_font_size_override("font_size", 96)
	name_l.add_theme_color_override("font_color", Color(1.0, 0.8, 0.5))
	col.add_child(name_l)
	var play := Icon.button("play", Vector2(220, 220))
	play.name = "Play"
	play.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	play.pressed.connect(func() -> void: main.start_run())
	col.add_child(play)
	var best_row := HBoxContainer.new()
	best_row.alignment = BoxContainer.ALIGNMENT_CENTER
	best_row.add_child(Icon.make("star", 48))
	best_label = Label.new()
	best_row.add_child(best_label)
	col.add_child(best_row)


func show_title(best: int) -> void:
	_hide_all()
	best_label.text = str(best)
	best_label.get_parent().visible = best > 0
	title.show()


func show_flight() -> void:
	_hide_all()
	flight.show()
	refresh()


func show_port(p: int) -> void:
	_hide_all()
	port.open(p)


func show_map() -> void:
	map.open()


func _hide_all() -> void:
	title.hide()
	flight.hide()
	port.hide()
	map.hide()
	popup.hide()
	if top_bar != null:
		top_bar.hide()
	if viewer and viewer.visible:
		viewer.close()
	if market and market.visible:
		market.close()
	if rep and rep.visible:
		rep.close()
	stick.release()
	fire_btn.release()
	if console:
		console.release()


func refresh() -> void:
	var run := main.run
	if run == null:
		return
	if day_label == null: # (the strip is retired)
		return
	day_label.text = "%d/%d" % [mini(floori(run.day), RunState.DAYS), RunState.DAYS]
	gold_label.text = str(run.gold)
	cargo_label.text = "%d/%d" % [run.cargo_count(), run.capacity()]
	hull_bar.max_value = run.max_hull()
	hull_bar.value = run.hull
	# (dock and leave are keys on the console, lit when they can be used: Console._can_dock and _can_leave)


func toast(icon: String, text: String, c: Color = Icon.AMBER) -> void:
	if overlay != null and is_instance_valid(overlay): # (one queue for every flight note, at most two lines: FlightOverlay)
		overlay.push_toast(icon, text, c)
		return
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(Icon.make(icon, 48, c))
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 34)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("outline_size", 8)
	row.add_child(l)
	toasts.add_child(row)
	var tw := row.create_tween()
	tw.tween_interval(2.2)
	tw.tween_property(row, "modulate:a", 0.0, 0.6)
	tw.tween_callback(row.queue_free)


func flash() -> void:
	flash_rect.color.a = 0.35
	var tw := flash_rect.create_tween()
	tw.tween_property(flash_rect, "color:a", 0.0, 0.3)


func _on_day_input(event: InputEvent) -> void:
	# five quick taps on the day opens the dev panel
	if event is InputEventMouseButton and event.pressed:
		var now := Time.get_ticks_msec() / 1000.0
		if now - _tap_time > 0.6:
			_taps = 0
		_tap_time = now
		_taps += 1
		if _taps >= 5:
			_taps = 0
			toggle_dev()


## Opens the ship viewer: at port it sells upgrades in the market's skin; in flight it pauses the game.
func open_viewer() -> void:
	var at_port := main.state == Main.S.PORT
	var s := port.skin if port.skin != "" else "desert"
	viewer.open(at_port, s)


## Opens the galactic market on good g (-1: the overview), in the last market's skin; in flight it pauses the game.
## Over the star chart too (its key is there): the chart stays as it was under it.
func open_market(g := -1) -> void:
	var s := port.skin if port.skin != "" else "desert"
	market_panel(s).open(g, s)


## Opens the factions' reputation screen (f a side's page, -1 the race), over the star chart like the market.
func open_rep(f := -1) -> void:
	rep.open(f)
