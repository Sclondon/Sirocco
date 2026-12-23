class_name Prominences
extends RefCounted
## Prominences and flares on a star (the user, 2026-12-22: "stars need flares and arcs"). One ribbon mesh shared by
## every star (SLOTS bundles of STRANDS strands, SEGS segments each), drawn by shaders/prominence.gdshader, which
## moves all of it from TIME. Models.star hangs one on each star's root, so it grows and shrinks with the star and is
## hidden with it when the system is only a point. Per star, `tune` sets the look by its kind (from its colour and
## size): red dwarfs flare often and hard, giants have huge slow loops, blue-white stars fewer, thinner ones.

const SHADER := preload("res://shaders/prominence.gdshader")
const TEX := "res://assets/stars/prominence.png"
const LOOP_SLOTS := 11 # (as in the shader)
const FLARE_SLOTS := 3
const STRANDS := 6
const SEGS := 40

static var _mesh: ArrayMesh


static func make(s: int) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "Prominences"
	mi.mesh = _shared_mesh()
	var r := Data.star_radius(s)
	mi.custom_aabb = AABB(-Vector3.ONE * r * 2.5, Vector3.ONE * r * 5.0) # (the shader moves every vertex)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("strands", load(TEX))
	tune(m, s)
	mi.material_override = m
	return mi


## The star's kind sets the numbers; its seed (the star shader's) sets where everything is.
static func tune(m: ShaderMaterial, s: int) -> void:
	var d: Dictionary = Data.SYSTEMS[s]
	var hot: Color = d["hot"]
	var cool: Color = d["cool"]
	var r := Data.star_radius(s)
	var temp := clampf((hot.b - hot.r + 0.65) / 0.7, 0.0, 1.0) # 0 red .. 1 blue, as the star shader reads it
	var big := clampf((r - 85.0) / 50.0, 0.0, 1.0) # the larger suns: giants
	var seed := fmod(s * 0.618034 + 0.13, 1.0)
	var odd := fmod(seed * 9.7, 1.0) # one more loop on some stars
	var red := 1.0 - smoothstep(0.15, 0.5, temp)
	var blue := smoothstep(0.6, 0.95, temp)
	m.set_shader_parameter("radius", r)
	m.set_shader_parameter("seed", seed)
	m.set_shader_parameter("turn", maxf(1.0, floorf(float(d["flow"]) * 5.0 + 0.5)))
	m.set_shader_parameter("hot", hot.lerp(Color.WHITE, 0.15))
	m.set_shader_parameter("cool", cool)
	m.set_shader_parameter("loops", clampf(roundf(8.0 + 2.0 * red - 3.0 * blue + odd), 5.0, 11.0))
	m.set_shader_parameter("span", lerpf(1.0, 1.5, big) * lerpf(1.0, 0.8, blue))
	m.set_shader_parameter("tall", lerpf(1.0, 1.3, big) * lerpf(1.0, 0.85, blue))
	m.set_shader_parameter("life", lerpf(60.0, 110.0, big) * lerpf(1.0, 0.8, red * (1.0 - big)))
	m.set_shader_parameter("width", lerpf(0.016, 0.01, blue) * lerpf(1.0, 1.2, red))
	m.set_shader_parameter("flare_every", lerpf(lerpf(60.0, 24.0, red), 150.0, blue) * lerpf(1.0, 1.6, big))
	m.set_shader_parameter("flare_hard", lerpf(lerpf(1.0, 1.6, red), 0.7, blue))


static func _shared_mesh() -> ArrayMesh:
	if _mesh != null:
		return _mesh
	var verts := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var idx := PackedInt32Array()
	for slot in LOOP_SLOTS + FLARE_SLOTS:
		for k in STRANDS:
			var base := verts.size()
			for i in SEGS + 1:
				var t := float(i) / SEGS
				for side in 2:
					verts.append(Vector3.ZERO)
					uv.append(Vector2(t, side))
					uv2.append(Vector2(slot, k))
			for i in SEGS:
				var a := base + i * 2
				idx.append_array([a, a + 1, a + 2, a + 1, a + 3, a + 2])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_INDEX] = idx
	_mesh = ArrayMesh.new()
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return _mesh
