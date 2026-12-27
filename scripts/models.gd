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


## One shared sphere of radius 1 per detail (radial segments, rings): every planet, cloud shell, air shell, scenery
## moon and star scales its MeshInstance3D to its size instead of owning its own SphereMesh. Each SphereMesh is its own
## GPU vertex and index buffer, and every body of every system is built at start: 230 spheres held ~16 MB of buffer
## memory, the shared ones ~0.2 MB (2026-12-23, the mesh buffer audit).
static var _spheres := {}


static func unit_sphere(segments: int, rings: int) -> SphereMesh:
	var k := Vector2i(segments, rings)
	if not _spheres.has(k):
		var sm := SphereMesh.new()
		sm.radius = 1.0
		sm.height = 2.0
		sm.radial_segments = segments
		sm.rings = rings
		_spheres[k] = sm
	return _spheres[k]


static func _part(parent: Node3D, mesh: Mesh, m: Material, pos: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = pos
	mi.rotation_degrees = rot
	parent.add_child(mi)
	return mi


static var _hull_mats := {} # one-mesh ship's file name -> its .tres, held (freed with its last ship it was read, and tinted, anew)


## One of the fleet: the user's turnaround sheets made into models (tools/fleet_ships.py), nose -Z, centred,
## sized in metres. Used for the player's hulls (Data.HULLS), the pirates and passing traders.
## A hull rebuilt with moving parts (ShipRig.HULLS) comes as its one-mesh version here (one draw: ships you don't fly);
## fleet_parts() has the parts.
static func fleet(model_name: String) -> Node3D:
	var root := Node3D.new()
	var r := ShipRig.row(model_name)
	if not r.is_empty():
		if r.has("whole"): # (the highliner: one file, its parts always there)
			root.free()
			return fleet_parts(model_name)
		root.set_meta("one", model_name)
		var g := (load("res://assets/models/ships/%s_far.glb" % r["glb"]) as PackedScene).instantiate()
		if not _hull_mats.has(r["glb"]):
			_hull_mats[r["glb"]] = load("res://assets/models/ships/%s.tres" % r["glb"])
		var m: Material = _hull_mats[r["glb"]]
		for mi: MeshInstance3D in g.find_children("*", "MeshInstance3D", true, false):
			mi.set_surface_override_material(0, m)
		root.add_child(g)
		if r.has("fight"):
			ShipRig.keep(r) # (its parts read while it is out of sight, so joining a fight costs no load)
		return root
	root.add_child((load("res://assets/models/ships/%s.glb" % model_name) as PackedScene).instantiate())
	return root


## The file a lane ship's model comes from (Lanes' names: "house:vael" or a fleet model).
static func lane_path(model: String) -> String:
	if model.begins_with("house:") and ShipRig.row(model).is_empty():
		return "res://assets/models/houses/%s.glb" % model.substr(6)
	var r := ShipRig.row(model)
	return "res://assets/models/ships/%s.glb" % (model if r.is_empty() else "%s_far" % r["glb"])


## A fleet model with its moving parts at rest (your ship, the viewers, a pirate in a fight); fleet() when it has none.
static func fleet_parts(model_name: String) -> Node3D:
	var r := ShipRig.row(model_name)
	if r.is_empty():
		return fleet(model_name)
	var root := Node3D.new()
	root.add_child((load("res://assets/models/ships/%s.glb" % r["glb"]) as PackedScene).instantiate())
	return ShipRig.rest(root, model_name)


## Gives a fleet model its full 1024 px colour maps for a close look (the ship viewer, the ships page). In play the
## maps import at 512 (GPU memory on phones); copies of the flyable hulls' 1024 JPEGs sit in assets/models/ships/full/
## as plain files (importer "keep", exported as is) and are read here into textures owned by this model's own material
## copies, so they leave GPU memory when the model is freed. Does nothing for a map with no copy there. A new hull:
## copy its _color.jpg there with the same one-line .import.
static func full_maps(root: Node) -> void:
	var done := {}
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var m := mi.get_active_material(s) as StandardMaterial3D
			if m == null or m.albedo_texture == null:
				continue
			var path := m.albedo_texture.resource_path
			if not path.ends_with("_color.jpg"):
				continue
			if not done.has(m):
				var full := path.get_base_dir() + "/full/" + path.get_file()
				if not FileAccess.file_exists(full):
					continue
				var img := Image.load_from_file(full)
				if img == null or img.is_empty():
					continue
				img.generate_mipmaps()
				var c := m.duplicate() as StandardMaterial3D
				c.albedo_texture = ImageTexture.create_from_image(img)
				done[m] = c
			mi.set_surface_override_material(s, done[m])


## A great house's own warship (Data.HOUSE_SHIPS, e.g. "vael"), from assets/models/houses/ (tools/house_ships.py).
## Real size, nose -Z, like fleet(): the glb is child 0 so lanes can hang the engine glow on it.
static func house_ship(model_name: String) -> Node3D:
	if not ShipRig.row("house:" + model_name).is_empty(): # (rebuilt with moving parts: its one-mesh version)
		return fleet("house:" + model_name)
	var root := Node3D.new()
	root.add_child((load("res://assets/models/houses/%s.glb" % model_name) as PackedScene).instantiate())
	return root


## Hull h as the player flies it: a carrier, its model drawn Data.CARRIER_SCALE times its size. The root is scaled,
## so the engine glow (a child, placed and sized in model metres) grows with it. (Ship previews reframe it anyway.)
## A house design (a "house:<model>" row, the user's "use your planet's ship") is fitted to the row's size first:
## the glb's own children are scaled by hull_fit(h), so Main's box (_model_box), muzzles, bay, orbit floor, console
## clearance, the tow's start and the gates' ghost all read the fitted hull the same as a fleet hull's.
static func hull_ship(h: int) -> Node3D:
	var model := String(Data.HULLS[h]["model"])
	var m: Node3D
	if model.begins_with("house:"):
		m = house_ship(model.substr(6)) if ShipRig.row(model).is_empty() else fleet_parts(model)
		var k := hull_fit(h)
		for c in m.get_child(0).get_children():
			if c is Node3D:
				(c as Node3D).transform = (c as Node3D).transform.scaled(Vector3.ONE * k)
	else:
		m = fleet_parts(model)
	m.scale = Vector3.ONE * Data.CARRIER_SCALE
	return m


# The engine colour of a house design flown by the player (pale cyan-white, no side's colour), and no banner light,
# so you are never taken for that side's patrol at a glance (the coordinator's brief). Claude's pick.
const PLAYER_ENGINE := {"col": Color(0.55, 0.95, 1.0), "core": Color(0.92, 1.0, 1.0)}
static var _fits := {}


## How much a house design is scaled to stand as hull h: the row's size (its largest dimension, m) over the model's
## own, measured once from the glb. 1 for fleet hulls.
static func hull_fit(h: int) -> float:
	var model := String(Data.HULLS[h]["model"])
	if not model.begins_with("house:"):
		return 1.0
	if not _fits.has(model):
		if ShipRig.row(model).has("box"):
			var s: Vector3 = (ShipRig.row(model)["box"] as AABB).size
			_fits[model] = float(Data.HULLS[h]["size"]) / maxf(s.x, maxf(s.y, s.z))
			return float(_fits[model])
		var n := house_ship(model.substr(6))
		var box := AABB()
		var first := true
		for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
			var t := Transform3D.IDENTITY
			var p: Node = mi
			while p != null and p != n:
				if p is Node3D:
					t = (p as Node3D).transform * t
				p = p.get_parent()
			var b := t * mi.get_aabb()
			box = b if first else box.merge(b)
			first = false
		n.free()
		var big := maxf(box.size.x, maxf(box.size.y, box.size.z))
		_fits[model] = float(Data.HULLS[h]["size"]) / big if big > 0.01 else 1.0
	return float(_fits[model])


## The box the game plays with for hull h, in the space of its glb (`glb`, the model's first child): the row's own
## ("box" in ShipRig.HULLS, for a model that replaced one of other proportions), else the model's bounds.
static func hull_box(h: int, glb: Node3D) -> AABB:
	var r := ShipRig.row(String(Data.HULLS[h]["model"]))
	if not r.has("box"):
		return Main._model_box(glb)
	var b: AABB = r["box"]
	var k := hull_fit(h)
	return AABB(b.position * k, b.size * k)


## Hull h's engine glow row, in the hull's own metres (EngineGlow.setup): a fleet hull's row as it is; a house design
## its house's nozzles (Data.HOUSE_SHIPS) fitted by hull_fit, in PLAYER_ENGINE's colours.
static func hull_engine(h: int) -> Dictionary:
	var model := String(Data.HULLS[h]["model"])
	if not model.begins_with("house:"):
		return Data.HULLS[h].get("engine", {})
	var e: Dictionary = Data.engine_for(model).duplicate(true)
	var k := hull_fit(h)
	var noz: Array = []
	for v: Vector3 in e.get("nozzles", []):
		noz.append(v * k)
	e["nozzles"] = noz
	for key in ["size", "len", "ring"]:
		if e.has(key):
			e[key] = float(e[key]) * k
	e["col"] = PLAYER_ENGINE["col"]
	e["core"] = PLAYER_ENGINE["core"]
	return e


## A carrier's fighter of `kind` (Data.FIGHTER_KINDS: interceptor, bomber, drone, scout), one mesh, from the file all four share
## (assets/models/fighters/fighters.glb: one set of maps; tools/build_fighters_v2.py, bake_fighters.py), its root scaled by
## Data.FIGHTER's scale so its glow follows. `-- --old-ships` has the ones before.
static func fighter(kind: String = "interceptor") -> Node3D:
	var root := Node3D.new()
	if ShipRig.old:
		root.add_child((load("res://assets/models/fighters/%s.glb" % kind) as PackedScene).instantiate())
	else:
		var all := (load("res://assets/models/fighters/fighters.glb") as PackedScene).instantiate()
		var one := all.find_child(kind, true, false) as Node3D
		one.owner = null
		one.get_parent().remove_child(one)
		one.transform = Transform3D.IDENTITY
		root.add_child(one)
		all.free()
	root.scale = Vector3.ONE * float(Data.FIGHTER["scale"])
	return root


## Planet i as its look in Data.PLANETS says: a sphere with the shared planet shader and its own baked maps
## (tools/bake_planets.gd), and, if it has air, a slightly bigger shell with the shared atmosphere shader.
## Its node is named "Body" (turned slowly by Main). Rings where the row has "ring" (the user's early "no rings" was
## replaced 2026-12-21: "we need more ringed planets and some ice giants like uranus and neptune").
static func planet(i: int) -> Node3D:
	var look := Data.planet_look(i)
	var radius := Data.planet_radius(i)
	var key := Data.planet_key(i)
	var sun := Data.system_pos(Data.planet_system(i))
	var sun_col: Color = Data.SYSTEMS[Data.planet_system(i)]["col"]
	var root := Node3D.new()
	var m := ShaderMaterial.new()
	m.shader = PLANET_SHADER
	_map(root, m, "surface", "res://assets/planets/%s_surface.png" % key)
	var cover := float(look.get("clouds", 0.0))
	if cover > 0.0:
		_map(root, m, "clouds", "res://assets/planets/%s_clouds.png" % key)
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
	var body := _part(root, unit_sphere(64, 32), m, Vector3.ZERO)
	body.scale = Vector3.ONE * radius # (the shared unit sphere; its children, the cloud shells, are in its units)
	body.name = "Body"
	body.layers = 2 # out of reach of the far light meant for ships (Main)
	if cover > 0.0:
		var storms: Array = look.get("storms", [])
		var vs := PackedVector4Array()
		for st: Array in storms:
			# latitude, longitude, size (radians) and a slow drift west, a little different for each
			vs.append(Vector4(deg_to_rad(st[0]), deg_to_rad(st[1]), deg_to_rad(st[2]), 0.006 + 0.002 * vs.size()))
		for layer in 2:
			var cm := ShaderMaterial.new()
			cm.shader = CLOUD_SHADER
			_map(root, cm, "clouds", "res://assets/planets/%s_clouds.png" % key)
			cm.set_shader_parameter("storm", STORM_TEX)
			cm.set_shader_parameter("detail", CLOUD_DETAIL)
			cm.set_shader_parameter("cover", cover)
			cm.set_shader_parameter("grain", float(look.get("cloud_grain", 1.0)))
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
			var cl := _part(body, unit_sphere(64, 32), cm, Vector3.ZERO) # on the turning body, so the shadows stay under the clouds
			cl.scale = Vector3.ONE * (1.0 + (CLOUD_LOW if layer == 0 else CLOUD_HIGH)) # (in the body's units: 1 = its radius)
			cl.name = "Clouds" if layer == 0 else "Tops"
			cl.layers = 2
			cl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			cl.sorting_offset = float(layer) # the tops draw after the deck
	var thick := float(look.get("atmo_thick", 0.0))
	if ak > 0.0 and thick > 0.0:
		var am := ShaderMaterial.new()
		am.shader = ATMO_SHADER
		am.set_shader_parameter("atmo_color", atmo)
		am.set_shader_parameter("strength", ak)
		am.set_shader_parameter("inner", 0.985 / (1.0 + thick)) # (in the mesh's units: the shell is the unit sphere)
		am.set_shader_parameter("outer", 1.0)
		am.set_shader_parameter("sun_pos", sun)
		var air := _part(root, unit_sphere(48, 24), am, Vector3.ZERO)
		air.scale = Vector3.ONE * radius * (1.0 + thick)
		air.name = "Air"
		air.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# scenery moons (gas giants with many): small spheres on tilted orbits out of the plane, wearing a reachable
	# moon's map with the same planet shader; children of the planet, so they shrink and grow with it. No catching,
	# no labels, no collision (nothing in the game looks at them).
	for sc: Array in Data.PLANETS[i].get("scenery", []):
		var mm := ShaderMaterial.new()
		mm.shader = PLANET_SHADER
		_map(root, mm, "surface", "res://assets/planets/%s_surface.png" % String(sc[4]), false) # (tiny always: the small map)
		mm.set_shader_parameter("liquid_shine", 0.0)
		mm.set_shader_parameter("land_rough", 0.95)
		mm.set_shader_parameter("atmo_strength", 0.0)
		mm.set_shader_parameter("sun_pos", sun)
		mm.set_shader_parameter("sun_color", sun_col)
		var a := deg_to_rad(float(sc[3]))
		var t := deg_to_rad(float(sc[2]))
		var moon := _part(root, unit_sphere(24, 12), mm, Vector3(cos(a) * cos(t), sin(t), sin(a) * cos(t)) * float(sc[1]))
		moon.scale = Vector3.ONE * float(sc[0])
		moon.name = "Scenery"
		moon.layers = 2
		moon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Saturn's ring (the one planet with one: the user's "no rings" was for the made-up worlds): a flat band baked
	# in assets/planets/ring.png, on the same flat additive material setup as the galaxy haze and the ship effects
	# (so no new shader program), both windings so it shows from above and below
	var ring: Array = Data.PLANETS[i].get("ring", [])
	if ring.size() == 3:
		var rm := StandardMaterial3D.new()
		rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		# blended, not added (2026-12-22): added light washed the front of the ring over the globe, as if see-through;
		# the ring maps carry their density in alpha. One more StandardMaterial variant (unshaded, alpha).
		rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		rm.albedo_color = (look["dot"] as Color).lerp(Color.WHITE, 0.15) * 0.8 # unshaded beside a lit globe: dimmer, warmer
		rm.albedo_color.a = 1.0
		rm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		rm.disable_fog = true
		rm.disable_receive_shadows = true
		rm.render_priority = 1
		# each ringed world may have its own profile (tools/bake_worlds.gd: <ring_tex>_ring.png), else Saturn's
		var rtex := "res://assets/planets/%s_ring.png" % String(Data.PLANETS[i]["ring_tex"]) if Data.PLANETS[i].has("ring_tex") else "res://assets/planets/ring.png"
		root.set_meta("maps", (root.get_meta("maps", []) as Array) + [[rm, "", rtex]])
		var band := _part(root, _annulus(radius * float(ring[0]), radius * float(ring[1]), 96), rm, Vector3.ZERO, Vector3(float(ring[2]), 0.0, 0.0))
		band.name = "Ring"
		band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return root


## A flat ring between radii r0 and r1 in the XZ plane, UV.x from the inner edge (0) to the outer (1), with both
## windings so it is seen from either side without turning culling off.
static func _annulus(r0: float, r1: float, seg: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in seg:
		var a0 := TAU * k / seg
		var a1 := TAU * (k + 1) / seg
		var p := [Vector3(cos(a0), 0, sin(a0)) * r0, Vector3(cos(a0), 0, sin(a0)) * r1, Vector3(cos(a1), 0, sin(a1)) * r1, Vector3(cos(a1), 0, sin(a1)) * r0]
		var u := [Vector2(0, 0.5), Vector2(1, 0.5), Vector2(1, 0.5), Vector2(0, 0.5)]
		for tri in [[0, 1, 2], [0, 2, 3], [0, 2, 1], [0, 3, 2]]:
			for v in tri:
				st.set_normal(Vector3.UP)
				st.set_uv(u[v])
				st.add_vertex(p[v])
	return st.commit()


## Notes a map to load later: planet maps are loaded only while their system is near (Main.set_system_maps), so
## the 46 bodies' textures are never all in memory at once on a phone.
## `detail` false keeps it at the small map even up close (scenery moons). Tiers: MAP_TIERS below.
static func _map(root: Node3D, m: Material, param: String, path: String, detail := true) -> void:
	root.set_meta("maps", (root.get_meta("maps", []) as Array) + [[m, param, path, detail]])


## Decision: planet maps by drawn size (the coordinator, 2026-12-23: "a small version for the far bodies of the
## active system, the full map only for the one or two you're near, eased in before it's noticeable"; no lower
## resolution up close). A body draws the smallest of 256x128 (tier 0), 512x256 (1) or the full 1024x512 (2) that
## still gives at least a texel a pixel across its disc (Main._map_detail picks the tier and puts it on here), so at
## each switch the bigger map's mip level is the smaller map's size and nothing changes on screen. The smaller tiers
## are read straight out of the full map's imported file: a lossy map's .ctex keeps every mip level as its own WebP,
## so tier 1 is its levels from the second down, decoded into an ImageTexture with the same pixels (no copies in the
## pck: the copies in assets/planets/small/ and mid/ cost 6.5 MB of download and are retired, .gdignore'd). A map
## the file can't give that way (Basis: Ennedi) loads whole. Memory a map (RGBA8 with mips): 0.17 MB small, 0.67
## mid, 2.8 full. Mipmapping and on-demand loading of a lower level is the usual texture streaming; Godot 4 has none
## built in.
static var _tiers := {} # "path|tier" -> WeakRef to the texture made (shared while anything holds it)


## The map at tier t (0 small, 1 mid, 2 full) for a full map's path.
static func tier_tex(path: String, t: int) -> Texture2D:
	if t >= 2:
		return load(path)
	var k := "%s|%d" % [path, t]
	var w: WeakRef = _tiers.get(k)
	var tex: Texture2D = w.get_ref() if w != null else null
	if tex == null:
		tex = _from_mips(path, 2 - t)
		if tex == null:
			return load(path)
		_tiers[k] = weakref(tex)
	return tex


## The full map at path with its first `skip` mip levels left out, read from its imported .ctex (WebP levels), or null.
static func _from_mips(path: String, skip: int) -> Texture2D:
	var cf := ConfigFile.new()
	if cf.load(path + ".import") != OK:
		return null
	var f := FileAccess.open(String(cf.get_value("remap", "path", "")), FileAccess.READ)
	if f == null or f.get_buffer(4).get_string_from_ascii() != "GST2":
		return null
	f.seek(36)
	if f.get_32() != 2: # (2: WebP levels; lossless PNG and Basis are stored otherwise)
		return null
	var w := f.get_16()
	var h := f.get_16()
	var levels := f.get_32() + 1
	f.get_32()
	var data := PackedByteArray()
	var fmt := -1
	for i in levels:
		var n := f.get_32()
		if i < skip:
			f.seek(f.get_position() + n)
			continue
		var im := Image.new()
		if im.load_webp_from_buffer(f.get_buffer(n)) != OK:
			return null
		if fmt < 0:
			fmt = im.get_format()
		elif im.get_format() != fmt:
			im.convert(fmt)
		data.append_array(im.get_data())
	if fmt < 0:
		return null
	var out := Image.create_from_data(maxi(w >> skip, 1), maxi(h >> skip, 1), true, fmt, data)
	return ImageTexture.create_from_image(out) if out != null else null


## The full maps of a planet node that set_detail would load at tier 2 (only those drawn by size).
static func tier_paths(root: Node3D) -> PackedStringArray:
	var out := PackedStringArray()
	for e: Array in root.get_meta("maps", []):
		if _tiered(e) and not out.has(String(e[2])):
			out.append(String(e[2]))
	return out


static func _tiered(e: Array) -> bool:
	return e.size() > 3 and bool(e[3])


## The tier a planet node draws now (0 until Main raises it).
static func tier(root: Node3D) -> int:
	return int(root.get_meta("tier", 0))


## Loads (on) or lets go of (off) every map a planet node noted with _map, at its tier (set_detail).
static func set_maps(root: Node3D, on: bool) -> void:
	if not on:
		root.set_meta("tier", 0) # (back on, it starts small and Main decides again)
	var t := tier(root)
	for e: Array in root.get_meta("maps", []):
		_put(e, tier_tex(String(e[2]), t if _tiered(e) else 0) if on else null)


## Puts a planet's maps at tier t (only on a planet whose maps are on: its system is drawn).
static func set_detail(root: Node3D, t: int) -> void:
	if tier(root) == t:
		return
	root.set_meta("tier", t)
	for e: Array in root.get_meta("maps", []):
		if _tiered(e):
			_put(e, tier_tex(String(e[2]), t))


static func _put(e: Array, tex: Texture2D) -> void:
	if e[0] is ShaderMaterial:
		(e[0] as ShaderMaterial).set_shader_parameter(String(e[1]), tex)
	else:
		(e[0] as StandardMaterial3D).albedo_texture = tex


## Star s: its disc with the shared star shader (Data.SYSTEMS colours), a corona and a wide soft glow, both
## billboards with baked textures tinted the star's colour (the same kind of material as the far-off points).
static func star(s: int) -> Node3D:
	var d: Dictionary = Data.SYSTEMS[s]
	var radius := Data.star_radius(s)
	var col: Color = d["col"]
	var root := Node3D.new()
	var m := ShaderMaterial.new()
	m.shader = STAR_SHADER
	m.set_shader_parameter("plasma", load("res://assets/stars/plasma.png"))
	m.set_shader_parameter("granules", load("res://assets/stars/granules.png"))
	m.set_shader_parameter("hot", d["hot"])
	m.set_shader_parameter("cool", d["cool"])
	m.set_shader_parameter("flow", float(d["flow"]))
	m.set_shader_parameter("seed", fmod(s * 0.618034 + 0.13, 1.0)) # its own turn and mirror of the shared map
	var disc := _part(root, unit_sphere(48, 24), m, Vector3.ZERO)
	disc.scale = Vector3.ONE * radius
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
	# prominences and flares (the user: "stars need flares and arcs"): one shared ribbon mesh, moved by its shader
	root.add_child(Prominences.make(s))
	# a companion star (Alpha Centauri B, Sirius B, Algol's, Spica's, Polaris B, Eta Carinae's): scenery hung out of
	# the plane off the main star, with the same star shader and a corona; a child, so it swells and shrinks with it
	if d.has("pair"):
		var pr: Dictionary = d["pair"]
		var pair := Node3D.new()
		pair.name = "Pair"
		pair.position = pr["at"]
		root.add_child(pair)
		var pm := ShaderMaterial.new()
		pm.shader = STAR_SHADER
		pm.set_shader_parameter("plasma", load("res://assets/stars/plasma.png"))
		pm.set_shader_parameter("granules", load("res://assets/stars/granules.png"))
		pm.set_shader_parameter("hot", pr["hot"])
		pm.set_shader_parameter("cool", pr["cool"])
		pm.set_shader_parameter("flow", float(d["flow"]) * 1.3)
		pm.set_shader_parameter("seed", fmod(s * 0.618034 + 0.61, 1.0))
		var pd := _part(pair, unit_sphere(32, 16), pm, Vector3.ZERO)
		pd.scale = Vector3.ONE * float(pr["r"])
		pd.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_glow_quad(pair, "res://assets/stars/corona.png", float(pr["r"]) * 6.0, (pr["col"] as Color) * 1.1)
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
