class_name DeskHook
extends Node
## The 3D trade desk (scripts/ui/trade_desk.gd, a8452's TradeDesk) hooked into the port in place of the trade page's
## tray, lip, strip keys, header and tabs. Behind a switch (`DeskHook.ON`, or `-- --desk` on any run), built off
## while the desk's look was finished and ON since 2026-12-23 (the coordinator: for the release after the one frozen
## at b5ddf82). `-- --no-desk` gives the old page. PortUI makes one in _ready when it is on; nothing else changes then.
## What it does each frame: lays the desk out (upright as modelled, the tray's arch over the hand's tray; sideways the
## tray behind the hand and the foot under the side column), stands the hand's feet on the desk's lip
## (TradeExchange.feet_lift), puts the deal row's keys where the old ones are, lights the open page's key, shows the
## money and the hold. The old pieces stay built, see-through and deaf, so turning the switch off gives the old page.
## Touch: the desk takes none of its own; this asks `key_at` on a touch's press and acts on its release over the same
## key (pages, leave, accept, sets, sort). The spice globe: a spice card dragged onto it dissolves into the tank
## (TradeExchange.drop_globe), a tap on it opens burning (pick a spice card, confirm).

static var ON := true

var port: PortUI
var ex: TradeExchange
var desk: TradeDesk
var _down := "" # the key held
var _down_id := -1
var _down_at := Vector2.ZERO # (viewport) where the held key was pressed
var _skin := "?"
var _lift_k := 0 # frames the hand's lift has been settling
var _marks := {} # "KeySets" / "KeySort" -> the old keys' own marks drawn on the desk's round keys (it has no symbol for them)
var _sig: Array = [] # what the last layout was laid from (laid again only when it changes: laying each frame cost ~4.5 ms)


static func wanted() -> bool:
	var args := OS.get_cmdline_user_args()
	return (ON or args.has("--desk")) and not args.has("--no-desk")


func _init(p: PortUI) -> void:
	name = "DeskHook"
	port = p
	ex = p._exchange


func _ready() -> void:
	desk = TradeDesk.new()
	desk.main = port.main
	port.add_child.call_deferred(desk)
	port.move_child.call_deferred(desk, 1) # (over the see-through backdrop, under the pages: the cards stand on it)
	ex.drop_globe = desk.bubble
	ex.desk_on = true # (the line over the desk, the crest under it)
	for k in ["KeySets", "KeySort"]:
		var m: Control = DeskMedal.make("sets" if k == "KeySets" else "sort") # (the medallions of the user's approved picture: the key's face)
		m.name = "Mark" + k
		desk.add_child(m)
		_marks[k] = m


func _old() -> Array:
	var out: Array = [port._tabs, port._header, port._leave_b, ex._tray, ex._lip, ex._sets_b, ex._sort_b, ex._clear_b, ex._ok_b]
	return out.filter(func(c) -> bool: return c != null)


func _deaf(c: Node) -> void:
	if c is Control:
		(c as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for ch in c.get_children():
		_deaf(ch)


func _process(_delta: float) -> void:
	if desk == null or not desk.is_inside_tree():
		return
	desk.visible = port.visible
	if not port.visible or port.main == null or port.main.run == null:
		return
	for c: CanvasItem in _old():
		c.modulate.a = 0.0
		if not c.has_meta(&"desk_deaf") or int(c.get_meta(&"desk_deaf")) != c.get_child_count():
			c.set_meta(&"desk_deaf", c.get_child_count())
			_deaf(c)
	if port.skin != _skin:
		_skin = port.skin
		desk.set_skin(_skin if _skin != "" else "desert")
	var run := port.main.run
	if desk.page != port.tab or _sig.is_empty():
		desk.set_page(port.tab) # (only on a change: it redraws the desk)
	desk.set_money(run.gold)
	desk.set_deal(int(ex._q.get("net", 0)) if ex.any() and not ex._q.is_empty() else 0)
	desk.set_hold(run.hand.size(), run.capacity())
	desk.accept_lit(_live("KeyAccept")) # (lit whenever a deal can be made)
	_lay()
	for k in ["KeyYard", "KeyShips"]: # (a station only trades: those keys stay, dark and bare)
		desk.key_bare(k, _station())
	for k in ["KeySets", "KeySort"]: # (the lip's round keys serve the trade page only: dark and bare elsewhere)
		desk.key_bare(k, port.tab != 0)
	_place_marks()
	_coin_aside()


## Sideways on the shipyard and ships pages the tray (and its crest) is off the screen: the crest's coin and money
## stand over the foot, beside the globe, so your money stays in sight.
func _coin_aside() -> void:
	var vsz := desk.get_viewport().get_visible_rect().size
	if vsz.x <= vsz.y or port.tab == 0 or desk._wide_rects.size() < 2:
		return
	var fr: Rect2 = desk._wide_rects[1]
	var gr := fr.size.x * 0.06
	var mid := Vector2(fr.get_center().x, fr.position.y - gr * 1.1)
	var cs := Vector2.ONE * gr * TradeDesk.COIN_K * 2.0
	desk._coin.size = cs
	desk._coin.position = mid - Vector2(gr * 2.2, 0.0) - cs * 0.5
	var fs := maxi(10, roundi(gr * TradeDesk.MONEY_FONT))
	if desk._money_l.font_size != fs or desk._money_l.size.x != gr * 4.0:
		desk._money_l.font_size = fs
		desk._money_l.size = Vector2(gr * 4.0, gr * 1.4)
		desk._money_l.queue_redraw()
	desk._money_l.position = mid + Vector2(-gr * 1.0, -gr * 0.7)


## The sets and sort keys' marks on the desk's round keys: trade page only, lit while the sets list is open / the hand
## is sorted by faction.
func _place_marks() -> void:
	for k: String in _marks:
		var m: Control = _marks[k]
		var at := desk.symbol_at(k)
		m.visible = port.tab == 0 and at.is_finite() and ex.is_visible_in_tree()
		if not m.visible:
			continue
		var sz := desk.medal_side(k) * Vector2.ONE
		var sunk := Vector2(0.0, 0.04 * desk._key_u(k)) if _down == k else Vector2.ZERO
		if m.size != sz:
			m.size = sz
		m.position = at - sz * 0.5 + sunk
		var lit: bool = ex._sets_panel.visible if k == "KeySets" else ex.sort_by_suit
		m.modulate = Color(1.15, 1.15, 1.15) if lit else Color(0.85, 0.85, 0.85)
		m.self_modulate = Color(0.82, 0.82, 0.82) if _down == k else Color.WHITE


func _lay() -> void:
	var inv := desk.get_global_transform().affine_inverse()
	var vsz := desk.get_viewport().get_visible_rect().size
	var trading := port.tab == 0 and ex.is_visible_in_tree()
	var lv := port._leave_b
	var sig: Array = [vsz, trading, inv, ex._hold.get_global_rect(), ex._tray.get_global_rect(), ex._strip_row.get_global_rect(), port._header.get_global_rect(),
		port._tabs.get_global_rect(), ex._clear_b.get_global_rect(), ex._ok_b.get_global_rect(), lv.get_global_rect() if lv != null else Rect2(),
		lv != null and lv.is_visible_in_tree(), port._body.scale, ex._feet, ex.feet_lift, ex.flip(), _yard().keys_at() if _yard() != null else []]
	if sig == _sig and desk.lay_ok and (_lift_k == 0 or _lift_k >= 8): # (settled, or given up settling; the desk refused a layout not real yet: again)
		return
	_sig = sig
	if vsz.x > vsz.y: # (the tray behind the hand on the trade page; off the screen on the others)
		var hold := ex._hold.get_global_rect()
		var tr := Rect2(inv * hold.position, inv * hold.end - inv * hold.position) if trading else Rect2(-9999.0, -9999.0, 100.0, 100.0)
		if _yard() != null: # (the shipyard and ships pages: the tray their column on the left)
			var wt: Rect2 = _yard().wide_tray()
			tr = Rect2(inv * wt.position, inv * wt.end - inv * wt.position)
		var hr := port._header.get_global_rect()
		var tb := port._tabs.get_global_rect()
		var fx0 := (inv * hr.position).x
		var fx1 := (inv * hr.end).x
		var fy1 := (inv * tb.end).y
		var fr := Rect2(fx0, fy1 - (fx1 - fx0) * 0.3, fx1 - fx0, (fx1 - fx0) * 0.3)
		desk.lay_wide(tr, fr)
		var m := vsz.y * 0.09 # (the crest whole on the screen, its ring's bulge too: the tray's top comes down)
		if (trading or _yard() != null) and desk.top_y() < (inv * Vector2.ZERO).y + m:
			var dn := (inv * Vector2.ZERO).y + m - desk.top_y()
			desk.lay_wide(Rect2(tr.position + Vector2(0.0, dn), tr.size - Vector2(0.0, dn)), fr)
	elif trading: # (the crest's top just under the line's row)
		desk.lay_portrait(0.0)
		var rb := (inv * ex._strip_row.get_global_rect().end).y + 2.0
		desk.lay_portrait(maxf(0.0, desk.top_y() - rb))
	else:
		desk.lay_portrait(0.0)
	var u: float = 100.0 * port._body.scale.x if vsz.x > vsz.y else 0.0
	if trading:
		desk.place(inv * ex._clear_b.get_global_rect().get_center(), inv * ex._ok_b.get_global_rect().get_center(), u)
		_stand_hand()
	elif _yard() != null: # (the shipyard and ships pages: leave and accept at their deal line's ends)
		var ka: Array = _yard().keys_at()
		desk.place(inv * (ka[0] as Vector2), inv * (ka[1] as Vector2), u)
	else:
		desk.place(inv * lv.get_global_rect().get_center() if lv != null and lv.is_visible_in_tree() else Vector2.INF,
			Vector2.INF, u)


## The hand's feet onto the desk's lip (upright; the page lays the hand, so it is told the lift and lays again).
func _stand_hand() -> void:
	if not ex.flip():
		return
	var xf := ex._hold.get_global_transform()
	var lip := desk.get_global_transform() * Vector2(0.0, desk.lip_y())
	var feet := xf * Vector2(0.0, ex._feet)
	var d := (feet.y - lip.y) / maxf(xf.get_scale().y, 0.001)
	if absf(d) > 0.5 and _lift_k < 8:
		_lift_k += 1
		ex.feet_lift = clampf(ex.feet_lift + d, -60.0, 400.0) # (down too: on taller screens the lip sits under the feet)
		ex._lay_hand()
	elif absf(d) <= 0.5:
		_lift_k = 0


func _input(e: InputEvent) -> void:
	if desk == null or not port.is_visible_in_tree() or not e is InputEventScreenTouch:
		return # (touches only: the project makes touches from the mouse, so one tap is one press)
	if port.main.hud != null and port.main.hud.viewer != null and port.main.hud.viewer.visible:
		return # (the ship viewer is over the desk: its keys take the taps)
	var t := e as InputEventScreenTouch
	var at := desk.get_global_transform_with_canvas().affine_inverse() * t.position
	if t.pressed:
		var k := desk.key_at(at)
		if (k == "" or k == "KeyTrade") and port.tab == 0 and _on_globe(at): # (the globe stands on the trade key's hump)
			ex.burn_mode(true)
			desk.get_viewport().set_input_as_handled()
			return
		if (k == "KeyYard" or k == "KeyShips") and _station():
			Sound.play("refused", -8.0) # (a soft no: a station has no shipyard)
			desk.get_viewport().set_input_as_handled()
			return
		if k == "KeyAccept" and port.tab == 0 and ex._ok_b.disabled and ex.any():
			Sound.play("refused") # (a deal lies on the line and can't be made: the dark key takes no press, so nothing else would say so)
		if k == "KeyAccept" and port.tab == 0 and ex._ok_b.disabled and String(ex._q.get("why", "")) == "here":
			ex._here_at = Time.get_ticks_msec() # (the shut seal shows why again, as the old one did)
			desk.get_viewport().set_input_as_handled()
			return
		if k == "" or not _live(k):
			return
		_down = k
		_down_id = t.index
		_down_at = t.position
		desk.press(k)
		desk.get_viewport().set_input_as_handled()
	elif t.index == _down_id and _down != "":
		var k := _down
		_down = ""
		_down_id = -1
		desk.press("")
		desk.get_viewport().set_input_as_handled()
		if desk.key_at(at) == k or t.position.distance_to(_down_at) < 24.0: # (a tap stays a tap if the desk moved under it: a page's entrance)
			_act(k)


## Docked at a station's market (only trading there: afd3's rules).
## The shipyard or ships page shown (YardDesk), or null.
func _yard() -> YardDesk:
	if port.tab < 1 or port._yards.size() < port.tab:
		return null
	var y: YardDesk = port._yards[port.tab - 1]
	return y if y.visible and y.built() else null


func _station() -> bool:
	return port.planet >= 0 and Data.is_station(port.planet)


func _on_globe(at: Vector2) -> bool:
	var b := desk.bubble
	return b != null and b.visible and at.distance_to(b.centre) <= b.radius * 1.2


## Whether a key does anything now (the deal keys only on the trade page, as the old ones).
func _live(k: String) -> bool:
	match k:
		"KeyAccept":
			if port.tab != 0:
				return _yard() != null and _yard().can_accept()
			return not ex._ok_b.disabled
		"KeySets", "KeySort":
			return port.tab == 0
		"KeyLeave":
			return true
	return k in TradeDesk.PAGE_KEYS


func _act(k: String) -> void:
	var page := TradeDesk.PAGE_KEYS.find(k)
	if page >= 0:
		if page != port.tab:
			port.show_tab(page)
		return
	match k:
		"KeyLeave":
			if port.tab == 0:
				ex._clear_b.pressed.emit()
			elif _yard() != null and _yard().leave():
				pass # (a pick dropped first)
			elif port._leave_b != null:
				port._leave_b.pressed.emit()
		"KeyAccept":
			if port.tab != 0 and _yard() != null:
				_yard().accept()
			else:
				ex._ok_b.pressed.emit()
		"KeySets":
			ex.show_sets(true)
		"KeySort":
			ex._sort_b.pressed.emit()
