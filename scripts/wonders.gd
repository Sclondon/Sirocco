class_name Wonders
extends Node3D
## Places to fly to between the systems that are not systems (the user, 2026-12-21: "We should also add other
## destinations to the galaxy, such as comets, black holes, nebula, pulsars, and other astronomical features", and
## "make them real"): Sagittarius A*, the Crab Pulsar in its nebula, the Orion, Carina and Eagle nebulae, the Cat's
## Eye (a dying star) and comets. Destinations only: no trade, no harm. Placed by their real galactic longitude and
## distance through Data.galactic (the same map as the systems and the galaxy under the plane), exactly (no pushing).
## From afar each is one glowing point (the far system points' setup); nearer it is drawn shrunk and grows to true
## size by the same curve as the systems (Main's shrink_near / shrink_far / shrink_min / point_far). Named by
## Markers when the ship points at one. The black hole and the pulsar can be orbited (Main's orbit bodies, numbered
## after the stars: body_pos / body_radius / body_reach here); the ship is never let inside either.
##
## Drawn only with programs the game already compiles: Fx's flat and billboard additive setups (baked textures in
## assets/fx/ by tools/bake_wonders.gd), the star shader (the black hole's shadow is a star with no light, the
## pulsar a small hot one) and the galaxy's star shader for the nebulae's puffs (so they fade near the camera like
## the bulge). Colours in the textures and in this list. Looks and numbers are Claude's picks (2026-12-21).

# kind: black_hole, pulsar, nebula, dying_star, comet
# l, d: galactic longitude (degrees) and distance from the Sun (light years); core: true puts it at Sgr A* (fixed)
# radius: the body (shadow, star); size: a nebula's reach; col: its far point's colour
# puffs: [count, [colours...]]; stars: bright young stars inside; pillars: columns rising out of it
# comets: around (a system's name, or the nearest system to the real l / d), a (semi-major axis), e, period (s),
# phase (0..1), turn (degrees: the long axis's direction)
# b: real galactic latitude (degrees): the layer comes from the height d x sin b (Data.layer_for), the place on the
# map from d x cos b; comets take their star's layer
const LIST := [
	{"name": "Sagittarius A*", "kind": "black_hole", "core": true, "radius": 45.0, "col": Color(1.0, 0.7, 0.4)},
	{"name": "Crab Pulsar", "kind": "pulsar", "l": 184.6, "b": -5.78, "d": 6500.0, "radius": 9.0, "col": Color(0.7, 0.85, 1.0),
		"size": 230.0, "puffs": [46, [Color(1.0, 0.5, 0.25), Color(0.95, 0.4, 0.3), Color(0.45, 0.6, 1.0), Color(0.7, 0.75, 1.0)]]},
	{"name": "Orion Nebula", "kind": "nebula", "l": 209.0, "b": -19.38, "d": 1344.0, "size": 380.0, "col": Color(1.0, 0.5, 0.65),
		"puffs": [80, [Color(1.0, 0.32, 0.45), Color(0.95, 0.4, 0.55), Color(0.35, 0.9, 0.8), Color(1.0, 0.6, 0.5)]], "stars": 4},
	{"name": "Carina Nebula", "kind": "nebula", "l": 287.6, "b": -0.68, "d": 7500.0, "size": 560.0, "col": Color(1.0, 0.65, 0.4),
		"puffs": [110, [Color(1.0, 0.6, 0.25), Color(0.95, 0.45, 0.3), Color(0.55, 0.45, 1.0), Color(0.4, 0.6, 1.0)]], "stars": 6},
	{"name": "Eagle Nebula", "kind": "nebula", "l": 17.0, "b": 0.79, "d": 5700.0, "size": 340.0, "col": Color(0.9, 0.8, 0.45),
		"puffs": [60, [Color(0.9, 0.75, 0.35), Color(0.35, 0.75, 0.7), Color(0.95, 0.55, 0.3)]], "stars": 3, "pillars": 3},
	{"name": "Cat's Eye Nebula", "kind": "dying_star", "l": 96.5, "b": 29.95, "d": 3300.0, "radius": 5.0, "size": 170.0,
		"col": Color(0.45, 0.95, 0.85)},
	{"name": "Halley's Comet", "kind": "comet", "around": "Sol", "a": 900.0, "e": 0.8, "period": 420.0, "phase": 0.15,
		"turn": 30.0, "col": Color(0.75, 0.9, 1.0)},
	{"name": "Hale-Bopp", "kind": "comet", "around": "Sol", "a": 1200.0, "e": 0.72, "period": 600.0, "phase": 0.6,
		"turn": 200.0, "col": Color(0.95, 0.95, 0.85)},
]

var main: Main
var nodes: Array[Node3D] = [] # each destination's drawn body (scaled about its place)
var points: Array[MeshInstance3D] = []
var places: Array[Vector3] = [] # where each is now (comets move)
var scales: Array[float] = []
var _comet_t := 0.0
var _spin: Array[Node3D] = [] # per destination: a part that turns (disc, beams), or null
const LAZY := ["bh_disc", "bh_lens", "cats_eye"] # big maps loaded only while their destination is drawn
var _held := {} # destination -> whether its LAZY maps are loaded (built loaded)


## Where destination k is now (its true place).
func pos(k: int) -> Vector3:
	return places[k]


func wonder_name(k: int) -> String:
	return String(LIST[k]["name"])


func count() -> int:
	return LIST.size()


func color(k: int) -> Color:
	return LIST[k]["col"]


## The layer destination k is on (Data.LAYERS): from its real height, a comet from its star's system.
static func layer(k: int) -> int:
	var d: Dictionary = LIST[k]
	if d["kind"] == "comet":
		var want := String(d.get("around", ""))
		for s in Data.SYSTEMS.size():
			if Data.system_name(s) == want:
				return Data.system_layer(s)
		return 0
	return Data.layer_for(float(d.get("b", 0.0)), float(d.get("d", 0.0)))


## On the layer flown now (only those are drawn whole, named, caught and kept clear of).
func on_layer(k: int) -> bool:
	return layer(k) == Data.current_layer


## Orbit bodies (Main numbers them after the stars). Only the black hole and the pulsar can be ridden, and only on
## the layer flown now.
func orbitable(k: int) -> bool:
	return LIST[k]["kind"] in ["black_hole", "pulsar"] and on_layer(k)


func body_pos(k: int) -> Vector3:
	return places[k]


## The surface the ship rides over: the shadow (black hole), a little over the star (pulsar), drawn size.
func body_radius(k: int) -> float:
	var d: Dictionary = LIST[k]
	var r := float(d.get("radius", 10.0))
	return r * (1.3 if d["kind"] == "black_hole" else 2.2)


func body_reach(k: int) -> float:
	return 40.0 if LIST[k]["kind"] == "black_hole" else 28.0


## The real places (comets: their star).
static func layout() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for d: Dictionary in LIST:
		if d.get("core", false):
			out.append(Vector3.ZERO)
		elif d["kind"] == "comet":
			out.append(_comet_star(d))
		else:
			out.append(Data.galactic(float(d["l"]), float(d["d"]) * cos(deg_to_rad(float(d.get("b", 0.0))))))
	# exactly where they really are (the user, 2026-12-21: "Their positions should be accurate"): no pushing clear
	# of systems (the Carina Nebula wraps round Eta Carinae, as it does)
	return out


## A comet's star: the system named, else the one nearest to its real l / d.
static func _comet_star(d: Dictionary) -> Vector3:
	var want := String(d.get("around", ""))
	for s in Data.SYSTEMS.size():
		if Data.system_name(s) == want:
			return Data.system_pos(s)
	var at := Data.sun_pos() if not d.has("l") else Data.galactic(float(d["l"]), float(d["d"]))
	var best := 0
	for s in Data.SYSTEMS.size():
		if Data.system_pos(s).distance_to(at) < Data.system_pos(best).distance_to(at):
			best = s
	return Data.system_pos(best)


func build(m: Main) -> void:
	main = m
	places = layout()
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261221
	for k in LIST.size():
		var d: Dictionary = LIST[k]
		var root := Node3D.new()
		root.name = String(d["name"]).replace(" ", "").replace("'", "").replace("*", "")
		add_child(root)
		root.position = places[k]
		nodes.append(root)
		scales.append(1.0)
		_spin.append(null)
		match String(d["kind"]):
			"black_hole":
				_black_hole(root, d, k)
			"pulsar":
				_pulsar(root, d, k, rng)
			"nebula":
				_nebula(root, d, rng)
			"dying_star":
				_dying_star(root, d, rng)
			"comet":
				_comet(root, d)
		# the far-off point: the far system points' setup (same program), tinted the destination's colour
		var pt := Fx.sprite("glow", Color.BLACK, 1.0)
		pt.top_level = true
		add_child(pt)
		pt.global_position = places[k]
		points.append(pt)
	step(0.0)


func _sphere(r: float, segs := 32) -> SphereMesh:
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = segs
	sm.rings = segs / 2
	return sm


## A dark sphere with the shared star shader (no light: bright 0), so it hides what is behind it.
func _dark(root: Node3D, r: float) -> MeshInstance3D:
	var m := ShaderMaterial.new()
	m.shader = Models.STAR_SHADER
	m.set_shader_parameter("plasma", load("res://assets/stars/plasma.png"))
	m.set_shader_parameter("granules", load("res://assets/stars/granules.png"))
	m.set_shader_parameter("bright", 0.0)
	var mi := MeshInstance3D.new()
	mi.mesh = _sphere(r)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	return mi


## A small hot star with the shared star shader.
func _hot_star(root: Node3D, r: float, hot: Color, cool: Color) -> MeshInstance3D:
	var m := ShaderMaterial.new()
	m.shader = Models.STAR_SHADER
	m.set_shader_parameter("plasma", load("res://assets/stars/plasma.png"))
	m.set_shader_parameter("granules", load("res://assets/stars/granules.png"))
	m.set_shader_parameter("hot", hot)
	m.set_shader_parameter("cool", cool)
	m.set_shader_parameter("flow", 3.0)
	m.set_shader_parameter("seed", fmod(r * 0.377, 1.0))
	m.set_shader_parameter("bright", 1.6)
	var mi := MeshInstance3D.new()
	mi.mesh = _sphere(r, 24)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	return mi


## A flat additive card lying on the plane (Fx's card setup), size across.
func _flat(root: Node3D, tex: String, c: Color, size: float, y := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = Fx.card_mesh()
	mi.material_override = Fx.card_mat(tex, c)
	if tex in LAZY:
		mi.set_meta("lazy_tex", tex)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.rotation_degrees = Vector3(-90, 0, 0)
	mi.scale = Vector3.ONE * size
	mi.position.y = y
	root.add_child(mi)
	return mi


func _sprite(root: Node3D, tex: String, c: Color, size: float) -> MeshInstance3D:
	var mi := Fx.sprite(tex, c, size)
	if tex in LAZY:
		mi.set_meta("lazy_tex", tex)
	root.add_child(mi)
	return mi


## A destination's big maps (LAZY) are held only while it is drawn: ~4 MB of GPU memory otherwise idle on phones.
func _hold_maps(k: int, on: bool) -> void:
	_held[k] = on
	for mi in nodes[k].find_children("*", "MeshInstance3D", true, false):
		var name := String(mi.get_meta("lazy_tex", ""))
		var m := (mi as MeshInstance3D).material_override as StandardMaterial3D
		if name == "" or m == null:
			continue
		m.albedo_texture = Fx.tex(name) if on else null
		if not on:
			Fx.forget(name)


## Sagittarius A*: a black shadow, the bright accretion disc round it (tilted a little, turning) and, always facing
## the camera, the photon ring with the disc's far side bent over the top and under the bottom: the lensing look
## made with one baked sprite (bh_lens.png: the shadow is 0.28 of its half-width).
func _black_hole(root: Node3D, d: Dictionary, k: int) -> void:
	var r := float(d["radius"])
	_dark(root, r)
	var tilt := Node3D.new()
	tilt.rotation_degrees = Vector3(8, 0, 4)
	root.add_child(tilt)
	var spin := Node3D.new()
	tilt.add_child(spin)
	# the disc's inner edge (0.24 of its half-width) sits just outside the shadow
	_flat(spin, "bh_disc", Color(1.2, 1.1, 1.0), r * 1.15 / 0.24 * 2.0)
	_spin[k] = spin
	_sprite(root, "bh_lens", Color(1.1, 1.0, 0.95), r * 1.02 / 0.28 * 2.0)
	_sprite(root, "glow", Color(0.5, 0.3, 0.15), r * 16.0)


## The Crab Pulsar: a small hot star turning fast, two beams sweeping round a tilted axis, inside the Crab Nebula's
## orange and blue filaments.
func _pulsar(root: Node3D, d: Dictionary, k: int, rng: RandomNumberGenerator) -> void:
	var r := float(d["radius"])
	_hot_star(root, r, Color(0.92, 0.96, 1.0), Color(0.45, 0.6, 1.0))
	_sprite(root, "glow", Color(0.5, 0.7, 1.0), r * 14.0)
	var spin := Node3D.new()
	spin.rotation_degrees = Vector3(0, 0, 12) # the spin axis leans a little
	root.add_child(spin)
	var axis := Node3D.new()
	axis.rotation_degrees = Vector3(0, 0, 55) # the beams leave at an angle to it, so they sweep a cone
	spin.add_child(axis)
	for side in 2:
		var beam := Fx.plume("beam", Color(0.9, 0.95, 1.0), r * 9.0, 650.0)
		beam.rotation_degrees = Vector3(-90 if side == 0 else 90, 0, 0)
		axis.add_child(beam)
	_spin[k] = spin
	_puffs(root, d, rng, 0.5)


## A nebula you fly into: big soft puffs through a few hundred units above and below the plane, tinted per puff,
## a flat glow under it all that tints the galaxy seen through it, a few bright young stars, and (the Eagle) pillars.
func _nebula(root: Node3D, d: Dictionary, rng: RandomNumberGenerator) -> void:
	var size := float(d["size"])
	var cols: Array = d["puffs"][1]
	_flat(root, "neb_puff", (cols[0] as Color) * 0.8, size * 3.0, -12.0)
	_flat(root, "neb_puff", (cols[cols.size() - 1] as Color) * 0.5, size * 2.2, -30.0).rotation_degrees.y = 70.0
	_puffs(root, d, rng, 1.0)
	for n in int(d.get("stars", 0)):
		var s := _sprite(root, "glow", Color(0.85, 0.92, 1.0) * 1.6, rng.randf_range(26.0, 44.0))
		s.position = Vector3(rng.randfn(0.0, 0.25) * size, rng.randf_range(-20.0, 60.0), rng.randfn(0.0, 0.25) * size)


## The puffs of a nebula (or the Crab), one MultiMesh drawn by the galaxy's star shader: faded near the camera.
func _puffs(root: Node3D, d: Dictionary, rng: RandomNumberGenerator, spread: float) -> void:
	var size := float(d["size"])
	var n: int = d["puffs"][0]
	var cols: Array = d["puffs"][1]
	var pillars := int(d.get("pillars", 0))
	var per_pillar := 24
	var total := n + pillars * per_pillar
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true # before instance_count
	mm.mesh = Fx.quad()
	mm.instance_count = total
	for i in n:
		# denser toward the middle, flattened toward the plane
		var p := Vector3(rng.randfn(0.0, 0.45), rng.randfn(0.0, 0.18), rng.randfn(0.0, 0.45)) * size * spread
		p.y = maxf(p.y, -15.0) # above the galaxy's top, where the shader fades near the camera
		var s := rng.randf_range(0.25, 0.6) * size * spread
		var c: Color = cols[rng.randi() % cols.size()]
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * s), p))
		mm.set_instance_color(i, c * rng.randf_range(0.25, 0.5))
	for j in pillars:
		# the Pillars of Creation: columns of small puffs rising and leaning, brightest at their tops
		var base := Vector3(rng.randf_range(-0.3, 0.3) * size, -10.0, rng.randf_range(-0.3, 0.3) * size)
		var lean := Vector3(rng.randf_range(-0.25, 0.25), 1.0, rng.randf_range(-0.25, 0.25)).normalized()
		var tall := rng.randf_range(0.45, 0.8) * size
		for q in per_pillar:
			var t := float(q) / (per_pillar - 1)
			var p := base + lean * tall * t + Vector3(rng.randfn(0.0, 0.03), 0.0, rng.randfn(0.0, 0.03)) * size
			var s := lerpf(0.34, 0.18, t) * size * rng.randf_range(0.8, 1.2)
			var c := Color(0.85, 0.62, 0.3).lerp(Color(1.0, 0.85, 0.55), t)
			mm.set_instance_transform(n + j * per_pillar + q, Transform3D(Basis().scaled(Vector3.ONE * s), p))
			mm.set_instance_color(n + j * per_pillar + q, c * lerpf(0.18, 0.4, t))
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/fx/wake.gdshader")
	m.set_shader_parameter("tex", Fx.tex("neb_puff"))
	m.set_shader_parameter("top_y", -100000.0) # every puff counts as above the galaxy: fades near the camera
	m.set_shader_parameter("trail_count", 0)
	m.render_priority = -9
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = m
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mmi)


## The Cat's Eye: a white dwarf in the shells it threw off, seen face on, with a few puffs round it.
func _dying_star(root: Node3D, d: Dictionary, rng: RandomNumberGenerator) -> void:
	var r := float(d["radius"])
	_hot_star(root, r, Color(1.0, 1.0, 1.0), Color(0.6, 0.85, 1.0))
	_sprite(root, "glow", Color(0.6, 0.85, 1.0), r * 10.0)
	_sprite(root, "cats_eye", Color(1.2, 1.2, 1.2), float(d["size"]) * 2.0)
	_flat(root, "cats_eye", Color(0.5, 0.5, 0.5), float(d["size"]) * 2.4, -8.0)


## A comet: a bright head and its tails, always pointing away from its star, longer near it.
func _comet(root: Node3D, d: Dictionary) -> void:
	_sprite(root, "glow", Color(0.9, 0.97, 1.0) * 2.0, 40.0)
	_sprite(root, "glow", Color(0.4, 0.7, 0.8) * 0.8, 120.0)
	var tail := Fx.plume("comet_tail", Color(2.2, 2.2, 2.2), 160.0, 400.0)
	tail.name = "Tail"
	root.add_child(tail)


## A comet's place on its ellipse round its star at time t (Kepler's equation, a few Newton steps).
func _comet_place(k: int, t: float) -> Vector3:
	var d: Dictionary = LIST[k]
	var a := float(d["a"])
	var e := float(d["e"])
	var mean := TAU * (t / float(d["period"]) + float(d["phase"]))
	var ea := mean
	for _n in 6:
		ea -= (ea - e * sin(ea) - mean) / (1.0 - e * cos(ea))
	var x := a * (cos(ea) - e)
	var y := a * sqrt(1.0 - e * e) * sin(ea)
	var turn := deg_to_rad(float(d["turn"]))
	var v := Vector2(x, y).rotated(turn)
	return _comet_star(d) + Vector3(v.x, 0.0, v.y)


## Every frame: comets move; spinning parts turn; each is drawn shrunk by the ship's distance like a system, and
## beyond Main.point_far only its point is shown; the ship (and camera) are kept out of the black hole and pulsar.
func step(delta: float) -> void:
	if main == null:
		return
	_comet_t += delta
	var lf := float(main.get("layer_f")) if main.get("layer_f") != null else float(Data.current_layer)
	var from := main.ship.position if main.ship != null and main.ship.visible else Vector3(main.cam.position.x, 0.0, main.cam.position.z)
	for k in LIST.size():
		var d: Dictionary = LIST[k]
		var kind := String(d["kind"])
		if kind == "comet":
			places[k] = _comet_place(k, _comet_t)
			nodes[k].position = places[k]
			# the tail points away from the star, longer near it
			var star := _comet_star(d)
			var away := places[k] - star
			away.y = 0.0
			var near := away.length()
			var tail := nodes[k].get_node("Tail") as MeshInstance3D
			if near > 0.1:
				tail.basis = Basis.looking_at(-away / near, Vector3.UP)
				var len := 420.0 * clampf(350.0 / near, 0.35, 1.8)
				tail.scale = Vector3(160.0, 160.0, len)
		var sp: Node3D = _spin[k]
		if sp != null:
			sp.rotate_object_local(Vector3.UP, delta * (0.12 if kind == "black_hole" else 3.2))
		var live := on_layer(k)
		var up := Vector3(0.0, Data.layer_y(layer(k), lf), 0.0) # other layers sit LAYER_GAP above or below
		nodes[k].position = places[k] + up
		var dist := from.distance_to(places[k] + up)
		var span := maxf(main.shrink_far - main.shrink_near, 1.0)
		var t := clampf((main.shrink_far - dist) / span, 0.0, 1.0)
		t = t * t * (3.0 - 2.0 * t)
		var s := lerpf(clampf(main.shrink_min, 0.001, 1.0), 1.0, t)
		if main.orbit_body >= 0 and main.orbit_body == main.planets.size() + main.stars.size() + k:
			s = 1.0
		scales[k] = s
		nodes[k].scale = Vector3.ONE * s
		nodes[k].visible = live and dist < main.point_far
		if _held.get(k, true) != nodes[k].visible:
			_hold_maps(k, nodes[k].visible)
		# another layer's destination is only a faint point
		var pf := smoothstep(main.point_far * 0.67, main.point_far, dist) if live else 0.45
		var pt := points[k]
		pt.visible = pf > 0.0
		pt.global_position = places[k] + up
		pt.scale = Vector3.ONE * main.cam.global_position.distance_to(places[k] + up) * main.point_size
		(pt.material_override as StandardMaterial3D).albedo_color = color(k) * (2.2 * pf)
	_keep_clear()


## Never inside the black hole or the pulsar: the ship (and the camera) are put back on the surface plus a pad.
func _keep_clear() -> void:
	for k in LIST.size():
		if not orbitable(k):
			continue
		var c := nodes[k].position
		var r := body_radius(k) * scales[k]
		for n: Node3D in [main.ship, main.cam]:
			if n == null:
				continue
			var pad := 2.0 if n == main.cam else (main.orbit_floor() if main.ship.sphere else main.ship_pad())
			var v := n.position - c
			if v.length() < r + pad:
				n.position = c + (v.normalized() if v.length() > 0.01 else Vector3.BACK) * (r + pad)
