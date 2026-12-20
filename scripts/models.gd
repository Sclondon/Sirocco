class_name Models
extends RefCounted
## Looks: the fleet models (glb), and placeholder planets, stars, wrecks and blasts from Godot primitives.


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


## One of the fleet: the user's turnaround sheets made into models (tools/fleet_ships.py), nose -Z, centred,
## sized in metres. Used for the player's hulls (Data.HULLS), the pirates and passing traders.
static func fleet(model_name: String) -> Node3D:
	var root := Node3D.new()
	root.add_child((load("res://assets/models/ships/%s.glb" % model_name) as PackedScene).instantiate())
	return root


static func hull_ship(h: int) -> Node3D:
	return fleet(String(Data.HULLS[h]["model"]))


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
	# no rings round planets (the user, 2026-12-20); docking is flying close and the dock button
	return root


static func star(radius: float, c := Color(1.0, 0.86, 0.6)) -> Node3D:
	var root := Node3D.new()
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	_part(root, sm, mat(c, 2.5, true), Vector3.ZERO)
	var halo := QuadMesh.new()
	halo.size = Vector2(radius * 6.0, radius * 6.0)
	var gt := GradientTexture2D.new()
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	var g := Gradient.new()
	g.set_color(0, Color(c.r, c.g * 0.88, c.b * 0.7, 0.7))
	g.set_color(1, Color(c.r, c.g * 0.6, c.b * 0.35, 0.0))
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
