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
## Retired with the flat controls (_build_flat_controls, in scripts/ui/retired/hud_retired.gd.txt): dock, leave and chart are keys on the console now.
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
var planet_page: PlanetPage # a world's lore page, only while it is open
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
var swap: DeskSwap # the flight desk and the trade desk changing places (docking, leaving)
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
	# retired to scripts/ui/retired/hud_retired.gd.txt; top_bar stays null, which every reader checks)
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
	map.visibility_changed.connect(_on_map_shown)
	overlay = FlightOverlay.new()
	overlay.main = m
	m.add_child.call_deferred(overlay)
	popup = PopupUI.new()
	root.add_child(popup)
	viewer = ShipViewer.new()
	viewer.main = m
	root.add_child(viewer)
	# (the galactic market is built while the chart is open: market_panel)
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
	swap = DeskSwap.new(self)
	add_child(swap) # (last: it hears presses first)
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


## The galactic market, built only while the star chart is open (its one way in) and freed when the chart closes;
## opened over the chart. Built just after the chart's camera settles (_on_map_shown), so the
## market key answers at once (building it on the tap was a 40-90 ms frame in Chrome on the desktop). Opened from
## anywhere else (tools) it is built on the spot and freed on closing. Placed where it always stood among the
## screens: just under the factions' panel.
func market_panel(skin := "") -> MarketPanel:
	if market == null:
		if skin == "":
			skin = _market_skin()
		market = MarketPanel.new()
		market.main = main
		market.theme = Skins.theme(skin) # (before it enters the tree: theming every control again on open was ~20 ms)
		root.add_child(market)
		root.move_child(market, rep.get_index())
		market.tree_exiting.connect(func() -> void: market = null)
		market.closed.connect(func() -> void:
			if not map.visible:
				_free_market())
	return market


func _market_skin() -> String:
	return port.skin if port.skin != "" else "desert"


func _on_map_shown() -> void:
	if not map.visible:
		if market != null and not market.visible:
			_free_market()
		return
	# a few frames after the camera settles over the chart: a long frame while it swoops would show as a jerk, and the
	# settling frame is already the chart's longest. A tap on the key before then builds it on the spot.
	while map.visible and not map._settled():
		await get_tree().process_frame
	for i in 6:
		await get_tree().process_frame
	# its goods' pictures first, one every other frame: reading all of them as it is built was a long frame on a phone
	var pics: Array[Texture2D] = []
	for g in Data.GOODS.size():
		var path := MarketPanel.pic_path(g)
		if path != "" and map.visible and market == null:
			pics.append(load(path))
			await get_tree().process_frame
			await get_tree().process_frame
	if map.visible:
		market_panel()


func _free_market() -> void:
	if market != null:
		market.queue_free()
		market = null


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


## The title: a live scene from the game with carved title art (scripts/ui/title_view.gd).
func _build_title() -> void:
	var tv := TitleView.new()
	root.add_child(tv)
	tv.setup(main)
	title = tv
	best_label = tv.best_label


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
	var from_flight := swap != null and swap.ready_to_dock()
	_hide_all()
	if from_flight and swap.desk() != null:
		swap.desk().spread = true # (its pictures drawn over the next few frames, while it is still under the screen)
	port.open(p)
	if from_flight:
		swap.to_port()


func show_map() -> void:
	map.open()


func _hide_all() -> void:
	if swap != null:
		swap.stop()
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
	if is_instance_valid(planet_page):
		planet_page.close()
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
	Fonts.use_display(l, 34)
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


## Opens the ship viewer: at port it sells upgrades in the market's skin; in flight it pauses the game.
func open_viewer() -> void:
	var at_port := main.state == Main.S.PORT
	var s := port.skin if port.skin != "" else "desert"
	viewer.open(at_port, s)


## Opens the galactic market on good g (-1: the overview), in the last market's skin; in flight it pauses the game.
## Over the star chart too (its key is there): the chart stays as it was under it.
func open_market(g := -1) -> void:
	var s := _market_skin()
	market_panel(s).open(g, s)


## Opens the factions' reputation screen (f a side's page, -1 the race), over the star chart like the market.
func open_rep(f := -1) -> void:
	rep.open(f)


## Planet i's lore page, over the star chart (built on opening, freed on closing).
func open_planet(i: int) -> void:
	if is_instance_valid(planet_page):
		planet_page.close()
	planet_page = PlanetPage.new(main, i)
	root.add_child(planet_page)
