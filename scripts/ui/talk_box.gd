class_name TalkBox
extends Control
## The encounter box (the user, 2026-12-22: "the encounters shouldnt just have a check or x button, we should have a
## character text box say something, or the game narrator describes the event and your options"). In the lower part
## of the screen, just above the console, so the ship and the other vessel stay in view: who is speaking (a bust in
## their colour, a name, their house or band) or, when nobody is there, the event's symbol and no name (the
## narrator); a few sentences that type out (a tap finishes them); then the choices as full-width keys at thumb
## height, each with its known cost or risk at the right, or, dimmed, why it can't be taken. A choice shows a short
## reply or outcome line, then the box closes (after a moment, or a tap) and its outcome runs. The game holds
## meanwhile (Main.S.POPUP). Words come from EncounterLines.
##
## **A hologram screen projected from the radar** (the user, 2026-12-23: "The even[t] popups need to be hologram
## screens projected from the radar bubble"; the coordinator's brief): no ceramic panel; dark tinted glass with thin
## bright edges, faint scanlines and a slight flicker (shaders/holo_screen.gdshader, one program: the screen and the
## beam), in the radar's teal, or in the speaker's own colour when someone speaks (pirates red). A fan of light rises
## from the radar's glass (Console.housing("Screen")) to the screen's lower edge, and the glass brightens (the baked
## glow sprite, added) while it projects. Opening: the radar pulses, the beam rises, the screen unfolds upward from it
## (OPEN_TIME), then the text types; closing collapses it back down into the radar (CLOSE_TIME), then the outcome runs.
## A tap during either finishes it and still counts. The box's foot sits at the same height every time (the desk's
## top, not the flight pop-ups'), so choices don't move from box to box. The old kit panel is retired in
## scripts/ui/retired/talk_box_kit_v1.gd.txt. Layout, look and numbers are Claude's picks.

const TYPE_RATE := 70.0 # characters a second
const REPLY_TIME := 1.8 # seconds a reply stays before the box closes by itself
const OPEN_TIME := 0.35
const CLOSE_TIME := 0.3
const TEAL := Color(0.36, 0.95, 0.9)
const SHADER := preload("res://shaders/holo_screen.gdshader")
const GLOW := preload("res://assets/fx/glow.png")
const GAP := 14.0 # units between the screen's foot and the desk

var main: Main
var _body: Control
var _frame: Control # the screen: glass and contents, unfolded about its foot
var _glass: ColorRect
var _panel: PanelContainer
var _beam: _Beam
var _glow: TextureRect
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
var _holo := TEAL
var _bust := ""
var _k := 0.0 # 0 folded into the radar .. 1 open
var _dir := 0 # 1 opening, -1 closing, 0 still
var _top_px := 0.0
var _zk := 1.0
var _mat_glass: ShaderMaterial
var _mat_beam: ShaderMaterial


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_beam = _Beam.new()
	_beam.box = self
	_beam.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_beam.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_mat_beam = ShaderMaterial.new()
	_mat_beam.shader = SHADER
	_mat_beam.set_shader_parameter("mode", 1.0)
	_beam.material = _mat_beam
	add_child(_beam)
	_glow = TextureRect.new()
	_glow.texture = GLOW
	_glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_glow.stretch_mode = TextureRect.STRETCH_SCALE
	_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_glow.material = add
	add_child(_glow)
	_body = Control.new()
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_body)
	_frame = Control.new()
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(_frame)
	_glass = ColorRect.new()
	_glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat_glass = ShaderMaterial.new()
	_mat_glass.shader = SHADER
	_glass.material = _mat_glass
	_frame.add_child(_glass)
	_panel = PanelContainer.new()
	var clear := StyleBoxEmpty.new()
	for side in ["left", "right", "top", "bottom"]:
		clear.set("content_margin_" + side, 22.0)
	_panel.add_theme_stylebox_override("panel", clear)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.gui_input.connect(_on_tap)
	_frame.add_child(_panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	_panel.add_child(col)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 28)
	col.add_child(head)
	_portrait = Control.new()
	_portrait.custom_minimum_size = Vector2(96, 112)
	_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_portrait.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_portrait.draw.connect(_draw_bust)
	head.add_child(_portrait)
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
	names.add_child(_who)
	_text = Label.new()
	_text.add_theme_font_size_override("font_size", 38)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_text)
	_choices = VBoxContainer.new()
	_choices.add_theme_constant_override("separation", 10)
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
	# the light: the speaker's own colour, or the radar's teal for the narrator
	_holo = _color.lerp(Color.WHITE, 0.12) if _bust != "" else TEAL
	if main != null and main.hud != null and main.hud.popup != null:
		theme = Skins.theme(main.hud.popup.skin) # (for the font)
	_mat_glass.set_shader_parameter("col", _holo)
	_mat_beam.set_shader_parameter("col", _holo)
	_icon.visible = _bust == ""
	if _bust == "":
		_icon.set_kind(String(spec.get("icon", "crate")), _color)
	_portrait.queue_redraw()
	_name.text = String(spec.get("name", ""))
	_name.add_theme_color_override("font_color", _holo.lerp(Color.WHITE, 0.55))
	_name.visible = _name.text != ""
	_who.text = String(spec.get("who", ""))
	_who.add_theme_color_override("font_color", Color(_holo.lerp(Color.WHITE, 0.4), 0.75))
	_who.visible = _who.text != ""
	_text.add_theme_color_override("font_color", _holo.lerp(Color.WHITE, 0.82))
	_say(String(spec.get("text", "")))
	_reply_t = -1.0
	for c in _choices.get_children():
		c.queue_free()
	var opts: Array = spec.get("choices", [])
	for i in opts.size():
		_choices.add_child(_choice_button(opts[i]))
	var was_open := visible and _dir >= 0 and _k > 0.0
	show()
	_fit()
	if not was_open:
		_k = 0.0
	_dir = 1
	_pose()


func is_open() -> bool:
	return visible


## The box's top as a share of the screen's height when fully open (Main keeps the ship drawn above it).
func top_share() -> float:
	return _top_px / maxf(size.y, 1.0)


## For the bot and tests: take choice i (or the last that can be taken); instant skips the reply line and the fold.
func choose(i: int, instant := false) -> void:
	if _dir < 0: # (folding away: done at once)
		_finish_close()
		return
	if not visible or _reply_t >= 0.0:
		if instant and _reply_t >= 0.0:
			_close(true)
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
	_take(o, instant)
	if instant and visible:
		_close(true)


func _choice_button(o: Dictionary) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 96) # (the smallest tap: 96 units)
	var on := bool(o.get("enabled", true))
	b.disabled = not on
	for st in ["normal", "hover", "pressed", "disabled", "focus", "hover_pressed"]:
		b.add_theme_stylebox_override(st, _key_style(st))
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 26
	row.offset_right = -26
	b.add_child(row)
	var t := Label.new()
	t.text = String(o.get("text", ""))
	t.add_theme_font_size_override("font_size", 38)
	t.add_theme_color_override("font_color", _holo.lerp(Color.WHITE, 0.82))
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


## A choice key in the screen's light: tinted glass a little brighter than the screen, a thin bright rim; brighter
## pressed, faint when it can't be taken.
func _key_style(state: String) -> StyleBox:
	var s := StyleBoxFlat.new()
	var lit := 0.16
	var rim := 0.75
	match state:
		"hover", "pressed", "hover_pressed":
			lit = 0.34
			rim = 1.0
		"disabled":
			lit = 0.08
			rim = 0.35
		"focus":
			return StyleBoxEmpty.new()
	s.bg_color = Color(_holo * lit, 0.55)
	s.border_color = Color(_holo.lerp(Color.WHITE, 0.2), rim)
	s.set_border_width_all(2)
	s.set_corner_radius_all(6)
	return s


func _take(o: Dictionary, instant := false) -> void:
	_then = o["do"]
	for c in _choices.get_children():
		c.queue_free()
	var reply := String(o.get("reply", ""))
	if reply == "":
		_close(instant)
		return
	_say(reply)
	_reply_t = REPLY_TIME
	get_tree().process_frame.connect(_fit, CONNECT_ONE_SHOT) # (the box shrinks to the reply once the choices are freed)


## Folds the screen back into the radar, then runs the outcome (at once when instant: the bot and tests).
func _close(instant := false) -> void:
	_reply_t = -1.0
	if instant:
		_finish_close()
		return
	_dir = -1


func _finish_close() -> void:
	hide()
	_dir = 0
	_k = 0.0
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
	if _dir > 0:
		_k = minf(1.0, _k + delta / OPEN_TIME)
		if _k >= 1.0:
			_dir = 0
	elif _dir < 0:
		_k = maxf(0.0, _k - delta / CLOSE_TIME)
		if _k <= 0.0:
			_pose()
			_finish_close()
			return
	_pose()
	if absf(_panel.size.y - _frame.size.y) > 0.5: # (wrapped text settles its height after layout)
		_fit()
	if _k < 1.0:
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


## A press anywhere while the screen unfolds or folds finishes that first; the press then counts as usual.
func _input(e: InputEvent) -> void:
	if not visible or _dir == 0:
		return
	var down: bool = (e is InputEventScreenTouch and e.pressed) or (e is InputEventMouseButton and e.pressed)
	if not down:
		return
	if _dir > 0:
		_k = 1.0
		_dir = 0
		_pose()
	else:
		_finish_close()


## A tap on the box: finish the text, or close a reply that is done.
func _on_tap(e: InputEvent) -> void:
	var down: bool = (e is InputEventScreenTouch and e.pressed) or (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT)
	if not down:
		return
	if _text.visible_characters >= 0:
		_text.visible_characters = -1
	elif _reply_t >= 0.0:
		_close()


## The radar's glass on the screen (pixels), or an empty rect when the desk isn't shown.
func radar() -> Rect2:
	if main != null and main.hud != null and main.hud.console != null and main.hud.console.is_visible_in_tree():
		return main.hud.console.housing("Screen")
	return Rect2()


## Sized like the other cards (a UI unit at least half a pixel), the box's foot sits just above the desk, always at the
## same height.
func _fit() -> void:
	var k := Skins.zoom(self)
	_zk = k
	_body.scale = Vector2(k, k)
	_body.size = size / k
	# held sideways the screen stands to the left of the ship (beside it, not over it), the beam slanting up to it
	var wide := size.x > size.y
	var w := minf(size.x / k - 32.0, 820.0) if not wide else minf(size.x / k * 0.46, 820.0)
	var x := (size.x / k - w) * 0.5 if not wide else 16.0
	var bottom := size.y
	if main != null and main.hud != null and main.hud.console != null and main.hud.console.is_visible_in_tree():
		var con: Console = main.hud.console
		bottom = con.strip().position.y
		# (clear of the gauges' pod where it stands up over the desk's top edge under the screen: the fuel bubble)
		var bc := con.point("Bubble")
		var rim := con.point("BubbleRim").distance_to(bc)
		if bc.x + rim * 2.0 > x * k and bc.x - rim * 2.0 < (x + w) * k:
			bottom = minf(bottom, bc.y - rim * 1.45)
	_panel.custom_minimum_size = Vector2(w, 0)
	_panel.size = Vector2(w, 0)
	_panel.reset_size()
	var h := _panel.get_combined_minimum_size().y
	_panel.size = Vector2(w, h)
	_frame.size = Vector2(w, h)
	var ceiling := 8.0 # (never over the top bar)
	if main != null and main.hud != null and main.hud.top_bar != null and main.hud.top_bar.is_visible_in_tree():
		ceiling = main.hud.top_bar.get_global_rect().end.y / k + 6.0
	_frame.position = Vector2(x, maxf(ceiling, bottom / k - GAP - h))
	_frame.pivot_offset = Vector2(w * 0.5, h)
	_glass.position = Vector2.ZERO
	_glass.size = Vector2(w, h)
	_mat_glass.set_shader_parameter("px", Vector2(w, h) * k)
	_top_px = _frame.position.y * k if not wide else size.y # (sideways it stands beside the ship: no lift)
	_pose()


## Places the beam, the glow and the screen for how far it has opened (_k): the radar pulses and the beam rises over
## the first 40%, the screen unfolds upward from its foot over the rest.
func _pose() -> void:
	var beam_k := smoothstep(0.0, 0.45, _k)
	var screen_k := smoothstep(0.25, 1.0, _k)
	_frame.scale = Vector2(lerpf(0.6, 1.0, screen_k), maxf(0.02, screen_k))
	_frame.modulate.a = smoothstep(0.0, 0.3, screen_k)
	_mat_glass.set_shader_parameter("open", 1.0)
	_mat_beam.set_shader_parameter("open", beam_k)
	var r := radar()
	_beam.visible = r.has_area() and beam_k > 0.0
	_glow.visible = _beam.visible
	if r.has_area():
		var c := r.get_center()
		var pulse := (1.0 - smoothstep(0.0, 0.5, _k)) * 0.6 # (a flash as it starts)
		var g := minf(r.size.x, r.size.y) * (1.3 + pulse)
		_glow.size = Vector2(g, g)
		_glow.position = c - _glow.size * 0.5
		_glow.modulate = Color(_holo, (0.7 + pulse) * beam_k)
		_beam.queue_redraw()


## The fan of light from the radar's glass to the screen's foot (the screen's shader, mode 1).
class _Beam extends Control:
	var box: TalkBox

	func _draw() -> void:
		var r := box.radar()
		if not r.has_area():
			return
		var k := box._zk
		var f := box._frame
		var w := f.size.x * k * f.scale.x
		var foot_y := (f.position.y + f.size.y) * k
		var cx := (f.position.x + f.size.x * 0.5) * k
		var top_l := Vector2(cx - w * 0.5, foot_y)
		var top_r := Vector2(cx + w * 0.5, foot_y)
		var c := r.get_center()
		var half := r.size.x * 0.28
		var foot := Vector2(c.x, r.position.y + r.size.y * 0.3)
		draw_polygon(PackedVector2Array([top_l, top_r, foot + Vector2(half, 0), foot - Vector2(half, 0)]),
			PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE]),
			PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]), _white())

	# (a polygon drawn without a texture gets no UVs in the shader: a 1 px white one carries them)
	static var _w: ImageTexture
	static func _white() -> ImageTexture:
		if _w == null:
			var im := Image.create(1, 1, false, Image.FORMAT_RGBA8)
			im.fill(Color.WHITE)
			_w = ImageTexture.create_from_image(im)
		return _w


## The speaker as a hologram in the screen's light: a faint field, the bust's silhouette in the light with a bright
## edge, a lit visor for pirates, a hood and two eyes for traders, scanlines over it all.
func _draw_bust() -> void:
	var pr := Rect2(Vector2.ZERO, _portrait.size)
	var col := _holo
	_portrait.draw_rect(pr, Color(col * 0.25, 0.35))
	if _bust != "":
		var s := pr.size.x / 186.0
		var mid := pr.size.x * 0.5
		var body := Color(col, 0.45)
		var y0 := pr.size.y - 234.0 * s
		var p := func(x: float, y: float) -> Vector2: return Vector2(x, y0 + y * s)
		var shoulders := PackedVector2Array([p.call(8 * s, 234), p.call(22 * s, 204), p.call(mid - 30 * s, 180),
			p.call(mid + 30 * s, 180), p.call(pr.size.x - 22 * s, 204), p.call(pr.size.x - 8 * s, 234)])
		_portrait.draw_colored_polygon(shoulders, body)
		_portrait.draw_polyline(shoulders, Color(col.lerp(Color.WHITE, 0.4), 0.9), 2.0, true)
		_portrait.draw_rect(Rect2(p.call(mid - 16 * s, 154), Vector2(32, 34) * s), body)
		_portrait.draw_circle(p.call(mid, 112), 50.0 * s, body)
		_portrait.draw_arc(p.call(mid, 112), 50.0 * s, 0.0, TAU, 32, Color(col.lerp(Color.WHITE, 0.4), 0.9), 2.0, true)
		if _bust == "pirate":
			_portrait.draw_rect(Rect2(p.call(mid - 44 * s, 96), Vector2(88, 18) * s), Color(col.lerp(Color.WHITE, 0.5), 1.0))
		else:
			_portrait.draw_arc(p.call(mid, 112), 60.0 * s, PI * 1.05, PI * 1.95, 24, Color(col, 0.8), 16.0 * s)
			_portrait.draw_circle(p.call(mid - 16 * s, 110), 5.0 * s, Color(col.lerp(Color.WHITE, 0.6), 1.0))
			_portrait.draw_circle(p.call(mid + 16 * s, 110), 5.0 * s, Color(col.lerp(Color.WHITE, 0.6), 1.0))
	var y := 2.0
	while y < pr.size.y:
		_portrait.draw_line(Vector2(0, y), Vector2(pr.size.x, y), Color(0, 0, 0, 0.28), 1.5)
		y += 5.0
	_portrait.draw_rect(pr, Color(col.lerp(Color.WHITE, 0.3), 0.85), false, 2.0)
