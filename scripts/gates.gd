class_name Gates
extends Node3D
## Wheel gates: long open tubes (the Wheel's model, spacing_guild.glb) in linked pairs, shortcuts between far
## systems (the user, 2026-12-21: "The wheel ship needs to be a much longer tube", "They should act as shortcuts
## between systems", "Rather than docking its a tube you fly through", then "It needs like a portal non euclidean
## feature get it?").
##
## A seamless portal, the usual way (after Donitzo's Simple Portal System for Godot 4 and the Portal games):
##   - Each pair's two tubes lie along the same line (from the one system toward the other), so going through is a
##     pure move by the gap between them: no turn, and the sky (at infinity) is the same on both sides.
##   - Halfway down each tube is an invisible plane; the two planes are one place. Crossing gate A's plane going one
##     way puts you crossing B's plane the same way: in through A's mouth, out of B's far mouth, heading on.
##   - The plane is drawn as a disc (a short closed drum, really) showing what a second camera sees: one placed at
##     the partner by the same move as the play camera here, its near distance set each frame to just short of the
##     partner's plane (Godot 4 has no oblique near plane; this is Donitzo's compromise). The disc's shader reads that
##     picture at the screen place (SCREEN_UV). The drum reaches a few units past the plane away from the camera, so
##     the play camera's own near plane never cuts a hole in it as the camera passes through.
##   - Each thing moves across on its OWN crossing: the ship when the ship crosses, the chase camera (which trails it)
##     when the camera does. Between the two the camera, still on this side, watches the ship through the disc, and
##     a ghost copy stands in for the half of the ship that is on the far side of the plane. So nothing pops.
##   - Phone cost: only the nearest mouth on screen within `portal_range` is drawn through, at `portal_scale` of the
##     screen's size, every frame when close and every third frame further off; any other mouth is a plain glow.
## Numbers, places, the pairing and the looks are Claude's picks (2026-12-21).

const MODEL := "spacing_guild"
const SCALE := 7.0 # the model is 71.3 long, bore 3.56-3.9 in radius, 6.5 outside (the carriers' widest, 17.5-21,
# passes with room: the carrier agent's numbers, 2026-12-21)
const HALF := 35.64 * SCALE # half the tube's length (~214)
const BORE := 3.5 * SCALE # the clear radius ships fly through (~21)
const DISC_R := 3.95 * SCALE # the portal disc, a little over the bore at mid-length so it meets the walls
const OUTER := 6.6 * SCALE # the hull's outside (~40)
const DRUM := 4.0 # how far the portal drum reaches past the plane
const DISC_LAYER := 1 << 19 # the discs are on render layer 20, which the portal camera never sees
const COL := Color(0.6, 0.45, 1.0)
# The toll (the user, 2026-12-22: "The high liners should charge a toll to pass through"): TOLL_BASE + TOLL_PER x the
# way a pair saves (the gap between its tubes). Claude's numbers, set against trade (DESIGN.md "Highliner tolls").
const TOLL_BASE := 40.0
const TOLL_PER := 0.04

var main: Main
var gates: Array[Dictionary] = [] # six, in pairs (0-1, 2-3, 4-5): {pos, axis, to (partner gate), sys (where it leads),
# home (its own end), layer, node, spin, disc, mat, point, k}; pos, axis, sys, home and layer change at each stop
var out_from_star := 660.0 # each gate's middle at least this far from its star; further when the system's planets
# reach out further, so the whole tube lies outside them (_out)
var gate_days := 1.0 # days that pass going through (was 2: then a short pair took longer than folding the gap)
var portal_range := 700.0 # drawn through within this of the camera (beyond: a glow)
var portal_scale := 0.5 # the portal picture's size, times the screen's
# The tubes shrink far off like the stations (the user, 2026-12-22: "the tuber ship highliners also need to srhink when
# far away"), measured from the NEAREST POINT OF THE HULL (the mouths are ~214 from the centre), straight or through
# the live mouth: true size within gate_near of it (well before the ship can reach a mouth or wall, even folding,
# since the fold drops out short of a gate), gate_min beyond gate_far, the same ratio for every unit flown between
var gate_near := 200.0
var gate_far := 2000.0
var gate_min := 0.04
var assist := 1.0 # how hard a ship lined up with a mouth is drawn onto the axis (0 none)
var cam_shift := Vector3.ZERO # the ship has gone through and the camera not yet: the ship's place minus this is
# where the camera follows (the gap between the two gates)
var live := -1 # the gate whose mouth shows the far side now, or -1
var _vp: SubViewport
var _pcam: Camera3D
var _frame := 0
var _cam_last := Vector3.INF
var _cam_gate := -1 # the gate whose plane the camera has still to cross (the ship went in there), or -1
var _ghost: Ship
var _ghost_kind := -1
var _bumped := 0.0
var _spin := 0.0


func build() -> void:
	for k in PAIRS * 2:
		gates.append({"pos": Vector3.ZERO, "axis": Vector3.FORWARD, "to": k ^ 1, "sys": -1, "home": -1, "layer": 0})
	_vp = SubViewport.new()
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_vp.handle_input_locally = false
	_vp.gui_disable_input = true
	add_child(_vp)
	_pcam = Camera3D.new()
	_pcam.cull_mask = 0xFFFFF & ~DISC_LAYER
	_vp.add_child(_pcam)
	# the scene's light as it is, untouched: the disc is drawn in the play view, which tonemaps and glows it once
	# (with the scene's own settings here too, the far side came out pale, tonemapped twice)
	var we := main.get_node_or_null("WorldEnvironment") as WorldEnvironment
	for c in main.get_children():
		if c is WorldEnvironment:
			we = c
	if we != null:
		var e := we.environment.duplicate() as Environment
		e.tonemap_mode = Environment.TONE_MAPPER_LINEAR
		e.glow_enabled = false
		_pcam.environment = e
	var shader := load("res://shaders/portal.gdshader") as Shader
	var drum := _drum_mesh()
	for i in gates.size():
		var g := gates[i]
		var n := Node3D.new()
		n.position = g["pos"]
		n.basis = Basis.looking_at(g["axis"], Vector3.UP) # local -Z along the axis
		add_child(n)
		var spin := Node3D.new()
		n.add_child(spin)
		var m := Models.fleet(MODEL)
		m.scale = Vector3.ONE * SCALE
		spin.add_child(m)
		var disc := MeshInstance3D.new()
		disc.mesh = drum
		disc.layers = DISC_LAYER
		disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat := ShaderMaterial.new()
		mat.shader = shader
		mat.set_shader_parameter("view", _vp.get_texture())
		mat.set_shader_parameter("glow_col", COL)
		disc.material_override = mat
		n.add_child(disc)
		var pt := Fx.sprite("glow", COL, 1.0)
		pt.position = g["pos"]
		add_child(pt)
		g["node"] = n
		g["spin"] = spin
		g["disc"] = disc
		g["mat"] = mat
		g["point"] = pt
		g["k"] = 1.0
		g["beacons"] = _beacons(n, i)
	_ghost = Ship.new()
	_ghost.hide()
	add_child(_ghost)
	_start(12345, 1.0) # (the title's; each run starts its own from its seed: _process)


## The blinking beacons either side of each mouth (they were lane outposts, fixed; now they ride with the tube): the
## lane satellites' beacon model at its outpost size, and a red glint that blinks with its lamp. Local to the tube's
## node (-Z along the axis), so they move, shrink and hide with it.
func _beacons(n: Node3D, i: int) -> Array:
	var out: Array = []
	var ps := load("res://assets/models/satellites/beacon.glb") as PackedScene
	if ps == null:
		return out
	for sgn in [-1.0, 1.0]:
		for side in [-1.0, 1.0]:
			if side != sgn: # (one each side, at opposite mouths)
				continue
			var b := ps.instantiate() as Node3D
			b.scale = Vector3.ONE * float(Lanes.SAT_R["beacon"]) / maxf(maxf(Main._model_box(b).size.x, Main._model_box(b).size.z) * 0.5, 0.01)
			b.position = Vector3(side * (OUTER + 25.0), 0.0, -sgn * (HALF + 30.0))
			n.add_child(b)
			var gl := Fx.sprite("glow", Color(1.0, 0.3, 0.25) * 1.6, 1.0)
			gl.position = b.position
			gl.scale = Vector3.ONE * 6.0
			n.add_child(gl)
			out.append({"node": b, "lamp": b.find_child("Lamp", true, false), "glint": gl, "phase": float(i) * 0.37 + sgn})
	return out


# ---------------------------------------------------------------- six highliners on the move
# The user, 2026-12-22: "There should only ever be 6, and they should move around the map", then "And they should do
# cross layer" and "They dont need ti always cross layers, it just should be allowed". Claude's picks (the
# coordinator's brief): three linked pairs. Each parks PARK_MIN-PARK_MAX days on its own clock, then both ends leave
# for a new pair of places: far apart, long unvisited, now and then Sol or the galactic core, from every layer alike
# (a pair's ends may be on two layers: going through then changes layer). Under way TRAVEL_MIN-TRAVEL_MAX days, when
# it can't be used. The placing rules are the ones fixed gates had: each tube just past its end's furthest planet on
# the line between the two ends (up to 50 degrees round where a neighbour is in the way), clear of other systems,
# 700 from any other tube of its layer, the pair 1200+ apart; and, where it can, off the trade lanes. The schedule
# comes from the run's seed and the day: stop n of pair p is picked by a generator seeded from (seed, p, n) out of
# what the galaxy looks like then (who stands where, which places were visited when). The one thing that moves a
# departure is the player: a tube never leaves with the ship in it, lined up for it, or inside a paid passage; it
# waits, and its next stop and the rest of its clock move on from when it went.
const PAIRS := 3
const PARK_MIN := 12.0 # days
const PARK_MAX := 20.0
const TRAVEL_MIN := 1.0
const TRAVEL_MAX := 2.0
const LEAVE_TIME := 5.0 # seconds: lights up, moves off along its axis, folds away
const ARRIVE_TIME := 5.0 # the same played backwards
const DRIFT := 520.0 # how far each tube runs out along its axis before it folds away
const HUB_CHANCE := 0.3 # a stop's pick leans to Sol or the core this often
const CORE := -1 # the galactic core as an end (not a system; on the middle layer)
const CORE_OUT := 900.0 # a core tube's middle this far from Sgr A*
const UNVISITED_CAP := 60.0 # days: a place not stood at for this long counts as never

enum P { PARKED, LEAVING, AWAY, ARRIVING }
## Per pair: {phase, t (seconds into leaving or arriving), n (stop number), a, b (ends: a system or CORE), since,
## until (days: parked from, leaves at), arrive (day it comes in), next (the stop it is going to: {a, b, pa, pb,
## axis}), pa, pb (where it parks now)}
var ships: Array[Dictionary] = []
var seed_now := 0
var visited := {} # end -> the last day a highliner stood there
var _sched_run: RunState # the run the schedule belongs to (a new run starts a new one)
var _reach_c := {}
var _lane_segs := {} # layer -> PackedVector3Array of lane segment ends (the trade lanes, fixed), for keeping tubes off them
var log_moves := false # tools: print each departure and arrival


## Is gate i there (parked, or leaving or arriving: not under way between stops)?
func here(i: int) -> bool:
	return i >= 0 and i < gates.size() and int(ships[i >> 1]["phase"]) != P.AWAY if not ships.is_empty() else false


## Is gate i parked (the only time it can be flown through or drawn through)?
func parked(i: int) -> bool:
	return not ships.is_empty() and int(ships[i >> 1]["phase"]) == P.PARKED


## Whether gate i is on the layer flown now and there (only those are met, flown through, drawn through or lurked by).
func on_layer(i: int) -> bool:
	return int(gates[i]["layer"]) == Data.current_layer and here(i)


## Days until gate i's highliner leaves (0 when it is leaving or away), and the day it comes in again when away.
func days_left(i: int) -> float:
	var sh := ships[i >> 1]
	if int(sh["phase"]) != P.PARKED or main == null or main.run == null:
		return 0.0
	return maxf(float(sh["until"]) - main.run.day, 0.0)


## For the chart (a03f's): each pair's places, link, days left and next stop. One row per pair:
## {phase ("parked", "leaving", "away", "arriving"), gates [i, j], pa, pb, la, lb (layers), a_name, b_name,
## days_left, next: {a_name, b_name, pa, pb, la, lb} once it is known (from leaving; for the last few days
## of a stop it is worked out ahead: NEXT_AHEAD), toll}
const NEXT_AHEAD := 3.0
func schedule() -> Array:
	var out: Array = []
	for p in ships.size():
		var sh := ships[p]
		var i := p * 2
		var row := {"phase": ["parked", "leaving", "away", "arriving"][int(sh["phase"])], "gates": [i, i + 1],
			"pa": gates[i]["pos"], "pb": gates[i + 1]["pos"], "la": int(gates[i]["layer"]), "lb": int(gates[i + 1]["layer"]),
			"a_name": dest_name(i + 1), "b_name": dest_name(i), "days_left": days_left(i), "toll": toll(i), "next": {}}
		var nx: Dictionary = sh.get("next", {})
		if nx.is_empty() and int(sh["phase"]) == P.PARKED and days_left(i) <= NEXT_AHEAD:
			nx = _peek_next(p)
		if not nx.is_empty():
			row["next"] = {"a_name": _end_name(int(nx["a"])), "b_name": _end_name(int(nx["b"])), "pa": nx["pa"], "pb": nx["pb"],
				"la": _end_layer(int(nx["a"])), "lb": _end_layer(int(nx["b"]))}
		out.append(row)
	return out


func _end_name(e: int) -> String:
	return "Core" if e == CORE else Data.system_name(e)


## Where gate i leads, by name: the system at its partner's end, or the core.
func dest_name(i: int) -> String:
	return _end_name(int(gates[i]["sys"]))


## A new schedule: three pairs placed one after another, their clocks staggered so they don't all leave together.
func _start(s: int, day: float) -> void:
	seed_now = s
	visited.clear()
	ships.clear()
	for p in PAIRS:
		ships.append({"phase": P.AWAY, "t": 0.0, "n": 0, "a": -2, "b": -2, "since": day, "until": day, "arrive": day, "next": {}})
	for p in PAIRS:
		var r := _rng(p, 0)
		var st := _pick(p, 0, day, r)
		var sh := ships[p]
		sh["next"] = st
		_arrive(p, day)
		sh["phase"] = P.PARKED
		sh["until"] = day + r.randf_range(PARK_MIN * 0.25, PARK_MAX) # (the first stop is part way through)
	for p in PAIRS:
		_set_node(p * 2)
		_set_node(p * 2 + 1)


func _rng(p: int, n: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash([seed_now, p, n])
	return r


## Stop n of pair p, picked on `day`: the ends and where the tubes stand. {a, b, pa, pb, axis}.
func _pick(p: int, n: int, day: float, r: RandomNumberGenerator) -> Dictionary:
	var ends: Array[int] = [CORE]
	for s in Data.SYSTEMS.size():
		ends.append(s)
	var held := {}
	for q in ships.size():
		if q == p:
			continue
		var o := ships[q]
		for e in [o["a"], o["b"]]:
			held[int(e)] = true
		var nx: Dictionary = o.get("next", {})
		if not nx.is_empty():
			held[int(nx["a"])] = true
			held[int(nx["b"])] = true
	var hub := r.randf() < HUB_CHANCE
	var cands: Array = []
	for x in ends.size():
		var a: int = ends[x]
		if held.has(a):
			continue
		for y in range(x + 1, ends.size()):
			var b: int = ends[y]
			if held.has(b) or (a == int(ships[p]["a"]) and b == int(ships[p]["b"])):
				continue
			var gap := _flat(_end_pos(a)).distance_to(_flat(_end_pos(b)))
			if gap < 1800.0:
				continue
			var un := minf(day - float(visited.get(a, -INF)), UNVISITED_CAP) + minf(day - float(visited.get(b, -INF)), UNVISITED_CAP)
			var score := gap / 1500.0 + un / 20.0 + r.randf() * 2.0
			if hub and (_is_hub(a) or _is_hub(b)):
				score += 3.0
			cands.append([score, a, b])
	cands.sort_custom(func(u, v): return u[0] > v[0])
	for lanes_too in [true, false]: # (off the lanes where it can; never no stop at all)
		for c in cands:
			var f := _fit(int(c[1]), int(c[2]), p, lanes_too)
			if not f.is_empty():
				return f
	return {}


func _is_hub(e: int) -> bool:
	return e == CORE or bool(Data.SYSTEMS[e].get("sol", false))


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


## Where a pair joining a and b stands, by the placing rules, or {} when nothing fits.
func _fit(a: int, b: int, p: int, lanes_too: bool) -> Dictionary:
	var dir := _flat(_end_pos(b) - _end_pos(a)).normalized()
	var la := _end_layer(a)
	var lb := _end_layer(b)
	for ta in [0.0, 25.0, -25.0, 50.0, -50.0]:
		for tb in [0.0, 25.0, -25.0, 50.0, -50.0]:
			var pa := _end_pos(a) + dir.rotated(Vector3.UP, deg_to_rad(ta)) * _end_out(a)
			var pb := _end_pos(b) - dir.rotated(Vector3.UP, deg_to_rad(tb)) * _end_out(b)
			if pa.distance_to(pb) < 1200.0 or pa.length() > Data.WORLD_EDGE - 200.0 or pb.length() > Data.WORLD_EDGE - 200.0:
				continue
			var axis := (pb - pa).normalized()
			if not (_clear_of_systems(pa, a, axis) and _clear_of_systems(pb, b, axis)):
				continue
			if not (_free_at(pa, axis, la, p) and _free_at(pb, -axis, lb, p)):
				continue
			if not (_clear_of_outposts(pa, axis, la) and _clear_of_outposts(pb, -axis, lb)):
				continue
			if lanes_too and not (_off_lanes(pa, axis, la) and _off_lanes(pb, axis, lb)):
				continue
			return {"a": a, "b": b, "pa": pa, "pb": pb, "axis": axis}
	return {}


## No other pair's tube within 700 of a tube at p on that layer, where it stands or is going, along the way each runs
## out when it leaves or comes in (out: its way out, DRIFT long).
func _free_at(p: Vector3, out: Vector3, layer: int, own: int) -> bool:
	for q in ships.size():
		if q == own:
			continue
		var o := ships[q]
		var spots: Array = []
		if int(o["phase"]) != P.AWAY and o.has("pa"):
			spots.append([o["pa"], gates[q * 2]["axis"], int(gates[q * 2]["layer"])])
			spots.append([o["pb"], -(gates[q * 2]["axis"] as Vector3), int(gates[q * 2 + 1]["layer"])])
		var nx: Dictionary = o.get("next", {})
		if not nx.is_empty():
			spots.append([nx["pa"], nx["axis"], _end_layer(int(nx["a"]))])
			spots.append([nx["pb"], -(nx["axis"] as Vector3), _end_layer(int(nx["b"]))])
		for sp in spots:
			if int(sp[2]) != layer:
				continue
			var c := Geometry3D.get_closest_points_between_segments(p, p + out * DRIFT, sp[0], (sp[0] as Vector3) + (sp[1] as Vector3) * DRIFT)
			if (c[0] as Vector3).distance_to(c[1]) < 700.0:
				return false
	return true


## The tube at p (and the way it runs out along out when it leaves) keeps clear of stations and waystations of its
## layer (a capital's station can stand past its system's planets).
func _clear_of_outposts(p: Vector3, out: Vector3, layer: int) -> bool:
	if main == null or main.lanes == null:
		return true
	var a0 := p - out * (HALF + 60.0)
	var a1 := p + out * (HALF + DRIFT)
	for o in main.lanes.outposts:
		if int(o.get("layer", 0)) != layer or not String(o["kind"]).ends_with("station"):
			continue
		var c: Vector3 = o["pos"]
		var q := Geometry3D.get_closest_point_to_segment(_flat(c), a0, a1)
		if q.distance_to(_flat(c)) < OUTER + float(o["rim"]) + 60.0:
			return false
	return true


## The tube at p along axis keeps clear of the trade lanes of its layer (they were laid before, round the planets).
func _off_lanes(p: Vector3, axis: Vector3, layer: int) -> bool:
	if main == null or main.lanes == null:
		return true
	if not _lane_segs.has(layer):
		var segs := PackedVector3Array()
		for r in main.lanes.routes:
			if int(r.get("layer", 0)) != layer or String(r["kind"]) not in ["lane", "spice"]:
				continue
			var pts: Array = r["pts"]
			for k in pts.size() - 1:
				segs.append(pts[k])
				segs.append(pts[k + 1])
		_lane_segs[layer] = segs
	var segs: PackedVector3Array = _lane_segs[layer]
	var a0 := p - axis * (HALF + 60.0)
	var a1 := p + axis * (HALF + 60.0)
	var room := OUTER + 70.0
	for k in range(0, segs.size(), 2):
		var c := Geometry3D.get_closest_points_between_segments(a0, a1, segs[k], segs[k + 1])
		if (c[0] as Vector3).distance_to(c[1]) < room:
			return false
	return true


## The next stop of pair p as it would be picked now (for the chart, ahead of leaving; the same pick if nothing
## changes before it goes).
func _peek_next(p: int) -> Dictionary:
	var sh := ships[p]
	if not sh.has("peek") or int(sh["peek_n"]) != int(sh["n"]) + 1 or main.run == null:
		sh["peek"] = _pick(p, int(sh["n"]) + 1, float(sh["until"]), _rng(p, int(sh["n"]) + 1))
		sh["peek_n"] = int(sh["n"]) + 1
	return sh["peek"]


## Pair p comes in at its next stop: the ends, places and layers are set, and those places count as visited.
func _arrive(p: int, day: float) -> void:
	var sh := ships[p]
	var st: Dictionary = sh["next"]
	sh["next"] = {}
	sh.erase("peek")
	if st.is_empty():
		return
	sh["a"] = st["a"]
	sh["b"] = st["b"]
	sh["pa"] = st["pa"]
	sh["pb"] = st["pb"]
	visited[int(st["a"])] = day
	visited[int(st["b"])] = day
	var i := p * 2
	for k in 2:
		var g := gates[i + k]
		var own: int = st["a"] if k == 0 else st["b"]
		var other: int = st["b"] if k == 0 else st["a"]
		g["pos"] = st["pa"] if k == 0 else st["pb"]
		g["axis"] = st["axis"]
		g["home"] = own
		g["sys"] = other
		g["layer"] = _end_layer(own)
		_forget(i)


## Forget the toll states of pair i (a pair's tubes moved: nothing carries over).
func _forget(i: int) -> void:
	var pr := pair(i)
	if _paid == pr:
		_paid = -1
	if _granted == pr:
		_granted = -1
	if _asked == pr:
		_asked = -1
	_shut.erase(pr)


## Gate i's node to where the gate stands, turned along its axis.
func _set_node(i: int) -> void:
	var g := gates[i]
	if not g.has("node"):
		return
	var n: Node3D = g["node"]
	n.position = g["pos"]
	n.basis = Basis.looking_at(g["axis"], Vector3.UP)


## Each frame: the clocks. A parked pair whose day has come leaves unless the player is with it; one away comes in on
## its day unless the player is where it would stand. Leaving and arriving run in seconds while the game runs.
func _sched_step(delta: float) -> void:
	if main.run != null and main.run != _sched_run:
		_sched_run = main.run
		_start(main.rng.randi(), main.run.day)
	var day: float = main.run.day if main.run != null else 1.0
	var holds: bool = main.state == Main.S.POPUP or main.state == Main.S.MAP
	for p in ships.size():
		var sh := ships[p]
		match int(sh["phase"]):
			P.PARKED:
				if day >= float(sh["until"]) and not _engaged(p) and not holds:
					sh["n"] = int(sh["n"]) + 1
					var r := _rng(p, int(sh["n"]))
					sh["next"] = _pick(p, int(sh["n"]), day, r)
					sh["travel"] = r.randf_range(TRAVEL_MIN, TRAVEL_MAX)
					sh["park"] = r.randf_range(PARK_MIN, PARK_MAX)
					sh["phase"] = P.LEAVING
					sh["t"] = 0.0
					_forget(p * 2)
					if log_moves:
						print("HIGHLINER leaves pair %d day %.2f from %s-%s" % [p, day, _end_name(int(sh["a"])), _end_name(int(sh["b"]))])
			P.LEAVING:
				if not holds:
					sh["t"] = float(sh["t"]) + delta
				_move(p, float(sh["t"]) / LEAVE_TIME, true)
				_bow(p, delta, true, holds)
				if float(sh["t"]) >= LEAVE_TIME:
					_bow_end(p, true)
					sh["phase"] = P.AWAY
					sh["arrive"] = day + float(sh["travel"])
			P.AWAY:
				if day >= float(sh["arrive"]) and not holds and not _in_the_way(p):
					_arrive(p, day)
					sh["phase"] = P.ARRIVING
					sh["t"] = 0.0
					_set_node(p * 2)
					_set_node(p * 2 + 1)
					if log_moves:
						print("HIGHLINER arrives pair %d day %.2f at %s-%s layers %d,%d" % [p, day, _end_name(int(sh["a"])), _end_name(int(sh["b"])), int(gates[p * 2]["layer"]), int(gates[p * 2 + 1]["layer"])])
			P.ARRIVING:
				if not holds:
					sh["t"] = float(sh["t"]) + delta
				_move(p, 1.0 - float(sh["t"]) / ARRIVE_TIME, false)
				_bow(p, delta, false, holds)
				if float(sh["t"]) >= ARRIVE_TIME:
					_move(p, 0.0, false)
					_bow_end(p, false)
					sh["phase"] = P.PARKED
					sh["since"] = day
					sh["until"] = day + float(sh.get("park", PARK_MIN))


## The bow wave of a tube on the move (the coordinator's brief: "folds away with a short bow wave in the wake-lens
## style"): each tube of pair p on the layer flown and within BOW_NEAR of the ship drives a wave in the galaxy's wake
## (Galaxy.wake_drive), as strong as it is fast, the size of the tube as it folds. Claude's numbers.
const BOW_NEAR := 4000.0
const BOW_FULL := 150.0 # a tube this fast (units a second) makes a full-strength wave
const BOW_STRENGTH := 1.5 # its wave at full speed against a folding ship's (1; the wake caps at 1.5)
const BOW_RUN_ON := 120.0 # an arriving tube stops: its wave rolls on past it at least this fast and settles
const BOW_SETTLE := 2.5 # seconds a highliner's wave takes to settle (the ship's: Galaxy.FREE_SETTLE)
var _bow_last := {} # gate -> its place last frame


func _bow(p: int, delta: float, leaving: bool, holds: bool) -> void:
	if main.galaxy == null or holds or delta <= 0.0:
		return
	for k in 2:
		var i := p * 2 + k
		var g := gates[i]
		var at: Vector3 = g["pos"]
		var last: Vector3 = _bow_last.get(i, at)
		_bow_last[i] = at
		var near: bool = int(g["layer"]) == Data.current_layer and main.ship != null 				and _flat(main.ship.position).distance_to(at) < BOW_NEAR
		if not near:
			main.galaxy.wake_let_go(i, 0.0, 0.4)
			continue
		var v := (at - last) / delta
		var out := (g["axis"] as Vector3) * (1.0 if k == 0 else -1.0)
		var dir := out if leaving else -out
		var fold := float(g.get("fold", 1.0))
		var w := BOW_STRENGTH * smoothstep(0.0, BOW_FULL, v.length()) * clampf(fold * 1.5, 0.0, 1.0)
		var half := Vector3(OUTER, OUTER, HALF) * maxf(fold, 0.1)
		main.galaxy.wake_drive(i, at, dir, v.length(), w, half, delta)


func _bow_end(p: int, leaving: bool) -> void:
	for k in 2:
		_bow_last.erase(p * 2 + k)
		if main.galaxy != null:
			main.galaxy.wake_let_go(p * 2 + k, 0.0 if leaving else BOW_RUN_ON, BOW_SETTLE)


## Leaving (u 0..1) or arriving (u 1..0): each tube runs out along its axis, away from its own end, and folds away
## over the last fifth. The place is the gate's own (walls, solids and marks follow it); `fold` scales it to nothing.
func _move(p: int, u: float, leaving: bool) -> void:
	u = clampf(u, 0.0, 1.0)
	var sh := ships[p]
	var go := smoothstep(0.15, 0.85, u)
	go = go * go # (gathers speed)
	for k in 2:
		var g := gates[p * 2 + k]
		var base: Vector3 = sh["pa"] if k == 0 else sh["pb"]
		var out := (g["axis"] as Vector3) * (1.0 if k == 0 else -1.0)
		g["pos"] = base + out * DRIFT * go
		g["fold"] = 1.0 - smoothstep(0.8, 1.0, u)
		g["lit"] = smoothstep(0.0, 0.15, u) # (lights up first)
		if g.has("node"):
			(g["node"] as Node3D).position = g["pos"]


## Is the player with pair p: inside or at a tube, lined up for a mouth, inside a paid or granted passage, being hailed,
## or with the camera still on the far side of one?
func _engaged(p: int) -> bool:
	if main == null or main.run == null or main.ship == null or not main.ship.visible:
		return false
	var pr := p * 2
	if _paid == pr or _granted == pr or _asked == pr:
		return true
	if cam_shift != Vector3.ZERO and (_cam_gate >> 1) == p:
		return true
	var s := main.ship
	var f := s.forward()
	for k in 2:
		var i := pr + k
		if not on_layer(i):
			continue
		var r := _rel(i, s.position)
		var lat := (r[1] as Vector3).length()
		if absf(r[0]) < HALF + 60.0 and lat < OUTER + 30.0:
			return true
		var c := f.dot(gates[i]["axis"])
		if absf(c) >= 0.5 and lat < OUTER * 1.3:
			var along: float = r[0] * signf(c)
			if along <= -HALF and along >= -HALF - TOLL_AHEAD:
				return true
	return false


## Would pair p's next places land on or right by the player's ship (on its layer)? Then it comes in a little later.
func _in_the_way(p: int) -> bool:
	if main == null or main.ship == null or not main.ship.visible:
		return false
	var nx: Dictionary = ships[p]["next"]
	if nx.is_empty():
		return false
	for k in 2:
		var e: int = nx["a"] if k == 0 else nx["b"]
		if _end_layer(e) != Data.current_layer:
			continue
		var q: Vector3 = nx["pa"] if k == 0 else nx["pb"]
		var ax: Vector3 = nx["axis"]
		var rel := _flat(main.ship.position) - q
		var along := rel.dot(ax)
		if absf(along) < HALF + DRIFT + 120.0 and (rel - ax * along).length() < OUTER + 160.0:
			return true
	return false


func _end_layer(e: int) -> int:
	return 0 if e == CORE else Data.system_layer(e)


func _end_pos(e: int) -> Vector3:
	return Vector3.ZERO if e == CORE else Data.system_pos(e)


func _end_out(e: int) -> float:
	return CORE_OUT if e == CORE else _out(e)


## The whole tube at p (along axis) clear of every other system's planets and star, with room to fly round it.
func _clear_of_systems(p: Vector3, own: int, axis := Vector3.ZERO) -> bool:
	for s in Data.SYSTEMS.size():
		if s == own or Data.system_layer(s) != _end_layer(own):
			continue
		var c := Data.system_pos(s)
		var ab := axis * HALF * 2.0
		var a0 := p - axis * HALF
		var t := clampf((c - a0).dot(ab) / maxf(ab.length_squared(), 0.01), 0.0, 1.0)
		if (a0 + ab * t).distance_to(c) < _reach(s) + OUTER + 80.0:
			return false
	return true


## How far system s's planets and moons reach from its star (worked out once).
func _reach(s: int) -> float:
	if _reach_c.has(s):
		return _reach_c[s]
	var reach := Data.star_radius(s) * 2.0
	for i in Data.PLANETS.size():
		if Data.planet_system(i) == s:
			reach = maxf(reach, Data.planet_pos(i).distance_to(Data.system_pos(s)) + Data.planet_radius(i))
	_reach_c[s] = reach
	return reach


## and room to turn.
var _out_c := {}
func _out(s: int) -> float:
	if _out_c.has(s):
		return _out_c[s]
	var reach := 0.0
	for i in Data.PLANETS.size():
		if Data.planet_system(i) == s:
			reach = maxf(reach, Data.planet_pos(i).distance_to(Data.system_pos(s)) + Data.planet_radius(i))
	_out_c[s] = maxf(out_from_star, reach + HALF + 140.0)
	return _out_c[s]


## The portal drum: a closed cylinder from the plane (z 0) to z DRUM along local +Z, both windings (one shader
## program, no culling switch); UV.x carries the distance from the axis, 0..1.
func _drum_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 40
	var tris: Array = []
	for k in seg:
		var a0 := TAU * k / seg
		var a1 := TAU * (k + 1) / seg
		var p0 := Vector3(cos(a0), sin(a0), 0.0) * DISC_R
		var p1 := Vector3(cos(a1), sin(a1), 0.0) * DISC_R
		var dz := Vector3(0, 0, DRUM)
		tris.append([Vector3.ZERO, p0, p1]) # the face on the plane
		tris.append([dz, p1 + dz, p0 + dz]) # the far cap
		tris.append([p0, p0 + dz, p1 + dz]) # the side
		tris.append([p0, p1 + dz, p1])
	for t in tris:
		for order in [[0, 1, 2], [0, 2, 1]]:
			for j in order:
				var v: Vector3 = t[j]
				st.set_uv(Vector2(Vector2(v.x, v.y).length() / DISC_R, 0.0))
				st.add_vertex(v)
	return st.commit()


# ---------------------------------------------------------------- geometry

## Gold to pass through gate i's pair (the same either way): grows with the way it saves, rounded to tens.
func toll(i: int) -> int:
	if i < 0 or i >= gates.size():
		return 0
	return int(round((TOLL_BASE + offset(i).length() * TOLL_PER) / 10.0)) * 10


func offset(i: int) -> Vector3:
	return gates[gates[i]["to"]]["pos"] - gates[i]["pos"]


## The galaxy across a layer change. Its top lies LAYER_GAP under a layer below the middle but only UP_GAP over the
## upper one (Galaxy.place), so through a mouth whose far end is on another layer the galaxy is drawn off by m =
## (its height for the far layer + the far layer's drawn height) - its height here. Going down from the top layer
## (m < 0) it is let down inside the tube, as the ship nears the plane, so the far side is right by the crossing and
## nothing moves after. Going up (m > 0: let up inside the tube it would rise through the plane round the ship) it
## eases after the camera is across instead (Galaxy.ease_layer, ease_hold). The coordinator's call, Claude's plan.
func _galaxy_pre() -> float:
	if main.ship == null or not main.ship.visible or cam_shift != Vector3.ZERO or main.galaxy == null:
		return 0.0
	for i in gates.size():
		if not on_layer(i) or not parked(i):
			continue
		var dl := layer_step(i)
		if dl == 0:
			continue
		var r := _rel(i, _flat(main.ship.position))
		if absf(r[0]) > HALF or (r[1] as Vector3).length() > BORE:
			continue
		var lo := int(gates[i]["layer"])
		var m: float = main.galaxy.layer_height(lo + dl) + dl * Data.LAYER_GAP - main.galaxy.layer_height(lo)
		if m < 0.0:
			return m * smoothstep(HALF, 0.0, absf(r[0]))
	return 0.0


## The system the camera sees through the live mouth (drawn whole too, Main._scale_systems): the far end's, or, while
## the camera has still to cross after the ship, the near end's (the ship's side is already the active system).
func view_system() -> int:
	if live < 0:
		return -1
	var e := int(gates[live]["home"] if cam_shift != Vector3.ZERO else gates[live]["sys"])
	return e # (CORE is -1: nothing to draw)


## Is p in or right at a tube that is there, on the layer flown (no layer switch from there)?
func near_tube(p: Vector3) -> bool:
	for i in gates.size():
		if not on_layer(i):
			continue
		var r := _rel(i, _flat(p))
		if absf(r[0]) < HALF + 120.0 and (r[1] as Vector3).length() < OUTER + 60.0:
			return true
	return false


## Stop number of gate i's pair now (a planned passage keeps it, to tell when the tube has moved on).
func stop_of(i: int) -> int:
	return int(ships[i >> 1]["n"]) if i >= 0 and i < gates.size() else -1


## Is gate i still where a plan made at stop `stop` found it, and not gone (leaving or away)?
func still(i: int, stop: int) -> bool:
	return i >= 0 and i < gates.size() and stop_of(i) == stop and int(ships[i >> 1]["phase"]) in [P.PARKED, P.ARRIVING]


## The layers gate i's pair changes going in at i: the partner's layer less i's (0 for a pair on one layer).
func layer_step(i: int) -> int:
	return int(gates[gates[i]["to"]]["layer"]) - int(gates[i]["layer"])


## The move through gate i as drawn now: the gap on the plane, and the difference in the two ends' drawn heights.
func drawn_offset(i: int) -> Vector3:
	var o := offset(i)
	o.y = Data.layer_y(int(gates[gates[i]["to"]]["layer"]), main.layer_f) - Data.layer_y(int(gates[i]["layer"]), main.layer_f)
	return o


## The layer the far side of the live mouth is on when it is not the one flown (its ships, outposts and system are
## drawn too, so the view through it is right), else -99. Lanes and Main read it.
func peek_layer() -> int:
	if live < 0:
		return -99
	var l := int(gates[live]["layer"])
	var m := int(gates[gates[live]["to"]]["layer"])
	if l != Data.current_layer:
		return l
	return m if m != Data.current_layer else -99


## Along the axis from gate i's middle, and the way out from the axis (on the plane and up).
func _rel(i: int, p: Vector3) -> Array:
	var g := gates[i]
	var rel: Vector3 = p - g["pos"]
	var along := rel.dot(g["axis"])
	return [along, rel - (g["axis"] as Vector3) * along]


## Did something moving from a to b cross gate i's plane inside the bore (within r of the axis)?
func _crossed(i: int, a: Vector3, b: Vector3, r: float) -> bool:
	var g := gates[i]
	var sa: float = (a - (g["pos"] as Vector3)).dot(g["axis"])
	var sb: float = (b - (g["pos"] as Vector3)).dot(g["axis"])
	if (sa < 0.0) == (sb < 0.0):
		return false
	var p := a.lerp(b, sa / (sa - sb))
	return (p - g["pos"]).length() < r


## How far p seems from q: straight, or through the mouth now drawn through (so the far side looks as it will).
func seen(p: Vector3, q: Vector3) -> float:
	var d := p.distance_to(q)
	if live >= 0:
		d = minf(d, minf((p + offset(live)).distance_to(q), (p - offset(live)).distance_to(q)))
	return d


## How far p is from gate i's hull (0 inside the bore), straight or through the live mouth: what its drawn size
## goes by.
func hull_dist(i: int, p: Vector3) -> float:
	var best := _hull_dist(i, p)
	if live >= 0:
		best = minf(best, minf(_hull_dist(i, p + offset(live)), _hull_dist(i, p - offset(live))))
	return best


func _hull_dist(i: int, p: Vector3) -> float:
	var g := gates[i]
	var ax: Vector3 = g["axis"]
	var rel: Vector3 = p - (g["pos"] as Vector3)
	rel.y = 0.0
	var along := rel.dot(ax)
	var off := Vector2(absf(along) - HALF, (rel - ax * along).length() - OUTER)
	return Vector2(maxf(off.x, 0.0), maxf(off.y, 0.0)).length()


## How far the hull pushes a thing at p with radius pad out of its walls (zero if clear), for gate i.
func _wall_push(i: int, p: Vector3, pad: float) -> Vector3:
	var r := _rel(i, p)
	var along: float = r[0]
	var lat_v: Vector3 = r[1]
	var lat := lat_v.length()
	if absf(along) > HALF + pad or lat < BORE - pad or lat > OUTER + pad or lat < 0.001:
		return Vector3.ZERO
	var n := lat_v / lat
	var out_side := OUTER + pad - lat
	var in_bore := lat - (BORE - pad)
	var out_end := HALF + pad - absf(along)
	if in_bore <= out_side and in_bore <= out_end:
		return -n * in_bore # into the bore: the mouth's rim funnels a ship in
	if out_side <= out_end:
		return n * out_side
	return (gates[i]["axis"] as Vector3) * signf(along) * out_end


## Main._push_out: other ships slide off the hulls (the player's ship bumps, in step_ship).
func push(n: Node3D, pad: float) -> void:
	if n == main.ship:
		return
	for i in gates.size():
		if not on_layer(i):
			continue
		n.position += _wall_push(i, n.position, pad)


## Moves n through a gate if it crossed one going from a; the move made (zero if none).
func carry(n: Node3D, a: Vector3, r: float) -> Vector3:
	for i in gates.size():
		if not on_layer(i) or not parked(i) or layer_step(i) != 0:
			continue
		if _crossed(i, a, n.position, r):
			var o := offset(i)
			n.position += o
			return o
	return Vector3.ZERO


## The fold drive drops out short of a gate across its way, as of any body.
func blocks(s: Ship, lead: float) -> bool:
	var f := s.forward()
	for gi in gates.size():
		if not on_layer(gi):
			continue
		var g := gates[gi]
		for k in 5:
			var c: Vector3 = g["pos"] + (g["axis"] as Vector3) * HALF * (k / 2.0 - 1.0)
			var to := c - s.position
			var along := to.dot(f)
			if along > 0.0 and (to - f * along).length() < OUTER + 12.0 and along - OUTER < lead:
				return true
	return false


## The best way through a gate from a to b, if one saves at least `saving`: {g, sgn} (go in heading sgn x axis),
## or empty. Traders use it.
func route(a: Vector3, b: Vector3, saving := 300.0) -> Dictionary:
	var best := a.distance_to(b) - saving
	var out := {}
	for i in gates.size():
		if not on_layer(i) or not parked(i) or layer_step(i) != 0: # (other ships keep to their layer)
			continue
		var g := gates[i]
		var ax: Vector3 = g["axis"]
		var o := offset(i)
		for sgn in [-1.0, 1.0]:
			var entry: Vector3 = g["pos"] - ax * sgn * (HALF + 60.0)
			var exit: Vector3 = g["pos"] + o + ax * sgn * (HALF + 60.0)
			var d := a.distance_to(entry) + 2.0 * HALF + exit.distance_to(b)
			if d < best:
				best = d
				out = {"g": i, "sgn": sgn}
	return out


## Where to stand to go through gate i heading sgn x axis: just off its mouth.
func entry(i: int, sgn: float) -> Vector3:
	return gates[i]["pos"] - (gates[i]["axis"] as Vector3) * sgn * (HALF + 60.0)


## A mouth for pirates to lurk by within [rmin, rmax] of p, or Vector3.INF.
func lurk_spot(p: Vector3, rmin: float, rmax: float, rng: RandomNumberGenerator) -> Vector3:
	var picks: Array[Vector3] = []
	for gi in gates.size():
		if not on_layer(gi) or not parked(gi):
			continue
		var g := gates[gi]
		for sgn in [-1.0, 1.0]:
			var ax: Vector3 = g["axis"]
			var side := Vector3(-ax.z, 0.0, ax.x)
			var q: Vector3 = g["pos"] + ax * sgn * (HALF + 110.0) + side * rng.randf_range(-90.0, 90.0)
			var d := q.distance_to(p)
			if d > rmin and d < rmax:
				picks.append(q)
	return Vector3.INF if picks.is_empty() else picks[rng.randi_range(0, picks.size() - 1)]


# ---------------------------------------------------------------- the player's ship and camera

## Called by Main._fly after the ship moves (was: where it was): lines a ship up with a mouth it is flying into,
## bumps it off the hull, and moves it through a gate it crossed.
func step_ship(was: Vector3, delta: float) -> void:
	var s := main.ship
	if s.sphere or gates.is_empty():
		return
	_bumped = maxf(0.0, _bumped - delta)
	_toll_step(s, delta)
	_assist(s, delta)
	var pad: float = main.call("ship_beam") if main.has_method("ship_beam") else 3.0 * main.ship_size() # the hull's cross-section
	for i in gates.size():
		if not on_layer(i):
			continue
		var p := _wall_push(i, s.position, pad)
		if p.length() > 0.001:
			s.position += p
			var nrm := p.normalized()
			var f := s.forward()
			if f.dot(nrm) < 0.0:
				# glance off: lose the part of the heading into the wall, and some speed
				f = (f - nrm * f.dot(nrm) * 1.6).normalized()
				s.heading = atan2(-f.x, -f.z)
				s.rotation.y = s.heading
				if _bumped <= 0.0:
					s.speed *= 0.6
					main.shake = maxf(main.shake, 0.15)
					_bumped = 0.4
	for i in gates.size():
		if not on_layer(i):
			continue
		if _crossed(i, was, s.position, BORE):
			if not _may_pass(i):
				_refuse(i, was)
				break
			var o := offset(i)
			var dl := layer_step(i)
			s.position += o
			# the camera stays this side until it crosses itself: this side is now drawn dl layers off (Main.cross_layer)
			cam_shift += o + Vector3(0.0, dl * Data.LAYER_GAP, 0.0)
			_cam_gate = i
			if cam_shift.length() < 0.01: # (back through before the camera went: it never left this side)
				cam_shift = Vector3.ZERO
				_cam_gate = -1
			main.run.advance(gate_days)
			if dl != 0:
				main.cross_layer(int(gates[gates[i]["to"]]["layer"]))
				main.cam.position.y -= dl * Data.LAYER_GAP # (the camera, still this side, moves with this side's world)
			break
	_ghost_step()


# ---------------------------------------------------------------- tolls (the player's ship only; other ships pass free)
# The user, 2026-12-22: "The high liners should charge a toll to pass through". Claude's picks (the coordinator's brief):
# a toll per pair by the way it saves (toll()); the first time in a run the keeper hails as you line up for a mouth
# (pay / turn away); after that, flying in pays by itself with a "-N" readout. You pay at the crossing (the plane
# halfway down), once a passage: turning round inside, or back again before leaving both tubes, is free. Too poor (or
# turned away), the plane is a dim red field, solid as the walls, and you slide off it. Nothing traps anyone: the
# long way is always open, and backing out before the plane costs nothing.
const TOLL_AHEAD := 260.0 # the keeper speaks when a mouth you are lined up for is this near
const TOLL_CLEAR := 320.0 # a passage, a refusal or a question is forgotten once the ship is this far from both tubes
var _met_run: RunState # the run in which the keeper was paid once (after that, passing pays by itself)
var _granted := -1 # the pair (its lower gate) the player chose to pay for on this approach
var _paid := -1 # the pair paid for on this passage
var _asked := -1 # the pair the keeper has hailed about on this approach
var _shut := {} # pair -> true: shut to the player (turned away, or too poor) until the ship is clear of it
var _turn_left := 0.0 # turning away: seconds left of the turn, and the heading it turns to
var _turn_to := 0.0


## A pair is named by its lower gate.
func pair(i: int) -> int:
	return mini(i, int(gates[i]["to"]))


## Is gate i shut to the player now (refused, or a toll the gold can't meet)? Drawn as the red field.
func is_shut(i: int) -> bool:
	if main == null or main.run == null:
		return false
	var pr := pair(i)
	if pr == _paid or pr == _granted:
		return false
	return _shut.has(pr) or (main.run.gold < toll(i) and not main.bot)


func _at_pair(pr: int, p: Vector3) -> bool:
	return _hull_dist(pr, p) < TOLL_CLEAR or _hull_dist(int(gates[pr]["to"]), p) < TOLL_CLEAR


func _toll_step(s: Ship, delta: float) -> void:
	if _paid >= 0 and not _at_pair(_paid, s.position):
		_paid = -1
	if _granted >= 0 and not _at_pair(_granted, s.position):
		_granted = -1
	if _asked >= 0 and not _at_pair(_asked, s.position):
		_asked = -1
	for pr in _shut.keys():
		if not _at_pair(pr, s.position):
			_shut.erase(pr)
	if _turn_left > 0.0: # turning away: the ship comes about, the stick still steers on top
		_turn_left -= delta
		s.heading = lerp_angle(s.heading, _turn_to, 1.0 - exp(-delta * 3.5))
		s.rotation.y = s.heading
	if main.state != Main.S.FLY:
		return
	var f := s.forward()
	for i in gates.size():
		if not on_layer(i):
			continue
		var g := gates[i]
		var c := f.dot(g["axis"])
		if absf(c) < 0.5:
			continue
		var r := _rel(i, s.position)
		var along: float = r[0] * signf(c)
		if along > -HALF or along < -HALF - TOLL_AHEAD or (r[1] as Vector3).length() > OUTER * 1.3:
			continue
		_approach(i)
		return


## Lined up for gate i's mouth: grant (pays at the plane), hail (the first time in a run), or shut (too poor).
func _approach(i: int) -> void:
	var pr := pair(i)
	if not parked(i):
		return
	if pr == _paid or pr == _granted or _shut.has(pr) or pr == _asked:
		return
	var t := toll(i)
	if main.bot:
		_granted = pr
		return
	if main.run.gold < t:
		_shut[pr] = true
		main.hud.toast("cross", EncounterLines.line("toll_short", "keeper", main.rng, {"toll": t}), Color(1.0, 0.45, 0.35))
		return
	if _met_run == main.run:
		_granted = pr
		return
	_asked = pr
	_hail(i, t)


## The keeper's hail, the first time in a run: pay or turn away (the game holds, as every encounter box does).
func _hail(i: int, t: int) -> void:
	var pr := pair(i)
	var vars := {"toll": t, "dest": dest_name(i)}
	main.state = Main.S.POPUP
	main._talk().open({"bust": "trader", "color": COL, "name": EncounterLines.name_for("keeper", main.rng),
		"who": "Highliner Authority", "text": EncounterLines.line("toll_hail", "keeper", main.rng, vars), "choices": [
		{"text": EncounterLines.choice("toll_pay", vars), "note": "-%d" % t, "note_color": Icon.GOLD,
			"enabled": main.run.gold >= t, "reason": EncounterLines.REASONS["gold"],
			"reply": EncounterLines.line("toll_paid", "keeper", main.rng, vars), "do": _hail_pay.bind(pr)},
		{"text": EncounterLines.choice("turn_away"), "reply": EncounterLines.line("toll_away", "keeper", main.rng, vars),
			"do": _hail_away.bind(pr)},
	]})


func _hail_pay(pr: int) -> void:
	_granted = pr
	_met_run = main.run
	main._resume()


func _hail_away(pr: int) -> void:
	_shut[pr] = true
	var f := -main.ship.forward()
	_turn_to = atan2(-f.x, -f.z)
	_turn_left = 1.6
	main._resume()


## May the player's ship cross gate i's plane now? Charges the toll on the first crossing of a passage.
func _may_pass(i: int) -> bool:
	var pr := pair(i)
	if not parked(i):
		return false # (leaving or arriving: closed)
	if pr == _paid:
		return true
	if _shut.has(pr):
		return false
	var t := toll(i)
	if main.bot or pr == _granted or (_met_run == main.run and main.run.gold >= t):
		if main.run.gold < t and not main.bot:
			_shut[pr] = true
			return false
		if not main.bot:
			main.run.gold -= t
			main.hud.toast("coin", "-%d" % t, Icon.GOLD)
		_paid = pr
		_granted = -1
		return true
	_approach(i) # (came in from the side, never lined up: ask or shut now)
	return false


## The plane is shut: the ship stays this side and glances off it as off the walls.
func _refuse(i: int, was: Vector3) -> void:
	var s := main.ship
	s.position = was
	var ax: Vector3 = gates[i]["axis"]
	var f := s.forward()
	f = (f - ax * f.dot(ax) * 1.6).normalized()
	s.heading = atan2(-f.x, -f.z)
	s.rotation.y = s.heading
	if _bumped <= 0.0:
		s.speed *= 0.5
		main.shake = maxf(main.shake, 0.15)
		_bumped = 0.4


## A ship heading into a mouth (within ~35 degrees of the axis, inside 1.6 hull widths of it) is drawn onto the
## axis: it turns toward a point on the axis ahead, and slides in. Steering hard against it wins.
func _assist(s: Ship, delta: float) -> void:
	if assist <= 0.0:
		return
	var f := s.forward()
	for i in gates.size():
		if not on_layer(i):
			continue
		var g := gates[i]
		var ax: Vector3 = g["axis"]
		var c := f.dot(ax)
		if absf(c) < cos(deg_to_rad(35.0)) or is_shut(i) or not parked(i):
			continue # (a shut mouth draws nobody in)
		var sgn := signf(c)
		var r := _rel(i, s.position)
		var along: float = r[0] * sgn # negative before the middle
		var lat_v: Vector3 = r[1]
		if along > HALF or along < -HALF - 180.0 or lat_v.length() > OUTER * 1.6:
			continue
		var t := assist * (1.0 - clampf((-along - HALF) / 180.0, 0.0, 1.0)) * (1.0 - 0.7 * absf(s.steer))
		var aim: Vector3 = g["pos"] + ax * sgn * (r[0] * sgn + 60.0)
		var to := aim - s.position
		var want := atan2(-to.x, -to.z)
		s.heading = lerp_angle(s.heading, want, 1.0 - exp(-delta * 3.0 * t))
		s.rotation.y = s.heading
		s.position -= lat_v * minf(1.0, delta * 1.2 * t)
		return


## The half of the ship on the far side of a plane is drawn by a copy over there.
func _ghost_step() -> void:
	var s := main.ship
	if main.run != null and _ghost_kind != main.run.kind:
		_ghost_kind = main.run.kind
		_ghost.setup(Models.hull_ship(main.run.kind), Data.engine_for(String(Data.HULLS[main.run.kind]["model"])))
	var reach := 8.0 * main.ship_size()
	for i in gates.size():
		if not on_layer(i):
			continue
		var r := _rel(i, s.position)
		if absf(r[0]) < reach and (r[1] as Vector3).length() < BORE:
			_ghost.show()
			_ghost.transform = s.transform
			_ghost.position += drawn_offset(i)
			_ghost.model.rotation.z = s.model.rotation.z
			_ghost.glow.power = s.glow.power
			return
	_ghost.hide()


## Main._process, before the chase camera: into the ship's side of a gate, so the camera follows as if there.
func cam_in() -> void:
	if cam_shift == Vector3.ZERO:
		return
	# the camera is far from the plane it has still to cross (a dock, a tow, a long turn away): it just goes across
	var near := false
	if _cam_gate >= 0:
		var r := _rel(_cam_gate, _flat(main.cam.position))
		near = absf(r[0]) < HALF * 1.5 and (r[1] as Vector3).length() < OUTER * 2.0
	if not near:
		cam_shift = Vector3.ZERO
		_cam_gate = -1
		_cam_last = Vector3.INF
		return
	main.cam.position += cam_shift


## After the chase camera: back to the camera's own side (drawn on its own layer when the pair crosses layers), then
## across when it has crossed that plane itself.
func cam_out() -> void:
	var cam := main.cam
	cam.position -= cam_shift
	if _cam_last != Vector3.INF:
		for i in gates.size():
			if i != _cam_gate and not (cam_shift == Vector3.ZERO and on_layer(i) and parked(i) and layer_step(i) == 0):
				continue
			if _crossed(i, _flat(_cam_last), _flat(cam.position), OUTER):
				var o := offset(i) + Vector3(0.0, layer_step(i) * Data.LAYER_GAP, 0.0)
				cam.position += o
				cam_shift -= o
				if cam_shift.length() < 0.01:
					cam_shift = Vector3.ZERO
				_cam_gate = int(gates[i]["to"]) if cam_shift != Vector3.ZERO else -1
				break
	_cam_last = cam.position


## How high the chase camera rides near a gate: inside and just before one, low enough to pass through the bore.
func cam_up(up: float, p: Vector3) -> float:
	var t := 0.0
	for i in gates.size():
		if not on_layer(i):
			continue
		var r := _rel(i, p)
		if (r[1] as Vector3).length() > OUTER * 1.6:
			continue
		t = maxf(t, 1.0 - clampf((absf(r[0]) - HALF) / 160.0, 0.0, 1.0))
	return lerpf(up, minf(up, BORE * 0.55), t)


func reset() -> void:
	cam_shift = Vector3.ZERO
	_cam_gate = -1
	_cam_last = Vector3.INF
	_granted = -1
	_paid = -1
	_asked = -1
	_shut.clear()
	_turn_left = 0.0
	if _ghost != null:
		_ghost.hide()


# ---------------------------------------------------------------- drawing

func _process(delta: float) -> void:
	if gates.is_empty() or main == null or main.cam == null:
		return
	_sched_step(delta)
	if main.galaxy != null:
		main.galaxy.ease_hold = cam_shift != Vector3.ZERO
		main.galaxy.set_pre(_galaxy_pre())
	_frame += 1
	_spin += delta * 0.06 # the tubes turn slowly in place; both of a pair at once, so the far side matches
	var cam := main.cam
	var from := main.ship.position if main.ship.visible else Vector3(cam.position.x, 0.0, cam.position.z)
	if main.ship.visible:
		from -= cam_shift # what the camera sees is the camera's side
	# which mouth is drawn through: the nearest on screen in range
	live = -1
	var best := portal_range
	for i in gates.size():
		# the camera still has a plane to cross: that mouth (on the camera's side, maybe another layer) is the one
		if cam_shift != Vector3.ZERO and _cam_gate >= 0:
			if i != _cam_gate:
				continue
		elif not on_layer(i) or not parked(i):
			continue
		var g := gates[i]
		var d: float = _flat(cam.global_position).distance_to(g["pos"])
		if d - HALF > best:
			continue
		var ax: Vector3 = g["axis"]
		var gp: Vector3 = g["pos"] + Vector3(0.0, Data.layer_y(int(g["layer"]), main.layer_f), 0.0)
		if not (cam.is_position_in_frustum(gp) or cam.is_position_in_frustum(gp + ax * HALF) \
				or cam.is_position_in_frustum(gp - ax * HALF)):
			continue
		best = d - HALF
		live = i
	for i in gates.size():
		var g := gates[i]
		var d := seen(from, g["pos"])
		var k := pow(clampf(gate_min, 0.001, 1.0), clampf((hull_dist(i, from) - gate_near) / maxf(gate_far - gate_near, 1.0), 0.0, 1.0))
		g["k"] = k
		var n: Node3D = g["node"]
		n.scale = Vector3.ONE * maxf(k * float(g.get("fold", 1.0)), 0.0001)
		# another layer's gates are not there; over a switch the two layers' slide past at their drawn heights; the
		# far end of the live mouth (and the one the camera is still in) are drawn wherever they are
		var shown := here(i) and (absf(float(g["layer"]) - main.layer_f) < 1.0 or i == live or (live >= 0 and i == int(gates[live]["to"])))
		var lift := Data.layer_y(int(g["layer"]), main.layer_f)
		n.position.y = lift
		n.visible = shown and d < main.point_far
		(g["spin"] as Node3D).rotation.z = _spin
		var pt: MeshInstance3D = g["point"]
		pt.position.y = lift
		var p := smoothstep(main.point_far * 0.67, main.point_far, d)
		pt.visible = shown and p > 0.0 and float(g.get("fold", 1.0)) > 0.99
		pt.scale = Vector3.ONE * maxf(cam.global_position.distance_to(g["pos"]) * main.point_size * 0.6, 0.01)
		(pt.material_override as StandardMaterial3D).albedo_color = COL * (2.0 * p)
		var lit := float(g.get("lit", 0.0)) # leaving or arriving: the tube lights up
		(g["mat"] as ShaderMaterial).set_shader_parameter("glow_col", COL * (1.0 + 2.5 * lit))
		if n.visible and g.has("beacons"):
			var t := Time.get_ticks_msec() / 1000.0
			for bc in g["beacons"]:
				var on := fmod(t + float(bc["phase"]) + 10.0, 1.4) < 0.3 or lit > 0.0
				if bc["lamp"] != null:
					(bc["lamp"] as Node3D).visible = on
				(bc["glint"] as Node3D).visible = on
		# the drum reaches away from the camera
		var side := signf((cam.global_position - (g["pos"] as Vector3)).dot(g["axis"]))
		(g["disc"] as Node3D).scale = Vector3(1.0, 1.0, -side if side != 0.0 else 1.0)
		(g["mat"] as ShaderMaterial).set_shader_parameter("live", 1.0 if i == live else 0.0)
		var sk := move_toward(float(g.get("shut_k", 0.0)), 1.0 if is_shut(i) else 0.0, delta * 2.5)
		g["shut_k"] = sk
		(g["mat"] as ShaderMaterial).set_shader_parameter("shut", sk)
	_draw_portal()


func _draw_portal() -> void:
	if live < 0:
		_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	var cam := main.cam
	var size := Vector2i((Vector2(get_viewport().get_visible_rect().size) * portal_scale).round())
	if _vp.size != size:
		_vp.size = size
	var g := gates[live]
	_pcam.global_transform = Transform3D(cam.global_basis, cam.global_position + drawn_offset(live))
	_pcam.fov = cam.fov
	_pcam.keep_aspect = cam.keep_aspect
	_pcam.far = cam.far
	# near: just short of the partner's plane where the disc is nearest the camera (no oblique near plane in Godot 4)
	var f := -cam.global_basis.z
	var ax: Vector3 = g["axis"]
	var depth := ((g["pos"] as Vector3) + Vector3(0.0, Data.layer_y(int(g["layer"]), main.layer_f), 0.0) - cam.global_position).dot(f)
	var flat := (f - ax * f.dot(ax)).length()
	_pcam.near = maxf(0.05, depth - DISC_R * flat - 1.0)
	var d: float = _flat(cam.global_position).distance_to(g["pos"]) - HALF
	if d < 300.0 or _frame % 3 == 0:
		_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
