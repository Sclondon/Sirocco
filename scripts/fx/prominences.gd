class_name Prominences
extends MeshInstance3D
## Prominences and flares on a star (the user, 2026-12-22: "stars need flares and arcs"). One ribbon mesh shared by
## every star (slots of STRANDS strands, SEGS segments each), drawn by shaders/prominence.gdshader, which moves all of
## it from TIME. Models.star hangs one on each star's root, so it grows and shrinks with the star and is hidden with
## it when the system is only a point. Per star, `tune` sets the look by its kind (from its colour and size): red
## dwarfs flare often and hard, giants have huge slow loops, blue-white stars fewer, thinner ones. When the star comes
## into view it notes where the camera is (`view`), so most new loops come up at the edge seen from there.

const SHADER := preload("res://shaders/prominence.gdshader")
const TEX := "res://assets/stars/prominence.png"
const LOOP_SLOTS := 11 # 5 big and 6 small (as in the shader)
const FLARE_SLOTS := 3
const STRANDS := 10
const SEGS := 40

static var _mesh: ArrayMesh


static func make(s: int) -> MeshInstance3D:
	var mi := Prominences.new()
	mi.name = "Prominences"
	mi.mesh = _shared_mesh()
	var r := Data.star_radius(s)
	mi.custom_aabb = AABB(-Vector3.ONE * r * 2.0, Vector3.ONE * r * 4.0) # (the shader moves every vertex)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("strands", load(TEX))
	tune(m, s)
	mi.material_override = m
	return mi


var _view := Vector3.ZERO
var _clock := 0.0


func _ready() -> void:
	_clock = fmod(Time.get_ticks_msec() / 1000.0, 3600.0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED:
		set_process(is_visible_in_tree())


## Feeds the clock, and notes the camera's place whenever it has moved far round the star or much nearer or farther
## (arrival, the flydown to ride it): loops that begin after that come up at the edge seen from the new place, and
## the ones already up keep where they stand, so nothing jumps.
func _process(delta: float) -> void:
	var m := material_override as ShaderMaterial
	var was := _clock
	_clock = fmod(_clock + delta, 3600.0)
	if _clock < was: # (the hour wrapped: every cycle starts again, all by the newest place)
		m.set_shader_parameter("view_old", _view)
		m.set_shader_parameter("view_at", -1.0e9)
	m.set_shader_parameter("clock", _clock)
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var at := to_local(cam.global_position)
	var moved := _view == Vector3.ZERO
	if not moved:
		var ratio := at.length() / maxf(_view.length(), 0.001)
		moved = at.angle_to(_view) > 0.45 or ratio > 1.6 or ratio < 0.6
	if moved:
		m.set_shader_parameter("view_old", _view if _view != Vector3.ZERO else at)
		m.set_shader_parameter("view", at)
		m.set_shader_parameter("view_at", _clock)
		_view = at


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
	var yel := (1.0 - red) * (1.0 - blue)
	# loop colours: red stars their own; yellow a deeper gold to orange, blue-white an electric blue to violet, so
	# they stand out of the pale corona
	var l_hot := hot.lerp(Color.WHITE, 0.15).lerp(Color(1.0, 0.72, 0.22), yel).lerp(Color(0.38, 0.48, 1.0), blue)
	var l_cool := cool.lerp(Color(0.92, 0.3, 0.04), yel).lerp(Color(0.32, 0.12, 0.95), blue)
	m.set_shader_parameter("hot", l_hot)
	m.set_shader_parameter("cool", l_cool)
	m.set_shader_parameter("bright", lerpf(1.3, 1.0, blue)) # (brighter would wash the blue to white)
	m.set_shader_parameter("loops", clampf(roundf(5.0 + 0.4 * red - 2.0 * blue + odd * 0.4), 3.0, 5.0))
	m.set_shader_parameter("small", clampf(roundf(5.0 + red - 3.0 * blue), 2.0, 6.0))
	m.set_shader_parameter("span", lerpf(1.0, 1.5, big) * lerpf(1.0, 0.75, blue) * lerpf(1.0, 1.35, yel))
	m.set_shader_parameter("tall", lerpf(1.0, 1.3, big) * lerpf(1.0, 1.5, blue) * lerpf(1.0, 1.2, yel))
	m.set_shader_parameter("life", lerpf(60.0, 110.0, big) * lerpf(1.0, 0.8, red * (1.0 - big)))
	m.set_shader_parameter("width", lerpf(0.0055, 0.0045, blue) * lerpf(1.0, 1.15, red))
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
