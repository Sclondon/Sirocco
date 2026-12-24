class_name Fight
extends Node
## A fight you can read on a phone (the coordinator's brief, 2026-12-23, after the user called the first robbery
## film "complete nonsense ... just driving in a circle shooting"): one target at a time, marked, kept in view, shot
## with forgiving aim; hostile ships drawn large, attacking in turns from ahead with a run-in and a break, never a
## swarm circling you; and being robbed played as one clear moment (Piracy runs that; Fight draws its beam).
## After the usual practice of chase-camera space shooters (Freelancer, Everspace, phone shooters): a locked target
## with a ring and an off-screen arrow, a target picked in a cone ahead of the ship, aim "magnetism" (shots lead and
## bend a little toward the target), a camera that frames you and the target. Numbers Claude's.
## Owned by Piracy (Lanes.piracy.fight). Hooks in Main: _fire_player (aim), _step_bullets (bend, hit size),
## _step_pirates (mark_for), _follow_cam (frame).

const K := 1.5 # hostile ships in a fight are drawn at least this times their model ...
const MIN_PX := 90.0 # ... and at least this long on screen (px), up to K_MAX: so the target reads on a phone
const K_MAX := 8.0
const GROW := 4.0 # how fast (a second) a ship grows to its fight size, and back
const PICK_CONE := 0.7 # a ship within this of the nose (rad) and PICK_REACH becomes the target by itself
const PICK_REACH := 320.0
const LOSE_REACH := 480.0 # a target further off than this is let go
const AIM_CONE := 0.8 # shots lead to the target when it is within this of the nose (rad)
const AIM_REACH := 320.0
const BEND := 1.6 # a shot of yours turns toward the target's lead point at most this fast (rad a second)
const TAP_PX := 56.0 # a tap this near a ship drawn on screen picks it
const STATION := 150.0 # waiting raiders hold this far ahead of you ...
const STATION_SIDE := 90.0 # ... and this far either side (more for the second and third)
const RUN_MAX := 6.0 # a run-in lasts at most this long
const BREAK_TIME := 2.5 # then it peels off to the side and back out ahead
const WAIT_MIN := 0.6 # the next raider waits at least this long before its run
const RUN_REACH := 170.0 # a raider on its run fires from this far ...
const RUN_EVERY := 0.9 # ... this often (a day-one band of two or three takes a still Drifter's shield in ~12-15 s)
const PITCH_DROP := 9.0 # the chase camera sits this much lower (degrees of pitch) in a fight
const HAND_ON := 1.5 # the next raider sets off this long before a run's time is up (or as it nears you)
const RUN_SPEED := 0.6 # ... and closes at this share of its top speed

var main: Main
var piracy: Piracy
var target: Node3D = null
var _lane_big: Node3D = null # the lane ship drawn large as the target (its meta fight_k)
var _tap_pin := false # the target was picked by a tap (kept while it lives and is near)
var _roles := {} # Pirate -> {state, t, side}
var _turn: Pirate = null # the raider on its run (one at a time)
var _last := {} # Node3D -> its place last frame (for a lane ship's speed)
var _tvel := Vector3.ZERO
var _frame_k := 0.0 # the camera's framing of the target, eased 0..1
var _yaw := 0.0
var _mark: _Mark
var _plea: _Plea
var _touch := {} # finger index -> {at, t}
var beam := {} # the thief's line of light while you are robbed: {from: Node3D, to: Vector3, a}


func _ready() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 1
	add_child(layer)
	_mark = _Mark.new()
	_mark.fight = self
	_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_mark)
	_plea = _Plea.new()
	_plea.fight = self
	var over := CanvasLayer.new() # (over the HUD's world labels: the user, "It can just cover the planets names")
	over.layer = 2
	add_child(over)
	over.add_child(_plea)


## Every ship you may fight: Main's hostile ships (not those leaving), your victims and a skirmish's warships.
func hostiles() -> Array:
	var out: Array = []
	for p: Pirate in main.pirates:
		if is_instance_valid(p) and not p.leaving:
			out.append(p)
	out.append_array(piracy.ships())
	if main.lanes.skirmish != null:
		out.append_array(main.lanes.skirmish.ships())
	return out


func _process(delta: float) -> void:
	if main == null or main.run == null or main.ship == null:
		return
	var flying := main.state == Main.S.FLY
	if flying:
		_pick()
		_grow(delta)
	if target != null and is_instance_valid(target):
		var was: Vector3 = _last.get(target, target.global_position)
		_tvel = (target.global_position - was) / maxf(delta, 0.001) if flying else Vector3.ZERO
		_last.clear()
		_last[target] = target.global_position
	var want := 1.0 if flying and target != null and is_instance_valid(target) else 0.0
	_frame_k = move_toward(_frame_k, want, delta * 1.5)
	_mark.queue_redraw()
	_plea.step(delta)


## The target: kept while it lives and is within LOSE_REACH; otherwise the hostile ship nearest the nose within
## PICK_CONE and PICK_REACH, else the raider on its run at you.
func _pick() -> void:
	var me := main.ship.position
	if target != null and (not is_instance_valid(target) or not target.is_inside_tree() or not target.visible \
			or target.global_position.distance_to(me) > LOSE_REACH \
			or (target is Pirate and (target as Pirate).leaving and not piracy.ships().has(target))):
		target = null
		_tap_pin = false
	if target != null and _tap_pin:
		return
	var f := main.ship.forward()
	var best: Node3D = null
	var best_a := PICK_CONE
	for n: Node3D in hostiles():
		var to := n.global_position - me
		to.y = 0.0
		if to.length() > PICK_REACH:
			continue
		var a := f.angle_to(to)
		if a < best_a:
			best_a = a
			best = n
	if best != null:
		target = best
	elif target == null and _turn != null and is_instance_valid(_turn) and _turn.position.distance_to(me) < PICK_REACH:
		target = _turn


## Hostile ships grow to K as they join the fight, and back as they leave it (their node's scale: the tow, hits and
## sizes read it).
func _grow(delta: float) -> void:
	var fighting := hostiles()
	for p: Pirate in main.pirates:
		if is_instance_valid(p):
			var k := fight_k(p) if fighting.has(p) else 1.0
			p.scale = Vector3.ONE * move_toward(p.scale.x, k, GROW * k * delta)
	var vs := {}
	for v in piracy.victims:
		if is_instance_valid(v.node):
			var n: Node3D = v.node
			vs[n] = true
			if n.has_meta("fight_k"): # (its size is set here now, from where it is drawn)
				n.remove_meta("fight_k")
			var k := fight_k(n)
			n.scale = Vector3.ONE * move_toward(n.scale.x, k, GROW * k * delta)
	# a lane ship marked but not yet shot: Lanes sizes it each frame, times its meta "fight_k" (eased here), so it is
	# drawn as large as a ship in the fight while marked within reach
	var ln: Node3D = target if target != null and is_instance_valid(target) and not target is Pirate and not vs.has(target) else null
	if _lane_big != null and is_instance_valid(_lane_big) and _lane_big != ln:
		_lane_big.remove_meta("fight_k")
	_lane_big = ln
	if ln != null:
		var cur := float(ln.get_meta("fight_k", 1.0))
		var base := ln.scale.x / cur
		var want := 1.0
		if base > 0.5 and ln.global_position.distance_to(main.ship.position) < LOSE_REACH:
			want = fight_k(ln) / base
		ln.set_meta("fight_k", move_toward(cur, want, GROW * want * delta))


## The size a ship in the fight is drawn at: K, or more so it is MIN_PX across on screen as drawn now (its box's
## corners projected), at most K_MAX. Measured on screen, not worked out from a factor.
func fight_k(n: Node3D) -> float:
	var r := screen_rect(n)
	if not r.has_area():
		return maxf(n.scale.x, K)
	return clampf(n.scale.x * MIN_PX / maxf(r.size.x, r.size.y), K, K_MAX)


## Where ship n is drawn on screen: the rect round its hull's box, corners projected (empty when behind the camera).
func screen_rect(n: Node3D) -> Rect2:
	var cam := main.cam
	if cam == null or cam.is_position_behind(n.global_position):
		return Rect2()
	var b := box_of(n)
	var r := Rect2()
	for k in 8:
		var q := n.global_transform * b.get_endpoint(k)
		if cam.is_position_behind(q):
			return Rect2()
		var sp := cam.unproject_position(q)
		r = Rect2(sp, Vector2.ZERO) if k == 0 else r.expand(sp)
	return r


## A ship's hull box in its own frame at node scale 1 (measured once, near, where its model is at true size).
func box_of(n: Node3D) -> AABB:
	if n.has_meta("fbox"):
		return n.get_meta("fbox")
	var box := AABB()
	var first := true
	var inv := n.global_transform.affine_inverse()
	var root: Node = (n as Pirate).model if n is Pirate and (n as Pirate).model != null else n # (the hull, not its engine glow)
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if not m.visible:
			continue
		var b := (inv * m.global_transform) * m.get_aabb()
		box = b if first else box.merge(b)
		first = false
	if first:
		box = AABB(Vector3(-2, -1, -4), Vector3(4, 2, 8))
	if n.global_position.distance_to(main.ship.position) < FarSize.NEAR * 0.8:
		n.set_meta("fbox", box)
	return box


## A ship's hull length at node scale 1.
func length_of(n: Node3D) -> float:
	var b := box_of(n)
	return clampf(maxf(b.size.x, b.size.z), 3.0, 60.0)


## Is a fight going on? A hostile ship or a victim within reach, or you being robbed. No box opens during one.
func in_fight() -> bool:
	if main == null:
		main = piracy.main if piracy != null else null
	if main == null or main.ship == null:
		return false
	if not piracy._down.is_empty() or not piracy.victims.is_empty():
		return true
	for n: Node3D in hostiles():
		if n.global_position.distance_to(main.ship.position) < LOSE_REACH:
			return true
	return false


## A tap on a ship drawn on screen makes it the target (any ship: a peaceful trader too, so you can choose to rob it).
func _input(event: InputEvent) -> void:
	if main == null or main.state != Main.S.FLY:
		return
	var at := Vector2.INF
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			_touch[t.index] = {"at": t.position, "t": Time.get_ticks_msec()}
			return
		var s: Dictionary = _touch.get(t.index, {})
		_touch.erase(t.index)
		if s.is_empty() or t.position.distance_to(s.at) > 14.0 or Time.get_ticks_msec() - int(s.t) > 300:
			return
		at = t.position
	elif event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT \
			and not (event as InputEventMouseButton).pressed and not DisplayServer.is_touchscreen_available():
		at = (event as InputEventMouseButton).position
	if at == Vector2.INF:
		return
	if main.hud != null and main.hud.console != null and at.y > main.hud.console.top():
		return
	if main.lanes.tow.card_at(at) >= 0:
		return # (a tap on your towed hand opens it)
	var n := ship_at(at)
	if n != null:
		target = n
		_tap_pin = true


## The ship drawn nearest screen point pt within TAP_PX (null if none): hostile ships, then lane ships near you.
func ship_at(pt: Vector2) -> Node3D:
	var cam := main.cam
	var best: Node3D = null
	var bd := TAP_PX
	var list: Array = hostiles()
	for g in main.lanes.groups:
		if not g["near"] or g.get("away", false):
			continue
		for m in g["members"]:
			var n: Node3D = m["node"]
			if n != null and n.visible and n.scale.x > 0.15:
				list.append(n)
	for n: Node3D in list:
		if cam.is_position_behind(n.global_position):
			continue
		var d := cam.unproject_position(n.global_position).distance_to(pt)
		if d < bd:
			bd = d
			best = n
	return best


## Where your shot from `from` at `speed` should go: led to the target when it is within AIM_CONE of the nose and
## AIM_REACH; Vector3.ZERO when there is no such target (shoot straight).
func aim(from: Vector3, speed: float) -> Vector3:
	if target == null or not is_instance_valid(target):
		return Vector3.ZERO
	var to := target.global_position - from
	to.y = 0.0
	if to.length() > AIM_REACH or main.ship.forward().angle_to(to) > AIM_CONE:
		return Vector3.ZERO
	return (_lead(from, speed) - from).normalized()


func _lead(from: Vector3, speed: float) -> Vector3:
	var p := target.global_position
	p.y = 0.0
	var v := _tvel
	v.y = 0.0
	var at := p
	for i in 2:
		var t := from.distance_to(at) / maxf(speed, 1.0)
		at = p + v * t
	return at


## Bends one of your shots (Main's bullet b) a little toward the target's lead point, at most BEND a second, while
## the target is ahead of the shot.
func bend(b: Dictionary, delta: float) -> void:
	if target == null or not is_instance_valid(target) or not b.get("aimed", false):
		return
	var n: Node3D = b.node
	var vel: Vector3 = b.vel
	var sp := vel.length()
	var want := _lead(n.position, sp) - n.position
	want.y = 0.0
	if want.length() < 1.0 or vel.angle_to(want) > 1.2:
		return
	var a := vel.signed_angle_to(want, Vector3.UP)
	var step := clampf(a, -BEND * delta, BEND * delta)
	b.vel = vel.rotated(Vector3.UP, step)
	n.look_at(n.position + (b.vel as Vector3))


## How far a hit on hostile ship p reaches (its drawn size grows with K).
static func hit_reach(p: Node3D) -> float:
	return 4.5 * maxf(1.0, p.scale.x)


# ---------------------------------------------------------------- raiders in turns

## What raider p goes for this frame: [place, its speed, may fire]. One at a time makes a run at you from ahead,
## firing, then breaks off to its side and back out ahead; the others hold their stations ahead and either side,
## where you can see them, and wait their turn.
func mark_for(p: Pirate, delta: float) -> Array:
	var me := main.ship.position
	var f := main.ship.forward()
	f.y = 0.0
	f = f.normalized()
	var r := Vector3(-f.z, 0.0, f.x)
	var vel := f * main.ship.speed
	if not _roles.has(p):
		var n := _roles.size()
		_roles[p] = {"state": "wait", "t": 0.0, "side": 1.0 if n % 2 == 0 else -1.0, "rank": n}
	for q in _roles.keys():
		if not is_instance_valid(q) or not main.pirates.has(q):
			_roles.erase(q)
	var ro: Dictionary = _roles[p]
	ro.t = float(ro.t) + delta
	if _turn == null or not is_instance_valid(_turn) or not _roles.has(_turn):
		_turn = null
		# the next: the waiting raider nearest its station, once it has waited a little
		var best_d := INF
		for q: Pirate in _roles.keys():
			var rq: Dictionary = _roles[q]
			if rq.state == "wait" and float(rq.t) > WAIT_MIN:
				var d := q.position.distance_to(_station(rq, me, f, r))
				if d < best_d:
					best_d = d
					_turn = q
		if _turn != null:
			_roles[_turn].state = "run"
			_roles[_turn].t = 0.0
			if not _roles[_turn].has("top"):
				_roles[_turn].top = _turn.max_speed
			_turn.max_speed = float(_roles[_turn].top) * RUN_SPEED # (a steady run-in you can see and answer)
	match String(ro.state):
		"run":
			var d := p.position.distance_to(me)
			if _turn == p and (d < p.gap * 2.2 or float(ro.t) > RUN_MAX - HAND_ON):
				_turn = null # (the next sets off before this one breaks, so its run joins on: no lull for your shield to refill in)
			if d < p.gap * 1.3 or float(ro.t) > RUN_MAX:
				ro.state = "break"
				ro.t = 0.0
				p.max_speed = float(ro.get("top", p.max_speed))
				if _turn == p:
					_turn = null
			return [me, vel, true]
		"break":
			if float(ro.t) > BREAK_TIME:
				ro.state = "wait"
				ro.t = 0.0
			return [me + r * float(ro.side) * 200.0 + f * STATION * 0.8, vel, false]
	return [_station(ro, me, f, r), vel, false]


## Does raider p fire this frame? Only on its run, within RUN_REACH, nose on you, every RUN_EVERY.
func fires(p: Pirate, delta: float) -> bool:
	var ro: Dictionary = _roles.get(p, {})
	if ro.is_empty():
		return false
	ro.cd = float(ro.get("cd", 0.0)) - delta
	if String(ro.state) != "run" or float(ro.cd) > 0.0:
		return false
	var to := main.ship.position - p.position
	to.y = 0.0
	if to.length() > RUN_REACH or p.forward().angle_to(to) > 0.7:
		return false
	ro.cd = RUN_EVERY
	return true


func _station(ro: Dictionary, me: Vector3, f: Vector3, r: Vector3) -> Vector3:
	var k := int(ro.get("rank", 0)) / 2
	return me + f * (STATION + 40.0 * k) + r * float(ro.side) * (STATION_SIDE + 70.0 * k)


func reset() -> void:
	if _lane_big != null and is_instance_valid(_lane_big):
		_lane_big.remove_meta("fight_k")
	_lane_big = null
	target = null
	_tap_pin = false
	_roles.clear()
	_turn = null
	beam = {}


# ---------------------------------------------------------------- the camera

## How the chase camera frames the fight: [back, yaw]. back: its distance times this (1 to ~1.3, the target
## further off draws it back further); yaw: turn the view toward the target by this (rad, at most ~0.3), so you and
## the target are both in view. Eased in and out (_frame_k), so the view never swings.
func frame() -> Vector2:
	if _frame_k <= 0.0 or target == null or not is_instance_valid(target):
		return Vector2(1.0, _yaw * _frame_k)
	var me := main.ship.position
	var to := target.global_position - me
	to.y = 0.0
	var f := main.ship.forward()
	f.y = 0.0
	var a := f.normalized().signed_angle_to(to, Vector3.UP)
	var want := clampf(a * 0.35, -0.3, 0.3)
	_yaw = move_toward(_yaw, want, get_process_delta_time() * 0.45) # (at most ~26 degrees a second)
	var far := clampf((to.length() - 60.0) / 220.0, 0.0, 1.0)
	return Vector2(1.0 + 0.3 * far * _frame_k, _yaw * _frame_k)


## How many degrees the chase camera looks down less in a fight (eased in with the framing): lower behind you.
func pitch_drop() -> float:
	return PITCH_DROP * _frame_k


# ---------------------------------------------------------------- the plea

## A ship says something (a robbed trader's plea): a small hologram card in its house's colour beside it on screen,
## following it, for life seconds; gone at once if the ship dies, leaves or is no longer drawn. Never touchable.
func say(n: Node3D, text: String, f: int, life: float) -> void:
	var col := Color(0.85, 0.8, 0.6) if f < 0 else FlightOverlay._metal(f)
	_plea.show_for(n, text, col, life)
	if Voice.me != null: # (spoken in its side's voice, as if typed: a39bb's Voice.say; -1 the plain trader)
		Voice.me.say(f, text, "", "pleading")


# ---------------------------------------------------------------- the mark

## The target's mark: a ring round it as drawn, its shield as an arc round the ring, and an arrow at the screen's
## edge (between the top bar and the desk) pointing to it when it is out of view. The thief's line of light.
class _Mark extends Control:
	var fight: Fight

	func _draw() -> void:
		if fight == null or fight.main == null or fight.main.cam == null:
			return
		var main := fight.main
		var cam := main.cam
		var top := 0.0
		if main.hud != null and main.hud.top_bar != null:
			top = main.hud.top_bar.get_global_rect().end.y
		var bottom: float = main.hud.console.top() if main.hud != null and main.hud.console != null else size.y
		if not fight.beam.is_empty() and is_instance_valid(fight.beam.from):
			var a := cam.unproject_position((fight.beam.from as Node3D).global_position)
			var b := cam.unproject_position(fight.beam.to)
			var k := float(fight.beam.a)
			draw_line(a, b, Color(1.0, 0.55, 0.25, 0.25 * k), 14.0, true)
			draw_line(a, b, Color(1.0, 0.75, 0.45, 0.7 * k), 5.0, true)
			draw_line(a, b, Color(1.0, 0.95, 0.85, 0.95 * k), 2.0, true)
		if main.state != Main.S.FLY:
			return
		var t := fight.target
		if t == null or not is_instance_valid(t):
			return
		var hostile := fight.hostiles().has(t)
		var col := Color(1.0, 0.42, 0.28) if hostile else Color(0.95, 0.85, 0.55)
		var p := t.global_position
		var behind := cam.is_position_behind(p)
		var s := cam.unproject_position(p)
		var on := not behind and s.x > 8.0 and s.x < size.x - 8.0 and s.y > top + 8.0 and s.y < bottom - 8.0
		if on:
			# the ring: a little bigger than the ship as drawn
			var sr := fight.screen_rect(t)
			if sr.has_area():
				s = sr.get_center()
			var rad := clampf(maxf(sr.size.x, sr.size.y) * 0.5, 12.0, 120.0) + 5.0 # (close round the hull as drawn)
			draw_arc(s, rad + 6.0, 0.0, TAU, 48, Color(col, 0.85), 2.0, true) # (the ring outside, the shield arc next to the hull)
			for q in 4: # four ticks
				var d := Vector2.RIGHT.rotated(q * PI * 0.5 + PI * 0.25)
				draw_line(s + d * (rad + 9.0), s + d * (rad + 15.0), Color(col, 0.9), 2.0, true)
			var sh := fight.shield_of(t)
			if sh.y > 0.0:
				var f := clampf(sh.x / sh.y, 0.0, 1.0)
				draw_arc(s, rad, -PI * 0.5, -PI * 0.5 + TAU, 48, Color(0.4, 0.75, 1.0, 0.25), 3.0, true)
				if f > 0.0:
					draw_arc(s, rad, -PI * 0.5, -PI * 0.5 + TAU * f, 48, Color(0.5, 0.85, 1.0, 0.95), 3.0, true)
			return
		# off screen: an arrow at the edge of the play band toward it
		var c := Vector2(size.x * 0.5, (top + bottom) * 0.5)
		var dir := (s - c) if not behind else (c - s)
		if dir.length() < 1.0:
			dir = Vector2.DOWN
		dir = dir.normalized()
		var half := Vector2(size.x * 0.5 - 26.0, (bottom - top) * 0.5 - 26.0)
		var k := minf(half.x / maxf(absf(dir.x), 0.001), half.y / maxf(absf(dir.y), 0.001))
		var at := c + dir * k
		var tip := at + dir * 14.0
		var n := Vector2(-dir.y, dir.x)
		draw_colored_polygon(PackedVector2Array([tip, at - dir * 6.0 + n * 12.0, at - dir * 6.0 - n * 12.0]), Color(col, 0.9))


## A ship's shield [now, most] (0, 0 when it has none to show).
func shield_of(n: Node3D) -> Vector2:
	for v in piracy.victims:
		if v.node == n:
			return Vector2(float(v.shield), float(v.shield_max))
	if n.has_meta("shield_max"):
		return Vector2(float(n.get_meta("shield")), float(n.get_meta("shield_max")))
	if n is Pirate:
		return Vector2((n as Pirate).hp, (n as Pirate).hp) # (untouched: whole)
	return Vector2.ZERO



## The plea card (Fight.say), projected by the ship that speaks (the user, 2026-12-23: "They should project it above
## their head"): a cone of light from its hull up through the target ring to a hologram card centred over it (the
## notice projector's look: holo_screen.gdshader, mode 0 the card, mode 1 the cone, drawn by TalkBox.draw_cone).
## It slides sideways only as far as it must to stay on screen, the cone leaning with it; near the top it goes as
## high as it may and the cone shortens; only with no room above at all it stands beside the ship (the side away
## from its towed cards first), then below. Opening: a light at the hull, the cone rises, the card unfolds up from
## its lower edge; closing the other way, back into the ship. Kept inside the play band and clear of the edge arrows.
## Text at 34 units (17 px on a 360-wide phone).
class _Plea extends Control:
	const FS := 34
	const PAD := 22.0 # (the words this far in from the glass's sides: a785's ornate frame)
	const H := 70.0
	const ARCH := 8.0 # the ornate frame (holo_screen shape 2, a785's settings for a 34-unit card): the arch's rise,
	const NOTCH := 8.0 # ... the scooped corners' radius (units), and the outer glow round the glass (px)
	const GLOW_PX := 8.0
	const OPEN := 0.55 # (seconds from nothing to the card open: light, cone, card)
	const SIDE := 50.0 # (clear of the arrows at the screen's sides: Markers' course arrow, the mark's own)
	const EDGE := 70.0 # (inside the play band's edges, where the off-screen arrows stand)
	const CONE := 46.0 # (the cone's length past the ring's ticks, room allowing)
	const CONE_MIN := 14.0 # (shorter than this above, it goes beside)
	var fight: Fight
	var node: Node3D
	var text := ""
	var col := Color.WHITE
	var life := 0.0
	var k := 0.0
	var _beam: Control
	var _glow: TextureRect
	var _card: Control
	var _words: Control # (its own control: the glass's shader must not draw the words)
	var _m: ShaderMaterial
	var _mb: ShaderMaterial
	var _at := Vector2.INF
	var _spot := ""
	var _from := Vector2.ZERO # the cone's source on the hull, and its half width
	var _from_half := 4.0
	var _to := Vector2.ZERO # the middle of the card's edge it meets, and that edge's half length
	var _to_half := 10.0

	func _init() -> void:
		mouse_filter = MOUSE_FILTER_IGNORE
		visible = false
		set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		var sh := preload("res://shaders/holo_screen.gdshader")
		_mb = ShaderMaterial.new()
		_mb.shader = sh
		_mb.set_shader_parameter(&"mode", 1.0)
		_mb.set_shader_parameter(&"tint", 0.2)
		_mb.set_shader_parameter(&"ray_lo", 0.3)
		_mb.set_shader_parameter(&"side", 0.55)
		_beam = Control.new()
		_beam.mouse_filter = MOUSE_FILTER_IGNORE
		_beam.material = _mb
		_beam.draw.connect(_draw_beam)
		add_child(_beam)
		_beam.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		_glow = TextureRect.new()
		_glow.mouse_filter = MOUSE_FILTER_IGNORE
		_glow.texture = load("res://assets/fx/glow.png")
		_glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_glow.stretch_mode = TextureRect.STRETCH_SCALE
		var add := CanvasItemMaterial.new()
		add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		_glow.material = add
		add_child(_glow)
		_m = ShaderMaterial.new()
		_m.shader = sh
		_m.set_shader_parameter(&"mode", 0.0)
		_m.set_shader_parameter(&"glass", 0.72)
		_m.set_shader_parameter(&"shape", 2.0)
		_m.set_shader_parameter(&"arch_w", 0.18)
		_m.set_shader_parameter(&"bright", 1.0)
		_card = Control.new()
		_card.mouse_filter = MOUSE_FILTER_IGNORE
		_card.material = _m
		_card.draw.connect(_draw_card)
		add_child(_card)
		_words = Control.new()
		_words.mouse_filter = MOUSE_FILTER_IGNORE
		_words.draw.connect(_draw_words)
		add_child(_words)

	func show_for(n: Node3D, t: String, c: Color, secs: float) -> void:
		node = n
		text = t
		col = c
		life = secs
		k = 0.0
		_at = Vector2.INF
		_spot = ""
		var w := Skins.font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FS).x + PAD * 2.0
		_card.size = Vector2(w, H)
		_words.size = _card.size
		visible = true

	func _gone() -> bool:
		if node == null or not is_instance_valid(node) or not node.is_inside_tree() or not node.visible:
			return true
		for v in fight.piracy.victims:
			if v.node == node:
				return false
		return true # (killed, or run off past sight)

	func step(delta: float) -> void:
		if not visible:
			return
		var cam: Camera3D = fight.main.cam
		var flying: bool = fight.main.state == Main.S.FLY
		if _gone() or cam == null:
			if k > 0.0 and life > 0.0 and Voice.me != null:
				Voice.me.stop() # (cut short with it)
			k = 0.0 # (at once: the ship that spoke is gone)
		else:
			life -= delta if flying else 0.0
			k = move_toward(k, 1.0 if life > 0.0 and flying else 0.0, delta / OPEN)
		if k <= 0.0 and (life <= 0.0 or _gone() or not flying):
			if life <= 0.0 or _gone():
				visible = false
				node = null
			_redraw()
			return
		# where the ship is drawn, and the ring round it (Fight._Mark: ring at rad + 6, ticks out to rad + 15)
		var vp := get_viewport_rect().size
		var top := 0.0
		if fight.main.hud != null and fight.main.hud.top_bar != null:
			top = fight.main.hud.top_bar.get_global_rect().end.y
		var bottom: float = fight.main.hud.console.top() if fight.main.hud != null and fight.main.hud.console != null else vp.y
		var c := Vector2(vp.x * 0.5, (top + bottom) * 0.5)
		var rad := 16.0
		if not cam.is_position_behind(node.global_position):
			c = cam.unproject_position(node.global_position)
			var sr: Rect2 = fight.screen_rect(node)
			if sr.has_area():
				c = sr.get_center()
				rad = clampf(maxf(sr.size.x, sr.size.y) * 0.5, 12.0, 120.0) + 5.0
		c = c.clamp(Vector2(EDGE, top + EDGE), Vector2(vp.x - EDGE, bottom - EDGE)) # (off screen: at the band's edge)
		var size := _card.size
		var ring := rad + 15.0 # (past the ticks)
		var lo_y := top + 8.0
		var hi_y := bottom - size.y - 8.0
		# above, centred, slid sideways onto the screen; as high as allowed, the cone shortening
		var up_y := maxf(c.y - ring - CONE - size.y, lo_y)
		var up_room := c.y - ring - (up_y + size.y) # (the cone's length past the ticks)
		var need := CONE_MIN + (10.0 if _spot != "up" and _spot != "" else 0.0) # (no hopping at the edge)
		var pick := ""
		if up_room >= need:
			pick = "up"
		else:
			var cards := _cards_rect(cam)
			var spots := {
				"r": Rect2(Vector2(c.x + ring + CONE_MIN, c.y - size.y * 0.5), size),
				"l": Rect2(Vector2(c.x - ring - CONE_MIN - size.x, c.y - size.y * 0.5), size),
				"down": Rect2(Vector2(c.x - size.x * 0.5, c.y + ring + CONE_MIN), size)}
			var away := "l" if cards.has_area() and cards.get_center().x > c.x else "r"
			var order := [away, "r" if away == "l" else "l", "down"]
			if _spot in spots:
				order.push_front(_spot)
			for o: String in order:
				if _ok(spots[o], cards, vp, top, bottom):
					pick = o
					break
			if pick == "":
				pick = "up" # (nowhere clear: above, as high as it goes)
		_spot = pick
		var want := Vector2(c.x - size.x * 0.5, up_y)
		match pick:
			"r": want = Vector2(c.x + ring + CONE_MIN, c.y - size.y * 0.5)
			"l": want = Vector2(c.x - ring - CONE_MIN - size.x, c.y - size.y * 0.5)
			"down": want = Vector2(c.x - size.x * 0.5, c.y + ring + CONE_MIN)
		want.x = clampf(want.x, SIDE, vp.x - size.x - SIDE)
		want.y = clampf(want.y, lo_y, hi_y)
		_at = want if _at == Vector2.INF else _at.lerp(want, minf(1.0, delta * 14.0))
		_card.position = _at
		_words.position = _at
		# the cone: from the hull's face toward the card to the middle of the card's near edge (its whole width)
		var cr := Rect2(_at, size)
		var dir := Vector2.UP
		match pick:
			"r":
				_to = Vector2(cr.position.x, cr.get_center().y)
				_to_half = size.y * 0.5 - NOTCH
				dir = Vector2.RIGHT
			"l":
				_to = Vector2(cr.end.x, cr.get_center().y)
				_to_half = size.y * 0.5 - NOTCH
				dir = Vector2.LEFT
			"down":
				_to = Vector2(cr.get_center().x, cr.position.y - ARCH)
				_to_half = size.x * 0.5 * 0.18 # (up into the arch's point)
				dir = Vector2.DOWN
			_:
				_to = Vector2(cr.get_center().x, cr.end.y) # (leaning with the card when it slid sideways)
				_to_half = size.x * 0.5 - NOTCH # (the glass's lower edge between the scoops)
		_from = c + dir * rad * 0.3
		_from_half = maxf(3.0, rad * 0.16)
		_redraw()

	func _redraw() -> void:
		var light := smoothstep(0.0, 0.3, k) * (1.0 - 0.5 * smoothstep(0.5, 1.0, k)) # (brightest as it starts)
		_glow.visible = light > 0.0
		if _glow.visible:
			var g := _from_half * 9.0
			_glow.size = Vector2(g, g)
			_glow.position = _from - _glow.size * 0.5
			_glow.modulate = Color(col.lightened(0.3), light)
		_beam.queue_redraw()
		_card.queue_redraw()
		_words.queue_redraw()

	## A place fits: inside the band and the sides, and off the ship's towed cards.
	func _ok(r: Rect2, cards: Rect2, vp: Vector2, top: float, bottom: float) -> bool:
		if r.position.x < SIDE or r.end.x > vp.x - SIDE or r.position.y < top + 8.0 or r.end.y > bottom - 8.0:
			return false
		return not (cards.has_area() and r.grow(6.0).intersects(cards))

	## Where the speaking ship's towed cards are drawn on screen (CardTow.line_of: last frame's line), each card's
	## half height round its point.
	func _cards_rect(cam: Camera3D) -> Rect2:
		var key = null
		for v in fight.piracy.victims:
			if v.node == node:
				key = v.get("key")
		if key == null or fight.main.lanes == null or fight.main.lanes.tow == null:
			return Rect2()
		var line: Dictionary = fight.main.lanes.tow.line_of(key)
		if line.is_empty():
			return Rect2()
		var h := float(line.get("h", 4.0))
		var r := Rect2()
		var first := true
		for p: Vector3 in line.pts:
			if cam.is_position_behind(p):
				continue
			var sp := cam.unproject_position(p)
			var half := absf(cam.unproject_position(p + cam.global_basis.y * h * 0.6).y - sp.y)
			var cr := Rect2(sp - Vector2(half * 0.6, half), Vector2(half * 1.2, half * 2.0))
			r = cr if first else r.merge(cr)
			first = false
		return r

	func _draw_beam() -> void:
		var e := smoothstep(0.15, 0.55, k)
		if e <= 0.0 or not visible:
			return
		_mb.set_shader_parameter(&"open", e)
		_mb.set_shader_parameter(&"col", col)
		TalkBox.draw_cone(_beam, _from, _from_half, _to, _to_half)

	func _draw_card() -> void:
		var e := smoothstep(0.5, 1.0, k)
		if e <= 0.0:
			return
		_m.set_shader_parameter(&"open", e)
		_m.set_shader_parameter(&"col", col)
		# the ornate frame: the rect grown by the glow each side and the arch on top (a785's settings), in px for the shader
		var zk := maxf(get_viewport().get_final_transform().x.x, 0.01) # (UI units to px)
		var g := GLOW_PX / zk
		var sz := _card.size + Vector2(2.0 * g, 2.0 * g + ARCH)
		var o := Vector2(-g, -g - ARCH)
		_m.set_shader_parameter(&"px", sz * zk)
		_m.set_shader_parameter(&"pad", GLOW_PX)
		_m.set_shader_parameter(&"arch", ARCH * zk)
		_m.set_shader_parameter(&"notch", NOTCH * zk)
		# up from its lower edge (the shader's own way), where the cone meets it
		var pts := PackedVector2Array([o, o + Vector2(sz.x, 0), o + sz, o + Vector2(0, sz.y)])
		var uvs := PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
		_card.draw_polygon(pts, PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE]), uvs)

	func _draw_words() -> void:
		var e := smoothstep(0.5, 1.0, k)
		if e > 0.6: # (the words come in as the glass finishes unfolding)
			var a := (e - 0.6) / 0.4
			_words.draw_string(Skins.font(), Vector2(PAD, _card.size.y * 0.5 + FS * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, FS, Color(col.lightened(0.25), a))
