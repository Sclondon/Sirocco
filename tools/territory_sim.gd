extends SceneTree
## Runs the territory game (RunState._tick_territory) over whole runs with no player and prints how often systems
## change hands, how many in the first 20 days, who holds what at the end, the free share, the biggest holder and each
## faction's share of thrones (RunState.ALONE_WIN comes from this). With each bot: tools/card_sim.gd. Headless:
##   "$G" --headless --path . --audio-driver Dummy -s res://tools/territory_sim.gd -- --runs=40 [--days=110]


func _init() -> void:
	var runs := 40
	var tune := 0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--runs="):
			runs = int(a.substr(7))
		if a.begins_with("--days="):
			RunState.days_total = int(a.substr(7))
		if a.begins_with("--tune="):
			tune = int(a.substr(7))
	for r in tune:
		var w := _wins(runs)
		var mean := 0.0
		for f in 4:
			RunState.FAC_K[f] = float(RunState.FAC_K[f]) * pow(0.25 / maxf(0.04, float(w[f]) / runs), 0.12)
			mean += float(RunState.FAC_K[f]) / 4.0
		for f in 4:
			RunState.FAC_K[f] = float(RunState.FAC_K[f]) / mean
		print("TUNE %d wins %s -> FAC_K %s" % [r, str(w), str(RunState.FAC_K.map(func(x): return snappedf(x, 0.01)))])
	var ch: Array = []
	var early: Array = []
	var lead: Array = []
	var free_min: Array = []
	var wins := [0, 0, 0, 0]
	var margin: Array = []
	var fails := 0
	for k in runs:
		var run := RunState.new(1000 + k)
		var lo := 1.0
		var top := 0
		var e := 0
		while run.day < RunState.days_total:
			run.advance(1.0)
			if run.day <= 20.0:
				e = run.changes
			var free := 0
			for s in run.territory:
				free += 1 if int(run.territory[s].f) < 0 else 0
			lo = minf(lo, float(free) / run.territory.size())
			for f in 4:
				top = maxi(top, run._holdings(f))
		ch.append(run.changes)
		early.append(e)
		lead.append(top)
		free_min.append(lo)
		wins[run.throne()] += 1
		var st: Array = run.standing().duplicate()
		st.sort()
		margin.append(int(st[3]) - int(st[2]))
		if k < 3:
			print("run %d: %d changes (%d by day 20), biggest %d, free share >= %.2f, end %s" % [k, run.changes, e, top, lo, str(run.standing())])
			print("  ", "  ".join(run.news))
		for s in Data.SYSTEMS.size():
			if RunState.fixed_system(s) and Data.system_faction(s) != Data.start_faction(s):
				fails += 1
				print("FAIL fixed system moved: ", Data.system_name(s))
	ch.sort()
	early.sort()
	lead.sort()
	free_min.sort()
	margin.sort()
	print("TERRITORY %d days, %d runs: changes median %d (%d-%d), by day 20 median %d max %d; biggest holder median %d; free share min %.2f" % [
		RunState.days_total, runs, ch[runs / 2], ch[0], ch[-1], early[runs / 2], early[-1], lead[runs / 2], free_min[0]])
	print("THRONE wins (Ossuren, Vael, Karst, Nacre): %s of %d; lead over second median %d, ties or 1 in %d runs" % [
		str(wins), runs, margin[runs / 2], margin.filter(func(m): return m <= 1).size()])
	print("fails %d" % fails)
	quit()


func _wins(runs: int) -> Array:
	var w := [0, 0, 0, 0]
	for k in runs:
		var run := RunState.new(5000 + k)
		while run.day < RunState.days_total:
			run.advance(1.0)
		w[run.throne()] += 1
	return w
