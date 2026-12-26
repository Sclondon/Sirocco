extends SceneTree
## Pictures and a short clip of the special parts, treated cards and port rules on the trade page, the chart's card and
## the lore page, played by fake touches, with checks (the value lands on the quote, a touch skips the scoring, a second
## card is refused at a one-card port).
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x844 --fixed-fps 30 -s res://tools/variety_shots.gd -- --out=<dir> [--clip]
## --clip films one sale scoring and paying, frames at 30 fps into <out>/clip (under 5 s).

var out := "user://variety_shots"
var clip := false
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
	run.sated_until[port.planet] = 1e9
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
	_check("... one goes, at x5", not ex._ok_b.disabled and int(ex._q.net) == run.sell_value(port.planet, 1) * 5)
	ex.clear()

	# the chart's card and the lore page of a port with a rule
	var there := -1
	for q in Data.markets():
		if Data.planet_name(q) == "Cress":
			there = q
	run.port_rules = {there: "low"}
	port.launch()
	await _wait(2.5)
	main.hud.map.visible = true
	main.hud.map._pick(main.hud.map._sel_planet(there), true)
	await _frames(6)
	_check("the chart's card shows the rule", main.hud.map._card_rule.visible)
	main.hud.open_planet(there)
	await _frames(110)
	await _shot("lore_rule")
	print("FAILS %d" % fails)
	quit()
