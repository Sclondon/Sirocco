class_name PartsPage
extends ScrollContainer
## The port's upgrades page for the card game: ship parts (Cards.PARTS; RunState.offers / buy_part / sell_part). Your
## part slots first (RunState.part_slots, 2 to 5 by hull), each a PartPlate, fitted or empty, a fitted one with its
## sell key (half its price back: a first tap arms it, a second sells); then what this port offers, each with its buy
## key (the price, red when short of money; dim when no slot is free). The ship viewer (component levels and repair)
## opens from the ship key at the top. Few words: the plates carry the part's name and line, the keys a coin and a
## number (selling "+n" in green, buying the price). Rows grow to fill the page (ROW_H to ROW_MAX). PortUI's leave key
## stands at the trade page's deny key (band): no row is laid across it. Layout Claude's picks.

signal changed # money or parts changed (PortUI refreshes its header)

const KEY_W := 180.0
const ROW_H := 128.0
const ROW_MAX := 176.0 # rows grow to fill the page up to this
const TOP_H := 96.0
const DIV_H := 24.0
const ARM_TIME := 2.5 # s a sell key stays armed

var port: PortUI
var _col: VBoxContainer
var _viewer_b: Button
var _armed := ""
var _armed_at := 0
var _flash := ""
var band := Rect2() # (canvas) where PortUI's leave key stands on this page: no row is laid across it
var _y := 0.0
var _row_h := ROW_H
var _laid := Vector2()
var _laid_band := Rect2() # (the page's size and place the rows were laid for: lay again when they change)


func _init() -> void:
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll_deadzone = 14
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_col = VBoxContainer.new()
	_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_col.add_theme_constant_override("separation", 10)
	add_child(_col)


func _run() -> RunState:
	return port.main.run


func refresh() -> void:
	if port == null or port.main == null or port.planet < 0:
		return
	if _armed != "" and Time.get_ticks_msec() - _armed_at > int(ARM_TIME * 1000.0):
		_armed = ""
	for c in _col.get_children():
		_col.remove_child(c)
		c.queue_free()
	var lb := _leave_rect()
	if lb.has_area():
		band = lb
	var run := _run()
	var skin := port.skin
	var pal := Skins.pal(skin)
	# the ship viewer's key (component levels, repair), top right
	var top := HBoxContainer.new()
	top.alignment = BoxContainer.ALIGNMENT_END
	_viewer_b = Icon.button("ship", Vector2(96, 96))
	_viewer_b.name = "Viewer"
	_viewer_b.theme_type_variation = "RoundButton"
	_viewer_b.pressed.connect(func() -> void:
		if port.main.hud != null and port.main.hud.viewer != null:
			port.main.hud.open_viewer())
	top.add_child(_viewer_b)
	# what this port offers (a faction that dislikes you sells none: RunState.rep_open)
	var offers: Array = []
	for id: String in run.offers(port.planet):
		if not run.parts.has(id):
			offers.append(id)
	var refused := offers.is_empty() and Data.port_dev(port.planet) > 0 \
			and not run.rep_open(Data.planet_faction(port.planet), "parts")
	# rows as tall as fill the page (the coordinator: "fill the empty lower half with larger rows"), the leave key's
	# band left clear
	var rows := run.part_slots() + offers.size() + (1 if refused else 0)
	_row_h = ROW_MAX
	while _row_h > ROW_H and _end_y(_row_h, run.part_slots(), rows - run.part_slots()) > size.y:
		_row_h -= 4.0
	_y = 0.0
	_add(top, TOP_H)
	# your slots
	for k in run.part_slots():
		var id := run.parts[k] if k < run.parts.size() else ""
		var key: Control = null
		if id != "":
			key = _sell_key(id, pal)
		_add(_row(id, skin, key, id != "" and id == _flash), _row_h)
	if not offers.is_empty() or refused:
		var div := HSeparator.new()
		div.custom_minimum_size = Vector2(0, DIV_H)
		_add(div, DIV_H)
		for id: String in offers:
			_add(_row(id, skin, _buy_key(id, pal), false), _row_h)
		if refused: # the faction's emblem crossed out: no parts for you here
			_add(_refused(Data.planet_faction(port.planet), pal), _row_h)
	_flash = ""
	_laid = Vector2(size.y, get_global_rect().position.y)
	_laid_band = band


## Where PortUI's leave key really stands (canvas), or an empty rect while it is hidden.
func _leave_rect() -> Rect2:
	var b: Control = port._leave_b if port != null else null
	return b.get_global_rect() if b != null and b.visible else Rect2()


## Where the list would end with rows h high (slots, then the divider and the rest), gaps for the leave key and all.
func _end_y(h: float, slots: int, rest: int) -> float:
	var sep := float(_col.get_theme_constant("separation"))
	var y := TOP_H + sep
	for k in slots + rest + (1 if rest > 0 else 0):
		var rh := DIV_H if k == slots and rest > 0 else h
		y += _gap_before(y, rh) + rh + sep
	return y - sep


## The gap to leave before a row rh high starting at y (list units) so it doesn't cross the leave key's band.
func _gap_before(y: float, rh: float) -> float:
	if not band.has_area():
		return 0.0
	var sep := float(_col.get_theme_constant("separation"))
	var gx := get_global_transform()
	var sc := gx.get_scale().y
	var top := gx.origin.y - scroll_vertical * sc
	var b0 := (band.position.y - top) / sc - 8.0
	var b1 := (band.end.y - top) / sc + 8.0
	if y < b1 and y + rh > b0:
		return maxf(0.0, b1 - y - sep) + sep
	return 0.0


## A row saying this port's faction won't sell you parts: its emblem, crossed, and the words.
func _refused(f: int, pal: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.custom_minimum_size = Vector2(0, _row_h)
	row.add_theme_constant_override("separation", 16)
	var ic := Icon.make("cross", 56, pal["dear"])
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(ic)
	var l := Label.new()
	l.text = ("%s: " % Data.FACTIONS[f]["name"] if f >= 0 else "") + "won't sell you parts"
	l.add_theme_font_size_override("font_size", 36)
	l.add_theme_color_override("font_color", pal["dim"])
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(l)
	return row


## Adds a row h high to the list, first a gap if it would cross the leave key's band.
func _add(c: Control, h: float) -> void:
	var sep := float(_col.get_theme_constant("separation"))
	var g := _gap_before(_y, h)
	if g > 0.0:
		var gap := Control.new()
		gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		gap.custom_minimum_size = Vector2(0, g - sep)
		_col.add_child(gap)
		_y += g
	_col.add_child(c)
	_y += h + sep


func _row(id: String, skin: String, key: Control, flash: bool) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var plate := PartPlate.new()
	plate.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	plate.custom_minimum_size = Vector2(0, _row_h)
	plate.set_part(id, skin, flash)
	row.add_child(plate)
	if key != null:
		row.add_child(key)
	else:
		var gap := Control.new()
		gap.custom_minimum_size = Vector2(KEY_W, 0)
		gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(gap)
	if flash: # (just fitted: it lights and settles)
		plate.pivot_offset = Vector2(260, _row_h * 0.5)
		plate.scale = Vector2(1.04, 1.04)
		var tw := plate.create_tween()
		tw.tween_property(plate, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_interval(0.5)
		tw.tween_callback(func() -> void: plate.set_part(id, skin, false))
	return row


func _key(variation: String, icon: String, text: String, col: Color) -> Button:
	var b := Button.new()
	b.theme_type_variation = variation
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(KEY_W, _row_h)
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 6)
	hb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(hb)
	var ic := Icon.make(icon, 40)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(ic)
	if text != "":
		var l := Label.new()
		l.text = text
		l.add_theme_font_size_override("font_size", 38)
		l.add_theme_color_override("font_color", col)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(l)
	return b


func _buy_key(id: String, pal: Dictionary) -> Button:
	var run := _run()
	var price := run.part_price(id)
	var free := run.parts.size() < run.part_slots()
	var rich := run.gold >= price
	# the price to pay, plainly; red when short of money (the coordinator: "buy shows the price, red when short")
	var b := _key("BuyButton", "coin", str(price), pal["text"] if rich else pal["dear"])
	b.name = "Buy_" + id
	b.disabled = not run.can_buy_part(port.planet, id)
	if not free:
		b.modulate.a = 0.55 # (no slot free: sell one first)
	b.pressed.connect(func() -> void:
		if _run().buy_part(port.planet, id):
			_flash = id
			_armed = ""
			changed.emit()
			refresh())
	return b


func _sell_key(id: String, pal: Dictionary) -> Button:
	var back := roundi(int(Cards.PARTS[id].price) * RunState.PART_BACK)
	var armed := _armed == id
	var b := _key("SellButton", "check" if armed else "coin", "+%d" % back, pal["cheap"]) # (money in: green)
	b.name = "Sell_" + id
	b.pressed.connect(func() -> void:
		if _armed == id and Time.get_ticks_msec() - _armed_at <= int(ARM_TIME * 1000.0):
			_run().sell_part(id)
			_armed = ""
			changed.emit()
		else:
			_armed = id
			_armed_at = Time.get_ticks_msec()
		refresh())
	return b


func _process(_delta: float) -> void:
	if is_visible_in_tree() and port != null and (not is_equal_approx(_laid.x, size.y) or not is_equal_approx(_laid.y, get_global_rect().position.y) \
			or (_leave_rect().has_area() and not _leave_rect().is_equal_approx(_laid_band))):
		refresh() # (laid out afresh: the rows' heights and the leave key's gap follow)
		return
	if _armed != "" and is_visible_in_tree() and Time.get_ticks_msec() - _armed_at > int(ARM_TIME * 1000.0):
		refresh() # (an armed sell key lets go)
