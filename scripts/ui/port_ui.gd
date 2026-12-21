class_name PortUI
extends Control
## The port screen while docked: market (buy and sell), shipyard (upgrades, repair), hulls (buy a different
## ship), then launch.

const CHEAP := Color(0.55, 1.0, 0.55)
const DEAR := Color(1.0, 0.55, 0.4)
const PLAIN := Color(1.0, 0.9, 0.75)

var main: Main
var planet := -1
var tab := 0
var _name: Label
var _gold: Label
var _cargo: Label
var _day: Label
var _margin: MarginContainer
var _list: VBoxContainer
var _tab_buttons: Array[Button] = []
var _spinners: Array[Node3D] = [] # hull previews turning in the hull list


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := Panel.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 18)
	add_child(margin)
	# on wide screens keep the lists a phone's width, centred
	_margin = margin
	resized.connect(_fit)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	margin.add_child(col)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	col.add_child(head)
	_name = Label.new()
	_name.add_theme_font_size_override("font_size", 46)
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_name)
	head.add_child(Icon.make("coin", 40))
	_gold = Label.new()
	head.add_child(_gold)
	head.add_child(Icon.make("crate", 40))
	_cargo = Label.new()
	head.add_child(_cargo)
	head.add_child(Icon.make("day", 40))
	_day = Label.new()
	head.add_child(_day)

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 12)
	col.add_child(tabs)
	for k in ["market", "wrench", "ship"]:
		var b := Icon.button(k, Vector2(150, 84))
		b.toggle_mode = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var idx := _tab_buttons.size()
		b.pressed.connect(func() -> void: show_tab(idx))
		tabs.add_child(b)
		_tab_buttons.append(b)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# a finger dragging more than this far scrolls the list instead of pressing what it started on
	scroll.scroll_deadzone = 14
	col.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 10)
	scroll.add_child(_list)

	var launch := Icon.button("launch", Vector2(200, 120))
	launch.name = "Launch"
	launch.pressed.connect(func() -> void: main.undock())
	col.add_child(launch)


func _fit() -> void:
	var side_m := maxi(18, int((size.x - 820.0) * 0.5))
	_margin.add_theme_constant_override("margin_left", side_m)
	_margin.add_theme_constant_override("margin_right", side_m)


func open(p: int) -> void:
	planet = p
	show()
	_fit()
	show_tab(tab)


func show_tab(t: int) -> void:
	tab = t
	for i in _tab_buttons.size():
		_tab_buttons[i].set_pressed_no_signal(i == t)
	rebuild()


func rebuild() -> void:
	if main == null or main.run == null or planet < 0:
		return
	var run := main.run
	_name.text = Data.planet_name(planet)
	_gold.text = str(run.gold)
	_cargo.text = "%d/%d" % [run.cargo_count(), run.capacity()]
	_day.text = str(mini(floori(run.day), RunState.DAYS))
	_spinners.clear()
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	if tab == 0:
		for g in Data.GOODS.size():
			_list.add_child(_good_row(g))
	elif tab == 2:
		for h in Data.HULLS.size():
			_list.add_child(_hull_row(h))
	else:
		for k in Data.UPGRADE_KEYS:
			_list.add_child(_upgrade_row(k))
		_list.add_child(_repair_row())
	_pass_drags(_list)


## Buttons, bars and pips default to STOP, which keeps a finger's drag from the ScrollContainer, so a list could
## not be scrolled by a drag that began on one (the user, 2026-12-21: "you cant scroll the ships menu"). PASS lets
## the drag reach the list as well; a tap still presses the button.
func _pass_drags(n: Node) -> void:
	for c in n.get_children():
		if c is Control and (c as Control).mouse_filter == Control.MOUSE_FILTER_STOP:
			(c as Control).mouse_filter = Control.MOUSE_FILTER_PASS
		_pass_drags(c)


func _act(f: Callable) -> void:
	f.call()
	rebuild()


func _good_row(g: int) -> Control:
	var run := main.run
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.add_child(Icon.make("good", 52, Data.good_color(g)))
	var names := VBoxContainer.new()
	names.custom_minimum_size = Vector2(130, 0)
	names.add_theme_constant_override("separation", -4)
	var n := Label.new()
	n.text = String(Data.GOODS[g]["name"])
	names.add_child(n)
	var held := Label.new()
	held.add_theme_font_size_override("font_size", 22)
	var pr := run.price(planet, g)
	if run.cargo[g] > 0:
		held.text = "x%d  %d" % [run.cargo[g], run.avg_paid(g)]
		held.modulate = CHEAP if pr > run.avg_paid(g) else DEAR
	else:
		held.text = " "
	names.add_child(held)
	row.add_child(names)
	var price := Label.new()
	price.text = str(pr)
	price.custom_minimum_size = Vector2(90, 0)
	price.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	price.add_theme_font_size_override("font_size", 32)
	var ratio := float(pr) / Data.good_base(g)
	price.modulate = CHEAP if ratio < 0.8 else (DEAR if ratio > 1.3 else PLAIN)
	price.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(price)
	var bsz := Vector2(76, 76)
	var sell_all := Icon.button("all_out", bsz)
	sell_all.disabled = run.cargo[g] <= 0
	sell_all.pressed.connect(func() -> void: _act(func() -> void: run.sell_all(planet, g)))
	row.add_child(sell_all)
	var sell := Icon.button("minus", bsz)
	sell.disabled = run.cargo[g] <= 0
	sell.pressed.connect(func() -> void: _act(func() -> void: run.sell(planet, g)))
	row.add_child(sell)
	var can_buy := run.gold >= pr and run.space() > 0
	var buy := Icon.button("plus", bsz)
	buy.disabled = not can_buy
	buy.pressed.connect(func() -> void: _act(func() -> void: run.buy(planet, g)))
	row.add_child(buy)
	var buy_max := Icon.button("all_in", bsz)
	buy_max.disabled = not can_buy
	buy_max.pressed.connect(func() -> void: _act(func() -> void: run.buy_max(planet, g)))
	row.add_child(buy_max)
	return row


func _upgrade_row(k: String) -> Control:
	var run := main.run
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.add_child(Icon.make(String(Data.UPGRADE_ICONS[k]), 64))
	var pips := HBoxContainer.new()
	pips.add_theme_constant_override("separation", 4)
	var lvl := int(run.levels[k])
	var n_levels: int = (Data.UPGRADE_COSTS[k] as Array).size()
	for i in n_levels:
		var pip := ColorRect.new()
		pip.custom_minimum_size = Vector2(22, 34)
		pip.color = Color(1.0, 0.7, 0.3) if i < lvl else Color(0.3, 0.22, 0.16)
		pip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pips.add_child(pip)
	row.add_child(pips)
	var stat := Label.new()
	stat.text = _stat_text(k)
	stat.add_theme_font_size_override("font_size", 28)
	stat.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stat.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(stat)
	var cost := run.upgrade_cost(k)
	if cost < 0:
		var done := Icon.make("check", 60)
		row.add_child(done)
	else:
		var b := Icon.button_text("coin", str(cost), Vector2(190, 84))
		b.disabled = run.gold < cost
		b.pressed.connect(func() -> void: _act(func() -> void: run.upgrade(k)))
		row.add_child(b)
	return row


func _stat_text(k: String) -> String:
	var run := main.run
	var lvl := int(run.levels[k])
	var maxed := run.upgrade_cost(k) < 0
	var now := 0
	var nxt := 0
	match k:
		"hold":
			now = run.capacity()
			nxt = now + 15
		"hull":
			now = int(run.max_hull())
			nxt = now + 40
		"engine":
			now = int(run.max_speed())
			nxt = now + 9
		"guns":
			now = int(run.gun_damage())
			nxt = now + 6
	if maxed or lvl < 0:
		return str(now)
	return "%d > %d" % [now, nxt]


func _process(delta: float) -> void:
	for s in _spinners:
		s.rotate_y(delta * 0.6)


## One hull in the hull list: a small turning model, its name, four stat bars (with the upgrades you own),
## and the price after trade-in; a check on the hull you fly; a red hold size when your cargo would not fit.
func _hull_row(h: int) -> Control:
	var run := main.run
	var box := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.3, 0.2, 0.12, 0.55) if h == run.kind else Color(0.0, 0.0, 0.0, 0.0)
	sb.set_corner_radius_all(10)
	box.add_theme_stylebox_override("panel", sb)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	row.add_child(_hull_preview(h, Vector2(180, 150)))

	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 0)
	var n := Label.new()
	n.text = String(Data.HULLS[h]["name"])
	n.add_theme_font_size_override("font_size", 28)
	col.add_child(n)
	var lv: Dictionary = run.levels
	var stats := [
		["crate", Data.hull_stat(h, "hold") + 15 * int(lv["hold"]), 150],
		["hull", Data.hull_stat(h, "hull") + 40 * int(lv["hull"]), 360],
		["engine", Data.hull_stat(h, "speed") + 9 * int(lv["engine"]), 94],
		["fire", Data.hull_stat(h, "guns") + 6 * int(lv["guns"]), 42],
	]
	for st in stats:
		col.add_child(_stat_bar(String(st[0]), int(st[1]), float(st[2])))
	row.add_child(col)

	if h == run.kind:
		var here := Icon.make("check", 64)
		here.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(here)
	elif run.cargo_count() > run.hull_capacity(h):
		# your cargo would not fit: show the hold it has, in red
		var b := Icon.button_text("crate", str(run.hull_capacity(h)), Vector2(170, 84), DEAR)
		b.disabled = true
		(b.get_meta("label") as Label).modulate = DEAR
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(b)
	else:
		var cost := run.hull_cost(h)
		var b := Icon.button_text("coin", str(cost), Vector2(170, 84))
		b.name = "BuyHull%d" % h
		b.disabled = not run.can_change_hull(h)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		b.pressed.connect(func() -> void: _act(func() -> void: main.buy_hull(h)))
		row.add_child(b)
	return box


func _stat_bar(icon: String, v: int, top: float) -> Control:
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", 6)
	r.add_child(Icon.make(icon, 28))
	var back := ColorRect.new()
	back.color = Color(0.3, 0.22, 0.16)
	back.custom_minimum_size = Vector2(120, 12)
	back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var fill := ColorRect.new()
	fill.color = Color(1.0, 0.7, 0.3)
	fill.size = Vector2(120.0 * clampf(v / top, 0.04, 1.0), 12)
	back.add_child(fill)
	r.add_child(back)
	var l := Label.new()
	l.text = str(v)
	l.add_theme_font_size_override("font_size", 22)
	r.add_child(l)
	return r


## A small 3D view of hull h turning on its own: every hull is framed to the same size.
func _hull_preview(h: int, sz: Vector2) -> Control:
	var svc := SubViewportContainer.new()
	svc.custom_minimum_size = sz
	svc.stretch = true
	svc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	svc.add_child(vp)
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_CLEAR_COLOR
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.7, 0.6, 0.5)
	e.ambient_light_energy = 0.7
	we.environment = e
	vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 40, 0)
	sun.light_energy = 1.4
	sun.light_color = Color(1.0, 0.9, 0.78)
	vp.add_child(sun)
	var spin := Node3D.new()
	vp.add_child(spin)
	var m := Models.hull_ship(h)
	m.scale = Vector3.ONE * (6.0 / float(Data.HULLS[h]["size"]))
	spin.add_child(m)
	spin.rotation.y = 0.8 + h * 0.5
	_spinners.append(spin)
	var cam := Camera3D.new()
	cam.fov = 40.0
	var at := Vector3(0, 4.2, 7.6)
	cam.transform = Transform3D(Basis.looking_at(-at), at) # not in the tree yet, so no look_at
	vp.add_child(cam)
	return svc


func _repair_row() -> Control:
	var run := main.run
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.add_child(Icon.make("hull", 64))
	var bar := ProgressBar.new()
	bar.max_value = run.max_hull()
	bar.value = run.hull
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(160, 30)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(bar)
	var cost := run.repair_cost()
	var b := Icon.button_text("wrench", str(cost), Vector2(190, 84))
	b.disabled = cost <= 0 or run.gold <= 0
	b.pressed.connect(func() -> void: _act(func() -> void: run.repair()))
	row.add_child(b)
	return row
