extends SceneTree
## The encounter box (TalkBox): opens every encounter and takes every choice, checking the game resumes (or docks)
## after each, and saves phone stills of a character box, a narrator box and an outcome line.
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x844 -s res://tools/encounter_check.gd -- --out=<dir>

var out := "user://encounter_check"
var main
var fails := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("SHOT ", name)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _fly() -> void:
	if main.state != Main.S.FLY:
		if main.state == Main.S.PORT:
			main.undock()
		else:
			main._resume()
	await _frames(3)
	main.run.gold = 5000


## Opens one encounter (f), logs what it says, takes choice i, and checks where the game ends up.
func _case(label: String, f: Callable, i: int, want: int) -> void:
	await _fly()
	f.call()
	await _frames(2)
	var t: TalkBox = main.talk
	if t == null or not t.is_open():
		print("FAIL %s: no box" % label)
		fails += 1
		return
	var opts: Array = t._spec.get("choices", [])
	var names := []
	for o in opts:
		names.append("%s%s" % [o.get("text", ""), "" if o.get("enabled", true) else " (dimmed: %s)" % o.get("reason", "")])
	print("%s | %s | %s | text: %s" % [label, t._name.text, t._who.text, t._text.text])
	print("   choices: ", names, "  taking ", i)
	t.choose(i, true)
	await _frames(3)
	if main.state != want:
		print("FAIL %s: state %d, wanted %d" % [label, main.state, want])
		fails += 1
	if t.is_open():
		print("FAIL %s: box still open" % label)
		fails += 1


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(5)
	main.start_run()
	main.undock()
	main.traffic.enabled = false
	main.traffic.clear()
	await _frames(5)
	var F: int = Main.S.FLY
	var P: int = Main.S.PORT
	# pirates: pay, fight, fold away
	for i in 3:
		await _case("pirates %d" % i, func() -> void: main.meet_pirates([]), i, F)
		if main.fold.busy():
			main.fold.toggle()
		await _frames(2)
	# pirates you can't pay
	await _fly()
	main.run.gold = 0
	main.meet_pirates([])
	await _frames(2)
	print("pirates broke: pay enabled = ", main.talk._spec["choices"][0].get("enabled"))
	main.talk.choose(1, true)
	await _frames(2)
	# traders: both offers, each answer, several houses' voices (moved to their systems)
	var seen := {}
	for k in 16:
		await _fly()
		main.run.cargo[2] = 5
		var t := Node3D.new()
		main.add_child(t)
		var s := k % Data.SYSTEMS.size()
		t.position = Data.system_pos(s)
		# ("Trade cards" opens the swap view, which holds the game; its deny key with nothing in the deal leaves)
		await _case("trader %s" % Data.system_name(s), func() -> void: main.meet_trader(t), k % 2, F if k % 2 == 1 else Main.S.POPUP)
		if k % 2 == 0 and main.has_meta("swap_view"):
			(main.get_meta("swap_view") as SwapView)._on_deny()
			await _frames(2)
			main.talk.choose(0, true) # (the trader's parting line)
			await _frames(3)
			if main.state != F:
				print("FAIL trader %s: the swap view's leave: state %d" % [Data.system_name(s), main.state])
				fails += 1
		seen[main._trader_voice(t)] = true
		t.queue_free()
	print("trader voices heard: ", seen.keys())
	# wreck: board, leave
	for i in 2:
		await _fly()
		var d := Node3D.new()
		main.add_child(d)
		d.position = main.ship.position
		main.derelicts.append(d)
		await _case("wreck %d" % i, func() -> void: main._meet_wreck(d), i, F)
	# tank dry: tow, crawl on
	await _case("dry crawl", func() -> void: main._offer_tow(), 1, F)
	await _case("dry tow", func() -> void: main._offer_tow(), 0, P)
	# wrecked: one choice, docks
	await _case("wrecked", func() -> void: main._wrecked(), 0, P)

	# stills: a character box, a narrator box, an outcome line
	await _fly()
	main.meet_pirates([])
	await _frames(2)
	main.talk._text.visible_characters = -1
	await _frames(40)
	await _shot("character")
	main.talk.choose(0) # pay: the reply line
	await _frames(60)
	await _shot("outcome")
	main.talk.choose(0, true)
	await _fly()
	var w := Node3D.new()
	main.add_child(w)
	w.position = main.ship.position
	main.derelicts.append(w)
	main._meet_wreck(w)
	await _frames(2)
	main.talk._text.visible_characters = -1
	await _frames(40)
	await _shot("narrator")
	main.talk.choose(1, true)
	print("ENCOUNTERS ", "PASSED" if fails == 0 else "FAILED %d" % fails)
	quit()
