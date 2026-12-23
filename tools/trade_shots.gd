extends SceneTree
## The exchange (TradeExchange) driven by fake touches, with stills: nothing pending, mid drag, a deal that earns, one
## that costs, one you can't afford, a full hold; then buy, sell, mixed, drag back (toward the other half), the amount
## keys on the card, deny and accept on the deal row, scroll (along a half), a drag ending on launch, and the six-goods
## shelves (nothing bought where it isn't sold, a good you sell it shows in the shop), each checked against the run.
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x844 -s res://tools/trade_shots.gd -- --out=<dir> [--at=<planet name>]

var out := "user://trade_shots"
var at_name := ""
var main: Main
var ex: TradeExchange
var fails := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--at="):
			at_name = a.substr(5)
	DirAccess.make_dir_recursive_absolute(out)
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(name: String) -> void:
	if main != null and main.hud.port._exchange.entering() or not main.hud.port._exchange._fly.is_empty():
		main.hud.port._exchange.finish() # (stills of the screen at rest: the entrance and a deal's flight ended)
		for i in 3:
			await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var s := DisplayServer.window_get_size()
	var path := "%s/%dx%d_%s.png" % [out, s.x, s.y, name]
	img.save_png(path)
	print("SHOT ", path)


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


## A finger pulled from a to b in steps (stop: leave it down at b).
func _pull(a: Vector2, b: Vector2, steps := 10, lift := true) -> void:
	_touch(a, true)
	await _frames(2)
	for k in steps:
		_drag(a.lerp(b, (k + 1.0) / steps))
		await _frames(1)
	if lift:
		_touch(b, false)
		await _frames(3)


func _tap(a: Vector2) -> void:
	_touch(a, true)
	await _frames(2)
	_touch(a, false)
	await _frames(3)


func _row(side: int, g: int) -> Control:
	return ex._rows[side][g]["panel"]


## Scrolls a row into view first (short screens hold only a few), then gives its middle.
func _at(side: int, g: int) -> Vector2:
	(ex._cols[side]["scroll"] as ScrollContainer).ensure_control_visible(_row(side, g))
	await _frames(3)
	return _mid(_row(side, g))


func _mid(c: Control) -> Vector2:
	return c.get_global_rect().get_center()


func _col(side: int) -> Vector2:
	return _mid(ex._cols[side]["panel"])


func _check(what: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(20)
	main.start_run()
	main.traffic.enabled = false
	if at_name != "":
		for i in Data.PLANETS.size():
			if Data.planet_name(i) == at_name:
				main.docked_at = i
				main.hud.port.open(i)
	await _frames(30)
	var port: PortUI = main.hud.port
	port.show_tab(0)
	ex = port._exchange
	var run := main.run
	run.cargo[2] = 6 # some ore and spice aboard, so both sides have rows
	run.cargo[Data.SPICE] = 3
	run.paid[2] = 6 * 30
	port.refresh()
	await _frames(10)
	await _shot("plain")
	await _tap(Vector2(20, 20)) # (the first fake touch only wakes the pointer)
	var p := port.planet
	var stock := Data.stock(p)
	var sorted := stock.duplicate()
	sorted.sort()
	_check("the shop shows only its stock (%d kinds)" % stock.size(), ex._shown[1] == Array(sorted) and stock.size() <= Data.STOCK_MAX)
	var plain: Array[int] = [] # stocked goods that aren't spice or the ore aboard, cheapest first
	for g in stock:
		if not Data.is_spice(g) and g != 2:
			plain.append(g)
	plain.sort_custom(func(a: int, b: int) -> bool: return Data.good_base(a) < Data.good_base(b))
	var ga := plain[0]
	var gb := plain[1]
	var dear := plain[plain.size() - 1]
	var unsold := -1
	for g in Data.GOODS.size():
		if not Data.sells(p, g) and not Data.is_spice(g):
			unsold = g
	# buy: pull a good from the shop to the hold
	var g0 := run.gold
	await _pull(await _at(1, ga), _col(0))
	_check("drag buy pends one %s" % Data.GOODS[ga]["name"], ex.pending[ga] == 1 and run.gold == g0)
	await _frames(4)
	await _shot("costs")
	# the amount keys on the card: + then -
	var plus := ex._amount.find_child("Plus", true, false) as Control
	var minus := ex._amount.find_child("Minus", true, false) as Control
	await _frames(3)
	await _tap(_mid(plus))
	_check("+ on the card adds one", ex.pending[ga] == 2)
	_check("the count shows between - and +", ex._amount_n.text == "2")
	# plus and all stop at what money and space allow (selling in the deal makes room)
	var keep_gold := run.gold
	run.gold = run.price(p, ga) * 3 + run.price(p, ga) / 2
	ex._all(0, ga)
	var q0: Dictionary = ex.quote()
	var at_all: int = ex.pending[ga]
	await _tap(_mid(plus))
	_check("all stops at what fits (%d) and plus adds no more" % at_all, q0["gold_ok"] and q0["space_ok"] and ex.pending[ga] == at_all and at_all >= 1)
	ex.pending[2] = -run.cargo[2] # (sell all the ore: its money buys more)
	ex._all(0, ga)
	_check("selling in the same deal lets all buy more (%d)" % ex.pending[ga], ex.pending[ga] > at_all and ex.quote()["gold_ok"])
	ex.pending[2] = 0
	ex.pending[ga] = 2
	run.gold = keep_gold
	ex.refresh()
	await _tap(_mid(minus))
	_check("- on the card takes one", ex.pending[ga] == 1)
	# mid drag still: pick up another and hold it over the hold side
	await _pull(await _at(1, gb), _col(0), 10, false)
	await _frames(4)
	await _shot("mid_drag")
	_touch(_col(0), false)
	await _frames(3)
	_check("drop pends one %s" % Data.GOODS[gb]["name"], ex.pending[gb] == 1)
	# a drag that ends on launch drops nothing there and doesn't launch
	await _pull(await _at(1, gb), _mid(port._launch), 12)
	await _frames(3)
	_check("a drag ending on launch doesn't launch", main.state == Main.S.PORT)
	ex.pending[gb] = 1
	# sell: tap an ore in the hold
	await _tap(await _at(0, 2))
	_check("tap sells one ore", ex.pending[2] == -1)
	# drag back: pull the bought good (now on the hold side) back to the shop
	await _pull(await _at(0, ga), _col(1))
	_check("drag back cancels it", ex.pending[ga] == 0)
	# all: sell all the spice
	ex._all(1, Data.SPICE)
	await _frames(3)
	_check("all sells all spice", ex.pending[Data.SPICE] == -3)
	ex.pending[gb] = 0
	ex.refresh()
	await _frames(5)
	await _shot("earns")
	# a good it doesn't sell: can't be bought, by any path; one you sell it shows in the shop
	if unsold >= 0:
		_check("%s not sold here: move refuses" % Data.GOODS[unsold]["name"], not ex.move(1, unsold) and ex.pending[unsold] == 0)
		var r2 := RunState.new()
		r2.gold = 99999
		_check("RunState.buy refuses it", not r2.buy(p, unsold))
		run.cargo[unsold] = 1
		ex.refresh()
		await _frames(3)
		_check("not in the shop while held", not unsold in ex._shown[1])
		await _pull(await _at(0, unsold), _col(1))
		_check("sold to it, it shows in the shop", ex.pending[unsold] == -1 and unsold in ex._shown[1])
		_check("and can't be bought back past zero", ex.move(1, unsold) and not ex.move(1, unsold))
		run.cargo[unsold] = 0
		ex.refresh()
	# deny on the deal row drops everything
	await _tap(_mid(ex._clear_b))
	_check("deny clears the deal", not ex.pending.any(func(n: int) -> bool: return n != 0))
	# mixed, accepted with the seal: the quote must be what the trade does
	ex.move(0, 2)
	ex.move(0, 2)
	ex.move(1, ga)
	ex._all(1, Data.SPICE)
	await _frames(3)
	var q := ex.quote()
	var gold_before := run.gold
	await _tap(_mid(ex._ok_b))
	_check("accept mixed", run.gold == int(q["gold"]) and run.cargo[2] == 4 and run.cargo[ga] == 1 and run.cargo[Data.SPICE] == 0)
	print("mixed: pay ", q["pay"], " gold ", gold_before, " -> ", run.gold)
	# not enough money: buy far more of the dearest than the gold covers
	for k in 30:
		ex.move(1, dear)
	_check("taps stop at what money and space allow (%d)" % ex.pending[dear], ex.pending[dear] < 30 and ex.quote()["gold_ok"] and ex.quote()["space_ok"])
	ex.pending[dear] = 30 # (forced past it, as if prices moved: the screen still shows short and refuses)
	ex.refresh()
	await _frames(5)
	var q2 := ex.quote()
	_check("short of money blocks accept", not q2["gold_ok"] and ex._ok_b.disabled and not ex.approve())
	await _shot("short")
	ex.clear()
	# split vs whole: three in one exchange cost what three exchanges of one cost
	run.gold = 5000
	var saved: Array = (run.factors[p] as Array).duplicate()
	for k in 3:
		ex.move(1, dear)
	var whole := int(ex.quote()["pay"])
	ex.clear()
	var split := 0
	for k in 3:
		ex.move(1, dear)
		split += int(ex.quote()["pay"])
		ex.approve()
	_check("split costs the same as whole (%d vs %d)" % [whole, split], whole == split)
	run.factors[p] = saved
	# a full hold: one or more of every good, so the hold runs off its edge
	var keep_cargo := run.cargo.duplicate()
	for g in Data.GOODS.size():
		run.cargo[g] = 0
	var left := run.capacity()
	for g in Data.GOODS.size():
		run.cargo[g] = mini(left, 2 + g % 3)
		left -= run.cargo[g]
	port.refresh()
	await _frames(6)
	await _shot("full_hold")
	# scroll: a pull along the hold (sideways stacked, up-down side by side) scrolls it and moves nothing
	var sc := ex._cols[0]["scroll"] as ScrollContainer
	var before := ex.pending.duplicate()
	sc.scroll_horizontal = 0
	sc.scroll_vertical = 0
	await _frames(3)
	var s0 := sc.scroll_horizontal + sc.scroll_vertical
	var first := _mid(_row(0, 0))
	await _pull(first, first - (Vector2(260, 0) if ex.stacked else Vector2(0, 260)), 12)
	await _frames(20)
	var s1 := sc.scroll_horizontal + sc.scroll_vertical
	_check("scroll moves the hold (%d -> %d) and nothing pends" % [s0, s1], s1 > s0 and ex.pending == before)
	await _shot("scrolled")
	for g in Data.GOODS.size():
		run.cargo[g] = keep_cargo[g]
	port.refresh()
	await _frames(6)
	# spice grades: bought only where sold, sold anywhere, burned as fuel
	for g in Data.SPICES:
		run.gold = 5000
		ex.clear()
		var can := Data.sells(p, g)
		ex.move(1, g)
		ex.approve()
		_check("%s bought only if sold here (%s)" % [Data.GOODS[g]["name"], can], (run.cargo[g] >= 1) == can)
		run.cargo[g] = 1
		ex.move(0, g)
		ex.approve()
		_check("%s sold" % Data.GOODS[g]["name"], run.cargo[g] == 0)
		run.cargo[g] = 1
		run.fuel = run.fuel_max() - Data.fuel_per(g)
		run.fill(p)
		_check("%s crate fills the tank by %.1f" % [Data.GOODS[g]["name"], Data.fuel_per(g)], run.cargo[g] == 0 and run.fuel > run.fuel_max() - 0.01)
	run.fuel = 1.0
	var gbuy := run.gold
	run.fill(p)
	print("fill bought ", Data.GOODS[run.fuel_grade(p)]["name"], " here for ", gbuy - run.gold)
	_check("fill with no hold spice tops up", run.fuel > run.fuel_max() - 0.01)
	print("DONE fails=", fails)
	quit()
