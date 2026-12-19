class_name DevPanel
extends Control
## Testing shortcuts. Shown with --dev or F1, from the editor, or five taps on the day readout.
## A small DEV tab opens the list; text is fine here, players never see it.

var main: Main
var _list: VBoxContainer
var _tab: Button


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	Hud.place(self, Vector2(0, 0), Vector2(8, 100), Vector2(220, 900))
	_tab = Button.new()
	_tab.text = "DEV"
	_tab.focus_mode = Control.FOCUS_NONE
	_tab.add_theme_font_size_override("font_size", 20)
	_tab.custom_minimum_size = Vector2(80, 44)
	_tab.pressed.connect(func() -> void: _list.visible = not _list.visible)
	add_child(_tab)
	_list = VBoxContainer.new()
	_list.position = Vector2(0, 50)
	_list.add_theme_constant_override("separation", 4)
	add_child(_list)
	var items := [
		["+1000 gold", func() -> void: main.run.gold += 1000],
		["repair", func() -> void: main.run.hull = main.run.max_hull()],
		["pirates", func() -> void: main.dev_encounter(0)],
		["wreck", func() -> void: main.dev_encounter(1)],
		["storm", func() -> void: main.dev_encounter(2)],
		["trader", func() -> void: main.dev_encounter(3)],
		["+10 days", func() -> void: main.run.advance(10.0)],
		["warp to course", func() -> void: main.dev_warp()],
		["end run", func() -> void: main.end_run()],
	]
	for it in items:
		var b := Button.new()
		b.text = String(it[0])
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 22)
		b.custom_minimum_size = Vector2(210, 52)
		var f: Callable = it[1]
		b.pressed.connect(func() -> void:
			if main.run != null:
				f.call()
				main.hud.refresh())
		_list.add_child(b)
	_list.hide()
	var on := OS.has_feature("editor") and EngineDebugger.is_active()
	on = on or OS.get_cmdline_user_args().has("--dev")
	visible = on


func toggle() -> void:
	visible = not visible
	if visible:
		_list.show()


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("dev"):
		toggle()
