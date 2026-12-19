class_name Models
extends RefCounted
## Placeholder looks built from Godot's primitive meshes. To be replaced by Blender models once the
## look is set (the user: "build the game first we can change visuals after", 2026-12-19).


static func mat(c: Color, glow := 0.0, unshaded := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.8
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = glow
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


static func _part(parent: Node3D, mesh: Mesh, m: Material, pos: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = pos
	mi.rotation_degrees = rot
	parent.add_child(mi)
	return mi


## A small spaceship pointing down -Z: a flat dart with two engine pods. Pirates get fins and prongs.
static func ship(body: Color, trim: Color, glow: Color, pirate := false) -> Node3D:
	var root := Node3D.new()
	var body_m := mat(body)
	var trim_m := mat(trim)
	var glow_m := mat(glow, 3.0, true)
	var wedge := PrismMesh.new()
	wedge.size = Vector3(3.2, 5.0, 0.8)
	_part(root, wedge, body_m, Vector3(0, 0, -0.2), Vector3(-90, 0, 0))
	var spine := BoxMesh.new()
	spine.size = Vector3(0.9, 0.7, 3.6)
	_part(root, spine, trim_m, Vector3(0, 0.35, 0.5))
	var cockpit := SphereMesh.new()
	cockpit.radius = 0.42
	cockpit.height = 0.6
	_part(root, cockpit, glow_m, Vector3(0, 0.7, -0.6))
	var pod := CylinderMesh.new()
	pod.top_radius = 0.42
	pod.bottom_radius = 0.5
	pod.height = 1.8
	var nozzle := CylinderMesh.new()
	nozzle.top_radius = 0.36
	nozzle.bottom_radius = 0.36
	nozzle.height = 0.12
	for sx in [-1.0, 1.0]:
		_part(root, pod, trim_m, Vector3(1.05 * sx, 0.05, 2.0), Vector3(90, 0, 0))
		var n := _part(root, nozzle, glow_m, Vector3(1.05 * sx, 0.05, 2.95), Vector3(90, 0, 0))
		n.name = "Nozzle"
	if pirate:
		var fin := BoxMesh.new()
		fin.size = Vector3(0.12, 1.5, 1.8)
		var prong := BoxMesh.new()
		prong.size = Vector3(0.22, 0.22, 2.4)
		for sx in [-1.0, 1.0]:
			_part(root, fin, trim_m, Vector3(1.55 * sx, 0.55, 1.4), Vector3(0, 0, -28 * sx))
			_part(root, prong, trim_m, Vector3(0.7 * sx, 0.0, -2.6))
	return root


static func planet(c1: Color, c2: Color, radius: float, seed_i: int) -> Node3D:
	var root := Node3D.new()
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	sm.radial_segments = 48
	sm.rings = 24
	var n := FastNoiseLite.new()
	n.seed = seed_i
	n.frequency = 0.012
	n.fractal_octaves = 4
	var g := Gradient.new()
	g.set_color(0, c1)
	g.set_color(1, c2)
	var nt := NoiseTexture2D.new()
	nt.width = 512
	nt.height = 256
	nt.seamless = true
	nt.noise = n
	nt.color_ramp = g
	var m := StandardMaterial3D.new()
	m.albedo_texture = nt
	m.roughness = 1.0
	var body := _part(root, sm, m, Vector3.ZERO)
	body.name = "Body"
	# the docking ring round the planet
	var ring := TorusMesh.new()
	ring.inner_radius = radius * 1.32
	ring.outer_radius = radius * 1.38
	ring.rings = 64
	_part(root, ring, mat(Color(1.0, 0.7, 0.35), 1.6, true), Vector3.ZERO, Vector3(6, 0, 4))
	return root


static func star(radius: float) -> Node3D:
	var root := Node3D.new()
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	_part(root, sm, mat(Color(1.0, 0.86, 0.6), 2.5, true), Vector3.ZERO)
	var halo := QuadMesh.new()
	halo.size = Vector2(radius * 6.0, radius * 6.0)
	var gt := GradientTexture2D.new()
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.75, 0.4, 0.7))
	g.set_color(1, Color(1.0, 0.5, 0.2, 0.0))
	gt.gradient = g
	var hm := StandardMaterial3D.new()
	hm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	hm.albedo_texture = gt
	_part(root, halo, hm, Vector3.ZERO)
	return root


static func derelict() -> Node3D:
	var root := Node3D.new()
	var m := mat(Color(0.45, 0.42, 0.4))
	var a := BoxMesh.new()
	a.size = Vector3(3.0, 1.4, 5.0)
	_part(root, a, m, Vector3.ZERO, Vector3(10, 20, 30))
	var b := BoxMesh.new()
	b.size = Vector3(1.2, 1.2, 2.6)
	_part(root, b, m, Vector3(2.2, 0.6, 1.0), Vector3(40, 0, 15))
	var lamp := SphereMesh.new()
	lamp.radius = 0.5
	lamp.height = 1.0
	_part(root, lamp, mat(Color(0.4, 0.8, 1.0), 4.0, true), Vector3(0, 1.2, 0))
	return root


static func storm(radius: float) -> Node3D:
	var root := Node3D.new()
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 1.0
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color(0.85, 0.55, 0.25, 0.28)
	var n := FastNoiseLite.new()
	n.frequency = 0.02
	var nt := NoiseTexture2D.new()
	nt.seamless = true
	nt.noise = n
	m.albedo_texture = nt
	_part(root, sm, m, Vector3.ZERO)
	return root


static func blast(c: Color) -> MeshInstance3D:
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	var m := mat(c, 3.0, true)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var mi := MeshInstance3D.new()
	mi.mesh = sm
	mi.material_override = m
	return mi
