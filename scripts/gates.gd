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
var gates: Array[Dictionary] = [] # {pos, axis, to (partner gate), sys (where it leads), node, spin, disc, mat, point, k}
var pairs := 7 # at most this many pairs (fewer where the spacing rules leave no room)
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
var _ghost: Ship
var _ghost_kind := -1
var _bumped := 0.0
var _spin := 0.0


func build() -> void:
	_place()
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
	_ghost = Ship.new()
	_ghost.hide()
	add_child(_ghost)


## Pairs chosen by how much of a trip they cut (the gap between the two tubes), greedily, best first: between two
## systems, or a system and a hub. Hubs are Sol and the galactic core (Sgr A*, the origin), which take up to
## HUB_GATES each, so the far arms reach the middle and home; every other system takes one. Each tube lies on the
## line between its two ends, just outside its own end (past its furthest planet), clear of other systems and 700
## from other gates; a pair's tubes are at least 1200 apart.
const HUB_GATES := 3
const CORE := -1 # the galactic core as a gate end (not a system)
const CORE_OUT := 900.0 # a core gate's middle this far from Sgr A*


## Layers (2026-12-21): a pair joins two ends on the same layer (Claude's pick over gates that cross layers: a pure
## move keeps the far side's sky and the portal camera exact). The core is on the middle layer. Each layer is placed
## on its own, the middle with `pairs`, the others with up to `layer_pairs`.
var layer_pairs := 3


func _place() -> void:
	for l in Data.LAYERS:
		_place_layer(int(l), pairs if int(l) == 0 else layer_pairs)


## Whether gate i is on the layer flown now (only those are met, flown through, drawn through or lurked by).
func on_layer(i: int) -> bool:
	return int(gates[i]["layer"]) == Data.current_layer


func _end_layer(e: int) -> int:
	return 0 if e == CORE else Data.system_layer(e)


func _place_layer(layer: int, most_pairs: int) -> void:
	var ends: Array[int] = []
	if layer == 0:
		ends.append(CORE)
	for s in Data.SYSTEMS.size():
		if Data.system_layer(s) == layer:
			ends.append(s)
	var first := gates.size()
	var cand: Array = []
	for x in ends.size():
		for y in range(x + 1, ends.size()):
			var a: int = ends[x]
			var b: int = ends[y]
			var dir := (_end_pos(b) - _end_pos(a)).normalized()
			# each end may sit up to 50 degrees round from the straight line (a hub's or a crowded star's
			# neighbours are in the way); both tubes lie along the line between the two places, so they stay
			# parallel and going through is still a pure move
			var found := false
			for ta in [0.0, 25.0, -25.0, 50.0, -50.0]:
				for tb in [0.0, 25.0, -25.0, 50.0, -50.0]:
					var pa := _end_pos(a) + dir.rotated(Vector3.UP, deg_to_rad(ta)) * _end_out(a)
					var pb := _end_pos(b) - dir.rotated(Vector3.UP, deg_to_rad(tb)) * _end_out(b)
					var axis := (pb - pa).normalized()
					if _clear_of_systems(pa, a, axis) and _clear_of_systems(pb, b, axis):
						cand.append([pa.distance_to(pb), a, b, pa, pb, axis])
						found = true
						break
				if found:
					break
	# the hubs' pairs first (the far arms to the middle and to Sol), then the rest; longest cut first within each
	cand.sort_custom(func(p, q):
		var hp := _most(p[1]) > 1 or _most(p[2]) > 1
		var hq := _most(q[1]) > 1 or _most(q[2]) > 1
		return hp and not hq or (hp == hq and p[0] > q[0]))
	var used := {}
	for c in cand:
		if gates.size() - first >= most_pairs * 2:
			break
		var a: int = c[1]
		var b: int = c[2]
		var pa: Vector3 = c[3]
		var pb: Vector3 = c[4]
		if int(used.get(a, 0)) >= _most(a) or int(used.get(b, 0)) >= _most(b):
			continue
		if pa.distance_to(pb) < 1200.0 or not _apart(pa, layer) or not _apart(pb, layer) or pa.length() > Data.WORLD_EDGE - 200.0 \
				or pb.length() > Data.WORLD_EDGE - 200.0:
			continue
		used[a] = int(used.get(a, 0)) + 1
		used[b] = int(used.get(b, 0)) + 1
		var i := gates.size()
		gates.append({"pos": pa, "axis": c[5], "to": i + 1, "sys": b, "home": a, "layer": layer})
		gates.append({"pos": pb, "axis": c[5], "to": i, "sys": a, "home": b, "layer": layer})


func _end_pos(e: int) -> Vector3:
	return Vector3.ZERO if e == CORE else Data.system_pos(e)


func _end_out(e: int) -> float:
	return CORE_OUT if e == CORE else _out(e)


func _most(e: int) -> int:
	if e == CORE or bool(Data.SYSTEMS[e].get("sol", false)):
		return HUB_GATES
	return 1


## Where gate i leads, by name: the system at its partner's end, or the core.
func dest_name(i: int) -> String:
	var e: int = gates[i]["sys"]
	return "Core" if e == CORE else Data.system_name(e)


## No other gate of the layer within 700 of p (two tubes side by side read as one muddle).
func _apart(p: Vector3, layer: int) -> bool:
	for g in gates:
		if int(g["layer"]) == layer and p.distance_to(g["pos"]) < 700.0:
			return false
	return true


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


## How far system s's planets and moons reach from its star.
func _reach(s: int) -> float:
	var reach := Data.star_radius(s) * 2.0
	for i in Data.PLANETS.size():
		if Data.planet_system(i) == s:
			reach = maxf(reach, Data.planet_pos(i).distance_to(Data.system_pos(s)) + Data.planet_radius(i))
	return reach


## and room to turn.
func _out(s: int) -> float:
	var reach := 0.0
	for i in Data.PLANETS.size():
		if Data.planet_system(i) == s:
			reach = maxf(reach, Data.planet_pos(i).distance_to(Data.system_pos(s)) + Data.planet_radius(i))
	return maxf(out_from_star, reach + HALF + 140.0)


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
		if not on_layer(i):
			continue
		if _crossed(i, a, n.position, r):
			var o := offset(i)
			n.position += o
			return o
	return Vector3.ZERO


## The fold drive drops out short of a gate across its way, as of any body.
func blocks(s: Ship, lead: float) -> bool:
	var f := s.forward()
	for g in gates:
		if int(g.get("layer", 0)) != Data.current_layer:
			continue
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
		if not on_layer(i):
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
	for g in gates:
		if int(g.get("layer", 0)) != Data.current_layer:
			continue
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
			s.position += o
			cam_shift += o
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
		if absf(c) < cos(deg_to_rad(35.0)) or is_shut(i):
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
			_ghost.position += offset(i)
			_ghost.model.rotation.z = s.model.rotation.z
			_ghost.glow.power = s.glow.power
			return
	_ghost.hide()


## Main._process, before the chase camera: into the ship's side of a gate, so the camera follows as if there.
func cam_in() -> void:
	if cam_shift == Vector3.ZERO:
		return
	# the camera is far from any plane (a dock, a tow, a long turn away): it just goes across
	var near := false
	for i in gates.size():
		if not on_layer(i):
			continue
		var r := _rel(i, main.cam.position)
		if absf(r[0]) < HALF * 1.5 and (r[1] as Vector3).length() < OUTER * 2.0:
			near = true
	if not near:
		cam_shift = Vector3.ZERO
		_cam_last = Vector3.INF
		return
	main.cam.position += cam_shift


## After the chase camera: back to the camera's own side, then across if it has crossed a plane itself.
func cam_out() -> void:
	var cam := main.cam
	cam.position -= cam_shift
	if _cam_last != Vector3.INF:
		for i in gates.size():
			if not on_layer(i):
				continue
			if _crossed(i, _cam_last, cam.position, OUTER):
				var o := offset(i)
				cam.position += o
				cam_shift -= o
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
		if not on_layer(i):
			continue
		var g := gates[i]
		var d: float = cam.global_position.distance_to(g["pos"])
		if d - HALF > best:
			continue
		var ax: Vector3 = g["axis"]
		if not (cam.is_position_in_frustum(g["pos"]) or cam.is_position_in_frustum(g["pos"] + ax * HALF) \
				or cam.is_position_in_frustum(g["pos"] - ax * HALF)):
			continue
		best = d - HALF
		live = i
	for i in gates.size():
		var g := gates[i]
		var d := seen(from, g["pos"])
		var k := pow(clampf(gate_min, 0.001, 1.0), clampf((hull_dist(i, from) - gate_near) / maxf(gate_far - gate_near, 1.0), 0.0, 1.0))
		g["k"] = k
		var n: Node3D = g["node"]
		n.scale = Vector3.ONE * k
		# another layer's gates are not there; over a switch the two layers' slide past at their drawn heights
		var shown := absf(float(g["layer"]) - main.layer_f) < 1.0
		var lift := Data.layer_y(int(g["layer"]), main.layer_f)
		n.position.y = lift
		n.visible = shown and d < main.point_far
		(g["spin"] as Node3D).rotation.z = _spin
		var pt: MeshInstance3D = g["point"]
		pt.position.y = lift
		var p := smoothstep(main.point_far * 0.67, main.point_far, d)
		pt.visible = shown and p > 0.0
		pt.scale = Vector3.ONE * maxf(cam.global_position.distance_to(g["pos"]) * main.point_size * 0.6, 0.01)
		(pt.material_override as StandardMaterial3D).albedo_color = COL * (2.0 * p)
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
	var d: float = cam.global_position.distance_to(g["pos"]) - HALF
	if d < 300.0 or _frame % 3 == 0:
		_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
