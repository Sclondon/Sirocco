class_name Pirate
extends Node3D
## A pirate raider: cruises its beat until it sees the player (Traffic), then chases, leads its shots and fires
## when lined up. Leaves when paid off.

var heading := 0.0
var speed := 0.0
var max_speed := 46.0
var hp := 30.0
var damage := 6.0
var fire_interval := 1.1
var cooldown := 1.5
var leaving := false
var slot := Vector3.ZERO # its place in the group's formation
var gap := 16.0 # never closer than this to what it chases (Main sets it: the carrier by its size, a fighter less)
var _side := 1.0 # which way it breaks off after a pass
var model: Node3D
var glow: EngineGlow
var _bank := 0.0


## engine: its glow's row (Data.PIRATE_ENGINE unless given: a faction patrol turned on you keeps its own colours).
func setup(m: Node3D, engine := {}) -> void:
	model = m
	add_child(m)
	glow = EngineGlow.new()
	m.add_child(glow)
	glow.setup(Data.PIRATE_ENGINE if engine.is_empty() else engine)


func forward() -> Vector3:
	return Vector3(-sin(heading), 0.0, -cos(heading))


## Moves one step. Returns true when it fires this frame.
func step(delta: float, target: Vector3, target_vel: Vector3) -> bool:
	var to := target - position
	var dist := to.length()
	var want: Vector3
	if leaving:
		want = -to
	elif dist < gap * 1.8:
		# too close: break off to one side and come round again, rather than fly into the ship
		var away := -to.normalized()
		want = away + Vector3(-away.z, 0.0, away.x) * _side
	else:
		want = target + target_vel * clampf(dist / 110.0, 0.0, 1.5) - position
		if dist > gap * 5.0:
			_side = -_side if randf() < 0.002 else _side
	want = Solids.steer(position, want, speed, 10.0) # (round planets, suns, stations, gates in the way)
	var want_h := atan2(-want.x, -want.z)
	var diff := wrapf(want_h - heading, -PI, PI)
	heading += clampf(diff, -2.0 * delta, 2.0 * delta)
	var target_speed := max_speed
	if not leaving and dist < gap + 14.0:
		target_speed = max_speed * 0.55
	_move(delta, diff, target_speed, 30.0)
	# a hard floor on the gap, so it is never drawn over the ship
	var off := position - target
	off.y = 0.0
	if off.length() < gap:
		var flat := Vector3(target.x, position.y, target.z)
		position = flat + (off.normalized() if off.length() > 0.01 else -forward()) * gap
	cooldown -= delta
	if not leaving and dist < maxf(95.0, gap * 3.0) and absf(diff) < 0.3 and cooldown <= 0.0:
		cooldown = fire_interval
		return true
	return false


## Keeps the pirates in a list at least gap apart from each other.
static func separate(list: Array, min_gap: float) -> void:
	for i in list.size():
		for j in range(i + 1, list.size()):
			var a: Pirate = list[i]
			var b: Pirate = list[j]
			var d := b.position - a.position
			d.y = 0.0
			var l := d.length()
			if l < min_gap:
				var n := d / l if l > 0.01 else Vector3.RIGHT
				var fix := n * (min_gap - l) * 0.5
				a.position -= fix
				b.position += fix


## Goes about its business: turns gently toward a point and cruises at frac of top speed. Never fires.
func cruise(delta: float, to_point: Vector3, frac: float) -> void:
	var want := Solids.steer(position, to_point - position, speed, 10.0) # (round anything solid in the way)
	var diff := wrapf(atan2(-want.x, -want.z) - heading, -PI, PI)
	heading += clampf(diff, -1.2 * delta, 1.2 * delta)
	_move(delta, diff, max_speed * frac, 20.0)


func _move(delta: float, diff: float, target_speed: float, accel: float) -> void:
	speed = move_toward(speed, target_speed, accel * delta)
	position += forward() * speed * delta
	rotation.y = heading
	_bank = lerpf(_bank, clampf(diff, -1.0, 1.0) * 0.6, 1.0 - exp(-4.0 * delta))
	if model:
		model.rotation.z = _bank
	if glow:
		glow.power = speed / maxf(max_speed, 1.0)
