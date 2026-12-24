class_name PortView
extends Node
## The view behind the port (the user, 2026-12-22, drawing a curved horizon across the port: "It should be semi
## transparent to show the planet beneath"). Docked, the camera hangs over the world you landed on (or the station's
## world), on its day side, looking along the horizon: the planet below, its curved edge crossing the screen where
## the trade screen's line between your hold and the shop is (TradeExchange.split_y; else CREST of the height), the
## sky and stars above. The planet turns as it always does (Main turns every Body). The port's glass is see-through
## (tools/bake_kit.gd GLASS_*), so the world shows through it.
##
## Eased in from wherever docking left the camera (the end of the landing, or the dock view) over EASE_IN, and out
## again after undocking over EASE_OUT, blended into what Main's chase camera wants each frame while the lift-off
## plays: no cut either way. Runs after Main each frame (process_priority) and only writes the camera's transform;
## the hook was agreed with the landing's owner (no change to main.gd). Skips while the title glides into the port.
##
## The pose is solved, not tuned per world: from the screen's shape and the camera's field of view, the planet's
## angular size (how far off the camera hangs) is chosen so the horizon drops EDGE_DROP of the screen height from its
## crest to the screen's sides (the user's drawing: crest at ~57%, ~72% at the edges, on a portrait phone), and the
## tilt so the crest falls on the line. So every planet size, gas giants and moons come out alike.
## Cheap: nothing is drawn that flight doesn't draw; no traffic runs while docked (Main skips it). Numbers Claude's.
##
## **Upside down** (the user, 2026-12-23: "when you click land, it should flip upside so the planet and its hand come
## down from the top, which feels more natural for a card game"): the view is rolled half round about its own axis, so
## the planet hangs from the top, its lower edge bulging down to just over the deal row (TradeExchange.split_y). The
## ship rolls over with the view at the start of the landing (_land_roll), then drops; the ease in finishes the roll if
## a tap skipped the landing, and the lift-off plays it all backwards. The pose is solved unrolled for the mirrored crest and
## rolled after; blends are done unrolled and rolled by the eased angle, so nothing turns the long way.

const EASE_IN := 1.6 # s
const EASE_OUT := 1.2 # s
const CREST := 0.57 # the horizon's crest, a share of the screen height from the top, when no trade line is shown
const EDGE_DROP := 0.15 # how much lower the horizon is at the screen's sides than at its crest (share of height)
const EDGE_DROP_WIDE := 0.2 # held sideways (the sides are further out)
const SUN_NEAR := 35.0 # degrees: the camera's spot is moved round to within this of the sun-facing point (a lit view)
const BELOW_LINE := 0.006 # the crest just under the line (share of height), so the shop's goods stand on the planet
const FLIP := true # the planet hangs from the top (TradeExchange.HOLD_TOP false); false: the old view, planet below
const ROLL_TIME := 1.4 # (unused since the roll moved to the landing's start: Main.LAND_ROLL_*)
const CREST_FLIP := 0.45 # rolled, on other pages: the planet's lower edge at this share from the top

var port: PortUI
var _in := -1.0 # seconds since the docked view started, -1 when not docked
var _out := -1.0 # seconds since undocking, -1 when not blending out
var _t := 0.0
var _from: Transform3D
var _last: Transform3D
var _crest := CREST
var _i := -1
var _hid_ship := false # the docked ship is hidden while the view is up (it stood in front of the panels)
var _key := Vector4.ZERO # the last solve's inputs and answer (it only changes with the screen or the line)
var _ab := Vector2.ZERO
var _roll := 0.0 # the roll on the camera now (0 .. PI)
var _roll_from := 0.0 # the roll when the docked view started (a skipped landing's part roll)
var _line := 0.383 # the deal row's last place (share of height), for the pose solved while landing
var _rel: Transform3D # the camera in the ship's frame when a landing or lift-off began (it rides with the ship)
var _have_rel := false
var _pose_up := Vector3.ZERO # landing to docked to lift-off: the docked view's spot is set from where the drop began
var _model_scale := Vector3.ONE


func _init() -> void:
	process_priority = 1000 # (after Main's _process, which places the camera)


func _ready() -> void:
	RenderingServer.frame_pre_draw.connect(_pre_draw)


## Undocking snaps the chase camera into place at once (Main.undock). When that happens after this node has run in
## a frame (a deferred call, a tool), the snapped camera would be drawn for one frame before the ease out starts:
## put the docked view back for that frame; the next _process blends out from it.
func _pre_draw() -> void:
	var m := _main()
	if m == null or m.cam == null or Skins.use_v1 or _in < 0.0:
		return
	if m.state != Main.S.PORT:
		m.cam.global_transform = _last


func _main() -> Main:
	return port.main if port != null else null


func _process(delta: float) -> void:
	var m := _main()
	if m != null and m.station_dock != null and m.station_dock.active():
		return # (docking at a station and its docked view are StationDock's: it writes the camera)
	if m == null or m.cam == null or Skins.use_v1: # (the old opaque port keeps the old dock view)
		return
	if m.state == Main.S.PORT and m.docked_at >= m.planets.size():
		return # (a station's market docked without StationDock, as the bot and tools do: no planet to hang over)
	var gliding: bool = m.title_view != null and float(m.title_view.get("_glide")) >= 0.0
	if m.state == Main.S.PORT and m.docked_at >= 0:
		if gliding:
			_in = -1.0
			return
		if _in < 0.0 or _i != m.docked_at:
			_in = 0.0
			_i = m.docked_at
			_roll_from = _roll
			# (unrolled; the roll is eased on its own. After a landing's roll, from where that left the camera: Main's
			# chase camera has moved it again this frame)
			_from = _rolled(_last if _roll > 0.0 else m.cam.global_transform, -_roll)
		_in += delta
		_t += delta
		_out = -1.0
		var want := pose(m, _i)
		var e := _smoother(_in / EASE_IN)
		_roll = lerpf(_roll_from, PI, e) if FLIP else 0.0
		_last = _rolled(_blend(m, _from, want, e) if e < 1.0 else want, _roll)
		m.cam.global_transform = _last
		if e > 0.5:
			_clear_sky(m)
		if e > 0.5 and m.ship.visible:
			# (the docked carrier, at the station's height, stood over the page; landed it is a speck anyway)
			m.ship.visible = false
			_hid_ship = true
		return
	if _hid_ship:
		# shown again whatever the port was left into: flight, or a box or the chart opening in the same frame (it was
		# shown only into FLY, so a box opening as you launched left the ship and its towed hand undrawn for good)
		_hid_ship = false
		if m.state != Main.S.END and m.state != Main.S.TITLE: # (the end card and a new run set it themselves)
			m.ship.visible = true
	if _in >= 0.0:
		_in = -1.0
		_out = 0.0 if m.state == Main.S.FLY else -1.0 # (into the chart or the end card: theirs to place)
		if _out < 0.0:
			_roll = 0.0
	if FLIP and m._land >= 0 and m._land_dir < 0 and not m.bot:
		_out = -1.0 # (the lift-off plays the landing backwards: _land_roll carries the camera out of the docked view)
	if _out < 0.0:
		_land_roll(m)
		return
	if m.state != Main.S.FLY:
		_out = -1.0
		_roll = 0.0
		return
	_out += delta
	var e := _smoother(_out / EASE_OUT)
	if e >= 1.0:
		_out = -1.0
		_roll = 0.0
		return
	var from_roll := PI if FLIP else 0.0
	_roll = from_roll * (1.0 - e)
	m.cam.global_transform = _rolled(_blend(m, _rolled(_last, -from_roll), m.cam.global_transform, e), _roll)


## The landing: the ship and the view roll over together, half a turn about the line from the camera through the
## ship, so the ship stays where it is on screen, the same way up, while the planet and the stars wheel round from
## below to overhead (the user, 2026-12-23: "your ship should flip upside down as well in time with the rotating
## planet (or rather the camera should rotate with the ship)"). Then the drop: the camera rides down with the ship
## (where Main's chase camera had it, in the ship's frame), so the ship shrinks in place toward the ground overhead
## instead of falling away up the screen, and over the last of it the camera settles into the docked view. The
## lift-off is the same backwards. Main's land_roll and _land_down set the timing; read only here.
func _land_roll(m: Main) -> void:
	if m._land < 0 and m.state != Main.S.PORT:
		_pose_up = Vector3.ZERO
	if not FLIP or m._land < 0 or m.bot:
		_have_rel = false
		if m._land < 0:
			_roll = 0.0
		return
	if not _have_rel:
		_rel = m.ship.global_transform.affine_inverse() * m.cam.global_transform
		_have_rel = true
		if m.ship.model != null:
			_model_scale = m.ship.model.scale
	var a: float = m.land_roll() * PI
	var down: float = m._land_down()
	var f := m.ship.global_transform * _rel
	var d := m.ship.global_position - f.origin
	d = d.normalized() if d.length() > 0.001 else -f.basis.z
	f = Transform3D(Basis(d, a) * f.basis.orthonormalized(), f.origin)
	if m.ship.model != null:
		# the ship turned by the same turn about the same line, so on screen it is unchanged; its nose tipping over on
		# the drop (Main's pitch, the same sum) kept under it
		var dl := (m.ship.global_basis.orthonormalized().inverse() * d).normalized()
		var pitch := -0.45 * sin(PI * down) * float(m._land_dir)
		m.ship.model.transform.basis = Basis(dl, a) * Basis(Vector3.RIGHT, pitch) * Basis.from_scale(_model_scale)
	_i = m._land
	_roll = a
	var b := smoothstep(0.45, 1.0, down) # (near the ground: into the docked view; leaving, out of it)
	_last = _blend(m, f, _rolled(pose(m, m._land), PI), b) if b > 0.0 else f
	m.cam.global_transform = _last


## Where the landing ship comes down: the way up over the ground at the middle of the horizon's crest in the docked
## view (the planet's lower edge overhead once rolled), as a unit direction from the centre. The docked view's spot is
## fixed from `from_up`, the drop's start, until the lift-off ends, so the ship moving does not move the view.
func land_target(m: Main, i: int, from_up: Vector3) -> Vector3:
	_pose_up = from_up
	var t := pose(m, i)
	var c := m.planets[i].global_position
	var r := Data.planet_radius(i) * m.planet_scale(i)
	var pc := t.origin - c
	var dist := pc.length()
	if dist <= r:
		return from_up
	var u := pc / dist
	var f := -t.basis.z
	var w := f - f.dot(u) * u
	if w.length() < 1e-4:
		return u
	w = w.normalized()
	var ct := r / dist
	return (u * ct + w * sqrt(1.0 - ct * ct)).normalized()


## A camera turned by a about its own view axis.
static func _rolled(t: Transform3D, a: float) -> Transform3D:
	if absf(a) < 1e-6:
		return t
	return Transform3D(t.basis * Basis(Vector3.BACK, a), t.origin)


## Keeps the docked world's satellites and stations out of the view behind the page (one drifted through the cargo
## cards on Earth). Lanes shows them again each frame it finds them hidden, so this runs after it (process_priority,
## as TitleView does) and stops on undocking.
func _clear_sky(m: Main) -> void:
	if m.lanes == null or _i < 0:
		return
	var c := Data.planet_pos(_i)
	var reach := Data.planet_radius(_i) * 4.0 + 300.0
	for o in m.lanes.outposts:
		var n: Node3D = o.get("node")
		if n != null and (o["pos"] as Vector3).distance_to(c) < reach:
			n.visible = false


static func smoother(u: float) -> float:
	return _smoother(u)


static func _smoother(u: float) -> float:
	u = clampf(u, 0.0, 1.0)
	return u * u * u * (u * (u * 6.0 - 15.0) + 10.0)


## Between two camera poses, the place swung round the planet's centre (so the way never cuts through it) and the
## turn slerped.
func _blend(m: Main, a: Transform3D, b: Transform3D, e: float) -> Transform3D:
	var c := m.planets[_i].global_position if _i >= 0 and _i < m.planets.size() else Vector3.ZERO
	var da := a.origin - c
	var db := b.origin - c
	var p: Vector3
	var axis := da.cross(db)
	if axis.length() < 1e-4:
		p = a.origin.lerp(b.origin, e)
	else:
		p = c + da.normalized().rotated(axis.normalized(), da.normalized().angle_to(db.normalized()) * e) * lerpf(da.length(), db.length(), e)
	var q := a.basis.get_rotation_quaternion().slerp(b.basis.get_rotation_quaternion(), e)
	return Transform3D(Basis(q), p)


## The docked camera over planet i.
func pose(m: Main, i: int) -> Transform3D:
	var c := m.planets[i].global_position
	var r := Data.planet_radius(i) * m.planet_scale(i)
	var sun := Data.system_pos(Data.planet_system(i)) - c
	var s := sun.normalized() if sun.length() > 1.0 else Vector3.UP
	var up := m.ship.position - c if _pose_up == Vector3.ZERO else _pose_up
	up = up.normalized() if up.length() > 0.01 else s
	# the camera's spot: over the ship, moved round toward the sun until within SUN_NEAR of the sun-facing point
	var d := up
	var off := up.angle_to(s)
	if off > deg_to_rad(SUN_NEAR):
		var ax := up.cross(s)
		if ax.length() < 1e-4:
			ax = up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.FORWARD)
		d = up.rotated(ax.normalized(), off - deg_to_rad(SUN_NEAR))
	# looking along the horizon with the sun to one side (the crest lit, shading across the globe), on the side the
	# ship was heading
	var h := d.cross(s)
	if h.length() < 1e-3:
		h = d.cross(Vector3.RIGHT if absf(d.x) < 0.9 else Vector3.FORWARD)
	h = h.normalized()
	if h.dot(m.ship.forward()) < 0.0:
		h = -h
	h = h.rotated(d, sin(_t * 0.05) * 0.06) # (a slow drift)
	# the screen: where the crest goes and how far the horizon drops to the sides
	var vp := m.get_viewport().get_visible_rect().size
	var portrait := vp.y > vp.x
	var line := -1.0
	if port != null and port.visible and port._exchange != null:
		line = port._exchange.split_y()
	if line <= 0.0 and FLIP and m._land >= 0 and portrait:
		line = _line * vp.y # (landing: the row isn't up yet; where it last was)
	if line > 0.0:
		_line = line / maxf(vp.y, 1.0)
		_crest = clampf(line / maxf(vp.y, 1.0) + BELOW_LINE, 0.3, 0.8)
		if FLIP: # (rolled after: solved for the mirrored place, the lower edge just over the line)
			_crest = clampf(1.0 - (line / maxf(vp.y, 1.0) - BELOW_LINE), 0.2, 0.8)
	elif not (port != null and port.visible and port.tab == 0):
		_crest = 1.0 - CREST_FLIP if FLIP else CREST # (other pages: the drawing's place; the market keeps its line's)
	var drop := EDGE_DROP if portrait else EDGE_DROP_WIDE
	var tf := tan(deg_to_rad(m.cam.fov) * 0.5)
	var th := tf if m.cam.keep_aspect == Camera3D.KEEP_WIDTH else tf * vp.x / maxf(vp.y, 1.0)
	var tv := tf * vp.y / maxf(vp.x, 1.0) if m.cam.keep_aspect == Camera3D.KEEP_WIDTH else tf
	var key := Vector4(th, tv, _crest, drop)
	if key != _key:
		_key = key
		_ab = solve(th, tv, _crest, _crest + drop)
	var ab := _ab
	var a: float = ab.x
	var b: float = ab.y
	var dist := r / sin(a)
	var f := -d * cos(b) + h * sin(b)
	var u := d * cos(b) + h * sin(b)
	return Transform3D(Basis.looking_at(f, u), c + d * dist)


## The planet's angular radius a and the camera's tilt b above the planet's centre, so the horizon's crest is at
## `crest` and its ends at the screen's sides at `edge` (shares of the height from the top). th / tv: the tangents
## of the half field of view across and up.
static func solve(th: float, tv: float, crest: float, edge: float) -> Vector2:
	var want := -(2.0 * edge - 1.0) # the ends' height on screen, -1 bottom .. 1 top
	var lo := deg_to_rad(4.0)
	var hi := deg_to_rad(86.0)
	var a := 0.5
	var b := 0.5
	for k in 40:
		a = (lo + hi) * 0.5
		b = a + atan((2.0 * crest - 1.0) * tv)
		# a smaller planet on screen (the camera further off) curves more: its ends lower
		if _edge_y(a, b, th, tv) < want:
			lo = a
		else:
			hi = a
	return Vector2(a, b)


## How high the horizon meets the screen's side (-1 bottom .. 1 top); -10 if it doesn't reach the side.
static func _edge_y(a: float, b: float, th: float, tv: float) -> float:
	# camera space: x right, y up, looking down -z; the centre's direction is b below forward
	var cdir := Vector3(0.0, -sin(b), -cos(b))
	var updir := Vector3(0.0, cos(b), -sin(b))
	var px := 0.0
	var py := 0.0
	var n := 96
	for k in n + 1:
		var t := PI * float(k) / n
		var l := cdir * cos(a) + (updir * cos(t) + Vector3.RIGHT * sin(t)) * sin(a)
		if -l.z < 1e-4:
			return -10.0
		var x := l.x / -l.z / th
		var y := l.y / -l.z / tv
		if x >= 1.0:
			if k == 0:
				return y
			var w := (1.0 - px) / maxf(x - px, 1e-6)
			return lerpf(py, y, w)
		px = x
		py = y
	return -10.0
