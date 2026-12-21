class_name Models
extends RefCounted
## Looks: the fleet models (glb); planets and stars (spheres with the three shared shaders in shaders/ and baked
## maps); placeholder wrecks and blasts from Godot primitives.

const PLANET_SHADER := preload("res://shaders/planet.gdshader")
const ATMO_SHADER := preload("res://shaders/atmosphere.gdshader")
const STAR_SHADER := preload("res://shaders/star.gdshader")
const CLOUD_SHADER := preload("res://shaders/clouds.gdshader")
const STORM_TEX := preload("res://assets/planets/storm.png")
const CLOUD_DETAIL := preload("res://assets/planets/cloud_detail.png")
# The cloud layer floats this far above the surface, times the planet's radius: the deck, and its thicker tops.
const CLOUD_LOW := 0.025
const CLOUD_HIGH := 0.04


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


## Planet i as its look in Data.PLANETS says: a sphere with the shared planet shader and its own baked maps
## (tools/bake_planets.gd), and, if it has air, a slightly bigger shell with the shared atmosphere shader.
## Its node is named "Body" (turned slowly by Main). No rings round planets (the user, 2026-12-20).
static func planet(i: int) -> Node3D:
	var look := Data.planet_look(i)
	var radius := Data.planet_radius(i)
	var key := Data.planet_name(i).to_lower()
	var sun := Data.system_pos(Data.planet_system(i))
	var sun_col: Color = Data.SYSTEMS[Data.planet_system(i)]["col"]
	var root := Node3D.new()
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	sm.radial_segments = 64
	sm.rings = 32
	var m := ShaderMaterial.new()
	m.shader = PLANET_SHADER
	m.set_shader_parameter("surface", load("res://assets/planets/%s_surface.png" % key))
	var cover := float(look.get("clouds", 0.0))
	if cover > 0.0:
		m.set_shader_parameter("clouds", load("res://assets/planets/%s_clouds.png" % key))
		m.set_shader_parameter("cloud_cover", cover)
		m.set_shader_parameter("cloud_color", look.get("cloud_col", Color.WHITE))
		m.set_shader_parameter("cloud_speed", 0.008 if look["kind"] == "gas" else 0.004)
	var liquid := String(look.get("liquid", "water"))
	m.set_shader_parameter("liquid_rough", 0.08 if liquid == "glass" else 0.3)
	m.set_shader_parameter("liquid_shine", 0.0 if liquid == "lava" else (0.7 if liquid == "glass" else 1.0))
	if liquid == "lava":
		m.set_shader_parameter("liquid_glow", look.get("glow", Color(1.0, 0.4, 0.1)))
		m.set_shader_parameter("glow_power", 1.6)
	m.set_shader_parameter("land_rough", 0.6 if look["kind"] == "gas" else 0.95)
	var atmo: Color = look.get("atmo", Color.BLACK)
	var ak := float(look.get("atmo_k", 0.0))
	m.set_shader_parameter("atmo_color", atmo)
	m.set_shader_parameter("atmo_strength", ak)
	m.set_shader_parameter("sun_pos", sun)
	m.set_shader_parameter("sun_color", sun_col)
	var body := _part(root, sm, m, Vector3.ZERO)
	body.name = "Body"
	body.layers = 2 # out of reach of the far light meant for ships (Main)
	if cover > 0.0:
		var storms: Array = look.get("storms", [])
		var vs := PackedVector4Array()
		for st: Array in storms:
			# latitude, longitude, size (radians) and a slow drift west, a little different for each
			vs.append(Vector4(deg_to_rad(st[0]), deg_to_rad(st[1]), deg_to_rad(st[2]), 0.006 + 0.002 * vs.size()))
		for layer in 2:
			var cs := SphereMesh.new()
			cs.radius = radius * (1.0 + (CLOUD_LOW if layer == 0 else CLOUD_HIGH))
			cs.height = cs.radius * 2.0
			cs.radial_segments = 64
			cs.rings = 32
			var cm := ShaderMaterial.new()
			cm.shader = CLOUD_SHADER
			cm.set_shader_parameter("clouds", load("res://assets/planets/%s_clouds.png" % key))
			cm.set_shader_parameter("storm", STORM_TEX)
			cm.set_shader_parameter("detail", CLOUD_DETAIL)
			cm.set_shader_parameter("cover", cover)
			cm.set_shader_parameter("layer", float(layer))
			cm.set_shader_parameter("color", look.get("cloud_col", Color.WHITE))
			cm.set_shader_parameter("speed", 0.008 if look["kind"] == "gas" else 0.004)
			cm.set_shader_parameter("sun_pos", sun)
			cm.set_shader_parameter("sun_color", sun_col)
			cm.set_shader_parameter("storm_count", mini(vs.size(), 4))
			var padded := vs.duplicate()
			while padded.size() < 4:
				padded.append(Vector4.ZERO)
			cm.set_shader_parameter("storms", padded)
			var cl := _part(body, cs, cm, Vector3.ZERO) # on the turning body, so the shadows stay under the clouds
			cl.name = "Clouds" if layer == 0 else "Tops"
			cl.layers = 2
			cl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			cl.sorting_offset = float(layer) # the tops draw after the deck
	var thick := float(look.get("atmo_thick", 0.0))
	if ak > 0.0 and thick > 0.0:
		var shell := SphereMesh.new()
		shell.radius = radius * (1.0 + thick)
		shell.height = shell.radius * 2.0
		shell.radial_segments = 48
		shell.rings = 24
		var am := ShaderMaterial.new()
		am.shader = ATMO_SHADER
		am.set_shader_parameter("atmo_color", atmo)
		am.set_shader_parameter("strength", ak)
		am.set_shader_parameter("inner", radius * 0.985)
		am.set_shader_parameter("outer", shell.radius)
		am.set_shader_parameter("sun_pos", sun)
		var air := _part(root, shell, am, Vector3.ZERO)
		air.name = "Air"
		air.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return root


## Star s: its disc with the shared star shader (Data.SYSTEMS colours), a corona and a wide soft glow, both
## billboards with baked textures tinted the star's colour (the same kind of material as the far-off points).
static func star(s: int) -> Node3D:
	var d: Dictionary = Data.SYSTEMS[s]
	var radius := Data.star_radius(s)
	var col: Color = d["col"]
	var root := Node3D.new()
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	sm.radial_segments = 48
	sm.rings = 24
	var m := ShaderMaterial.new()
	m.shader = STAR_SHADER
	m.set_shader_parameter("plasma", load("res://assets/stars/plasma.png"))
	m.set_shader_parameter("hot", d["hot"])
	m.set_shader_parameter("cool", d["cool"])
	m.set_shader_parameter("flow", float(d["flow"]))
	var disc := _part(root, sm, m, Vector3.ZERO)
	disc.name = "Disc"
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var corona := _glow_quad(root, "res://assets/stars/corona.png", radius * 6.0, col * 1.2)
	corona.name = "Corona" # Main dims it as the camera comes down over the star (it whited out the sky in orbit)
	corona.set_meta("glow", col * 1.2)
	# a wider soft glow so the star reads from across the system; Main fades it out as the camera nears the star
	# (it tinted the whole view warm up close) and keeps its colour in metadata "glow"
	var glow := _glow_quad(root, "res://assets/galaxy/star_glow.png", radius * 8.0, col * 0.3)
	glow.name = "Glow"
	glow.set_meta("glow", col * 0.3)
	return root


static func _glow_quad(root: Node3D, tex: String, size: float, c: Color) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var gm := StandardMaterial3D.new()
	gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	gm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	gm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	gm.billboard_keep_scale = true
	gm.albedo_texture = load(tex)
	gm.albedo_color = c
	gm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	gm.disable_fog = true
	var mi := _part(root, q, gm, Vector3.ZERO)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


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
