extends SceneTree
## What the moving leave plate costs: in orbit after undocking (the plate up), frame times with the plate's glows
## moving against held at their rest (no desk redraws), vsync off, 600 frames each, twice in turn. Prints TIME lines
## (mean and 95th percentile ms, desk draws a second).
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x844 -s res://tools/plate_time.gd

var main: Main
var c: Console
var hold := false


func _initialize() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _calm() -> void:
	if "offer" in main.run:
		main.run.set("offer", {})
	var tb = main._talk()
	if tb != null and tb.is_open():
		tb.choose(1, true)


func _measure(name: String) -> void:
	var ts: Array[float] = []
	var d0: int = c.model.draws
	var t0 := Time.get_ticks_usec()
	var last := t0
	for i in 600:
		if hold:
			c._leave_t = 1.4 # (the loop's rest: the glows stay as they are)
		await process_frame
		var now := Time.get_ticks_usec()
		ts.append((now - last) / 1000.0)
		last = now
	var secs := (last - t0) / 1000000.0
	ts.sort()
	var sum := 0.0
	for t in ts:
		sum += t
	print("TIME %s: mean %.2f ms, p95 %.2f ms, desk draws %.1f a second, plate %s" % [name, sum / ts.size(), ts[int(ts.size() * 0.95)], (c.model.draws - d0) / secs, c.plate_on])


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(20)
	main.start_run()
	main.traffic.enabled = false
	await _frames(5)
	main.undock()
	for i in 3:
		await _frames(40)
		_calm()
	await _frames(200)
	c = main.hud.console
	for k in 2:
		hold = false
		await _measure("moving")
		hold = true
		await _measure("held")
	print("DONE")
	quit()
