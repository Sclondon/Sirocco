extends SceneTree
## Pictures and a short clip of the special parts, treated cards and port rules on the trade page, the chart's card and
## the lore page, played by fake touches, with checks (the value lands on the quote, a touch skips the scoring, a second
## card is refused at a one-card port).
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x844 --fixed-fps 30 -s res://tools/variety_shots.gd -- --out=<dir> [--clip]
## --pages: only the stills of the trade and shipyard pages with six parts fitted, and the parts put in another order by
## a drag along the shipyard's slots.
## --clip films one sale scoring and paying, frames at 30 fps into <out>/clip (under 5 s).

var out := "user://variety_shots"
var clip := false
var pages := false
var towed := false
var looks := false
var fails := 0
var main: Main
var port: PortUI
var ex: TradeExchange


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a == "--clip":
			clip = true
		elif a == "--looks": # only the still of the three finishes
			looks = true
		elif a == "--towed": # only the towed cards
			towed = true
		elif a == "--pages":
			pages = true
	DirAccess.make_dir_recursive_absolute(out + "/clip")
	_run()


func _check(what: String, ok: bool, more := "") -> void:
	print("CHECK %-46s %s %s" % [what, "ok" if ok else "FAIL", more])
	if not ok:
		fails += 1


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _wait(sec: float) -> void:
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < sec * 1000.0:
		await process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("SHOT ", name)


func _tap(at: Vector2) -> void:
	for on in [true, false]:
		var e := InputEventScreenTouch.new()
		e.index = 0
		e.position = root.get_final_transform() * at
		e.pressed = on
		Input.parse_input_event(e)
		await _frames(2)


func _key(old: Control, k: String) -> Vector2:
	var d := port.get_node_or_null("TradeDesk") as TradeDesk
	return old.get_global_rect().get_center() if d == null else d.get_global_transform_with_canvas() * d.symbol_at(k)


func _deal(cards: Array, table: Array, parts: Array, rule: String) -> void:
	var run := main.run
	ex.clear()
	run.hand.assign(cards)
	run.hand_from = cards.map(func(_c: int) -> Array: return [-1, -10.0, 0])
	run.tables[port.planet] = table.duplicate()
	run.used[port.planet] = {}
	run.table_day[port.planet] = run.day
	run.sated_until[port.planet] = run.day + 2.0 # (its want met: plain sums; the banner says 2 days)
	run.demands.clear()
	run.parts.assign(parts)
	run.grown = {"ledger": 0.6}
	run.port_rules = {port.planet: rule} if rule != "" else {}
	run._rule_day.clear()
	run._sync()
	port.refresh()
	ex.enter(0.3)
	await _frames(20)
	ex.finish()
	await _frames(12)


## Hand index i's card, on the strip of it that shows.
func _card_at(i: int) -> Vector2:
	var t := ex._hcards[ex._order.find(i)]
	var x := t.get_global_transform()
	return x * Vector2(t.size.x * 0.14, t.size.y * 0.5)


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
	var c := func(s: int, r: int, t := 0) -> int: return Cards.treated(Cards.make(s, r), t)
	var tb := [c.call(0, 5), c.call(3, 12), c.call(1, 9, 1), c.call(2, 2, 2), c.call(3, 6), c.call(1, 4, 3)]
	var run := main.run
	run.gold = 5000
	run.levels.hold = 1

	if pages:
		await _pages(c, tb)
		print("FAILS %d" % fails)
		quit()
		return

	if towed:
		await _towed(c)
		quit()
		return

	# the finishes, and a rule said on arrival
	await _deal([c.call(0, 8), c.call(0, 8, 1), c.call(1, 7), c.call(1, 7, 1), c.call(3, 13, 1), c.call(2, 9, 2), c.call(2, 4, 3)], tb, ["ledger", "relay", "trio"], "no_pairs")
	await _frames(20)
	await _shot("treated_hand")
	_check("the rule is said on arrival", ex._want_tip.visible and ex._rule.visible, (ex._want_tip.get_node("Line") as Label).text)
	await _wait(TradeExchange.RULE_SAY + 0.3)
	_check("... then only its plaque stays", not ex._want_tip.visible and ex._rule.visible)
	await _tap(ex._rule.get_global_transform() * (ex._rule.size * 0.5))
	await _frames(3)
	_check("... a tap says it again", ex._want_tip.visible)
	await _tap(ex._rule.get_global_transform() * (ex._rule.size * 0.5))
	await _frames(3)
	_check("... and a second tap puts it away", not ex._want_tip.visible)

	# the three finishes side by side, whole, by a plain card; an order card filled by treated cards; the towed hand
	await _deal([c.call(1, 9), c.call(3, 9, 1), c.call(0, 9, 2), c.call(1, 9, 3)], [c.call(0, 4), c.call(1, 4, 1), c.call(2, 4, 2), c.call(3, 4, 3), c.call(0, 12, 2), c.call(2, 12, 3)], [], "")
	await _frames(20)
	await _shot("three_finishes")
	if looks:
		quit()
		return
	run.demands.append({"faction": 0, "port": port.planet, "need": "pair_of", "rank": 9, "by": run.day + 18.0, "prize": 1500})
	ex._demand_card.open(run, 0, port.skin, port.planet)
	await _frames(20)
	await _shot("order_card")
	_check("an order card shows your cards' finishes", ex._demand_card._cards[0].treat + ex._demand_card._cards[1].treat > 0)
	ex._demand_card.visible = false
	run.demands.clear()
	# a heavy part taking a light one's place
	run.parts.assign(["trio", "s_shield", "s_guns"])
	run.gold = 9000
	for d9 in 60:
		run.day = 1.0 + d9 * 12.0
		if run.ship_offers(port.planet).has("s_shield2"):
			break
	port.show_tab(1)
	await _wait(1.0)
	var yard: YardDesk = port._yards[0]
	yard.pick("buy:s_shield2")
	await _wait(0.6)
	await _shot("swap_part")
	_check("the shipyard offers the swap, price less the old one", run.ship_offers(port.planet).has("s_shield2") and yard._plates.any(func(pl: Control) -> bool: return pl.visible and pl.id == "s_shield2" and pl.old == "s_shield" and pl.price == run.part_price("s_shield2") - 250))
	yard.leave()
	run.day = 1.0
	run.gold = 5000
	port.show_tab(0)
	await _wait(0.8)

	# one sale, scored
	await _deal([c.call(0, 8, 1), c.call(1, 8), c.call(2, 8), c.call(1, 4), c.call(3, 11), c.call(2, 6)], tb, ["ledger", "relay", "trio"], "")
	var rec := [clip, 0]
	var film := func() -> void:
		while rec[0]:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/clip/f%04d.png" % [out, rec[1]])
			rec[1] += 1
	if clip:
		film.call()
	await _frames(8)
	for i in [0, 1, 2]:
		await _tap(_card_at(i))
		await _frames(3 if i < 2 else 30)
	if not clip:
		await _shot("scoring")
	await _frames(36)
	var net := int(ex._q.net)
	_check("the value lands on the quote", ex._bld.is_empty() and ex._pay_l.text == "+%d" % net, "%s of %d, melds %s" % [ex._pay_l.text, net, ex._q.melds.map(func(m: Dictionary) -> String: return "%s %s" % [m.kind, m.steps])])
	var g0 := run.gold
	await _tap(_key(ex._ok_b, "KeyAccept"))
	await _frames(26)
	rec[0] = false
	_check("the money is the quote's", run.gold == g0 + net, "%d" % (run.gold - g0))
	print("CLIP frames ", rec[1])

	# a touch skips the scoring
	await _deal([c.call(0, 8), c.call(1, 8), c.call(2, 8), c.call(1, 4)], tb, ["ledger"], "")
	ex.deal_cards([0, 1, 2])
	await _frames(2)
	var was := not ex._bld.is_empty()
	await _tap(Vector2(root.get_visible_rect().size.x * 0.5, root.get_visible_rect().size.y * 0.6))
	_check("a touch skips the scoring", was and ex._bld.is_empty() and ex._pay_l.text == "+%d" % int(ex._q.net))

	# a volatile card that burns
	await _deal([c.call(0, 8, 3), c.call(1, 8), c.call(1, 4)], tb, [], "")
	ex.deal_cards([0, 1])
	ex._finish_build()
	for s in 100:
		run._treat_rng.seed = s
		if run._treat_rng.randf() < Cards.BURN_CHANCE:
			run._treat_rng.seed = s
			break
	g0 = run.gold
	net = int(ex._q.net)
	ex.approve()
	await _frames(6)
	await _shot("burned")
	_check("a burned card pays nothing", run.gold == g0 + net - int(run.last_deal.lost) and int(run.last_deal.lost) > 0, "%d of %d" % [run.gold - g0, net])

	# the one-card port
	await _deal([c.call(0, 8), c.call(1, 13), c.call(1, 4)], tb, [], "one")
	ex.deal_cards([0, 1])
	await _frames(40)
	_check("one card: two are refused", ex._ok_b.disabled)
	ex.undeal(0)
	await _frames(40)
	await _shot("one_card")
	_check("... one goes, up to the rule's most", not ex._ok_b.disabled and int(ex._q.net) == maxi(int(Cards.ONE_MOST), run.sell_value(port.planet, 1)), str(ex._q.net))
	ex.clear()

	# the chart's card and the lore page of a port with a rule
	var there := -1
	for q in Data.markets():
		if Data.planet_name(q) == "Cress":
			there = q
	run.port_rules = {there: "low"}
	await _towed(c)
	main.hud.map.visible = true
	main.hud.map._pick(main.hud.map._sel_planet(there), true)
	await _frames(6)
	_check("the chart's card shows the rule", main.hud.map._card_rule.visible)
	main.hud.open_planet(there)
	await _frames(110)
	await _shot("lore_rule")
	print("FAILS %d" % fails)
	quit()


func _pages(c: Callable, tb: Array) -> void:
	var run := main.run
	run.kind = Data.hull_index("Barge") # (the most slots)
	var six := ["ledger", "streak", "relay", "trio", "s_shield", "s_guns2"]
	_check("a Barge has six slots", run.part_slots() == 6, str(run.part_slots()))
	await _deal([c.call(0, 8), c.call(0, 8, 1), c.call(1, 7), c.call(1, 7, 1), c.call(3, 13, 1), c.call(2, 9, 2), c.call(2, 4, 3), c.call(1, 10), c.call(3, 5, 1)], tb, six, "no_pairs")
	await _wait(TradeExchange.RULE_SAY + 0.5)
	var tag := "%dx%d" % [DisplayServer.window_get_size().x, DisplayServer.window_get_size().y]
	await _shot(tag + "_trade")
	ex.deal_cards([0, 1])
	ex._finish_build()
	await _frames(20)
	await _shot(tag + "_trade_set")
	ex.clear()
	port.show_tab(1)
	await _wait(1.2)
	await _shot(tag + "_shipyard")
	var page: YardDesk = port._yards[0]
	var at := page.slot_spots()
	var seen: Rect2 = page.get_global_transform_with_canvas().affine_inverse() * root.get_visible_rect()
	_check("six slots stand on the screen", at.size() == 6 and seen.encloses(Rect2(at[0] - Vector2.ONE * page.slot_r(), Vector2.ONE * page.slot_r() * 2.0)) \
			and seen.encloses(Rect2(at[5] - Vector2.ONE * page.slot_r(), Vector2.ONE * page.slot_r() * 2.0)), "%s in %s" % [at, page.size])
	var step: float = (at[1] as Vector2).distance_to(at[0])
	_check("... clear of each other", step >= page.slot_r() * 2.0, "%.0f apart, %.0f wide" % [step, page.slot_r() * 2.0])
	var xf := page.get_global_transform_with_canvas()
	for d: Array in [[0, 5], [3, 1]]:
		var was := Array(run.parts)
		var want := was.duplicate()
		want.insert(d[1], want.pop_at(d[0]))
		var e := InputEventScreenTouch.new()
		e.position = root.get_final_transform() * (xf * (at[d[0]] as Vector2))
		e.pressed = true
		Input.parse_input_event(e)
		await _frames(2)
		for i in 10:
			var m := InputEventScreenDrag.new()
			m.position = root.get_final_transform() * (xf * (at[d[0]] as Vector2).lerp(at[d[1]], (i + 1) / 10.0))
			Input.parse_input_event(m)
			await _frames(1)
		e = InputEventScreenTouch.new()
		e.position = root.get_final_transform() * (xf * (at[d[1]] as Vector2))
		e.pressed = false
		Input.parse_input_event(e)
		await _frames(6)
		_check("a drag moves slot %d to %d" % [d[0] + 1, d[1] + 1], Array(run.parts) == want, "%s" % [run.parts])


## In flight: the hand towed, and loose cards close to the camera (the towed cards' own shader).
func _towed(c: Callable) -> void:
	var run := main.run
	run.hand.assign([c.call(1, 9), c.call(3, 8, 1), c.call(0, 7, 2), c.call(1, 6, 3), c.call(2, 11, 1), c.call(0, 5, 2), c.call(3, 4, 3)])
	run.hand_from = run.hand.map(func(_c: int) -> Array: return [-1, -10.0, 0])
	run._sync()
	port.launch()
	await _wait(6.0)
	await _shot("towed")
	# the towed cards' shader close to: loose cards hung before the camera, faces to it
	var loose := [c.call(1, 9), c.call(3, 9, 1), c.call(0, 9, 2), c.call(1, 9, 3)]
	for i in loose.size():
		var id := run.book_new("drift", [loose[i]])
		main.lanes.tow.drift(id, main.cam.project_position(root.get_visible_rect().size * Vector2(0.28 + 0.44 * (i % 2), 0.2 + 0.24 * (i / 2)), 34.0))
	await _frames(3)
	await _shot("towed_close")
