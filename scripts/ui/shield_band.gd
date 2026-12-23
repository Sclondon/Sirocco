class_name ShieldBand
extends Control
## The shield gauge (the user, 2026-12-23: "have the shield gauge wrap above the radar screen", "The shield gauge design
## needs some juicing up"): a curved glass tube over the radar, concentric with its glass, between the desk's two bronze
## caps (the model's "Band": markers BandC, BandX, BandY, BandEnd0, BandEnd1). Drawn in 2D over the desk by one quad
## with shaders/shield_band.gdshader, so the desk never redraws for it.
## The energy grows from the top's middle out toward both caps: full reaches both, half the upper half, low a short
## bright patch at the top. Claude's pick: the gauge's most seen place (its top) always holds what is left, so low is
## never hidden at the caps, and it keeps the band symmetric.
## It reacts: a hit flashes and ripples from the front edges, the level drops with a pale ghost of what was lost; under
## LOW it stutters and turns red-orange; broken, a burst, then dark glass with a dying flicker and red at the caps;
## refilling, a pulse runs out along it; full, one bright ring, then calm.

const SHADER := preload("res://shaders/shield_band.gdshader")
const NOISE := preload("res://assets/models/goods/marble_noise.png")
const LOW := 0.25

var mat: ShaderMaterial
var _level := 1.0
var _ghost := 1.0
var _hit := 0.0
var _burst := 0.0
var _full := 0.0
var _was := 1.0
var _rising := 0.0
var _last_want := -1.0
## Tools: show this share instead of the run's shield (-1: the run's).
var force := -1.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	mat = ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter(&"noise", NOISE)
	material = mat


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color.WHITE)


## Each frame from Console: the band's frame as drawn (canvas units: the glass's middle, one unit along its x and y),
## its two ends, its radius and half width (glass units), and the shield's share 0..1.
func step(delta: float, c: Vector2, ux: Vector2, uy: Vector2, e0: Vector2, e1: Vector2, r: float, half: float,
		want: float) -> void:
	var m := Transform2D(ux - c, uy - c, c) # glass units -> canvas
	var inv := m.affine_inverse()
	var l0 := inv * e0
	var l1 := inv * e1
	var a0 := atan2(l0.y, l0.x)
	var a1 := atan2(l1.y, l1.x)
	var mid := atan2(sin(a0) + sin(a1), cos(a0) + cos(a1))
	var span := absf(wrapf(a0 - mid, -PI, PI))
	var box := Rect2(m * (Vector2(cos(mid), sin(mid)) * r), Vector2.ZERO)
	for i in 25:
		var a := mid - span * 1.08 + span * 2.16 * i / 24.0
		for rr: float in [r - half * 1.3, r + half * 1.3]:
			box = box.expand(m * (Vector2(cos(a), sin(a)) * rr))
	box = box.grow(2.0)
	position = box.position
	size = box.size
	# the level and its events
	if force >= 0.0:
		want = force
	if want < _level - 0.01:
		_hit = 1.0
		_ghost = maxf(_ghost, _level)
		_level = want
		if want <= 0.001 and _was > 0.001:
			_burst = 1.0
	else:
		_rising = 1.0 if (want > _last_want + 0.00001 and _last_want >= 0.0) else maxf(0.0, _rising - delta * 1.5)
		_level = move_toward(_level, want, delta * (0.5 + 2.0 * absf(want - _level)))
		if _level >= 0.999 and _was < 0.999:
			_full = 1.0
	_was = _level
	_last_want = want
	_ghost = move_toward(_ghost, _level, delta * 0.35)
	_hit = maxf(0.0, _hit - delta * 2.2)
	_burst = maxf(0.0, _burst - delta * 1.1)
	_full = maxf(0.0, _full - delta * 0.85)
	var t := Time.get_ticks_msec() * 0.001
	var low := 0.0
	if _level > 0.001 and _level < LOW:
		low = 0.55 + 0.45 * (1.0 - _level / LOW)
	# this quad's pixels (from its corner) -> glass units, for the shader
	var to_local := inv * Transform2D(0.0, position)
	mat.set_shader_parameter(&"to_glass_x", Vector3(to_local.x.x, to_local.y.x, to_local.origin.x))
	mat.set_shader_parameter(&"to_glass_y", Vector3(to_local.x.y, to_local.y.y, to_local.origin.y))
	mat.set_shader_parameter(&"quad", size)
	mat.set_shader_parameter(&"mid", mid)
	mat.set_shader_parameter(&"span", span)
	mat.set_shader_parameter(&"radius", r)
	mat.set_shader_parameter(&"half_w", half)
	mat.set_shader_parameter(&"level", _level)
	mat.set_shader_parameter(&"ghost", _ghost)
	mat.set_shader_parameter(&"hit", _hit)
	mat.set_shader_parameter(&"burst", _burst)
	mat.set_shader_parameter(&"full_k", _full)
	mat.set_shader_parameter(&"rising", _rising)
	mat.set_shader_parameter(&"low", low * (0.8 + 0.2 * sin(t * 9.0)))
	mat.set_shader_parameter(&"dead", 1.0 if _level <= 0.001 else 0.0)
