class_name StationDock
extends Node
## Docking at a wheel station (the user, 2026-12-23: "When you dock on a station why does it send you to a planet",
## "The stations are their own shop, but max of 3"). Before, a station's dock opened its capital's market and put
## the ship by the planet. Now:
##   - In: the ship slows, comes round to the station's docking head (the lit end of its spindle, on the wheel's
##     axis), lines up on the axis and slides in, shrinking a little (`DOCK_TIME`, about a landing's length; a tap
##     skips it). Never the planet's drop.
##   - Docked: the camera hangs just outside the wheel, face on, below its middle, so the near arc of the ring
##     crosses the top of the screen close and huge, slowly turning in the holder's colours, where a planet hangs
##     over the trade screen (PortView's flipped view); the station's planet small beyond it when there is one (the
##     camera is put on the side away from it).
##   - Out: the slide played backwards, then ordinary flight along the axis, away from the head.
## Hooks (agreed with a785, owner of the landing and PortView): Main.dock_near calls `begin`, Main.undock calls
## `leave`; PortView stands aside while `active()`. Runs after Main (process_priority) and writes the ship's place,
## heading and drawn size and the camera only. Port and cards are afd3's (stations as ports).
## Look and numbers Claude's.

const DOCK_TIME := 2.2 # s, in or out
const EASE_VIEW := 1.4 # s, from the slide's end to the docked view
const LINE := 3.2 # the line-up point, this many rims out along the axis from the head
const SHRINK := 0.55 # the ship's drawn size at the bay, a share of its size in flight
const VIEW_BELOW := 1.25 # the docked view's centre, this many rims below the wheel's middle
const VIEW_WIDE := 0.6 # the screen's half width shows this many rims at that centre

enum { NONE, IN, DOCKED, OUT }

var main: Main
var phase := NONE
var o: Dictionary = {}
var port := -1
var _t := 0.0
var _p0 := Vector3.ZERO # where the slide-in started (the ship's place)
var _h0 := 0.0 # and its heading
var _view_t := 0.0
var _from: Transform3D
var _last: Transform3D


func _init() -> void:
	process_priority = 999 # (after Main's _process: the ship's place and size, then the camera)


## True while this node owns the ship and the camera (PortView stands aside).
func active() -> bool:
	return phase != NONE


## Docked at a station now (Main.undock asks).
func docked() -> bool:
	return phase == DOCKED


## Start docking at outpost entry `station` (Lanes.outposts), opening port `p` at the end.
func begin(station: Dictionary, p: int) -> void:
	o = station
	port = p
	phase = IN
	_t = 0.0
	_p0 = main.ship.position
	_h0 = main.ship.heading
	main.ship.speed = 0.0
	if main.hud != null and main.hud.markers != null:
		main.hud.markers.visible = false


## Station port p's entry in Lanes.outposts ({} if none): the one afd3's Lanes marks with "port", else the
## station nearest Data's place for it.
static func outpost_for(m: Main, p: int) -> Dictionary:
	if m == null or m.lanes == null:
		return {}
	var best: Dictionary = {}
	var bd := INF
	var at: Vector3 = Data.station(p)["pos"]
	for e: Dictionary in m.lanes.outposts:
		if not e.has("wheel"):
			continue
		if int(e.get("port", -1)) == p:
			return e
		var d := (e["pos"] as Vector3).distance_to(at)
		if d < bd:
			bd = d
			best = e
	return best if bd < 50.0 else {}


## Undock: the slide out, then flight.
func leave() -> void:
	if phase != DOCKED:
		return
	phase = OUT
	_t = 0.0
	_haze_off()
	main.ship.visible = true
	_p0 = _line_up()
	_h0 = _heading_out()


## A tap skips the slide either way.
func skip() -> void:
	if phase == IN or phase == OUT:
		_t = DOCK_TIME


## The docking head (the spindle's lit end) in the world, and the axis out of it.
func head() -> Vector3:
	var w: StationWheel = o.get("wheel")
	if w != null and is_instance_valid(w):
		var h := w.get_node_or_null("Body/Still/Head") as Node3D
		if h != null:
			return h.global_position
	return o["pos"]


func axis_out() -> Vector3:
	var w: StationWheel = o.get("wheel")
	var a := Vector3.FORWARD
	if w != null and is_instance_valid(w):
		a = w.global_basis.z.normalized()
	var off := head() - (o["pos"] as Vector3)
	if off.dot(a) < 0.0:
		a = -a
	a.y = 0.0
	return a.normalized() if a.length() > 0.01 else Vector3.FORWARD


func _rim() -> float:
	return maxf(float(o.get("rim", 15.0)), 1.0)


func _line_up() -> Vector3:
	var p := head() + axis_out() * _rim() * LINE
	p.y = 0.0
	return p


func _heading_out() -> float:
	var a := axis_out()
	return atan2(-a.x, -a.z)


func _process(delta: float) -> void:
	if main == null or phase == NONE or o.is_empty():
		return
	match phase:
		IN:
			_t += delta
			var e := clampf(_t / DOCK_TIME, 0.0, 1.0)
			_place(e)
			if e >= 1.0:
				phase = DOCKED
				_view_t = 0.0
				_from = main.cam.global_transform
				var keep := main.ship.position
				main._dock(port, true)
				main.ship.position = keep # (Main's dock puts a ship by the planet; a station's stays at the bay)
				main.ship.visible = false
				# (this runs after the camera, the port and its desk have had their step: without these the frame it opens in
				# was seen from beside the planet, with the old frame the 3D desk hides)
				main.cam.global_transform = _from
				var hook := main.hud.port.get_node_or_null("DeskHook") as DeskHook if main.hud != null else null
				if hook != null:
					hook._process(0.0)
		DOCKED:
			if main.state != Main.S.PORT: # (left some other way: the end card, a new run)
				phase = NONE
				o = {}
				_haze_off()
				return
			_view_t += delta
			var e := smoothstep(0.0, 1.0, _view_t / EASE_VIEW)
			var want := view(main.cam)
			_last = Transform3D(_from.basis.slerp(want.basis, e).orthonormalized(), _from.origin.lerp(want.origin, e)) if e < 1.0 else want
			main.cam.global_transform = _last
			_haze_step(e)
		OUT:
			_t += delta
			var e := clampf(_t / DOCK_TIME, 0.0, 1.0)
			_place(1.0 - e)
			if e >= 1.0:
				phase = NONE
				main.ship.model.scale = Vector3.ONE * Data.CARRIER_SCALE * main.ship_draw_k
				main.ship.speed = main.ship.top_speed() * 0.5 if main.ship.has_method("top_speed") else 20.0
				if main.hud != null and main.hud.markers != null:
					main.hud.markers.visible = true
				o = {}


## The ship along the slide, e 0 (where it started, or the line-up point going out) .. 1 (in the bay): round to the
## line-up point over the first 55%, eased, nose turning onto the axis, then straight in along it.
func _place(e: float) -> void:
	var s := main.ship
	var a := axis_out()
	var lp := _line_up()
	var hp := head()
	var into := atan2(a.x, a.z) # nose along -axis: facing the head
	var k := 1.0
	if e < 0.55:
		var u := smoothstep(0.0, 1.0, e / 0.55)
		var start := _p0 if phase == IN else lp
		# a gentle curve: the start's way ahead bends onto the axis
		var mid := start.lerp(lp, 0.5) + (start - lp).length() * 0.25 * Vector3(-sin(_h0), 0, -cos(_h0))
		s.position = start.lerp(mid, u).lerp(mid.lerp(lp, u), u)
		# going out the ship has backed out to the line-up point and turns there to face away
		s.heading = lerp_angle(_h0, into, u) if phase == IN else lerp_angle(into + PI, into, u)
	else:
		var u := smoothstep(0.0, 1.0, (e - 0.55) / 0.45)
		s.position = lp.lerp(hp, u)
		s.heading = into
		k = lerpf(1.0, SHRINK, u)
	s.rotation.y = s.heading
	s.speed = 0.0
	s.model.scale = Vector3.ONE * Data.CARRIER_SCALE * main.ship_draw_k * k
	main._follow_cam(0.0, true) # (the chase camera on the ship where it is now: Main placed it before this ran)


## The docked view: face on to the wheel from the side away from its planet, centred VIEW_BELOW rims under the
## middle, so the ring's near (lower) arc crosses the top of the screen. The field of view decides the distance.
func view(cam: Camera3D) -> Transform3D:
	var c: Vector3 = o["pos"]
	var w: StationWheel = o.get("wheel")
	var ax := Vector3.FORWARD
	if w != null and is_instance_valid(w):
		ax = w.global_basis.z.normalized()
	var r := _rim()
	if w != null and is_instance_valid(w):
		r = w.radius() * w.global_basis.get_scale().x
	var pl := _planet()
	if pl >= 0 and (Data.planet_pos(pl) - c).dot(ax) > 0.0:
		ax = -ax # (the camera on the side away from the planet, so it shows beyond the wheel)
	var target := c - Vector3.UP * r * VIEW_BELOW
	var half_h := deg_to_rad(cam.fov) * 0.5
	var vp := cam.get_viewport().get_visible_rect().size
	var half_w := atan(tan(half_h) * vp.x / maxf(vp.y, 1.0)) if cam.keep_aspect == Camera3D.KEEP_HEIGHT else half_h
	var dist := r * VIEW_WIDE / tan(half_w)
	var at := target + ax * dist
	return Transform3D(Basis.looking_at(target - at, Vector3.UP), at)


## The haze over the docked view (the coordinator, 2026-12-23: the wheel's near arc was "busy and as bright as the
## cards"): a dark see-through band in front of the camera behind the cards and the name (HAZE_FROM..HAZE_TO of the
## height, eased in and out at its ends), so they come first and the rim and lit bays above and the planet below
## still show. One quad on the camera, an unshaded alpha StandardMaterial3D (the rings' setup) with a baked gradient.
const HAZE_TOP := Vector2(0.0, 0.09) # transparent at the very top, full by this share down
const HAZE_FOOT := Vector2(0.48, 0.58) # full to here, gone by here (the deal row)
const HAZE_A := 0.62
const HAZE_COL := Color(0.015, 0.02, 0.035)
var _haze: MeshInstance3D


func _haze_step(e: float) -> void:
	var cam := main.cam
	if _haze == null or not is_instance_valid(_haze):
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([HAZE_TOP.x, HAZE_TOP.y, HAZE_FOOT.x, HAZE_FOOT.y])
		g.colors = PackedColorArray([Color(HAZE_COL, 0.0), Color(HAZE_COL, 1.0), Color(HAZE_COL, 1.0), Color(HAZE_COL, 0.0)])
		var gt := GradientTexture2D.new()
		gt.gradient = g
		gt.width = 4
		gt.height = 128
		gt.fill_from = Vector2(0, 0)
		gt.fill_to = Vector2(0, 1)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_texture = gt
		m.no_depth_test = true
		m.render_priority = 10
		_haze = MeshInstance3D.new()
		_haze.mesh = QuadMesh.new()
		_haze.material_override = m
		cam.add_child(_haze)
	var d := 0.5
	var vp := cam.get_viewport().get_visible_rect().size
	var half := tan(deg_to_rad(cam.fov) * 0.5) * d
	var w := half * 2.0 if cam.keep_aspect == Camera3D.KEEP_WIDTH else half * 2.0 * vp.x / maxf(vp.y, 1.0)
	var h := w * vp.y / maxf(vp.x, 1.0)
	(_haze.mesh as QuadMesh).size = Vector2(w, h) * 1.02
	_haze.position = Vector3(0, 0, -d)
	(_haze.material_override as StandardMaterial3D).albedo_color = Color(1, 1, 1, HAZE_A * e)


func _haze_off() -> void:
	if _haze != null and is_instance_valid(_haze):
		_haze.queue_free()
	_haze = null


## The station's planet: the market it stood in for, if any.
func _planet() -> int:
	return int(o.get("market", -1))
