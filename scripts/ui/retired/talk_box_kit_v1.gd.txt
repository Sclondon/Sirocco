class_name TalkBox
extends Control
## The encounter box (the user, 2026-12-22: "the encounters shouldnt just have a check or x button, we should have a
## character text box say something, or the game narrator describes the event and your options"). In the lower part
## of the screen, just above the console, so the ship and the other vessel stay in view: who is speaking (the console
## screen's painted bust in their colour, a name, their house or band) or, when nobody is there, the event's symbol
## and no name (the narrator); a few sentences that type out (a tap finishes them); then the choices as full-width
## buttons at thumb height, each with its known cost or risk at the right, or, dimmed, why it can't be taken. A choice
## shows a short reply or outcome line, then the box closes (after a moment, or a tap) and its outcome runs. The game
## holds meanwhile (Main.S.POPUP). Words come from EncounterLines. The frame, the bust's well and the choices are the
## panel kit (Kit, through Skins' theme: ceramic frame, glass inside, bronze buttons), in the last market's local look.
## Layout and numbers are Claude's picks.

const TYPE_RATE := 70.0 # characters a second
const REPLY_TIME := 1.8 # seconds a reply stays before the box closes by itself

var main: Main
var _body: Control
var _panel: PanelContainer
var _portrait: Control
var _icon: Icon
var _name: Label
var _who: Label
var _text: Label
var _choices: VBoxContainer
var _spec := {}
var _shown := 0.0
var _reply_t := -1.0
var _then: Callable
var _color := Color.WHITE
var _bust := ""


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS # (the kit is drawn at 2x)
	_body = Control.new()
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_body)
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.gui_input.connect(_on_tap)
	_body.add_child(_panel)
	# (a little more margin inside the kit frame's own, so text never touches the amber line)
	var pad := MarginContainer.new()
	for side in ["left", "right"]:
		pad.add_theme_constant_override("margin_" + side, 6)
	for side in ["top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, 0)
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(pad)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	pad.add_child(col)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 28)
	col.add_child(head)
	_portrait = Control.new()
	_portrait.custom_minimum_size = Vector2(96, 112)
	_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_portrait.draw.connect(_draw_bust)
	var well := PanelContainer.new() # the bust in a bronze-rimmed glass well, as in the concept
	well.theme_type_variation = "Inset"
	well.mouse_filter = Control.MOUSE_FILTER_IGNORE
	well.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	well.add_child(_portrait)
	head.add_child(well)
	_icon = Icon.make("crate", 90)
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon.position = Vector2(3, 11)
	_portrait.add_child(_icon)
	var names := VBoxContainer.new()
	names.alignment = BoxContainer.ALIGNMENT_CENTER
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(names)
	_name = Label.new()
	_name.add_theme_font_size_override("font_size", 40)
	names.add_child(_name)
	_who = Label.new()
	_who.add_theme_font_size_override("font_size", 34)
	_who.modulate = Color(1, 1, 1, 0.65)
	names.add_child(_who)
	_text = Label.new()
	_text.add_theme_font_size_override("font_size", 38)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_text)
	_choices = VBoxContainer.new()
	_choices.add_theme_constant_override("separation", 8)
	col.add_child(_choices)
	resized.connect(_fit)
	hide()


## Opens the box. spec: name (empty for the narrator), who (house or band), color, bust ("pirate", "trader" or "" for
## the narrator), icon (the narrator's symbol), text, choices: [{text, note?, note_color?, enabled?, reason?, reply?,
## do: Callable}].
func open(spec: Dictionary) -> void:
	_spec = spec
	_color = spec.get("color", Icon.AMBER)
	_bust = String(spec.get("bust", ""))
	if main != null and main.hud != null and main.hud.popup != null:
		theme = Skins.theme(main.hud.popup.skin)
	_icon.visible = _bust == ""
	if _bust == "":
		_icon.set_kind(String(spec.get("icon", "crate")), _color)
	_portrait.queue_redraw()
	_name.text = String(spec.get("name", ""))
	_name.add_theme_color_override("font_color", _color.lerp(Color.WHITE, 0.35))
	_name.visible = _name.text != ""
	_who.text = String(spec.get("who", ""))
	_who.visible = _who.text != ""
	_say(String(spec.get("text", "")))
	_reply_t = -1.0
	for c in _choices.get_children():
		c.queue_free()
	var opts: Array = spec.get("choices", [])
	for i in opts.size():
		_choices.add_child(_choice_button(opts[i]))
	show()
	_fit()


func is_open() -> bool:
	return visible


## The box's top as a share of the screen's height (Main keeps the ship drawn above it while it is open).
func top_share() -> float:
	return _panel.get_global_rect().position.y / maxf(size.y, 1.0)


## For the bot and tests: take choice i (or the last that can be taken); instant skips the reply line.
func choose(i: int, instant := false) -> void:
	if not visible or _reply_t >= 0.0:
		if instant and _reply_t >= 0.0:
			_close()
		return
	var opts: Array = _spec.get("choices", [])
	var o: Dictionary = {}
	if i < opts.size() and bool(opts[i].get("enabled", true)):
		o = opts[i]
	else:
		for k in range(opts.size() - 1, -1, -1):
			if bool(opts[k].get("enabled", true)):
				o = opts[k]
				break
	if o.is_empty():
		return
	_take(o)
	if instant:
		_close()


func _choice_button(o: Dictionary) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 96) # (the smallest tap: 96 units)
	var on := bool(o.get("enabled", true))
	b.disabled = not on
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 26
	row.offset_right = -26
	b.add_child(row)
	var t := Label.new()
	t.text = String(o.get("text", ""))
	t.add_theme_font_size_override("font_size", 38)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(t)
	var note := Label.new()
	note.text = String(o.get("note", "")) if on else String(o.get("reason", ""))
	note.add_theme_font_size_override("font_size", 34)
	note.add_theme_color_override("font_color", o.get("note_color", Icon.AMBER) if on else Color(1, 1, 1, 0.8))
	note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(note)
	if not on:
		b.modulate = Color(1, 1, 1, 0.5)
	b.pressed.connect(_take.bind(o))
	return b


func _take(o: Dictionary) -> void:
	_then = o["do"]
	for c in _choices.get_children():
		c.queue_free()
	var reply := String(o.get("reply", ""))
	if reply == "":
		_close()
		return
	_say(reply)
	_reply_t = REPLY_TIME
	get_tree().process_frame.connect(_fit, CONNECT_ONE_SHOT) # (the box shrinks to the reply once the choices are freed)


func _close() -> void:
	hide()
	_reply_t = -1.0
	var f := _then
	_then = Callable()
	if f.is_valid():
		f.call()


func _say(s: String) -> void:
	_text.text = s
	_shown = 0.0
	_text.visible_characters = 0


func _process(delta: float) -> void:
	if not visible:
		return
	if _text.visible_characters >= 0:
		_shown += delta * TYPE_RATE
		_text.visible_characters = int(_shown)
		if _shown >= _text.text.length():
			_text.visible_characters = -1
	elif _reply_t >= 0.0:
		_reply_t -= delta
		if _reply_t < 0.0:
			_close()


## A tap on the box: finish the text, or close a reply that is done.
func _on_tap(e: InputEvent) -> void:
	var down: bool = (e is InputEventScreenTouch and e.pressed) or (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT)
	if not down:
		return
	if _text.visible_characters >= 0:
		_text.visible_characters = -1
	elif _reply_t >= 0.0:
		_close()


## Sized like the other cards (a UI unit at least half a pixel), the box sits just above the console.
func _fit() -> void:
	var k := Skins.zoom(self)
	_body.scale = Vector2(k, k)
	_body.size = size / k
	var bottom := size.y
	if main != null and main.hud != null and main.hud.console != null and main.hud.console.is_visible_in_tree():
		bottom = main.hud.console.top()
	var w := minf(size.x / k - 32.0, 820.0)
	_panel.custom_minimum_size = Vector2(w, 0)
	_panel.size = Vector2(w, 0)
	_panel.reset_size()
	_panel.position = Vector2((size.x / k - w) * 0.5, bottom / k - 14.0 - _panel.get_combined_minimum_size().y)


## The speaker as the console screen paints callers: their colour behind a dark bust, a lit visor for pirates, a
## hood and two eyes for traders.
func _draw_bust() -> void:
	if _bust == "":
		return
	var pr := Rect2(Vector2.ZERO, _portrait.size)
	var col := _color
	_portrait.draw_polygon(PackedVector2Array([pr.position, pr.position + Vector2(pr.size.x, 0), pr.end, pr.position + Vector2(0, pr.size.y)]),
		PackedColorArray([Color(col, 0.55), Color(col, 0.55), Color(col * 0.15, 1.0), Color(col * 0.15, 1.0)]))
	var s := pr.size.x / 186.0
	var mid := pr.size.x * 0.5
	var sil := Color(0.02, 0.03, 0.04)
	var y0 := pr.size.y - 234.0 * s
	var p := func(x: float, y: float) -> Vector2: return Vector2(x, y0 + y * s)
	_portrait.draw_colored_polygon(PackedVector2Array([p.call(8 * s, 234), p.call(22 * s, 204), p.call(mid - 30 * s, 180),
		p.call(mid + 30 * s, 180), p.call(pr.size.x - 22 * s, 204), p.call(pr.size.x - 8 * s, 234)]), sil)
	_portrait.draw_rect(Rect2(p.call(mid - 16 * s, 154), Vector2(32, 34) * s), sil)
	_portrait.draw_circle(p.call(mid, 112), 50.0 * s, sil)
	if _bust == "pirate":
		_portrait.draw_rect(Rect2(p.call(mid - 44 * s, 96), Vector2(88, 18) * s), Color(col, 0.95))
	else:
		_portrait.draw_arc(p.call(mid, 112), 60.0 * s, PI * 1.05, PI * 1.95, 24, Color(col * 0.4, 1.0), 16.0 * s)
		_portrait.draw_circle(p.call(mid - 16 * s, 110), 5.0 * s, Color(col, 0.9))
		_portrait.draw_circle(p.call(mid + 16 * s, 110), 5.0 * s, Color(col, 0.9))
	_portrait.draw_rect(pr, Color(col, 0.9), false, 3.0)
