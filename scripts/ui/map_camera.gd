class_name MapCamera
extends RefCounted
## The star chart's camera (the user, 2026-12-22: "rather than being a different screen, it should just zoom out and
## look down on the real galaxy"). Opening the chart flies the game's own camera (main.cam) up out of the chase view,
## in one move, until it looks straight down on the galaxy the ship flies in; closing flies it back to where it was.
## While the chart is open MapUI sets the view (centre and scale) and this places the camera to match, so the chart's
## marks, drawn over the real view, sit on the real places. Main does not move the camera while state is S.MAP; the
## one hook in Main is at the top of close_map (MapUI.swoop_back).
##
## Straight down, screen up = world -Z (north), screen right = +X, as the old drawn chart was: drag, pinch and the
## marks keep their sums. The camera's height h over the plane looked at shows the chart's span exactly at that plane;
## other layers sit nearer or further, so their real depth shows as parallax.

const SWOOP_TIME := 1.2 # seconds for the whole move up (and back down): the one number to tune
const MAP_FOV := 50.0 # degrees, over the screen's long side... as the chase camera's keep_aspect says

var main: Main
var t := 0.0 # 0 the game view .. 1 the chart's view
var dir := 0 # 1 rising, -1 coming back down, 0 still
var engaged := false # the camera is the chart's (from the start of the move up to the end of the move down)
var _from: Transform3D
var _from_fov := 62.0
var _from_near := 0.5
var _from_far := 16000.0


## Takes the camera, from wherever it is now (cruise, orbit, a gate).
func begin() -> void:
	var cam: Camera3D = main.cam
	if not engaged:
		_from = cam.global_transform
		_from_fov = cam.fov
		_from_near = cam.near
		_from_far = cam.far
	engaged = true
	dir = 1


func back() -> void:
	dir = -1


## Gives the camera back at once, exactly as it was taken.
func release() -> void:
	if not engaged:
		return
	var cam: Camera3D = main.cam
	cam.global_transform = _from
	cam.fov = _from_fov
	cam.near = _from_near
	cam.far = _from_far
	engaged = false
	dir = 0
	t = 0.0


## The move's eased value (0..1).
func ease_t() -> float:
	return t * t * (3.0 - 2.0 * t)


## The camera's height over the plane looked at that shows `span` world units across the camera's fitted side.
static func height_for(span: float) -> float:
	return span * 0.5 / tan(deg_to_rad(MAP_FOV) * 0.5)


## Advances the move and places the camera: looking down on `centre` (its y is the plane looked at) from `h` above.
## Returns true when a move down has just ended (the camera is given back).
func step(delta: float, centre: Vector3, h: float) -> bool:
	if not engaged:
		return false
	t = clampf(t + dir * delta / SWOOP_TIME, 0.0, 1.0)
	if dir < 0 and t <= 0.0:
		release()
		return true
	if dir > 0 and t >= 1.0:
		dir = 0
	var cam: Camera3D = main.cam
	var e := ease_t()
	var rel := _from.origin.y - centre.y # (in orbit the camera can start below the plane)
	var y0 := maxf(rel, 4.0)
	# the height in log space, so the rise feels even from 20 m to 16 km; starting exactly where the camera was
	var y := exp(lerpf(log(y0), log(maxf(h, 1.0)), e)) + (rel - y0) * (1.0 - e)
	# across as the height goes, so the view stays over the ship until it is high
	var across := clampf((y - y0) / maxf(h - y0, 0.001), 0.0, 1.0) if h > y0 else e
	var flat := Vector2(_from.origin.x, _from.origin.z).lerp(Vector2(centre.x, centre.z), across)
	var down := Basis.looking_at(Vector3.DOWN, Vector3.FORWARD)
	# turn to look down early in the move, so most of the rise is already straight down
	var r := clampf(t / 0.65, 0.0, 1.0)
	r = r * r * (3.0 - 2.0 * r)
	var q := _from.basis.get_rotation_quaternion().slerp(down.get_rotation_quaternion(), r)
	cam.global_transform = Transform3D(Basis(q), Vector3(flat.x, centre.y + y, flat.y))
	cam.fov = lerpf(_from_fov, MAP_FOV, e)
	# near and far follow the height: the bulge and the layer above rise up to ~800 over the flown plane, the galaxy
	# lies down to ~2600 under it; a near plane well off the camera keeps depth precise from 16 km up
	cam.near = lerpf(_from_near, maxf(0.5, (y - 900.0) * 0.4), e)
	cam.far = maxf(_from_far, y + 4500.0)
	return false
