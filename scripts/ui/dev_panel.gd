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
		["trader", func() -> void: main.dev_encounter(2)],
		["next hull", func() -> void: main.dev_next_hull()],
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
	_slider("full size within", 0.0, 3000.0, 650.0,
		"How close (in world units, from a system's star) the ship must be for that system to be drawn at true size.\nLow: systems stay shrunk until you are almost at the star. High: they reach full size from far off, so the shrinking is hard to notice.\nDefault 650 (a system reaches 560 from its star, so docking is always at true size). Only the drawing changes; docking and course use the true places.",
		func() -> float: return main.shrink_near, func(v: float) -> void: main.shrink_near = v)
	_slider("smallest beyond", 0.0, 8000.0, 1400.0,
		"Distance (world units, from a system's star) at and beyond which a system is drawn at its smallest.\nBetween this and 'full size within' it grows smoothly. Low: systems grow only in the last stretch. High: they grow slowly over the whole trip.\nDefault 1400 (neighbouring systems are about 2200-3100 apart).",
		func() -> float: return main.shrink_far, func(v: float) -> void: main.shrink_far = v)
	_slider("smallest size", 0.0, 1.0, 0.04,
		"The strength of the shrinking: how big a far-off system is drawn, as a share of its true size (star, planets, spacing and light reach all shrink about the star).\n0: a speck. 1: no shrinking at all. Default 0.04. Kept above 0.001 (zero would make it vanish).",
		func() -> float: return main.shrink_min, func(v: float) -> void: main.shrink_min = v)
	_slider("point beyond", 0.0, 8000.0, 1500.0,
		"Distance (world units, from a system's star) at and beyond which a system is only a glowing point in its star's colour: its planets and star are hidden. The point fades in over the last third before this.\nLow: systems stay whole (if tiny) until far off. High (past 4000): you rarely see points at all.\nDefault 1500 (a system reaches 560 from its star, so from inside one system the others are points).",
		func() -> float: return main.point_far, func(v: float) -> void: main.point_far = v)
	_slider("point size", 0.0, 0.5, 0.06,
		"How big a far system's glowing point looks, as a share of its distance from the camera, so it keeps one size on screen however far it is.\n0: gone. 0.06: a bright star. 0.2 and up: a big soft blob. Default 0.06.",
		func() -> float: return main.point_size, func(v: float) -> void: main.point_size = v)
	_slider("planets full size within", 0.0, 3000.0, 80.0,
		"Inside a system: how close (world units, from the ship to the surface) a planet must be to be drawn at true size.\nLow: planets grow only when you are nearly on top of them. High: they stay full size from far across the system, so the effect is hard to see.\nDefault 80 (docking happens within 70 of a planet's surface, so a docked planet is always true size). Only the drawing changes; docking and courses use the true places.",
		func() -> float: return main.body_near, func(v: float) -> void: main.body_near = v)
	_slider("planets smallest beyond", 0.0, 8000.0, 450.0,
		"Inside a system: the distance (world units, ship to surface) at and beyond which a planet is drawn at its smallest. Between this and 'planets full size within' it grows smoothly.\nLow: planets shrink only a short way off. High: they shrink slowly over the whole system.\nDefault 450 (planets of one system are about 300-800 apart, so the others are small from any port).",
		func() -> float: return main.body_far, func(v: float) -> void: main.body_far = v)
	_slider("planets smallest size", 0.0, 1.0, 0.15,
		"Inside a system: how small a far planet is drawn, as a share of its true size. Each shrinks about its own centre; places do not move.\n0: far planets become specks. 1: no shrinking. Default 0.15. Kept above 0.001. This comes on top of the whole-system shrinking above.",
		func() -> float: return main.body_min, func(v: float) -> void: main.body_min = v)
	_slider("sun biggest within", 0.0, 3000.0, 20.0,
		"How close (world units, from the ship to the sun's true surface) you must fly for the sun to be drawn at its biggest. Its corona and glow grow with it.\nLow: it reaches full size only as you skim it. High: it is huge from further out, and from the inner planets.\nDefault 20. Only the drawing changes; ships stop at the drawn surface.",
		func() -> float: return main.star_near, func(v: float) -> void: main.star_near = v)
	_slider("sun smallest beyond", 0.0, 8000.0, 420.0,
		"The distance (world units, ship to the sun's true surface) at and beyond which the sun is drawn at its smallest. Between this and 'sun biggest within' it swells along the steepness curve.\nLow: it stays small until close. High: it grows from further out.\nDefault 420: past the outer planets it is at its smallest, from the inner planets about 0.2 to 0.4 of true size.",
		func() -> float: return main.star_far, func(v: float) -> void: main.star_far = v)
	_slider("sun smallest size", 0.0, 1.0, 0.12,
		"How small the sun is drawn from far off, as a share of its true size (corona and glow included).\n0: a speck. 1: true size from everywhere. Default 0.12. Kept above 0.001. On top of the whole-system shrinking above.",
		func() -> float: return main.star_min, func(v: float) -> void: main.star_min = v)
	_slider("sun biggest size", 0.0, 6.0, 1.8,
		"How big the sun is drawn when you fly right up to it, as times its true size.\n1: true size. 1.8: bigger than real, filling the view. Above about 2.3 the nearest suns reach their inner planets. Default 1.8. Ships stop at the drawn surface, and the fold drive drops out short of it.",
		func() -> float: return main.star_big, func(v: float) -> void: main.star_big = v)
	_slider("sun swell steepness", 0.0, 12.0, 5.0,
		"How sudden the sun's growth is as you approach it.\n1: it grows evenly with distance. 5: it stays small across the system, then swells fast over the last stretch. 10 and up: it jumps up only at the very end.\nDefault 5. Kept above 0.1.",
		func() -> float: return main.star_pow, func(v: float) -> void: main.star_pow = v)
	_slider("orbit flydown time", 0.0, 8.0, 1.7,
		"How long, in seconds, the flydown into a planet's or sun's orbit takes, and the same swoop out (one curve, eased in and out, played either way): the ship gliding from where the orbit caught it down to its low height and up over the body's top, the ship and camera tilting so the surface is below, the camera easing to its orbit view.\n0.1: nearly a cut. 1.7: a smooth glide (default). 4 and up: slow and floaty. Kept above 0.01. Type a bigger number to go past 8.",
		func() -> float: return main.orbit_transit_time, func(v: float) -> void: main.orbit_transit_time = maxf(v, 0.01))
	_slider("orbit catch distance", 0.0, 300.0, 28.0,
		"How close to a planet's surface (world units) the ship must fly before its orbit catches it and the flydown starts. Also the highest the ship can climb in orbit before it leaves, and the dock key's reach. Suns catch from further out, by their size (this times the sun's radius / 60).\nLow: you nearly touch the planet first. 28 (default): the planet fills much of the screen. 70: the old, far-out catch. Planets are 48-72 in radius.",
		func() -> float: return main.orbit_reach, func(v: float) -> void: main.orbit_reach = maxf(v, 1.0))
	_slider("orbit arrival latitude", 0.0, 89.0, 45.0,
		"How far up over the body's top (degrees of latitude) the flydown carries the ship. The ship arrives on the flight plane at the equator, where 'down' to the planet is sideways; flying up over the top turns the ship and camera less.\n0: settles on the equator, the view turning a full quarter turn. 45 (default): an eighth of a turn. 80: nearly over the pole, the view barely turns but the ship climbs a long way round. Kept below 89.",
		func() -> float: return main.orbit_entry_lat, func(v: float) -> void: main.orbit_entry_lat = clampf(v, 0.0, 89.0))
	_slider("ship size in orbit", 0.0, 3.0, 0.5,
		"How big your ship is drawn while over a planet or sun, times its size in open space. It shrinks over the flydown into orbit and grows back over the swoop out, on the same curve. The camera keeps its distance, so a smaller ship is smaller on screen and the planet looks bigger beside it. Hits on the hull shrink with it.\n1: no change. 0.5 (default): half size. 0.25: a speck over the surface, hard to see on a phone. Kept between 0.05 and 4.",
		func() -> float: return FlightScale.orbit_k, func(v: float) -> void: FlightScale.orbit_k = clampf(v, 0.05, 4.0))
	_slider("landing time", 0.0, 8.0, 2.0,
		"How long, in seconds, the drop from orbit to the city takes when you land (and the lift-off back up when you leave port). The ship noses down, shrinks to a speck and glows through the clouds (dust on worlds without air). A tap skips it.\n0: no animation, the port opens at once. 2 (default). 5 and up: a slow descent.",
		func() -> float: return main.land_time, func(v: float) -> void: main.land_time = maxf(v, 0.0))
	_slider("ship size landed", 0.0, 1.0, 0.06,
		"How big your ship is drawn on the ground at the end of a landing, times its size in open space (orbit is the 'ship size in orbit' slider; between them it shrinks by the same ratio for each step down).\n0.06 (default): a speck at the city. 0.2: still clearly a ship. Kept above 0.005.",
		func() -> float: return FlightScale.surface_k, func(v: float) -> void: FlightScale.surface_k = maxf(v, 0.005))
	_slider("orbit camera back", 0.0, 80.0, 16.0,
		"In orbit, how far behind the ship the camera sits (world units, times the hull's size; on a wide screen 1.3 times this). The cruise camera is about 17 back (at its default pitch).\nLow: right on the ship's tail, the ship big on screen. 16 (default): close to the cruise view, so arriving barely moves it. 40 and up: far back, the ship small over a wide stretch of surface.",
		func() -> float: return main.orbit_cam_back, func(v: float) -> void: main.orbit_cam_back = maxf(v, 0.0))
	_slider("orbit camera up", 0.0, 80.0, 15.0,
		"In orbit, how high over the ship the camera sits, along the body's radius (world units, times the hull's size; on a wide screen 0.6 times this). The cruise camera is about 22 up (at its default pitch).\nLow: level with the ship, skimming the surface, the horizon high. 15 (default): a little above, the surface filling the screen over the console. 40 and up: high over the ship, looking down at more of the curve.",
		func() -> float: return main.orbit_cam_up, func(v: float) -> void: main.orbit_cam_up = maxf(v, 0.0))
	_slider("orbit camera pitch", -30.0, 90.0, 30.0,
		"In orbit, how far the camera looks down, in degrees (on a wide screen 10 less). The cruise camera looks 33 down (camera pitch).\n0: straight ahead along the surface, the horizon across the middle. 30 (default): close to cruising, the surface below the ship. 60 to 90: down at the ground, the horizon gone. Below 0 it looks up into space.",
		func() -> float: return main.orbit_cam_pitch, func(v: float) -> void: main.orbit_cam_pitch = v)
	_slider("camera pitch", 0.0, 89.0, 33.0,
		"How far the cruise chase camera looks down, in degrees (on a wide screen 10 less). The camera keeps its distance from the ship and the ship keeps its place on screen; only the angle changes.\n0 to 15: low behind the ship, the horizon across the middle, the galaxy seen edge on. 23: the old view. 33 (default): a tad more from above, the horizon about a quarter down the screen. 60 and up: nearly overhead, a map-like view, the horizon gone. Near a highliner's mouth the camera still drops to pass through the tube.",
		func() -> float: return main.cam_pitch, func(v: float) -> void: main.cam_pitch = clampf(v, 0.0, 89.0))
	_slider("ship below centre", -20.0, 45.0, 3.0,
		"How far below the middle of the screen the cruise camera draws your ship, in degrees, upright (sideways it stays 11). The camera keeps its distance and pitch; it swings round the ship.\n0: the ship dead centre. 3 (default): about half way down a phone, room under it for the towed hand. 20: about 62% down, the old view. Higher: the ship low, near the console (which still pushes it up clear).",
		func() -> float: return main.cam_below, func(v: float) -> void: main.cam_below = v)
	_slider("camera lag", 0.0, 2.0, 0.3,
		"How far the chase camera trails the ship's turns and speed changes, in seconds: about how long it takes to catch two thirds of the way up.\n0: locked to the ship, it never swings in the frame. 0.3 (default): a turn shows the ship swinging round, then the camera settles behind it. 1 and up: loose and floaty, the ship slides well off centre. Over a planet the orbit camera keeps up tightly whatever this says. Type a bigger number to go past 2.",
		func() -> float: return main.cam_lag, func(v: float) -> void: main.cam_lag = maxf(v, 0.0))
	_slider("galaxy depth", 0.0, 3000.0, 25.0,
		"How far below the flight plane the TOP of the galaxy lies, in world units. Its stars reach down about 2000 below that (deepest under the core), with haze at 40, 280 and 750 under the top.\nNear 0: the top stars brush the ships. 25 (default): a short way under the ships, the planets' lower halves sit in the top layer of stars. 100 and up: clear of every planet, but the near stars slide by more slowly. 1000+: a far picture.",
		func() -> float: return main.galaxy_depth, func(v: float) -> void: main.set_galaxy(v, main.galaxy_bright))
	_slider("galaxy brightness", 0.0, 3.0, 1.0,
		"How bright the galaxy's stars and coloured haze are drawn (both are added on top of the black of space).\n0: gone. 1: as made. 2 and up: the arms wash out and the core blooms to white. Default 1.",
		func() -> float: return main.galaxy_bright, func(v: float) -> void: main.set_galaxy(main.galaxy_depth, v))
	_slider("fold speed", 0.0, 40.0, 8.0,
		"How fast the fold drive carries the ship, as times its own top speed.\n1: no faster than cruising (only the look). 8: a leg between systems takes about 4-7 seconds. 20 and up: it crosses the map in a blink and the streaks blur into lines.\nDefault 8. Days still pass by distance, so this changes waiting, not the calendar. Type a bigger number to go past 40.",
		func() -> float: return main.fold.speed_mult, func(v: float) -> void: main.fold.speed_mult = maxf(v, 0.1))
	_slider("fold charge time", 0.0, 3.0, 0.5,
		"Seconds from pressing the fold button to the jump, while the engines build and a glow gathers at the nose.\n0: it jumps at once. 3: a long wind-up. Default 0.5. Type a bigger number for a longer wait.",
		func() -> float: return main.fold.charge_time, func(v: float) -> void: main.fold.charge_time = v)
	_slider("fold wake strength", 0.0, 8.0, 1.0,
		"How hard the ship stirs the galaxy's stars below it: how far they are pushed aside into the wake and how much they light up. Strongest folding; ordinary flight leaves an eighth of it.\n0: no wake at all. 1: a clear lane and V that settle back in a few seconds. 3 and up: the soup is thrown wide and glows. Default 1. Type a bigger number to go past 8.",
		func() -> float: return main.fold.wake_strength, func(v: float) -> void: main.fold.wake_strength = v)
	_list.hide()
	visible = on_at_start()


## Shown from the start (so Hud builds it at start; otherwise on first asking): run from the editor, or --dev.
static func on_at_start() -> bool:
	return (OS.has_feature("editor") and EngineDebugger.is_active()) or OS.get_cmdline_user_args().has("--dev")


## A labelled slider with a number box; typed numbers may go past the slider's ends.
func _slider(text: String, lo: float, hi: float, _default: float, tip: String, get_v: Callable, set_v: Callable) -> void:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_PASS
	l.add_theme_font_size_override("font_size", 18)
	_list.add_child(l)
	var row := HBoxContainer.new()
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = 0.01 if hi <= 3.0 else 1.0
	s.custom_minimum_size = Vector2(120, 32)
	s.focus_mode = Control.FOCUS_NONE
	var n := SpinBox.new()
	n.min_value = lo
	n.max_value = hi
	n.step = s.step
	n.allow_greater = true
	n.allow_lesser = lo > 0.0 # a share or distance below zero means nothing
	n.custom_minimum_size = Vector2(90, 32)
	for c: Control in [l, s, n]:
		c.tooltip_text = tip
	var busy := [false]
	var apply := func(v: float) -> void:
		if busy[0] or main == null:
			return
		busy[0] = true
		set_v.call(v)
		s.set_value_no_signal(v)
		n.set_value_no_signal(v)
		busy[0] = false
	s.value_changed.connect(apply)
	n.value_changed.connect(apply)
	row.add_child(s)
	row.add_child(n)
	_list.add_child(row)
	# show the game's current value once main is set
	(func() -> void:
		if main != null:
			s.set_value_no_signal(get_v.call())
			n.set_value_no_signal(get_v.call())).call_deferred()


func toggle() -> void:
	visible = not visible
	if visible:
		_list.show()


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("dev"):
		toggle()
