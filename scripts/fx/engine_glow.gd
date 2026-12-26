class_name EngineGlow
extends Node3D
## A ship's engine glow, built from its data row (Data.HULLS[h]["engine"], Data.PIRATE_ENGINE; see
## Data.engine_for). Sits under the ship's model so it banks with it. power: 0 idle, 1 full throttle, more while
## the fold drive runs (the plume stretches out). Styles:
##   jet    tight long plume with a white core (a nozzle per entry)
##   flare  wide short fan that flickers
##   pulse  plume of bright knots that throbs (each nozzle a little out of step with the next)
##   ring   a glowing ring facing back, with a soft plume through it
## Row keys: style, col (glow colour), core (the hot middle), nozzles (model-space places, metres, nose -Z),
## size (nozzle radius, m), len (plume length at full throttle, m), and for ring: ring (radius, m).

var power := 0.0
var _style := "jet"
var _len := 3.0
var _size := 0.4
var _col := Color.WHITE
var _parts: Array = [] # [halo, core, plume, plume_core, ring] per nozzle
var _t := 0.0
var _ring_r := 0.0


func setup(e: Dictionary) -> void:
	for c in get_children():
		c.queue_free()
	_parts.clear()
	if e.is_empty():
		return
	_style = String(e.get("style", "jet"))
	_len = float(e.get("len", 3.0))
	_size = float(e.get("size", 0.4))
	_col = e.get("col", Color(1, 0.6, 0.3))
	var core: Color = e.get("core", _col.lerp(Color.WHITE, 0.7))
	var tex := "jet"
	match _style:
		"flare":
			tex = "flare"
		"pulse":
			tex = "pulse"
	var i := 0
	for p: Vector3 in e.get("nozzles", []):
		var n := Node3D.new()
		n.position = p
		add_child(n)
		var halo := Fx.sprite("glow", _col * 1.6, _size * 5.0)
		n.add_child(halo)
		var hot := Fx.sprite("glow", core * 2.0, _size * 2.2)
		n.add_child(hot)
		var plume := Fx.plume(tex, _col * 1.4, _size * 2.4, _len)
		n.add_child(plume)
		var plume_core := Fx.plume(tex, core * 1.5, _size * 1.0, _len * 0.6)
		n.add_child(plume_core)
		var ring: MeshInstance3D = null
		if _style == "ring":
			_ring_r = float(e.get("ring", _size * 3.0))
			ring = MeshInstance3D.new()
			ring.mesh = Fx.card_mesh()
			ring.material_override = Fx.card_mat("ring", _col * 1.8)
			ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			ring.scale = Vector3.ONE * _ring_r * 2.0 / 0.66 # the ring texture's bright line sits at 0.66 of its half-width
			n.add_child(ring)
			(halo.material_override as StandardMaterial3D).albedo_color = _col * 0.7
			# a soft wash of exhaust the width of the ring, and hot points round it (the ring's nozzles)
			(plume.material_override as StandardMaterial3D).albedo_color = _col * 0.45
			(plume_core.material_override as StandardMaterial3D).albedo_color = _col * 0.3
			for k in 12:
				var a := TAU * k / 12.0
				var dot := Fx.sprite("glow", core * 1.6, _size * 2.0)
				dot.position = Vector3(cos(a), sin(a), 0.05) * _ring_r
				n.add_child(dot)
		_parts.append([halo, hot, plume, plume_core, ring, i * 1.7])
		i += 1
	_apply()


func _process(delta: float) -> void:
	_t += delta
	if is_visible_in_tree(): # (ships waiting in the lanes' pool keep theirs)
		_apply()


func _apply() -> void:
	var p := maxf(power, 0.0)
	var on := minf(p, 1.0)
	var over := clampf(p - 1.0, 0.0, 6.0) # beyond full throttle (the fold drive): a long stretched plume
	var flick := 1.0
	for part in _parts:
		var halo: MeshInstance3D = part[0]
		var hot: MeshInstance3D = part[1]
		var plume: MeshInstance3D = part[2]
		var plume_core: MeshInstance3D = part[3]
		var ring: MeshInstance3D = part[4]
		var ph: float = part[5]
		match _style:
			"flare":
				flick = 0.85 + 0.15 * sin(_t * 31.0 + ph) * sin(_t * 17.0 + ph * 2.0)
			"pulse":
				flick = 0.7 + 0.3 * sin(_t * 9.0 + ph)
			"ring":
				flick = 0.9 + 0.1 * sin(_t * 4.0 + ph)
			_:
				flick = 0.95 + 0.05 * sin(_t * 23.0 + ph)
		var k := (0.35 + 0.65 * on) * flick
		var w := _size * (0.6 + 0.5 * on + 0.25 * over)
		var len := _len * (0.15 + 0.85 * on + 0.3 * over) * flick
		var wide := 2.4 if _style != "flare" else 3.4
		var cw := w
		if ring != null:
			wide = _ring_r * 1.7 / _size
			cw = _ring_r * 0.9
		plume.scale = Vector3(w * wide, w * wide, maxf(len, 0.01))
		plume_core.scale = Vector3(cw, cw, maxf(len * 0.6, 0.01))
		plume.visible = len > 0.05
		plume_core.visible = plume.visible
		if ring != null:
			halo.scale = Vector3.ONE * ring.scale.x * 0.45 * (0.6 + 0.4 * k)
			(ring.material_override as StandardMaterial3D).albedo_color = _col * (0.6 + 0.8 * k)
		else:
			halo.scale = Vector3.ONE * _size * (3.0 + 3.0 * on + 1.5 * over) * flick
		hot.scale = Vector3.ONE * _size * (1.4 + 1.2 * on) * flick
