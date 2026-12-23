extends SceneTree
## Runs the territory game (RunState._tick_territory) over whole runs with no player and prints how often systems
## change hands, who holds what at the end, the free share and the biggest holder. With each bot: tools/card_sim.gd
## (its TERRITORY lines). Headless:
##   "$G" --headless --path . --audio-driver Dummy -s res://tools/territory_sim.gd -- --runs=20


func _init() -> void:
	var runs := 20
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--runs="):
			runs = int(a.substr(7))
	var ch: Array = []
	var lead: Array = []
	var free_min: Array = []
	var fails := 0
	for k in runs:
		var run := RunState.new(1000 + k)
		var lo := 1.0
		var top := 0
		while run.day < RunState.DAYS:
			run.advance(1.0)
			var free := 0
			for s in run.territory:
				free += 1 if int(run.territory[s].f) < 0 else 0
			lo = minf(lo, float(free) / run.territory.size())
			for f in 4:
				top = maxi(top, run._holdings(f))
		ch.append(run.changes)
		lead.append(top)
		free_min.append(lo)
		if k < 3:
			print("run %d: %d changes, biggest holder %d systems, free share at least %.2f" % [k, run.changes, top, lo])
			print("  ", "  ".join(run.news))
		for s in Data.SYSTEMS.size():
			if RunState.fixed_system(s) and Data.system_faction(s) != Data.start_faction(s):
				fails += 1
				print("FAIL fixed system moved: ", Data.system_name(s))
	ch.sort()
	lead.sort()
	free_min.sort()
	print("TERRITORY changes in %d runs: min %d median %d max %d; biggest holder median %d max %d; free share min %.2f median %.2f" % [
		runs, ch[0], ch[runs / 2], ch[-1], lead[runs / 2], lead[-1], free_min[0], free_min[runs / 2]])
	print("fails %d" % fails)
	quit()
