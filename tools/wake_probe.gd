extends SceneTree
## Numbers for the fold wake ribbon (Galaxy.stir / _build_ribbon): drives the galaxy with a made-up ship path at a
## set frame rate (with hitches), straight, steering hard, and through the start and end of a fold, and after every
## frame reads the ribbon's vertices back and counts:
##   fold  - quads whose edge runs backward against the path (the strip folds over itself: saw teeth when added)
##   slide - how far a stretch of edge laid 0.3 s+ ago moved in the world since last frame (it should stay put)
##   pop   - the biggest frame-to-frame change of brightness at the same distance behind
## "$G" --headless --path . --audio-driver Dummy -s res://tools/wake_probe.gd

const SPEED := 320.0
const TURN := 1.23 # the Drifter carrier's turn rate (1.7 / 2.5^0.35)


func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	var g := Galaxy.new()
	root.add_child(g)
	await process_frame
	g.build()
	g.position.y = -25.0
	for fps in [60.0, 30.0, 20.0]:
		for case in ["straight", "turn", "s-turn", "start", "end"]:
			g.calm()
			_run(g, fps, case)
	quit()


func _run(g: Galaxy, fps: float, case: String) -> void:
	var pos := Vector3.ZERO
	var h := 0.0
	var speed := SPEED
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var t := 0.0
	var prev_edges: Array = []
	var prev_alpha := {}
	var folds := 0
	var worst_slide := 0.0
	var worst_pop := 0.0
	var worst_kink := 0.0
	var kink_at := ""
	var cost_us := 0
	var frames := 0
	var worst_fold_frame := -1
	while t < 6.0:
		var dt := 1.0 / fps
		if rng.randf() < 0.08:
			dt *= rng.randf_range(2.0, 4.0) # a hitch
		t += dt
		var steer := 0.0
		if case == "turn" and t > 2.0:
			steer = 1.0
		elif case == "s-turn" and t > 1.5:
			steer = 1.0 if fmod(t, 2.0) < 1.0 else -1.0
		if case == "start":
			speed = 40.0 if t < 2.0 else move_toward(speed, SPEED, 40.0 * 12.0 * dt) # Ship: accel x12 while boosted
		elif case == "end":
			speed = SPEED if t < 2.5 else move_toward(speed, 40.0, 28.0 * dt * 4.0)
		h -= steer * TURN * dt
		var fwd := Vector3(-sin(h), 0, -cos(h))
		pos += fwd * speed * dt
		var us := Time.get_ticks_usec()
		g.stir(pos, speed, dt, fwd)
		cost_us += Time.get_ticks_usec() - us
		frames += 1
		var m: Mesh = g._ribbon_mesh
		if m.get_surface_count() == 0:
			prev_edges = []
			continue
		var arr := m.surface_get_arrays(0)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
		var col: PackedColorArray = arr[Mesh.ARRAY_COLOR]
		# rows of Galaxy.RIBBON_COLS columns, newest first; the first and last columns are the edges
		var cols := Galaxy.RIBBON_COLS.size()
		var nq := v.size() / cols - 1
		var left: Array[Vector3] = []
		var right: Array[Vector3] = []
		var back: Array[float] = []
		var al: Array[float] = []
		for q in nq + 1:
			left.append(v[q * cols])
			right.append(v[q * cols + cols - 1])
			back.append(uv[q * cols].y)
			al.append(col[q * cols].a)
		# kink: the sharpest bend of an edge between two steps (saw teeth), where it shows
		for e in [left, right]:
			for k in range(1, nq):
				if al[k] < 0.05:
					continue
				var s0: Vector3 = e[k] - e[k - 1]
				var s1: Vector3 = e[k + 1] - e[k]
				s0.y = 0
				s1.y = 0
				if s0.length() > 4.0 and s1.length() > 4.0: # a corner on a step of a unit or two is a rounded tip, not a tooth
					var ang := rad_to_deg(s0.angle_to(s1))
					if ang > worst_kink:
						worst_kink = ang
						kink_at = "k %d of %d back %.0f steps %.1f %.1f alpha %.2f %s" % [k, nq, back[k], s0.length(), s1.length(), al[k], "L" if e == left else "R"]
		# fold: the edge's step against the middle line's step
		for k in nq:
			var mid0 := (left[k] + right[k]) * 0.5
			var mid1 := (left[k + 1] + right[k + 1]) * 0.5
			var along := mid1 - mid0
			along.y = 0
			for e in [left, right]:
				var step: Vector3 = e[k + 1] - e[k]
				step.y = 0
				if step.dot(along) < 0.0 and al[k] > 0.02:
					folds += 1
					if worst_fold_frame < 0:
						worst_fold_frame = frames
		# slide: points well behind (laid a while ago) against last frame's edges
		if not prev_edges.is_empty():
			for k in range(0, nq, 4):
				if back[k] < 150.0 or al[k] < 0.02:
					continue
				for side in 2:
					var p: Vector3 = (left if side == 0 else right)[k]
					var d := _dist_to(p, prev_edges[side])
					worst_slide = maxf(worst_slide, d)
		prev_edges = [left.duplicate(), right.duplicate()]
		# pop: brightness at the same distance behind (binned by 24) against last frame
		var now := {}
		for k in nq:
			now[int(back[k] / 24.0)] = al[k]
		for key in now:
			if prev_alpha.has(key):
				worst_pop = maxf(worst_pop, absf(now[key] - prev_alpha[key]))
		prev_alpha = now
	print("%2d fps %-8s frames %3d  folded quad-edges %5d (first at frame %d)  worst slide %6.1f  worst alpha jump %.2f  sharpest edge bend %.0f deg at %s  stir %.2f ms a frame" % [fps, case, frames, folds, worst_fold_frame, worst_slide, worst_pop, worst_kink, kink_at, cost_us / 1000.0 / frames])


## Distance on the plane from p to a polyline.
func _dist_to(p: Vector3, line: Array) -> float:
	var best := INF
	var a2 := Vector2(p.x, p.z)
	for i in line.size() - 1:
		var a: Vector3 = line[i]
		var b: Vector3 = line[i + 1]
		best = minf(best, Geometry2D.get_closest_point_to_segment(a2, Vector2(a.x, a.z), Vector2(b.x, b.z)).distance_to(a2))
	return best
