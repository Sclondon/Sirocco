class_name Markers
extends Control
## Over the flight view. A name is shown only on what the ship is pointed at (the user, 2026-12-20: "they should
## only be labeled when looking at them not a bunch of arrows everywhere"): of the planets in the system the ship
## is in, the course planet and the other systems (by star), the one nearest the ship's heading within AIM_CONE,
## with its days away. Steering is aiming, so this works the same with touch and keys.
## Always shown: a small ring on the course target (one arrow at the screen edge when it is off screen, so the way
## stays findable), red rings on pirates, a blue ring on a wreck to salvage (with an edge arrow, as it must be
## flown to). No other arrows.

const AIM_CONE := deg_to_rad(12.0) # how far off the heading something may be and still be named

var main: Main


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	if is_visible_in_tree():
		queue_redraw()


func _draw() -> void:
	if main == null or main.cam == null or main.run == null:
		return
	var font := Fonts.text() # (figures; the look-at name in Fonts.display())
	var cam := main.cam
	var from := main.ship.position
	var fwd := main.ship.forward()
	var speed := maxf(main.run.max_speed(), 1.0)
	var here := Data.system_at(from)
	var course_sys := Data.planet_system(main.course) if main.course >= 0 else -1
	# what is pointed at: the smallest angle off the heading, within the cone
	var best_angle := AIM_CONE
	var best_text := ""
	var best_pos := Vector3.ZERO
	var best_col := Color.WHITE
	for i in main.planets.size():
		if i != main.course and Data.planet_system(i) != here:
			continue
		if i == main.orbit_planet: # the planet under the ship is not a label
			continue
		var a := _angle_off(from, fwd, Data.planet_pos(i))
		if a < best_angle:
			best_angle = a
			var k := main.planet_scale(i)
			var dist := maxf(0.0, from.distance_to(Data.planet_pos(i)) - Data.planet_radius(i))
			best_text = "%s  %dd" % [Data.planet_name(i), ceili(dist / speed / Main.DAY_SECONDS)]
			best_pos = main.planets[i].position + Vector3(0, Data.planet_radius(i) * k * 1.1, 0)
			best_col = Color(1.0, 0.85, 0.45) if i == main.course else Color(1.0, 0.9, 0.8)
	for s in Data.SYSTEMS.size():
		if s == here:
			continue
		var pos := Data.system_pos(s)
		var a := _angle_off(from, fwd, pos)
		# the course planet's own label wins over its system's when both are in the cone
		if a < best_angle and not (s == course_sys and best_text != "" and best_pos.distance_to(pos) < Data.system_reach(s)):
			best_angle = a
			var dist := maxf(0.0, from.distance_to(pos) - Data.system_reach(s) * 0.6)
			best_text = "%s  %dd" % [Data.system_name(s), ceili(dist / speed / Main.DAY_SECONDS)]
			best_pos = pos + Vector3(0, Data.star_radius(s) * main.star_scale(s) * 1.2, 0)
			best_col = Data.SYSTEMS[s]["col"]
	# the Wheel gates, named by the system each leads to, and their toll under the name (scripts/gates.gd)
	var toll := 0
	var toll_ok := true
	if main.gates != null:
		for i in main.gates.gates.size():
			if not main.gates.here(i):
				continue
			var g: Dictionary = main.gates.gates[i]
			var gp: Vector3 = g["pos"]
			var a := _angle_off(from, fwd, gp)
			if a < best_angle:
				best_angle = a
				var dist := maxf(0.0, from.distance_to(gp) - Gates.HALF)
				best_text = "» %s  %dd" % [main.gates.dest_name(i), ceili(dist / speed / Main.DAY_SECONDS)]
				best_pos = gp + Vector3(0, Gates.OUTER * float(g["k"]) * 1.3, 0)
				best_col = Gates.COL.lightened(0.35)
				toll = main.gates.toll(i)
				toll_ok = not main.gates.is_shut(i)

	# the destinations between the systems: Sgr A*, nebulae, the pulsar, comets (scripts/wonders.gd)
	if main.wonders != null:
		for k in main.wonders.count():
			var wp := main.wonders.pos(k)
			var a := _angle_off(from, fwd, wp)
			if a < best_angle:
				best_angle = a
				var dist := maxf(0.0, from.distance_to(wp) - 60.0)
				best_text = "%s  %dd" % [main.wonders.wonder_name(k), ceili(dist / speed / Main.DAY_SECONDS)]
				best_pos = wp + Vector3(0, 60.0 * main.wonders.scales[k] + 10.0, 0)
				best_col = main.wonders.color(k).lightened(0.3)
				toll = 0

	var sos := MapUI.distress_course(main) if main.course_via.is_empty() else {}
	if not sos.is_empty(): # a distress signal: its beacon, and the arrow in its colour
		var lk := clampf(float(sos.get("left", 0.0)) / maxf(float(sos.get("life", 1.0)), 0.01), 0.0, 1.0)
		_mark(cam, sos["pos"], MapUI.DISTRESS, 16.0, true, lk)
	elif main.has_course() and (main.course < 0 or main.course >= main.planets.size() or not main.course_via.is_empty()):
		# a gate mouth on the way, or a place that is not a planet (a destination, a station)
		_mark(cam, main.course_point(), Color(1.0, 0.85, 0.45), 9.0, true)
	elif main.course >= 0:
		var k := main.planet_scale(main.course)
		_mark(cam, main.planets[main.course].position + Vector3(0, Data.planet_radius(main.course) * k * 1.1, 0), Color(1.0, 0.85, 0.45), 9.0, true)
	var tgt = main.lanes.piracy.fight.target if main.lanes != null and main.lanes.piracy != null and main.lanes.piracy.fight != null else null
	for p in main.pirates:
		if p == tgt:
			continue # (Fight draws the target's own mark: ring, shield arc, edge arrow)
		_mark(cam, p.position, Color(1.0, 0.3, 0.2), 18.0, false)
	for d in main.derelicts:
		_mark(cam, d.position, Color(0.4, 0.8, 1.0), 18.0, true)
	# the band with your stolen hand (Piracy.stolen), while it can be caught: a red ring, an arrow at the edge
	var pir = main.lanes.piracy if main.lanes != null else null
	if pir != null and not (pir.stolen as Dictionary).is_empty():
		var sh = pir.stolen.ship
		var at: Vector3 = (sh as Node3D).position if sh != null and is_instance_valid(sh) else pir.stolen_at()
		if at != Vector3.INF:
			_mark(cam, at, Color(1.0, 0.25, 0.2), 22.0, true)
	if best_text != "" and not cam.is_position_behind(best_pos):
		var sp := cam.unproject_position(best_pos)
		draw_string_outline(Fonts.display(), sp + Vector2(-200, -14), best_text, HORIZONTAL_ALIGNMENT_CENTER, 400, Fonts.dsize(30), 6, Color(0, 0, 0, 0.7))
		draw_string(Fonts.display(), sp + Vector2(-200, -14), best_text, HORIZONTAL_ALIGNMENT_CENTER, 400, Fonts.dsize(30), best_col)
		if toll > 0: # a coin and the toll; red while the mouth is shut to you
			var tc := Icon.GOLD if toll_ok else Color(1.0, 0.4, 0.32)
			var ts := "%d" % toll
			var tw := font.get_string_size(ts, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
			var at := sp + Vector2(-(tw + 24.0) * 0.5, 12.0)
			draw_circle(at + Vector2(9, 0), 10.0, Color(0, 0, 0, 0.7))
			Icon.draw_coin(self, at + Vector2(9, 0), 8.0, Icon.coin_mod(tc))
			draw_string_outline(font, at + Vector2(24, 9), ts, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, 6, Color(0, 0, 0, 0.7))
			draw_string(font, at + Vector2(24, 9), ts, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, tc)


## Angle between the ship's heading and the way to pos, on the plane.
func _angle_off(from: Vector3, fwd: Vector3, pos: Vector3) -> float:
	var to := Vector2(pos.x - from.x, pos.z - from.z)
	if to.length() < 1.0:
		return PI
	return absf(Vector2(fwd.x, fwd.z).angle_to(to))


## A ring where pos is on screen; with edge_arrow, an arrow at the edge pointing the way when it is not.
## With beacon (a distress signal's life share, 0..1) the ring is its beacon (MapUI.draw_beacon).
func _mark(cam: Camera3D, pos: Vector3, c: Color, r: float, edge_arrow: bool, beacon := -1.0) -> void:
	var rect := get_rect()
	var inset := rect.grow(-48.0)
	var top_pad := 120.0
	var bottom_pad := 380.0 if rect.size.y > rect.size.x else 120.0 # keep clear of the controls
	inset.position.y += top_pad
	inset.size.y -= top_pad + bottom_pad
	var behind := cam.is_position_behind(pos)
	var sp := cam.unproject_position(pos)
	if not behind and inset.has_point(sp):
		if beacon >= 0.0:
			MapUI.draw_beacon(self, sp, r, beacon)
		else:
			draw_arc(sp, r, 0.0, TAU, 24, c, 3.0, true)
		return
	if not edge_arrow:
		return
	# off screen: an arrow on the edge pointing the way, seen from above (ahead is up)
	var local := cam.global_transform.affine_inverse() * pos
	var dir := Vector2(local.x, local.z)
	if dir.length() < 0.001:
		dir = Vector2(0, -1)
	dir = dir.normalized()
	var center := inset.get_center()
	var half := inset.size * 0.5
	var t := minf(half.x / maxf(absf(dir.x), 0.001), half.y / maxf(absf(dir.y), 0.001))
	var at := center + dir * t
	var s := 20.0
	var side := Vector2(-dir.y, dir.x)
	draw_colored_polygon(PackedVector2Array([at + dir * s, at - dir * s * 0.6 + side * s * 0.8, at - dir * s * 0.6 - side * s * 0.8]), c)
