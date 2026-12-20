class_name Pirate
extends Node3D
## A pirate raider: chases the player, leads its shots, fires when lined up. Leaves when paid off.

var heading := 0.0
var speed := 0.0
var max_speed := 46.0
var hp := 30.0
var damage := 6.0
var fire_interval := 1.1
var cooldown := 1.5
var leaving := false
var model: Node3D
var glow: EngineGlow
var _bank := 0.0


func setup(m: Node3D) -> void:
	model = m
	add_child(m)
	glow = EngineGlow.new()
	m.add_child(glow)
	glow.setup(Data.PIRATE_ENGINE)


func forward() -> Vector3:
	return Vector3(-sin(heading), 0.0, -cos(heading))


## Moves one step. Returns true when it fires this frame.
func step(delta: float, target: Vector3, target_vel: Vector3) -> bool:
	var to := target - position
	var dist := to.length()
	var want: Vector3
	if leaving:
		want = -to
	else:
		want = target + target_vel * clampf(dist / 110.0, 0.0, 1.5) - position
	var want_h := atan2(-want.x, -want.z)
	var diff := wrapf(want_h - heading, -PI, PI)
	heading += clampf(diff, -2.0 * delta, 2.0 * delta)
	var target_speed := max_speed
	if not leaving and dist < 30.0:
		target_speed = max_speed * 0.55
	speed = move_toward(speed, target_speed, 30.0 * delta)
	position += forward() * speed * delta
	rotation.y = heading
	_bank = lerpf(_bank, clampf(diff, -1.0, 1.0) * 0.6, 1.0 - exp(-4.0 * delta))
	if model:
		model.rotation.z = _bank
	if glow:
		glow.power = speed / maxf(max_speed, 1.0)
	cooldown -= delta
	if not leaving and dist < 95.0 and absf(diff) < 0.3 and cooldown <= 0.0:
		cooldown = fire_interval
		return true
	return false
