extends SceneTree
## The encounter box must not resize (the user, 2026-12-23: "The hologram should not resize"): from the moment it has
## unfolded until it starts to fold, the box, its glass (arch included), the speaker's stage and view and the view's
## camera keep exactly the same place and size, through the line typing, the choices coming in, a choice and its
## reply. Runs a trade, pirates, a patrol inspection, the dry-tank tow and a wreck in real time, logs the rects every
## frame and fails on any change. Also saves a still of each box with its choices in (<out>/<case>.png).
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x638 -s res://tools/box_steady_check.gd -- --out=<dir>

var out := "user://box_steady"
var main
var fails := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _fly() -> void:
	if main.state != Main.S.FLY:
		if main.state == Main.S.PORT:
			main.undock()
		else:
			main._resume()
	if main.has_meta("swap_view"):
		(main.get_meta("swap_view") as SwapView)._on_deny()
	await _frames(3)
	main.run.gold = 5000


func _rects(t: TalkBox) -> Array:
	var r := [t._frame.get_global_rect(), t._glass.get_global_rect(), t.stage.get_global_rect()]
	var bv = t._bust_view
	if bv != null and bv.visible:
		r.append(bv.get_global_rect())
		r.append(bv.cam.transform.origin)
	return r


func _same(a: Array, b: Array) -> bool:
	if a.size() != b.size():
		return false
	for i in a.size():
		if a[i] is Rect2:
			var p: Rect2 = a[i]
			var q: Rect2 = b[i]
			if p.position.distance_to(q.position) > 0.01 or p.size.distance_to(q.size) > 0.01:
				return false
		elif (a[i] as Vector3).distance_to(b[i]) > 0.0001:
			return false
	return true


## Opens one encounter, lets it run (typing, choices in), takes choice i, waits for its reply and the fold; every frame
## from unfolded to the fold starting must match the first.
func _case(label: String, f: Callable, i: int) -> void:
	await _fly()
	f.call()
	await _frames(1)
	var t: TalkBox = main.talk
	if t == null or not t.is_open():
		print("FAIL %s: no box" % label)
		fails += 1
		return
	var who: String = t._bust_view._kind if t._bust_view != null else ""
	var held := 0 # (models in the speaker's view: only the one speaking may be loaded)
	var first := []
	var frames := 0
	var moved := 0
	var chose := false
	var shot := false
	for n in 900:
		await process_frame
		if not t.visible or t._dir < 0:
			break
		if t._k < 1.0:
			continue
		if t._bust_view != null:
			held = maxi(held, t._bust_view.vp.get_child_count() - 1)
		var now := _rects(t)
		if first.is_empty():
			first = now
		elif not _same(first, now):
			moved += 1
			if moved <= 3:
				print("  %s moved at frame %d: %s -> %s" % [label, frames, first, now])
		frames += 1
		if not chose and t._opt_t >= 1.0:
			if not shot:
				shot = true
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png("%s/%s.png" % [out, label.replace(" ", "_")])
			chose = true
			t.choose(i)
	print("%s (%s): %d frames unfolded, %d moved, replied %s, box %s" % [label, who, frames, moved, chose, first[0] if not first.is_empty() else "-"])
	if held > 1:
		print("FAIL %s: %d speakers loaded at once" % [label, held])
		fails += 1
	if moved > 0 or frames == 0:
		fails += 1
	t.choose(0, true) # (whatever is left: closed)
	await _frames(3)


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(5)
	main.start_run()
	main.undock()
	main.traffic.enabled = false
	main.traffic.clear()
	await _frames(5)
	var tr := Node3D.new()
	main.add_child(tr)
	tr.position = Data.system_pos(1)
	main.run.cargo[2] = 5
	await _case("trade", func() -> void: main.meet_trader(tr), 1)
	await _case("pirates", func() -> void: main.meet_pirates([]), 0)
	var g := {}
	for gg in main.lanes.groups:
		if gg["kind"] == "patrol" and int(gg.get("fac", -1)) >= 0:
			g = gg
			break
	if not g.is_empty():
		await _case("patrol", func() -> void: main.meet_patrol(g, "stop"), 0)
	await _case("tow", func() -> void: main._offer_tow(), 1)
	var d := Node3D.new()
	main.add_child(d)
	d.position = main.ship.position
	main.derelicts.append(d)
	await _case("wreck", func() -> void: main._meet_wreck(d), 1)
	# each speaker with generated parts in turn (every one framed by its own size): the traders, their officers, the keeper
	for v in ["Vael", "Karst", "Nacre", "Ossuren"]:
		for i in main.run.traders.list.size(): # (a lane trader speaks for its own side)
			var side := int(main.run.traders.list[i].side)
			if side >= 0 and String(Data.FACTIONS[side].name) == v:
				await _case("trader " + v, func() -> void: main.meet_lane_trader(i, v), 1)
				break
		for gg in main.lanes.groups:
			var f := int(gg.get("fac", -1))
			if gg["kind"] == "patrol" and f >= 0 and String(Data.FACTIONS[f].name) == v:
				await _case("patrol " + v, func() -> void: main.meet_patrol(gg, "stop"), 0)
				break
	await _case("keeper", func() -> void: main.gates._hail(0, 100), 1)
	print("BOX STEADY fails ", fails)
	quit()
