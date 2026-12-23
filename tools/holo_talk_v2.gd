extends SceneTree
## The event box's second pass (speaker on top, rune typing, choices coming in): stills of one pirate box as it runs
## (half opened, mid typing with runes, text done, choices coming in, all in) and a trader's; `--clip` saves every
## frame of a pirate box's whole opening (run with --fixed-fps 30 for true speed).
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x844 --fixed-fps 30 -s res://tools/holo_talk_v2.gd -- --out=<dir> [--clip]

var out := "user://holo_talk_v2"
var clip := false
var main


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a == "--clip":
			clip = true
		elif a.begins_with("--frame="): # (the frame's design: 0 old, 1 restrained, 2 richer)
			TalkBox.frame_shape = int(a.substr(8))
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


func _until(f: Callable, cap := 300) -> void:
	for i in cap:
		if f.call():
			return
		await process_frame


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(5)
	main.start_run()
	main.undock()
	main.traffic.enabled = false
	main.traffic.clear()
	await _frames(200)
	await _fly()
	var tb: TalkBox
	if clip:
		# a whole pirate box: opening, the line typing, the choices, the first taken, its reply typing, folding away.
		# Every syllable the voice plans is logged by frame (SYL frame voice k pitch db) for tools/holo_talk_mix.js,
		# which mixes the voice's own wavs into the film: nothing is played (--audio-driver Dummy).
		var f := [0]
		Voice.me.syllable.connect(func(v: String, k: int, p: float, _len: float) -> void:
			print("SYL %d %s %d %.4f %.2f" % [f[0], v, k, p, float(Voice.VOICES[v]["db"])]))
		main.meet_pirates([])
		tb = main.talk
		var chose := -1
		var gone := -1
		for i in 600:
			f[0] = i
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/f%03d.png" % [out, i])
			if chose < 0 and tb._opt_t >= 1.6:
				chose = i
				print("CHOOSE ", i)
				tb.choose(0)
			if chose >= 0 and gone < 0 and not tb.visible:
				gone = i
			if gone >= 0 and i - gone >= 20:
				break
		print("CLIP done ", f[0] + 1, " frames")
		quit()
		return
	main.meet_pirates([])
	tb = main.talk
	await _until(func() -> bool: return tb._k >= 0.5)
	tb._dir = 0
	tb._k = 0.55
	tb._pose()
	await _frames(2)
	await _shot("1_half")
	tb._dir = 1
	await _until(func() -> bool: return tb._text.shown >= 34.0)
	await _shot("2_typing")
	await _until(func() -> bool: return tb._opt_t >= 0.0)
	await _shot("3_done")
	await _until(func() -> bool: return tb._opt_t >= 0.16)
	await _shot("4_coming")
	await _until(func() -> bool: return tb._opt_t >= 0.8)
	await _shot("5_all")
	# the same over black space: nothing 3D drawn but the sky, for one still
	var cam: Camera3D = main.cam
	var mask := cam.cull_mask
	cam.cull_mask = 0 # (only the sky)
	await _frames(3)
	await _shot("5_all_dark")
	cam.cull_mask = mask
	print("BEAM", tb._beam.get_parent().name, " vis ", tb._beam.is_visible_in_tree(), " rect ", tb._beam.get_global_rect(), " radar ", tb.radar(), " idx ", tb._beam.get_index(), " z ", tb._beam.z_index)
	if "--plainbeam" in OS.get_cmdline_user_args():
		tb._beam.material = null
		await _frames(2)
		await _shot("plainbeam")
	_stage_line(tb, "pirate")
	print("BOX frame ", tb._frame.get_global_rect(), " stage ", tb.stage.get_global_rect(), " screen ", tb.size)
	tb.choose(1, true)
	await _fly()
	main.run.cargo[2] = 5
	var t := Node3D.new()
	main.add_child(t)
	t.position = main.ship.position + main.ship.forward() * 120.0
	main.meet_trader(t)
	await _frames(1)
	tb.finish_text()
	await _until(func() -> bool: return tb._opt_t >= 0.8)
	await _shot("6_trader")
	_stage_line(tb, "trader")
	tb.choose(1, true)
	await _fly()
	await _cards()
	quit()


## Small notice cards (the notice projector's size, 84 units high) in both shaped frames, at true size, for a look.
func _cards() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 20
	root.add_child(layer)
	var k := Skins.zoom(main.talk)
	for i in 2:
		var sz := Vector2(360.0, 84.0) * k
		var arch := 0.0 if i == 0 else 6.0 * k * 2.0
		var r := ColorRect.new()
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/holo_screen.gdshader")
		var hp := 8.0
		r.position = Vector2(40.0, 140.0 + i * 110.0 - hp - arch)
		r.size = sz + Vector2(hp * 2.0, hp * 2.0 + arch)
		m.set_shader_parameter("mode", 0.0)
		m.set_shader_parameter("shape", float(i + 1))
		m.set_shader_parameter("pad", hp)
		m.set_shader_parameter("px", r.size)
		m.set_shader_parameter("arch", arch)
		m.set_shader_parameter("arch_w", 0.18)
		m.set_shader_parameter("notch", 8.0 * k * 1.6)
		m.set_shader_parameter("glass", 0.72)
		m.set_shader_parameter("col", Color(0.45, 0.6, 1.0))
		r.material = m
		layer.add_child(r)
		var l := Label.new()
		l.text = "Vael took Sennet"
		l.add_theme_font_size_override("font_size", int(34 * k))
		l.position = Vector2(r.position.x + hp + 22.0 * k, r.position.y + hp + arch + 18.0 * k)
		l.add_theme_color_override("font_color", Color(0.85, 0.9, 1.0))
		layer.add_child(l)
	await _frames(3)
	await _shot("7_cards")


## The speaker's room: the stage (its foot on the box's top edge, its top where the figure is cut), in units and px.
func _stage_line(tb: TalkBox, who: String) -> void:
	var px := (root.get_final_transform() * tb.stage.get_global_transform_with_canvas()).basis_xform(tb.stage.size)
	print("STAGE %s units %.0fx%.0f px %.0fx%.0f sk %.2f" % [who, tb.stage.size.x, tb.stage.size.y, px.x, px.y, tb.stage.size.y / TalkBox.STAGE.y])
