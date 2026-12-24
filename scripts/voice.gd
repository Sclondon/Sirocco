class_name Voice
extends Node
## Mumbled voices for the people who talk in the encounter box (the user, 2026-12-23: "They should speak banjo
## kazooie style"; then "Each character needs a unique voice"): a few nonsense syllables per character, chattering
## while their line types in, synthesised by `tools/render_voices.py` into `assets/sounds/voices/<voice>_<k>.wav`: no
## samples from anywhere. One voice a character: a house's trader and its officer ("Karst", "Karst_officer") share an
## accent and are two people; `key()` turns what the box calls a speaker into its voice. Who somebody is by name
## (`who`) moves their pitch, pace and favourite syllable a little, always the same way (`traits`); a mood ("hostile",
## "friendly", "pleading") moves pitch and pace only.
##
## The box calls `begin(voice, text, who, mood)` when a line starts, `shown(n)` as its characters appear (n shown so far),
## `stop()` when it is tapped through or closes. The syllables follow the typing: one about every few letters, a
## new one at a word's start, none over spaces and punctuation, a rise into a question. `pause_after(c)` is the rest
## the typing could take after a character (commas, full stops) so the voice breathes there too.
## `syllable(voice, k, pitch, length)` fires as each one plays, for the speaker's mouth.
## The narrator has no voice (`has(voice)` false). Voices, syllables and numbers are Claude's picks.
## The autoload `Voices` (project.godot) is `Voice.me`; call through `Voice.me` (`Voice` is the class, for its statics).
## Plays on the "Voices" bus. When anything may sound (the first press, mute, a hidden page) is Sound's (sound.gd).
## At most PLAYERS syllables at once.

signal syllable(voice: String, k: int, pitch: float, length: float)

const DIR := "res://assets/sounds/voices/"
const COUNT := 7 # syllables per voice
## Per voice: `every` letters between syllables (fewer = chattier), `beat` that gap's rhythm (shares of it, in turn),
## `mel` the tune (semitones, in turn), `fall` semitones lost a syllable along a sentence, `spread` how far each
## syllable wanders, `db` level (all as loud as the first set, by tools/render_voices.py measure). What each sounds
## like is in that tool (CAST).
const VOICES := {
	"pirate": {"every": 8, "beat": [1.0, 0.6, 1.5], "mel": [0, -1, 1], "fall": 0.3, "spread": 0.06, "db": -7.0},
	"trader": {"every": 6, "beat": [1.0], "mel": [0], "fall": 0.2, "spread": 0.07, "db": -6.6}, # (a free trader)
	"Ossuren": {"every": 13, "beat": [1.0, 1.0, 1.3], "mel": [0, 3, 5, 3, 0, -2], "fall": 0.0, "spread": 0.005, "db": -8.2},
	"Ossuren_officer": {"every": 12, "beat": [1.0], "mel": [0, 0, -2], "fall": 0.4, "spread": 0.02, "db": -5.5},
	"Karst": {"every": 13, "beat": [1.0, 1.2], "mel": [0, -1], "fall": 0.1, "spread": 0.03, "db": -4.0},
	"Karst_officer": {"every": 5, "beat": [1.0], "mel": [0], "fall": 0.0, "spread": 0.0, "db": -6.7},
	"Vael": {"every": 11, "beat": [1.0, 1.4, 0.8], "mel": [0, 2, -1, 4], "fall": 0.2, "spread": 0.03, "db": -5.5},
	"Vael_officer": {"every": 9, "beat": [0.7, 0.7, 1.6], "mel": [0, 0, -3], "fall": 0.0, "spread": 0.015, "db": -8.3},
	"Nacre": {"every": 5, "beat": [1.0, 1.0, 1.5], "mel": [0, 5, -2, 3, -4], "fall": 0.0, "spread": 0.04, "db": -7.0},
	"Nacre_officer": {"every": 7, "beat": [1.0, 0.8], "mel": [2, 0, -2], "fall": 0.2, "spread": 0.03, "db": -8.5},
	"keeper": {"every": 17, "beat": [1.0, 1.3], "mel": [0, -1], "fall": 0.5, "spread": 0.05, "db": -2.5},
	"Corith": {"every": 14, "beat": [1.0], "mel": [0, 0, 2, -3], "fall": 0.0, "spread": 0.005, "db": -4.5},
}
## Speakers the box names in other words: patrols are flown by officers, the first word of "Highliner Authority" and
## "The Throne". An envoy speaks as their house's trader.
const ALIAS := {"Ossuren patrol": "Ossuren_officer", "Karst patrol": "Karst_officer", "Vael patrol": "Vael_officer",
	"Nacre patrol": "Nacre_officer", "Corith patrol": "Corith", "Imperial patrol": "Corith", "Imperial": "Corith",
	"The": "Corith", "Highliner": "keeper", "Pirates": "pirate"}
## Moods: pitch and pace (letters between syllables) only.
const MOODS := {"": [1.0, 1.0], "hostile": [0.93, 0.85], "friendly": [1.05, 1.1], "pleading": [1.13, 0.78]}
const MIN_GAP := 0.075 # seconds between two syllables at the least
const PLAYERS := 3
const SALT := "24261" # (picked so the names in EncounterLines.NAMES come out apart: tools/voice_check.gd)
const AUTO_RATE := 64.0 # letters a second for say(), the encounter box's typing

static var me: Voice

var _fades := {}
var _auto := -1.0 # say(): seconds into a line that shows whole, typed here at the box's pace (-1: off)
var _auto_text := ""
var _sets := {}
var _pool: Array[AudioStreamPlayer] = []
var _next := 0
var _plan: Array = [] # [char index, k, pitch] in order
var _at := 0
var _voice := ""
var _last := -10.0
var _clock := 0.0 # seconds of play (frame time)


## The voice key for an encounter speaker ("pirate", a faction or house name, "keeper", "Corith"...): houses that
## no longer speak fall back to "trader", the narrator to "".
static func key(voice: String) -> String:
	if voice == "narrator" or voice == "":
		return ""
	voice = String(ALIAS.get(voice, voice))
	return voice if VOICES.has(voice) else "trader"


static func has(voice: String) -> bool:
	return key(voice) != ""


## Seconds the typing may rest after character c (the voice is silent through it).
static func pause_after(c: String) -> float:
	if c in [".", "!", "?"]:
		return 0.12
	if c in [",", ";", ":", "—"]:
		return 0.06
	return 0.0


## What a name does to its voice, the same every time: [pitch factor (within 5%), pace factor (within 8%), favourite
## syllable]. No name: none.
static func traits(who: String) -> Array:
	if who == "":
		return [1.0, 1.0, -1]
	var h := absi(hash([who, SALT]))
	return [1.0 + 0.05 * (float(h % 21) / 10.0 - 1.0), 1.0 + 0.08 * (float((h / 21) % 5) / 2.0 - 1.0), (h / 105) % COUNT]


## When each syllable plays: [char index, syllable k, pitch], for `text` in `voice`, `who` the speaker's name, `mood`
## one of MOODS. Same text, same plan.
static func plan(voice: String, text: String, who := "", mood := "") -> Array:
	var v: Dictionary = VOICES.get(key(voice), VOICES["trader"])
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([voice, text, who])
	var own := traits(who)
	var m: Array = MOODS.get(mood, MOODS[""])
	var base := float(own[0]) * float(m[0])
	var pace := float(v["every"]) * float(own[1]) * float(m[1])
	var beat: Array = v["beat"]
	var mel: Array = v["mel"]
	var out: Array = []
	var gap := 0.0 # letters to wait for the next syllable
	var since := 0 # letters since the last one
	var prev := -1
	var in_word := false
	var sent := 0 # syllables in this sentence (the tune starts again with each)
	for i in text.length():
		var c := text[i]
		var letter := c.to_upper() != c.to_lower() or (c >= "0" and c <= "9")
		if not letter:
			in_word = false
			if c in [".", "!", "?"]:
				# shape the sentence's last syllables: up into a question, down at a full stop
				var tail := [1.25, 1.1] if c == "?" else ([1.08] if c == "!" else [0.93])
				for t in tail.size():
					var j := out.size() - 1 - t
					if j >= 0 and j >= out.size() - sent:
						out[j][2] *= tail[t]
				sent = 0
				gap = 0.0
			continue
		since += 1
		var start := not in_word
		in_word = true
		if since >= gap or (start and since >= gap - maxf(2.0, pace * 0.25)):
			var k := int(own[2]) if int(own[2]) >= 0 and rng.randf() < 0.25 else rng.randi() % COUNT
			if k == prev:
				k = (k + 1 + rng.randi() % (COUNT - 1)) % COUNT
			prev = k
			var semi := float(mel[sent % mel.size()]) - float(v["fall"]) * mini(sent, 6)
			out.append([i, k, base * pow(2.0, semi / 12.0) * (1.0 + rng.randf_range(-1.0, 1.0) * float(v["spread"]))])
			gap = pace * float(beat[sent % beat.size()])
			sent += 1
			since = 0
	return out


func _ready() -> void:
	me = self
	process_mode = Node.PROCESS_MODE_ALWAYS
	for vk: String in VOICES:
		var set: Array = []
		for k in COUNT:
			var path := DIR + "%s_%d.wav" % [vk, k]
			if ResourceLoader.exists(path):
				set.append(load(path))
		if not set.is_empty():
			_sets[vk] = set
	for i in PLAYERS:
		var p := AudioStreamPlayer.new()
		p.bus = "Voices"
		add_child(p)
		_pool.append(p)


## The player's sound setting (the mute key's): all sound, kept by Sound. (Kept here for old callers.)
static func set_muted(value: bool) -> void:
	Sound.set_muted(value)


static func is_muted() -> bool:
	return Sound.is_muted()


## Someone spoke within the last moment (Sound lowers the music under it).
func speaking() -> bool:
	return _clock - _last < 0.35


## Sound went off (muted, the page hidden): the plan goes on (the mouths still move), only the sound stops.
func silence() -> void:
	for p in _pool:
		p.stop()


## A line that shows all at once (a card, a toast): spoken as if typed at the box's pace (AUTO_RATE letters a second,
## pause_after at commas and stops). Call stop() if it goes away early. A faction index is turned into its name.
func say(voice: Variant, text: String, who := "", mood := "") -> void:
	if voice is int:
		voice = String(Data.FACTIONS[voice]["name"]) if voice >= 0 and voice < Data.FACTIONS.size() else "trader"
	begin(String(voice), text, who, mood)
	_auto = 0.0
	_auto_text = text


func _process(dt: float) -> void:
	_clock += dt
	if _auto < 0.0:
		return
	_auto += dt
	var acc := 0.0
	var n := 0
	while n < _auto_text.length():
		acc += 1.0 / AUTO_RATE + pause_after(_auto_text[n])
		if acc > _auto:
			break
		n += 1
	shown(n)
	if n >= _auto_text.length():
		_auto = -1.0


## A line starts typing.
func begin(voice: String, text: String, who := "", mood := "") -> void:
	stop()
	_auto = -1.0
	_voice = key(voice)
	_plan = plan(voice, text, who, mood) if _sets.has(_voice) else []
	_at = 0


## `n` characters of the line are shown: speak every syllable due by then (at most one a frame, never closer than
## MIN_GAP: a skipped one is dropped, not queued).
func shown(n: int) -> void:
	var now := _clock
	var due := -1
	while _at < _plan.size() and int(_plan[_at][0]) < n:
		due = _at
		_at += 1
	if due < 0 or now - _last < MIN_GAP:
		return
	_last = now
	var e: Array = _plan[due]
	var v: Dictionary = VOICES[_voice]
	var set: Array = _sets[_voice]
	var st: AudioStreamWAV = set[int(e[1]) % set.size()]
	var length := st.get_length() / float(e[2])
	syllable.emit(_voice, int(e[1]), float(e[2]), length)
	if Sound.off():
		return
	var p := _pool[_next]
	_next = (_next + 1) % _pool.size()
	if _fades.has(p):
		(_fades[p] as Tween).kill()
		_fades.erase(p)
	p.stream = st
	p.pitch_scale = float(e[2])
	p.volume_db = float(v["db"])
	p.play()


## The line was tapped through or the box closed: no more syllables; the one sounding fades over 30 ms (a cut
## clicks).
func stop() -> void:
	_plan = []
	_auto = -1.0
	_at = 0
	for p in _pool:
		if p.playing and not _fades.has(p):
			var tw := create_tween()
			tw.tween_property(p, "volume_db", -60.0, 0.03)
			tw.tween_callback(p.stop)
			tw.tween_callback(func(): _fades.erase(p))
			_fades[p] = tw
