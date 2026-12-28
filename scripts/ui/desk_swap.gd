class_name DeskSwap
extends Node
## The change of desk (the user's yes, 2026-12-28: the flight desk sinks away as the trade desk rises, about half a
## second in all; before, one was swapped for the other in a single frame). `k` runs 0 (the flight desk in place) to 1 (the
## trade desk in place): docking forward (`to_port`), leaving the same backwards (`to_flight`), then what it was given to do.
## Nothing is drawn afresh for it: both desks are pictures already, only moved. The sinking desk is held still (no
## steps, no glass drawn); rising, it steps so its glass and numbers are right when it arrives. The rest of the flight layer
## (markers, notes) is left out of the drawing meanwhile and the notice projector slides off the top with the desk.
## Presses are swallowed while it runs, so none reaches a desk on its way. Whatever shows another screen (Hud._hide_all)
## ends it at once with everything in its place. Last under the Hud, so it hears presses first. Numbers Claude's.

const TIME := 0.5 # s, either way
const SINK := Vector2(0.0, 0.6) # the flight desk's share of k, down
const RISE := Vector2(0.24, 1.0) # the trade desk's, up: they overlap
const STEP_MAX := 1.0 / 15.0 # s: the longest step a frame takes, so the frame the port opens in does not eat the move

var hud: Hud
var k := 0.0
var _dir := 0 # 1 to the port, -1 to flight, 0 still
var _wait := 0.0
var _then := Callable()


func _init(h: Hud) -> void:
	name = "DeskSwap"
	hud = h
	process_priority = -1 # (before the pages, so the cards and their models are placed by where the desk is this frame)


func busy() -> bool:
	return _dir != 0


## The trade desk, or null while the port has none (not built yet, or --no-desk).
func desk() -> TradeDesk:
	var hook := hud.port.get_node_or_null("DeskHook") as DeskHook
	return hook.desk if hook != null else null


## The flight desk is on the screen, so docking has something to change from.
func ready_to_dock() -> bool:
	return hud.console != null and hud.console.is_visible_in_tree() and not hud.main.bot


## Call with the port just opened (and the flight layer hidden).
func to_port() -> void:
	if desk() == null:
		return
	_begin(1, 0.0)
	hud.console.set_process(false)
	hud.console.screen.render_target_update_mode = SubViewport.UPDATE_DISABLED


## Plays it backwards after `wait` s, then calls `then` (undock). False if it can't: the caller goes on without.
func to_flight(wait: float, then: Callable) -> bool:
	if busy() or desk() == null or not hud.port.visible or hud.main.bot:
		return false
	_begin(-1, wait)
	_then = then
	return true


func _begin(dir: int, wait: float) -> void:
	_dir = dir
	_wait = wait
	k = 0.0 if dir > 0 else 1.0
	hud.console.release()
	hud.console.set_process_input(false)
	for c in hud.flight.get_children():
		if c != hud.console and not c is NoticeProjector and c is CanvasItem:
			(c as CanvasItem).visibility_layer = 0
			c.process_mode = Node.PROCESS_MODE_DISABLED
	_place()
	hud.flight.visible = true


func _process(delta: float) -> void:
	if _dir == 0:
		return
	var d := minf(delta, STEP_MAX)
	if _wait > 0.0:
		_wait -= d
	else:
		k = clampf(k + _dir * d / TIME, 0.0, 1.0)
	_place()
	if (_dir > 0 and k >= 1.0) or (_dir < 0 and k <= 0.0):
		var then := _then
		var hide := _dir > 0
		stop()
		if hide:
			hud.flight.hide()
		if then.is_valid():
			then.call()


## Ends it where it is: both desks in their places, all as if it had never run (the caller shows or hides the layers).
func stop() -> void:
	if _dir == 0:
		return
	var docked := _dir > 0
	_dir = 0
	_then = Callable()
	k = 0.0
	hud.console.position.y = 0.0
	hud.console.set_process(true)
	hud.console.set_process_input(true)
	if docked:
		hud.console.settle()
	for c in hud.flight.get_children():
		if c is NoticeProjector:
			(c as Control).position.y = 0.0
		elif c != hud.console and c is CanvasItem:
			(c as CanvasItem).visibility_layer = 1
			c.process_mode = Node.PROCESS_MODE_INHERIT
	if desk() != null:
		desk().set_drop(0.0)
	if hud.port._exchange != null:
		hud.port._exchange.desk_drop = 0.0
	if hud.port._pages != null:
		hud.port._pages.modulate.a = 1.0


func _place() -> void:
	var s := clampf((k - SINK.x) / (SINK.y - SINK.x), 0.0, 1.0)
	s = s * s * (1.6 - 0.6 * s) # (away gathering pace)
	var con := hud.console
	con.position.y = con.tall() * s
	for c in hud.flight.get_children():
		if c is NoticeProjector:
			(c as Control).position.y = -(c as NoticeProjector).foot() * s
	var r := 1.0 - pow(1.0 - clampf((k - RISE.x) / (RISE.y - RISE.x), 0.0, 1.0), 3.0) # (in, coming to rest)
	var d := desk()
	if d == null:
		return
	# (all its height down until it starts: a station's page takes a few frames to settle, and its deal keys peeked up, sank and rose)
	d.set_drop(d.size.y if r <= 0.0 else (d.size.y - d.highest()) * (1.0 - r))
	hud.port._exchange.desk_drop = d.drop
	hud.port._pages.modulate.a = 1.0 if hud.port.tab == 0 else clampf((r - 0.8) / 0.2, 0.0, 1.0) # (the shipyard and ships pages have no entrance of their own: they fade in on the desk as it comes to rest)


func _input(e: InputEvent) -> void:
	if _dir != 0 and e.is_pressed() and (e is InputEventScreenTouch or e is InputEventMouseButton or e is InputEventKey):
		get_viewport().set_input_as_handled()
