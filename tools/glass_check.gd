extends SceneTree
## The radar glass must never stay dark (a158's release run: black glass, no sweep, no land key, after robbed, towed,
## launched, a hail answered). Runs quick box sequences and checks after each, once the box is gone and flight is
## back, that the console is not projecting and its picture is fully shown.
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x844 -s res://tools/glass_check.gd

var main
var fails := 0


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _check(name: String) -> void:
	await _frames(20)
	var con: Console = main.hud.console
	var box_on: bool = main.talk != null and main.talk.is_visible_in_tree()
	var ok: bool = box_on or (not con.projecting() and con._proj_off == 0.0)
	print("%s %s: box %s proj %.2f off %.2f state %d desk %s" % ["OK" if ok else "FAIL", name, box_on, con._proj,
		con._proj_off, main.state, con.is_visible_in_tree()])
	if not ok:
		fails += 1


## While a box is up with its beam out, the glass is the lens (its picture off).
func _check_on(name: String) -> void:
	var con: Console = main.hud.console
	var ok: bool = con._proj > 0.5 and con._proj_off == 1.0
	print("%s %s (box up): proj %.2f off %.2f" % ["OK" if ok else "FAIL", name, con._proj, con._proj_off])
	if not ok:
		fails += 1


func _flight() -> void:
	if main.talk != null and main.talk.visible:
		main.talk.hide()
	if main.state == Main.S.PORT:
		main.undock()
	main.state = Main.S.FLY
	main.hud.flight.visible = true
	await _frames(10)


func _run() -> void:
	create_timer(120.0).timeout.connect(func() -> void:
		print("GLASS timed out")
		quit(1))
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(5)
	main.start_run()
	main.undock()
	main.traffic.enabled = false
	await _frames(30)
	# 1: a box shut from outside mid-opening (the run's end path)
	main.meet_pirates([])
	await _frames(8)
	main._close_boxes()
	await _check("shut mid-open")
	await _flight()
	# 2: an answer and a new box in the same frame
	main.meet_pirates([])
	await _frames(40)
	_check_on("pirates")
	main.talk.choose(1, true)
	main.meet_pirates([])
	await _frames(40)
	main.talk.choose(1, true)
	await _frames(60)
	await _check("answer then box")
	await _flight()
	# 3: the desk hidden while a box is open, the box answered while hidden, the desk back
	main.meet_pirates([])
	await _frames(40)
	main.hud.flight.visible = false
	await _frames(5)
	main.talk.choose(1, true)
	await _frames(60)
	main.hud.flight.visible = true
	await _check("answered with the desk hidden")
	await _flight()
	# 4: the desk hidden while a box is open, the box hidden from outside, the desk back
	main.meet_pirates([])
	await _frames(40)
	main.hud.flight.visible = false
	await _frames(3)
	main.talk.hide()
	await _frames(3)
	main.hud.flight.visible = true
	await _check("box hidden with the desk hidden")
	await _flight()
	# 5: the box's own parent hidden while it opens, shown after it was answered
	main.meet_pirates([])
	await _frames(5)
	main.talk.get_parent().set("visible", false)
	await _frames(30)
	main.talk.choose(1, true)
	await _frames(60)
	main.talk.get_parent().set("visible", true)
	await _check("parent hidden")
	await _flight()
	# 6: a box hidden from outside while open, then a projection call left over (a stale project() must not stick)
	main.meet_pirates([])
	await _frames(40)
	main.talk.hide()
	main.hud.console.project(1.0, Color.RED)
	await _check("stale project call")
	await _flight()
	# 6: robbed (the wrecked box), towed to a port, undock, then a trader box answered
	main._wrecked()
	await _frames(40)
	main.talk.choose(0, true)
	await _frames(90)
	await _flight()
	await _frames(30)
	await _check("robbed and towed")
	# 7: a box while folding
	if main.fold != null:
		main.fold.toggle()
		await _frames(20)
	main.meet_pirates([])
	await _frames(20)
	main.talk.choose(2, true)
	await _frames(90)
	await _check("box while folding")
	print("GLASS fails ", fails)
	quit()
