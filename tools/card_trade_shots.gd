extends SceneTree
## The card trade screen: stills of hands of several sizes in the cargo tray, a set lit up, the hint marks, and a clip of
## the deal's value building (frames into <out>/build/).
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x844 -s res://tools/card_trade_shots.gd -- --out=<dir> [--hands=7,9] [--build] [--time] [--touch]
## --touch: a fake-finger run over every control (take, deal, pull, deny, sort, sets, a letter, accept, the parts page's
## sell, the leave key); prints TOUCH lines and "TOUCH fails N". With the 3D trade desk on (`-- --desk`, or DeskHook.ON)
## the keys are the desk's (leave/clear, accept, sets, sort, the three page keys) and the spice goes into its globe;
## the run also walks all three pages and back by the desk's page keys.

var out := "user://card_trade_shots"
var hands := [8]
var tables := [-1] # --tables=3,6: the planet's table cut or filled to these sizes for the hand stills
var build := false
var timing := false
var touch := false
var fails := 0
var clip := false # --clip: 5 s of fake thumbs (three sold, two bought, one sent back, sealed), frames into <out>/clip at 30 fps (run with --fixed-fps 30)
var quick := false # --quick: only the hand stills (and a HEIGHTS line per still)
var want := false # --want: a Nacre port wanting a rank and one wanting a faction's cards, a hand that earns it, the line open
var pending := false # --pending: stills of cards lying across the line (1, 3, 5 sold; 2 bought; 5 sold and 2 bought)
var main: Main
var port: PortUI
var ex: TradeExchange


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--tables="):
			tables = Array(a.substr(9).split(",")).map(func(s: String) -> int: return int(s))
		elif a.begins_with("--hands="):
			hands = Array(a.substr(8).split(",")).map(func(s: String) -> int: return int(s))
		elif a == "--build":
			build = true
		elif a == "--time":
			timing = true
		elif a == "--touch":
			touch = true
		elif a == "--clip":
			clip = true
		elif a == "--quick":
			quick = true
		elif a == "--want":
			want = true
			quick = false
		elif a == "--pending":
			pending = true
	DirAccess.make_dir_recursive_absolute(out + "/build")
	_run()


func _touch(at: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = 0
	e.position = root.get_final_transform() * at
	e.pressed = pressed
	Input.parse_input_event(e)


func _drag(at: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = 0
	e.position = root.get_final_transform() * at
	Input.parse_input_event(e)


func _tap(a: Vector2) -> void:
	_touch(a, true)
	await _frames(2)
	_touch(a, false)
	await _frames(4)


func _pull(a: Vector2, b: Vector2, steps := 10) -> void:
	_touch(a, true)
	await _frames(2)
	for k in steps:
		_drag(a.lerp(b, (k + 1.0) / steps))
		await _frames(1)
	_touch(b, false)
	await _frames(4)


func _mid(c: Control) -> Vector2:
	return c.get_global_rect().get_center()


## The 3D trade desk if DeskHook put one in (else null).
func _desk() -> TradeDesk:
	return port.get_node_or_null("TradeDesk") as TradeDesk


## Where to tap for a key: the desk's key k when the desk is on, else the old control's middle.
func _key(old: Control, k: String) -> Vector2:
	var d := _desk()
	if d == null:
		return _mid(old)
	return d.get_global_transform_with_canvas() * d.symbol_at(k)


## Shows page i: by the desk's page key when the desk is on.
func _page(i: int) -> void:
	if _desk() == null:
		port.show_tab(i)
		await _frames(10)
		return
	await _tap(_key(null, TradeDesk.PAGE_KEYS[i]))
	await _frames(10)
	var d := _desk()
	_check("desk page key %d" % i, port.tab == i, "tab %d key there %s" % [port.tab, d.key_at(d.symbol_at(TradeDesk.PAGE_KEYS[i]))])


## What the GUI would hand a touch at a to (for a failed check).
func _under(a: Vector2) -> String:
	var m := InputEventMouseMotion.new()
	m.position = root.get_final_transform() * a
	Input.parse_input_event(m)
	await _frames(2)
	var c := root.gui_get_hovered_control()
	return str(c.get_path()) if c != null else "nothing"


func _check(what: String, ok: bool, more := "") -> void:
	print("TOUCH %s %s %s" % ["ok  " if ok else "FAIL", what, more])
	if not ok:
		fails += 1


func _touch_run() -> void:
	var run := main.run
	_set_hand(7)
	ex.enter(TradeExchange.ENTER_TIME)
	await _wait(TradeExchange.ENTER_TIME + 0.4)
	ex.finish()
	await _frames(6)
	# take a planet card by a tap
	await _tap(_mid(ex._tcards[0]))
	await _wait(0.5)
	_check("tap a planet card takes it", ex.take.has(0), str(ex.take))
	# deny clears
	await _wait(TradeExchange.KEY_LOCK + 0.1)
	await _tap(_key(ex._clear_b, "KeyLeave"))
	await _frames(4)
	_check("deny clears the deal", not ex.any())
	# a hand card pulled down past the line goes out
	var last := ex._hcards[ex._order.size() - 1]
	var a := _mid(last)
	var line := ex._clear_b.get_global_rect().get_center()
	await _pull(a, Vector2(a.x, line.y + 120.0) if ex.stacked else Vector2(line.x + 120.0, a.y))
	await _wait(0.5)
	_check("pull a hand card down deals it", not ex.give.is_empty(), str(ex.give))
	await _wait(TradeExchange.KEY_LOCK + 0.1)
	await _tap(_key(ex._clear_b, "KeyLeave"))
	await _frames(4)
	await _wait(0.4) # (the cards settle home after the clear)
	# pending cards lie across the line at once: a tapped hand card on the planet's side, a tapped planet card in the hand
	var mid_y := ex._strip.get_global_rect().get_center().y if ex.stacked else -ex._strip.get_global_rect().get_center().x # (sideways: the hand left, so -x)
	var hk2 := ex._order.size() - 1 # (the top card of an overlap)
	var hi2 := ex._order[hk2]
	await _tap(_mid(ex._hcards[hk2]))
	await _wait(0.5)
	var hy := _ax(ex._hcards[hk2])
	_check("a tapped hand card lies over the line", ex.give.has(hi2) and (hy < mid_y), "y %.0f line %.0f give %s hi %d u %.2f" % [hy, mid_y, str(ex.give), hi2, ex._u])
	await _tap(_mid(ex._tcards[1]))
	await _wait(0.5)
	var ty := _ax(ex._tcards[1])
	_check("a tapped planet card lies in the hand", ex.take.has(1) and (ty > mid_y), "y %.0f line %.0f" % [ty, mid_y])
	await _tap(_mid(ex._hcards[hk2]))
	await _wait(0.5)
	_check("tapping a pending card sends it back", not ex.give.has(hi2) and (_ax(ex._hcards[hk2]) > mid_y))
	await _wait(TradeExchange.KEY_LOCK + 0.1)
	await _tap(_key(ex._clear_b, "KeyLeave"))
	await _wait(0.5)
	_check("deny sends all back", not ex.any() and (_ax(ex._tcards[1]) < mid_y))
	await _wait(TradeExchange.KEY_LOCK + 0.1)
	# sort and sets keys (in the rim's band)
	var was: bool = ex.sort_by_suit
	await _tap(_key(ex._sort_b, "KeySort"))
	_check("sort key toggles", ex.sort_by_suit != was, "" if ex.sort_by_suit != was else await _under(_key(ex._sort_b, "KeySort")))
	await _tap(_key(ex._sets_b, "KeySets"))
	_check("sets key opens the sets", ex._sets_panel.visible, "" if ex._sets_panel.visible else await _under(_key(ex._sets_b, "KeySets")))
	ex.show_sets(false)
	await _frames(4)
	# a card bought at this port: marked in the hand, and dealing it lights it and says why; the seal stays shut
	var hk := ex._order.size() - 1
	var hi := ex._order[hk]
	run.hand_from[hi] = [port.planet, run.day, 0]
	ex.refresh()
	await _frames(4)
	_check("bought-here card can't be sold", not run.can_sell_here(port.planet, hi))
	ex._here_at = -100000
	var hc := _mid(ex._hcards[hk])
	var line2 := ex._clear_b.get_global_rect().get_center()
	await _pull(hc, Vector2(hc.x, line2.y + 120.0) if ex.stacked else Vector2(line2.x + 120.0, hc.y))
	await _wait(0.3)
	var lit := Time.get_ticks_msec() - ex._here_at < TradeExchange.HERE_SHOW
	_check("dealing a bought-here card lights the reason", ex.give.has(hi) and lit, "give %s" % str(ex.give))
	_check("the seal is shut for it", ex._ok_b.disabled and String(ex._q.get("why", "")) == "here", str(ex._q.get("why", "")))
	await _shot("%dx%d_bought_here" % [DisplayServer.window_get_size().x, DisplayServer.window_get_size().y])
	ex._here_at = -100000
	await _tap(_key(ex._ok_b, "KeyAccept"))
	await _frames(3)
	_check("tapping the shut seal shows the reason again", Time.get_ticks_msec() - ex._here_at < TradeExchange.HERE_SHOW and ex.give.has(hi))
	await _wait(TradeExchange.KEY_LOCK + 0.1)
	await _tap(_key(ex._clear_b, "KeyLeave"))
	await _frames(4)
	run.hand_from[hi] = [-1, -10.0, 0]
	ex.refresh()
	await _frames(2)
	# a spice card pulled onto the tank's bubble dissolves into it (the bubble swells while it is held)
	run.fuel = run.fuel_max() * 0.3
	port.refresh()
	await _frames(4)
	var si := -1
	for x in run.hand.size():
		if run.spice_fill(x) > 0.0:
			si = x
			break
	var bub: Control = _desk().bubble if _desk() != null else port.bubble
	if si >= 0 and bub != null:
		var n0 := run.hand.size()
		var f0 := run.fuel
		var sa := _mid(ex._hcards[ex._order.find(si)])
		var sb := bub.get_global_transform_with_canvas() * (bub.size * 0.5)
		_touch(sa, true)
		await _frames(2)
		for q in 10:
			_drag(sa.lerp(sb, (q + 1.0) / 10.0))
			await _frames(1)
		_check("a held spice card swells the bubble", bub.preview > 0.0, str(bub.preview))
		if _desk() != null:
			await _frames(8)
			_check("the desk's globe glows as the target", bub.modulate.r > 1.05, "%.2f" % bub.modulate.r)
		_touch(sb, false)
		await _frames(6)
		_check("a spice card dropped on the bubble fills the tank", run.hand.size() == n0 - 1 and run.fuel > f0, "hand %d fuel %.1f -> %.1f" % [run.hand.size(), f0, run.fuel])
		_check("the bubble settles after", bub.preview == 0.0 and not ex.any())
		if _desk() != null:
			# a tap on the globe lights the cards to burn; a spice card then asks, and the burn fills the tank
			for c in [Cards.make(1, 12), Cards.make(2, 13)]: # (two more spices: one to burn, one for the full tank)
				run.hand.append(c)
				run.hand_from.append([-1, -10.0, 0])
			run._sync()
			ex.refresh()
			port.refresh()
			await _frames(20)
			await _tap(sb)
			await _frames(4)
			_check("a tap on the globe opens burning", ex._burning, "can %s fuel %.1f/%.1f burnable %s" % [ex.can_burn(), run.fuel, run.fuel_max(), str(run.burnable())])
			var bi := -1
			for x in run.hand.size():
				if Cards.fuel_of(run.hand[x]) > 0.0:
					bi = x
			if ex._burning and bi >= 0:
				var f1 := run.fuel
				await _tap(_mid(ex._hcards[ex._order.find(bi)]))
				await _frames(6)
				_check("a spice card then asks to burn", ex._burn_panel.visible)
				ex._burn_confirm()
				await _frames(6)
				_check("the burn fills the tank", run.fuel > f1, "%.1f -> %.1f" % [f1, run.fuel])
			# a full tank refuses: the card stays and the globe shakes
			run.fuel = run.fuel_max() * 0.97
			await _frames(4)
			var fi := -1
			for x in run.hand.size():
				if Cards.fuel_of(run.hand[x]) > 0.0:
					fi = x
			if fi >= 0:
				var n2 := run.hand.size()
				await _pull(_mid(ex._hcards[ex._order.find(fi)]), sb)
				_check("a full tank refuses kindly", run.hand.size() == n2 and (_desk().bubble._shake > 0.0), "hand %d shake %.2f" % [run.hand.size(), _desk().bubble._shake])
			ex.clear()
		_set_hand(7)
		await _frames(6)
	else:
		_check("a spice card in the hand", false)
	# an order posted here by a house this port serves, and one by another house (so its card has a course key)
	var p := port.planet
	var here_f := -2
	for g in [0, 1, 2, 3, -1]:
		if RunState.takes(g, p):
			here_f = g
			break
	var other := (here_f + 1) % 4 if here_f >= 0 else 2
	run.demands.clear()
	for f: int in [here_f, other]:
		if f > -2:
			run.demands.append({"faction": f, "port": RunState.seat_port(f), "need": "pair_of", "rank": 7, "by": run.day + 12.0, "prize": 1500})
	port.refresh()
	await _frames(6)
	print("TOUCH letters ", ex._letters.get_child_count())
	# a letter opens its card, a tap closes it
	if ex._letters.get_child_count() > 0:
		await _tap(_mid(ex._letters.get_child(0) as Control))
		await _frames(6)
		_check("a letter opens", ex._demand_card.visible)
		await _wait(0.3)
		var fr := (ex._demand_card._frame as Control).get_global_rect()
		await _tap(Vector2(fr.get_center().x, fr.position.y + fr.size.y * 0.5 + 30.0 * ex._demand_card.get_global_transform().get_scale().y + ex._demand_card.H * 0.5 * ex._demand_card.get_global_transform().get_scale().y)) # (on the dim, just under the panel)
		await _frames(4)
		_check("a tap closes the letter", not ex._demand_card.visible)
		# an order this port doesn't take (its letter shows on the chart, not here): the card's course key sets the
		# course to the nearest port that does
		for di in run.demands.size():
			if RunState.takes(int(run.demands[di].faction), p):
				continue
			ex._demand_card.open(run, di, port.skin, p)
			await _frames(8)
			var to: int = ex._demand_card._to
			_check("the other letter opens with its key", ex._demand_card.visible and ex._demand_card._go.visible, "to %d" % to)
			main.course = -1
			await _tap(_mid(ex._demand_card._go))
			await _wait(0.8)
			_check("its key sets course there", main.course == to and RunState.takes(int(run.demands[di].faction), to),
				"course %d (%s)" % [main.course, Data.planet_name(main.course) if main.course >= 0 else "-"])
			_check("and the card closes", not ex._demand_card.visible)
			main.course = -1
			break
		run.demands.clear()
		port.refresh()
		await _frames(4)
	# take and accept
	run.gold = maxi(run.gold, 5000) # (so the buy is never refused for gold)
	port.refresh()
	await _frames(2)
	var before := run.hand.size()
	await _tap(_mid(ex._tcards[0]))
	await _wait(0.6)
	ex._finish_build()
	await _frames(4)
	if bool(ex._q.get("ok", false)):
		await _tap(_key(ex._ok_b, "KeyAccept"))
		await _wait(1.2)
		_check("accept buys", run.hand.size() == before + 1, "%d -> %d" % [before, run.hand.size()])
	else:
		print("TOUCH skip accept: ", ex._q.get("why", ""))
	# parts page: sell a part with two taps
	run.parts.clear()
	run.parts.append("feeder")
	await _page(1)
	var g0 := run.gold
	if not port._yards.is_empty(): # the shipyard in the desk's make: tap the fitted part's slot, then the accept key
		var y: YardDesk = port._yards[0]
		await _frames(6)
		await _tap(y.get_global_transform_with_canvas() * y.slot_spots()[0])
		_check("a slot tap picks the sale", y.can_accept(), "")
		await _tap(_key(null, "KeyAccept"))
		await _frames(4)
		_check("slot and accept sell a part", not run.parts.has("feeder") and run.gold > g0, "%d -> %d" % [g0, run.gold])
	var key: Control = null if not port._yards.is_empty() else port._parts.find_child("Sell_feeder", true, false)
	_check("sell key there", key != null or not port._yards.is_empty())
	if key != null:
		await _tap(_mid(key))
		key = port._parts.find_child("Sell_feeder", true, false)
		await _tap(_mid(key))
		await _frames(4)
		var sold := not run.parts.has("feeder") and run.gold > g0
		_check("two taps sell a part", sold, "%d -> %d %s" % [g0, run.gold, "" if sold else await _under(_mid(key))])
	# wanted here, and a bounty: the fine keys by the name; two taps pay this side's
	await _page(0)
	var f := Data.planet_faction(port.planet)
	if f >= 0:
		run.wanted_by[f] = 1.6
		run.bounty = 1.2
		run.gold = maxi(run.gold, 2000)
		port.refresh()
		ex.refresh()
		await _wait(0.6)
		_check("fine keys shown", ex._fines.get_child_count() == 2 and ex._fines.is_visible_in_tree(), "%d keys" % ex._fines.get_child_count())
		await _shot("%dx%d_fines" % [DisplayServer.window_get_size().x, DisplayServer.window_get_size().y])
		var fk := ex._fines.get_child(0) as Control
		var g1 := run.gold
		var due := run.fine(f)
		await _tap(_mid(fk))
		_check("first tap only lights it", run.gold == g1 and float(run.wanted_by[f]) >= 1.0)
		await _tap(_mid(fk))
		await _frames(4)
		var paid := float(run.wanted_by[f]) == 0.0 and run.gold == g1 - due
		_check("second tap pays the fine", paid, "%d -> %d, due %d %s" % [g1, run.gold, due, "" if paid else await _under(_mid(fk))])
		_check("bounty key left", ex._fines.get_child_count() == 1)
		run.bounty = 0.0
		ex.refresh()
		await _frames(4)
		_check("no key when nothing owed", ex._fines.get_child_count() == 0)
		await _page(1)
	# the leave key leaves
	await _wait(0.3)
	if _desk() != null:
		await _page(2)
		await _page(0)
		await _page(2)
		await _page(1)
	await _tap(_key(port._leave_b, "KeyLeave"))
	await _wait(1.5)
	_check("leave key undocks", main.state != Main.S.PORT, "state %d" % main.state)
	await _station_run()
	print("TOUCH fails ", fails)


## A station's market (only trading there): no shipyard or ships page by any key; a card sold by the accept key; leave.
func _station_run() -> void:
	var st := Data.PLANETS.size() # (the first station: stations are numbered after the planets)
	if not Data.is_station(st):
		_check("a station's market exists", false)
		return
	await _wait(1.0)
	main._dock(st, false)
	await _wait(TradeExchange.ENTER_TIME + 1.0)
	ex.finish()
	await _frames(6)
	_check("docked at a station", main.state == Main.S.PORT and main.docked_at == st, Data.planet_name(st))
	var d := _desk()
	if d == null:
		_check("station: no shipyard or ships tab", not port._tab_buttons[1].visible and not port._tab_buttons[2].visible)
	else:
		for k in ["KeyYard", "KeyShips"]:
			await _tap(_key(null, k))
			await _frames(6)
			_check("station: %s stays dark, bare and refuses" % k, port.tab == 0 and not (d._icons[k] as Control).visible, "tab %d" % port.tab)
	port.show_tab(1)
	await _frames(4)
	_check("station: no page but trade even when asked", port.tab == 0, "tab %d" % port.tab)
	_set_hand(7)
	await _frames(6)
	var n0 := main.run.hand.size()
	var g0 := main.run.gold
	await _tap(_mid(ex._hcards[ex._order.size() - 1]))
	await _wait(0.6)
	ex._finish_build()
	await _frames(4)
	if bool(ex._q.get("ok", false)):
		await _tap(_key(ex._ok_b, "KeyAccept"))
		await _wait(1.2)
		_check("station: accept sells", main.run.hand.size() == n0 - 1 and main.run.gold > g0, "hand %d -> %d gold %d -> %d" % [n0, main.run.hand.size(), g0, main.run.gold])
	else:
		print("TOUCH skip station sale: ", ex._q.get("why", ""))
	await _wait(TradeExchange.KEY_LOCK + 0.1)
	await _tap(_key(ex._clear_b, "KeyLeave"))
	await _wait(1.5)
	_check("station: leave key undocks", main.state != Main.S.PORT, "state %d" % main.state)


func _ax(c: Control) -> float: # (along the axis across the line: y upright, -x sideways)
	var p := c.get_global_rect().get_center()
	return p.y if ex.stacked else -p.x


func _clip_run() -> void:
	DirAccess.make_dir_recursive_absolute(out + "/clip")
	main.run.gold = 20000
	_set_hand(9)
	ex.enter(TradeExchange.ENTER_TIME)
	await _wait(TradeExchange.ENTER_TIME + 0.3)
	ex.finish()
	await _frames(3)
	var rec := [true]
	var n := [0]
	var film := func() -> void:
		while rec[0]:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/clip/f%04d.png" % [out, n[0]])
			n[0] += 1
	film.call()
	await _frames(12)
	for k in [1, 2, 3]: # three sold, each tapped on its strip that shows (the cards overlap)
		var t := ex._hcards[k]
		var r := t.get_global_rect()
		await _tap(Vector2(r.position.x + r.size.x * 0.12, r.get_center().y))
		await _frames(14)
	for j in [0, 4]: # two bought
		await _tap(_mid(ex._tcards[j]))
		await _frames(14)
	var back := ex.give[ex.give.size() - 1] as int # one sent back (the top of the sold row)
	await _tap(_mid(ex._hcards[ex._order.find(back)]))
	await _frames(14)
	await _tap(_mid(ex._hcards[ex._order.find(back)])) # and sold again
	await _frames(18)
	ex._finish_build()
	await _tap(_key(ex._ok_b, "KeyAccept"))
	await _frames(39)
	rec[0] = false
	print("CLIP frames ", n[0])


func _pending_run(tag: String) -> void:
	var full: Array = (main.run.tables[port.planet] as Array).duplicate()
	var tb: Array = []
	for k in 6:
		tb.append(full[k % full.size()] if not full.is_empty() else Cards.make(k % 4, 2 + k))
	main.run.tables[port.planet] = tb
	main.run.gold = 20000
	for c: Array in [[1, 0], [3, 0], [5, 0], [0, 2], [5, 2]]:
		_set_hand(9)
		ex.enter(TradeExchange.ENTER_TIME)
		await _wait(TradeExchange.ENTER_TIME + 0.3)
		ex.finish()
		await _frames(3)
		var idx: Array = []
		for k in int(c[0]):
			idx.append(ex._order[k + 1])
		if not idx.is_empty():
			ex.deal_cards(idx)
		for j in int(c[1]):
			ex.toggle_take(j * 2)
		ex._finish_build()
		await _wait(0.6)
		await _shot("%s_pending_s%d_b%d" % [tag, c[0], c[1]])
	main.run.tables[port.planet] = full


func _wait(sec: float) -> void:
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < sec * 1000.0:
		await process_frame


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("SHOT ", name)


## A hand of n cards with some sets in it (pairs, a run, a flush), deterministic.
func _hand(n: int) -> Array[int]:
	var picks := [Cards.make(0, 7), Cards.make(2, 7), Cards.make(1, 4), Cards.make(1, 5), Cards.make(1, 6),
		Cards.make(3, 11), Cards.make(0, 2), Cards.make(2, 13), Cards.make(3, 9), Cards.make(3, 3), Cards.make(3, 12),
		Cards.make(0, 10), Cards.make(2, 3), Cards.make(1, 14), Cards.make(0, 8), Cards.make(2, 9), Cards.make(3, 6),
		Cards.make(1, 10), Cards.make(0, 12), Cards.make(2, 5), Cards.make(1, 8), Cards.make(3, 14), Cards.make(0, 4),
		Cards.JOKER]
	var h: Array[int] = []
	for k in n:
		h.append(picks[k % picks.size()])
	return h


func _set_hand(n: int) -> void:
	var run := main.run
	run.levels["hold"] = maxi(0, n - (run.capacity() - int(run.levels["hold"]) * RunState.HOLD_STEP) + 1)
	run.hand = _hand(n)
	run.hand_from = []
	for k in n:
		run.hand_from.append([-1, -10.0, 0])
	run._sync()
	ex.clear()
	port.refresh()


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(30)
	main.start_run()
	main.traffic.enabled = false
	await _wait(3.0)
	port = main.hud.port
	ex = port._exchange
	TradeExchange._sets_shown = true
	ex.show_sets(false)
	var size := DisplayServer.window_get_size()
	var tag := "%dx%d" % [size.x, size.y]
	if clip:
		await _clip_run()
		print("DONE")
		quit()
		return
	if pending:
		await _pending_run(tag)
		print("DONE")
		quit()
		return
	if touch:
		await _touch_run()
		print("DONE")
		quit()
		return
	if want:
		await _want_run(tag)
		print("DONE")
		quit()
		return
	var full: Array = (main.run.tables[port.planet] as Array).duplicate()
	for n in hands:
		for tn: int in tables:
			if tn > 0:
				var tb: Array = []
				for k in tn:
					tb.append(full[k % full.size()] if not full.is_empty() else Cards.make(k % 4, 2 + k))
				main.run.tables[port.planet] = tb
			_set_hand(n)
			ex.enter(TradeExchange.ENTER_TIME)
			await _wait(TradeExchange.ENTER_TIME + 0.4)
			ex.finish()
			await _frames(4)
			await _shot("%s_hand%02d%s" % [tag, n, "" if tn < 0 else "_t%d" % tn])
			_heights(n, tn)
	if quick:
		print("DONE")
		quit()
		return
	main.run.tables[port.planet] = full
	# a set lit up: the two sevens (and the 4-5-6 run) going out, one card raised
	_set_hand(hands[0] if hands[0] >= 8 else 8)
	await _frames(3)
	var hand := main.run.hand
	var idx: Array = []
	for i in hand.size():
		if Cards.rank(hand[i]) == 7 or (Cards.suit(hand[i]) == 1 and Cards.rank(hand[i]) in [4, 5, 6]):
			idx.append(i)
	ex.deal_cards(idx)
	ex.toggle_raise(_find(hand, Cards.make(3, 11)))
	ex._finish_build()
	await _frames(6)
	await _shot("%s_set_lit" % tag)
	print("QUOTE ", ex._q.net, " melds ", ex._q.melds.map(func(m: Dictionary) -> String: return "%s x%s %d" % [m.kind, m.mult, m.gold]))
	# hint: touch a table card that has a mark
	var hints := main.run.hints(port.planet)
	print("HINTS ", hints)
	for i in hints.size():
		if String(hints[i]) != "":
			ex._touch_hint = i
			ex._lay_hand()
			await _frames(6)
			await _shot("%s_hint" % tag)
			ex._touch_hint = -1
			break
	ex.clear()
	ex.toggle_take(0)
	ex._finish_build()
	await _frames(4)
	await _shot("%s_take" % tag)
	# parts on the rim, a demand letter by the name, the letter opened, the parts page
	var run := main.run
	run.parts.clear()
	for id in ["feeder", "broker"]:
		if run.parts.size() < run.part_slots():
			run.parts.append(id)
	var p := port.planet
	var f := -2
	for g in [0, 1, 2, 3, -1]:
		if RunState.takes(g, p):
			f = g
			break
	if f > -2:
		run.demands.append({"faction": f, "port": p, "need": "pair_of", "rank": 7, "by": run.day + 18.0, "prize": 1500, "rank_": 0})
	ex.clear()
	port.refresh()
	await _frames(4)
	await _shot("%s_letters" % tag)
	print("LETTERS ", ex._letters.get_child_count(), " faction ", f)
	if ex._letters.get_child_count() > 0:
		ex._demand_card.open(run, run.demands.size() - 1, port.skin, p)
		await _frames(12)
		await _shot("%s_demand" % tag)
		ex._demand_card.visible = false
		# another house's flush, asked elsewhere: its course key sets the course there
		var g2 := (f + 1) % 4 if f >= 0 else 2
		run.demands.append({"faction": g2, "port": RunState.seat_port(g2), "need": "flush", "rank": 0, "by": run.day + 2.0, "prize": 1600})
		ex._demand_card.open(run, run.demands.size() - 1, port.skin, p)
		await _frames(12)
		await _shot("%s_demand_flush" % tag)
		var to: int = ex._demand_card._to
		ex._demand_card._go.pressed.emit()
		await _frames(2)
		print("COURSE key to ", to, " (", Data.planet_name(to) if to >= 0 else "-", ") main.course ", main.course, " takes ", RunState.takes(g2, to) if to >= 0 else false)
		main.course = -1
		run.demands.pop_back()
		await _wait(0.6)
	port.show_tab(1)
	await _frames(8)
	await _shot("%s_parts" % tag)
	print("OFFERS ", run.offers(p), " slots ", run.part_slots(), " leave key ", port._leave_b.visible, " ", port._leave_b.get_global_rect())
	# the leave key's gap: no plate's roundel under it
	var lr: Rect2 = port._leave_b.get_global_rect()
	var hit := 0
	for pl in port._parts.find_children("*", "PartPlate", true, false):
		var g := (pl as Control).get_global_rect()
		var rr := Rect2(g.position, Vector2(g.size.y, g.size.y)) # (the roundel's square at the plate's left)
		if (pl as Control).is_visible_in_tree() and rr.intersects(lr):
			hit += 1
	print("PARTS under the leave key: ", hit)
	# the ships page with the leave key
	port.show_tab(2)
	await _frames(10)
	await _shot("%s_ships" % tag)
	print("SHIPS leave key ", port._leave_b.visible, " ", port._leave_b.get_global_rect())
	port.show_tab(0)
	ex.finish()
	await _frames(4)
	ex.clear()
	if build:
		await _frames(4)
		var st := [0, true] # frames, recording (a lambda copies plain locals)
		var shots := func() -> void:
			while st[1]:
				await RenderingServer.frame_post_draw
				var img := root.get_texture().get_image()
				img.resize(img.get_width() / 2, img.get_height() / 2, Image.INTERPOLATE_BILINEAR)
				img.save_png("%s/build/f%04d.png" % [out, st[0]])
				st[0] += 1
		shots.call()
		await _wait(0.3)
		ex.deal_cards(idx)
		await _wait(1.6)
		st[1] = false
		await _frames(2)
		print("BUILD frames ", st[0])
	if timing:
		_set_hand(12)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
		await _wait(0.5)
		var worst := 0.0
		var sum := 0.0
		var cnt := 0
		var last := Time.get_ticks_usec()
		var t0 := last
		while Time.get_ticks_usec() - t0 < 3e6:
			await process_frame
			var now := Time.get_ticks_usec()
			var d := (now - last) / 1000.0
			last = now
			worst = maxf(worst, d)
			sum += d
			cnt += 1
		print("TIME full hand idle: worst %.1f ms mean %.2f ms (%d frames)" % [worst, sum / cnt, cnt])
	print("DONE")
	quit()


## The port's want explained: for a Nacre port wanting a rank and any port wanting a faction's cards, dock there with
## a hand holding a pair that earns it (they and the want glow), open the want's line, take a still; then sated.
func _want_run(tag: String) -> void:
	var picks := {}
	for p in Data.PLANETS.size():
		if not Data.is_market(p):
			continue
		var w := Cards.want(p)
		if String(w.kind) == "rank" and Data.planet_faction(p) == 3 and not picks.has("rank"):
			picks["rank"] = p
		elif String(w.kind) == "suit" and not picks.has("suit"):
			picks["suit"] = p
	for kind: String in ["rank", "suit"]:
		if not picks.has(kind):
			print("WANT none of kind ", kind)
			continue
		var p: int = picks[kind]
		if main.state == Main.S.PORT:
			main.undock()
			await _wait(0.3)
		var c := Data.planet_pos(p)
		main.ship.position = c + Vector3(1, 0, 0.3).normalized() * (Data.planet_radius(p) + 30.0)
		main._dock(p, false)
		port.show_tab(0)
		await _wait(0.6)
		var w := Cards.want(p)
		var h: Array[int] = _hand(5)
		if kind == "rank":
			h[0] = Cards.make(0, int(w.rank))
			h[1] = Cards.make(2, int(w.rank))
		else:
			h[0] = Cards.make(int(w.suit), 4) # (a pair of one faction)
			h[1] = Cards.make(int(w.suit), 4)
		main.run.hand = h
		main.run.hand_from = []
		for k in h.size():
			main.run.hand_from.append([-1, -10.0, 0])
		main.run.sated_until[p] = 0.0
		main.run._sync()
		ex.clear()
		port.refresh()
		ex.finish()
		await _frames(4)
		ex._show_want_tip(true)
		await _frames(3)
		print("WANT %s at %s: %s | lit cards %s" % [kind, Data.planet_name(p), (ex._want_tip.get_node("Line") as Label).text, ex._want_cards])
		await _shot("%s_want_%s" % [tag, kind])
		main.run.sated_until[p] = main.run.day + 3.0
		port.refresh()
		await _frames(3)
		print("WANT sated: ", (ex._want_tip.get_node("Line") as Label).text)
		await _shot("%s_want_%s_sated" % [tag, kind])
		ex._show_want_tip(false)


## Points of height of each part, top to bottom (the window's pixels: a phone's points at 390 wide).
func _heights(n: int, tn: int) -> void:
	var parts := {"table": ex._table, "name": ex._name_row, "strip": ex._strip, "hold": ex._hold, "header": port._header, "tabs": port._tabs}
	var line := "HEIGHTS hand %d table %d:" % [n, tn]
	var px := func(c: Control) -> Rect2: # (window pixels)
		var t := root.get_final_transform() * c.get_global_transform_with_canvas()
		return Rect2(t * Vector2.ZERO, t.basis_xform(c.size))
	for k: String in parts:
		var r: Rect2 = px.call(parts[k])
		line += " %s %d-%d (%d)" % [k, roundi(r.position.y), roundi(r.end.y), roundi(r.size.y)]
	var z := (root.get_final_transform() * ex.get_global_transform_with_canvas()).get_scale().y
	line += " | card px table %d hand %d" % [roundi(ex._table_ch * z), roundi(ex._hand_ch * z)]
	var foot := 0.0
	for c: Control in ex._hcards:
		if c.visible:
			foot = maxf(foot, (px.call(c) as Rect2).end.y)
	line += " hand foot %d screen %d" % [roundi(foot), DisplayServer.window_get_size().y]
	print(line)


func _dump(n: Node) -> void:
	if n is Control and (n as Control).is_visible_in_tree():
		var r := (n as Control).get_global_rect()
		if r.position.y < 880 and r.end.y > 880 and r.size.x > 600 and r.size.y < 900:
			print("DUMP ", n.get_path(), " ", r, " ", n.get_class())
	for c in n.get_children():
		_dump(c)


func _find(hand: Array, c: int) -> int:
	return hand.find(c)
