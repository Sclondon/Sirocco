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
var boost := 1.0 # the fold drive multiplies the top speed (scripts/fold_drive.gd)
var glow_extra := 0.0 # added to the engine glow (the fold drive charging)
var cooldown := 0.0
var model: Node3D
var glow: EngineGlow
var _bank := 0.0


## m: the hull's model; engine: its glow row (Data.engine_for).
func setup(m: Node3D, engine: Dictionary = {}) -> void:
	if model != null:
		model.queue_free()
	model = m
	add_child(m)
	glow = EngineGlow.new()
	m.add_child(glow)
	glow.setup(engine)


func forward() -> Vector3:
	return Vector3(-sin(heading), 0.0, -cos(heading))


func right() -> Vector3:
	return Vector3(cos(heading), 0.0, -sin(heading))


func step(delta: float) -> void:
	var target := throttle * max_speed * slow * boost
	# the fold drive's speed comes and goes fast; ordinary flight eases as before
	speed = move_toward(speed, target, accel * delta * (1.0 if boost <= 1.0 and speed <= max_speed else 12.0))
	heading -= steer * turn_rate * delta
	position += forward() * speed * delta
	rotation.y = heading
	_bank = lerpf(_bank, -steer * 0.55, 1.0 - exp(-6.0 * delta))
	if model:
		model.rotation.z = _bank
	if glow:
		glow.power = speed / maxf(max_speed, 1.0) + glow_extra
