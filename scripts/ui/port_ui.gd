class_name PortUI
extends Control
## The port screen while docked, in the local market's skin (Skins): a header plate (planet, except on the trade page
## where the name stands on the planet; money, the hold filled by good and day, previewing a pending deal; the tank),
## one page per job, and the tabs (trade, shipyard, ships) and launch along the bottom (the user, 2026-12-23).
## Market: a stall of bays, each good's model a turning full-colour hologram over its bay (HoloStage, one shared
## 3D view) with its buy (up) and sell (down) prices; tap a bay to pick the good, then the trade dock's big sell
## and buy buttons trade one at a time, faster while held. Shipyard: the four upgrades, and repair when the hull is
## hurt. Ships: one hull at a time, solid and turning, swiped or stepped through, with its stats against yours.
## Portrait: one column. Held sideways: the page on the left, header, dock and tabs on the right, scaled up so the
## text stays readable. Widgets are built once and updated in place (refresh), never rebuilt per tap.

const REPEAT_FIRST := 0.4
const SWIPE := 70.0

var main: Main
var planet := -1
var tab := 0
var skin := ""
var picked := 0
var landscape := false

var _bg: TextureRect
var _body: Control
var _frame: MarginContainer
var _box: BoxContainer
var _side: VBoxContainer
var _valance: TextureRect
var _header: PanelContainer
var _name: Label
var _name_row: Control
var _coin: Icon
var _crate: Icon
var _day: Label
var _gold: Label
var _hold: HoldBar
var _hold_l: Label
var _fuel: ProgressBar
var bubble: SpiceBubble # the tank, a bubble of spice fluid (a spice card dropped on it fills it: TradeExchange)
var _fuel_l: Label
var _fill: Button
var _burn: Button # burn a spice card for fuel (the trade page)
var _leave_b: Button # leaving from the upgrades and ships pages, where the trade page's deny/leave key stands
var _header_set := Vector2.INF # where the entrance last put the header (it slides down with the cargo tray)
var _header_home := Vector2.ZERO
var _fill_l: Label
var _readouts: Array[Control] = [] # the header's money, hold and tank rows: HoldView reads them out on the trade page
var _holdv # (a HoldView, untyped and loaded by path only when HOLD_SCENE: so hold_view.gd is not loaded with it off) your ship over the port, its hold open with the cargo cards in it (the trade page, held upright)
var _holdv_area := Rect2()
const HOLD_STRIP := 0.0 # (the ship's own strip of readouts sits over it: the header keeps no room)
const COUNT_TIME := 0.6 # s: the money counting to what a deal left
var _count: Array = [] # [from, to, t] while the money counts
var _tabs_set := Vector2.INF # where the entrance last put the tabs (so a re-sort of the box is seen as their new home)
var _tabs_home := Vector2.ZERO
const HOLD_SCENE := false # the ship-and-hold scene over the cargo (HoldView v2); off since the user, 2026-12-23: "Havjng your ship up here doesnt make sense after you land"
var _tabs: HBoxContainer
var _tab_buttons: Array[Button] = []
var _launch: Button
var _pages: Control
var _market: MarginContainer
var _stage: HoloStage # (retired with the stall: null)
var _grid: GridContainer
var _bay_group := ButtonGroup.new()
var _bays: Array[Dictionary] = []
var _dock: PanelContainer
var _exchange: TradeExchange # the market page since 2026-12-22 (the old stall, _market and _dock, is retired: built, never shown)
var _dock_name: Label
var _dock_held: Label
var _sell_b: Button
var _buy_b: Button
var _sell_l: Label
var _buy_l: Label
var _yard: ScrollContainer
var _parts: PartsPage # the upgrades tab: ship parts (the card game's; the ship viewer opens from its ship key)
var _ups: Dictionary = {}
var _repair: Dictionary = {}
var _ships: VBoxContainer
var _yards: Array = [] # the shipyard and ships pages in the desk's make (YardDesk, behind YardDesk.ON): [shipyard, ships]
var _ship_stage: HoloStage
var _ship_name: Label
var _dots: Dots
var _ship_bars: Array[StatBar] = []
var _ship_vals: Array[Label] = []
var _hull_b: Button
var _hull_l: Label
var _hull_icon: Icon
var _owned: Icon
var _hulls: Array[int] = []
var _page := 0
var _shown_hull := -1
var _hold_btn: Button
var _hold_act: Callable
var _hold_t := 0.0
var _hold_n := 0
var _swipe_from := Vector2.ZERO
var _swiping := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS # (the kit is drawn at 2x: mipmaps keep it clean on small phones)
	_bg = TextureRect.new()
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg.stretch_mode = TextureRect.STRETCH_TILE
	_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg.mouse_filter = Control.MOUSE_FILTER_STOP # the flight view under the port takes no taps
	add_child(_bg)
	_body = Control.new()
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_body)
	_frame = MarginContainer.new()
	_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for s in ["left", "right", "top", "bottom"]:
		_frame.add_theme_constant_override("margin_" + s, 14)
	_body.add_child(_frame)
	resized.connect(_fit)
	var view := PortView.new() # the planet behind the see-through port (scripts/port_view.gd)
	view.name = "PortView"
	view.port = self
	add_child(view)
	if not late():
		build_all()


# ---------------------------------------------------------------- built over frames
# Decision (the coordinator, 2026-12-23, option 1 of three; the method and numbers Claude's): the port's pages are
# built over frames on the approach and freed once well away, so in flight the game does not hold them (~8-9 MB of
# Godot's count and ~4.8 MB of textures, ~980 nodes). The shell (the tap-catching backdrop, the body and frame, and
# PortView, which the landing reads) is always there. build_step(usec) builds the next pieces until usec has gone,
# each piece small (at most ~4 ms on the desktop: 10-20 ms there is 50-100 ms on a phone, which shows while flying
# in); _warm (in _process) decides when: some seconds out from any port (or a course's port), on a tow or a robbery
# offer (their box gives the time), at the title; with a bigger budget while landing or docking at a station, and
# open() finishes what is left at once. Freed (free_pages) only past FREE_FAR from every port and FREE_WAIT seconds
# later, so hopping between a planet and its station never rebuilds. Usual practice: time-sliced construction
# (a frame budget for work spread over frames) and pooling or keeping what is about to be used. Alternatives: a
# background thread (Godot's scene tree is not thread-safe to build into, and the web build has no threads), a
# smaller always-built port (still held in flight), building on the tap (the hitch). `-- --port-now` builds at start.

const WARM_SECS := 6.0 # s: start building this long before reaching a port at the speed flown
const WARM_NEAR := 260.0 # m from a port's surface: always building inside this (slow or stopped near one)
const FREE_FAR := 1200.0 # m from every port's surface before the pages may go
const FREE_WAIT := 8.0 # s that far off before they go
const STEP_USEC := 3000 # a frame's building while warming (each piece is small, so a frame runs about this or a piece over)
const RUSH_USEC := 4000 # while landing or docking at a station (~25 frames of the landing; open() finishes the rest)
const STEPS := 15

var _steps_done := 0
var _shaped := false # the box and its slots exist (_arrange may run)
var _rush := false # a tow or robbery box is up: build now, then hold until docked
var _far_t := 0.0
var _hooked := false
var _yield := false # a piece that steps itself (goods, desk) has used its time or is waiting on a load: next frame
var step_log = null # (tools: an Array to get [piece, ms] of every piece built)


static func late() -> bool:
	return not OS.get_cmdline_user_args().has("--port-now")


## Every page built: until then the port is a shell, never shown (open() builds what is left first).
func built() -> bool:
	return _steps_done >= STEPS


func build_all() -> void:
	while not built():
		build_step(-1)


## Builds the next pieces until usec has gone (at least one piece; -1 all). True when all are built.
func build_step(usec: int) -> bool:
	var until := Time.get_ticks_usec() + usec
	while not built():
		var t0 := Time.get_ticks_usec()
		var left := until - t0 if usec >= 0 else -1
		var k := _steps_done
		if _do_step(k, maxi(left, 500) if usec >= 0 else -1):
			_steps_done += 1
		if step_log != null:
			step_log.append([k, (Time.get_ticks_usec() - t0) / 1000.0])
		if usec >= 0 and (_yield or Time.get_ticks_usec() >= until):
			break
		_yield = false
	_yield = false
	return built()


## One piece; true when it is done (the goods and the desk take several calls).
func _do_step(k: int, usec: int) -> bool:
	match k:
		0:
			_build_header()
		1:
			_build_tabs()
		2:
			_pages = MarginContainer.new()
			_pages.size_flags_vertical = Control.SIZE_EXPAND_FILL
			_pages.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_pages.size_flags_stretch_ratio = 1.7
			_pages.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_build_market()
			_build_yard()
			_build_dock()
			_side = VBoxContainer.new()
			_side.add_theme_constant_override("separation", 12)
			_side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_side.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_shaped = true
			_arrange(false, true)
		3:
			_exchange = TradeExchange.new() # (its goods' holograms come in the next steps: HoloStage.begin_goods)
			_exchange.name = "Exchange"
			_exchange.port = self
			_exchange.changed.connect(_refresh_header)
			_exchange.paid.connect(func(a: int, b: int) -> void:
				_gold.text = str(a) # (approve refreshed the header to the new sum first)
				_count = [a, b, 0.0]) # (the money counts from before to after; while a deal is pending it shows what you have now)
		4:
			_pages.add_child(_exchange)
		5:
			if _exchange.has_method("build_step"): # (its own pieces, once it builds in steps)
				return _part(_exchange.build_step(usec if usec >= 0 else 1 << 40))
		6:
			return _part(_exchange._stage.goods_step(usec))
		7:
			_parts = PartsPage.new()
			_parts.name = "Parts"
			_parts.port = self
			_parts.visible = false
			_parts.changed.connect(refresh)
			_pages.add_child(_parts)
		8:
			_build_ships()
		9:
			_pages.add_child(_ships)
		10:
			if YardDesk.ON:
				for m in [1, 2]:
					var y := YardDesk.new(m)
					y.port = self
					y.visible = false
					_pages.add_child(y)
					_yards.append(y)
		11:
			for y: YardDesk in _yards: # (one phase a call)
				if not y.built():
					return _part(y.build_step(usec if usec >= 0 else 1 << 40) and y == _yards.back())
		12:
			var dh: GDScript = load("res://scripts/ui/desk_hook.gd") # the 3D trade desk, behind its switch
			if dh.wanted():
				add_child(dh.new(self))
		13:
			var hook := get_node_or_null("DeskHook")
			if hook != null and hook.get("desk") != null and hook.desk.has_method("build_step"):
				return _part(hook.desk.build_step(usec if usec >= 0 else 1 << 40)) # (all: it waits for its loads)
		14:
			# (no _fit here: open() lays it out; laid out while hidden, the 3D views would hold full-size pictures)
			if skin != "":
				set_skin(skin) # (pages built after a skin was set: their colours)
	return true


## A piece that steps itself: not done means its time is used (or it waits on a load), so the frame ends there.
func _part(done: bool) -> bool:
	if not done:
		_yield = true
	return done


## Frees every page, back to the shell (only while hidden). They are built again on the next approach.
func free_pages() -> void:
	if visible or _steps_done == 0:
		return
	var view := get_node_or_null("PortView")
	for c in get_children():
		if c != _bg and c != _body and c != view:
			c.queue_free()
	for c in _frame.get_children():
		c.queue_free()
	for c: Node in [_valance, _header, _tabs, _pages, _dock, _side, _leave_b, _exchange, _ships]:
		if c != null and is_instance_valid(c) and c.get_parent() == null:
			c.queue_free() # (the ones the layout left out of the tree)
	_valance = null
	_header = null
	_tabs = null
	_pages = null
	_dock = null
	_side = null
	_box = null
	_leave_b = null
	_launch = null
	_exchange = null
	_parts = null
	_market = null
	_stage = null
	_grid = null
	_yard = null
	_ships = null
	_yards = []
	_ship_stage = null
	_holdv = null
	_r2 = null
	_r3 = null
	_readouts.clear()
	_tab_buttons.clear()
	_bays.clear()
	_ship_bars.clear()
	_ship_vals.clear()
	_ups.clear()
	_repair.clear()
	_hulls.clear()
	_bay_group = ButtonGroup.new()
	_count.clear()
	_header_set = Vector2.INF
	_header_home = Vector2.ZERO
	_tabs_set = Vector2.INF
	_tabs_home = Vector2.ZERO
	_header_dy = 0.0
	_slim = false
	_shown_hull = -1
	_hold_btn = null
	_swiping = false
	landscape = false
	_shaped = false
	_steps_done = 0
	Skins.forget(["desert", skin]) # (other skins' kit art, held since their ports; the top bar is desert)


## When to build and when to free (each frame, also while hidden).
func _warm(delta: float) -> void:
	if not late() or main == null:
		return
	if not _hooked and main.lanes != null and main.lanes.piracy != null:
		_hooked = true
		main.lanes.piracy.downed.connect(func(_by: String) -> void: _rush = true) # (robbed: the box, then a port)
	var budget := -2 # -2 none, else usec a frame
	var near := INF
	if main.state == Main.S.TITLE or main.state == Main.S.PORT:
		budget = STEP_USEC # (the title glides into the port; docked, it is open and built)
		_rush = false
	elif main._land >= 0 and main._land_dir > 0 or main.station_dock != null and main.station_dock.active():
		budget = RUSH_USEC
	elif main.run != null:
		if _rush or main.run.dry():
			budget = STEP_USEC # (a tow or a robbery ends at a port)
		near = _port_near()
		if _steps_done == 0 and _near_port >= 0 and Skins.for_planet(_near_port) != skin:
			set_skin(Skins.for_planet(_near_port))
		var reach := maxf(WARM_NEAR, main.ship.speed * WARM_SECS)
		if near < reach:
			budget = STEP_USEC
	if budget > -2:
		_far_t = 0.0
		if not built():
			build_step(budget)
		elif not visible and budget == RUSH_USEC: # (the port's skin put on while coming down: ~10 ms, in the frame it opened)
			var p: int = main._land if main._land >= 0 else main.station_dock.port
			if p >= 0 and Skins.for_planet(p) != skin:
				set_skin(Skins.for_planet(p))
		return
	if near > FREE_FAR and not visible:
		_far_t += delta
		if _far_t >= FREE_WAIT and _steps_done > 0:
			free_pages()
	else:
		_far_t = 0.0


## The distance from the ship to the nearest port's surface: planets with a market and the stations (their rims).
var _ports: Array = [] # [place, radius, port] of each, read once (ports never move)
var _near_port := -1


func _port_near() -> float:
	if _ports.is_empty():
		for p in Data.ports():
			_ports.append([Data.planet_pos(p), Data.planet_radius(p), p])
	var at := main.ship.position
	var best := INF
	for r: Array in _ports:
		var d := at.distance_to(r[0]) - float(r[1])
		if d < best:
			best = d
			_near_port = int(r[2])
	return best


# ---------------------------------------------------------------- building

func _label(fs: int, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", fs)
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l


func _ignore(c: Control) -> Control:
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


func _build_header() -> void:
	_valance = TextureRect.new()
	_valance.stretch_mode = TextureRect.STRETCH_TILE
	_valance.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_valance.custom_minimum_size = Vector2(0, 60)
	_valance.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header = PanelContainer.new()
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	_header.add_child(col)
	var r1 := HBoxContainer.new()
	r1.add_theme_constant_override("separation", 8)
	col.add_child(r1)
	_name = _label(50)
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r1.add_child(_name)
	_name_row = r1
	# money, hold and day on one row (the trade page hides the name row: the name stands on the planet's crest there,
	# TradeExchange; the cards get the height). While goods are pending the money and the hold show what they will be.
	var r2 := HBoxContainer.new()
	_r2 = r2
	r2.add_theme_constant_override("separation", 8)
	col.add_child(r2)
	_coin = Icon.make("coin", 44)
	r2.add_child(_coin)
	_gold = _label(42)
	_gold.custom_minimum_size = Vector2(100, 0)
	r2.add_child(_gold)
	_crate = Icon.make("crate", 40)
	r2.add_child(_crate)
	_hold = HoldBar.new()
	_hold.custom_minimum_size = Vector2(120, 34)
	_hold.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hold.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r2.add_child(_hold)
	_hold_l = _label(38)
	r2.add_child(_hold_l)
	_readouts.append(r2)
	r2.add_child(Icon.make("day", 40))
	_day = _label(38)
	r2.add_child(_day)
	# the tank (spice is fuel): its level and one tap to fill it, hold spice first, then bought here
	var r3 := HBoxContainer.new()
	_r3 = r3
	r3.add_theme_constant_override("separation", 8)
	col.add_child(r3)
	r3.alignment = BoxContainer.ALIGNMENT_END
	var fuel_icon := Icon.make("fuel", 44)
	r3.add_child(fuel_icon)
	_readouts.append(fuel_icon)
	# the tank as a bubble of spice fluid (the user, 2026-12-23: "The fuel gauge should be a little bubble filled with
	# your spice melange fluid"); the old icon and bar are kept, hidden
	fuel_icon.visible = false
	bubble = SpiceBubble.new()
	bubble.name = "SpiceBubble"
	bubble.custom_minimum_size = Vector2(64, 64)
	bubble.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r3.add_child(bubble)
	_fuel = ProgressBar.new()
	_fuel.show_percentage = false
	_fuel.custom_minimum_size = Vector2(120, 34)
	_fuel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fuel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_fuel.mouse_filter = Control.MOUSE_FILTER_PASS
	r3.add_child(_fuel)
	_fuel_l = _label(38)
	r3.add_child(_fuel_l)
	_readouts.append(_fuel)
	_readouts.append(_fuel_l)
	_fill = Button.new()
	_fill.name = "Fill"
	_fill.theme_type_variation = "BuyButton"
	_fill.focus_mode = Control.FOCUS_NONE
	_fill.custom_minimum_size = Vector2(190, 96)
	var fr := HBoxContainer.new()
	fr.alignment = BoxContainer.ALIGNMENT_CENTER
	fr.add_theme_constant_override("separation", 6)
	fr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fill.add_child(_ignore(fr))
	fr.add_child(Icon.make("fuel", 40))
	fr.add_child(Icon.make("coin", 40))
	_fill_l = _label(42)
	fr.add_child(_fill_l)
	_fill.pressed.connect(func() -> void:
		main.run.fill(planet)
		refresh())
	r3.add_child(_fill)
	# burning a spice card (J, Q, K) for fuel, on purpose only (TradeExchange.burn_mode: pick a card, confirm); a tap
	# on the tank's bar does the same
	_burn = Icon.button("fire", Vector2(96, 96))
	_burn.name = "Burn"
	_burn.theme_type_variation = "RoundButton"
	_burn.visible = false
	_burn.pressed.connect(func() -> void: _exchange.burn_mode(true))
	r3.add_child(_burn)
	r3.move_child(_burn, r3.get_children().find(_fill))
	_fuel.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and (e as InputEventMouseButton).pressed and tab == 0 and _exchange.can_burn():
			_exchange.burn_mode(true))


func _build_tabs() -> void:
	_tabs = HBoxContainer.new()
	_tabs.add_theme_constant_override("separation", 14)
	for k in ["market", "wrench", "ship"]:
		var b := Icon.button(k, Vector2(96, 88)) # (88: ~48 points on a phone)
		b.toggle_mode = true
		b.theme_type_variation = "Tab"
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var idx := _tab_buttons.size()
		b.pressed.connect(func() -> void: show_tab(idx))
		_tabs.add_child(b)
		_tab_buttons.append(b)
	# shown as shipyard, trade, ships: trade in the centre (the user, 2026-12-23, drawing the port's foot); the tab
	# numbers stay (0 trade, 1 shipyard, 2 ships)
	_tabs.move_child(_tab_buttons[1], 0)
	# (no galactic market key here: it opens from the star chart only, the user, 2026-12-23: "I thiught ainsaid the
	# market button should be on the map screen")
	_launch = Icon.button("leave", Vector2(150, 100)) # (the flight's leave symbol, so leaving always looks the same)
	_launch.name = "Launch"
	_launch.theme_type_variation = "BuyButton"
	_launch.pressed.connect(launch)
	_launch.visible = false
	_tabs.add_child(_launch)
	# no launch key in the row (the user, 2026-12-23: "remove the bottom right leave button, thats what the x and check
	# are for"): the trade page's deny key leaves when nothing is in the deal; on the other pages _leave_b stands in
	# the same place. (_launch is kept, hidden, for tools that press it.)
	_leave_b = Icon.button("back", Vector2(96, 96))
	_leave_b.name = "Leave"
	_leave_b.theme_type_variation = "RoundButton"
	_leave_b.visible = false
	_leave_b.top_level = true
	_leave_b.pressed.connect(launch)
	add_child.call_deferred(_leave_b)


## Leaves the planet: on the trade page the entrance plays backwards first.
func launch() -> void:
	if not built():
		main.undock()
	elif tab == 0 and _exchange.is_visible_in_tree():
		if not _exchange.entering() or _exchange.phase(0.0, 1.0) >= 1.0:
			# the entrance played backwards, the desks changing back in its last half second (DeskSwap), then up and away
			if main.hud.swap.to_flight(TradeExchange.LEAVE_TIME - DeskSwap.TIME, func() -> void: main.undock()):
				_exchange.leave(func() -> void: pass)
			else:
				_exchange.leave(func() -> void: main.undock())
	else:
		_exchange._trim_models() # (from the shipyard or ships page: its leave() is not run, and the extra copies stayed)
		if not main.hud.swap.to_flight(0.0, func() -> void: main.undock()):
			main.undock()


func _build_market() -> void:
	_market = MarginContainer.new()
	_market.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pages.add_child(_market)
	_grid = GridContainer.new()
	_grid.columns = 2
	_grid.add_theme_constant_override("h_separation", 10)
	_grid.add_theme_constant_override("v_separation", 10)
	_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_market.add_child(_grid)
	# (retired with the stall, 2026-12-22, and never shown since: its bays and holograms are no longer built, ~18 ms
	# and a 3D view; _make_bay and the stall's refresh are in scripts/ui/retired/port_ui_retired.gd.txt)


func _build_dock() -> void:
	_dock = PanelContainer.new()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_dock.add_child(row)
	_sell_b = _trade_button("SellButton", "tri_down")
	_sell_b.name = "Sell"
	_sell_l = _sell_b.get_meta("label")
	row.add_child(_sell_b)
	var mid := VBoxContainer.new()
	mid.alignment = BoxContainer.ALIGNMENT_CENTER
	mid.custom_minimum_size = Vector2(150, 0)
	mid.add_theme_constant_override("separation", 0)
	row.add_child(_ignore(mid))
	_dock_name = _label(36, HORIZONTAL_ALIGNMENT_CENTER)
	mid.add_child(_dock_name)
	var hr := HBoxContainer.new()
	hr.alignment = BoxContainer.ALIGNMENT_CENTER
	hr.add_child(Icon.make("crate", 36))
	_dock_held = _label(40)
	hr.add_child(_dock_held)
	mid.add_child(_ignore(hr))
	_buy_b = _trade_button("BuyButton", "tri_up")
	_buy_b.name = "Buy"
	_buy_l = _buy_b.get_meta("label")
	row.add_child(_buy_b)
	_sell_b.button_down.connect(func() -> void: _start_hold(_sell_b, func() -> void: main.run.sell(planet, picked)))
	_buy_b.button_down.connect(func() -> void: _start_hold(_buy_b, func() -> void: main.run.buy(planet, picked)))
	_sell_b.button_up.connect(_stop_hold)
	_buy_b.button_up.connect(_stop_hold)


func _trade_button(variation: String, arrow: String) -> Button:
	var b := Button.new()
	b.theme_type_variation = variation
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(190, 118)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var r := HBoxContainer.new()
	r.alignment = BoxContainer.ALIGNMENT_CENTER
	r.add_theme_constant_override("separation", 6)
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	b.add_child(_ignore(r))
	var ic := Icon.make(arrow, 40)
	r.add_child(ic)
	r.add_child(Icon.make("coin", 44))
	var l := _label(46)
	r.add_child(l)
	b.set_meta("label", l)
	b.set_meta("arrow", ic)
	return b


func _build_yard() -> void:
	_yard = ScrollContainer.new()
	_yard.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_yard.scroll_deadzone = 14
	_pages.add_child(_yard)
	# (retired, never shown: the parts page replaced it; its rows are no longer built, see port_ui_retired.gd.txt)


func _price_button(variation: String, icon: String) -> Button:
	var b := Button.new()
	b.theme_type_variation = variation
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(200, 100)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var r := HBoxContainer.new()
	r.alignment = BoxContainer.ALIGNMENT_CENTER
	r.add_theme_constant_override("separation", 6)
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	b.add_child(_ignore(r))
	var ic := Icon.make(icon, 44)
	r.add_child(ic)
	var l := _label(42)
	r.add_child(l)
	b.set_meta("label", l)
	b.set_meta("icon", ic)
	return b


func _build_ships() -> void:
	_ships = VBoxContainer.new()
	_ships.add_theme_constant_override("separation", 10)
	_ships.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ships.visible = false # (built off the tree, then added on its own: PortUI._do_step)
	var frame := PanelContainer.new()
	frame.theme_type_variation = "BayPanel"
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	frame.mouse_filter = Control.MOUSE_FILTER_STOP
	frame.gui_input.connect(_swipe_input)
	_ships.add_child(frame)
	_ship_stage = HoloStage.new()
	_ship_stage.custom_minimum_size = Vector2(0, 220)
	frame.add_child(_ship_stage)
	var nav := HBoxContainer.new()
	nav.add_theme_constant_override("separation", 10)
	_ships.add_child(nav)
	var prev := Icon.button("left", Vector2(100, 100))
	prev.name = "Prev"
	prev.pressed.connect(func() -> void: _turn_page(-1))
	nav.add_child(prev)
	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.alignment = BoxContainer.ALIGNMENT_CENTER
	nav.add_child(_ignore(mid))
	_ship_name = _label(46, HORIZONTAL_ALIGNMENT_CENTER)
	mid.add_child(_ship_name)
	_dots = Dots.new()
	_dots.custom_minimum_size = Vector2(0, 20)
	mid.add_child(_dots)
	var next := Icon.button("right", Vector2(100, 100))
	next.name = "Next"
	next.pressed.connect(func() -> void: _turn_page(1))
	nav.add_child(next)
	var stats := GridContainer.new()
	stats.columns = 2
	stats.add_theme_constant_override("h_separation", 16)
	stats.add_theme_constant_override("v_separation", 6)
	_ships.add_child(stats)
	for k in ["crate", "hull", "engine", "fire"]:
		var r := HBoxContainer.new()
		r.add_theme_constant_override("separation", 6)
		r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.add_child(Icon.make(k, 40))
		var bar := StatBar.new()
		bar.custom_minimum_size = Vector2(80, 22)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		r.add_child(bar)
		var v := _label(36)
		v.custom_minimum_size = Vector2(62, 0)
		v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		r.add_child(v)
		stats.add_child(r)
		_ship_bars.append(bar)
		_ship_vals.append(v)
	var buy_row := HBoxContainer.new()
	buy_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_ships.add_child(buy_row)
	_hull_b = _price_button("BuyButton", "coin")
	_hull_b.name = "BuyHull"
	_hull_b.custom_minimum_size = Vector2(300, 104)
	_hull_l = _hull_b.get_meta("label")
	_hull_icon = _hull_b.get_meta("icon")
	_hull_b.pressed.connect(func() -> void:
		if _page < _hulls.size():
			_act(func() -> void: main.buy_hull(_hulls[_page])))
	buy_row.add_child(_hull_b)
	_owned = Icon.make("check", 90)
	_owned.custom_minimum_size = Vector2(300, 104)
	buy_row.add_child(_owned)


# ---------------------------------------------------------------- layout

func _fit() -> void:
	if _body == null:
		return
	var k := Skins.zoom(self)
	_body.scale = Vector2(k, k)
	_body.position = Vector2.ZERO
	_body.size = size / k
	var wide := _body.size.x > _body.size.y * 1.05
	_arrange(wide)


func _arrange(wide: bool, force := false) -> void:
	if not _shaped:
		return # (no pages yet: build_step lays them out)
	if wide == landscape and not force:
		return
	landscape = wide
	for c in [_valance, _header, _tabs, _pages, _dock]:
		if c.get_parent() != null:
			c.get_parent().remove_child(c)
	if _box != null:
		if _side.get_parent() != null:
			_side.get_parent().remove_child(_side)
		_box.queue_free()
	_box = BoxContainer.new()
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_theme_constant_override("separation", 12)
	_frame.add_child(_box)
	if wide:
		_box.vertical = false
		_box.add_child(_pages)
		_box.add_child(_side)
		for c in [_valance, _header, _dock]:
			_side.add_child(c)
		var gap := Control.new()
		gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
		gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		gap.name = "Gap"
		_side.add_child(gap)
		_side.add_child(_tabs)
	else:
		_box.vertical = true
		# the tabs along the bottom on every page (the user, 2026-12-23: "the different shop buttons should go on the
		# bottom"), a clear gap above them so a drag that ends low doesn't land on launch
		for c in [_valance, _header, _pages, _dock]:
			_box.add_child(c)
		var gap := Control.new()
		gap.custom_minimum_size = Vector2(0, 10)
		gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		gap.name = "GapTabs"
		_box.add_child(gap)
		_box.add_child(_tabs)
	_frame.add_theme_constant_override("margin_bottom", 14 if wide else 30) # (clear of a phone's swipe bar)
	for c in _side.get_children():
		if c.name.begins_with("Gap") and not wide:
			c.queue_free()
	_grid.columns = 4 if wide else 2
	for b in _bays:
		(b["box"] as BoxContainer).vertical = wide
		(b["info"] as VBoxContainer).size_flags_vertical = Control.SIZE_SHRINK_CENTER
		for l: String in ["buy", "sell"]:
			(b[l] as Label).get_parent().alignment = BoxContainer.ALIGNMENT_CENTER if wide else BoxContainer.ALIGNMENT_BEGIN
		(b["held"] as HBoxContainer).alignment = BoxContainer.ALIGNMENT_CENTER if wide else BoxContainer.ALIGNMENT_BEGIN
		var n := (b["info"] as VBoxContainer).get_child(0) as Label
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if wide else HORIZONTAL_ALIGNMENT_LEFT


func _process(delta: float) -> void:
	_warm(delta)
	if not built():
		return
	_step_holdv()
	_step_entrance(delta)
	_step_tray()
	if not visible:
		return
	if _market.visible and _stage != null:
		var inv := _stage.get_global_transform().affine_inverse()
		for g in _bays.size():
			var spot: Control = _bays[g]["spot"]
			var r := spot.get_global_rect()
			var c := inv * r.get_center()
			var s := minf(spot.size.y, spot.size.x * 1.1)
			_stage.place(g, c, s)
	if _hold_btn != null:
		if not _hold_btn.button_pressed or _hold_btn.disabled:
			_stop_hold()
		else:
			_hold_t -= delta
			while _hold_t <= 0.0 and _hold_btn != null:
				_hold_n += 1
				_hold_t += maxf(0.03, 0.16 * pow(0.85, _hold_n))
				_act(_hold_act)
				if _hold_btn != null and _hold_btn.disabled:
					_stop_hold()


# ---------------------------------------------------------------- actions

func open(p: int) -> void:
	if not built():
		build_all() # (docked before the approach had built it all: what is left, now)
	planet = p
	_exchange.clear() # (a pending exchange is dropped on leaving; a new visit starts empty)
	var s := Skins.for_planet(p)
	if s != skin:
		set_skin(s)
	_hulls.clear()
	for h in Data.HULLS.size():
		if Data.for_sale_at(h, p) or h == main.run.kind: # (house ships only at their own system's ports)
			_hulls.append(h)
	_page = maxi(0, _hulls.find(main.run.kind))
	_shown_hull = -1
	for y: YardDesk in _yards:
		y.open_at(p)
	# a station's market only trades (afd3's rules, c9b1ac9): no shipyard or ships tabs there
	for k in [1, 2]:
		_tab_buttons[k].visible = not Data.is_station(p)
	if Data.is_station(p):
		tab = 0
	show()
	_fit()
	show_tab(tab)
	if tab == 0:
		_exchange.enter(TradeExchange.ENTER_TIME)


func set_skin(s: String) -> void:
	skin = s
	theme = Skins.theme(s) # (set before the pages are built, they enter the tree themed once)
	if _steps_done < STEPS - 1:
		return # (the pages take the rest when they are built)
	# no backdrop: the planet you landed on shows through the glass (the user, 2026-12-22: "It should be semi
	# transparent to show the planet beneath"; PortView places the camera). The empty rect still takes the taps.
	_bg.texture = Skins.tex(s, "pattern") if Skins.use_v1 else null
	_valance.visible = false # (the bazaar awning is retired with the wood: the kit has none)
	var pal := Skins.pal(s)
	_bg.modulate = pal["back"]
	_exchange.set_glow(pal["glow"])
	_hold.back = pal["bar_back"]
	_dots.col = pal["text"]
	for b in _ship_bars:
		b.col = pal["bar"]
		b.back = pal["bar_back"]
		b.mark = pal["text"]
	if main != null and main.hud != null and main.hud.popup != null:
		main.hud.popup.set_skin(s)


func show_tab(t: int) -> void:
	if not built():
		return
	if t != 0 and planet >= 0 and Data.is_station(planet):
		t = 0 # (a station only trades)
	_stop_hold()
	if t == 0 and tab != 0 and visible:
		_exchange.enter(TradeExchange.ENTER_TAB) # (a short version coming back from another tab)
	tab = t
	for i in _tab_buttons.size():
		_tab_buttons[i].set_pressed_no_signal(i == t)
	_market.visible = false # (retired: the exchange below)
	_dock.visible = false
	_exchange.visible = t == 0
	_yard.visible = false # (retired: the parts page; component levels are in the ship viewer, from its ship key)
	_parts.visible = t == 1 and _yards.is_empty()
	_ships.visible = t == 2 and _yards.is_empty()
	for i in _yards.size():
		(_yards[i] as Control).visible = t == i + 1
	if t == 0:
		_pick(clampi(picked, 0, Data.GOODS.size() - 1))
	refresh()


## Kept for callers (Main, tools): updates every number and button in place.
func rebuild() -> void:
	refresh()


func refresh() -> void:
	if not built() or main == null or main.run == null or planet < 0:
		return
	var run := main.run
	var pal := Skins.pal(skin)
	_refresh_header()
	if tab == 0:
		_exchange.refresh()
	elif tab == 1:
		_parts.band = _exchange.leave_key_rect()
		_parts.refresh()
	else:
		_refresh_ships(run, pal)


## The header plate only (planet, day, money, hold, tank): cheap, run on every pending change of the exchange.
func _refresh_header() -> void:
	if not built() or main == null or main.run == null or planet < 0:
		return
	var run := main.run
	_name.text = place_name()
	_name_row.visible = tab != 0
	_day.text = str(mini(floori(run.day), RunState.DAYS))
	var pal := Skins.pal(skin)
	var gold := run.gold
	var cargo: Array = run.cargo
	var gold_ok := true
	var space_ok := true
	var q := _exchange.deal_quote() if tab == 0 and _exchange != null else {}
	if not q.is_empty():
		# the hold as it will be if the deal is accepted; money or hold in red when short (the money itself shows what
		# you have: the deal line shows the change, and the money counts to the new sum after accept)
		gold_ok = String(q.why) != "gold"
		space_ok = String(q.why) != "space"
		cargo = _exchange.cargo_after()
	var used := 0
	for n in cargo:
		used += int(n)
	if not q.is_empty():
		used = run.capacity() - int(q.space)
	_gold.text = str(gold)
	_gold.modulate = pal["text"] if gold_ok else pal["dear"]
	_coin.modulate = Color.WHITE if gold_ok else pal["dear"]
	_hold_l.text = "%d/%d" % [used, run.capacity()]
	_hold_l.modulate = pal["text"] if space_ok else pal["dear"]
	_crate.modulate = Color.WHITE if space_ok else pal["dear"]
	_hold.set_cargo(cargo, run.capacity())
	_fuel.max_value = run.fuel_max()
	_fuel.value = run.fuel
	_fuel.modulate = Data.good_color(Data.SPICE).lightened(0.2) if run.fuel > run.fuel_max() * 0.25 else Color(1, 0.45, 0.4)
	_fuel_l.text = "%d/%d" % [floori(run.fuel + 0.001), int(run.fuel_max())]
	_fuel.visible = false
	bubble.level = run.fuel / maxf(1.0, run.fuel_max())
	bubble.low = run.fuel <= run.fuel_max() * 0.25
	if _holdv != null and _holdv.visible and _count.is_empty():
		var now := 0
		for n in run.cargo:
			now += int(n)
		_holdv.set_readouts(run.gold, gold, gold_ok, now, used, run.capacity(), run.fuel, run.fuel_max())
	_fill.visible = false # (the tank fills only from spice cards: the user, "you should have to consume spice cards to
	# fill it up"; on the trade page a spice card dropped on the tank's bubble, TradeExchange)
	_burn.visible = false


## The ship-and-hold scene (HoldView, the hold agent's) over the header and the cargo half: on the trade page,
## held upright, while docked. Laid out again whenever that area moves; the cargo cards go in its bay (card_rect).
## The header's frame and readout rows hide while it shows (it reads money, hold and tank out on its own strip);
## the tank's fill key stays.
func _holdv_on() -> bool:
	return HOLD_SCENE and visible and tab == 0 and not landscape and main != null and main.state == Main.S.PORT and planet >= 0 \
			and not Skins.use_v1


func _step_holdv() -> void:
	var on := _holdv_on()
	if on and _holdv == null:
		_holdv = load("res://scripts/ui/hold_view.gd").new()
		_holdv.setup(main)
		main.hud.add_child(_holdv.overlay)
		_holdv.visible = false
	if _holdv == null:
		return
	if _holdv.visible != on:
		_holdv.visible = on
		_holdv.overlay.visible = on
		_holdv_area = Rect2()
		_header.self_modulate.a = 0.0 if on else 1.0
		_header.custom_minimum_size.y = HOLD_STRIP if on else 0.0 # (room for the ship's readout strip over the bay)
		for c in _readouts:
			c.visible = not on
		if not on:
			_exchange.set_bay(Rect2())
		_refresh_header()
	if not on:
		return
	_holdv.set_hull(main.run.kind)
	var area := _canvas_rect(_header).merge(_canvas_rect(_exchange.hold_area()))
	if not area.is_equal_approx(_holdv_area):
		_holdv_area = area
		_holdv.layout(area)
		_exchange.set_bay(_holdv.card_rect())
	_holdv.set_hangers(_exchange.hanger_xs())


## The port's part of the entrance (TradeExchange plays the rest and keeps the time): the ship gliding in with its
## doors opening (0-0.45) and the tabs rising last (0.8-1); and the money counting after a deal.
func _step_entrance(delta: float) -> void:
	# (with the 3D desk the tabs are see-through and only say where its foot lies held sideways: at rest, so the foot rises
	# with the rest of the desk instead of a second after it)
	var k := _exchange.phase(0.8, 1.0) if tab == 0 and not has_node("DeskHook") else 1.0
	if _tabs.position != _tabs_set:
		_tabs_home = _tabs.position # (laid out afresh by its box)
	var e := 1.0 - pow(1.0 - k, 3.0)
	_tabs.position = _tabs_home + Vector2(0, (1.0 - e) * 160.0)
	_tabs.modulate.a = k
	_tabs_set = _tabs.position
	if k > 0.0 and k < 1.0 and _exchange.entering():
		_exchange._cue("tabs")
	if _holdv != null and _holdv.visible:
		var g := _exchange.phase(0.0, 0.4)
		_holdv.position = Vector3(0, (1.0 - (1.0 - pow(1.0 - g, 3.0))) * 14.0, 0)
		_holdv.set_open(_exchange.phase(0.15, 0.45))
		if g > 0.0 and _exchange.entering():
			_exchange._cue("doors")
	if not _count.is_empty():
		_count[2] = float(_count[2]) + delta / COUNT_TIME
		var t := clampf(_count[2], 0.0, 1.0)
		var v := roundi(lerpf(float(_count[0]), float(_count[1]), 1.0 - pow(1.0 - t, 2.0)))
		var r := main.run
		var used := r.capacity() - r.space()
		if _holdv != null and _holdv.visible:
			_holdv.set_readouts(v, v, true, used, used, r.capacity(), r.fuel, r.fuel_max())
		else:
			_gold.text = str(v)
		if t >= 1.0:
			_count.clear()
			_refresh_header()


## The cargo tray (TradeExchange._Tray) takes the header as its upper rim on the trade page held upright: the header's
## own frame hides, the tray is drawn round it, and in the entrance it slides down with the tray. On the other pages
## the leave key stands where the trade page's deny/leave key is.
var _header_dy := 0.0
var _r2: HBoxContainer # money, hold and day
var _r3: HBoxContainer # the tank
var _slim := false


## On the trade page the header is the tray's rim: one slim line (money, hold count, day, tank), no hold bar (the
## lamps on the tray's lip count the places), so the cards get the height. Elsewhere the two rows as before.
func _set_slim(on: bool) -> void:
	if on == _slim or _r2 == null:
		return
	_slim = on
	var from := _r3 if on else _r2
	var to := _r2 if on else _r3
	var moving: Array = []
	for c in from.get_children():
		if not on and c.get_index() < _r2.get_children().find(_day) + 1:
			continue
		moving.append(c)
	for c: Node in moving:
		from.remove_child(c)
		to.add_child(c)
	_r3.visible = not on
	_hold.visible = not on
	# one slim row between the sets and sort keys (the coordinator, 2026-12-23, for the user's "Way too much wasted
	# space right here"): money, then the tank; the hold's count is the lamps on the tray's lip, the day goes
	for c: Control in [_crate, _hold_l, _day, _r2.get_child(_day.get_index() - 1) as Control]:
		c.visible = not on
	_r2.alignment = BoxContainer.ALIGNMENT_CENTER if on else BoxContainer.ALIGNMENT_BEGIN
	_r2.add_theme_constant_override("separation", 14 if on else 8)
	_fuel.custom_minimum_size.x = 70.0 if on else 120.0
	_fill.custom_minimum_size.x = 150.0 if on else 190.0


func _step_tray() -> void:
	var on: bool = visible and tab == 0 and not landscape and planet >= 0 and _exchange.is_visible_in_tree() \
			and not Skins.use_v1 and (_holdv == null or not _holdv.visible)
	if _header.position != _header_set:
		_header_home = _header.position # (laid out afresh by its box)
		_header_dy = 0.0
	_set_slim(on)
	_header_under(on and _exchange.flip())
	# under the hand its frame is the tray's: no padding of its own (the planet's cards get the height)
	# (its own plate lets taps through there: the sets and sort keys stand at its ends)
	# (with the 3D desk on, the header is never shown (DeskHook): it takes no taps, or sideways it lay over the shipyard's ship key)
	_header.mouse_filter = Control.MOUSE_FILTER_IGNORE if (on and _exchange.flip()) or has_node("DeskHook") else Control.MOUSE_FILTER_STOP
	if on and _exchange.flip():
		if not _header.has_theme_stylebox_override("panel"):
			var sb := StyleBoxEmpty.new() # (room at each end for the sets and sort keys, TradeExchange.KEY_ROW)
			sb.content_margin_left = 20.0 + TradeExchange.KEY_ROW
			sb.content_margin_right = 20.0 + TradeExchange.KEY_ROW
			sb.content_margin_top = 4.0
			sb.content_margin_bottom = 6.0
			_header.add_theme_stylebox_override("panel", sb)
	elif _header.has_theme_stylebox_override("panel"):
		_header.remove_theme_stylebox_override("panel")
	if on:
		var k := _exchange.tray_k()
		_header_dy = (1.0 - k) * _exchange.tray_from()
		_header.self_modulate.a = 0.0
		_header.modulate.a = minf(1.0, k * 2.0)
		var r := _header.get_global_rect()
		var lift := (_header.position.y - _header_home.y) * _body.scale.y
		r.position.y -= lift
		_exchange.set_rim(r, (_r2.get_global_rect().position.y if _exchange.flip() else _r2.get_global_rect().end.y) - lift)
	else:
		_header_dy = 0.0
		_header.self_modulate.a = 1.0
		_header.modulate.a = 1.0
		_exchange.set_rim(Rect2())
	_header.position = _header_home + Vector2(0, _header_dy)
	_header_set = _header.position
	if _leave_b != null:
		var show := visible and tab != 0 and planet >= 0 and main != null and main.state == Main.S.PORT
		_leave_b.visible = show
		if show:
			var r := _exchange.leave_key_rect()
			if landscape: # (sideways the deny key stands mid-screen, over the ship's view: here above the tabs instead)
				var tr := _tabs.get_global_rect()
				var sz := Vector2(96, 96) * _body.scale
				r = Rect2(Vector2(tr.position.x, tr.position.y - sz.y - 12.0 * _body.scale.y), sz)
			elif r.size.x < 8.0:
				r = Rect2(Vector2(20, _tabs.get_global_rect().position.y - 120.0), Vector2(96, 96) * _body.scale)
			_leave_b.position = r.position
			_leave_b.size = r.size


## With the planet on top (TradeExchange.flip) the header is the tray's lower rim: just over the tabs, under the page.
func _header_under(on: bool) -> void:
	if landscape or _header.get_parent() != _box:
		return
	var at := _pages.get_index() + (1 if on else -1)
	if on and _dock.get_parent() == _box:
		at = maxi(at, _dock.get_index())
	if (_header.get_index() > _pages.get_index()) == on:
		return
	_box.move_child(_header, clampi(at if on else _pages.get_index(), 0, _box.get_child_count() - 1))
	_header_set = Vector2(-1e9, -1e9) # (its home is read afresh)


static func _canvas_rect(c: Control) -> Rect2:
	var t := c.get_global_transform_with_canvas()
	return Rect2(t * Vector2.ZERO, t.basis_xform(c.size))


## The name of where you are docked. Stations have no names of their own yet (Lanes outposts), so a capital's
## station shows its planet's; give the station's here when they get one.
func place_name() -> String:
	return Data.planet_name(planet)


func _refresh_ships(run: RunState, pal: Dictionary) -> void:
	if _hulls.is_empty():
		return
	_page = clampi(_page, 0, _hulls.size() - 1)
	var h := _hulls[_page]
	if h != _shown_hull:
		var from := 0 if _shown_hull < 0 else (1 if _hulls.find(_shown_hull) < _page else -1)
		_ship_stage.set_ship(Models.hull_ship(h), from)
		_shown_hull = h
	_ship_name.text = String(Data.HULLS[h]["name"])
	_dots.count = _hulls.size()
	_dots.at = _page
	_dots.queue_redraw()
	var lv: Dictionary = run.levels
	var mine := run.kind
	var rows := [
		[Data.hull_stat(h, "hold") + 15 * int(lv["hold"]), Data.hull_stat(mine, "hold") + 15 * int(lv["hold"]), 150.0],
		[Data.hull_stat(h, "hull") * RunState.SHIELD_PER_HULL + RunState.SHIELD_STEP * int(lv.get("shield", 0)), Data.hull_stat(mine, "hull") * RunState.SHIELD_PER_HULL + RunState.SHIELD_STEP * int(lv.get("shield", 0)), 360.0 * RunState.SHIELD_PER_HULL], # (the shield: no hull any more)
		[Data.hull_stat(h, "speed") + 9 * int(lv["engine"]), Data.hull_stat(mine, "speed") + 9 * int(lv["engine"]), 94.0],
		[Data.hull_stat(h, "guns") + 6 * int(lv["guns"]), Data.hull_stat(mine, "guns") + 6 * int(lv["guns"]), 42.0],
	]
	for i in rows.size():
		var v: int = rows[i][0]
		var m: int = rows[i][1]
		_ship_bars[i].value = v / float(rows[i][2])
		_ship_bars[i].mine = m / float(rows[i][2])
		_ship_bars[i].queue_redraw()
		_ship_vals[i].text = str(v)
		_ship_vals[i].modulate = pal["cheap"] if v > m else (pal["dear"] if v < m else Color.WHITE)
	_owned.visible = h == mine
	_hull_b.visible = h != mine
	if h != mine:
		if run.cargo_count() > run.hull_capacity(h):
			_hull_icon.set_kind("crate", pal["dear"])
			_hull_l.text = str(run.hull_capacity(h))
			_hull_l.modulate = pal["dear"]
			_hull_b.disabled = true
		else:
			_hull_icon.set_kind("coin", Icon.GOLD)
			_hull_l.text = str(run.hull_cost(h))
			_hull_l.modulate = Color.WHITE
			_hull_b.disabled = not run.can_change_hull(h)


## What selling one of good g here brings: the price after the sale's own step down (RunState.sell).
func sell_price(g: int) -> int:
	var run := main.run
	var f: float = run.factors[planet][g]
	run.factors[planet][g] = f / RunState.STEP
	var p := run.price(planet, g)
	run.factors[planet][g] = f
	return p


func _pick(g: int) -> void:
	picked = g
	_stop_hold()
	for i in _bays.size():
		(_bays[i]["button"] as Button).set_pressed_no_signal(i == g)
	refresh()


func _act(f: Callable) -> void:
	f.call()
	refresh()


func _start_hold(b: Button, f: Callable) -> void:
	if b.disabled:
		return
	_hold_btn = b
	_hold_act = f
	_hold_n = 0
	_hold_t = REPEAT_FIRST
	_act(f)


func _stop_hold() -> void:
	_hold_btn = null


func _turn_page(d: int) -> void:
	if _hulls.is_empty():
		return
	_page = (_page + d + _hulls.size()) % _hulls.size()
	refresh()


## Ships page: a sideways drag across the ship's view steps one hull on or back (one per drag).
func _swipe_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		_swiping = e.pressed
		_swipe_from = e.position
	elif e is InputEventMouseMotion and _swiping:
		var dx: float = e.position.x - _swipe_from.x
		if absf(dx) > SWIPE:
			_turn_page(-1 if dx > 0 else 1)
			_swiping = false


# ---------------------------------------------------------------- small drawn parts

## The hold as one bar: a block of each good's colour for what you carry, empty space after it.
class HoldBar extends Control:
	var back := Color(0.2, 0.12, 0.07)
	var _cargo: Array = []
	var _cap := 1

	func set_cargo(cargo: Array, cap: int) -> void:
		_cargo = cargo.duplicate()
		_cap = maxi(1, cap)
		queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, back)
		var x := 0.0
		var unit := size.x / _cap
		for g in _cargo.size():
			var n: int = _cargo[g]
			if n <= 0:
				continue
			var w := unit * n
			var c := Data.good_color(g)
			draw_rect(Rect2(x, 0, w, size.y), c)
			draw_rect(Rect2(x, 0, w, size.y * 0.3), c.lightened(0.3))
			x += w
		if _cap <= 60:
			for i in range(1, _cap):
				draw_line(Vector2(i * unit, 0), Vector2(i * unit, size.y), Color(0, 0, 0, 0.35), 1.5)
		draw_rect(r, Color(0, 0, 0, 0.6), false, 2.0)


## A stat bar: this hull's value filled, a tick where your own ship stands.
class StatBar extends Control:
	var value := 0.0
	var mine := 0.0
	var col := Color(1.0, 0.7, 0.3)
	var back := Color(0.2, 0.12, 0.07)
	var mark := Color.WHITE

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), back)
		draw_rect(Rect2(0, 0, size.x * clampf(value, 0.03, 1.0), size.y), col)
		var x := size.x * clampf(mine, 0.0, 1.0)
		draw_rect(Rect2(x - 2, -4, 4, size.y + 8), mark)


## Page dots under the ship's name.
class Dots extends Control:
	var count := 1
	var at := 0
	var col := Color.WHITE

	func _draw() -> void:
		var gap := 26.0
		var x0 := size.x * 0.5 - gap * (count - 1) * 0.5
		for i in count:
			draw_circle(Vector2(x0 + gap * i, size.y * 0.5), 8.0 if i == at else 5.0, col if i == at else Color(col, 0.4))
