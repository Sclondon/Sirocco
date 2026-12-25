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
## A shield badge sits on the tube's left end cap (the user, 2026-12-24: "doesn't really read as a shield gauge"): a dark
## glass disc in a bronze ring with the ship viewer's shield symbol (Icon "hull"), lit in the band's blue by the level,
## red-orange when low, flashing on a hit, dark when empty. On the cap, not the top middle: there it hid a low
## shield's last patch, which grows from the middle.

const SHADER := preload("res://shaders/shield_band.gdshader")
const NOISE := preload("res://assets/models/goods/marble_noise.png")
const LOW := 0.25

var mat: ShaderMaterial
var _badge: _Badge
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
	_badge = _Badge.new()
	add_child(_badge)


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
	# the badge on the left end cap, a little wider than the tube
	var cap := e0 if e0.x < e1.x else e1
	var thick := (m.basis_xform(Vector2(cos(mid), sin(mid)) * half * 2.0)).length()
	var bd := maxf(thick * 1.75, 26.0)
	_badge.size = Vector2(bd, bd)
	_badge.position = cap - position - _badge.size * 0.5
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
		_rising = 1.0 if (want > _last_want + 0.00001 and _last_want >= 0.0) else maxf(0.0, _rising - delta * 2.5)
		_level = move_toward(_level, want, delta * (0.5 + 2.0 * absf(want - _level)))
		if _level >= 0.999 and _was < 0.999:
			_full = 1.0
	_was = _level
	_last_want = want
	_ghost = move_toward(_ghost, _level, delta * 0.6)
	_hit = maxf(0.0, _hit - delta * 4.0)
	_burst = maxf(0.0, _burst - delta * 1.8)
	_full = maxf(0.0, _full - delta * 1.5)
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
	# low: solid red-orange, beating 1.75 times a second (bright to brighter), the band and the badge together
	var beat := 0.5 + 0.5 * sin(t * TAU * 1.75)
	mat.set_shader_parameter(&"low", 1.0 if low > 0.0 else 0.0)
	mat.set_shader_parameter(&"beat", beat)
	_badge.beat = beat
	mat.set_shader_parameter(&"dead", 1.0 if _level <= 0.001 else 0.0)
	_badge.lit = _level
	_badge.low = low
	_badge.hit = maxf(_hit, _burst)
	_badge.queue_redraw()


## The shield badge: bronze ring, dark glass, the shield symbol lit by the level.
class _Badge extends Control:
	var lit := 1.0
	var low := 0.0
	var beat := 0.0
	var hit := 0.0
	const BLUE := Color(0.55, 0.78, 1.0)
	const WARN := Color(1.0, 0.36, 0.08)
	const HOT_HI := Color(1.0, 0.8, 0.45)
	const BRONZE := Color(0.62, 0.45, 0.24)
	const BRONZE_HI := Color(0.93, 0.76, 0.48)

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var r := size.x * 0.5
		var c := size * 0.5
		draw_circle(c, r, BRONZE.darkened(0.35))
		draw_arc(c, r - 1.0, PI * 1.05, PI * 1.75, 16, BRONZE_HI, maxf(1.0, r * 0.12), true)
		draw_circle(c, r * 0.8, Color(0.02, 0.035, 0.06))
		var col := BLUE.lerp(WARN, 1.0 if low > 0.0 else 0.0)
		var k := 0.18 + 0.82 * clampf(lit * 1.6, 0.0, 1.0) if lit > 0.001 else 0.12
		if low > 0.0: # (lit hot, beating with the band: bright to brighter)
			k = 1.0
			col = WARN.lerp(HOT_HI, 0.25 + 0.5 * beat)
		col = Color(col.r * k, col.g * k, col.b * k).lerp(Color.WHITE, hit * 0.7)
		draw_circle(c, r * 0.72, Color(col, 0.12 if low <= 0.0 else 0.4 + 0.25 * beat)) # (a glow in the glass)
		# the ship viewer's shield (Icon "hull"), drawn here at the badge's size
		var sz := r * 1.15
		var o := c - Vector2(sz, sz) * 0.5
		var pts := PackedVector2Array()
		for q in [[0.5, 0.08], [0.86, 0.22], [0.8, 0.6], [0.5, 0.92], [0.2, 0.6], [0.14, 0.22]]:
			pts.append(o + Vector2(q[0], q[1]) * sz)
		draw_colored_polygon(pts, col)
		var inner := PackedVector2Array()
		for q in [[0.5, 0.2], [0.74, 0.3], [0.7, 0.56], [0.5, 0.78]]:
			inner.append(o + Vector2(q[0], q[1]) * sz)
		draw_colored_polygon(inner, Color(0.02, 0.035, 0.06).lerp(col, 0.45))
