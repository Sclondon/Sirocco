extends SceneTree
## Scratch (look pass): the trade page with the 3D trade desk (TradeDesk) laid over it in place of the old tray,
## strip and tabs, a hand of 7. Pictures only: the old pieces are made see-through, not taken out.
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x638 -s res://tools/_desk_look.gd -- --out=<dir> [--fuel=0.6]

var out := "user://desk_look"
var fuel := 0.7
var main: Main
var port: PortUI
var ex: TradeExchange


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--fuel="):
			fuel = float(a.substr(7))
	DirAccess.make_dir_recursive_absolute(out)
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(30)
	main.start_run()
	main.traffic.enabled = false
	await _frames(150)
	port = main.hud.port
	ex = port._exchange
	TradeExchange._sets_shown = true
	ex.show_sets(false)
	var run := main.run
	var picks := [Cards.make(0, 7), Cards.make(2, 7), Cards.make(1, 4), Cards.make(1, 5), Cards.make(1, 6),
		Cards.make(3, 11), Cards.make(0, 2)]
	run.levels["hold"] = maxi(0, 7 - (run.capacity() - int(run.levels["hold"]) * RunState.HOLD_STEP) + 1)
	run.hand.assign(picks)
	run.hand_from = []
	for k in picks.size():
		run.hand_from.append([-1, -10.0, 0])
	run.fuel = run.fuel_max() * fuel
	run._sync()
	ex.clear()
	port.refresh()
	await _frames(60)
	var desk := TradeDesk.new()
	desk.main = main
	port.add_child(desk)
	port.move_child(desk, 1)
	desk.set_skin(port.skin)
	desk.set_page(0)
	desk.accept_lit(true)
	# the old pieces, see-through
	for c in [port._tabs, port._header, ex._tray, ex._lip, ex._sets_b, ex._sort_b, ex._clear_b, ex._ok_b]:
		if c != null:
			(c as CanvasItem).modulate.a = 0.0
			for ch in (c as Node).get_children():
				if ch is CanvasItem:
					(ch as CanvasItem).modulate.a = 0.0
	await _frames(4)
	var inv := desk.get_global_transform().affine_inverse()
	var vsz := root.get_visible_rect().size
	var zk := 1.0
	if vsz.x > vsz.y: # sideways: the tray behind the hold column, the foot at the right column's foot
		var hold := ex._hold.get_global_rect()
		var tr := Rect2(inv * hold.position, inv * hold.end - inv * hold.position)
		var hr := port._header.get_global_rect()
		var tb := port._tabs.get_global_rect()
		var fx0 := (inv * hr.position).x
		var fx1 := (inv * hr.end).x
		var fy1 := (inv * tb.end).y
		var fr := Rect2(fx0, fy1 - (fx1 - fx0) * 0.3, fx1 - fx0, (fx1 - fx0) * 0.3)
		desk.lay_wide(tr, fr)
		zk = port._body.scale.x
	else:
		desk.lay_portrait(0.0)
		var tt := (inv * ex._tray.get_global_rect().position).y
		desk.lay_portrait(maxf(0.0, desk.arch_y(2.0) - tt))
	var u: float = 100.0 * zk if vsz.x > vsz.y else 0.0
	desk.place(inv * ex._clear_b.get_global_rect().get_center(), inv * ex._ok_b.get_global_rect().get_center(), u)
	# the sets and sort keys' own marks, onto the desk's round keys
	for pair in [[ex._sets_b, "KeySets"], [ex._sort_b, "KeySort"]]:
		var b: Control = pair[0]
		for ch in b.get_children():
			if ch is Control:
				var holder := Control.new()
				holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
				desk.add_child(holder)
				ch.reparent(holder, false)
				(ch as Control).modulate.a = 1.0
				var s := 0.6 * desk._key_u(pair[1])
				holder.size = Vector2(s, s)
				holder.position = desk.symbol_at(pair[1]) - Vector2(s, s) * 0.5
				(ch as Control).set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await _frames(30)
	var vs := root.get_visible_rect().size
	print("DESK canvas %s lip_y %.0f (px %.0f) hand foot px %.0f" % [desk.size, desk.lip_y(),
		desk.lip_y() * DisplayServer.window_get_size().y / vs.y, ex._hold.get_global_rect().end.y * DisplayServer.window_get_size().y / vs.y])
	for k in ["KeyYard", "KeyTrade", "KeyShips"]:
		var o := desk.outline(k)
		var lo := Vector2(INF, INF)
		var hi := -lo
		for q in o:
			lo = lo.min(q)
			hi = hi.max(q)
		print("KEY %s %s" % [k, Rect2(lo, hi - lo)])
	await RenderingServer.frame_post_draw
	var s := DisplayServer.window_get_size()
	root.get_texture().get_image().save_png("%s/desk_%dx%d.png" % [out, s.x, s.y])
	print("SHOT ", s, " level ", desk.bubble._level, " fuel ", main.run.fuel / main.run.fuel_max())
	quit()
