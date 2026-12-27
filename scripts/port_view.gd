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
## landing's one camera move rolls over on the way here, the ship with it (land_place); the ease in finishes the roll if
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
const ROLL_TIME := 1.4 # (unused since the roll moved to the landing's start: LAND_ROLL)
const CREST_FLIP := 0.45 # rolled, on other pages: the planet's lower edge at this share from the top

var port: PortUI
var _in := -1.0 # seconds since the docked view started, -1 when not docked
var _out := -1.0 # seconds since undocking, -1 when not blending out
var _out_roll := PI # the roll it blends out from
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
var _pose_up := Vector3.ZERO # landing to docked to lift-off: the docked view's spot is set from where the landing began
var _pose_dir := Vector3.ZERO # and the side it looks to, from the heading then
var _land_a: Transform3D # the chase view a landing starts from (a lift-off ends in)
var _land_b: Transform3D # the docked view a lift-off starts from, unrolled
var _land_s0 := Vector2.ZERO # where the ship is in it
var _land_d0 := 1.0 # and how far off
var land_far := 1.0 # the ship's distance from the camera now, times that
var land_missed := false # (for the checks: the ship's place in the picture is off the planet)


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
		_out_roll = PI if FLIP else 0.0
		_out = 0.0 if m.state == Main.S.FLY else -1.0 # (into the chart or the end card: theirs to place)
		if _out < 0.0:
			_roll = 0.0
	if m._land >= 0 and m.state == Main.S.FLY and not m.bot:
		_out = -1.0
		_skip = -1.0 # (landing again already)
		m.view_k = 1.0
		m.cam.global_transform = _last # (land_place)
		return
	if _out < 0.0:
		_skip_done(m)
		_roll = 0.0
		if m.state != Main.S.PORT:
			_pose_up = Vector3.ZERO
			_pose_dir = Vector3.ZERO
		return
	if m.state != Main.S.FLY:
		_out = -1.0
		_roll = 0.0
		_skip_done(m)
		return
	_out += delta
	var e := _smoother(_out / EASE_OUT)
	if e >= 1.0:
		_out = -1.0
		_roll = 0.0
		_skip_done(m)
		return
	var from_roll := _out_roll
	_roll = from_roll * (1.0 - e)
	m.cam.global_transform = _rolled(_blend(m, _rolled(_last, -from_roll), m.cam.global_transform, e), _roll)
	_skip_size(m, e)


## The landing, seen from space: one move of the camera from the chase view to the docked view, rolling half round on
## the way, the ship and the planet turning together in the picture (the user, 2026-12-23: "your ship should flip upside
## down as well in time with the rotating planet (or rather the camera should rotate with the ship)"). The ship is NOT
## turned back against the roll: it was until 2026-12-26, which left it upright on screen under a planet overhead, its
## back to the ground (the user: "is flipped the wrong way"); its belly faces the planet all the way.
## The ship's place is set in the picture, not in the world: a straight line from where it was drawn in orbit to a spot on
## the planet's face, so it never slides aside or passes the edge; Main puts it there at its falling height and draws it
## ever smaller. The lift-off is the same backwards.
const LAND_ROLL := Vector2(0.03, 0.66) # the roll, shares of the landing
const LAND_PULL := Vector2(0.12, 1.0) # the camera's way from the chase view to the docked one
const LAND_IN := 0.12 # where the ship is lost to sight: this far inside the planet's edge (share of the height)


func land_begin(m: Main, i: int, dir: int) -> void:
	_i = i
	_land_a = m.cam.global_transform
	var v := _land_a.affine_inverse() * m.ship.global_position
	_land_s0 = Vector2(v.x, v.y) / maxf(-v.z, 0.01) # (as slopes from the view's middle)
	_land_d0 = v.length()
	if dir > 0:
		_pose_up = m._land_from
		_pose_dir = m._land_ahead
	else:
		_land_b = _rolled(_last, -_roll) # (from the docked view as it stands, whatever page was up)
	_out = -1.0


## A tap skips the landing or lift-off: the view is put back where it was, and eases from there to the docked view (EASE_IN)
## or the chase view (EASE_OUT).
func seen() -> Array:
	return [_last, _roll]


func skipped(was: Array, small := -1.0) -> void:
	_last = was[0]
	_roll = was[1]
	var m := _main()
	if m == null:
		return
	m.cam.global_transform = _last
	if m.state == Main.S.FLY:
		_out = 0.0
		_out_roll = _roll
		_skip = small
		if small >= 0.0:
			_skip_size(m, 0.0)
			if m.hud != null and m.hud.markers != null:
				m.hud.markers.visible = false # (their labels swept across with the view)


var _skip := -1.0 # the ship's size on screen when a lift-off was skipped (its drawn share over its distance), -1 none


## After a skipped lift-off the view swings back past the ship, close by: at full size it filled a third of a sideways
## screen. Its size on screen goes evenly from what it was to what the chase view shows (_land_d0 off).
func _skip_size(m: Main, e: float) -> void:
	if _skip < 0.0 or m.ship.model == null:
		return
	var at := m.ship.global_position
	var full := FlightScale.k(m.flight_stage())
	var want := lerpf(_skip, full / maxf(_land_d0, 0.01), e)
	m.view_k = clampf(want * m.cam.global_position.distance_to(at) / maxf(full, 0.001), 0.0, 1.0)
	m._size_ship()


func _skip_done(m: Main) -> void:
	if _skip < 0.0:
		return
	_skip = -1.0
	m.view_k = 1.0
	m._size_ship()
	if m.hud != null and m.hud.markers != null:
		m.hud.markers.visible = true


## Works out the camera now (written in _process, after Main's) and returns the way up from the planet's centre to the ship,
## which is `reach` from it; land_far: how much further off it is than in orbit.
func land_place(m: Main, reach: float) -> Vector3:
	var s := m.land_share()
	var b := _smoother((s - LAND_PULL.x) / (LAND_PULL.y - LAND_PULL.x))
	var a := _smoother((s - LAND_ROLL.x) / (LAND_ROLL.y - LAND_ROLL.x)) * PI if FLIP else 0.0
	var want := pose(m, _i) if m._land_dir > 0 else _land_b
	var t := _blend(m, _land_a, want, b)
	# rolled about the line through the ship at first, so it turns in place, and about the view's own middle by the end
	var ax := (t.basis * Vector3(_land_s0.x * (1.0 - b), _land_s0.y * (1.0 - b), -1.0)).normalized()
	t.basis = Basis(ax, -a) * t.basis
	_roll = a
	_last = t
	# the ship's place in the picture
	var tv := tan(deg_to_rad(m.cam.fov) * 0.5)
	if m.cam.keep_aspect == Camera3D.KEEP_WIDTH:
		var vp := m.get_viewport().get_visible_rect().size
		tv *= vp.y / maxf(vp.x, 1.0)
	var edge := 1.0 - _crest if FLIP else _crest
	var y := maxf(edge - LAND_IN, 0.1) if FLIP else edge + LAND_IN
	var at := _land_s0.lerp(Vector2(0.0, (1.0 - 2.0 * y) * tv), _smoother(s))
	at = _on_disc(t, m.planets[_i].global_position, Data.planet_radius(_i) * m.planet_scale(_i), at, s)
	var ray := (t.basis * Vector3(at.x, at.y, -1.0)).normalized()
	var o := t.origin - m.planets[_i].global_position
	var mid := -o.dot(ray)
	var under := mid * mid - o.length_squared() + reach * reach
	land_missed = under < 0.0
	var p := o + ray * (mid - sqrt(maxf(under, 0.0)))
	land_far = p.distance_to(o) / maxf(_land_d0, 0.01)
	return p.normalized()


## Keeps the ship's place in the picture (slopes from the view's middle) over the planet: a tiny moon swings out from under it
## as the view rolls, and it hung beside the Moon for a third of the landing. From LAND_HOLD.x of the way it is drawn in to
## within LAND_DISC of the disc's half width of its middle, wholly by LAND_HOLD.y. Where it is inside already (any planet but
## the smallest moons) nothing changes.
const LAND_HOLD := Vector2(0.05, 0.27)
const LAND_DISC := 0.9


func _on_disc(t: Transform3D, c: Vector3, r: float, at: Vector2, s: float) -> Vector2:
	var v := t.affine_inverse() * c
	var d := v.length()
	if v.z >= -0.01 or d <= r:
		return at
	var mid := Vector2(v.x, v.y) / -v.z
	var half := r / sqrt(d * d - r * r)
	var off := at - mid
	if off.length() <= half * LAND_DISC:
		return at
	return at.lerp(mid + off.normalized() * half * LAND_DISC, _smoother((s - LAND_HOLD.x) / (LAND_HOLD.y - LAND_HOLD.x)))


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
	if h.dot(m.ship.forward() if _pose_dir == Vector3.ZERO else _pose_dir) < 0.0:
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
