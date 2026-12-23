class_name PartsPage
extends ScrollContainer
## The port's upgrades page for the card game: ship parts (Cards.PARTS; RunState.offers / buy_part / sell_part). Your
## part slots first (RunState.part_slots, 2 to 5 by hull), each a PartPlate, fitted or empty, a fitted one with its
## sell key (half its price back: a first tap arms it, a second sells); then what this port offers, each with its buy
## key (the price; dim when you can't: no free slot or not the money). The ship viewer (component levels and repair)
## opens from the ship key at the top. Few words: the plates carry the part's name and line, the keys a coin and a
## number. Layout Claude's picks.

signal changed # money or parts changed (PortUI refreshes its header)

const KEY_W := 180.0
const ROW_H := 128.0
const ARM_TIME := 2.5 # s a sell key stays armed

var port: PortUI
var _col: VBoxContainer
var _viewer_b: Button
var _armed := ""
var _armed_at := 0
var _flash := ""
var band := Rect2() # (canvas) where PortUI's leave key stands on this page: no row is laid across it
var _y := 0.0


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
	_y = 0.0
	_add(top, 96.0)
	# your slots
	for k in run.part_slots():
		var id := run.parts[k] if k < run.parts.size() else ""
		var key: Control = null
		if id != "":
			key = _sell_key(id, pal)
		_add(_row(id, skin, key, id != "" and id == _flash), ROW_H)
	# what this port offers
	var offers: Array = []
	for id: String in run.offers(port.planet):
		if not run.parts.has(id):
			offers.append(id)
	if not offers.is_empty():
		var div := HSeparator.new()
		div.custom_minimum_size = Vector2(0, 24)
		_add(div, 24.0)
		for id: String in offers:
			_add(_row(id, skin, _buy_key(id, pal), false), ROW_H)
	_flash = ""


## Adds a row h high to the list, first a gap if it would cross the leave key's band.
func _add(c: Control, h: float) -> void:
	var sep := float(_col.get_theme_constant("separation"))
	if band.has_area():
		var gx := _col.get_global_transform()
		var sc := gx.get_scale().y
		var b0 := (band.position.y - gx.origin.y) / sc - 8.0
		var b1 := (band.end.y - gx.origin.y) / sc + 8.0
		if _y < b1 and _y + h > b0:
			var gap := Control.new()
			gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
			gap.custom_minimum_size = Vector2(0, maxf(0.0, b1 - _y - sep))
			_col.add_child(gap)
			_y += gap.custom_minimum_size.y + sep
	_col.add_child(c)
	_y += h + sep


func _row(id: String, skin: String, key: Control, flash: bool) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var plate := PartPlate.new()
	plate.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	plate.custom_minimum_size = Vector2(0, ROW_H)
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
		plate.pivot_offset = Vector2(260, ROW_H * 0.5)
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
	b.custom_minimum_size = Vector2(KEY_W, ROW_H)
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
	var price := int(Cards.PARTS[id].price)
	var free := run.parts.size() < run.part_slots()
	var rich := run.gold >= price
	var b := _key("BuyButton", "coin" if free else "crate", str(price), pal["text"] if rich else pal["dear"])
	b.name = "Buy_" + id
	b.disabled = not run.can_buy_part(port.planet, id)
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
	var b := _key("SellButton", "check" if armed else "coin", "+%d" % back, pal["cheap"] if armed else pal["text"])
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
	if _armed != "" and is_visible_in_tree() and Time.get_ticks_msec() - _armed_at > int(ARM_TIME * 1000.0):
		refresh() # (an armed sell key lets go)
