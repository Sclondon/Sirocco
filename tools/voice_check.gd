extends SceneTree
## Checks Voice (the autoload `Voices`) without a speaker: every voice has its syllables, a line typed at the box's
## rate gives syllables on its letters and none after it ends or is stopped, nothing sounds before a press, while
## muted or while away, and the setting is kept. Prints FAIL lines and a count.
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
	_ok(heard.size() >= 4, "Karst speaks (%d)" % heard.size())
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
