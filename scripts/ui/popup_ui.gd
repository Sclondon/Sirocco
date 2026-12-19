class_name PopupUI
extends Control
## A small card over the flight view for encounters and the end of a run: a big symbol, a few
## symbol-and-number lines, and symbol buttons. options: [{icon, text, enabled, do: Callable}].

var _card: PanelContainer
var _icon: Icon
var _lines: VBoxContainer
var _buttons: HBoxContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.35)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	_card = PanelContainer.new()
	_card.custom_minimum_size = Vector2(520, 0)
	center.add_child(_card)
	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 18)
	_card.add_child(col)
	_icon = Icon.make("pirate", 130)
	_icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(_icon)
	_lines = VBoxContainer.new()
	_lines.add_theme_constant_override("separation", 6)
	col.add_child(_lines)
	_buttons = HBoxContainer.new()
	_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	_buttons.add_theme_constant_override("separation", 18)
	col.add_child(_buttons)
	hide()


func open(icon: String, icon_color: Color, lines: Array, options: Array) -> void:
	_icon.set_kind(icon, icon_color)
	for c in _lines.get_children():
		c.queue_free()
	for c in _buttons.get_children():
		c.queue_free()
	for l in lines:
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 10)
		var col: Color = l[2] if l.size() > 2 else Icon.AMBER
		row.add_child(Icon.make(String(l[0]), 52, col))
		var lab := Label.new()
		lab.text = String(l[1])
		lab.add_theme_font_size_override("font_size", 40)
		row.add_child(lab)
		_lines.add_child(row)
	for o in options:
		var b: Button
		var t := String(o.get("text", ""))
		var col: Color = o.get("color", Icon.AMBER)
		if t == "":
			b = Icon.button(String(o["icon"]), Vector2(140, 120), col)
		else:
			b = Icon.button_text(String(o["icon"]), t, Vector2(210, 120), col)
		b.disabled = not bool(o.get("enabled", true))
		var f: Callable = o["do"]
		b.pressed.connect(func() -> void:
			hide()
			f.call())
		_buttons.add_child(b)
	show()


func choose(i: int) -> void:
	## For the bot and tests: press option i.
	var kids := _buttons.get_children()
	var live: Array = []
	for k in kids:
		if not k.is_queued_for_deletion():
			live.append(k)
	if i < live.size() and not (live[i] as Button).disabled:
		(live[i] as Button).pressed.emit()
	elif live.size() > 0:
		(live[live.size() - 1] as Button).pressed.emit()
