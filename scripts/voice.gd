class_name Voice
extends Node
## Mumbled voices for the people who talk in the encounter box (the user, 2026-12-23: "They should speak banjo
## kazooie style"): a few nonsense syllables per voice, chattering while their line types in. After the user's
## Cauldron (HubbleBubble's render_sounds.gd `_voices`, Sfx.say), synthesised here by `tools/render_voices.gd`
## into `assets/sounds/voices/<voice>_<k>.wav`: no samples from anywhere.
##
## The box calls `begin(voice, text, who)` when a line starts, `shown(n)` as its characters appear (n shown so far),
## `stop()` when it is tapped through or closes. The syllables follow the typing: one about every few letters, a
## new one at a word's start, none over spaces and punctuation, a rise into a question. `pause_after(c)` is the rest
## the typing could take after a character (commas, full stops) so the voice breathes there too.
## `syllable(voice, k, pitch, length)` fires as each one plays, for the speaker's mouth.
## The narrator has no voice (`has(voice)` false). Voices, syllables and numbers are Claude's picks.

signal syllable(voice: String, k: int, pitch: float, length: float)

const DIR := "res://assets/sounds/voices/"
const COUNT := 7 # syllables per voice
## Per voice: `every` letters between syllables (fewer = chattier), `pitch` the voice's playback pitch, `spread`
## how far each syllable wanders, `db` level. Synthesis (timbre) is in tools/render_voices.gd.
const VOICES := {
	"pirate": {"every": 6, "pitch": 1.0, "spread": 0.06, "db": -4.0},
	"trader": {"every": 5, "pitch": 1.0, "spread": 0.07, "db": -5.0},
	"Ossuren": {"every": 7, "pitch": 1.0, "spread": 0.04, "db": -5.0},
	"Vael": {"every": 6, "pitch": 1.0, "spread": 0.05, "db": -6.0},
	"Karst": {"every": 5, "pitch": 1.0, "spread": 0.02, "db": -5.0},
	"Nacre": {"every": 5, "pitch": 1.0, "spread": 0.1, "db": -6.0},
	"keeper": {"every": 6, "pitch": 1.0, "spread": 0.05, "db": -6.0},
	"Corith": {"every": 6, "pitch": 1.0, "spread": 0.03, "db": -5.0},
}
const MIN_GAP := 0.075 # seconds between two syllables at the least
const PLAYERS := 3

static var me: Voice

var muted := false
var _sets := {}
var _pool: Array[AudioStreamPlayer] = []
var _next := 0
var _plan: Array = [] # [char index, k, pitch] in order
var _at := 0
var _voice := ""
var _last := -10.0


## The voice key for an encounter speaker ("pirate", a faction or house name, "keeper", "Corith"...): houses that
## no longer speak fall back to "trader", the narrator to "".
static func key(voice: String) -> String:
	if voice == "narrator" or voice == "":
		return ""
	return voice if VOICES.has(voice) else "trader"


static func has(voice: String) -> bool:
	return key(voice) != ""


## Seconds the typing may rest after character c (the voice is silent through it).
static func pause_after(c: String) -> float:
	if c in [".", "!", "?"]:
		return 0.22
	if c in [",", ";", ":", "—"]:
		return 0.1
	return 0.0


## When each syllable plays: [char index, syllable k, pitch], for `text` in `voice`, `who` the speaker's name (its
## own pitch, a few per cent either way). Same text, same plan.
static func plan(voice: String, text: String, who := "") -> Array:
	var v: Dictionary = VOICES.get(key(voice), VOICES["trader"])
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([voice, text, who])
	var base := float(v["pitch"]) * (1.0 + 0.06 * (float(posmod(hash(who), 1000)) / 500.0 - 1.0))
	var every := int(v["every"])
	var out: Array = []
	var since := every # letters since the last syllable
	var prev := -1
	var in_word := false
	var sent := 0 # syllables in this sentence (pitch drifts down along it)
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
				since = every
			continue
		since += 1
		var start := not in_word
		in_word = true
		if since >= every or (start and since >= every - 2):
			var k := rng.randi() % COUNT
			if k == prev:
				k = (k + 1 + rng.randi() % (COUNT - 1)) % COUNT
			prev = k
			var p := base * (1.0 + rng.randf_range(-1.0, 1.0) * float(v["spread"])) * (1.0 - 0.012 * mini(sent, 6))
			out.append([i, k, p])
			sent += 1
			since = 0
	return out


func _ready() -> void:
	me = self
	process_mode = Node.PROCESS_MODE_ALWAYS
	for vk: String in VOICES:
		var set: Array = []
		for k in COUNT:
			set.append(load(DIR + "%s_%d.wav" % [vk, k]))
		_sets[vk] = set
	for i in PLAYERS:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)


## A line starts typing.
func begin(voice: String, text: String, who := "") -> void:
	stop()
	_voice = key(voice)
	_plan = plan(voice, text, who) if _voice != "" else []
	_at = 0


## `n` characters of the line are shown: speak every syllable due by then (at most one a frame, never closer than
## MIN_GAP: a skipped one is dropped, not queued).
func shown(n: int) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	var due := -1
	while _at < _plan.size() and int(_plan[_at][0]) < n:
		due = _at
		_at += 1
	if due < 0 or now - _last < MIN_GAP:
		return
	_last = now
	var e: Array = _plan[due]
	var v: Dictionary = VOICES[_voice]
	var st: AudioStreamWAV = _sets[_voice][int(e[1])]
	var length := st.get_length() / float(e[2])
	syllable.emit(_voice, int(e[1]), float(e[2]), length)
	if muted:
		return
	var p := _pool[_next]
	_next = (_next + 1) % _pool.size()
	p.stream = st
	p.pitch_scale = float(e[2])
	p.volume_db = float(v["db"])
	p.play()


## The line was tapped through or the box closed: no more syllables; the one sounding fades over 30 ms (a cut
## clicks).
func stop() -> void:
	_plan = []
	_at = 0
	for p in _pool:
		if p.playing:
			var tw := create_tween()
			tw.tween_property(p, "volume_db", -60.0, 0.03)
			tw.tween_callback(p.stop)
