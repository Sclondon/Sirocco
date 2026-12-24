class_name Wing
extends Node3D
## The carrier's fighters (the user, 2026-12-21: "The ship(s) we fly should be large carriers, keep the models but we
## need concepts for smaller fighters that some ships can launch like the barge"). Hulls with a `bay` in Data.HULLS
## launch their wing from the console's launch key: the fighters drop out of the carrier's belly one after another,
## take places either side of it, go for any pirate near the carrier, and fly home and dock when recalled (the key
## again) or when the fight is over. A fighter shot down is lost; the port replaces it for Data.FIGHTER's cost
## (RunState.restock, on docking).
##
## Cheap on phones (Claude's picks): at most six, no physics, one steering rule for every mode (a velocity turned
## toward a wanted one at a set rate: "arrive" toward a place moving with the carrier, or full speed at a pirate),
## their shots are Main's ordinary bullets, and pirates' shots hit them by distance as they hit the carrier. They fly
## in 3D (so they follow the carrier over a planet too), kept off the body being orbited. During a fold, a dock, a
## tow or anything that leaves them far behind they are simply back aboard.

enum M { LAUNCH, ESCORT, ATTACK, HOME }

const ACCEL := 90.0
const HIT := 2.4 # a pirate's shot within this of a fighter hits it
const SEEK := 280.0 # fighters go for pirates within this of the carrier
const LOST := 700.0 # further than this from the carrier: back aboard at once

var main: Main
var out: Array[Dictionary] = [] # {node, glow, vel, hp, mode, k, t, cool, target}
var recalled := false
var _calm := 0.0
var _fought := false
var _last := Vector3.INF
var _going: Array[Dictionary] = [] # fighters going aboard: {node, t} (stowed: they fly into the bay, shrinking)
const STOW_TIME := 0.45
const GROW_TIME := 0.35 # out of the bay: grows from nothing over this


## Fighters the carrier could put out now (aboard, not lost).
func aboard() -> int:
	return main.run.wing - out.size() if main.run != null else 0


## Can the launch key do anything now: launch what is aboard, or recall what is out.
func usable() -> bool:
	if main.run == null or main.state != Main.S.FLY or Data.hull_bay(main.run.kind) <= 0:
		return false
	return out.size() > 0 or (aboard() > 0 and not main.fold.busy())


## The launch key: out if none are out (or they are already coming home), else home.
func toggle() -> void:
	if not usable():
		return
	if out.is_empty() or recalled:
		launch()
	else:
		recall()


func launch() -> void:
	recalled = false
	_fought = false
	for f in out:
		if f["mode"] == M.HOME:
			f["mode"] = M.ESCORT
	var n := aboard()
	for j in n:
		var k := _free_slot()
		var kind := Data.wing_kind(main.run.kind, k)
		var node := Models.fighter(kind)
		var glow := EngineGlow.new()
		node.add_child(glow)
		glow.setup(Data.FIGHTER_KINDS[kind]["engine"])
		add_child(node)
		node.hide()
		out.append({"node": node, "glow": glow, "vel": Vector3.ZERO, "hp": float(Data.FIGHTER["hp"]), "mode": M.LAUNCH,
			"k": k, "kind": kind, "t": -0.3 * j, "cool": 0.5, "target": null})


func recall() -> void:
	recalled = true
	for f in out:
		f["mode"] = M.HOME
		f["target"] = null


## Everything back aboard (a fold, a dock, a tow, the end of a run); nothing lost. Each flies into the bay and shrinks
## to nothing over STOW_TIME (no pop; the user, 2026-12-22: ships "should instead just shrink"); now: freed at once.
func stow(now := false) -> void:
	_last = Vector3.INF
	for f in out:
		var n: Node3D = f["node"]
		if now or not n.visible:
			n.queue_free()
		else:
			_going.append({"node": n, "t": 0.0, "s0": n.scale.x, "k": f["k"]})
	out.clear()
	recalled = false
	_fought = false


func _free_slot() -> int:
	var used := {}
	for f in out:
		used[int(f["k"])] = true
	var k := 0
	while used.has(k):
		k += 1
	return k


# ---------------------------------------------------------------- places on the carrier

func _len() -> float:
	return main.ship_half().z * 2.0


## The bay fighter k uses: one of the hull's own ("bays" in its Data row, down both sides in turn), or low in the carrier's
## middle, a little aft (from its model's box).
func _bay(k := 0) -> Vector3:
	var s := main.ship
	var own: Array = Data.HULLS[main.run.kind].get("bays", []) if main.run != null else []
	if not own.is_empty():
		var b: Vector3 = own[(k / 2) % own.size()]
		return s.global_transform * (Vector3(b.x * (-1.0 if k % 2 == 0 else 1.0), b.y, b.z) * Data.CARRIER_SCALE)
	return s.global_transform * Vector3(0.0, -main.ship_half().y * 0.85, _len() * 0.15)


## Fighter k's place beside the carrier: alternating sides, rows further out and back.
func _slot(k: int) -> Vector3:
	var s := main.ship
	var side := -1.0 if k % 2 == 0 else 1.0
	var row := float(k / 2)
	return s.global_transform * Vector3(side * (main.ship_half().x * 2.0 + 7.0 + row * 7.0), 3.0 + row * 2.0, _len() * 0.1 + row * 9.0)


## How the carrier is really moving (measured, so a carrier held against a planet or a gate wall counts as still).
func _carrier_vel(delta: float) -> Vector3:
	var p := main.ship.position
	var v := (p - _last) / maxf(delta, 0.001) if _last != Vector3.INF else main.ship.forward() * main.ship.speed
	_last = p
	return v if v.length() < 150.0 else main.ship.forward() * main.ship.speed # (a jump through a gate)


func _up() -> Vector3:
	return main.ship.up if main.ship.sphere else Vector3.UP


# ---------------------------------------------------------------- each frame (Main._fly)

func step(delta: float) -> void:
	if out.is_empty():
		_last = Vector3.INF
		return
	if main.fold.busy():
		stow()
		return
	var cv := _carrier_vel(delta)
	var cpos := main.ship.position
	var pirate_near := _nearest_pirate(cpos, SEEK) != null
	if pirate_near:
		_fought = true
		_calm = 0.0
	elif _fought and not recalled:
		_calm += delta
		if _calm > 2.0: # the fight is over: home
			recall()
	var top := float(Data.FIGHTER["speed"])
	for i in range(out.size() - 1, -1, -1):
		var f: Dictionary = out[i]
		var node: Node3D = f["node"]
		f["t"] = float(f["t"]) + delta
		if float(f["t"]) < 0.0:
			continue
		if f["mode"] == M.LAUNCH and not node.visible:
			# out of the bay: dropped under the carrier and thrown off to its side
			node.position = _bay(int(f["k"]))
			var side := -1.0 if int(f["k"]) % 2 == 0 else 1.0
			f["vel"] = cv + main.ship.right() * side * 22.0 - _up() * 6.0 + main.ship.forward() * 10.0
			node.show()
		var pos := node.position
		# drawn size: grows out of the bay, shrinks with distance like every other ship (FarSize), and into the bay
		# coming home
		var s := FarSize.model_k(pos.distance_to(cpos))
		if f["mode"] == M.LAUNCH:
			s *= smoothstep(0.0, GROW_TIME, float(f["t"]))
		elif f["mode"] == M.HOME:
			var r := maxf(3.0, _len() * 0.12)
			s *= smoothstep(r, r * 4.0, pos.distance_to(_bay(int(f["k"]))))
		node.scale = Vector3.ONE * maxf(s * float(Data.FIGHTER["scale"]), 0.001)
		if pos.distance_to(cpos) > LOST:
			node.queue_free()
			out.remove_at(i)
			continue
		var want := Vector3.ZERO
		match f["mode"]:
			M.LAUNCH:
				want = f["vel"]
				if float(f["t"]) > 0.7:
					f["mode"] = M.ESCORT
			M.ESCORT:
				if not recalled and pirate_near:
					f["mode"] = M.ATTACK
				want = _arrive(pos, _slot(int(f["k"])), cv, top * 1.3)
			M.ATTACK:
				var held: Variant = f["target"]
				var p: Pirate = held if is_instance_valid(held) else null # (a pirate shot down is freed)
				if p == null or p.leaving or p.position.distance_to(cpos) > SEEK * 1.3:
					p = _nearest_pirate(pos, SEEK * 1.5)
					f["target"] = p
				if p == null:
					f["mode"] = M.ESCORT
					want = _arrive(pos, _slot(int(f["k"])), cv, top * 1.3)
				else:
					want = _attack(f, p, pos, top, delta)
			M.HOME:
				var bay := _bay(int(f["k"]))
				if pos.distance_to(bay) < maxf(3.0, _len() * 0.12):
					node.queue_free()
					out.remove_at(i)
					continue
				want = _arrive(pos, bay, cv, top * 1.4)
		_steer(f, want, delta)
		node.position = pos + (f["vel"] as Vector3) * delta
		_keep_off_body(node)
		var v: Vector3 = f["vel"]
		if v.length() > 0.5 and absf(v.normalized().dot(_up())) < 0.98:
			node.look_at(node.position + v, _up())
		(f["glow"] as EngineGlow).power = clampf(v.length() / top, 0.2, 1.2)
	if out.is_empty():
		recalled = false
		_fought = false


## Stowed fighters: into the bay, shrinking to nothing, then freed (every frame, in flight or not).
func _process(delta: float) -> void:
	if _going.is_empty() or main == null or main.ship == null:
		return
	for i in range(_going.size() - 1, -1, -1):
		var o: Dictionary = _going[i]
		var n: Node3D = o["node"]
		o["t"] = float(o["t"]) + delta
		var u := clampf(float(o["t"]) / STOW_TIME, 0.0, 1.0)
		n.position = n.position.lerp(_bay(int(o["k"])), 1.0 - exp(-delta * 8.0))
		n.scale = Vector3.ONE * maxf(float(o["s0"]) * (1.0 - u * u), 0.001)
		if u >= 1.0:
			n.queue_free()
			_going.remove_at(i)


## A velocity that brings a fighter to a place moving with velocity v, slowing as it gets there.
func _arrive(pos: Vector3, at: Vector3, v: Vector3, cap: float) -> Vector3:
	return (v + (at - pos) * 1.6).limit_length(cap)


## Goes for a pirate: at it at full speed, leading it; breaks away when too close and comes round again; fires
## when lined up.
func _attack(f: Dictionary, p: Pirate, pos: Vector3, top: float, delta: float) -> Vector3:
	var to := p.position - pos
	var dist := to.length()
	var lead := p.position + p.forward() * p.speed * clampf(dist / 170.0, 0.0, 1.0)
	f["cool"] = float(f["cool"]) - delta
	var dir: Vector3 = (f["vel"] as Vector3).normalized() if (f["vel"] as Vector3).length() > 0.1 else main.ship.forward()
	var aim := (lead - pos).normalized()
	if dist < 110.0 and dir.angle_to(aim) < 0.3 and float(f["cool"]) <= 0.0:
		f["cool"] = float(Data.FIGHTER["fire"]) * randf_range(0.85, 1.2)
		main.wing_fire(pos + dir * 1.5, aim, float(Data.FIGHTER["guns"]))
	if dist < 14.0:
		return (pos - p.position).normalized() * top
	return aim * top


## Turns the fighter's velocity toward the wanted one at its turn rate, and its speed at ACCEL.
func _steer(f: Dictionary, want: Vector3, delta: float) -> void:
	var v: Vector3 = f["vel"]
	var spd := v.length()
	var dir := v / spd if spd > 0.1 else main.ship.forward()
	var wl := want.length()
	if wl > 0.1 and not main.ship.sphere: # round anything solid in the way (over a planet, _keep_off_body)
		var flat := Solids.steer((f["node"] as Node3D).position, want, spd, 6.0)
		want = Vector3(flat.x * wl, want.y, flat.z * wl)
		wl = want.length()
	if wl > 0.1:
		var wd := want / wl
		var ang := dir.angle_to(wd)
		if ang > 0.0001:
			var axis := dir.cross(wd)
			if axis.length() < 0.0001:
				axis = _up()
			dir = dir.rotated(axis.normalized(), minf(ang, float(Data.FIGHTER["turn"]) * delta)).normalized()
	spd = move_toward(spd, wl, ACCEL * delta)
	f["vel"] = dir * spd


## Over a planet or star the carrier rides: keep the fighter clear of its surface.
func _keep_off_body(n: Node3D) -> void:
	if main.ship.sphere and main._ride >= 0:
		var c := main.body_pos(main._ride)
		var r := main.body_radius(main._ride) + 2.0
		var d := n.position - c
		if d.length() < r:
			n.position = c + d.normalized() * r


func _nearest_pirate(from: Vector3, reach: float) -> Pirate:
	var best: Pirate = null
	var bd := reach
	for p in main.pirates:
		if p.leaving:
			continue
		var d := p.position.distance_to(from)
		if d < bd:
			bd = d
			best = p
	return best


## The fighter nearest p within reach (a pirate looking for something closer than the carrier to shoot), or {}.
func nearest(p: Vector3, reach: float) -> Dictionary:
	var best := {}
	var bd := reach
	for f in out:
		var n: Node3D = f["node"]
		if not n.visible:
			continue
		var d := n.position.distance_to(p)
		if d < bd:
			bd = d
			best = f
	return best


## A pirate's shot at pos: hits a fighter within HIT. True if it hit one (it may be lost).
func hit(pos: Vector3, dmg: float) -> bool:
	for i in out.size():
		var f: Dictionary = out[i]
		var n: Node3D = f["node"]
		if n.visible and n.position.distance_to(pos) < HIT:
			f["hp"] = float(f["hp"]) - dmg
			if float(f["hp"]) <= 0.0:
				main.fighter_lost(n.position)
				n.queue_free()
				out.remove_at(i)
			return true
	return false
