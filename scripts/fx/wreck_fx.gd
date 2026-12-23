class_name WreckFx
extends Node3D
## The look of a derelict (scripts/derelicts.gd), hung on its root (which drifts; its pivot lists and tumbles).
##   - Smoke: billowing puffs from two or three breaks on the hull, lit warm by the fire at the break and cooling to a
##     grey-blue rim as they drift off and spread, a trail two to three hull lengths long. Light, not dark: dark smoke
##     does not show on black space. One MultiMesh, drawn by the galaxy's own billboard program (wake.gdshader mode
##     0, as the destinations' nebula puffs are), colour per instance: one draw, no new program.
##   - Fire: a flickering glow at each break. Sparks: white-orange showers every second or two thrown well clear and
##     falling off in arcs, lighting the hull (a flicker by the break); a second MultiMesh with the glow texture.
##     Now and then a crackling arc between torn plates (Fx plume, the streak texture), a small flash inside.
##   - The hull: glowing torn edges (embers pulsing on the hull), a few windows flickering, cables and plates adrift.
##   - Far off: a thin smudge of smoke (a few big faint puffs, kept a few pixels across) with blinks of orange.
##   - A trap's (`trap`) burns as well at first glance, and the same from afar; only a closer look betrays it: one
##     column of smoke puffing in an exact beat (TRAP_PUFF), all puffs alike; spark showers exactly every TRAP_SPARKS;
##     no embers, windows, arcs, flashes or debris: the hull whole and clean under it. A real wreck never does that.
## Everything near is worked out only while `near` (Derelicts: within FX_NEAR); far off only the smudge.
## Numbers Claude's picks.

signal spark(at: Vector3)
signal flash(at: Vector3)

const SMOKE_MAX := 300
const TRAP_PUFF := 0.3 # a trap's one column puffs exactly this often (s); its sparks every TRAP_SPARKS
const TRAP_SPARKS := 1.5
const SPARK_MAX := 140
const SMOKE_COL := Color(1.0, 0.62, 0.3) # by the fire
const SMOKE_MID := Color(0.62, 0.55, 0.5) # lit grey-brown
const SMOKE_RIM := Color(0.36, 0.42, 0.55) # cool at the rim

var pivot: Node3D
var trap := false
var size := 46.0
var r: RandomNumberGenerator
var breaks: Array = [] # pivot-local points on the hull
var outs: Array = [] # pivot-local outward directions there
var trail := Vector3.ZERO # smoke drifts this way (root space)
var fall := Vector3.ZERO # sparks fall this way (arcs)
var _smoke: MultiMesh
var _sparks: MultiMesh
var _sp: Array = [] # smoke: {p, v, t, life, s0, s1, a}
var _sk: Array = [] # sparks: {p, v, t, life}
var _emit: Array = [] # per break: seconds to the next puff
var _fires: Array = [] # a glow at each break
var _embers: Array = [] # {mi, ph, w, s}
var _windows: Array = [] # {mi, t, on}
var _shower_t := 1.0
var _arc_t := 4.0
var _flash_t := 6.0
var _flick: MeshInstance3D
var _flick_k := 0.0
var _smudge: Array = [] # far: {mi, off, s}
var _blink: MeshInstance3D
var _t := 0.0


## Set up on a wreck whose model sits under pivot, its bounding box `box` (model space) scaled by k.
func setup(pv: Node3D, box: AABB, k: float, is_trap: bool, rng: RandomNumberGenerator, drift: Vector3) -> void:
	pivot = pv
	trap = is_trap
	r = rng
	size = maxf(maxf(box.size.x, box.size.y), box.size.z) * k
	var half := box.size * 0.5 * k
	var n := 1 if trap else r.randi_range(2, 3)
	for j in n:
		var d := Vector3(r.randf_range(-1, 1), r.randf_range(-0.6, 1.0), r.randf_range(-1, 1)).normalized()
		if j == 0:
			d.y = absf(d.y) + 0.3 # (one always on the upper side, seen from the chase camera)
		d = d.normalized()
		breaks.append(Vector3(d.x * half.x, d.y * half.y, d.z * half.z) * 0.92)
		outs.append(d)
		_emit.append(r.randf() * 0.3)
	trail = (-drift.normalized() if drift.length() > 0.01 else Vector3.RIGHT)
	trail = (trail + Vector3(r.randf_range(-0.3, 0.3), 0.25, r.randf_range(-0.3, 0.3))).normalized()
	fall = Vector3(r.randf_range(-0.5, 0.5), -1.0, r.randf_range(-0.5, 0.5)).normalized() * 9.0
	_smoke = _multi(SMOKE_MAX, "neb_puff", -9)
	_sparks = _multi(SPARK_MAX, "glow", -8)
	for j in breaks.size():
		var f := Fx.sprite("glow", Color(1.0, 0.5, 0.2) * 1.1, size * 0.2)
		pivot.add_child(f)
		f.position = breaks[j]
		_fires.append(f)
	_flick = Fx.sprite("glow", Color(1.0, 0.7, 0.4), size * 0.5)
	_flick.visible = false
	pivot.add_child(_flick)
	_flick.position = breaks[0]
	if not trap:
		# torn edges glowing round each break, and a few more on the hull
		for j in r.randi_range(9, 13):
			var b: Vector3 = breaks[j % breaks.size()]
			var at := b + Vector3(r.randf_range(-1, 1), r.randf_range(-1, 1), r.randf_range(-1, 1)) * size * 0.07
			if j >= 7:
				var d := Vector3(r.randf_range(-1, 1), r.randf_range(-1, 1), r.randf_range(-1, 1)).normalized()
				at = Vector3(d.x * half.x, d.y * half.y, d.z * half.z) * 0.85
			var s := size * r.randf_range(0.03, 0.06)
			var mi := Fx.sprite("glow", Color(1.0, 0.4, 0.12), s)
			pivot.add_child(mi)
			mi.position = at
			_embers.append({"mi": mi, "ph": r.randf() * TAU, "w": r.randf_range(1.5, 4.0), "s": s})
		# a few windows still lit, flickering
		for j in r.randi_range(3, 5):
			var d := Vector3(r.randf_range(-1, 1), r.randf_range(-0.3, 0.6), r.randf_range(-1, 1)).normalized()
			var mi := Fx.sprite("glow", Color(0.75, 0.9, 1.0), size * 0.025)
			pivot.add_child(mi)
			mi.position = Vector3(d.x * half.x, d.y * half.y, d.z * half.z) * 0.95
			_windows.append({"mi": mi, "t": r.randf_range(0.1, 2.0), "on": r.randf() < 0.6})
	# far off: a smudge of smoke and a blink
	for j in 3:
		var mi := Fx.sprite("neb_puff", SMOKE_MID * 0.55, 1.0)
		mi.visible = false
		add_child(mi)
		_smudge.append({"mi": mi, "off": trail * (j * 0.7 + 0.3), "s": 1.0 + j * 0.45})
	_blink = Fx.sprite("glow", Color(1.0, 0.55, 0.2), 1.0)
	_blink.visible = false
	add_child(_blink)


func _multi(n: int, tex: String, prio: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true # (before instance_count)
	mm.mesh = Fx.quad()
	mm.instance_count = n
	mm.visible_instance_count = 0
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/fx/wake.gdshader") # (the galaxy's billboard program: no new one)
	m.set_shader_parameter("tex", Fx.tex(tex))
	m.set_shader_parameter("top_y", 100000.0) # (all below its "top": never faded near the camera)
	m.set_shader_parameter("trail_count", 0)
	m.render_priority = prio
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = m
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.extra_cull_margin = 400.0
	add_child(mmi)
	return mm


## Each frame: mk the wreck's drawn size (FarSize), near whether the close effects run, d the ship's distance,
## cam the play camera's place.
func step(delta: float, mk: float, near: bool, d: float, cam: Vector3) -> void:
	_t += delta
	if near:
		_emit_smoke(delta, mk)
		_emit_sparks(delta, mk)
		_hull(delta)
	_step_smoke(delta, mk)
	_step_sparks(delta)
	_far(d, cam)


func _break_at(j: int) -> Vector3:
	return pivot.transform * (breaks[j] as Vector3)


func _out_at(j: int) -> Vector3:
	return (pivot.transform.basis * (outs[j] as Vector3)).normalized()


func _emit_smoke(delta: float, mk: float) -> void:
	for j in breaks.size():
		_emit[j] = float(_emit[j]) - delta
		if float(_emit[j]) > 0.0 or _sp.size() >= SMOKE_MAX:
			continue
		_emit[j] = float(_emit[j]) + TRAP_PUFF if trap else r.randf_range(0.06, 0.16) * (1.0 + j * 0.5)
		var out := _out_at(j)
		var spd := 11.0 if trap else r.randf_range(9.0, 14.0)
		var v := (out * 0.9 + trail * 1.2).normalized() * spd \
			+ Vector3(r.randf_range(-1, 1), r.randf_range(-1, 1), r.randf_range(-1, 1)) * (0.15 if trap else 3.0)
		var s0 := size * (0.1 if trap else r.randf_range(0.08, 0.13))
		_sp.append({"p": _break_at(j) + out * size * 0.02, "v": v * mk, "t": 0.0,
			"life": 11.0 if trap else r.randf_range(12.0, 16.0), "s0": s0 * mk,
			"s1": (size * 0.75 if trap else size * r.randf_range(0.7, 1.1)) * mk,
			"a": 0.7 if trap else r.randf_range(0.6, 0.8), "rot": r.randf_range(-0.3, 0.3)})


func _step_smoke(delta: float, mk: float) -> void:
	var i := 0
	for j in range(_sp.size() - 1, -1, -1):
		var p: Dictionary = _sp[j]
		p.t = float(p.t) + delta
		var k := float(p.t) / float(p.life)
		if k >= 1.0:
			_sp.remove_at(j)
			continue
		p.p = (p.p as Vector3) + (p.v as Vector3) * delta
		p.v = (p.v as Vector3) * (1.0 - 0.08 * delta)
		var s := lerpf(float(p.s0), float(p.s1), 1.0 - pow(1.0 - k, 2.2))
		_smoke.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * s), p.p))
		# warm by the fire, lit grey-brown, cool at the rim as it thins
		var c := SMOKE_COL.lerp(SMOKE_MID, smoothstep(0.0, 0.18, k)).lerp(SMOKE_RIM, smoothstep(0.35, 1.0, k))
		var a := float(p.a) * smoothstep(0.0, 0.06, k) * pow(1.0 - k, 1.6)
		_smoke.set_instance_color(i, c * a)
		i += 1
	_smoke.visible_instance_count = i


func _emit_sparks(delta: float, mk: float) -> void:
	_shower_t -= delta
	if _shower_t <= 0.0:
		_shower_t += TRAP_SPARKS if trap else r.randf_range(0.7, 1.9) - _shower_t # (a trap's: an exact beat)
		var j := r.randi() % breaks.size()
		var at := _break_at(j)
		var out := _out_at(j)
		var n := 16 if trap else r.randi_range(14, 24)
		for q in n:
			if _sk.size() >= SPARK_MAX:
				break
			var dir := (out + Vector3(r.randf_range(-1, 1), r.randf_range(-1, 1), r.randf_range(-1, 1)) * 0.7).normalized()
			_sk.append({"p": at, "v": dir * r.randf_range(14.0, 32.0) * mk,
				"t": 0.0, "life": r.randf_range(0.7, 1.5)})
		_flick.position = breaks[j]
		_flick_k = 1.0
		spark.emit(global_transform * at)
	if trap:
		return
	_arc_t -= delta
	if _arc_t <= 0.0:
		_arc_t = r.randf_range(3.5, 8.0)
		_arc(mk)
	_flash_t -= delta
	if _flash_t <= 0.0:
		_flash_t = r.randf_range(5.0, 12.0)
		var at := global_transform * (_break_at(0) * 0.4)
		Fx.burst(get_parent().get_parent(), at, "flash", Color(1.0, 0.55, 0.25) * 1.4, size * 0.35 * mk, 0.35, 0.3, 1.0)
		Fx.burst(get_parent().get_parent(), at, "glow", Color(1.0, 0.5, 0.2) * 0.9, size * 0.6 * mk, 0.5, 0.5, 1.2)
		flash.emit(at)


## A crackling arc between two torn places near a break: a few jagged streaks for a blink.
func _arc(mk: float) -> void:
	var j := r.randi() % breaks.size()
	var a := _break_at(j)
	var b := a + Vector3(r.randf_range(-1, 1), r.randf_range(-0.5, 0.5), r.randf_range(-1, 1)).normalized() * size * 0.16 * mk
	var pts: Array = [a]
	for q in 3:
		var m := a.lerp(b, (q + 1) / 4.0) + Vector3(r.randf_range(-1, 1), r.randf_range(-1, 1), r.randf_range(-1, 1)) * size * 0.025 * mk
		pts.append(m)
	pts.append(b)
	for q in pts.size() - 1:
		var p0: Vector3 = pts[q]
		var p1: Vector3 = pts[q + 1]
		var seg := Fx.plume("streak", Color(0.7, 0.85, 1.0) * 2.2, 0.6 * mk, maxf(p0.distance_to(p1), 0.1))
		add_child(seg)
		seg.position = p0
		if absf((p1 - p0).normalized().dot(Vector3.UP)) < 0.99:
			seg.look_at(global_transform * p1, Vector3.UP)
			seg.rotate_object_local(Vector3.UP, PI) # (the plume runs along +Z)
		var m := seg.material_override as StandardMaterial3D
		var tw := seg.create_tween()
		tw.tween_property(m, "albedo_color", Color(0, 0, 0), 0.22).set_delay(0.05)
		tw.tween_callback(seg.queue_free)
	Fx.burst(get_parent().get_parent(), global_transform * b, "flash", Color(0.7, 0.85, 1.0) * 1.6, size * 0.08 * mk, 0.15, 0.4, 1.0)


func _step_sparks(delta: float) -> void:
	var i := 0
	for j in range(_sk.size() - 1, -1, -1):
		var p: Dictionary = _sk[j]
		p.t = float(p.t) + delta
		var k := float(p.t) / float(p.life)
		if k >= 1.0:
			_sk.remove_at(j)
			continue
		p.v = (p.v as Vector3) + fall * delta
		p.p = (p.p as Vector3) + (p.v as Vector3) * delta
		var c := Color(1.0, 0.95, 0.8).lerp(Color(1.0, 0.5, 0.15), smoothstep(0.1, 0.6, k)).lerp(Color(0.6, 0.1, 0.02), smoothstep(0.6, 1.0, k))
		_sparks.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * size * 0.03 * (1.0 - 0.5 * k)), p.p))
		_sparks.set_instance_color(i, c * 2.2 * (1.0 - k * k))
		i += 1
	_sparks.visible_instance_count = i
	_flick_k = maxf(0.0, _flick_k - delta * 5.0)
	_flick.visible = _flick_k > 0.02
	if _flick.visible:
		(_flick.material_override as StandardMaterial3D).albedo_color = Color(1.0, 0.65, 0.35) * 1.3 * _flick_k * r.randf_range(0.6, 1.0)


func _hull(delta: float) -> void:
	for f: MeshInstance3D in _fires:
		var fk := 0.75 + 0.25 * sin(_t * 13.0 + f.position.x) * sin(_t * 7.3)
		(f.material_override as StandardMaterial3D).albedo_color = Color(1.0, 0.5, 0.2) * 1.2 * fk
	for e in _embers:
		var mi: MeshInstance3D = e.mi
		var k := 0.55 + 0.45 * sin(_t * float(e.w) + float(e.ph))
		(mi.material_override as StandardMaterial3D).albedo_color = Color(1.0, 0.38, 0.1) * (0.6 + 0.9 * k)
	for w in _windows:
		w.t = float(w.t) - delta
		if float(w.t) <= 0.0:
			w.on = not bool(w.on)
			w.t = r.randf_range(0.04, 0.25) if r.randf() < 0.6 else r.randf_range(0.6, 2.5)
		(w.mi as MeshInstance3D).visible = bool(w.on)


## Far off: a thin smudge kept a few pixels across, with blinks of orange (a real one) or a dim steady dot (a trap).
func _far(d: float, cam: Vector3) -> void:
	var lk := FarSize.light_k(d)
	var show := lk > 0.0 and d > FarSize.NEAR
	var px := global_position.distance_to(cam) * FarSize.PX
	for s in _smudge:
		var mi: MeshInstance3D = s.mi
		mi.visible = show
		if show:
			mi.position = (s.off as Vector3) * px * 5.0
			mi.scale = Vector3.ONE * px * 7.0 * float(s.s) * lk
	_blink.visible = show
	if show:
		var b := 0.5
		if fmod(_t * 0.9 + float(get_instance_id() % 7), 2.3) < 0.18: # (a trap blinks as a real one does: only near does it show)
			b = 2.2
		(_blink.material_override as StandardMaterial3D).albedo_color = Color(1.0, 0.55, 0.2) * b * lk
		_blink.scale = Vector3.ONE * px * 1.6
