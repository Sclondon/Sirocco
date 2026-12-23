class_name Solids
## What ships must go round (the user, 2026-12-22: "ships shouldint just fly straight through planets and stations
## etc"): planets and moons (to their cloud tops), suns (at their biggest drawn size, Main.star_big), stations and
## waystations, satellites near the plane, the Wheel gates' tubes, the black hole and the pulsar. Each is a capsule
## [a, b, r] on the plane (a sphere when a == b; a gate is its tube's length). Sizes are read live each refresh, never
## copied (planet and star radii from Data, star_big from Main, rims from the outposts, the gate tube from Gates).
##   - Lane routes are bent round them once, when the lanes are built (Lanes._bend_routes, with `all_on(layer)`).
##   - Free ships (pirates, fighters, patrols off chasing, ships leaving) look ahead and steer round: `steer()`, after
##     Reynolds' obstacle avoidance (aim past the edge of the nearest thing in the way, begun a few seconds ahead, so
##     the path is one long curve and the ship's own turn rate smooths it). `near` holds only what is within NEAR of
##     the player's ship, rebuilt every REFRESH frames (satellites every frame), so each ship checks a handful.
## Numbers Claude's picks.

const NEAR := 1800.0 # things farther than this from the player's ship are not in `near` (no ship there is drawn)
const REFRESH := 20 # frames between rebuilds of the still things
const LOOK_MIN := 70.0 # look-ahead: at least this, else LOOK_SECS of travel
const LOOK_SECS := 3.0
const LOOK_MAX := 700.0

static var near: Array = [] # [a, b, r] on the plane, current layer, near the player
static var _still: Array = []
static var _frame := -1
static var _built := -REFRESH


## Called once a frame (Lanes._process): the near list for this frame.
static func update(main: Main) -> void:
	var f := Engine.get_process_frames()
	if f == _frame:
		return
	_frame = f
	var from: Vector3 = main.ship.position if main.ship != null else Vector3.ZERO
	from.y = 0.0
	if f - _built >= REFRESH or _still.is_empty():
		_built = f
		_still = all_on(main, Data.current_layer, from, NEAR)
	near = _still.duplicate()
	if main.lanes != null:
		for o in main.lanes.outposts:
			if o.has("orbit") and int(o["layer"]) == Data.current_layer:
				var p: Vector3 = o["pos"]
				var r := float(o["rim"])
				if absf(p.y) < r + 12.0 and Vector2(p.x - from.x, p.z - from.z).length() < NEAR:
					p.y = 0.0
					near.append([p, p, r])


## Every solid on layer l within reach of `from` (reach INF: all of them). Lane routes are bent round these.
static func all_on(main: Main, l: int, from := Vector3.ZERO, reach := INF) -> Array:
	var out: Array = []
	var far := func(p: Vector3, r: float) -> bool:
		return reach < INF and Vector2(p.x - from.x, p.z - from.z).length() - r > reach
	for i in Data.PLANETS.size():
		if Data.system_layer(Data.planet_system(i)) != l:
			continue
		var c := Data.planet_pos(i)
		var r := Data.planet_radius(i) * (1.0 + Models.CLOUD_HIGH)
		if not far.call(c, r):
			out.append([c, c, r, i])
	for s in Data.SYSTEMS.size():
		if Data.system_layer(s) != l:
			continue
		var c := Data.system_pos(s)
		var r := Data.star_radius(s) * maxf(maxf(main.star_big, main.star_min), 1.0)
		if not far.call(c, r):
			out.append([c, c, r, -1])
	if main.lanes != null:
		for o in main.lanes.outposts:
			if String(o["kind"]).ends_with("station") and int(o["layer"]) == l:
				var c: Vector3 = o["pos"]
				if not far.call(c, float(o["rim"])):
					out.append([c, c, float(o["rim"]), -1])
	if main.gates != null:
		for gi in main.gates.gates.size():
			var g: Dictionary = main.gates.gates[gi]
			if int(g.get("layer", 0)) != l or not main.gates.here(gi):
				continue
			var c: Vector3 = g["pos"]
			var ax: Vector3 = g["axis"]
			if not far.call(c, Gates.HALF + Gates.OUTER):
				out.append([c - ax * Gates.HALF, c + ax * Gates.HALF, Gates.OUTER, -2])
	if main.wonders != null:
		for k in Wonders.LIST.size():
			if Wonders.LIST[k]["kind"] in ["black_hole", "pulsar"] and k < main.wonders.places.size() \
					and Wonders.layer(k) == l:
				var c: Vector3 = main.wonders.body_pos(k)
				c.y = 0.0
				if not far.call(c, main.wonders.body_radius(k)):
					out.append([c, c, main.wonders.body_radius(k), -1])
	return out


## The point of segment a-b nearest p.
static func on_seg(a: Vector3, b: Vector3, p: Vector3) -> Vector3:
	var ab := b - a
	var l2 := ab.length_squared()
	if l2 < 0.0001:
		return a
	return a + ab * clampf((p - a).dot(ab) / l2, 0.0, 1.0)


## The way to fly from p (on the plane), wanting to go `dir` at `speed`, keeping `pad` (its own half size and some
## room) off everything in `near`: dir itself when the way is clear, else turned toward the edge of the nearest
## thing in the way (or straight out, if already inside the pad). Unit length.
static func steer(p: Vector3, dir: Vector3, speed: float, pad: float) -> Vector3:
	dir.y = 0.0
	if dir.length_squared() < 0.0001 or near.is_empty():
		return dir.normalized() if dir.length_squared() > 0.0001 else dir
	dir = dir.normalized()
	var q := Vector3(p.x, 0.0, p.z)
	var look := clampf(speed * LOOK_SECS, LOOK_MIN, LOOK_MAX)
	var best_t := INF
	var best: Vector3 = dir
	for s in near:
		var r := float(s[2]) + pad
		var c := on_seg(s[0], s[1], q)
		var to := c - q
		var dist := to.length()
		if dist > look + r:
			continue
		if dist < r:
			# inside the margin: out along the normal, keeping what of the wanted way leads out
			var out := -to / maxf(dist, 0.001)
			var w := dir - out * minf(dir.dot(out), 0.0)
			return (w.normalized() * 0.5 + out * (1.0 - dist / r + 0.3)).normalized()
		# a capsule: test against its point nearest the way ahead
		c = on_seg(s[0], s[1], q + dir * clampf(to.dot(dir), 0.0, look))
		to = c - q
		var t := to.dot(dir)
		if t <= 0.0 or t > look + r or t >= best_t:
			continue
		var lat := to - dir * t # from the way to the centre
		if lat.length() >= r:
			continue
		best_t = t
		var side := -lat / lat.length() if lat.length() > 0.5 else Vector3(-dir.z, 0.0, dir.x)
		var edge := c + side * r * 1.15 - q # past its edge, on the side the way already leans
		var k := clampf(1.4 * (1.0 - t / (look + r)) + 0.35, 0.0, 1.0) # harder the nearer it is
		best = dir.slerp(edge.normalized(), k).normalized()
	return best


## Is p within the solid of anything in `near` (grown by pad)? The push out of it, else ZERO (a safety net).
static func push(p: Vector3, pad: float) -> Vector3:
	var q := Vector3(p.x, 0.0, p.z)
	for s in near:
		var r := float(s[2]) + pad
		var c := on_seg(s[0], s[1], q)
		var d := q - c
		var l := d.length()
		if l < r:
			return (d / l if l > 0.01 else Vector3.RIGHT) * (r - l)
	return Vector3.ZERO
