extends SceneTree
## Prints each side's ground for the territory game: its systems, the systems it borders (within FRONT_DIST), the free
## ones among them, how near, whose other systems border the same, spice worlds and the Emperor's systems near. Read-only.
##   "$G" --headless --path . --audio-driver Dummy -s res://tools/ground_probe.gd


func _init() -> void:
	var rs := RunState.new(1, 0)
	var terr: Array = rs.territory.keys()
	terr.sort()
	print("SYSTEMS in the war: %d" % terr.size())
	for s: int in terr:
		var near: Array = []
		for u in Data.SYSTEMS.size():
			if u != s and Data.system_pos(s).distance_to(Data.system_pos(u)) <= RunState.FRONT_DIST:
				near.append("%s(%s,%d)" % [Data.system_name(u), _who(u), int(Data.system_pos(s).distance_to(Data.system_pos(u)))])
		print("  %-10s %-3s spice=%s pull=%s near: %s" % [Data.system_name(s), _who(s), str(RunState._has_spice(s)),
			str(rs.territory[s].pull.map(func(x): return snappedf(x, 0.01))), ", ".join(near)])
	for f in 4:
		var own: Array = []
		for s in Data.SYSTEMS.size():
			if Data.start_faction(s) == f:
				own.append(s)
		var front: Array = []
		var free_n := 0
		var enemy_n := 0
		var spice_n := 0
		var dsum := 0.0
		for s: int in terr:
			if Data.start_faction(s) == f:
				continue
			var dmin := INF
			for u: int in own:
				dmin = minf(dmin, Data.system_pos(s).distance_to(Data.system_pos(u)))
			if dmin <= RunState.FRONT_DIST:
				front.append("%s%s%d" % [Data.system_name(s), "*" if RunState._has_spice(s) else "", int(dmin)])
				dsum += dmin
				if Data.start_faction(s) < 0:
					free_n += 1
				else:
					enemy_n += 1
				spice_n += 1 if RunState._has_spice(s) else 0
		var spread := 0.0
		for a: int in own:
			for b: int in own:
				spread = maxf(spread, Data.system_pos(a).distance_to(Data.system_pos(b)))
		var own_spice := 0
		for u: int in own:
			own_spice += 1 if RunState._has_spice(u) else 0
		print("SIDE %s: own %s spread %d own_spice %d | fronts %d (free %d, enemy %d, spice %d) mean %d | %s" % [
			Data.FACTIONS[f].name, ",".join(own.map(func(x): return Data.system_name(x))), int(spread), own_spice,
			front.size(), free_n, enemy_n, spice_n, int(dsum / maxf(1, front.size())), ", ".join(front)])
	_player_ground()
	quit()


func _who(s: int) -> String:
	if Data.imperial_system(s):
		return "E"
	var f := Data.start_faction(s)
	return "-" if f < 0 else String(Data.FACTIONS[f].name).substr(0, 2)


## Where a player of each side trades: systems within the bots' reach (2600) of each start planet, by holder.
func _player_ground() -> void:
	for f in 4:
		for p in Data.starts(f):
			var s0 := Data.planet_system(p)
			var l: Array = []
			for s in Data.SYSTEMS.size():
				var d := Data.planet_pos(p).distance_to(Data.system_pos(s))
				if d < 2600.0:
					l.append("%s(%s)" % [Data.system_name(s), _who(s)])
			print("START %s %s in %s: %s" % [Data.FACTIONS[f].name, Data.planet_name(p), Data.system_name(s0), ", ".join(l)])
