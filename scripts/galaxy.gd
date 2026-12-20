class_name Galaxy
extends Node3D
## The spiral galaxy under the flight plane, built the way Spore's galaxy view is (the user, 2026-12-20:
## "needs to be constructed like the spore galaxy"): many thousands of single stars in 3D, a bright
## yellow-white bulge, five logarithmic spiral arms, a disc with real thickness (so it slides by in parallax),
## and a soft haze along the arms.
##
## Cheap for phones and the web: every star is one instance of ONE MultiMesh of billboard quads with ONE
## material (one small baked glow texture, each star's colour in its instance colour); the haze and core glow
## are one baked picture on one flat quad. Both additive, unlit, no depth write. Colour lives in data and
## textures (tools/bake_galaxy.gd bakes them), not shader maths. Seeded: the same galaxy every run.

const SEED := 20261220
const RADIUS := 11000.0 # world units from the core to the arms' ends (the map reaches about 2000)
const ARMS := 5 # Spore's galaxy has five arms
const PITCH := 0.40 # tan of the arms' pitch angle: lower winds them tighter
const ARM_START := 600.0 # radius where the arms leave the bulge
const BULGE := 700.0 # the bulge's scale radius (flattened to a lens, see HALF)
const STARS_BULGE := 9000
const STARS_ARMS := 56000
const STARS_DISC := 15000
const HALF := 90.0 # no star sits further than this above or below the mid-plane, so at the default depth (220)
# the disc stays 130 under the flight plane: clear of the lowest planet (radius 72) and star (90) bottoms
const GLOW_PATH := "res://assets/galaxy/star_glow.png" # loaded, not preloaded, so the bake tool can run before they exist
const HAZE_PATH := "res://assets/galaxy/haze.png"

var stars: MultiMeshInstance3D
var haze: MeshInstance3D
var _star_mat: StandardMaterial3D
var _haze_mat: StandardMaterial3D


## The angle of arm k at radius r (logarithmic spiral). Shared with tools/bake_galaxy.gd so the haze lies on the stars.
static func arm_angle(r: float, k: int) -> float:
	return log(maxf(r, ARM_START) / ARM_START) / PITCH + TAU * k / ARMS


## A point near arm k: (x, z) in galaxy space plus the radius. Shared with the haze bake.
static func arm_point(rng: RandomNumberGenerator, scatter: float) -> Vector3:
	var k := rng.randi_range(0, ARMS - 1)
	# exponential disc: more stars inward, thinning toward the arms' ends
	var r := ARM_START + -3900.0 * log(1.0 - rng.randf() * (1.0 - exp(-(RADIUS - ARM_START) / 3900.0)))
	var a := arm_angle(r, k)
	var p := Vector2(cos(a), sin(a)) * r
	# scatter about the arm, wider further out
	p += Vector2(rng.randfn(0.0, 1.0), rng.randfn(0.0, 1.0)) * (35.0 + r * 0.05) * scatter
	return Vector3(p.x, r, p.y)


func build() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var count := STARS_BULGE + STARS_ARMS + STARS_DISC
	var buf := PackedFloat32Array()
	buf.resize(count * 16) # 12 floats of transform + 4 of colour per star
	var i := 0
	for n in STARS_BULGE:
		# a flattened ball, denser toward the middle
		var r := BULGE * -log(1.0 - rng.randf() * 0.995) * 0.6
		var dir := Vector3(rng.randfn(0, 1), rng.randfn(0, 1) * 0.12, rng.randfn(0, 1)).normalized()
		var c := _warm(rng)
		var b := rng.randf_range(0.15, 0.4)
		_put(buf, i, dir * r, _size(rng) * 0.9, c * b)
		i += 1
	for n in STARS_ARMS:
		var p := arm_point(rng, 1.0)
		var r := p.y
		var h := rng.randfn(0.0, 1.0) * (22.0 + 40.0 * exp(-r / 1500.0))
		# arms are young and blue-white; warmer stars mix in toward the core
		var c := _warm(rng) if rng.randf() < 0.15 + 0.6 * exp(-r / 2800.0) else _young(rng)
		var b := rng.randf_range(0.3, 0.8)
		_put(buf, i, Vector3(p.x, h, p.z), _size(rng), c * b)
		i += 1
	for n in STARS_DISC:
		# a thin field of old stars between the arms
		var r := -4400.0 * log(1.0 - rng.randf() * (1.0 - exp(-RADIUS * 1.1 / 4400.0)))
		var a := rng.randf() * TAU
		var h := rng.randfn(0.0, 1.0) * 30.0
		var c := _warm(rng) if rng.randf() < 0.6 else _young(rng)
		_put(buf, i, Vector3(cos(a) * r, h, sin(a) * r), _size(rng) * 0.8, c * rng.randf_range(0.25, 0.6))
		i += 1

	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true # set before instance_count (GOTCHAS: colour is black otherwise)
	mm.mesh = quad
	mm.instance_count = count
	mm.buffer = buf
	_star_mat = _additive(load(GLOW_PATH))
	_star_mat.vertex_color_use_as_albedo = true
	_star_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_star_mat.billboard_keep_scale = true # each star's size is its instance scale
	stars = MultiMeshInstance3D.new()
	stars.multimesh = mm
	stars.material_override = _star_mat
	stars.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(stars)

	var pm := PlaneMesh.new()
	pm.size = Vector2.ONE * RADIUS * 2.0
	_haze_mat = _additive(load(HAZE_PATH))
	_haze_mat.render_priority = -11 # under the stars
	haze = MeshInstance3D.new()
	haze.mesh = pm
	haze.material_override = _haze_mat
	haze.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(haze)


## bright: 0 is gone, 1 as baked. The haze gets the same.
func set_bright(bright: float) -> void:
	_star_mat.albedo_color = Color(bright, bright, bright)
	_haze_mat.albedo_color = Color(bright, bright, bright)


func _additive(tex: Texture2D) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.albedo_texture = tex
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	m.disable_fog = true
	m.disable_receive_shadows = true
	m.render_priority = -10 # behind every other see-through thing
	return m


## Mostly small stars, a few big bright ones.
func _size(rng: RandomNumberGenerator) -> float:
	return 6.0 + 26.0 * pow(rng.randf(), 6.0)


func _young(rng: RandomNumberGenerator) -> Color:
	var u := rng.randf()
	if u < 0.55:
		return Color(0.62, 0.76, 1.0) # blue-white
	if u < 0.85:
		return Color(0.92, 0.94, 1.0) # white
	return Color(1.0, 0.92, 0.7) # yellow


func _warm(rng: RandomNumberGenerator) -> Color:
	var u := rng.randf()
	if u < 0.35:
		return Color(1.0, 0.93, 0.75) # yellow-white
	if u < 0.65:
		return Color(1.0, 0.8, 0.5) # yellow
	if u < 0.88:
		return Color(1.0, 0.6, 0.35) # orange
	return Color(1.0, 0.42, 0.32) # red


func _put(buf: PackedFloat32Array, i: int, p: Vector3, s: float, c: Color) -> void:
	var o := i * 16
	buf[o] = s
	buf[o + 1] = 0.0
	buf[o + 2] = 0.0
	buf[o + 3] = p.x
	buf[o + 4] = 0.0
	buf[o + 5] = s
	buf[o + 6] = 0.0
	buf[o + 7] = clampf(p.y, -HALF, HALF)
	buf[o + 8] = 0.0
	buf[o + 9] = 0.0
	buf[o + 10] = s
	buf[o + 11] = p.z
	buf[o + 12] = c.r
	buf[o + 13] = c.g
	buf[o + 14] = c.b
	buf[o + 15] = 1.0
