extends SceneTree
## No card's hologram is drawn over a card that covers it (the user, 2026-12-24, on an iPhone: "The planets cards models
## show through on top of the cards im selling": a pair of Glass sold over the planet's second row, the Cerule marble of
## the card under them drawn on top). The user's case, then a hand card held over the table, then just after the seal
## (cards flying). For every model the stage shows, its box (from the stage's own spot) must not meet any card drawn
## over the card it stands on. Prints COVER lines and "COVER fails N"; stills <out>/<case>.png.
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x638 -s res://tools/holo_cover_check.gd -- --out=<dir>

var out := "user://holo_cover"
var main: Main
var port: PortUI
var ex: TradeExchange
var fails := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	_run()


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


func _dz(c: CanvasItem) -> int: # (as TradeExchange._draw_z, kept here so the old page can be run too)
	var z := 0
	var n: Node = c
	while n is CanvasItem:
		z += (n as CanvasItem).z_index
		if not (n as CanvasItem).z_as_relative:
			break
		n = n.get_parent()
	return z


func _box(c: Control, r: Rect2) -> Rect2:
	var xf := c.get_global_transform()
	var b := Rect2(xf * r.position, Vector2.ZERO)
	for p: Vector2 in [Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]:
		b = b.expand(xf * p)
	return b


## Every model on the stage against every card drawn over its own card. A model found covered is looked at again two
## frames later: one already shrinking away (TradeExchange._cov, ~0.11 s) is as it should be, after a sale above all, when
## the cards fly over the others; it fails only if it is still there and no smaller.
## Every card that carries a model (the planet's, the hand's whole ones, flying ones) and has no card drawn over its
## model has its model shown.
func _every(what: String) -> void:
	if not ("_placed" in ex):
		print("COVER (old trade page: no check) ", what)
		return
	var shown := {}
	var sx := ex._stage.get_global_transform()
	for slot: int in ex._placed:
		var c: GoodsCard = ex._placed[slot]
		var full: float = c.model_spot()[1] * c.get_global_transform().get_scale().y / sx.get_scale().y
		if float(ex._stage._spots[slot][1]) >= full * 0.5:
			shown[c] = true
	var all: Array = ex._hcards + ex._tcards
	for f in ex._fly:
		all.append(f["card"])
	var want: Array = []
	for t: GoodsCard in ex._tcards:
		if t.visible:
			want.append(t)
	for t: GoodsCard in ex._hcards:
		if t.visible and bool(t.get_meta("whole", true)):
			want.append(t)
	for f in ex._fly:
		want.append(f["card"])
	var bad := 0
	var n := 0
	for c: GoodsCard in want:
		if not c.is_visible_in_tree() or c.modulate.a < 0.3 or c.showing_back():
			continue
		var spot: Array = c.model_spot()
		var s: float = spot[1]
		var xf := c.get_global_transform()
		var mr := _box(c, Rect2((spot[0] as Vector2) - Vector2(s * 0.42, s * 0.52), Vector2(s * 0.84, s * 0.9)))
		var covered := false
		var cz := _dz(c)
		for o: GoodsCard in all:
			if o != c and o.is_visible_in_tree() and o.modulate.a >= 0.3:
				var oz := _dz(o)
				if (oz > cz or (oz == cz and o.is_greater_than(c))) and _box(o, Rect2(Vector2.ZERO, o.size)).intersects(mr):
					covered = true
					break
		if covered:
			continue
		n += 1
		if not shown.has(c):
			bad += 1
			print("COVER FAIL %s: %s (%s) has no model" % [what, c.kind, c.name])
	print("COVER %s %s: %d cards due a model, %d without" % ["ok  " if bad == 0 else "FAIL", what, n, bad])
	fails += 1 if bad > 0 else 0


func _check(what: String) -> void:
	if not ("_placed" in ex):
		print("COVER (old trade page: no check) ", what)
		return
	var st: HoloStage = ex._stage
	var sx := st.get_global_transform()
	var shown := 0
	var bad := 0
	var met: Array = [] # [slot, card, its size now, the card over it]
	for slot: int in ex._placed:
		var c: GoodsCard = ex._placed[slot]
		var spot: Array = st._spots[slot]
		var s: float = spot[1]
		if s <= 0.0:
			continue
		var full: float = c.model_spot()[1] * c.get_global_transform().get_scale().y / sx.get_scale().y
		if s < full * 0.5: # (shrinking out or in: allowed for its few frames)
			continue
		shown += 1
		var cen: Vector2 = sx * (spot[0] as Vector2)
		var k := sx.get_scale().y
		var mr := Rect2(cen + Vector2(-0.38 * s, -0.42 * s) * k, Vector2(0.76 * s, 0.8 * s) * k)
		var cz := _dz(c)
		var all: Array = ex._hcards + ex._tcards
		for f in ex._fly:
			all.append(f["card"])
		for o: GoodsCard in all:
			if o == c or not o.is_visible_in_tree() or o.modulate.a < 0.3:
				continue
			var oz := _dz(o)
			if (oz > cz or (oz == cz and o.is_greater_than(c))) and _box(o, Rect2(Vector2.ZERO, o.size)).intersects(mr):
				met.append([slot, c, s, o.kind])
				break
	if not met.is_empty():
		await _frames(2)
	for m: Array in met:
		var still: bool = ex._placed.get(m[0]) == m[1] and float(st._spots[m[0]][1]) >= float(m[2]) * 0.995
		if still:
			bad += 1
			print("COVER FAIL %s: %s's model under %s" % [what, m[1].kind, m[3]])
	print("COVER %s %s models shown %d, over a covering card %d" % ["ok  " if bad == 0 else "FAIL", what, shown, bad])
	fails += 1 if bad > 0 else 0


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
	var run := main.run
	var p := port.planet
	var g := func(good: int, suit: int) -> int: return Cards.make(suit, Cards.rank_of_good(good))
	# the user's table: Xenon, Relics, Silk over a second row with the Cerule marble in the middle; two Glass to sell
	run.tables[p] = [g.call(12, 0), g.call(6, 0), g.call(3, 3), g.call(2, 1), g.call(10, 2), g.call(13, 0)]
	run.used[p] = {}
	run.hand = [g.call(5, 2), g.call(5, 0), g.call(3, 0), g.call(0, 1)]
	run.hand_from = []
	for k in run.hand.size():
		run.hand_from.append([-1, -10.0, 0])
	run.gold = maxi(run.gold, 5000)
	run._sync()
	ex.clear()
	port.refresh()
	ex.enter(TradeExchange.ENTER_TIME)
	await _wait(TradeExchange.ENTER_TIME + 0.4)
	ex.finish()
	await _frames(6)
	ex.deal_cards([0, 1]) # the pair of Glass over the planet's second row
	await _wait(1.0)
	ex._finish_build()
	await _wait(0.4)
	await _check("the user's case: a pair sold over the marble")
	await _shot("cover_pair")
	ex.clear()
	await _wait(0.6)
	var hk := ex._order.find(2) # a hand card held over the table's second row
	var a: Vector2 = ex._hcards[hk].get_global_rect().get_center()
	var b: Vector2 = ex._tcards[4].get_global_rect().get_center()
	_touch(a, true)
	await _frames(2)
	for k in 14:
		_drag(a.lerp(b, (k + 1.0) / 14.0))
		await _frames(1)
	await _wait(0.4)
	await _check("a hand card held over the table")
	await _shot("cover_drag")
	_touch(b, false)
	await _wait(0.8)
	ex.clear()
	await _wait(0.5)
	ex.deal_cards([0, 1])
	await _wait(0.8)
	ex._finish_build()
	await _wait(0.5)
	ex.approve()
	for k in 8: # cards flying after the seal
		await _frames(3)
		await _check("flying after the seal %d" % k)
	# many of one good: two Ore in a short hand (each card whole), four on the table, more flying in after a deal; every
	# card that should carry a model and isn't covered has one (the release check, 2026-12-24: one of two Ore cards in
	# the hand had none for a while: the good's pool of stage slots was used up)
	await _wait(1.5)
	var ore := func(suit: int) -> int: return Cards.make(suit, Cards.rank_of_good(2))
	run.tables[p] = [ore.call(0), ore.call(1), ore.call(2), ore.call(3), g.call(3, 0), ore.call(0)]
	run.used[p] = {}
	run.hand = [ore.call(1), ore.call(2), g.call(0, 3)]
	run.hand_from = []
	for k in run.hand.size():
		run.hand_from.append([-1, -10.0, 0])
	run._sync()
	ex.clear()
	port.refresh()
	await _wait(0.8)
	_every("many Ore: two in the hand, five on the table")
	await _shot("many_ore")
	ex.toggle_take(0)
	ex.toggle_take(1)
	ex._finish_build()
	await _wait(0.8)
	_every("many Ore: two bought lying in the hand")
	ex.approve()
	for k in 6:
		await _frames(4)
		_every("many Ore: flying in %d" % k)
	await _wait(1.0)
	_every("many Ore: settled, four in the hand")
	await _shot("many_ore_after")
	if "_slot_of" in ex:
		var t0 := Time.get_ticks_usec()
		var sl: int = ex._stage.call("add_copy", "ore")
		print("POOL ore %d slots, stage %d holograms (base %d); one more copy %d us" % [(ex._slots["ore"] as Array).size(), ex._stage._items.size(), TradeExchange._model_names().size() * TradeExchange.COPIES, Time.get_ticks_usec() - t0])
		ex.call("_trim_models")
		await _frames(2)
		print("POOL after leaving: ore %d slots, stage %d holograms, slot %d gone" % [(ex._slots["ore"] as Array).size(), ex._stage._items.size(), sl])
	print("COVER fails %d" % fails)
	print("DONE")
	quit()
