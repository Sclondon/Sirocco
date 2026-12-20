class_name Ship
extends Node3D
## The player's ship. Flies on the plane y = 0: steer turns it, throttle sets the speed it aims for.

var heading := 0.0 # yaw in radians; forward is -Z turned by this
var speed := 0.0
var max_speed := 40.0
var turn_rate := 1.7
var accel := 28.0
var throttle := 0.0 # 0..1
var steer := 0.0 # -1 left .. 1 right
var slow := 1.0 # dust storms halve it
var cooldown := 0.0
var model: Node3D
var _bank := 0.0


func setup(m: Node3D) -> void:
	if model != null:
		model.queue_free()
	model = m
	add_child(m)


func forward() -> Vector3:
	return Vector3(-sin(heading), 0.0, -cos(heading))


func right() -> Vector3:
	return Vector3(cos(heading), 0.0, -sin(heading))


func step(delta: float) -> void:
	var target := throttle * max_speed * slow
	speed = move_toward(speed, target, accel * delta)
	heading -= steer * turn_rate * delta
	position += forward() * speed * delta
	rotation.y = heading
	_bank = lerpf(_bank, -steer * 0.55, 1.0 - exp(-6.0 * delta))
	if model:
		model.rotation.z = _bank
