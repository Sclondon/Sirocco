extends SceneTree
## Times TradeDesk's build: new(), each build_step phase (budget 1 us, so one phase a call), and its first frames.
## Then a second desk stepped at 4000 us a frame, to count the frames and the worst step.

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var host := Control.new()
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(host)
	for pass_i in 3:
		var t := Time.get_ticks_usec()
		var d := TradeDesk.new()
		print("STEP new %.2f ms" % ((Time.get_ticks_usec() - t) / 1000.0))
		host.add_child(d)
		d.visible = false
		var worst := 0.0
		var n := 0
		while true:
			t = Time.get_ticks_usec()
			var done := d.build_step(4000 if pass_i == 2 else 1)
			var ms := (Time.get_ticks_usec() - t) / 1000.0
			worst = maxf(worst, ms)
			if true:
				print("STEP phase %d %.2f ms" % [n, ms])
			n += 1
			await process_frame
			if done:
				break
		print("STEP pass %d: %d steps, worst %.2f ms" % [pass_i, n, worst])
		d.visible = true
		d.lay_portrait(0.0)
		for f in 4:
			t = Time.get_ticks_usec()
			await process_frame
			print("STEP shown frame %d %.2f ms" % [f, (Time.get_ticks_usec() - t) / 1000.0])
		d.queue_free()
		await process_frame
	quit()
