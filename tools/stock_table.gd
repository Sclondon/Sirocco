extends SceneTree
## What every port sells (Data.stock: dev + res kinds, one to Data.STOCK_MAX) and the trade sums with it.
## Prints: a row per port (layer, system, goods sold); how many ports sell each good, per layer; the best runs (buy a
## hold of one good where it is sold, sell it at another port of the same layer: profit per crate and per day at
## cruise, prices at rest) from the start and over the whole map; and checks: no port sells more than STOCK_MAX, every
## good is sold somewhere, RunState.buy refuses what a port doesn't sell, refuelling works at every port.
## "$G" --headless --path . --audio-driver Dummy -s res://tools/stock_table.gd

var fails := 0


func _check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		print("FAIL ", what)


func _names(gs: Array) -> String:
	var out := PackedStringArray()
	for g in gs:
		out.append(String(Data.GOODS[g]["name"]))
	return ", ".join(out)


func _initialize() -> void:
	var run := RunState.new()
	for p in run.factors.size():
		for g in Data.GOODS.size():
			run.factors[p][g] = 1.0
	for g in Data.GOODS.size():
		run.mood[g] = 1.0
	var ports := Data.markets()
	var count := {}
	print("PORT layer | system | port | dev | res | sells")
	for p in ports:
		var s := Data.planet_system(p)
		var layer := Data.layer_for(Data.SYSTEMS[s]["b"], Data.SYSTEMS[s]["ly"])
		var st := Data.stock(p)
		_check(st.size() <= Data.STOCK_MAX and st.size() > 0, "%s sells %d kinds" % [Data.planet_name(p), st.size()])
		print("PORT %+d | %s | %s | %d | %d | %s" % [layer, Data.system_name(s), Data.planet_name(p), Data.port_dev(p), Data.port_res(p), _names(st)])
		for g in st:
			var k := "%d|%d" % [g, layer]
			count[k] = int(count.get(k, 0)) + 1
	print("GOOD good | ports selling it: all (upper / middle / lower)")
	for g in Data.GOODS.size():
		var up := int(count.get("%d|1" % g, 0))
		var mid := int(count.get("%d|0" % g, 0))
		var low := int(count.get("%d|-1" % g, 0))
		print("GOOD %s | %d (%d / %d / %d)" % [Data.GOODS[g]["name"], up + mid + low, up, mid, low])
		_check(up + mid + low >= 2, "%s sold at fewer than 2 ports" % Data.GOODS[g]["name"])
	# runs: one hold (20 crates, the start ship) bought at a port that sells it and sold at another on the same layer
	var runs := []
	for a in ports:
		var la := Data.layer_for(Data.SYSTEMS[Data.planet_system(a)]["b"], Data.SYSTEMS[Data.planet_system(a)]["ly"])
		for g in Data.stock(a):
			var buy := run.price(a, g)
			for b in ports:
				if b == a:
					continue
				var lb := Data.layer_for(Data.SYSTEMS[Data.planet_system(b)]["b"], Data.SYSTEMS[Data.planet_system(b)]["ly"])
				if lb != la:
					continue
				var gain := run.price(b, g) - buy
				if gain <= 0:
					continue
				var d := Data.planet_pos(a).distance_to(Data.planet_pos(b))
				var days := maxf(d / 160.0, 1.0) # (cruise 40 a second, 4 s a day; folding is faster on long legs)
				runs.append([gain * 20.0 / days, a, b, g, gain, days])
	runs.sort_custom(func(x, y): return x[0] > y[0])
	print("RUN best over the map (gold a day for a 20-crate hold, profit a crate, days)")
	for r in runs.slice(0, 12):
		print("RUN %s -> %s %s: %.0f a day, +%d a crate, %.1f days" % [Data.planet_name(r[1]), Data.planet_name(r[2]), Data.GOODS[r[3]]["name"], r[0], r[4], r[5]])
	var start := 0
	print("START best from %s" % Data.planet_name(start))
	var n := 0
	for r in runs:
		if r[1] == start:
			print("START %s -> %s %s: %.0f a day, +%d a crate, %.1f days" % [Data.planet_name(r[1]), Data.planet_name(r[2]), Data.GOODS[r[3]]["name"], r[0], r[4], r[5]])
			n += 1
			if n >= 6:
				break
	_check(n >= 3, "fewer than 3 good runs from the start")
	if runs.size() >= 5:
		print("SPREAD best %.0f a day against the 5th %.0f (x%.2f)" % [runs[0][0], runs[4][0], runs[0][0] / maxf(runs[4][0], 1.0)])
	# nothing bought where it isn't sold; refuelling everywhere
	for p in ports:
		for g in Data.GOODS.size():
			var r := RunState.new()
			r.gold = 100000
			var ok := r.buy(p, g)
			_check(ok == Data.sells(p, g), "%s %s buy %s" % [Data.planet_name(p), Data.GOODS[g]["name"], ok])
			r.buy_max(p, g)
			_check(Data.sells(p, g) or r.cargo[g] == 0, "%s %s buy_max" % [Data.planet_name(p), Data.GOODS[g]["name"]])
		var f := RunState.new()
		f.gold = 100000
		f.fuel = 0.0
		f.fill(p)
		_check(f.fuel > 0.0, "%s refuel" % Data.planet_name(p))
	print("STOCK DONE fails=%d" % fails)
	quit()
