extends SceneTree
## Drives the ship builder with fake touches, as a finger would (the coordinator's check, 2026-12-22): pick a body
## from the tray, scroll the tray, drag a part up onto a lit socket, tap a part off, pinch, undo; and counts the grey
## (no room) sockets on an example ship. Prints one line per step (PASS/FAIL) and saves stills.
##   "$G" --audio-driver Dummy --path . --position 400,1500 --resolution 390x844 -s res://shipyard/tools/touch_drive.gd -- --out=<dir>

var b: Node3D
var out_dir := "user://touch_drive"
var fails := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out_dir)
	b = load("res://shipyard/builder.tscn").instantiate()
	root.add_child(b)
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


## Viewport units (720 wide) to window pixels, where real touches arrive.
func _win(p: Vector2) -> Vector2:
	return root.get_final_transform() * p


func _touch(i: int, p: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i
	e.position = _win(p)
	e.pressed = down
	Input.parse_input_event(e)
	await _frames(2)


func _drag(i: int, from: Vector2, to: Vector2, steps := 8) -> void:
	var last := from
	for k in range(1, steps + 1):
		var p := from.lerp(to, float(k) / steps)
		var e := InputEventScreenDrag.new()
		e.index = i
		e.position = _win(p)
		e.relative = _win(p) - _win(last)
		last = p
		Input.parse_input_event(e)
		await _frames(1)
	await _frames(1)


func _tap(p: Vector2) -> void:
	await _touch(0, p, true)
	await _touch(0, p, false)


func _check(name: String, ok: bool, note: String) -> void:
	print("%s %-10s %s" % ["PASS" if ok else "FAIL", name, note])
	if not ok:
		fails += 1


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out_dir + "/" + name + ".png")


## Centre of a tray item in viewport units (after its scroll).
func _item_pos(part: String) -> Vector2:
	var t = b.tray
	for it in t.items:
		if it["part"] == part:
			var top: float = (t.size.y - t.CELL) * 0.5
			return t.get_global_transform_with_canvas() * Vector2(it["x"] - t.scroll + t.CELL * 0.5, top + t.CELL * 0.5)
	return Vector2(-1, -1)


func _scroll_to(part: String) -> void:
	# bring an item into the tray's view by sideways drags
	for k in 8:
		var p := _item_pos(part)
		var w: float = b.tray.size.x
		if p.x > 90 and p.x < w - 90:
			return
		var y: float = b.tray.get_global_rect().get_center().y
		var dx := clampf(w * 0.5 - p.x, -300.0, 300.0)
		await _touch(0, Vector2(w * 0.5, y), true)
		await _drag(0, Vector2(w * 0.5, y), Vector2(w * 0.5 + dx, y))
		await _touch(0, Vector2(w * 0.5 + dx, y), false)
		await _frames(20)


func _run() -> void:
	b.yaw = 35.0
	await _frames(10)
	while b.tray.items.is_empty():
		await _frames(5)
	await _frames(5)
	var plan = b.plan
	plan.nodes.clear() # start from nothing (the builder opens on an example)
	b.undo_stack.clear()
	b._rebuild()
	await _frames(3)
	# 1. tap the long body in the tray: it becomes the ship
	await _tap(_item_pos("dune_body"))
	await _frames(5)
	_check("body", plan.nodes.size() == 1, "parts %d after tapping a body" % plan.nodes.size())
	# 2. scroll the tray sideways
	var y: float = b.tray.get_global_rect().get_center().y
	var s0: float = b.tray.scroll
	await _touch(0, Vector2(600, y), true)
	await _drag(0, Vector2(600, y), Vector2(250, y))
	await _touch(0, Vector2(250, y), false)
	await _frames(30)
	_check("scroll", b.tray.scroll > s0 + 200.0, "tray scroll %.0f -> %.0f" % [s0, b.tray.scroll])
	# 3. drag an engine up out of the tray onto the lit socket at the body's stern
	await _scroll_to("imp_engine")
	var at := _item_pos("imp_engine")
	b.idle = -999.0
	await _touch(0, at, true)
	await _drag(0, at, at + Vector2(0, -120), 6)
	await _frames(3)
	var target := -1
	for i in b._marker_list.size():
		if b._marker_list[i]["room"]:
			target = i
	var n0: int = plan.nodes.size()
	if target >= 0:
		var mp: Vector2 = b.cam.unproject_position(b._marker_list[target]["pos"])
		var finger := mp + Vector2(0, 90)
		await _drag(0, at + Vector2(0, -120), finger, 10)
		await _shot("1_dragging")
		await _touch(0, finger, false)
	else:
		await _touch(0, at + Vector2(0, -120), false)
	await _frames(5)
	await _frames(3)
	_check("drag on", plan.nodes.size() == n0 + 1, "parts %d -> %d (the engine)" % [n0, plan.nodes.size()])
	await _shot("2_vanes_on")
	# 4. tap the engine off: find a spot on it
	b._select("")
	await _frames(3)
	var vane := -1
	for id in plan.nodes:
		if plan.nodes[id]["part"] == "imp_engine":
			vane = id
	var spot := Vector2(-1, -1)
	if vane >= 0:
		var vs: Vector2 = b.get_viewport().get_visible_rect().size
		for gy in range(300, int(vs.y) - 220, 12):
			for gx in range(20, int(vs.x) - 20, 12):
				if b._part_at(Vector2(gx, gy)) == vane:
					spot = Vector2(gx, gy)
					break
			if spot.x >= 0:
				break
	var n1: int = plan.nodes.size()
	if spot.x >= 0:
		await _tap(spot)
	await _frames(5)
	_check("tap off", plan.nodes.size() == n1 - 1, "parts %d -> %d (tapped at %s)" % [n1, plan.nodes.size(), spot])
	# 5. undo brings them back
	var undo_btn: Control = null
	for c in b.ui.get_children():
		if c is HBoxContainer:
			undo_btn = c.get_child(0)
			break
	await _tap(undo_btn.get_global_rect().get_center())
	await _frames(5)
	_check("undo", plan.nodes.size() == n1, "parts %d after undo (want %d)" % [plan.nodes.size(), n1])
	# 6. pinch apart: the camera comes closer
	var d0: float = b.dist
	var c := Vector2(360, 640)
	await _touch(0, c + Vector2(-60, -60), true)
	await _touch(1, c + Vector2(60, 60), true)
	for k in range(1, 9):
		var e0 := InputEventScreenDrag.new()
		e0.index = 0
		e0.position = _win(c + Vector2(-60, -60) * (1.0 + k * 0.25))
		Input.parse_input_event(e0)
		var e1 := InputEventScreenDrag.new()
		e1.index = 1
		e1.position = _win(c + Vector2(60, 60) * (1.0 + k * 0.25))
		Input.parse_input_event(e1)
		await _frames(1)
	await _touch(1, c + Vector2(180, 180), false)
	await _touch(0, c + Vector2(-180, -180), false)
	_check("pinch", b.dist < d0 * 0.7, "camera distance %.1f -> %.1f" % [d0, b.dist])
	await _shot("3_pinched")
	# 7. no room: on an example ship, sockets a part would not fit are grey and refuse a tap
	var greys := 0
	var tested := []
	var shown := false
	for ex in b.examples.size():
		b._load_example(ex)
		await _frames(2)
		for p in b.Parts.ORDER:
			b._select(p)
			var g := 0
			for m in b._marker_list:
				if not m["room"]:
					g += 1
			greys += g
			if g > 0:
				tested.append("%s+%s %d grey of %d" % [plan.ship_name, p, g, b._marker_list.size()])
			if g == 0 or shown:
				continue
			shown = true
			b.dist *= 1.0
			await _frames(10)
			await _shot("4_grey_sockets")
			# a tap right on a grey socket does nothing
			var gi := -1
			for i in b._marker_list.size():
				if not b._marker_list[i]["room"] and not b.cam.is_position_behind(b._marker_list[i]["pos"]):
					gi = i
			if gi >= 0:
				var n2: int = plan.nodes.size()
				var gp: Vector2 = b.cam.unproject_position(b._marker_list[gi]["pos"])
				b._tap(gp)
				await _frames(3)
				_check("grey tap", plan.nodes.size() == n2, "parts %d -> %d tapping a grey socket" % [n2, plan.nodes.size()])
		b._select("")
	print("INFO no room: %s" % ("; ".join(tested) if greys > 0 else "no grey sockets on the examples (the cut kit has only nose, tail and engine joints)"))
	print("TOUCH DONE fails %d" % fails)
	quit(1 if fails else 0)
