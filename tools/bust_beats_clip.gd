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
var stills := false # --stills: every speaker in the tallest box (three choices, a long line, the group on its own row), each
## held at the offer's peak (rigged) or its idle, one picture each: <out>/<kind>.png
var only := [] # --only=Vael,Vael patrol: those speakers
var std := false # --std: the standard box (two lines, two choices, the name in the top row) instead of the tallest


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--voice="):
			voice = a.substr(8)
		elif a == "--stills":
			stills = true
		elif a.begins_with("--only="):
			only = Array(a.substr(7).split(","))
		elif a == "--std":
			std = true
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
	if stills:
		await _stills()
		quit()
		return
	var f := [0]
	Voice.me.syllable.connect(func(v: String, k: int, p: float, _len: float) -> void:
		print("SYL %d %s %d %.4f %.2f" % [f[0], v, k, p, float(Voice.VOICES[v]["db"])]))
	var vars := {"q": 2, "good": String(Data.GOODS[Cards.RANK_GOOD[3]]["name"]), "total": 640}
	main.state = Main.S.POPUP
	var tb: TalkBox = main._talk()
	if voice == "Highliner": # (the keeper: his own toll box, as at a tube's mouth)
		main.run.gold = 5000
		main.gates._hail(0, 120)
	var house := voice.trim_suffix(" patrol") # (an officer's box in play: the house's colour and words, Main.meet_patrol)
	if voice != "Highliner":
		tb.open({"bust": "trader", "color": main._voice_color(house), "name": EncounterLines.name_for(voice, main.rng),
			"who": voice, "text": main._say("patrol_stop" if voice != house else "trader_sells", house, vars), "choices": [
				{"text": EncounterLines.choice("buy", vars), "note": "-640", "note_color": Icon.GOLD,
					"reply": main._say("patrol_clean" if voice != house else "trader_deal", house), "do": main._resume},
				{"text": EncounterLines.choice("no"), "reply": main._say("patrol_refused" if voice != house else "trader_no", house), "do": main._resume}]})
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


## Each speaker in the tallest box: a long line, three choices, a long group name (so it drops to its own row).
func _stills() -> void:
	var long := "Two crates of ore, a little sandy from the wreck past the dunes; six hundred and forty, and the dead don't mind who carries it home."
	for who in ["Ossuren", "Vael", "Karst", "Nacre", "pirate", "Karst patrol", "Vael patrol", "Highliner", "Imperial"]:
		if not only.is_empty() and not only.has(who):
			continue
		main.state = Main.S.POPUP
		var tb: TalkBox = main._talk()
		var v: String = who.split(" ")[0]
		var spec := {"bust": "pirate" if who == "pirate" else "trader", "color": main._voice_color(v) if v != "Highliner" else Gates.COL,
			"name": "Hadda of the Long Road", "who": who + " of the Outer Reach Concord", "voice": v, "text": long,
			"choices": [{"text": "Buy two crates of ore", "note": "-640", "note_color": Icon.GOLD, "do": main._resume},
				{"text": "Sell the hold's spice", "do": main._resume}, {"text": "No thanks", "do": main._resume}]}
		if std:
			spec = {"bust": spec["bust"], "color": spec["color"], "name": "Hadda", "who": who, "voice": v,
				"text": "Two crates of ore for six hundred and forty.",
				"choices": [{"text": "Buy", "note": "-640", "note_color": Icon.GOLD, "do": main._resume},
					{"text": "No thanks", "do": main._resume}]}
		tb.open(spec)
		for i in 400:
			await process_frame
			if tb._opt_t >= 1.5:
				break
		var bv = tb._bust_view
		if bv != null and bv._anim != null and bv._anim.has_animation("offer"):
			bv._anim.play("offer", 0.0)
			bv._anim.seek(29.0 / 30.0, true)
			bv._anim.pause()
		await _frames(3)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%s.png" % [out, who.replace(" ", "_")])
		print("STILL ", who, " model ", bv._kind if bv != null else "none", " head2 ", tb._head2.visible,
			" stage ", tb.stage.get_global_rect(), " frame ", tb._frame.get_global_rect())
		tb._close(true)
		for i in 10:
			await process_frame
		main.state = Main.S.FLY
