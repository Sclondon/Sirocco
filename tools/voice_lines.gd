extends SceneTree
## Plans lines as the encounter box would speak them (Voice.plan, the typing's pace and rests, MIN_GAP) and writes when
## each syllable falls to a json for tools/render_voices.py (measure, mix): nothing is played. Every character says three
## of their own lines from EncounterLines (cast_*), the same line under each of their names (name_*) and in
## each mood (mood_*).
##   godot --headless --audio-driver Dummy --path . -s tools/voice_lines.gd -- --out=<file.json>

const TYPE_RATE := TalkBox.TYPE_RATE
## voice: [names from, lines]
const CAST := {
	"Ossuren": ["Ossuren", ["We carry everything twice. 312 for your 4 Water.", "Kin, see what the road gave me. I'm after Ore.", "Then the road is long. Go well."]],
	"Ossuren_officer": ["Ossuren patrol", ["Hold there, carrier. Open your hold to the road's wardens.", "Smuggling on our road. It's ours now.", "The road remembers who wouldn't open."]],
	"Karst": ["Karst", ["Quota's short. Your Ore closes it. 312.", "Overrun at the foundry. 4 Ore, 312.", "Hand's open. I want Ore."]],
	"Karst_officer": ["Karst patrol", ["Karst patrol. Stop. Open the hold.", "Contraband. Seized. Logged. Don't do it again.", "Target confirmed. Fire."]],
	"Vael": ["Vael", ["We don't haggle; it clouds the water.", "Look, then choose. What I need is Ore.", "As you like. The tide comes back."]],
	"Vael_officer": ["Vael patrol", ["Vael patrol. Drift and open your hold.", "Contraband. Taken, and written down.", "You're not welcome in Vael's water. Open fire."]],
	"Nacre": ["Nacre", ["A small collection, darling. I adore Ore.", "Nacre collects the best. 400, if you'll wear our pearl.", "It will be fine without you."]],
	"Nacre_officer": ["Nacre patrol", ["Darling, a little look in your hold. Indulge us.", "Nacre patrol. Open up, and we'll be quick.", "We did warn you, darling. Fire."]],
	"pirate": ["pirate", ["Nice carrier. Shame to open it. 60.", "You're heavy and slow. 60 in coin, and nobody has to aim.", "See? Nobody got hurt."]],
	"keeper": ["keeper", ["Passage to Vael: 80. Pay, or turn away at no charge.", "Account open. Proceed. Mind the walls.", "Noted. The mouth is closed to you."]],
	"Corith": ["Corith", ["The Throne requires Ore. 312 for 4. This is a courtesy.", "You may thank the line. Order is served.", "This will be remembered. Probably not."]],
	"trader": ["trader", ["This is what I carry. I'm after Ore.", "Have a look. Anything with Ore, I pay well.", "Fair enough."]],
}


func _initialize() -> void:
	var out := "user://voice_lines.json"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	var all: Array = []
	for v: String in CAST:
		var names: Array = EncounterLines.NAMES[CAST[v][0]]
		var lines: Array = CAST[v][1]
		for i in lines.size():
			all.append(_line("cast_%s_%d" % [v, i], v, lines[i], names[0], ""))
		for n: String in names:
			all.append(_line("name_%s_%s" % [v, n.replace(" ", "_")], v, " ".join(lines), n, ""))
		for m: String in Voice.MOODS:
			if m != "":
				all.append(_line("mood_%s_%s" % [v, m], v, lines[0], names[0], m))
	var f := FileAccess.open(out, FileAccess.WRITE)
	f.store_string(JSON.stringify(all))
	print("%d lines -> %s" % [all.size(), out])
	quit()


func _line(id: String, v: String, text: String, who: String, mood: String) -> Dictionary:
	var at := PackedFloat32Array()
	var t := 0.0
	for c in text:
		t += 1.0 / TYPE_RATE
		at.append(t)
		t += Voice.pause_after(c)
	var ev: Array = []
	var last := -10.0
	for e: Array in Voice.plan(v, text, who, mood):
		var s := at[int(e[0])]
		if s - last < Voice.MIN_GAP:
			continue
		last = s
		ev.append([s, e[1], e[2]])
	return {"id": id, "voice": v, "who": who, "mood": mood, "text": text, "seconds": t, "events": ev, "db": Voice.VOICES[v]["db"]}
