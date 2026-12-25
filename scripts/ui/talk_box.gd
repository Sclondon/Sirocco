class_name TalkBox
extends Control
## The encounter box (the user, 2026-12-22: "the encounters shouldnt just have a check or x button, we should have a
## character text box say something, or the game narrator describes the event and your options"): who is speaking
## (their character, name and house or band) or, when nobody is there, the event's symbol and no name (the
## narrator); a few sentences that type out; then the choices as full-width keys at thumb height, each with its known
## cost or risk at the right, or, dimmed, why it can't be taken. A choice shows a short reply or outcome line, then
## the box closes (after a moment, or a tap) and its outcome runs. The game holds meanwhile (Main.S.POPUP). Words
## come from EncounterLines.
##
## **A hologram screen projected from the radar** (the user, 2026-12-23: "The even[t] popups need to be hologram
## screens projected from the radar bubble"): see-through tinted glass with bright edges and a soft glow outside them,
## scanlines and a slight flicker (shaders/holo_screen.gdshader, one program for the screen and the beam), in the
## radar's teal, or in the speaker's light (`light_of`: pirates hot orange, a house its colour brightened, so pirates
## and Karst's maroon are told apart). One straight cone of light rises from the radar's glass
## (Console.housing("Screen")) to the screen's whole foot, over the side panels where it crosses them, see-through
## (the user: "Why is the hologram trying to avoid the panel?"). While it projects the radar's picture goes off and
## its glass glows as the lens (the console's `project(amount, colour)`; the baked glow sprite only without it).
## The box's foot sits at the same height every time (above the desk and the gauges' pod), so choices don't move.
## World labels (Markers) fade out while it is open. The ship may be covered (the coordinator, relaying the user's
## drawing): `top_share` is 1, so the chase camera doesn't lift for it.
##
## **The order** (the user, 2026-12-23: "The animated models should go here when they talk to you, the text needs to
## type writer in with an animation using our rune alphabet, and then the options need to animate in after all the
## text finishes"):
## 1. Opening: the radar pulses, the beam rises, the screen unfolds upward from its foot and the speaker rises with it
##    (OPEN_TIME). A press finishes the unfold.
## 2. The speaker stands on the box's top edge, in the middle (`stage`, STAGE units, smaller when the screen is short).
##    **Nothing resizes** (the user, 2026-12-23: "The hologram should not resize"): the box is sized once at opening for
##    the largest it will be (the longest of its line and every reply, all its choices; STD_LINES and STD_ROWS at least,
##    so most boxes are one standard size), and only grows for a next step of the same conversation; a reply types where
##    the line was and the choices' room stays as empty glass. The speaker's size and place come from the standard box
##    on that screen, so they are the same in every box (a taller box: it climbs as far as the screen's top lets it,
##    then the box covers its foot). Its view reaches HANG over the rim (arms and hands only) and up to the screen's top.
##    tools/box_steady_check.gd logs every rect each frame through five encounters.
##    Name and house are in the box's top row. The text, name and house type in as Guild runes that turn into English
##    a moment later (RuneText; TYPE_RATE, RUNE_BAND); laid out once, so nothing reflows. A tap finishes them.
## 3. Only then the choices unfold in one after another from the top (OPT_GAP apart, OPT_TIME each), each taking taps
##    only once it is in, so the tap that finished the text never presses one. Their room is kept from the start, so
##    the box never changes height; after a choice they fade and the reply types in the same way.
## 4. Closing folds it back down into the radar (CLOSE_TIME), then the outcome runs.
##
## **The speaker** (the models are a1d3509ba77e81030's `BustView`, scripts/ui/bust_view.gd, used when it is there):
## `show_speaker(kind, light)` on opening (kind "pirate" or the house voice), `talking(on)` while text types,
## `react()` on a choice, `open_k(k)` with the unfold, `clear()` when folded. Until a model is there (or for a kind
## it has none of) the drawn bust stands in. Signals for others: speaker(spec), typing(on), chosen(option), folded.
## The kit version is retired in scripts/ui/retired/talk_box_kit_v1.gd.txt. Layout, look and numbers Claude's.

signal speaker(spec: Dictionary)
signal typing(on: bool)
signal chosen(option: Dictionary)
signal folded

const TYPE_RATE := 64.0 # letters a second (two lines in about 1.3 s, rests included)
const RUNE_BAND := 11.0 # letters drawn as runes ahead of the readable text (each up ~0.17 s)
const REPLY_TIME := 1.8 # seconds a reply stays (once typed) before the box closes by itself
const OPEN_TIME := 0.35
const CLOSE_TIME := 0.3
const OPT_GAP := 0.08 # between one choice unfolding and the next
const OPT_TIME := 0.22 # one choice unfolding
const TEAL := Color(0.36, 0.95, 0.9)
const PIRATE := Color(1.0, 0.55, 0.16) # pirates' light: hot orange, as their engines (Karst's is maroon-red)
const SHADER := preload("res://shaders/holo_screen.gdshader")
const GLOW := preload("res://assets/fx/glow.png")
const BUST_VIEW := "res://scripts/ui/bust_view.gd"
const GAP := 14.0 # units between the screen's foot and the desk
const PAD := 16.0 # inside the glass
const STAGE := Vector2(720, 620) # the speaker's room above the box (units), at most; as wide as the screen (the
## coordinator, 2026-12-23: the speaker 1.5-1.7x bigger, out to the sides and up to the projector, a1d3509's change)
const STD_LINES := 2 # the standard box: lines of text and keys (upright; one row of keys sideways). Every box is at
const STD_ROWS := 2 # least this, larger only when its words need it; the speaker stands on its top edge (constant per screen)
const HANG := 22.0 # units the speaker's view reaches down over the box's top edge: arms and hands only (BustView fades
## the torso at the edge), drawn over the frame like a hologram leaning out of it; under the name row's top margin
const STAGE_MIN := 0.355 # (220 units, as before the stage grew) below this share the box gives way by up to half its gap to the desk
const TOP_KEEP_PX := 40.0 # kept clear at the top of the screen (the notices' projector)
const HALO := 12.0 # px of soft glow round the glass
const KEY_PAD := 10.0 # px round a choice key's cartouche (its halo, the buds past its tips)
## The frame's design (holo_screen.gdshader's shape: 0 the old cut corners, 1 restrained, 2 richer); per shape the
## arch's height and the corners' scoop in units (the user, 2026-12-23: "more curved and Indian looking design")
static var frame_shape := 2
const ARCH_U := [0.0, 54.0, 70.0]
const NOTCH_U := [0.0, 18.0, 22.0]
const BEAM_TINT := 0.45 # the beam's dark under its light, for bright worlds
const BEAM_BRIGHT := 1.0 # the beam's light (kept so the shield band and fuel globe read through it)

var main: Main
var stage: Control # where the speaker stands: its foot on the box's top edge
var _stage_clip: Control # cut off at the box's drawn top edge, so the speaker rises out of it
var _stage_at := Vector2.ZERO # the stage's place when open (units)
var _beside := false
var _projected := -1.0 # the last amount handed to the console's projector hook
var _body: Control
var _frame: Control # the screen: glass and contents, unfolded about its foot
var _glass: ColorRect
var _panel: PanelContainer
var _beam: _Beam
var _glow: TextureRect
var _portrait: Control
var _bust_view: Control # the speaker's model (BustView) when there is one
var _icon: Icon
var _name: RuneText
var _who: RuneText
var _head: HBoxContainer
var _head2: HBoxContainer # the group's own line under the name, when the two don't fit side by side
var _head2_pad: Control
var _text: RuneText
var _choices: GridContainer # one column upright; held sideways side by side (the box is wide and low there)
var _spec := {}
var _shown := 0.0
var _reply_t := -1.0
var _opt_t := -1.0 # time since the choices began coming in (-1 not yet)
var _opt_out := -1.0 # time since they began fading after a choice
var _then: Callable
var _color := Color.WHITE
var _holo := TEAL
var _bust := ""
var _k := 0.0 # 0 folded into the radar .. 1 open
var _dir := 0 # 1 opening, -1 closing, 0 still
var _zk := 1.0
var _typing := false
var _rest := 0.0 # the typing rests after a comma or full stop (Voice.pause_after), the voice with it
var _rested := -1 # the last letter rested after
var _voiced := false # a voice is speaking the line
var _talk_t := 0.0
var _mat_glass: ShaderMaterial
var _mat_beam: ShaderMaterial
var _open_text := "" # the box's first line (the reply replaces _text.text)
var _keep_lines := 0 # the text's room, in lines: only grows while the box is open
var _keep_block := 0.0 # the choices' room (units): the same
var _line_h := 0.0
var _extra_h := 0.0 # this box over the standard one (units)
var _box_top := 0.0 # the box's top edge (units), when open
var _keep_size := Vector2.ZERO


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_beam = _Beam.new()
	_beam.box = self
	_beam.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat_beam = ShaderMaterial.new()
	_mat_beam.shader = SHADER
	_mat_beam.set_shader_parameter("mode", 1.0)
	_mat_beam.set_shader_parameter("tint", BEAM_TINT)
	_mat_beam.set_shader_parameter("ray_lo", 0.5) # (no dark gaps between the rays)
	_mat_beam.set_shader_parameter("side", 0.84) # (filled near to its edges, soft only at the very sides)
	_mat_beam.set_shader_parameter("bright", BEAM_BRIGHT)
	_beam.material = _mat_beam
	add_child(_beam)
	_beam.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_beam.visible = false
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
	_stage_clip = Control.new()
	_stage_clip.name = "StageClip"
	_stage_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage_clip.clip_contents = true
	_body.add_child(_stage_clip)
	stage = Control.new()
	stage.name = "Stage"
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage_clip.add_child(stage)
	_portrait = Control.new()
	_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_portrait.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_portrait.draw.connect(_draw_bust)
	stage.add_child(_portrait)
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
		clear.set("content_margin_" + side, PAD)
	clear.content_margin_top = PAD - 4.0
	if frame_shape > 0: # (the text kept clear of the scooped corners)
		clear.content_margin_left = PAD + NOTCH_U[frame_shape] * 0.6 + 12.0 # (+12: the coordinator, room inside the ornate frame)
		clear.content_margin_right = PAD + NOTCH_U[frame_shape] * 0.6 + 12.0
		clear.content_margin_top = PAD + NOTCH_U[frame_shape] * 0.15 + 12.0
		clear.content_margin_bottom = PAD + NOTCH_U[frame_shape] * 0.3 + 8.0
	_panel.add_theme_stylebox_override("panel", clear)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.gui_input.connect(_on_tap)
	_frame.add_child(_panel)
	_body.move_child(_stage_clip, -1) # (over the frame's arch: the speaker leans out of it; its clip keeps it off the text)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	_panel.add_child(col)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	col.add_child(head)
	_icon = Icon.make("crate", 64)
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon.custom_minimum_size = Vector2(64, 64)
	head.add_child(_icon)
	_name = RuneText.new()
	_name.wrap = false
	_name.face = Fonts.display() # (name and house in the display face; the lines in the text face)
	_name.font_size = Fonts.dsize(40)
	_name.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(_name)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(spacer)
	_who = RuneText.new()
	_who.wrap = false
	_who.face = Fonts.display()
	_who.font_size = Fonts.dsize(34)
	_who.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(_who)
	_head = head
	_head2 = HBoxContainer.new()
	_head2.add_theme_constant_override("separation", 14)
	_head2.visible = false
	col.add_child(_head2)
	_head2_pad = Control.new()
	_head2_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_head2.add_child(_head2_pad)
	_text = RuneText.new()
	_text.font_size = 38
	_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(_text)
	_choices = GridContainer.new()
	_choices.add_theme_constant_override("v_separation", 8)
	_choices.add_theme_constant_override("h_separation", 12)
	col.add_child(_choices)
	for r: RuneText in [_name, _who, _text]:
		r.band = RUNE_BAND
	resized.connect(_fit)
	hide()


## Opens the box. spec: name (empty for the narrator), who (house or band), color, bust ("pirate", "trader" or "" for
## the narrator), voice (the speaker's house, for its model; else the first word of who), icon (the narrator's
## symbol), text, choices: [{text, note?, note_color?, enabled?, reason?, reply?, do: Callable}].
func open(spec: Dictionary) -> void:
	_spec = spec
	_color = spec.get("color", Icon.AMBER)
	_bust = String(spec.get("bust", ""))
	_holo = light_of(_bust, _color)
	if main != null and main.hud != null and main.hud.popup != null:
		theme = Skins.theme(main.hud.popup.skin) # (for the font)
	_mat_glass.set_shader_parameter("col", _holo)
	_mat_beam.set_shader_parameter("col", _holo)
	_icon.visible = _bust == ""
	if _bust == "":
		_icon.set_kind(String(spec.get("icon", "crate")), _color)
	var lit := _holo.lerp(Color.WHITE, 0.55)
	_name.text = String(spec.get("name", ""))
	_name.color = lit
	_name.visible = _name.text != ""
	_who.text = String(spec.get("who", ""))
	_who.color = Color(_holo.lerp(Color.WHITE, 0.4), 0.85)
	_who.visible = _who.text != ""
	_text.color = _holo.lerp(Color.WHITE, 0.85)
	for r: RuneText in [_name, _who, _text]:
		r.rune_color = _holo.lerp(Color.WHITE, 0.25)
	_open_text = String(spec.get("text", ""))
	if not (visible and _dir >= 0 and _k > 0.0): # (a new box: its room from scratch; a next step of the same keeps what it had)
		_keep_lines = 0
		_keep_block = 0.0
	_say(String(spec.get("text", "")), String(spec.get("mood", "")))
	_reply_t = -1.0
	_opt_out = -1.0
	for c in _choices.get_children():
		_choices.remove_child(c)
		c.queue_free()
	var opts: Array = spec.get("choices", [])
	for i in opts.size():
		var cb := _choice_button(opts[i])
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_choices.add_child(cb)
	_opt_t = -1.0
	_pose_options()
	var was_open := visible and _dir >= 0 and _k > 0.0
	show()
	_speaker_model()
	_fit()
	if not was_open:
		_k = 0.0
	_dir = 1
	_pose()
	speaker.emit(spec)


## The speaker's model in the stage, when the models' script is there and has one for this kind.
func _speaker_model() -> void:
	if _bust_view == null and ResourceLoader.exists(BUST_VIEW):
		var s: Script = load(BUST_VIEW)
		if s != null:
			_bust_view = s.new()
			_bust_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
			stage.add_child(_bust_view)
			_bust_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			_bust_view.offset_bottom = HANG # (over the rim; _layout sets it again)
	var has := false
	if _bust_view != null:
		if _bust == "":
			_bust_view.call("clear")
		else:
			var kind := "pirate" if _bust == "pirate" else String(spec_voice())
			var who := String(_spec.get("who", ""))
			if _bust != "pirate" and who.ends_with(" patrol"): # (patrol officers have their own models: "Karst patrol")
				kind = who
			_bust_view.call("show_speaker", kind, _holo)
			has = bool(_bust_view.call("has_model"))
		_bust_view.visible = has
	_portrait.visible = not has
	_portrait.queue_redraw()


## The speaker's house: spec.voice, else the first word of who ("Karst patrol").
func spec_voice() -> String:
	if _spec.has("voice"):
		return String(_spec.voice)
	var w := String(_spec.get("who", "")).split(" ", false)
	return w[0] if w.size() > 0 else ""


const KARST := Color(0.66, 0.17, 0.21) # a rich dark red (the user, 2026-12-23: Karst "more maroon")


## The light a speaker is drawn in: pirates hot orange, a house its colour brightened to a hologram's, the narrator
## the radar's teal.
static func light_of(bust: String, c: Color) -> Color:
	if bust != "" and c.is_equal_approx(Data.FACTIONS[2].col): # (Karst: brightened, its red goes pink)
		return KARST
	if bust == "":
		return TEAL
	if bust == "pirate":
		return PIRATE
	var m := maxf(c.r, maxf(c.g, c.b))
	var lit := c / maxf(m, 0.01) * 0.95
	lit.a = 1.0
	return lit.lerp(Color.WHITE, 0.12)


func is_open() -> bool:
	return visible


## The share of the screen's height above which Main keeps the ship: the whole screen, as the box may cover it.
func top_share() -> float:
	return 1.0


## For the bot and tests: take choice i (or the last that can be taken); instant skips the reply line and the fold.
func choose(i: int, instant := false) -> void:
	if _dir < 0: # (folding away: done at once)
		_finish_close()
		return
	if not visible or _reply_t >= 0.0 or _opt_out >= 0.0:
		if instant and (_reply_t >= 0.0 or _opt_out >= 0.0):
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
	b.custom_minimum_size = Vector2(0, 96) # (the smallest tap: 96 units, every choice the same)
	var on := bool(o.get("enabled", true))
	b.disabled = not on
	b.set_meta("on", on)
	var inset := 24.0
	if frame_shape > 0: # (a cartouche drawn by the screen's shader behind it, its pointed ends kept clear of the text)
		for st in ["normal", "hover", "pressed", "disabled", "focus", "hover_pressed"]:
			b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
		var plate := ColorRect.new()
		plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var m := ShaderMaterial.new()
		m.shader = SHADER
		m.set_shader_parameter("mode", 2.0)
		m.set_shader_parameter("shape", float(frame_shape))
		m.set_shader_parameter("col", _holo)
		m.set_shader_parameter("pad", KEY_PAD)
		plate.material = m
		b.add_child(plate)
		var fit := func() -> void: # (KEY_PAD px round it: the halo and the buds past the tips stay whole)
			plate.position = Vector2(-KEY_PAD, -KEY_PAD) / _zk
			plate.size = b.size + Vector2(KEY_PAD, KEY_PAD) * 2.0 / _zk
			m.set_shader_parameter("px", plate.size * _zk)
		b.resized.connect(fit)
		var look := func(down: bool) -> void:
			var off := b.disabled
			m.set_shader_parameter("plate", 0.06 if off else (0.32 if down else 0.12))
			m.set_shader_parameter("glass", 0.55 if off else (0.8 if down else 0.72))
			m.set_shader_parameter("bright", 0.4 if off else (1.15 if down else 0.9))
		b.button_down.connect(look.bind(true))
		b.button_up.connect(look.bind(false))
		look.call(false)
		inset = 40.0
	else:
		for st in ["normal", "hover", "pressed", "disabled", "focus", "hover_pressed"]:
			b.add_theme_stylebox_override(st, _key_style(st))
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = inset
	row.offset_right = -inset
	b.add_child(row)
	var t := Label.new()
	t.text = String(o.get("text", ""))
	Fonts.use_display(t, 38)
	t.add_theme_color_override("font_color", _holo.lerp(Color.WHITE, 0.85))
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.custom_minimum_size.x = 1.0 # (its words never widen the box: _fit_words sizes and wraps them)
	row.add_child(t)
	b.set_meta("t", t)
	b.set_meta("inset", inset)
	var note := Label.new()
	note.text = String(o.get("note", "")) if on else String(o.get("reason", ""))
	note.add_theme_font_size_override("font_size", 34)
	note.add_theme_color_override("font_color", o.get("note_color", Icon.AMBER) if on else Color(1, 1, 1, 0.8))
	note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(note)
	b.set_meta("note", note)
	b.pressed.connect(_take.bind(o))
	return b


## A choice key in the screen's light: dark tinted glass (the text on it reads over anything), a bright rim; brighter
## pressed, faint when it can't be taken.
func _key_style(state: String) -> StyleBox:
	var s := StyleBoxFlat.new()
	var lit := 0.12
	var rim := 0.85
	var a := 0.72
	match state:
		"hover", "pressed", "hover_pressed":
			lit = 0.32
			rim = 1.0
			a = 0.8
		"disabled":
			lit = 0.06
			rim = 0.35
			a = 0.55
		"focus":
			return StyleBoxEmpty.new()
	s.bg_color = Color(_holo * lit, a)
	s.border_color = Color(_holo.lerp(Color.WHITE, 0.3), rim)
	s.set_border_width_all(2)
	s.set_corner_radius_all(6)
	s.shadow_color = Color(_holo, 0.25 * rim)
	s.shadow_size = 4
	return s


func _take(o: Dictionary, instant := false) -> void:
	_then = o["do"]
	chosen.emit(o)
	if _bust_view != null and _bust_view.visible:
		_bust_view.call("react")
	_opt_out = 0.0 # (the choices fade where they are: the box keeps its height)
	_pose_options()
	var reply := String(o.get("reply", ""))
	if reply == "":
		_close(instant)
		return
	_say(reply, String(o.get("mood", _spec.get("mood", ""))), String(o.get("by", "")))
	_reply_t = REPLY_TIME


## Folds the screen back into the radar, then runs the outcome (at once when instant: the bot and tests).
func _close(instant := false) -> void:
	_reply_t = -1.0
	if instant:
		_finish_close()
		return
	_dir = -1


func _finish_close() -> void:
	_voice_stop()
	hide()
	_dir = 0
	_k = 0.0
	_reply_t = -1.0
	_opt_out = -1.0
	_set_typing(false)
	_pose()
	_beam.visible = false
	if _bust_view != null:
		_bust_view.call("clear")
	folded.emit()
	var f := _then
	_then = Callable()
	if f.is_valid():
		f.call()


## mood: "hostile", "friendly", "pleading" or "" (Voice.MOODS): spec.mood for the box, a choice's own for its reply.
## by: "narrator" for a reply the narrator tells (a choice's `by`): silent, whoever the box is with.
func _say(s: String, mood := "", by := "") -> void:
	_text.text = s
	_shown = 0.0
	_rest = 0.0
	_rested = -1
	_text.shown = 0.0
	# the speaker mumbles the line as it types (Voice, a39bb's: begin, shown as letters appear, stop)
	_voice_stop()
	var v := "pirate" if _bust == "pirate" else (spec_voice() if _bust != "" else "")
	var who := String(_spec.get("who", ""))
	if _bust not in ["", "pirate"] and who.ends_with(" patrol"): # (an officer has their own voice, as their own model)
		v = who
	if by == "narrator":
		v = ""
	if Voice.me != null and Voice.has(v):
		Voice.me.begin(v, s, String(_spec.get("name", "")), mood)
		_voiced = true
	if _opt_out < 0.0: # (a reply leaves the name and house as they are)
		_name.shown = 0.0
		_who.shown = 0.0


func _set_typing(on: bool) -> void:
	if on != _typing:
		_typing = on
		typing.emit(on)
		if _bust_view != null and _bust_view.visible:
			_bust_view.call("talking", on)


## True while any of the name, house or text is still coming in.
func _typing_now() -> bool:
	return not (_text.done() and _name.done() and _who.done())


## Everything typed at once (a tap, or tools).
func finish_text() -> void:
	for r: RuneText in [_name, _who, _text]:
		r.shown = -1.0
	_voice_stop()


func _voice_stop() -> void:
	if _voiced and Voice.me != null:
		Voice.me.stop()
	_voiced = false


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
			_finish_close()
			return
	_pose()
	if absf(_panel.get_combined_minimum_size().y - _frame.size.y) > 0.5: # (wrapped text settles after layout)
		_fit()
	if _k < 1.0:
		return
	if _typing_now():
		_set_typing(true)
		if _rest > 0.0:
			_rest -= delta
		else:
			_shown += delta * TYPE_RATE
			var at := int(_shown) - 1
			if at > _rested and at < _text.text.length():
				_rested = at
				_rest = Voice.pause_after(_text.text[at])
		for r: RuneText in [_name, _who, _text]:
			if r.shown >= 0.0:
				r.shown = _shown
				if r.done():
					r.shown = -1.0
		if _voiced and Voice.me != null:
			Voice.me.shown(mini(int(_shown), _text.text.length()))
	else:
		_set_typing(false)
		if _voiced: # (the line has all arrived: let the voice finish its last syllable, then stop)
			_voiced = false
		if _opt_out < 0.0:
			_opt_t = maxf(_opt_t, 0.0) + delta
		else:
			_opt_out += delta
			if _reply_t >= 0.0:
				_reply_t -= delta
				if _reply_t < 0.0:
					_close()
	if _opt_out >= 0.0 and _typing:
		_opt_out += delta
	_pose_options()
	if _typing and _portrait.visible:
		_talk_t += delta
		_portrait.queue_redraw()


## The choices unfold in one by one from the top once the text is done, each taking taps only once it is in; after a
## choice they fade where they are.
func _pose_options() -> void:
	var kids := _choices.get_children()
	for i in kids.size():
		var b := kids[i] as Button
		var e := 0.0
		if _opt_t >= 0.0:
			e = clampf((_opt_t - OPT_GAP * i) / OPT_TIME, 0.0, 1.0)
		if _opt_out >= 0.0:
			e = minf(e, 1.0 - clampf(_opt_out / 0.15, 0.0, 1.0))
		var s := e * e * (3.0 - 2.0 * e)
		b.pivot_offset = b.size * 0.5
		b.scale = Vector2(lerpf(0.86, 1.0, s), maxf(0.02, s))
		var flash := (1.0 - s) * 1.2 if _opt_out < 0.0 else 0.0 # (bright while it unfolds, like the screen)
		var dim := 1.0 if bool(b.get_meta("on", true)) else 0.5
		b.modulate = Color(1.0 + flash, 1.0 + flash, 1.0 + flash, smoothstep(0.0, 0.4, s) * dim)
		b.mouse_filter = Control.MOUSE_FILTER_STOP if e >= 1.0 and _opt_out < 0.0 else Control.MOUSE_FILTER_IGNORE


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


## A tap on the box: finish the text, or close a reply that is done. (Choices still coming in take no taps, so this
## tap never presses one.)
func _on_tap(e: InputEvent) -> void:
	var down: bool = (e is InputEventScreenTouch and e.pressed) or (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT)
	if not down:
		return
	if _typing_now():
		finish_text()
	elif _reply_t >= 0.0:
		_close()


## The console's projector hook (af50922's `project(amount 0..1, colour)`): the radar's picture goes off and its glass
## glows as the lens while a box is projected (the user: "The radar screen should go away while its projecting too").
func _console() -> Node:
	if main != null and main.hud != null and main.hud.console != null:
		return main.hud.console
	return null


func _has_projector() -> bool:
	var con := _console()
	return con != null and con.has_method("project")


# (off always goes through: with the last light at 0.0003, off was taken for no change, and the radar stayed black
# till the next box)
func _project(amount: float) -> void:
	if amount == _projected or (amount > 0.0 and absf(amount - _projected) < 0.001):
		return
	_projected = amount
	var con := _console()
	if con != null and con.has_method("project"):
		con.call("project", amount, _holo)


# (however the box goes, the radar gets its picture back: hidden by the run's end, freed with the HUD)
func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree():
		_project(0.0)
	elif what == NOTIFICATION_EXIT_TREE:
		_project(0.0)


## The radar's glass on the screen, or an empty rect when the desk isn't shown.
func radar() -> Rect2:
	if main != null and main.hud != null and main.hud.console != null and main.hud.console.is_visible_in_tree():
		return main.hud.console.housing("Screen")
	return Rect2()


## The box's width comes from the screen only, never from its words (the coordinator, 2026-12-23, holding the
## release: "Herald of the Throne" with "Corith patrol" pushed the box and its choices off a 390-wide phone): worked out
## here from the width `w` (units) before the containers lay out. The head row: name and group first a little smaller
## (never under MIN_PX on screen), then the group on its own line under the name, and only past that the name wraps.
## Each choice: its words smaller, then its note, then the words wrap onto a taller key. The line: a word wider than
## the box takes the size down. Nothing is clipped. Sizes are set before the runes type, so they decode in place.
const MIN_PX := 15.0 # the least a name, group or choice is drawn, in screen pixels (CSS pixels on the web)
const SHRINK := 0.85 # name and group side by side go down to this share of their size, then take a line each


## Screen pixels to a unit of the box (`k` its zoom, times the window's stretch).
func px_per_unit(k: float) -> float:
	return k * get_viewport().get_final_transform().x.x if get_viewport() != null else k


func _fit_words(w: float, k: float) -> void:
	var st := _panel.get_theme_stylebox("panel")
	var inner := w - st.get_margin(SIDE_LEFT) - st.get_margin(SIDE_RIGHT)
	var least := ceili(MIN_PX / maxf(px_per_unit(k), 0.01))
	# the head
	var lead := (64.0 + 14.0) if _icon.visible else 0.0
	var room := inner - lead
	var n0 := Fonts.dsize(40)
	var h0 := Fonts.dsize(34)
	var ns := n0
	var hs := h0
	var both := _name.visible and _who.visible
	var two := false
	if both:
		var GAP_H := 14.0 * 2.0 + 16.0 # (the row's two gaps round the spacer, and a little air)
		var n_lo := maxi(least, roundi(n0 * SHRINK)) # (side by side only a little smaller; past that a line each)
		var h_lo := maxi(least, roundi(h0 * SHRINK))
		while _name.line_width(ns) + _who.line_width(hs) + GAP_H > room and (ns > n_lo or hs > h_lo):
			ns = maxi(n_lo, ns - 2)
			hs = maxi(h_lo, hs - 2)
		two = _name.line_width(ns) + _who.line_width(hs) + GAP_H > room
		if two: # (a line each: as large as each line lets it be)
			ns = n0
			hs = h0
	if _name.visible:
		while ns > least and _name.line_width(ns) > room:
			ns -= 2
		ns = maxi(ns, mini(least, n0))
	if _who.visible and two:
		while hs > least and _who.line_width(hs) > room:
			hs -= 2
		hs = maxi(hs, mini(least, h0))
	var wrap_name := _name.visible and _name.line_width(ns) > room # (one word too long for the box: it wraps)
	_name.wrap = wrap_name
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL if wrap_name else Control.SIZE_FILL
	var wrap_who := _who.visible and _who.line_width(hs) > room
	_who.wrap = wrap_who
	_who.size_flags_horizontal = Control.SIZE_EXPAND_FILL if wrap_who else Control.SIZE_FILL
	_name.font_size = ns # (after wrap: this lays the letters out again)
	_who.font_size = hs
	var at := _head2 if two else _head
	if _who.get_parent() != at:
		_who.get_parent().remove_child(_who)
		at.add_child(_who)
	_head2.visible = two
	_head2_pad.custom_minimum_size = Vector2(lead - 14.0 if lead > 0.0 else 0.0, 0)
	_head2_pad.visible = lead > 0.0
	# the line: its longest word within the box, over every line this box may show (the first and each reply), so the size
	# never changes on a reply; and room kept for the longest of them, STD_LINES at least (the user, 2026-12-23: "The
	# hologram should not resize")
	var says: Array = [_open_text]
	for o in _spec.get("choices", []):
		if String(o.get("reply", "")) != "":
			says.append(String(o.get("reply", "")))
	var tfont := _text._font()
	var ts := 38
	for s: String in says:
		while ts > least and _word_w(tfont, s, ts) > inner:
			ts -= 2
	_text.font_size = ts
	var n_lines := STD_LINES
	for s: String in says:
		n_lines = maxi(n_lines, _rune_lines(tfont, ts, s, inner))
	_keep_lines = maxi(n_lines, _keep_lines)
	_line_h = tfont.get_height(ts)
	_text.custom_minimum_size.y = _keep_lines * _line_h
	# the choices
	var cols := maxi(1, _choices.columns)
	var cw := (inner - 12.0 * (cols - 1)) / cols
	for b in _choices.get_children():
		if not b.has_meta("t"):
			continue
		var t: Label = b.get_meta("t")
		var note: Label = b.get_meta("note")
		var tf := t.get_theme_font("font")
		var nf := note.get_theme_font("font")
		var avail := cw - 2.0 * float(b.get_meta("inset"))
		var t0 := Fonts.dsize(38)
		var tsz := t0
		var nsz := 34
		while tsz > least and tf.get_string_size(t.text, HORIZONTAL_ALIGNMENT_LEFT, -1, tsz).x + _note_w(nf, note.text, nsz) > avail:
			tsz -= 2
		while nsz > least and tf.get_string_size(t.text, HORIZONTAL_ALIGNMENT_LEFT, -1, tsz).x + _note_w(nf, note.text, nsz) > avail:
			nsz -= 2
		while nsz > least and _note_w(nf, note.text, nsz) > avail * 0.5: # (a long note leaves the words half the key at least)
			nsz -= 2
		tsz = maxi(tsz, mini(least, t0))
		t.add_theme_font_size_override("font_size", tsz)
		note.add_theme_font_size_override("font_size", nsz)
		# a word and the note still too wide side by side (three keys abreast, held sideways): the note wraps as well,
		# in what the longest word leaves it
		var nwid := _note_w(nf, note.text, nsz)
		var word := _word_w(tf, t.text, tsz)
		var note_wrap := note.text != "" and word + nwid > avail
		if note_wrap:
			nwid = maxf(_word_w(nf, note.text, nsz) + 8.0, avail - word)
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if note_wrap else TextServer.AUTOWRAP_OFF
		note.custom_minimum_size.x = nwid - 8.0 if note_wrap else 0.0
		var lines := _lines(tf, tsz, t.text, avail - nwid)
		var note_lines := _lines(nf, nsz, note.text, nwid - 8.0) if note_wrap else 1
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if lines > 1 else TextServer.AUTOWRAP_OFF
		b.custom_minimum_size.y = maxf(96.0, maxf(lines * tf.get_height(tsz), note_lines * nf.get_height(nsz)) + 24.0)
	# the choices' room: kept for the rest of the box's life (a reply leaves it empty glass), STD_ROWS keys at least
	var kids := _choices.get_children()
	var block := 0.0
	var r := 0
	while r * cols < kids.size():
		var rh := 0.0
		for c in range(r * cols, mini(kids.size(), (r + 1) * cols)):
			rh = maxf(rh, (kids[c] as Control).custom_minimum_size.y)
		block += rh + (8.0 if r > 0 else 0.0)
		r += 1
	var std_rows := 1 if cols > 1 else STD_ROWS
	var std_block := std_rows * 96.0 + (std_rows - 1) * 8.0
	_keep_block = maxf(_keep_block, maxf(block, std_block))
	_choices.custom_minimum_size.y = _keep_block
	# how much taller than the standard box this one is (the speaker stands on the standard box's top, every time)
	_extra_h = maxf(0.0, _keep_lines - STD_LINES) * _line_h + _keep_block - std_block
	if two:
		_extra_h += _who.get_combined_minimum_size().y + 6.0


## How many lines RuneText lays `s` in (its own rule: a word goes down when it passes the width, spaces counted).
static func _rune_lines(f: Font, sz: int, s: String, width: float) -> int:
	var n := 1
	var x := 0.0
	var space := f.get_char_size(32, sz).x
	var words := s.split(" ", true)
	for wi in words.size():
		var ww := 0.0
		for c in words[wi].length():
			ww += f.get_char_size(words[wi].unicode_at(c), sz).x
		if x > 0.0 and x + ww > width:
			n += 1
			x = 0.0
		x += ww + (space if wi < words.size() - 1 else 0.0)
	return n


## A choice note's width at size `sz` and its gap to the words (0 when there is none).
static func _note_w(f: Font, s: String, sz: int) -> float:
	return 0.0 if s == "" else f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x + 8.0


## The widest word of `s` at size `sz`.
static func _word_w(f: Font, s: String, sz: int) -> float:
	var widest := 0.0
	for word in s.split(" ", false):
		widest = maxf(widest, f.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x)
	return widest


## How many lines `s` takes at size `sz` in `width`, wrapped at spaces.
static func _lines(f: Font, sz: int, s: String, width: float) -> int:
	var n := 1
	var x := 0.0
	var space := f.get_string_size(" ", HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
	for word in s.split(" ", false):
		var ww := f.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
		if x > 0.0 and x + space + ww > width:
			n += 1
			x = ww
		else:
			x += (space if x > 0.0 else 0.0) + ww
	return n


## Sized like the other cards (a UI unit at least half a pixel), the box's foot sits just above the desk, always at the
## same height; the speaker stands on its top edge in the middle, smaller when the screen is short (held sideways with
## no room above, beside the box's right edge, standing level with its foot).
func _fit() -> void:
	var k := Skins.zoom(self)
	if size != _keep_size: # (turned: the room is worked out again)
		_keep_size = size
		_keep_lines = 0
		_keep_block = 0.0
	_zk = k
	_body.scale = Vector2(k, k)
	_body.size = size / k
	var wide := size.x > size.y
	# held sideways the box is wide and low, its choices side by side, so the speaker has room in the arch over it
	# (the coordinator, 2026-12-23: "the speaker behind the arch for every size of box, sideways too")
	var w := minf(size.x / k - 32.0, 820.0) if not wide else minf(size.x / k - 32.0, 1300.0)
	var x := (size.x / k - w) * 0.5
	var n_opt := _choices.get_child_count()
	_choices.columns = 1 if not wide else (n_opt if n_opt <= 3 else 2)
	_fit_words(w, k)
	var bottom := size.y
	if main != null and main.hud != null and main.hud.console != null and main.hud.console.is_visible_in_tree():
		var con: Console = main.hud.console
		bottom = con.strip().position.y
		# (clear of the gauges' pod where it stands up over the desk's top edge under the screen: the fuel bubble)
		var bc := con.point("Bubble")
		var rim := con.point("BubbleRim").distance_to(bc)
		if bc.x + rim * 2.0 > x * k and bc.x - rim * 2.0 < (x + w) * k:
			bottom = minf(bottom, bc.y - rim * 1.45)
		var band = con.get("band") # (the shield band over the radar, af50922's: the box's foot stays clear of it)
		if band is Control and (band as Control).visible and (band as Control).size.y > 0.0:
			bottom = minf(bottom, (band as Control).position.y - 4.0)
	_panel.custom_minimum_size = Vector2(w, 0)
	_panel.size = Vector2(w, 0)
	_panel.reset_size()
	var h := _panel.get_combined_minimum_size().y
	_panel.size = Vector2(w, h)
	_frame.size = Vector2(w, h)
	var ceiling := TOP_KEEP_PX / k
	if main != null and main.hud != null and main.hud.top_bar != null and main.hud.top_bar.is_visible_in_tree():
		ceiling = maxf(ceiling, main.hud.top_bar.get_global_rect().end.y / k + 6.0)
	var top := bottom / k - GAP - h
	# the speaker's room: as big as fits between the STANDARD box's top and the ceiling, at most STAGE, so its size
	# and place are one per screen whatever the box holds; a taller box covers its foot (the speaker is cut at the box's
	# real top edge)
	var std_top := top + _extra_h
	var sk := 0.0
	if _bust != "":
		sk = clampf((std_top - ceiling) / STAGE.y, 0.0, 1.0)
		if sk < STAGE_MIN: # (a short screen: the box gives way a little, but never onto the desk)
			sk = minf(STAGE_MIN, maxf(sk, (std_top + GAP * 0.5 - ceiling) / STAGE.y))
	# (held sideways with no room above and room at the side: beside the box; the wide box leaves none, so this is
	# only a fallback)
	var beside := wide and _bust != "" and sk < STAGE_MIN and x + w + STAGE.x * 0.5 < size.x / k
	if beside:
		sk = minf(1.0, h * 0.95 / STAGE.y)
	var ss := STAGE * sk
	ss.x = minf(STAGE.x, size.x / k) if not beside else ss.x # (as wide as the screen: arch and streamers may run out to the sides)
	if not beside:
		var down := maxf(0.0, ceiling + ss.y - std_top)
		top += down
		std_top += down
	_frame.position = Vector2(x, top)
	_box_top = top
	if not beside: # (a taller box: the speaker, its size kept, climbs with the box's top as far as the screen's top lets it;
		# past that the box covers its foot)
		std_top = minf(std_top, maxf(top, ss.y))
	_frame.pivot_offset = Vector2(w * 0.5, h)
	var hp := HALO / k
	var au: float = ARCH_U[frame_shape]
	_glass.position = Vector2(-hp, -hp - au) # (the arch's room over the box's top, the speaker standing in it)
	_glass.size = Vector2(w + hp * 2.0, h + hp * 2.0 + au)
	_mat_glass.set_shader_parameter("px", _glass.size * k)
	_mat_glass.set_shader_parameter("pad", HALO)
	_mat_glass.set_shader_parameter("shape", float(frame_shape))
	_mat_glass.set_shader_parameter("arch", au * k)
	_mat_glass.set_shader_parameter("arch_w", 0.3)
	_mat_glass.set_shader_parameter("notch", float(NOTCH_U[frame_shape]) * k)
	stage.size = ss
	_stage_at = Vector2((size.x / k - ss.x) * 0.5, std_top - ss.y) if not beside else Vector2(x + w + 4.0, top + h - ss.y)
	if _bust_view != null: # (its view runs HANG further down, over the rim, and up to the screen's top: a tall
		# headdress or frame may run on up behind the projector)
		var up := maxf(_stage_at.y, 0.0) if not beside else 0.0
		var hg := HANG + float(_bust_view.call("sink")) if not beside else 0.0 # (some speakers run further over the rim)
		_bust_view.offset_bottom = hg
		_bust_view.offset_top = -up
		var all := ss.y + hg + up
		_bust_view.set("hang", hg / all if all > 0.0 else 0.0)
		_bust_view.set("over", up / all if all > 0.0 else 0.0)
		_bust_view.set("lift", (std_top - top) / all if all > 0.0 and not beside else 0.0) # (the torso ends at the real edge)
	_beside = beside
	stage.pivot_offset = Vector2(ss.x * 0.5, ss.y)
	stage.visible = _bust != ""
	_portrait.queue_redraw()
	_pose()


## Places the beam, the glow, the screen and the speaker for how far it has opened (_k): the radar pulses and the beam
## rises over the first 40%, the screen unfolds upward from its foot to 80%, the speaker rising last, once the arch is
## whole (and folding the other way: the speaker sinks first, then the screen folds).
func _pose() -> void:
	var beam_k := smoothstep(0.0, 0.45, _k)
	var screen_k := smoothstep(0.25, 0.8, _k)
	var stage_k := smoothstep(0.72, 1.0, _k)
	_frame.scale = Vector2(lerpf(0.6, 1.0, screen_k), maxf(0.02, screen_k))
	_frame.modulate.a = smoothstep(0.0, 0.3, screen_k)
	# the speaker rises out of the box's drawn top edge as it unfolds (beside the box: out of the line of its foot),
	# cut off below that edge, and sinks back into it on the way down
	var ss := stage.size
	var edge := _frame.position.y + _frame.size.y * (1.0 - maxf(0.02, screen_k)) if not _beside else _stage_at.y + ss.y
	var hang := HANG + float(_bust_view.call("sink")) if not _beside and _bust_view != null and _bust_view.visible else 0.0
	_stage_clip.position = Vector2(_stage_at.x, minf(_stage_at.y, edge - ss.y) - 2.0 if hang == 0.0 else 0.0)
	_stage_clip.size = Vector2(ss.x, maxf(edge - _stage_clip.position.y, 0.0) + hang)
	stage.scale = Vector2.ONE
	stage.position = Vector2(0.0, _stage_clip.size.y - hang - ss.y * stage_k) if hang == 0.0 else Vector2(0.0, edge - (edge - _stage_at.y) * stage_k) # (rising out of the edge to its place on the standard box)
	var fl := 1.0 + (1.0 - stage_k) * 0.8 # (bright as it comes up)
	stage.modulate = Color(fl, fl, fl, smoothstep(0.0, 0.35, stage_k))
	if _bust_view != null and _bust_view.visible:
		_bust_view.call("open_k", 1.0) # (the box places and cuts the figure; see the note to BustView's owner)
	_mat_beam.set_shader_parameter("open", beam_k)
	if main != null and main.hud != null and main.hud.markers != null:
		main.hud.markers.modulate.a = (1.0 - smoothstep(0.0, 0.5, _k)) if visible else 1.0
	var r := radar()
	_beam.visible = visible and r.has_area() and beam_k > 0.0
	_project(beam_k if visible else 0.0)
	_glow.visible = _beam.visible
	if r.has_area():
		var c := r.get_center()
		var pulse := (1.0 - smoothstep(0.0, 0.5, _k)) * 0.6 # (a flash as it starts)
		var g := minf(r.size.x, r.size.y) * (1.05 + pulse * 0.4)
		var con := _console()
		if con != null and con.has_method("glass_centre"):
			# a small round lamp behind the lens at the beam's root, the rays fanning out of it (the coordinator: no
			# straight edge where it starts)
			var gr: float = con.call("glass_radius")
			c = con.call("glass_centre") + Vector2(0.0, gr * 0.4)
			g = gr * (1.1 + pulse * 0.4)
		_glow.size = Vector2(g, g)
		_glow.position = c - _glow.size * 0.5
		_glow.modulate = Color(_holo, (0.75 + pulse) * beam_k)
		_beam.queue_redraw()


## The beam (the screen's shader, mode 1): one straight cone of light from the radar's glass (as wide as the glass)
## to the screen's whole foot, drawn in front of the side panels and the shield band where it crosses them, see-through
## so the gauges read through it (the user, 2026-12-23: "Why is the hologram trying to avoid the panel?"); soft sides,
## rays, a faint dark under the light for bright worlds.
class _Beam extends Control:
	const SLICES := 20
	const FLARE := 1.35 # (sides curving out toward the box: 1 straight)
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
		var c := r.get_center()
		var half := r.size.x * 0.5 # (as wide as the radar's glass, from its near edge up)
		var base := Vector2(c.x, r.position.y + r.size.y * 0.12)
		var con := box._console()
		if con != null and con.has_method("glass_centre"): # (the glass as drawn, af50922's)
			c = con.call("glass_centre")
			var gr: float = con.call("glass_radius")
			# a narrow bright root inside the glass's lower middle, in front of the glass, its rim, the shield band and
			# the panels (the user, 2026-12-23, drawing it: "Seems like the projection beam gets cut off")
			half = gr * 0.55
			base = c + Vector2(0.0, gr * 0.4)
		if base.y - foot_y < 12.0: # (the screen stands beside the radar, not over it: no beam)
			return
		# (its top spans the box's whole foot, corner to corner, the sides flaring a little on the way up)
		TalkBox.draw_cone(self, base, half, Vector2(cx, foot_y), w * 0.53, SLICES, 12, FLARE) # (0.53: its soft sides land on the corners)


## One cone of projected light drawn on `ci` (inside its _draw), for holo_screen.gdshader's mode 1 (the caller sets
## that ShaderMaterial on `ci`: mode 1, col, open, and tint / ray_lo / side to taste): from the source `from_c` (half
## width `from_half`) to the far edge `to_c` (half width `to_half`), its ends square to the line between them, so it
## may point any way. UV.y runs 0 at the `to` end to 1 at the source, UV.x 0..1 across. Drawn as a grid of `slices`
## along by `cols` across in one triangle list: a trapezoid drawn as one polygon is two triangles, each stretching
## UV.x its own way, so the soft sides came out unlike (a8452's finding on the notice projector's beam), and slices
## alone still left the rays saw-toothed; small cells keep the error under a pixel. Shared by the event box's beam
## and the robbed trader's plea (fight.gd).
static func draw_cone(ci: CanvasItem, from_c: Vector2, from_half: float, to_c: Vector2, to_half: float, slices := 14,
		cols := 12, flare := 1.0) -> void:
	var along := from_c - to_c
	if along.length() < 0.5:
		return
	var across := Vector2(along.y, -along.x).normalized() # (UV.x 0 on the left, looking from the source)
	var n := maxi(slices, 1)
	var m := maxi(cols, 1)
	var pts := PackedVector2Array()
	var uvs := PackedVector2Array()
	var cs := PackedColorArray()
	for i in n + 1:
		var t := float(i) / n
		var p := to_c.lerp(from_c, t)
		var h := from_half + (to_half - from_half) * pow(1.0 - t, flare) # (flare > 1: the sides curve out toward `to`)
		for j in m + 1:
			var u := float(j) / m
			pts.append(p + across * h * (u * 2.0 - 1.0))
			uvs.append(Vector2(u, t))
			cs.append(Color.WHITE)
	var idx := PackedInt32Array()
	for i in n:
		for j in m:
			var a := i * (m + 1) + j
			var b := a + m + 1
			idx.append_array([a, a + 1, b + 1, a, b + 1, b])
	RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), idx, pts, cs, uvs, PackedInt32Array(),
		PackedFloat32Array(), _white().get_rid())


# (a polygon drawn without a texture gets no UVs in the shader: a 1 px white one carries them)
static var _w: ImageTexture
static func _white() -> ImageTexture:
	if _w == null:
		var im := Image.create(1, 1, false, Image.FORMAT_RGBA8)
		im.fill(Color.WHITE)
		_w = ImageTexture.create_from_image(im)
	return _w


## The stand-in for the speaker's model: head and shoulders in the screen's light rising out of the box's top edge,
## fading into light at the foot, a lit visor for pirates, a hood and two eyes for traders, scanlines; it bobs while
## talking.
func _draw_bust() -> void:
	if _bust == "":
		return
	var pr := Rect2(Vector2.ZERO, _portrait.size)
	var col := _holo
	var s := minf(pr.size.x / 260.0, pr.size.y / 300.0)
	var mid := pr.size.x * 0.5
	var bob := sin(_talk_t * 16.0) * 3.0 * s if _typing else 0.0
	var body := Color(col, 0.35)
	var edge := Color(col.lerp(Color.WHITE, 0.4), 0.9)
	var y0 := pr.size.y - 300.0 * s
	var p := func(xx: float, yy: float) -> Vector2: return Vector2(mid + xx * s, y0 + yy * s)
	var shoulders := PackedVector2Array([p.call(-130, 300), p.call(-122, 252), p.call(-60, 216), p.call(60, 216),
		p.call(122, 252), p.call(130, 300)])
	_portrait.draw_colored_polygon(shoulders, body)
	_portrait.draw_polyline(shoulders, edge, 2.5, true)
	_portrait.draw_rect(Rect2(p.call(-20, 180), Vector2(40, 40) * s), body)
	var head: Vector2 = p.call(0, 130) + Vector2(0, bob)
	_portrait.draw_circle(head, 62.0 * s, body)
	_portrait.draw_arc(head, 62.0 * s, 0.0, TAU, 40, edge, 2.5, true)
	if _bust == "pirate":
		_portrait.draw_rect(Rect2(head + Vector2(-54, -20) * s, Vector2(108, 22) * s), Color(col.lerp(Color.WHITE, 0.5), 1.0))
	else:
		_portrait.draw_arc(head, 74.0 * s, PI * 1.05, PI * 1.95, 28, Color(col, 0.8), 20.0 * s)
		_portrait.draw_circle(head + Vector2(-20, -4) * s, 6.0 * s, Color(col.lerp(Color.WHITE, 0.6), 1.0))
		_portrait.draw_circle(head + Vector2(20, -4) * s, 6.0 * s, Color(col.lerp(Color.WHITE, 0.6), 1.0))
	var yy := y0 + 50.0 * s
	while yy < pr.size.y:
		_portrait.draw_line(Vector2(mid - 135.0 * s, yy), Vector2(mid + 135.0 * s, yy), Color(0, 0, 0, 0.22), 1.5)
		yy += 5.0
	# fading into light at the foot, where it rises out of the box
	var fade := 60.0 * s
	for i in 8:
		var t := float(i) / 8.0
		_portrait.draw_rect(Rect2(mid - 130.0 * s, pr.size.y - fade * (1.0 - t), 260.0 * s, fade / 8.0 + 1.0),
			Color(col, 0.05 + 0.05 * t))
