extends SceneTree
## The spice grades' trade sums over the real map: for each grade, buying at its source and selling at every other
## market; for the other goods, the best cheap-to-dear pair. Prices at rest (no drift), one crate, and 20 crates
## sold in a row (each sale lowers the price by RunState.STEP). Distance on the map, straight.
## "$G" --headless --path . --audio-driver Dummy -s res://tools/spice_sums.gd

func _initialize() -> void:
	var run := RunState.new()
	for p in run.factors.size():
		for g in Data.GOODS.size():
			run.factors[p][g] = 1.0
	var ports := Data.markets()
	print("grade: base, fuel/crate, at source, (sell far: best place, distance, price, profit/crate, gold back per gold, profit per 1000 map units), 20 crates sold in a row")
	for g in Data.SPICES:
		var src := Data.spice_source(g)
		var buy := run.price(src, g)
		var rows := []
		for q in ports:
			if q == src:
				continue
			var d := Data.planet_pos(src).distance_to(Data.planet_pos(q))
			var sell := run.price(q, g)
			rows.append([sell - buy, q, d, sell])
		rows.sort_custom(func(a, b): return a[0] > b[0])
		var best: Array = rows[0]
		var twenty := 0.0
		for k in 20:
			twenty += float(best[3]) * pow(1.0 / RunState.STEP, k) - float(buy) * pow(RunState.STEP, k)
		var near: Array = rows[0]
		for r in rows:
			if float(r[2]) < float(near[2]):
				near = r
		print("%s (%s): base %d, fuel %.1f, source %d | best %s d=%d sell %d profit %d x%.2f per1000 %d | nearest port %s d=%d profit %d | 20 in a row %d | gold per tank unit at source %.0f" % [
			Data.GOODS[g]["name"], Data.planet_name(src), Data.good_base(g), Data.fuel_per(g), buy,
			Data.planet_name(best[1]), best[2], best[3], best[0], float(best[0]) / buy, float(best[0]) / maxf(float(best[2]), 1.0) * 1000.0,
			Data.planet_name(near[1]), near[2], near[0], twenty, buy / Data.fuel_per(g)])
	# the other goods: best pair anywhere
	for g in Data.GOODS.size():
		if Data.is_spice(g):
			continue
		var top := [-INF, 0, 0, 0.0]
		for p in ports:
			for q in ports:
				if p == q:
					continue
				var pr := run.price(q, g) - run.price(p, g)
				if pr > top[0]:
					top = [pr, p, q, Data.planet_pos(p).distance_to(Data.planet_pos(q))]
		print("%s: best %s -> %s d=%d profit %d x%.2f" % [Data.GOODS[g]["name"], Data.planet_name(top[1]), Data.planet_name(top[2]), top[3], top[0], float(top[0]) / run.price(top[1], g)])
	# refuelling: what an ordinary port's fill buys and the cost of a tank unit there
	var worst := 0.0
	var where := ""
	for p in ports:
		var b := run.fuel_grade(p)
		var each := run.price(p, b) / Data.fuel_per(b)
		if each > worst:
			worst = each
			where = "%s buys %s at %.0f a tank unit" % [Data.planet_name(p), Data.GOODS[b]["name"], each]
	var counts := {}
	for p in ports:
		var nm := String(Data.GOODS[run.fuel_grade(p)]["name"])
		counts[nm] = int(counts.get(nm, 0)) + 1
	print("fill buys, by port count: ", counts, " | dearest tank unit: ", where)
	quit()
