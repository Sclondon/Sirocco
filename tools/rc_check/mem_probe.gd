extends SceneTree
## Release-check memory probe (see README.md beside it): the bot flies for 180 s of game time in a real window and
## Godot's own texture and video memory monitors are sampled; the peak is printed at the end. Run it in each build.
## "$G" --path . --audio-driver Dummy --fixed-fps 60 --position 400,1500 --resolution 390x844 -s res://tools/rc_check/mem_probe.gd </dev/null

const FRAMES := 60 * 180


func _initialize() -> void:
	_run()


func _mb(m: int) -> float:
	return snappedf(Performance.get_monitor(m) / 1048576.0, 0.1)


func _run() -> void:
	var main = load("res://main.tscn").instantiate()
	main.bot = true
	root.add_child(main)
	await process_frame
	main.start_run()
	var peak_tex := 0.0
	var peak_vid := 0.0
	var peak_at := 0
	var peak_state := -1
	for i in FRAMES:
		await process_frame
		if i % 20 == 0:
			var t := _mb(Performance.RENDER_TEXTURE_MEM_USED)
			var v := _mb(Performance.RENDER_VIDEO_MEM_USED)
			if t > peak_tex:
				peak_tex = t
				peak_at = i / 60
				peak_state = main.state
			peak_vid = maxf(peak_vid, v)
		if i % 1800 == 0:
			print("t=%ds tex=%.1f vid=%.1f buf=%.1f state=%d day=%.1f" % [i / 60, _mb(Performance.RENDER_TEXTURE_MEM_USED),
				_mb(Performance.RENDER_VIDEO_MEM_USED), _mb(Performance.RENDER_BUFFER_MEM_USED), main.state, main.run.day])
	print("PEAK texture %.1f MB at t=%ds (state %d), peak video %.1f MB, static %.1f MB" % [peak_tex, peak_at, peak_state, peak_vid,
		snappedf(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, 0.1)])
	quit()
