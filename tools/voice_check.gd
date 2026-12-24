extends SceneTree
## Checks Voice (the autoload `Voices`) without a speaker: every voice has its syllables, a line typed at the box's
## rate gives syllables on its letters and none after it ends or is stopped, nothing sounds before a press, while
## muted or while away, and the setting is kept; every kind of speaker has a voice of their own, a name always sounds
## the same and no two names of a kind alike, a mood moves pitch and pace only, the set stays small. Prints FAIL lines and a count.
##   godot --headless --audio-driver Dummy --path . -s tools/voice_check.gd

var fails := 0
var heard: Array = []


func _initialize() -> void:
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _ok(cond: bool, what: String) -> void:
	if not cond:
		fails += 1
		print("FAIL ", what)


func _playing(v: Voice) -> int:
	var n := 0
	for p in v._pool:
		n += 1 if p.playing else 0
	return n


func _type(v: Voice, text: String) -> void:
	var t := 0.0
	var shown := 0
	for i in text.length():
		t += 1.0 / 70.0 + Voice.pause_after(text[i])
	var frames := int(t * 60.0) + 2
	var at := 0.0
	var i := 0
	for f in frames:
		at += 1.0 / 60.0
		var acc := 0.0
		shown = 0
		for k in text.length():
			acc += 1.0 / 70.0 + Voice.pause_after(text[k])
			if acc <= at:
				shown = k + 1
		v.shown(shown)
		await create_timer(1.0 / 60.0).timeout
		i += 1


## Who speaks with what, by the words the game gives the box.
func _characters(v: Voice) -> void:
	var own := {}
	for f in Data.FACTIONS:
		var n := String(f["name"])
		own[Voice.key(n)] = true
		own[Voice.key(n + " patrol")] = true
	for w in ["pirate", "Highliner", "Corith"]:
		own[Voice.key(w)] = true
	_ok(own.size() == 11 and not own.has("trader"), "eleven characters, eleven voices (%d)" % own.size())
	_ok(Voice.key("Imperial patrol") == "Corith" and Voice.key("The") == "Corith", "the Emperor's people share Corith's voice")
	# the encounter box asks for the officer's
	var tb := TalkBox.new()
	root.add_child(tb)
	for w in [["Karst patrol", "Karst_officer"], ["Karst envoy", "Karst"], ["Highliner Authority", "keeper"], ["The Throne", "Corith"], ["Free trader", "trader"]]:
		tb._spec = {"who": w[0], "name": "X"}
		tb._bust = "trader"
		tb._say("One two three.", "hostile")
		_ok(v._voice == w[1], "%s speaks as %s (%s)" % [w[0], w[1], v._voice])
	tb._spec = {"who": "Karst patrol", "name": "X"}
	tb._say("Their guns come round.", "hostile", "narrator")
	_ok(not tb._voiced and v._plan.is_empty(), "the narrator's reply in a patrol's box is silent")
	for w in ["Ossuren", "Vael", "Karst", "Nacre", "Corith"]:
		_ok((EncounterLines.LINES["patrol_fold"] as Dictionary).has(w), "%s's patrol has its own answer to a fold" % w)
	v.stop()
	tb.queue_free()
	# names
	var line := "Nothing at all here for you, carrier, and nothing there. Go on."
	for kind: String in EncounterLines.NAMES:
		var names: Array = EncounterLines.NAMES[kind]
		for i in names.size():
			var t := Voice.traits(names[i])
			_ok(t == Voice.traits(names[i]) and absf(float(t[0]) - 1.0) <= 0.051 and absf(float(t[1]) - 1.0) <= 0.081, "%s keeps to the character" % names[i])
			_ok(Voice.plan(kind, line, names[i]) == Voice.plan(kind, line, names[i]), "%s always sounds the same" % names[i])
			if Voice.key(kind) != "trader" or kind == "trader":
				for j in i:
					var u := Voice.traits(names[j])
					_ok(absf(float(t[0]) - float(u[0])) > 0.014 or absf(float(t[1]) - float(u[1])) > 0.05, "%s and %s differ" % [names[i], names[j]])
	# moods: higher and quicker pleading, lower and quicker hostile
	for vk: String in Voice.VOICES:
		var calm := Voice.plan(vk, line)
		var plead := Voice.plan(vk, line, "", "pleading")
		var cross := Voice.plan(vk, line, "", "hostile")
		_ok(float(plead[0][2]) > float(calm[0][2]) and float(cross[0][2]) < float(calm[0][2]), "%s: moods move the pitch" % vk)
		_ok(plead.size() >= calm.size() and cross.size() >= calm.size(), "%s: moods quicken it" % vk)
	# size: what the game holds, and what a browser makes of it (32-bit floats at each file's rate)
	var held := 0
	var page := 0
	for vk: String in v._sets:
		for st: AudioStreamWAV in v._sets[vk]:
			_ok(not st.stereo and st.mix_rate <= 22050, "%s: mono, 22050 Hz at most" % vk)
			held += st.data.size()
			page += roundi(st.get_length() * st.mix_rate) * 4
	print("voices: %d KB held by the game, %d KB once a browser has decoded every one" % [held / 1024, page / 1024])
	_ok(held < 200 * 1024 and page < 1500 * 1024, "the voices stay small")


func _run() -> void:
	var v: Voice = Voice.me
	_ok(v != null, "the Voices autoload is there")
	if v == null:
		quit(1)
		return
	for vk: String in Voice.VOICES:
		_ok(v._sets.has(vk) and (v._sets[vk] as Array).size() == Voice.COUNT, "%s has %d syllables" % [vk, Voice.COUNT])
	_ok(not Voice.has("narrator"), "the narrator is silent")
	_ok(Voice.key("Aurelline") == "trader", "an old house falls back to the trader")
	_ok(Voice.key("Free") == "trader", "a free trader has the plain voice")
	_characters(v)
	v.syllable.connect(func(vk, k, p, l): heard.append([vk, k, p, l]))
	var was := Voice.is_muted()
	Voice.set_muted(false)
	# before any press: syllables for the mouths, no sound
	var line := "Cut your engines. 60 and you go on your way. Do you mind?"
	v.begin("pirate", line, "Vesk")
	await _type(v, line)
	_ok(heard.size() >= 6, "a line gives syllables (%d)" % heard.size())
	_ok(_playing(v) == 0 and AudioServer.is_bus_mute(0), "nothing sounds before the first press")
	# a press unlocks
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	root.push_input(e)
	await process_frame
	_ok(Sound.me._unlocked and not AudioServer.is_bus_mute(0), "a press unlocks sound")
	heard.clear()
	v.begin("Karst", "Overrun at the foundry. 3 Ore, 120.", "Foreman Ruhl")
	await _type(v, "Overrun at the foundry. 3 Ore, 120.")
	_ok(heard.size() >= 3, "Karst speaks (%d)" % heard.size())
	var ks: Array = heard.map(func(h): return h[1])
	var rep := false
	for j in range(1, ks.size()):
		rep = rep or ks[j] == ks[j - 1]
	_ok(not rep, "never the same syllable twice running")
	# the line is done: no more
	var n := heard.size()
	for f in 20:
		v.shown(999)
		await process_frame
	_ok(heard.size() == n, "nothing after the line ends")
	# stopped mid-line: silent within 50 ms
	v.begin("Nacre", "Darling, a little look in your hold. Indulge us.", "Shell")
	v.shown(12)
	v.stop()
	n = heard.size()
	await create_timer(0.06).timeout
	v.shown(40)
	_ok(heard.size() == n and _playing(v) == 0, "stop: no more syllables, silent in 60 ms")
	# muted: the mouths still get syllables, no sound; kept
	Voice.set_muted(true)
	var cfg := ConfigFile.new()
	cfg.load(Sound.SAVE)
	_ok(bool(cfg.get_value("sound", "muted", false)), "the setting is kept")
	v.begin("Vael", "Still your engines.", "Ione")
	n = heard.size()
	await _type(v, "Still your engines.")
	_ok(heard.size() > n and _playing(v) == 0 and AudioServer.is_bus_mute(0), "muted: syllables, no sound")
	Voice.set_muted(false)
	# away (focus lost / page hidden)
	Sound.me._set_away(true)
	_ok(AudioServer.is_bus_mute(0), "away: muted")
	Sound.me._set_away(false)
	_ok(not AudioServer.is_bus_mute(0), "back: sound again")
	# say(): a whole line spoken by itself, a faction by index
	heard.clear()
	v.say(1, "Take it. Let us go.")
	await create_timer(0.6).timeout
	_ok(heard.size() >= 2 and heard.all(func(h): return h[0] == "Vael"), "say() speaks a whole line by itself (%d)" % heard.size())
	n = heard.size()
	await create_timer(0.3).timeout
	_ok(heard.size() == n, "say() ends with its line")
	Voice.set_muted(was)
	# the pauses keep two lines of the box short
	var two := "You're heavy and slow. 60 in coin, and nobody has to aim. Wrong answer."
	var tt := 0.0
	for c in two:
		tt += 1.0 / 70.0 + Voice.pause_after(c)
	print("two lines (%d characters) type in %.2f s" % [two.length(), tt])
	print("voice_check: %d fails" % fails)
	quit(1 if fails > 0 else 0)
