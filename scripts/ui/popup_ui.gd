class_name PopupUI
extends Control
## A small card over the flight view for encounters and the end of a run: a big symbol, a few
## symbol-and-number lines, and symbol buttons. options: [{icon, text, enabled, do: Callable}].
## Worn in the last market's skin (Skins). Paying (a coin option) reads as money going out: a minus on the
## price, on a sell plate; fighting (the crosshair) is a big red-lit plate of its own.

var _body: Control
var _card: PanelContainer
var _icon: Icon
var _lines: VBoxContainer
var _buttons: HBoxContainer
var skin := ""
## The console's screen (set by Console): hails from ships open there instead of on this card.
var screen: ConsoleScreen


## A ship hails you (traders, pirates): on the console's screen when there is one, else on this card.
func hail(icon: String, icon_color: Color, lines: Array, options: Array) -> void:
	if screen != null and screen.is_inside_tree():
		screen.hail(icon, icon_color, lines, options)
	else:
		open(icon, icon_color, lines, options)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS # (the panel kit's art is 2x, mipmapped)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.4)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	_body = Control.new()
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_body)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(center)
	_card = PanelContainer.new()
	_card.custom_minimum_size = Vector2(560, 0)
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
	resized.connect(_fit)
	set_skin("desert")
	hide()


func set_skin(s: String) -> void:
	skin = s
	theme = Skins.theme(s)


func _fit() -> void:
	var k := Skins.zoom(self)
	_body.scale = Vector2(k, k)
	_body.size = size / k


func open(icon: String, icon_color: Color, lines: Array, options: Array) -> void:
	_fit()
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
		row.add_child(Icon.make(String(l[0]), 56, col))
		var lab := Label.new()
		lab.text = String(l[1])
		lab.add_theme_font_size_override("font_size", 48)
		row.add_child(lab)
		_lines.add_child(row)
	for o in options:
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		var k := String(o["icon"])
		var t := String(o.get("text", ""))
		var col: Color = o.get("color", Icon.AMBER)
		if k == "coin" and t.is_valid_int() and not t.begins_with("-"):
			t = "-" + t # paying: money goes out
			b.theme_type_variation = "SellButton"
			col = Icon.GOLD
		elif k == "restart" and not Skins.use_v1:
			b.theme_type_variation = "BuyButton" # (the end card's one way on: the kit's main teal action)
			col = Skins.pal(skin)["buy_text"]
		elif k == "fire":
			b.theme_type_variation = "BuyButton"
			b.self_modulate = Color(1.0, 0.55, 0.45)
			col = Color(0.45, 0.06, 0.02)
		var r := HBoxContainer.new()
		r.alignment = BoxContainer.ALIGNMENT_CENTER
		r.add_theme_constant_override("separation", 8)
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		b.add_child(r)
		r.add_child(Icon.make(k, 70, col))
		if t != "":
			var l := Label.new()
			l.text = t
			l.add_theme_font_size_override("font_size", 46)
			l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			r.add_child(l)
		b.custom_minimum_size = Vector2(230 if t != "" else 170, 128)
		b.disabled = not bool(o.get("enabled", true))
		var f: Callable = o["do"]
		b.pressed.connect(func() -> void:
			hide()
			f.call())
		_buttons.add_child(b)
	show()


func choose(i: int) -> void:
	## For the bot and tests: press option i (of the hail on the console's screen, if one is open there).
	if screen != null and screen.hailing:
		screen.choose(i)
		return
	var kids := _buttons.get_children()
	var live: Array = []
	for k in kids:
		if not k.is_queued_for_deletion():
			live.append(k)
	if i < live.size() and not (live[i] as Button).disabled:
		(live[i] as Button).pressed.emit()
	elif live.size() > 0:
		(live[live.size() - 1] as Button).pressed.emit()
