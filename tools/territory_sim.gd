extends SceneTree
## Runs the territory game (RunState._tick_territory) over whole runs with no player and prints how often systems
## change hands, how many in the first 20 days, who holds what at the end, the free share, the biggest holder and each
## faction's share of thrones (RunState.ALONE_WIN comes from this). With each bot: tools/card_sim.gd. Headless:
##   "$G" --headless --path . --audio-driver Dummy -s res://tools/territory_sim.gd -- --runs=40 [--days=110]


var SEED0 := 1000 # --seed0=N: first seed (fresh seeds for a check)


func _init() -> void:
	var runs := 40
	var tune := 0
	var tune_exp := 0.12
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--runs="):
			runs = int(a.substr(7))
		if a.begins_with("--days="):
			RunState.days_total = int(a.substr(7))
		if a.begins_with("--exp="):
			tune_exp = float(a.substr(6))
		if a.begins_with("--tune="):
			tune = int(a.substr(7))
		if a.begins_with("--drive="):
			RunState.CAMP_DRIVE = float(a.substr(8))
		if a.begins_with("--seed0="):
			SEED0 = int(a.substr(8))
		if a.begins_with("--stand="):
			RunState.STAND_K = float(a.substr(8))
		if a.begins_with("--stand_at="):
			RunState.STAND_AT = int(a.substr(11))
		if a.begins_with("--tire_at="):
			RunState.TIRE_AT = int(a.substr(10))
		if a.begins_with("--tire="):
			RunState.TIRE_K = float(a.substr(7))
		if a.begins_with("--hold="):
			RunState.CAMP_HOLD = float(a.substr(7))
		if a.begins_with("--reach="): # RunState.REACH_N (0 the old distance rule)
			RunState.REACH_N = int(a.substr(8))
		if a.begins_with("--camp_k="): # four numbers, comma separated
			RunState.CAMP_K = Array(a.substr(9).split(",")).map(func(x): return float(x))
		if a.begins_with("--give="): # e.g. --give=Tamsin:3,Sedge:0 (RunState.START_HELD)
			for kv in a.substr(7).split(","):
				RunState.START_HELD[kv.get_slice(":", 0)] = int(kv.get_slice(":", 1))
		if a.begins_with("--fac_k="):
			RunState.FAC_K = Array(a.substr(8).split(",")).map(func(x): return float(x))
	for r in tune:
		var w := _wins(runs)
		var mean := 0.0
		for f in 4:
			RunState.CAMP_K[f] = float(RunState.CAMP_K[f]) * pow(0.25 / maxf(0.04, float(w[f]) / runs), tune_exp)
			mean += float(RunState.CAMP_K[f]) / 4.0
		for f in 4:
			RunState.CAMP_K[f] = float(RunState.CAMP_K[f]) / mean
		print("TUNE %d wins %s -> CAMP_K %s" % [r, str(w), str(RunState.CAMP_K.map(func(x): return snappedf(x, 0.01)))])
	var ch: Array = []
	var early: Array = []
	var lead: Array = []
	var free_min: Array = []
	var wins := [0, 0, 0, 0]
	var margin: Array = []
	var fails := 0
	var cmax: Array = []
	var cmean: Array = []
	var spans: Array = [] # days each contest lasted
	var ends := {"taken": 0, "held": 0}
	var free60: Array = []
	var free90: Array = []
	var sworn_fl: Array = []
	var spice_fl: Array = []
	var ends_sz: Array = []
	var bounces := 0 # a system taken back by the side it fell from within 20 days
	for k in runs:
		var run := RunState.new(SEED0 + k)
		var lo := 1.0
		var top := 0
		var e := 0
		var cm := 0
		var csum := 0
		var open := {}
		var was := {}
		var sw := 0
		var prev := {}
		var when := {}
		var sp := 0
		for s in run.territory:
			was[s] = int(run.territory[s].f)
		while run.day < RunState.days_total:
			run.advance(1.0)
			var nc := 0
			for s in run.territory:
				var c := run.contested_by(s) >= 0
				nc += 1 if c else 0
				var fnow := int(run.territory[s].f)
				if c and not open.has(s):
					open[s] = [run.day, fnow]
				elif not c and open.has(s):
					spans.append(int(run.day - float(open[s][0])))
					ends["taken" if fnow != int(open[s][1]) else "held"] += 1
					open.erase(s)
				if fnow != int(was[s]):
					if prev.has(s) and int(prev[s]) == fnow and run.day - float(when[s]) <= 20.0:
						bounces += 1
					prev[s] = int(was[s])
					when[s] = run.day
					sw += 1 if int(was[s]) >= 0 and fnow >= 0 else 0
					sp += 1 if RunState._has_spice(s) else 0
					was[s] = fnow
			cm = maxi(cm, nc)
			csum += nc
			if int(run.day) == 60 or int(run.day) == 90:
				var fr := 0
				for s in run.territory:
					fr += 1 if int(run.territory[s].f) < 0 else 0
				(free60 if int(run.day) == 60 else free90).append(fr)
			if run.day <= 20.0:
				e = run.changes
			var free := 0
			for s in run.territory:
				free += 1 if int(run.territory[s].f) < 0 else 0
			lo = minf(lo, float(free) / run.territory.size())
			for f in 4:
				top = maxi(top, run._holdings(f))
		ch.append(run.changes)
		cmax.append(cm)
		cmean.append(float(csum) / RunState.days_total)
		sworn_fl.append(sw)
		spice_fl.append(sp)
		var es: Array = run.standing().duplicate()
		es.sort()
		es.reverse()
		ends_sz.append(es)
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
	print("SEAT_ONLY (a side ends with its seat alone) in %d of %d runs; under 3 in %d" % [ends_sz.filter(func(e): return int(e[-1]) < 2).size(), runs, ends_sz.filter(func(e): return int(e[-1]) < 3).size()])
	print("BOUNCES (a system back to the side it fell from within 20 days): %.1f a run" % [float(bounces) / runs])
	print("THRONE wins (Ossuren, Vael, Karst, Nacre): %s of %d; lead over second median %d, ties or 1 in %d runs" % [
		str(wins), runs, margin[runs / 2], margin.filter(func(m): return m <= 1).size()])
	for l: Array in [cmax, cmean, spans, free60, free90, sworn_fl, spice_fl]:
		l.sort()
	var fr0 := 0
	var r0 := RunState.new(1)
	for s in r0.territory:
		fr0 += 1 if int(r0.territory[s].f) < 0 else 0
	var n := spans.size()
	print("CONTESTED at once: max median %d (worst %d), mean %.1f; contests last median %d days (10%%-90%%: %d-%d), %d taken, %d held" % [
		cmax[runs / 2], cmax[-1], cmean[runs / 2], spans[n / 2] if n > 0 else 0, spans[n / 10] if n > 0 else 0,
		spans[n * 9 / 10] if n > 0 else 0, ends.taken, ends.held])
	print("FREE systems of %d: start %d, day 60 median %d, day 90 median %d; sworn-to-sworn flips median %d (%d-%d); spice world flips median %d" % [
		r0.territory.size(), fr0, free60[runs / 2] if not free60.is_empty() else -1, free90[runs / 2] if not free90.is_empty() else -1,
		sworn_fl[runs / 2], sworn_fl[0], sworn_fl[-1], spice_fl[runs / 2]])
	print("END sizes (largest first), first runs: %s" % str(ends_sz.slice(0, 8)))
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
