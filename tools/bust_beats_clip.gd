extends SceneTree
## A rigged speaker's beats in the real event box (the coordinator, 2026-12-23: "idle, hail, talk with the voice,
## offer, reply; film that at 390x638"): an Ossuren trader's box opens (hail), its line types (gestures, the voice),
## the choices come in (the offer), the first is taken (react, the reply line typing), the box folds away. Every frame
## is saved, every syllable the voice plans logged (SYL frame voice k pitch db) for tools/holo_talk_mix.js, which lays
## the voice's own wavs under the film: nothing is played (--audio-driver Dummy).
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x638 --fixed-fps 30 -s res://tools/bust_beats_clip.gd -- --out=<dir> [--voice=Ossuren] [--old-busts]
## node tools/holo_talk_mix.js <dir> <log> <out.mp4>

var out := "user://bust_beats"
var voice := "Ossuren"
var main


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--voice="):
			voice = a.substr(8)
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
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
	if main.state != Main.S.FLY:
		main._resume()
	await _frames(3)
	var f := [0]
	Voice.me.syllable.connect(func(v: String, k: int, p: float, _len: float) -> void:
		print("SYL %d %s %d %.4f %.2f" % [f[0], v, k, p, float(Voice.VOICES[v]["db"])]))
	var vars := {"q": 2, "good": String(Data.GOODS[Cards.RANK_GOOD[3]]["name"]), "total": 640}
	main.state = Main.S.POPUP
	var tb: TalkBox = main._talk()
	tb.open({"bust": "trader", "color": main._voice_color(voice), "name": EncounterLines.name_for(voice, main.rng),
		"who": voice, "text": main._say("trader_sells", voice, vars), "choices": [
			{"text": EncounterLines.choice("buy", vars), "note": "-640", "note_color": Icon.GOLD,
				"reply": main._say("trader_deal", voice), "do": main._resume},
			{"text": EncounterLines.choice("no"), "reply": main._say("trader_no", voice), "do": main._resume}]})
	var bv = tb._bust_view
	tb.typing.connect(func(on: bool) -> void: print("TYPING %d %s" % [f[0], on]))
	print("MODEL ", bv._kind if bv != null else "none")
	var chose := -1
	var gone := -1
	var beat := ""
	for i in 900:
		f[0] = i
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/f%03d.png" % [out, i])
		var now: String = bv._busy if bv != null and bv._busy != "" else "idle"
		if now != beat:
			print("BEAT %d %s" % [i, now])
			beat = now
		if chose < 0 and tb._opt_t >= 0.5 and ((bv._offered and bv._busy == "") or tb._opt_t >= 9.0):
			chose = i
			print("CHOOSE ", i)
			tb.choose(0)
		if chose >= 0 and gone < 0 and not tb.visible:
			gone = i
		if gone >= 0 and i - gone >= 15:
			break
	print("CLIP done ", f[0] + 1, " frames")
	quit()
