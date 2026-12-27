class_name TitleShips
extends Node3D
## The ships coming and going over the title's world (the user, 2026-12-26: "with ships coming and going"). An arriving
## one comes in past the edge of the view and shrinks away toward the planet until it is too small to see, never
## touching it; a departing one is the same way flown backwards (the user the same day, of landings: "we're viewing from
## space so itd be way too tiny to see it actually land"). Three designs a visit, a different three each time, each read
## once, frames apart, after the menu is up; all freed when the title closes (clear). Models, hull materials and
## engine glows are the lanes', so no shader is new. Paths, sizes and timing Claude's.

const FIRST_READ := 10 # frames after the menu opens before the first ship is read (the menu never waits for one)
const READ_GAP := 50 # frames between two (a file read is a long frame on the web)
const FLIGHT := Vector2(8.5, 11.0) # s, edge to speck
const GAP := Vector2(3.0, 5.0) # s between two setting out
const NEAR := 17.0 # m from the camera where it passes the view's edge, over a 60 m world
const EDGE := 0.3 # how far outside the view it starts, in view widths
const CLEAR := 1.03 # its path stays this many planet radii out (over the clouds)

var view: TitleView
var _to_read: Array[int] = [] # Data.HULLS indices still to read
var _wait := 0
var _ships: Array[Dictionary] = [] # {node, glow, len (m), span (its size on screen near by, in short sides), t, time, path, out, rested}
var _gap := 0.0
var _out := true # the next one leaves (they take turns)
var _side := 1.0


## Three designs: a basic hull, a big one or a basic one, and a great house's.
func begin() -> void:
	clear()
	show()
	var basic: Array[int] = []
	var house: Array[int] = []
	for h in Data.HULLS.size():
		var row: Dictionary = Data.HULLS[h]
		if String(row["model"]).begins_with("house:"):
			house.append(h)
		elif String(row["name"]) in Data.STARTER_HULLS + Data.BIG_HULLS:
			basic.append(h)
	basic.shuffle()
	_to_read = [basic[0], house.pick_random(), basic[1]]
	_wait = FIRST_READ
	_gap = 0.0
	_out = true
	_side = [-1.0, 1.0].pick_random()


func clear() -> void:
	_to_read.clear()
	for s in _ships:
		(s["node"] as Node3D).queue_free()
	_ships.clear()


func _read(h: int) -> void:
	var row: Dictionary = Data.HULLS[h]
	var model := String(row["model"])
	var n := Models.house_ship(model.substr(6)) if model.begins_with("house:") else Models.fleet(model)
	var glow := EngineGlow.new()
	n.get_child(0).add_child(glow)
	glow.setup(Data.engine_for(model))
	var box := Main._model_box(n)
	n.visible = false
	add_child(n)
	_ships.append({"node": n, "glow": glow, "len": maxf(box.size.x, maxf(box.size.y, box.size.z)),
		"span": 0.34 if String(row["name"]) in Data.BIG_HULLS else 0.25, "t": -1.0, "rested": 0.0})


func step(delta: float) -> void:
	if not _to_read.is_empty():
		_wait -= 1
		if _wait <= 0:
			_wait = READ_GAP
			_read(_to_read.pop_front())
	_gap -= delta
	if _gap <= 0.0:
		var pick := {}
		for s in _ships: # (the one that has waited longest)
			if float(s["t"]) < 0.0 and (pick.is_empty() or float(s["rested"]) > float(pick["rested"])):
				pick = s
		if not pick.is_empty() and _set_out(pick):
			_gap = randf_range(GAP.x, GAP.y)
	for s in _ships:
		if float(s["t"]) < 0.0:
			s["rested"] = float(s["rested"]) + delta
			continue
		s["t"] = float(s["t"]) + delta / float(s["time"])
		if float(s["t"]) >= 1.0:
			s["t"] = -1.0
			s["rested"] = 0.0
			(s["node"] as Node3D).visible = false
			continue
		_place(s)


## Lays ship s's way: from past a side of the view, bending in over the planet, to a point over the face it shows. Worked
## out from what the camera sees, so it is the same on every screen and over every size of world.
func _set_out(s: Dictionary) -> bool:
	var cam := view.main.cam
	var vp := cam.get_viewport().get_visible_rect().size
	var c := Data.planet_pos(view.home)
	var r := Data.planet_radius(view.home) * CLEAR
	var k := Data.planet_radius(view.home) / 60.0
	var o := cam.global_position
	var fx := 0.5 - _side * randf_range(-0.12, 0.28) # (it crosses toward the far side)
	var fy := 0.3
	var hit := -1.0
	while hit < 0.0 and fy < 0.95: # down to the planet's edge, then a little way in over its face
		fy += 0.02
		hit = _meets(o, cam.project_ray_normal(Vector2(fx, fy) * vp), c, r)
	if hit < 0.0:
		return false
	fy = minf(fy + randf_range(0.05, 0.13), 0.7)
	var dir := cam.project_ray_normal(Vector2(fx, fy) * vp)
	hit = _meets(o, dir, c, r)
	if hit < 0.0:
		return false
	var far := o + dir * hit
	var edge := o + cam.project_ray_normal(Vector2(0.5 + _side * (0.5 + EDGE), randf_range(0.4, 0.58)) * vp) * NEAR * k
	var mid := o + cam.project_ray_normal(Vector2(0.5 + _side * 0.12, fy - 0.03) * vp) * lerpf(NEAR * k, hit, 0.45)
	s["path"] = [edge, mid, far]
	s["out"] = _out
	s["time"] = randf_range(FLIGHT.x, FLIGHT.y)
	s["t"] = 0.0
	_out = not _out
	_side = -_side
	return true


## How far along dir from o the sphere at c is met (-1: missed).
func _meets(o: Vector3, dir: Vector3, c: Vector3, r: float) -> float:
	var b := (o - c).dot(dir)
	var d := b * b - (o - c).length_squared() + r * r
	return -1.0 if d < 0.0 else -b - sqrt(d)


func _place(s: Dictionary) -> void:
	var out: bool = s["out"]
	var e := 1.0 - float(s["t"]) if out else float(s["t"]) # 0 at the view's edge, 1 the speck over the planet
	var p: Array = s["path"]
	var a: Vector3 = p[0]
	var b: Vector3 = p[1]
	var z: Vector3 = p[2]
	var c := Data.planet_pos(view.home)
	var at := a.lerp(b, e).lerp(b.lerp(z, e), e)
	var low := Data.planet_radius(view.home) * CLEAR
	if at.distance_to(c) < low:
		at = c + (at - c).normalized() * low
	var along := (b - a).lerp(z - b, e).normalized()
	var up := (at - c).normalized()
	var turn := (b - a).normalized().cross((z - b).normalized()).dot(up) # (banked into the bend)
	if out:
		along = -along
	var cam := view.main.cam
	# its size on screen is set, not left to the distance: it goes evenly down to nothing
	var short := 2.0 * tan(deg_to_rad(cam.fov) * 0.5)
	var d := cam.global_position.distance_to(at)
	var k := float(s["span"]) * pow(1.0 - e, 1.5) * short * d / float(s["len"])
	var n := s["node"] as Node3D
	n.visible = k > 0.0001
	if not n.visible:
		return
	var ba := Basis.looking_at(along, up)
	ba = ba.rotated(along, turn * 0.5 * sin(PI * e) * (-1.0 if out else 1.0))
	n.global_transform = Transform3D(ba.scaled(Vector3.ONE * k), at)
	(s["glow"] as EngineGlow).power = 1.1 if out else lerpf(0.8, 0.35, e)
