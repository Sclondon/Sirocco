extends SceneTree
## Synthesises the encounter voices (Voice): COUNT mumbled syllables per voice into assets/sounds/voices/<voice>_<k>.wav,
## 22050 Hz mono 16-bit. After HubbleBubble's render_sounds.gd `_voices` (a buzzy source through vowel formants,
## small consonants), with a consonant glide into each vowel, a per-voice timbre and a light radio band on all.
## Nothing sampled. Then `--import`.
##   godot --headless --audio-driver Dummy --path . -s tools/render_voices.gd [-- --only=pirate,Karst]
##   ... -- --demo=<voice> --text="<line>" --out=<file.wav> [--who=<name>]   one line as the box would type it
## The demo types at TalkBox.TYPE_RATE with Voice.pause_after's rests and mixes the syllables where Voice.plan puts
## them, at their pitch (resampled, as AudioStreamPlayer.pitch_scale does). Prints levels for both.

const RATE := 22050
const OUT := "res://assets/sounds/voices/"
const TYPE_RATE := 70.0 # TalkBox.TYPE_RATE

## Vowels (F1, F2, F3 Hz) and consonant loci (F2 at the onset, the burst's band, kind).
const VOWELS := {"a": [730, 1090, 2440], "e": [530, 1840, 2480], "i": [300, 2200, 2900], "o": [570, 840, 2410],
		"u": [440, 1020, 2240], "ae": [660, 1700, 2400], "uh": [520, 1190, 2390]}
const CONS := {
	"b": [900, 0.0, "stop"], "d": [1700, 0.0, "stop"], "g": [2100, 0.0, "stop"],
	"p": [900, 0.35, "stop"], "t": [1800, 0.8, "stop"], "k": [2200, 0.55, "stop"],
	"m": [900, 0.0, "nasal"], "n": [1600, 0.0, "nasal"], "l": [1100, 0.0, "liquid"], "r": [1300, 0.0, "liquid"],
	"s": [1800, 0.95, "fric"], "sh": [2000, 0.7, "fric"], "h": [1500, 0.4, "fric"], "v": [1100, 0.3, "fric"],
	"": [0, 0.0, "none"],
}
## Timbre per voice. f0 Hz; fall: the pitch's fall over a syllable; vib: [depth, Hz]; jit: roughness; fry: the
## pulse every other period (rasp); tilt: harmonics' roll-off (lower = buzzier); fk: formant scale (smaller = bigger
## head); len: syllable seconds; breath: noise in the voice; syl: the voice's syllables (consonant + vowel);
## chorus: [ratio, level] a second voice; ring: [Hz, depth]; band: [low, high] Hz of its radio.
const TIMBRE := {
	# rough and low: a rasping growl, open vowels, hard consonants
	"pirate": {"f0": 92.0, "fall": 0.18, "vib": [0.0, 0.0], "jit": 0.05, "fry": 0.55, "tilt": 0.55, "fk": 0.9,
		"len": [0.09, 0.13], "breath": 0.18, "chorus": [0, 0], "ring": [0, 0], "band": [240, 3300],
		"syl": ["ga", "ro", "bah", "du", "kra", "hoh", "ruh"]},
	# anyone else: plain, middling
	"trader": {"f0": 165.0, "fall": 0.12, "vib": [0.015, 6.0], "jit": 0.01, "fry": 0.0, "tilt": 0.8, "fk": 1.0,
		"len": [0.075, 0.1], "breath": 0.05, "chorus": [0, 0], "ring": [0, 0], "band": [300, 3400],
		"syl": ["ma", "pe", "do", "li", "ba", "nu", "te"]},
	# Ossuren, the road's kin: warm, slow, deep and round, a gentle sway
	"Ossuren": {"f0": 118.0, "fall": 0.08, "vib": [0.03, 4.5], "jit": 0.015, "fry": 0.1, "tilt": 0.9, "fk": 0.92,
		"len": [0.11, 0.15], "breath": 0.06, "chorus": [0, 0], "ring": [0, 0], "band": [220, 3200],
		"syl": ["mo", "ho", "bu", "lo", "wa", "nuh", "do"]},
	# Vael, still water: calm, breathy, soft onsets, a smooth glide down
	"Vael": {"f0": 196.0, "fall": 0.1, "vib": [0.012, 5.0], "jit": 0.0, "fry": 0.0, "tilt": 1.05, "fk": 1.06,
		"len": [0.09, 0.12], "breath": 0.3, "chorus": [0, 0], "ring": [0, 0], "band": [320, 3600],
		"syl": ["hae", "lu", "shi", "vo", "le", "mi", "hu"]},
	# Karst, the foundry: clipped, flat and hard-edged, a metal buzz
	"Karst": {"f0": 128.0, "fall": 0.0, "vib": [0.0, 0.0], "jit": 0.0, "fry": 0.0, "tilt": 0.45, "fk": 0.97,
		"len": [0.06, 0.08], "breath": 0.0, "chorus": [0, 0], "ring": [95.0, 0.22], "band": [350, 3300],
		"syl": ["kat", "tek", "dok", "ruk", "ta", "ke", "gok"]},
	# Nacre, the salon: high, lilting, swooping up, lots of vibrato
	"Nacre": {"f0": 245.0, "fall": -0.14, "vib": [0.04, 7.0], "jit": 0.0, "fry": 0.0, "tilt": 0.9, "fk": 1.12,
		"len": [0.08, 0.11], "breath": 0.08, "chorus": [0, 0], "ring": [0, 0], "band": [320, 3800],
		"syl": ["la", "mi", "ne", "lu", "shae", "ri", "mo"]},
	# the highliners' keeper: two voices a fifth apart, a slow wobble, a faint ring: not quite a person
	"keeper": {"f0": 140.0, "fall": 0.04, "vib": [0.06, 2.2], "jit": 0.0, "fry": 0.0, "tilt": 1.0, "fk": 1.18,
		"len": [0.1, 0.14], "breath": 0.04, "chorus": [1.498, 0.5], "ring": [37.0, 0.35], "band": [260, 3400],
		"syl": ["vo", "ui", "nu", "ae", "lo", "mu", "ie"]},
	# the Throne's officer: clipped, formal, a falling cadence, crisp consonants
	"Corith": {"f0": 138.0, "fall": 0.2, "vib": [0.0, 0.0], "jit": 0.005, "fry": 0.0, "tilt": 0.75, "fk": 0.98,
		"len": [0.065, 0.085], "breath": 0.03, "chorus": [0, 0], "ring": [0, 0], "band": [330, 3500],
		"syl": ["pre", "dis", "ta", "kor", "ve", "tum", "so"]},
}

var rng := RandomNumberGenerator.new()


func _initialize() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else ""
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	if args.has("demo"):
		_demo(String(args["demo"]), String(args.get("text", "")), String(args.get("out", "user://demo.wav")), String(args.get("who", "")))
		quit()
		return
	var only: PackedStringArray = String(args.get("only", "")).split(",", false)
	var bytes := 0
	for v: String in TIMBRE:
		if not only.is_empty() and not only.has(v):
			continue
		rng.seed = hash(v)
		var syl: Array = TIMBRE[v]["syl"]
		for k in Voice.COUNT:
			var b := _syllable(TIMBRE[v], String(syl[k % syl.size()]))
			bytes += b.size() * 2
			_save(OUT + "%s_%d.wav" % [v, k], b, "%s_%d" % [v, k])
	print("voices written: %.1f KB of 16-bit samples" % (bytes / 1024.0))
	quit()


## One syllable: a consonant (a burst, hiss, hum or glide) into a vowel, the voice's timbre, its radio band.
func _syllable(tb: Dictionary, syl: String) -> PackedFloat32Array:
	var c := ""
	var vw := syl
	for cand in ["sh", "b", "d", "g", "p", "t", "k", "m", "n", "l", "r", "s", "h", "v"]:
		if syl.begins_with(cand):
			c = cand
			vw = syl.substr(cand.length())
			break
	# a closing consonant (kat, tek, dok, kor, tum, dis): the vowel's tail glides to it, a short burst or hum
	var coda := ""
	for cand in ["t", "k", "r", "m", "s"]:
		if vw.length() > 1 and vw.ends_with(cand) and not VOWELS.has(vw):
			coda = cand
			vw = vw.substr(0, vw.length() - 1)
			break
	# two vowels (ui, ie, ae is one): glide from the first to the second
	var v1: Array
	var v2: Array
	if VOWELS.has(vw):
		v1 = VOWELS[vw]
		v2 = v1
	else:
		v1 = VOWELS.get(vw.substr(0, 1), VOWELS["uh"])
		v2 = VOWELS.get(vw.substr(1), v1)
	var cd: Array = CONS[c]
	var kind := String(cd[2])
	var length := rng.randf_range(float(tb["len"][0]), float(tb["len"][1]))
	var lead := 0.0 # seconds of consonant before the voice
	match kind:
		"stop": lead = 0.012 if float(cd[1]) > 0.0 else 0.004
		"fric": lead = 0.035 if c != "h" else 0.025
		"nasal": lead = 0.0
	var b := _buf(length + lead + 0.02)
	var n := b.size()
	var f0 := float(tb["f0"])
	var fk := float(tb["fk"])
	var ph := 0.0
	var ph2 := 0.0
	var jit := 0.0
	var vib_ph := rng.randf() * TAU
	var vs := int(lead * RATE)
	var vn := n - vs
	var trans := 0.03 # consonant-to-vowel glide
	var coda_t := 0.035 if coda != "" else 0.0
	# the consonant: noise through a band, decaying (stops) or held then fading (fricatives)
	if kind == "stop" or kind == "fric":
		var bright := float(cd[1])
		var lp := 0.0
		var lp2 := 0.0
		var amp := 0.5 if kind == "stop" else 0.28
		var cn := vs + int(0.012 * RATE)
		for i in mini(cn, n):
			var t := float(i) / RATE
			var x := rng.randf_range(-1.0, 1.0)
			lp += (x - lp) * (0.15 + 0.8 * bright)
			lp2 += (lp - lp2) * 0.5
			var hp := lp - lp2 * (0.3 + 0.7 * bright) # brighter = more of the top end
			var env: float
			if kind == "stop":
				env = minf(1.0, t / 0.002) * exp(-maxf(0.0, t - 0.002) / 0.006)
			else:
				env = minf(1.0, t / 0.01) * clampf((cn - i) / (0.012 * RATE), 0.0, 1.0)
			b[i] += hp * amp * env
	for j in vn:
		var i := vs + j
		var t := float(j) / RATE
		var u := t / (vn / float(RATE))
		jit += (rng.randf_range(-1.0, 1.0) - jit) * 0.02
		vib_ph += TAU * float(tb["vib"][1]) / RATE
		var hz := f0 * (1.0 + float(tb["fall"]) * (0.5 - u)) * (1.0 + float(tb["vib"][0]) * sin(vib_ph)) * (1.0 + float(tb["jit"]) * jit * 4.0)
		ph += TAU * hz / RATE
		# formants: from the consonant's locus into the vowel, across to the second vowel, toward a closing consonant
		var g := smoothstep(0.0, trans, t) if kind != "none" else 1.0
		var mix := smoothstep(0.35, 0.8, u)
		var f := [lerpf(float(v1[0]), float(v2[0]), mix), lerpf(float(v1[1]), float(v2[1]), mix), lerpf(float(v1[2]), float(v2[2]), mix)]
		if kind != "none":
			f[0] = lerpf(280.0, f[0], g)
			f[1] = lerpf(float(cd[0]), f[1], g)
		if kind == "liquid":
			f[2] = lerpf(1700.0 if c == "r" else 2600.0, f[2], g)
		var tail_t := vn / float(RATE) - t
		if coda != "" and tail_t < coda_t:
			var q := 1.0 - tail_t / coda_t
			f[0] = lerpf(f[0], 300.0, q)
			f[1] = lerpf(f[1], float(CONS[coda][0]), q)
		var s := _voiced(ph, hz, f, fk, float(tb["tilt"]))
		if float(tb["chorus"][1]) > 0.0:
			ph2 += TAU * hz * float(tb["chorus"][0]) / RATE
			s += _voiced(ph2, hz * float(tb["chorus"][0]), f, fk * 1.05, float(tb["tilt"])) * float(tb["chorus"][1])
		# rasp: every other period weaker (a subharmonic), as in vocal fry
		if float(tb["fry"]) > 0.0:
			s *= 1.0 - float(tb["fry"]) * 0.5 * (1.0 + cos(ph * 0.5))
		s += rng.randf_range(-1.0, 1.0) * float(tb["breath"]) * (0.6 + 0.4 * sin(ph))
		# envelope: nasals and liquids hum in quieter; a closing consonant dips the voice
		var att := 0.006 if kind in ["stop", "none"] else 0.018
		var env := smoothstep(0.0, att, t) * smoothstep(0.0, 0.022, tail_t)
		if kind == "nasal" or kind == "liquid":
			env *= lerpf(0.45, 1.0, g)
		if coda != "" and tail_t < coda_t:
			env *= lerpf(1.0, 0.35, 1.0 - tail_t / coda_t)
		if float(tb["ring"][1]) > 0.0:
			s *= 1.0 - float(tb["ring"][1]) * (0.5 + 0.5 * sin(TAU * float(tb["ring"][0]) * t))
		b[i] += s * env * 0.35
	# a closing stop: a little release burst at the very end
	if coda in ["t", "k"]:
		var start := n - int(0.02 * RATE) - int(0.01 * RATE)
		var lp := 0.0
		for i in int(0.01 * RATE):
			lp += (rng.randf_range(-1.0, 1.0) - lp) * 0.7
			b[start + i] += lp * 0.18 * exp(-float(i) / (0.003 * RATE))
	b = _radio(b, float(tb["band"][0]), float(tb["band"][1]))
	# ends at silence both sides: a 3 ms fade in, 6 ms out after the filters (no clicks)
	var fi := int(0.003 * RATE)
	var fo := int(0.006 * RATE)
	for i in fi:
		b[i] *= float(i) / fi
	for i in fo:
		b[n - 1 - i] *= float(i) / fo
	return b


## A glottal buzz through the formants: harmonics up to 4 kHz weighted by how near each lies to F1-F3.
func _voiced(ph: float, hz: float, f: Array, fk: float, tilt: float) -> float:
	var s := 0.0
	var h := 1
	while h * hz < 4000.0:
		var fh := h * hz
		var w := 0.0
		for j in 3:
			var bw := 70.0 + j * 70.0
			w += exp(-pow((fh - float(f[j]) * fk) / bw, 2.0)) * (1.0 - j * 0.3)
		s += sin(ph * h) * (w + 0.03) / pow(h, tilt * 0.5)
		h += 1
	return s


## The radio: a band (two-pole high and low passes) and a soft limit, as a small speaker would.
func _radio(b: PackedFloat32Array, lo: float, hi: float) -> PackedFloat32Array:
	b = _biquad(b, lo, true)
	b = _biquad(b, lo, true)
	b = _biquad(b, hi, false)
	b = _biquad(b, hi, false)
	var peak := 0.0
	for x in b:
		peak = maxf(peak, absf(x))
	var g := 1.6 / maxf(peak, 1e-4)
	for i in b.size():
		b[i] = tanh(b[i] * g) / tanh(1.6)
	return b


func _biquad(b: PackedFloat32Array, fc: float, high: bool) -> PackedFloat32Array:
	var w0 := TAU * fc / RATE
	var al := sin(w0) / (2.0 * 0.707)
	var cw := cos(w0)
	var b0: float
	var b1: float
	var b2: float
	if high:
		b0 = (1.0 + cw) / 2.0
		b1 = -(1.0 + cw)
		b2 = b0
	else:
		b0 = (1.0 - cw) / 2.0
		b1 = 1.0 - cw
		b2 = b0
	var a0 := 1.0 + al
	var a1 := -2.0 * cw
	var a2 := 1.0 - al
	var o := PackedFloat32Array()
	o.resize(b.size())
	var x1 := 0.0
	var x2 := 0.0
	var y1 := 0.0
	var y2 := 0.0
	for i in b.size():
		var y := (b0 * b[i] + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2) / a0
		x2 = x1
		x1 = b[i]
		y2 = y1
		y1 = y
		o[i] = y
	return o


func _buf(seconds: float) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(int(seconds * RATE))
	return b


## Peak at -3 dBFS, 16-bit; prints peak, RMS and the first and last samples (0 = no click).
func _save(path: String, b: PackedFloat32Array, label: String) -> void:
	var peak := 0.0
	var sq := 0.0
	for x in b:
		peak = maxf(peak, absf(x))
		sq += x * x
	var g := 0.708 / maxf(peak, 1e-6)
	var bytes := PackedByteArray()
	bytes.resize(b.size() * 2)
	for i in b.size():
		bytes.encode_s16(i * 2, int(clampf(b[i] * g, -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = bytes
	w.save_to_wav(ProjectSettings.globalize_path(path))
	var rms := sqrt(sq / b.size()) * g
	print("%-10s %4d ms  peak %.1f dBFS  rms %.1f dBFS  ends %d / %d" % [label, int(b.size() * 1000.0 / RATE),
			20.0 * log(0.708) / log(10.0), 20.0 * log(maxf(rms, 1e-6)) / log(10.0),
			bytes.decode_s16(0), bytes.decode_s16(bytes.size() - 2)])


## One line typed and spoken, mixed from the saved syllables as the game would play them.
func _demo(voice: String, text: String, out: String, who: String) -> void:
	var vk := Voice.key(voice)
	var sets: Array = []
	for k in Voice.COUNT:
		var w := AudioStreamWAV.load_from_file(ProjectSettings.globalize_path(OUT + "%s_%d.wav" % [vk, k]))
		var f := PackedFloat32Array()
		f.resize(w.data.size() / 2)
		for i in f.size():
			f[i] = w.data.decode_s16(i * 2) / 32767.0
		sets.append(f)
	# when each character shows: one every 1/TYPE_RATE s, plus the rest after punctuation; "|" starts the next line
	# (the reply after a choice) 0.9 s later
	var lines := text.split("|")
	var starts := PackedFloat32Array()
	var t := 0.3
	var ats: Array = []
	for ln in lines:
		var at := PackedFloat32Array()
		for i in ln.length():
			at.append(t)
			t += 1.0 / TYPE_RATE + Voice.pause_after(ln[i])
		ats.append(at)
		t += 0.9
	var mix := _buf(t)
	var vol := pow(10.0, float(Voice.VOICES[vk]["db"]) / 20.0)
	var played := 0
	var planned := 0
	for li in lines.size():
		var at: PackedFloat32Array = ats[li]
		var plan := Voice.plan(voice, lines[li], who)
		planned += plan.size()
		var last := -10.0
		for e: Array in plan:
			var st := at[int(e[0])]
			if st - last < Voice.MIN_GAP:
				continue
			last = st
			played += 1
			var src: PackedFloat32Array = sets[int(e[1])]
			var p := float(e[2])
			var o := int(st * RATE)
			var j := 0.0
			while int(j) < src.size() - 1 and o < mix.size():
				var a := int(j)
				mix[o] += lerpf(src[a], src[a + 1], j - a) * vol
				j += p
				o += 1
	var peak := 0.0
	var sq := 0.0
	var on := 0
	for x in mix:
		peak = maxf(peak, absf(x))
		if absf(x) > 0.003:
			sq += x * x
			on += 1
	var bytes := PackedByteArray()
	bytes.resize(mix.size() * 2)
	for i in mix.size():
		bytes.encode_s16(i * 2, int(clampf(mix[i], -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = bytes
	w.save_to_wav(out)
	print("demo %s: %d syllables of %d planned, %.2f s, peak %.1f dBFS, rms while sounding %.1f dBFS (%s), ends %d / %d" % [vk, played, planned, mix.size() / float(RATE),
			20.0 * log(maxf(peak, 1e-6)) / log(10.0), 20.0 * log(maxf(sqrt(sq / maxi(on, 1)), 1e-6)) / log(10.0),
			"CLIPS" if peak >= 1.0 else "no clipping", bytes.decode_s16(0), bytes.decode_s16(bytes.size() - 2)])
