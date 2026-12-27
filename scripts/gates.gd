class_name Gates
extends Node3D
## Wheel gates: long open tubes (the Wheel's model, highliner.glb) in linked pairs, shortcuts between far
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
# home (its own end), node, spin, disc, mat, point, k}; pos, axis, sys and home change at each stop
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
		gates.append({"pos": Vector3.ZERO, "axis": Vector3.FORWARD, "to": k ^ 1, "sys": -1, "home": -1})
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
		ShipRig.fit_tube(main, m, g) # (its shutters, wheels and engines)
		g["beacons"] = _beacons(n, i)
		_rig(g, n)
	_ghost = Ship.new()
	_ghost.hide()
	add_child(_ghost)
	_start(12345, 1.0) # (the title's; each run starts its own from its seed: _process)


## A highliner's running lights and engines (shown only while it closes, flies and opens): two rows of lights along
## the hull's flanks, run as a wave from end to end as it closes and sets off, then held; and at the end it flies
## away from, engines the size of houses (a ring of big glows and a long plume). Fx's sprite and plume setups, one
## material for the lights and one for the engines a tube (no new shader); a light's brightness is its size.
const LIGHTS := 9 # a row
const LIGHT_SIZE := 16.0
const LIGHT_COL := Color(0.75, 0.62, 1.0)
const ENGINE_COL := Color(0.62, 0.5, 1.0)
const ENGINE_SIZE := 70.0 # each of the four glows (the tube is ~80 across)
const PLUME_LEN := 420.0


func _rig(g: Dictionary, n: Node3D) -> void:
	var lights: Array = []
	var lm := Fx.sprite_mat("glow", LIGHT_COL * 2.2)
	for side in [-1.0, 1.0]:
		for k in LIGHTS:
			var l := Fx._mi(Fx.quad(), lm)
			l.position = Vector3(side * (OUTER + 3.0), 4.0, lerpf(-HALF * 0.92, HALF * 0.92, float(k) / (LIGHTS - 1)))
			l.scale = Vector3.ONE * 0.001
			l.visible = false
			n.add_child(l)
			lights.append(l)
	g["lights"] = lights
	var eng := Node3D.new() # (turned to the end it flies away from: +Z local, or -Z)
	n.add_child(eng)
	var em := Fx.sprite_mat("glow", ENGINE_COL * 2.5)
	var glows: Array = []
	for k in 4:
		var a := TAU * (k + 0.5) / 4.0
		var e := Fx._mi(Fx.quad(), em)
		e.position = Vector3(cos(a) * OUTER * 0.55, sin(a) * OUTER * 0.55, HALF + 6.0)
		e.scale = Vector3.ONE * 0.001
		eng.add_child(e)
		glows.append(e)
	var pl := Fx.plume("comet_tail", ENGINE_COL * 1.6, OUTER * 1.3, PLUME_LEN)
	pl.position = Vector3(0.0, 0.0, HALF + 4.0)
	eng.add_child(pl)
	eng.visible = false
	g["engine"] = eng
	g["glows"] = glows
	g["plume"] = pl


## Each frame: the lights' wave and the engines' burn (from _pose: lit, chase, burn).
func _rig_step(g: Dictionary, t: float) -> void:
	var lit := float(g.get("lit", 0.0))
	var chase := float(g.get("chase", 0.0))
	var lights: Array = g.get("lights", [])
	for j in lights.size():
		var l: MeshInstance3D = lights[j]
		var k := j % LIGHTS
		# the wave: a bright pulse running nose to tail every 1.2 s while it sets off, then a steady glow
		var run := 0.5 + 0.5 * cos(TAU * (t / 1.2 - float(k) / LIGHTS))
		var b := lit * lerpf(0.55, 0.3 + 1.2 * pow(run, 6.0), chase)
		l.visible = b > 0.02
		l.scale = Vector3.ONE * LIGHT_SIZE * b
	var burn := float(g.get("burn", 0.0))
	var eng: Node3D = g.get("engine")
	if eng == null:
		return
	eng.visible = burn > 0.01
	if not eng.visible:
		return
	# the end it flies away from: the tube's look is +-its way (dir), so the engines sit where -dir points
	var back_z := 1.0 if (g.get("dir", g["axis"]) as Vector3).dot(g.get("look", g["axis"])) >= 0.0 else -1.0
	eng.rotation.y = 0.0 if back_z > 0.0 else PI
	var flick := 0.92 + 0.08 * sin(t * 23.0 + float(g["to"]))
	for e: MeshInstance3D in g["glows"]:
		e.scale = Vector3.ONE * ENGINE_SIZE * burn * flick
	(g["plume"] as Node3D).scale = Vector3(OUTER * 1.3 * burn, OUTER * 1.3 * burn, PLUME_LEN * burn * flick)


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
			b.scale = Vector3.ONE * MOUTH_BEACON / maxf(maxf(Main._model_box(b).size.x, Main._model_box(b).size.z) * 0.5, 0.01)
			b.position = Vector3(side * (OUTER + 25.0), 0.0, -sgn * (HALF + 30.0))
			n.add_child(b)
			var gl := Fx.sprite("glow", Color(1.0, 0.3, 0.25) * 1.6, 1.0)
			gl.position = b.position
			gl.scale = Vector3.ONE * 6.0
			n.add_child(gl)
			out.append({"node": b, "lamp": b.find_child("Lamp", true, false), "glint": gl, "phase": float(i) * 0.37 + sgn})
	return out


# ---------------------------------------------------------------- six highliners on the move
# The user, 2026-12-22: "There should only ever be 6, and they should move around the map" (they crossed layers too
# until one plane, 2026-12-23: tag layers-v1); then, 2026-12-23: "Do the highliners teleport? They should actually move
# around". Claude's picks (the coordinator's brief): three linked pairs. Each parks PARK_MIN-PARK_MAX days on its own
# clock; then both ends close their mouths (the portal goes dark, lights run along the hull), swing slowly onto their
# courses and fly the whole way as ships, each its own way round anything solid (planned once a leg), at SPEED with a
# big slow bow wave; at the new place each turns to its new axis and waits dark, and the pair lights up and opens when
# the later one is in. New places are far apart, long unvisited, now and then Sol or the core, and near enough that a
# journey is at most about TRAVEL_SHARE of a tube's life (else the nearest that fits). The placing rules are the ones
# fixed gates had: each tube just past its end's furthest planet on the line between the two ends (up to 50 degrees
# round where a neighbour is in the way), clear of other systems, 700 from any other tube, the pair 1200+ apart; and,
# where it can, off the trade lanes. Everything is a sum of the run's seed and the day: stop n of pair p is picked by a
# generator seeded from (seed, p, n), and where a tube is on its way is its leg (planned when it leaves) at that day.
# The one thing that moves a departure is the player: a tube never leaves with the ship in it, lined up for it, or
# inside a paid passage; it waits, and its journey starts from when it went. Ships in its way are eased aside.
const PAIRS := 3
const PARK_MIN := 12.0 # days
const PARK_MAX := 20.0
const SPEED := 320.0 # units a day on its way (80 a second at 4 s a day: twice cruise)
const ACCEL := 0.8 # days to get up to SPEED, and to stop
const CLOSE_DAYS := 0.3 # the mouth goes dark, lights run along the hull
const SWING_DAYS := 0.8 # swings onto its course
const TURN_DAYS := 0.8 # at the new place: turns to its new axis (then waits dark for its partner)
const OPEN_DAYS := 0.3 # lights up and opens
const TRAVEL_SHARE := 0.33 # a journey (leaving to open) is at most about this share of a stop's life (park + journey)
const PICK_TRIES := 80 # stops tried (in score order) before taking the shortest journey found
const PATH_CLEAR := 90.0 # a tube's way keeps its hull this far off anything solid (past the thing's radius)
const PATH_STEP := 40.0 # its way is sampled this often (a smooth curve through the bends)
const PLAN_BUDGET := 1500 # microseconds a frame for planning a departure (a stop placed ~0.1-0.5 ms, a way ~0.4-2 ms)
const MOUTH_BEACON := 1.2 # half width of the beacon at each mouth (the satellites' beacon was this size; they shrank, these did not)
const GRID_CELL := 400.0 # the cell of the grid a way's points look up what is solid near them in
const AHEAD := 260.0 # ships this far ahead of a moving tube (and beside it) are eased aside
const NUDGE := 40.0 # at up to this many units a second
const DRIFT := 0.0 # (the old fold-away ran each tube out this far along its axis; gone since they fly)
const HUB_CHANCE := 0.3 # a stop's pick leans to Sol or the core this often
const CORE := -1 # the galactic core as an end (not a system)
const CORE_OUT := 900.0 # a core tube's middle this far from Sgr A*
const UNVISITED_CAP := 60.0 # days: a place not stood at for this long counts as never
const WAY_CLEAR := 450.0 # the straight way in before each mouth keeps this long clear of anything solid (the
# coordinator, 2026-12-23: a planet or station there shoved players off the axis; Claude's pick in their 400-500)
const WAY_PAD := 40.0 # and this far off its line, past the thing's own radius

enum P { PARKED, LEAVING, AWAY, ARRIVING }
## Per pair: {phase (PARKED; LEAVING: closing and swinging; AWAY: on its way, or turned in and waiting; ARRIVING:
## opening), n (stop number), a, b (ends: a system or CORE), since, until (days: parked from, leaves at), dep (the day it
## left), open_at (the day it opens at the new stop), legs (one a tube: {pts, cum, len, go, end, sgn, look0, look1}),
## next (the stop it is going to: {a, b, pa, pb, axis}), pa, pb (where it parks now)}
var ships: Array[Dictionary] = []
var seed_now := 0
var visited := {} # end -> the last day a highliner stood there
var _sched_run: RunState # the run the schedule belongs to (a new run starts a new one)
var _reach_c := {}
var _lane_segs := PackedVector3Array() # lane segment ends (the trade lanes, fixed), for keeping tubes off them
var _lane_box := PackedFloat32Array() # their boxes, four floats a segment
var _solid_cache: Array = [] # what is solid but tubes (Solids.all), read once a pick: the ways in keep clear of it
var _plan := {} # the departure being planned, a few frames: {p, n, day, park, pick (the pick in steps), legs}
var _queue: Array[int] = [] # pairs whose day has come, in order, waiting to be planned
var log_moves := false # tools: print each departure and arrival


## Is gate i at a stop (parked, closing or opening: not on its way between stops)? A tube on its way is still drawn,
## solid and met (moving(i)); only its mouths are shut.
func here(i: int) -> bool:
	return i >= 0 and i < gates.size() and not ships.is_empty() and not moving(i)


## Is gate i on its way (swinging onto its course, flying, or turning in and waiting at its new place)?
func moving(i: int) -> bool:
	if ships.is_empty() or i < 0 or i >= gates.size():
		return false
	var sh := ships[i >> 1]
	var ph := int(sh["phase"])
	if ph == P.AWAY:
		return true
	return ph == P.LEAVING and main != null and main.run != null and main.run.day >= float(sh["dep"]) + CLOSE_DAYS


## Days until gate i's pair opens at its next stop (0 unless it is on its way).
func days_to_open(i: int) -> float:
	var sh := ships[i >> 1]
	if int(sh["phase"]) in [P.PARKED, P.ARRIVING] or main == null or main.run == null:
		return 0.0
	return maxf(float(sh.get("open_at", main.run.day)) - main.run.day, 0.0)


## Is gate i parked (the only time it can be flown through or drawn through)?
func parked(i: int) -> bool:
	return not ships.is_empty() and int(ships[i >> 1]["phase"]) == P.PARKED


## Days until gate i's highliner leaves (0 when it is leaving or away), and the day it comes in again when away.
func days_left(i: int) -> float:
	var sh := ships[i >> 1]
	if int(sh["phase"]) != P.PARKED or main == null or main.run == null:
		return 0.0
	return maxf(float(sh["until"]) - main.run.day, 0.0)


## For the chart (a03f's): each pair's places, link, days left and next stop. One row per pair:
## {phase ("parked", "leaving", "away", "arriving"), gates [i, j], pa, pb, a_name, b_name,
## days_left, next: {a_name, b_name, pa, pb} once it is known (from leaving; for the last few days
## of a stop it is worked out ahead: NEXT_AHEAD), toll, eta (days until it opens at the next stop, while on its way)}.
## While on its way pa and pb are where the tubes are now.
const NEXT_AHEAD := 3.0
func schedule() -> Array:
	var out: Array = []
	for p in ships.size():
		var sh := ships[p]
		var i := p * 2
		var row := {"phase": ["parked", "leaving", "away", "arriving"][int(sh["phase"])], "gates": [i, i + 1],
			"pa": gates[i]["pos"], "pb": gates[i + 1]["pos"],
			"a_name": dest_name(i + 1), "b_name": dest_name(i), "days_left": days_left(i), "toll": toll(i), "next": {},
			"eta": days_to_open(i)}
		var nx: Dictionary = sh.get("next", {})
		if nx.is_empty() and int(sh["phase"]) == P.PARKED and days_left(i) <= NEXT_AHEAD:
			nx = _peek_next(p)
		if not nx.is_empty():
			row["next"] = {"a_name": _end_name(int(nx["a"])), "b_name": _end_name(int(nx["b"])), "pa": nx["pa"], "pb": nx["pb"]}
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
	_plan = {}
	_queue.clear()
	for p in PAIRS:
		ships.append({"phase": P.AWAY, "n": 0, "a": -2, "b": -2, "since": day, "until": day, "dep": day, "open_at": day, "next": {}, "legs": []})
	for p in PAIRS:
		var r := _rng(p, 0)
		var st := _pick(p, 0, day, r)
		var sh := ships[p]
		sh["next"] = st
		_arrive(p, day)
		sh["phase"] = P.PARKED
		sh["until"] = day + r.randf_range(PARK_MIN * 0.25, PARK_MAX) # (the first stop is part way through)
		for k in 2:
			gates[p * 2 + k]["look"] = st["axis"]
	for p in PAIRS:
		_set_node(p * 2)
		_set_node(p * 2 + 1)


func _rng(p: int, n: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash([seed_now, p, n])
	return r


## Stop n of pair p, picked on `day`: the ends and where the tubes stand. {a, b, pa, pb, axis}. With the pair parked
## somewhere (and `park`, the days it will stand at the new stop), a stop is taken only if the journey there is at
## most about TRAVEL_SHARE of the stop's life; failing that within PICK_TRIES, the shortest journey that fits. Its
## ends are matched to the tubes the shorter way round (gate 2p goes to pa).
func _pick(p: int, n: int, day: float, r: RandomNumberGenerator, park := 0.0) -> Dictionary:
	var pl := _pick_begin(p, n, day, r, park)
	_pick_step(pl, 1 << 30)
	return pl["st"]


## The start of a pick (the same rolls of r as picking at once): the stops in score order and what is solid. Then
## _pick_step until it is done.
func _pick_begin(p: int, n: int, day: float, r: RandomNumberGenerator, park := 0.0) -> Dictionary:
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
	var pl := {"p": p, "n": n, "day": day, "park": park, "cands": cands, "pass": 0, "ci": 0, "tries": 0,
		"best": {}, "best_t": INF, "limit": INF, "f": {}, "wa": -1.0, "st": {}, "done": false}
	_solid_cache = []
	if main != null:
		for sd: Array in Solids.all(main):
			if int(sd[3]) != -2: # (flattened once, with its box grown by its radius and WAY_PAD: a way outside it is clear of it)
				var f0 := _flat(sd[0])
				var f1 := _flat(sd[1])
				var m := float(sd[2]) + WAY_PAD + 1.0
				_solid_cache.append([f0, f1, float(sd[2]), minf(f0.x, f1.x) - m, maxf(f0.x, f1.x) + m, minf(f0.z, f1.z) - m, maxf(f0.z, f1.z) + m])
	pl["solid_cache"] = _solid_cache
	pl["route"] = _route_solids(p) # (what the ways go round, read once a departure)
	var sh := ships[p] if p < ships.size() else {}
	pl["from_a"] = sh.get("pa", Vector3.INF)
	pl["from_b"] = sh.get("pb", Vector3.INF)
	if park > 0.0 and pl["from_a"] != Vector3.INF:
		pl["limit"] = park * TRAVEL_SHARE / (1.0 - TRAVEL_SHARE) # (journey <= share x (park + journey))
	return pl


## Works on a pick until `budget` microseconds have gone (a stop placed or a way worked out a step); true once it
## is done, the stop in pl["st"] ({} if nothing fits). The same steps in the same order whatever the budget, so
## spreading a pick over frames gives the stop picking it at once would.
func _pick_step(pl: Dictionary, budget: int) -> bool:
	if pl["done"]:
		return true
	_solid_cache = pl["solid_cache"]
	var p: int = pl["p"]
	var cands: Array = pl["cands"]
	var limit: float = pl["limit"]
	var from_a: Vector3 = pl["from_a"]
	var from_b: Vector3 = pl["from_b"]
	var t0 := Time.get_ticks_usec()
	while Time.get_ticks_usec() - t0 < budget:
		var f: Dictionary = pl["f"]
		if not f.is_empty(): # (a stop the straight line allowed: its two ways, one a step)
			if float(pl["wa"]) < 0.0:
				pl["wa"] = _way_len(p, from_a, f["pa"], pl["route"])
				continue
			var t := journey_days(maxf(float(pl["wa"]), _way_len(p, from_b, f["pb"], pl["route"])))
			pl["f"] = {}
			pl["wa"] = -1.0
			if t <= limit:
				return _pick_end(pl, f)
			if _pick_tried(pl, f, t):
				return true
			continue
		if int(pl["ci"]) >= cands.size(): # (off the lanes where it can; never no stop at all)
			if int(pl["pass"]) == 1 or not (pl["best"] as Dictionary).is_empty():
				return _pick_end(pl, pl["best"])
			pl["pass"] = 1
			pl["ci"] = 0
			continue
		var c: Array = cands[int(pl["ci"])]
		pl["ci"] = int(pl["ci"]) + 1
		f = _fit(int(c[1]), int(c[2]), p, int(pl["pass"]) == 0)
		if f.is_empty():
			continue
		if limit == INF:
			return _pick_end(pl, f)
		f = _match(f, from_a, from_b)
		var t := journey_days(maxf(from_a.distance_to(f["pa"]), from_b.distance_to(f["pb"])))
		if t <= limit: # (the straight line says it may do: the ways as they will be flown decide)
			pl["f"] = f
			continue
		if _pick_tried(pl, f, t):
			return true
	return false


## One more stop tried that would take too long (t days): kept if the shortest yet; true when PICK_TRIES are used up.
func _pick_tried(pl: Dictionary, f: Dictionary, t: float) -> bool:
	if t < float(pl["best_t"]):
		pl["best_t"] = t
		pl["best"] = f
	pl["tries"] = int(pl["tries"]) + 1
	if int(pl["tries"]) >= PICK_TRIES:
		_pick_end(pl, pl["best"])
		return true
	return false


func _pick_end(pl: Dictionary, st: Dictionary) -> bool:
	pl["st"] = st
	pl["done"] = true
	return true


## The stop with its ends swapped if that makes the longer of the two tubes' journeys shorter.
func _match(f: Dictionary, from_a: Vector3, from_b: Vector3) -> Dictionary:
	var straight := maxf(from_a.distance_to(f["pa"]), from_b.distance_to(f["pb"]))
	var crossed := maxf(from_a.distance_to(f["pb"]), from_b.distance_to(f["pa"]))
	if crossed >= straight:
		return f
	return {"a": f["b"], "b": f["a"], "pa": f["pb"], "pb": f["pa"], "axis": -(f["axis"] as Vector3)}


func _way_len(p: int, a: Vector3, b: Vector3, ctx := {}) -> float:
	var pts := _route_round(p, _flat(a), _flat(b), ctx)
	var l := 0.0
	for k in range(1, pts.size()):
		l += pts[k].distance_to(pts[k - 1])
	return l


## Days from leaving to opening for a journey of `dist` (the longer of a pair's two ways).
static func journey_days(dist: float) -> float:
	return CLOSE_DAYS + SWING_DAYS + _fly_days(dist) + TURN_DAYS + OPEN_DAYS


static func _fly_days(dist: float) -> float:
	var a := minf(ACCEL, dist / SPEED) # (a short hop never gets up to full speed)
	return dist / SPEED + a


func _is_hub(e: int) -> bool:
	return e == CORE or bool(Data.SYSTEMS[e].get("sol", false))


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


## Where a pair joining a and b stands, by the placing rules, or {} when nothing fits.
func _fit(a: int, b: int, p: int, lanes_too: bool) -> Dictionary:
	var dir := _flat(_end_pos(b) - _end_pos(a)).normalized()
	var pbs: Array[Vector3] = [] # (each end's five places worked out once; an end past the edge fails every pairing)
	for tb in [0.0, 25.0, -25.0, 50.0, -50.0]:
		pbs.append(_end_pos(b) - dir.rotated(Vector3.UP, deg_to_rad(tb)) * _end_out(b))
	for ta in [0.0, 25.0, -25.0, 50.0, -50.0]:
		var pa := _end_pos(a) + dir.rotated(Vector3.UP, deg_to_rad(ta)) * _end_out(a)
		if pa.length() > Data.WORLD_EDGE - 200.0:
			continue
		for pb: Vector3 in pbs:
			if pa.distance_to(pb) < 1200.0 or pb.length() > Data.WORLD_EDGE - 200.0:
				continue
			var axis := (pb - pa).normalized()
			if not (_clear_of_systems(pa, a, axis) and _clear_of_systems(pb, b, axis)):
				continue
			if not (_free_at(pa, axis, p) and _free_at(pb, -axis, p)):
				continue
			if not (_clear_of_outposts(pa, axis) and _clear_of_outposts(pb, -axis)):
				continue
			if not (_way_clear(pa, -axis) and _way_clear(pb, axis)):
				continue
			if lanes_too and not (_off_lanes(pa, axis) and _off_lanes(pb, axis)):
				continue
			return {"a": a, "b": b, "pa": pa, "pb": pb, "axis": axis}
	return {}


## No other pair's tube within 700 of a tube at p, where it stands or is going, along the way each runs
## out when it leaves or comes in (out: its way out, DRIFT long).
func _free_at(p: Vector3, out: Vector3, own: int) -> bool:
	for q in ships.size():
		if q == own:
			continue
		var o := ships[q]
		var spots: Array = []
		if int(o["phase"]) != P.AWAY and o.has("pa"):
			spots.append([o["pa"], gates[q * 2]["axis"]])
			spots.append([o["pb"], -(gates[q * 2]["axis"] as Vector3)])
		var nx: Dictionary = o.get("next", {})
		if not nx.is_empty():
			spots.append([nx["pa"], nx["axis"]])
			spots.append([nx["pb"], -(nx["axis"] as Vector3)])
		for sp in spots:
			var c := Geometry3D.get_closest_points_between_segments(p, p + out * DRIFT, sp[0], (sp[0] as Vector3) + (sp[1] as Vector3) * DRIFT)
			if (c[0] as Vector3).distance_to(c[1]) < 700.0:
				return false
	return true


## The straight way in to the mouth of a tube at p that faces `back` (the side a ship comes from, and leaves by
## going the other way): WAY_CLEAR long, clear of every planet, sun, station and body by WAY_PAD (tubes not counted:
## _free_at keeps them apart).
func _way_clear(p: Vector3, back: Vector3) -> bool:
	var a0 := p + back * HALF
	var a1 := p + back * (HALF + WAY_CLEAR)
	if a1.length() > Data.WORLD_EDGE - 40.0:
		return false # (the way in ran past the map's edge, where the ship is held back: it could never line up)
	var x0 := minf(a0.x, a1.x)
	var x1 := maxf(a0.x, a1.x)
	var z0 := minf(a0.z, a1.z)
	var z1 := maxf(a0.z, a1.z)
	for sd: Array in _solid_cache:
		if x1 < float(sd[3]) or x0 > float(sd[4]) or z1 < float(sd[5]) or z0 > float(sd[6]):
			continue
		var c := Geometry3D.get_closest_points_between_segments(a0, a1, sd[0], sd[1])
		if (c[0] as Vector3).distance_to(c[1]) < float(sd[2]) + WAY_PAD:
			return false
	return true


## The tube at p (and the way it runs out along out when it leaves) keeps clear of stations and waystations (a
## capital's station can stand past its system's planets).
func _clear_of_outposts(p: Vector3, out: Vector3) -> bool:
	if main == null or main.lanes == null:
		return true
	var a0 := p - out * (HALF + 60.0)
	var a1 := p + out * (HALF + DRIFT)
	for o in main.lanes.outposts:
		if not String(o["kind"]).ends_with("station"):
			continue
		var c: Vector3 = o["pos"]
		var q := Geometry3D.get_closest_point_to_segment(_flat(c), a0, a1)
		if q.distance_to(_flat(c)) < OUTER + float(o["rim"]) + 60.0:
			return false
	return true


## The tube at p along axis keeps clear of the trade lanes (they were laid before, round the planets).
func _off_lanes(p: Vector3, axis: Vector3) -> bool:
	if main == null or main.lanes == null:
		return true
	if _lane_segs.is_empty():
		var segs := PackedVector3Array()
		for r in main.lanes.routes:
			if String(r["kind"]) not in ["lane", "spice"]:
				continue
			var pts: Array = r["pts"]
			for k in pts.size() - 1:
				segs.append(pts[k])
				segs.append(pts[k + 1])
		_lane_segs = segs
		_lane_box = PackedFloat32Array() # (each segment's box on the plane grown by the room: a tube outside it is off it)
		var m := OUTER + 70.0 + 1.0
		for k in range(0, segs.size(), 2):
			_lane_box.append_array([minf(segs[k].x, segs[k + 1].x) - m, maxf(segs[k].x, segs[k + 1].x) + m,
				minf(segs[k].z, segs[k + 1].z) - m, maxf(segs[k].z, segs[k + 1].z) + m])
	var segs := _lane_segs
	var bx := _lane_box
	var a0 := p - axis * (HALF + 60.0)
	var a1 := p + axis * (HALF + 60.0)
	var room := OUTER + 70.0
	var x0 := minf(a0.x, a1.x)
	var x1 := maxf(a0.x, a1.x)
	var z0 := minf(a0.z, a1.z)
	var z1 := maxf(a0.z, a1.z)
	for k in range(0, segs.size(), 2):
		var b := k * 2
		if x1 < bx[b] or x0 > bx[b + 1] or z1 < bx[b + 2] or z0 > bx[b + 3]:
			continue
		var c := Geometry3D.get_closest_points_between_segments(a0, a1, segs[k], segs[k + 1])
		if (c[0] as Vector3).distance_to(c[1]) < room:
			return false
	return true


## The next stop of pair p as it would be picked now (for the chart, ahead of leaving; the same pick if nothing
## changes before it goes).
func _peek_next(p: int) -> Dictionary:
	var sh := ships[p]
	if not sh.has("peek") or int(sh["peek_n"]) != int(sh["n"]) + 1 or main.run == null:
		# worked out over a few frames ({} meanwhile, as when nothing fits): all at once it froze the chart, zooming in
		var n := int(sh["n"]) + 1
		if int(sh.get("peek_pl_n", -1)) != n or main.run == null:
			var r := _rng(p, n)
			var park := r.randf_range(PARK_MIN, PARK_MAX)
			sh["peek_pl"] = _pick_begin(p, n, float(sh["until"]), r, park)
			sh["peek_pl_n"] = n
			return {}
		if not _pick_step(sh["peek_pl"], PEEK_USEC):
			return {}
		sh["peek"] = sh["peek_pl"]["st"]
		sh["peek_n"] = n
		sh.erase("peek_pl")
		sh.erase("peek_pl_n")
	return sh["peek"]


const PEEK_USEC := 1500 # a frame's work on a peek


## Pair p comes in at its next stop: the ends and places are set, and those places count as visited.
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
		var legs: Array = sh.get("legs", [])
		g["look"] = legs[k]["look1"] if k < legs.size() else st["axis"]
		g["home"] = own
		g["sys"] = other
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
	n.basis = Basis.looking_at(g.get("look", g["axis"]), Vector3.UP)


## Each frame: the clocks. A parked pair whose day has come leaves unless the player is with it (its journey is planned
## then: the next stop, each tube's way and times); on its way each tube is where its leg says at the day; it opens on
## the day the later of the two is turned in.
func _sched_step(delta: float) -> void:
	if main.run != null and main.run != _sched_run:
		_sched_run = main.run
		_start(main.rng.randi(), main.run.day)
	var day: float = main.run.day if main.run != null else 1.0
	var holds: bool = main.state == Main.S.POPUP or main.state == Main.S.MAP
	_plan_tick(holds)
	for p in ships.size():
		var sh := ships[p]
		match int(sh["phase"]):
			P.PARKED:
				if not sh.has("due") and day >= float(sh["until"]) and not _engaged(p) and not holds:
					sh["due"] = day # (its departure is planned over the next frames, then it leaves as of this day)
					_queue.append(p)
			P.LEAVING, P.AWAY:
				if int(sh["phase"]) == P.LEAVING and day >= float(sh["dep"]) + CLOSE_DAYS + SWING_DAYS:
					sh["phase"] = P.AWAY
				if day >= float(sh["open_at"]):
					_arrive(p, day)
					sh["phase"] = P.ARRIVING
					_bow_end(p, false)
					if log_moves:
						print("HIGHLINER opens pair %d day %.2f at %s-%s" % [p, day, _end_name(int(sh["a"])), _end_name(int(sh["b"]))])
			P.ARRIVING:
				if day >= float(sh["open_at"]) + OPEN_DAYS:
					sh["phase"] = P.PARKED
					sh["since"] = day
					sh["until"] = day + float(sh.get("park", PARK_MIN))
		_pose(p, day)
		if int(sh["phase"]) in [P.LEAVING, P.AWAY]:
			_bow(p, delta, holds)


## Pair p leaves on `day` at once: its next stop is picked, and each tube's way there planned (round anything solid,
## once). Tools call it; in play a departure is planned over a few frames (_plan_tick), to the same result.
func _leave(p: int, day: float) -> void:
	_queue.erase(p) # (a departure of its being planned over frames is dropped: this one is it)
	if not _plan.is_empty() and int(_plan["p"]) == p:
		_plan = {}
	var pl := _plan_begin(p, day)
	while not _plan_step(pl, 1 << 30):
		pass
	_plan_commit(pl)


## Each frame: some of the departure being planned (PLAN_BUDGET: picking a stop takes ~5-60 ms of work, too much for
## one frame), the next one waiting begun once it is done, and a planned one sent off unless the game holds. One at a
## time, in the order their days came, so each picks knowing where the one before is going, as if all left at once.
## A pair waiting here stays parked until it goes, then is on its way as of its day (sh["due"]); a day skip past
## several departures (being robbed skips days) plans them one after another over the next frames.
func _plan_tick(holds: bool) -> void:
	if _plan.is_empty():
		if _queue.is_empty():
			return
		var p: int = _queue.pop_front()
		_plan = _plan_begin(p, float(ships[p]["due"]))
	if not _plan.has("ready") and _plan_step(_plan, PLAN_BUDGET):
		_plan["ready"] = true
	if _plan.has("ready") and not holds:
		_plan_commit(_plan)
		_plan = {}


## A departure of pair p as of `day`, to be planned in steps: the stop's rolls (the same as leaving at once).
func _plan_begin(p: int, day: float) -> Dictionary:
	var n := int(ships[p]["n"]) + 1
	var r := _rng(p, n)
	var park := r.randf_range(PARK_MIN, PARK_MAX)
	return {"p": p, "n": n, "day": day, "park": park, "pick": _pick_begin(p, n, day, r, park), "legs": []}


## Works on a departure for up to `budget`: the pick, then each tube's leg a step of its own. True when done.
func _plan_step(pl: Dictionary, budget: int) -> bool:
	var pk: Dictionary = pl["pick"]
	if not pk["done"]:
		_pick_step(pk, budget)
		return false
	var st: Dictionary = pk["st"]
	var legs: Array = pl["legs"]
	if st.is_empty() or legs.size() >= 2:
		return true
	var p: int = pl["p"]
	var k := legs.size()
	var g := gates[p * 2 + k]
	var to: Vector3 = st["pa"] if k == 0 else st["pb"]
	legs.append(_plan_leg(p, g["pos"], to, g.get("look", g["axis"]), st["axis"], float(pl["day"]), pk["route"]))
	return legs.size() >= 2


## A planned departure sent off: the pair is on its way as of the plan's day (or, nowhere fitting, stays a day more).
func _plan_commit(pl: Dictionary) -> void:
	var p: int = pl["p"]
	var sh := ships[p]
	var day: float = pl["day"]
	var st: Dictionary = (pl["pick"] as Dictionary)["st"]
	sh.erase("due")
	if int(sh["phase"]) != P.PARKED or int(sh["n"]) + 1 != int(pl["n"]):
		return # (it was sent off another way meanwhile)
	if st.is_empty():
		sh["until"] = day + 1.0 # (nowhere fits now: stays a day more)
		return
	sh["n"] = pl["n"]
	sh["next"] = st
	sh["park"] = pl["park"]
	sh["phase"] = P.LEAVING
	sh["dep"] = day
	_forget(p * 2)
	var legs: Array = pl["legs"]
	var open_at := day
	for leg: Dictionary in legs:
		open_at = maxf(open_at, float(leg["end"]) + TURN_DAYS)
	sh["legs"] = legs
	sh["open_at"] = open_at
	if log_moves:
		print("HIGHLINER leaves pair %d day %.2f from %s-%s for %s-%s, %.1f days" % [p, day, _end_name(int(sh["a"])),
			_end_name(int(sh["b"])), _end_name(int(st["a"])), _end_name(int(st["b"])), open_at + OPEN_DAYS - day])


## One tube's journey from `from` to `to` leaving on `day`: its way (round what is solid, a smooth curve), the days
## it flies (go to end), the way its nose points on it (sgn: the tube is the same both ends, so it flies whichever end
## first turns least), and where it looks before and after (look0, look1).
func _plan_leg(p: int, from: Vector3, to: Vector3, look0: Vector3, axis1: Vector3, day: float, ctx := {}) -> Dictionary:
	var pts := _route_round(p, _flat(from), _flat(to), ctx)
	var cum := PackedFloat32Array([0.0])
	for k in range(1, pts.size()):
		cum.append(cum[k - 1] + pts[k].distance_to(pts[k - 1]))
	var length: float = cum[cum.size() - 1]
	var d0 := (pts[1] - pts[0]).normalized() if pts.size() > 1 and length > 1.0 else look0
	var d1 := (pts[pts.size() - 1] - pts[pts.size() - 2]).normalized() if pts.size() > 1 and length > 1.0 else look0
	var sgn := 1.0 if look0.dot(d0) >= 0.0 else -1.0
	var look1 := axis1 if axis1.dot(d1 * sgn) >= 0.0 else -axis1
	var go := day + CLOSE_DAYS + SWING_DAYS
	return {"pts": pts, "cum": cum, "len": length, "go": go, "end": go + _fly_days(length), "sgn": sgn,
		"look0": look0, "d0": d0 * sgn, "d1": d1 * sgn, "look1": look1}


## What pair p's ways go round (everything solid, the other pairs' tubes where they stand, each system as one keep-out),
## flattened onto the plane, each with its box grown by its radius and the room, and a grid of them: {solids, grid}.
## Read once a departure (the pick's ways and both legs share it), or by _route_round when not given.
func _route_solids(p: int) -> Dictionary:
	var room := OUTER + PATH_CLEAR
	var solids: Array = []
	var add := func(c0: Vector3, c1: Vector3, r: float) -> void:
		var f0 := _flat(c0)
		var f1 := _flat(c1)
		var m := r + room + 1.0
		solids.append([f0, f1, r, minf(f0.x, f1.x) - m, maxf(f0.x, f1.x) + m, minf(f0.z, f1.z) - m, maxf(f0.z, f1.z) + m])
	if main != null:
		for sd: Array in Solids.all(main):
			if int(sd[3]) != -2:
				add.call(sd[0], sd[1], float(sd[2]))
	for q in gates.size():
		if (q >> 1) == p:
			continue
		var g := gates[q]
		var ax: Vector3 = g.get("look", g["axis"])
		add.call(g["pos"] - ax * HALF, g["pos"] + ax * HALF, OUTER)
	for sy in Data.SYSTEMS.size(): # (a system is one round keep-out: the way goes round it, not between its worlds)
		add.call(Data.system_pos(sy), Data.system_pos(sy), _reach(sy))
	var grid := {}
	for i in solids.size():
		var sd: Array = solids[i]
		for gx in range(floori(float(sd[3]) / GRID_CELL), floori(float(sd[4]) / GRID_CELL) + 1):
			for gz in range(floori(float(sd[5]) / GRID_CELL), floori(float(sd[6]) / GRID_CELL) + 1):
				var key := Vector2i(gx, gz)
				if not grid.has(key):
					grid[key] = PackedInt32Array()
				grid[key].append(i)
	return {"solids": solids, "grid": grid}


## A way from a to b that keeps a tube's hull PATH_CLEAR off everything solid (planets, suns, stations, bodies, and the
## other pairs' tubes where they stand), then sampled every PATH_STEP along a smooth curve through its bends. A segment
## or point outside a solid's grown box can't come within reach of it, so the tests skip it: the same way as testing
## every solid (~25x cheaper).
func _route_round(p: int, a: Vector3, b: Vector3, ctx := {}) -> PackedVector3Array:
	if ctx.is_empty():
		ctx = _route_solids(p)
	var room := OUTER + PATH_CLEAR
	var solids: Array = ctx["solids"]
	var grid: Dictionary = ctx["grid"]
	var pts: Array[Vector3] = [a, b]
	for guard in 40:
		var hit := false
		for k in pts.size() - 1:
			var u := pts[k]
			var v := pts[k + 1]
			var worst := 0.0
			var at := Vector3.ZERO
			var away := Vector3.ZERO
			var sx0 := minf(u.x, v.x)
			var sx1 := maxf(u.x, v.x)
			var sz0 := minf(u.z, v.z)
			var sz1 := maxf(u.z, v.z)
			for sd: Array in solids:
				if sx1 < float(sd[3]) or sx0 > float(sd[4]) or sz1 < float(sd[5]) or sz0 > float(sd[6]):
					continue
				var c0: Vector3 = sd[0]
				var c1: Vector3 = sd[1]
				var cl := Geometry3D.get_closest_points_between_segments(u, v, c0, c1)
				var gap := (cl[0] as Vector3).distance_to(cl[1]) - float(sd[2]) - room
				# (not the places it starts or ends by: its own end is placed clear already)
				if gap < worst and (cl[0] as Vector3).distance_to(a) > room and (cl[0] as Vector3).distance_to(b) > room:
					worst = gap
					at = cl[1]
					var off := (cl[0] as Vector3) - (cl[1] as Vector3)
					if off.length() < 1.0:
						var dv := (v - u).normalized()
						off = Vector3(-dv.z, 0.0, dv.x)
					away = off.normalized()
					away = away * (float(sd[2]) + room + 40.0)
			if worst < 0.0:
				var q := at + away
				if q.length() > Data.WORLD_EDGE - 200.0:
					q = at - away
				pts.insert(k + 1, q)
				hit = true
				break
		if not hit:
			break
	# a smooth curve through the corners (Catmull-Rom), sampled about every PATH_STEP
	var out := PackedVector3Array()
	for k in pts.size() - 1:
		var p0 := pts[maxi(k - 1, 0)]
		var p1 := pts[k]
		var p2 := pts[k + 1]
		var p3 := pts[mini(k + 2, pts.size() - 1)]
		var steps := maxi(1, ceili(p1.distance_to(p2) / PATH_STEP))
		for j in steps:
			var t := float(j) / steps
			var t2 := t * t
			var t3 := t2 * t
			out.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3))
	out.append(b)
	# then each sampled point is eased out of anything it still comes near (a bend's curve can cut a corner), a few
	# passes, keeping the ends. A point tests only the solids listed in its grid cell (each solid in every cell its box
	# touches, in list order); when a push moves it to another cell it goes on with that cell's list past the solid
	# that pushed it, so the result is the same as testing every solid in order.
	var none := PackedInt32Array()
	for sweep in 4:
		var moved := false
		for k in range(1, out.size() - 1):
			var q := out[k]
			if q.distance_to(a) < room * 2.0 or q.distance_to(b) < room * 2.0:
				continue
			var cell := Vector2i(floori(q.x / GRID_CELL), floori(q.z / GRID_CELL))
			var list: PackedInt32Array = grid.get(cell, none)
			var j := 0
			while j < list.size():
				var i := list[j]
				j += 1
				var sd: Array = solids[i]
				if q.x < float(sd[3]) or q.x > float(sd[4]) or q.z < float(sd[5]) or q.z > float(sd[6]):
					continue
				var c := Geometry3D.get_closest_point_to_segment(q, sd[0], sd[1])
				var need := float(sd[2]) + room
				var off := q - c
				if off.length() < need:
					q = c + (off.normalized() if off.length() > 0.5 else Vector3.RIGHT) * need
					moved = true
					var now := Vector2i(floori(q.x / GRID_CELL), floori(q.z / GRID_CELL))
					if now != cell:
						cell = now
						list = grid.get(cell, none)
						j = list.bsearch(i + 1)
			out[k] = q
		if not moved:
			break
		for k in range(1, out.size() - 1): # (smoothed again, lightly)
			out[k] = out[k].lerp((out[k - 1] + out[k + 1]) * 0.5, 0.3)
	return out


## How far along its way (0..len) a leg is at `day`: up to SPEED over ACCEL, steady, and slowing over the last ACCEL.
static func _along(leg: Dictionary, day: float) -> float:
	var length: float = leg["len"]
	var t := clampf(day - float(leg["go"]), 0.0, float(leg["end"]) - float(leg["go"]))
	var a := minf(ACCEL, length / SPEED)
	var v := length / maxf(float(leg["end"]) - float(leg["go"]) - a, 0.001) # (the top speed that covers it)
	var total := float(leg["end"]) - float(leg["go"])
	if a <= 0.0:
		return length * t / maxf(total, 0.001)
	if t < a:
		return 0.5 * v * t * t / a
	if t > total - a:
		var r := total - t
		return length - 0.5 * v * r * r / a
	return 0.5 * v * a + v * (t - a)


## The place and heading on a leg's way `d` along it.
static func _on_way(leg: Dictionary, d: float) -> Array:
	var pts: PackedVector3Array = leg["pts"]
	var cum: PackedFloat32Array = leg["cum"]
	if pts.size() < 2:
		return [pts[0] if pts.size() > 0 else Vector3.ZERO, leg["d0"]]
	var k := clampi(cum.bsearch(d) - 1, 0, pts.size() - 2)
	var seg := maxf(cum[k + 1] - cum[k], 0.001)
	var at := pts[k].lerp(pts[k + 1], clampf((d - cum[k]) / seg, 0.0, 1.0))
	# the heading eased over the next stretch, so the tube turns smoothly through the curve
	var k2 := clampi(cum.bsearch(d + PATH_STEP * 2.0) - 1, 0, pts.size() - 2)
	var ahead := pts[k2 + 1] - at
	var dir := ahead.normalized() if ahead.length() > 0.5 else (pts[k + 1] - pts[k]).normalized()
	return [at, dir * float(leg["sgn"])]


## Turns flat heading a toward b by u (0..1), the short way round.
static func _turn(a: Vector3, b: Vector3, u: float) -> Vector3:
	var ha := atan2(a.x, a.z)
	var hb := atan2(b.x, b.z)
	var h := ha + wrapf(hb - ha, -PI, PI) * u
	return Vector3(sin(h), 0.0, cos(h))


## Where each tube of pair p is and how it looks at `day`: its place, heading (look; axis follows it while on its
## way, for the walls), how open its mouths are (open), how lit its hull's lights (lit) and how hard its engines burn.
func _pose(p: int, day: float) -> void:
	var sh := ships[p]
	var ph := int(sh["phase"])
	for k in 2:
		var i := p * 2 + k
		var g := gates[i]
		var open := 1.0
		var lit := 0.0
		var burn := 0.0
		var chase := 0.0
		if ph == P.ARRIVING:
			var u := clampf((day - float(sh["open_at"])) / OPEN_DAYS, 0.0, 1.0)
			open = smoothstep(0.0, 1.0, u)
			lit = 1.0 - u
			chase = 1.0 - u
		elif ph != P.PARKED and k < (sh["legs"] as Array).size():
			var leg: Dictionary = sh["legs"][k]
			var dep := float(sh["dep"])
			open = 1.0 - smoothstep(dep, dep + CLOSE_DAYS, day)
			lit = smoothstep(dep, dep + CLOSE_DAYS * 0.7, day)
			chase = 1.0 - smoothstep(float(leg["go"]), float(leg["go"]) + 0.5, day) # (the run of lights as it starts)
			var look: Vector3
			var at: Vector3 = leg["pts"][0]
			if day < float(leg["go"]):
				look = _turn(leg["look0"], leg["d0"], smoothstep(dep + CLOSE_DAYS, float(leg["go"]), day))
				burn = smoothstep(float(leg["go"]) - SWING_DAYS * 0.5, float(leg["go"]), day)
			elif day < float(leg["end"]):
				var w := _on_way(leg, _along(leg, day))
				at = w[0]
				look = w[1]
				burn = 1.0
			else:
				at = (leg["pts"] as PackedVector3Array)[(leg["pts"] as PackedVector3Array).size() - 1]
				var u := smoothstep(float(leg["end"]), float(leg["end"]) + TURN_DAYS, day)
				look = _turn(leg["d1"], leg["look1"], u)
				burn = 1.0 - smoothstep(float(leg["end"]) - ACCEL * 0.5, float(leg["end"]) + 0.2, day)
				lit = maxf(0.35, 1.0 - u * 0.65) # (waiting dark for its partner, a few lights on)
			at.y = 0.0
			g["pos"] = at
			g["look"] = look
			g["axis"] = look # (the walls and the bow wave go by it while on its way; _arrive sets the portal's axis)
			g["dir"] = look * float(leg["sgn"]) # (the way it flies: its nose is whichever end turned least)
		g["open"] = open
		g["lit"] = lit
		g["burn"] = burn
		g["chase"] = chase
		if g.has("node"):
			_set_node(i)


# The bow wave of a tube on its way (the coordinator's brief: "a big, slow bow wave"): each tube of pair p within
# BOW_NEAR of the ship drives a wave in the galaxy's wake (Galaxy.wake_drive), as strong as it is fast, the size of
# the tube. Claude's numbers.
const BOW_NEAR := 3000.0
const BOW_FULL := 90.0 # a tube this fast (units a second) makes a full-strength wave
const BOW_STRENGTH := 1.5 # its wave at full speed against a folding ship's (1; the wake caps at 1.5)
const BOW_RUN_ON := 120.0 # a tube that stops: its wave rolls on past it at least this fast and settles
const BOW_SETTLE := 3.0 # seconds a highliner's wave takes to settle (the ship's: Galaxy.FREE_SETTLE)
const BOW_SIZE := 3.0 # its V this many times a fold's across (the coordinator: "the biggest wave in the game")
# The swell under the player (the coordinator: it "rolls under the player and rocks the ship and its cards a little"):
# where the wave's crests (and, fainter, the swell inside them) pass the ship, it is carried a little outward and
# rolled; the towed hand follows the carried ship on its own links. Claude's numbers.
const ROCK_PUSH := 9.0 # units a second outward on a crest
const ROCK_ROLL := 0.14 # radians of roll on a crest
const ROCK_BAND := 90.0 # how wide a crest is felt (units either side)
var _rock := 0.0 # the roll now, eased
var _bow_last := {} # gate -> its place last frame


func _bow(p: int, delta: float, holds: bool) -> void:
	if main.galaxy == null or holds or delta <= 0.0:
		return
	for k in 2:
		var i := p * 2 + k
		var g := gates[i]
		var at: Vector3 = g["pos"]
		var last: Vector3 = _bow_last.get(i, at)
		_bow_last[i] = at
		var near: bool = main.ship != null and _flat(main.ship.position).distance_to(at) < BOW_NEAR
		var v := (at - last) / delta
		var speed := minf(v.length(), SPEED / Main.DAY_SECONDS * 1.5) # (a day jumped at a gate is no burst of speed)
		if not near or speed < 3.0:
			main.galaxy.wake_let_go(i, BOW_RUN_ON, BOW_SETTLE)
			continue
		var w := BOW_STRENGTH * smoothstep(0.0, BOW_FULL, speed)
		main.galaxy.wake_drive(i, at, v.normalized(), speed, w, Vector3(OUTER, OUTER, HALF), delta, BOW_SIZE)


func _bow_end(p: int, _leaving: bool) -> void:
	for k in 2:
		_bow_last.erase(p * 2 + k)
		if main.galaxy != null:
			main.galaxy.wake_let_go(p * 2 + k, BOW_RUN_ON, BOW_SETTLE)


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
		if not here(i):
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


## The swell of a moving tube's bow wave under the ship: where a crest passes, the ship is carried outward a little and
## rolled toward it and back (the model's roll, after Ship.step set its bank). Felt only behind the tube's bow, by how
## hard its engines burn.
func _swell(s: Ship, delta: float) -> void:
	var want := 0.0
	if main.galaxy != null:
		for i in gates.size():
			if not moving(i):
				continue
			var g := gates[i]
			var burn := float(g.get("burn", 0.0))
			if burn < 0.05:
				continue
			var go: Vector3 = g.get("dir", g["axis"])
			var r := _flat(s.position) - _flat(g["pos"])
			var along := r.dot(go)
			var back := HALF * 1.6 - along # (from the wave's point, a little ahead of the nose)
			if back <= 0.0 or back > 1300.0:
				continue
			var off := r - go * along
			var lat := off.length()
			var hw: float = main.galaxy._ribbon_half(back, BOW_SIZE)
			var k := exp(-pow((lat - hw * 0.74) / ROCK_BAND, 2.0)) + 0.4 * exp(-pow((lat - hw * 0.4) / ROCK_BAND, 2.0))
			k *= burn * exp(-back / 900.0)
			if k < 0.01:
				continue
			var side := off / lat if lat > 0.5 else Vector3(-go.z, 0.0, go.x)
			s.position += side * ROCK_PUSH * k * delta
			# rolled down toward the side the tube is on as the crest lifts it, then back
			var right := s.basis.x
			want += ROCK_ROLL * k * (1.0 if side.dot(right) > 0.0 else -1.0)
	_rock = lerpf(_rock, want, 1.0 - exp(-4.0 * delta))
	if absf(_rock) > 0.0005 and s.model != null:
		s.model.rotation.z += _rock


## Ships in a moving tube's way (ahead of it within AHEAD, or beside it) are eased aside: the move to make this frame
## for something at p with radius pad (zero if clear). Never a shove: at most NUDGE a second, gentler further off.
func nudge(p: Vector3, pad: float, delta: float) -> Vector3:
	var out := Vector3.ZERO
	for i in gates.size():
		if not moving(i):
			continue
		var g := gates[i]
		var ax: Vector3 = g["axis"]
		var c: Vector3 = g["pos"]
		var go: Vector3 = g.get("dir", ax)
		var a0 := c - go * HALF
		var a1 := c + go * (HALF + AHEAD * float(g.get("burn", 0.0)))
		var q := Geometry3D.get_closest_point_to_segment(_flat(p), _flat(a0), _flat(a1))
		var off := _flat(p) - q
		var reach := OUTER + pad + 40.0
		var d := off.length()
		if d >= reach:
			continue
		var side := off / d if d > 0.5 else Vector3(-go.z, 0.0, go.x)
		out += side * NUDGE * delta * smoothstep(reach, reach * 0.4, d)
	return out


func _end_pos(e: int) -> Vector3:
	return Vector3.ZERO if e == CORE else Data.system_pos(e)


func _end_out(e: int) -> float:
	return CORE_OUT if e == CORE else _out(e)


## The whole tube at p (along axis) clear of every other system's planets and star, with room to fly round it.
func _clear_of_systems(p: Vector3, own: int, axis := Vector3.ZERO) -> bool:
	for s in Data.SYSTEMS.size():
		if s == own:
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


## The system the camera sees through the live mouth (drawn whole too, Main._scale_systems): the far end's, or, while
## the camera has still to cross after the ship, the near end's (the ship's side is already the active system).
func view_system() -> int:
	if live < 0:
		return -1
	var e := int(gates[live]["home"] if cam_shift != Vector3.ZERO else gates[live]["sys"])
	return e # (CORE is -1: nothing to draw)


## Is p in or right at a tube that is there?
func near_tube(p: Vector3) -> bool:
	for i in gates.size():
		if not here(i):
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


## Main._push_out: other ships slide off the hulls (the player's ship bumps, in step_ship), and are eased out of a
## moving tube's way.
func push(n: Node3D, pad: float) -> void:
	if n == main.ship:
		return
	for i in gates.size():
		n.position += _wall_push(i, n.position, pad)
	n.position += nudge(n.position, pad, get_process_delta_time())


## Moves n through a gate if it crossed one going from a; the move made (zero if none).
func carry(n: Node3D, a: Vector3, r: float) -> Vector3:
	for i in gates.size():
		if not here(i) or not parked(i):
			continue
		if _crossed(i, a, n.position, r):
			var o := offset(i)
			n.position += o
			return o
	return Vector3.ZERO


## The fold drive drops out short of a gate across its way, as of any body.
func blocks(s: Ship, lead: float) -> bool:
	var f := s.forward()
	for gi in gates.size(): # (on its way too: a moving tube is as solid)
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
		if not here(i) or not parked(i):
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
		if not here(gi) or not parked(gi):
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
	s.position += nudge(s.position, pad, delta) # (a highliner on its way eases the ship aside, never a shove)
	_swell(s, delta)
	for i in gates.size():
		var p := _wall_push(i, s.position, pad)
		if moving(i): # (a moving hull slides the ship along, no bump)
			s.position += p
			continue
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
		if not here(i):
			continue
		if _crossed(i, was, s.position, BORE):
			if not _may_pass(i):
				_refuse(i, was)
				break
			var o := offset(i)
			s.position += o
			# the camera stays this side until it crosses itself
			cam_shift += o
			_cam_gate = i
			if cam_shift.length() < 0.01: # (back through before the camera went: it never left this side)
				cam_shift = Vector3.ZERO
				_cam_gate = -1
			main.run.advance(gate_days)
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
		if not here(i):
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
		if not here(i):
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
		_ghost.setup(Models.hull_ship(main.run.kind), Models.hull_engine(main.run.kind))
	var reach := 8.0 * main.ship_size()
	for i in gates.size():
		if not here(i):
			continue
		var r := _rel(i, s.position)
		if absf(r[0]) < reach and (r[1] as Vector3).length() < BORE:
			_ghost.show()
			_ghost.transform = s.transform
			_ghost.position += offset(i)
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


## After the chase camera: back to the camera's own side, then
## across when it has crossed that plane itself.
func cam_out() -> void:
	var cam := main.cam
	cam.position -= cam_shift
	if _cam_last != Vector3.INF:
		for i in gates.size():
			if i != _cam_gate and not (cam_shift == Vector3.ZERO and here(i) and parked(i)):
				continue
			if _crossed(i, _flat(_cam_last), _flat(cam.position), OUTER):
				var o := offset(i)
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
		if not here(i):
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
		# the camera still has a plane to cross: that mouth (on the camera's side) is the one
		if cam_shift != Vector3.ZERO and _cam_gate >= 0:
			if i != _cam_gate:
				continue
		elif not here(i) or not parked(i):
			continue
		var g := gates[i]
		var d: float = _flat(cam.global_position).distance_to(g["pos"])
		if d - HALF > best:
			continue
		var ax: Vector3 = g["axis"]
		var gp: Vector3 = g["pos"]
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
		g["seen"] = d # (how far it looks: ShipRig draws less of it far off)
		var n: Node3D = g["node"]
		n.scale = Vector3.ONE * maxf(k * float(g.get("fold", 1.0)), 0.0001)
		var shown := true # (on its way too: it flies the whole way, a moving point of light far off)
		n.visible = shown and d < main.point_far
		if n.visible:
			_rig_step(g, Time.get_ticks_msec() / 1000.0)
		(g["spin"] as Node3D).rotation.z = _spin
		var pt: MeshInstance3D = g["point"]
		var p := smoothstep(main.point_far * 0.67, main.point_far, d)
		pt.visible = shown and p > 0.0 and float(g.get("fold", 1.0)) > 0.99
		pt.scale = Vector3.ONE * maxf(cam.global_position.distance_to(g["pos"]) * main.point_size * 0.6, 0.01)
		(pt.material_override as StandardMaterial3D).albedo_color = COL * (2.0 * p)
		var lit := float(g.get("lit", 0.0)) # leaving or arriving: the tube lights up
		var open := float(g.get("open", 1.0)) # (its mouths go dark while it is on its way)
		(g["mat"] as ShaderMaterial).set_shader_parameter("glow_col", COL * lerpf(0.03, 1.0 + 1.5 * lit, open))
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
		if main.state == Main.S.PORT and _vp.size != Vector2i(2, 2): # (docked, no mouth drawn through: the picture goes,
			_vp.size = Vector2i(2, 2) # up to 7 MB held sideways; it is drawn again at its size when a mouth is next live)
		return
	var cam := main.cam
	var size := Vector2i((Vector2(get_viewport().get_visible_rect().size) * portal_scale).round())
	if _vp.size != size:
		_vp.size = size
	var g := gates[live]
	_pcam.global_transform = Transform3D(cam.global_basis, cam.global_position + offset(live))
	_pcam.fov = cam.fov
	_pcam.keep_aspect = cam.keep_aspect
	_pcam.far = cam.far
	# near: just short of the partner's plane where the disc is nearest the camera (no oblique near plane in Godot 4)
	var f := -cam.global_basis.z
	var ax: Vector3 = g["axis"]
	var depth := ((g["pos"] as Vector3) - cam.global_position).dot(f)
	var flat := (f - ax * f.dot(ax)).length()
	_pcam.near = maxf(0.05, depth - DISC_R * flat - 1.0)
	var d: float = _flat(cam.global_position).distance_to(g["pos"]) - HALF
	if d < 300.0 or _frame % 3 == 0:
		_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
