class_name ControlState
extends RefCounted
## What one flight control is asking for, read by Main: the stick (value, x right and y up, each -1..1), the throttle
## (lever, 0..1, stays where it is left) or the fire button (held). The console (scripts/ui/console.gd) sets these
## from touches; Main, the bot and the picture tools may set them too. Same names as the retired TouchPad, so Main's
## `hud.stick.value`, `hud.lever.lever` and `hud.fire_btn.held` read as before.

var value := Vector2.ZERO
var lever := 0.0
var held := false


func set_lever(v: float) -> void:
	lever = clampf(v, 0.0, 1.0)


func release() -> void:
	value = Vector2.ZERO
	held = false
