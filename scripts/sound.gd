class_name Sound
extends Node
## Music, effects and the engine, plus the rules every sound in the game keeps (the voices too, scripts/voice.gd).
## The autoload `Sounds` (project.godot, before `Voices`) is `Sound.me`. Files come from the audio workshop (the
## sound agent's, C:\Projects\AudioWorkshop\sirocco, its list of what each is for); the balance between them is baked
## into the files, so they play at 0 dB here unless a row below says otherwise.
##
## Rules:
## - Buses Music, Effects and Voices under Master, each with its own level (`set_level`, kept in user://settings.cfg
##   [sound] music / effects / voices, 0..1) and one mute for all (`set_muted`, [sound] muted: the mute key).
## - Nothing sounds before the first press (browsers start audio only after one); the master bus is muted while
##   muted, while the window has lost focus and while the page is hidden (visibilitychange and pagehide: another tab,
##   a locked phone, the arcade hiding or closing the game), and back on return.
## - Effects are loaded at start (small) and, on the web, handed to the browser as samples there, so none stutters
##   the first time it plays. At most FX_PLAYERS at once, each sound at most its `max`, never closer than its `gap`.
## - Music is streamed (decoded as it plays, never held whole in memory) and loaded one track at a time when first
##   wanted, after the title is up. Fades only, never a cut (`_change`, after the sound agent's notes): flying
##   resumes where it stopped, battle and shops start from their top. Flying in flight, battle while
##   Fight.in_fight() (the battle_start sting, battle 1.667 s into it; the battle_end sting, flying back from 5 s), in
##   port the setting of the faction that holds it (shop_ossuren for Sol, Corith and unclaimed ports). The music dips
##   DUCK dB while someone speaks.
## - The engine: two loops (engine_low, engine_high) crossfaded and pitched by speed, lower for big hulls, the fold's
##   charge, loop and drop-out by the drive's state; only in flight.
## Hooks are read from the game, not added to other agents' files: signals where they exist (Piracy, TalkBox,
## TradeExchange, CardTow), otherwise each frame's state (Main's state and bullets, the fold drive, the console's
## keys, lever and fire dome, the notice projector); every button press is a tap. Picks and numbers Claude's.

const DIR := "res://assets/sounds/"
const SAVE := "user://settings.cfg"
const BUSES := ["Music", "Effects", "Voices"]
const LEVEL_DEFAULT := {"music": 1.0, "effects": 1.0, "voices": 1.0}
const FX_PLAYERS := 10
const FADE := 2.0 # seconds of a music crossfade
const DUCK := -5.0 # dB on the music while someone speaks
const ENGINE_DB := 0.0 # the engine (its level is baked in: the idle hum barely there on a phone)
const BIG_GAP := 0.3 # seconds: one big explosion at a time
const DIP := -3.0 # dB off the music under a big moment
const DIP_TIME := 0.6
const HEAR := 450.0 # other ships' shots are heard within this (m), fainter with distance

## Effects: `db` extra level, `gap` least seconds between two, `max` at once, `pitch` random spread, `alt` a sound
## to use while this one's files are missing.
const FX := {
	"laser_player": {"gap": 0.04, "max": 3, "pitch": 0.03},
	"laser_enemy": {"gap": 0.05, "max": 3, "pitch": 0.04},
	"shield_hit": {"gap": 0.06, "max": 2, "pitch": 0.05},
	"shield_break": {"max": 1},
	"hand_lost": {"max": 1},
	"key": {"gap": 0.03, "max": 2, "pitch": 0.04},
	"fire_dome": {"gap": 0.05, "max": 1, "pitch": 0.03},
	"lever_up": {"max": 1},
	"lever_down": {"max": 1},
	"tap": {"gap": 0.04, "max": 2, "pitch": 0.04},
	"confirm": {"max": 1},
	"refused": {"gap": 0.2, "max": 1},
	"card_pick": {"gap": 0.05, "max": 2, "pitch": 0.04},
	"spark": {"gap": 0.05, "max": 2, "pitch": 0.03}, # (a derelict; a trap's even 1.5 s beat comes from its sparks, kept as is)
	"trap_sprung": {"gap": 1.0, "max": 1},
	"page": {"alt": "key", "alt_pitch": 1.35, "gap": 0.05, "max": 1}, # (the radar glass turning a page: the key's tick, higher)
	"card_deal": {"gap": 0.04, "max": 3, "pitch": 0.04},
	"card": {"gap": 0.04, "max": 3, "pitch": 0.05},
	"card_land": {"gap": 0.05, "max": 2, "pitch": 0.04},
	"coins_pay": {"max": 1, "pitch": 0.03},
	"coins_gain": {"max": 1, "pitch": 0.03},
	"spice_burn": {"gap": 0.1, "max": 2, "pitch": 0.03},
	"dock": {"max": 1},
	"launch": {"max": 1},
	"holo_on": {"max": 1},
	"holo_off": {"max": 1},
	"notice_on": {"gap": 0.3, "max": 1},
	"fold_charge": {"max": 1},
	"explosion": {"gap": 0.08, "max": 2, "pitch": 0.04},
	"explosion_small": {"gap": 0.08, "max": 2, "pitch": 0.06},
	"fold_open": {"max": 1},
	"fold_drop": {"max": 1},
	"coin_tick": {"gap": 0.03, "max": 2},
}
const SCORE_RISE := 0.06
const SCORE_GAP := 0.6 # s without a beat: the next one starts a new sum
const LOOPS := ["engine_low", "engine_high", "fold_loop", "derelict_loop"]
const WRECK_NEAR := 60.0 # derelict creak at full within this of a wreck's centre ...
const WRECK_FAR := 420.0 # ... and gone by this (their sparks and smoke stop there too)
const MUSIC := ["flying", "battle", "shop_ossuren", "shop_vael", "shop_karst", "shop_nacre"]
const SHOP_OF := ["shop_ossuren", "shop_vael", "shop_karst", "shop_nacre"] # by Data.FACTIONS index

static var me: Sound

var muted := false
var trace := false # print each sound as it starts (tools)
var tool := false # a tool's run: sound on from the start and when its window is not focused (recordings)
var clock := 0.0 # seconds of play (frame time, so a fixed-rate recording keeps its timing)
var levels := LEVEL_DEFAULT.duplicate()
var _unlocked := false
var _away := false
var _js_cb: JavaScriptObject
var _fx := {} # name -> [AudioStream]
var _last := {} # name -> seconds
var _pool: Array[AudioStreamPlayer] = []
var _playing := {} # player -> name
var _loops := {} # name -> AudioStreamPlayer
var _mus: Array[AudioStreamPlayer] = []
var _mus_name := ["", ""]
var _cur := 0 # which of _mus is the one wanted
var _fade := [60.0, 60.0] # each music player's fade, dB a second
var _fade_in := 0.0
var _start_at := -1.0 # the wanted track starts then (after a sting)
var _sting: AudioStreamPlayer # battle_start / battle_end
var _tracks := {} # name -> AudioStream (loaded)
var _resume := {} # name -> seconds
var _want := ""
var _duck := 0.0
var _music_ok := false # the title is up: music may load
var _main: Node
var _state := -1
var _fight := false
var _fold := 0
var _seen := {} # bullet node id -> true
var _console_press := {}
var _dock_press := 0.0
var _fire := false
var _kick := 0.0
var _notice := false
var _approve_at := -1.0 # when accept was pressed with nothing paid yet
var _paid_at := -1.0 # and when a deal last paid: before this hears of the press, as the page's own handler runs first
var _dip_until := -1.0
var _score_n := 0 # beats of the sale scoring now, and when the last one came
var _score_at := -10.0
var _np: Node # the notice projector (flight_overlay.gd makes it)
## Web memory checks only (the page's ?snd=off|nomusic|nofx): parts of the sound left out, to see what they cost.
var _diag := ""
var _wrecks: Node # the derelicts (main.lanes.piracy.wrecks), found by their signals
var _sprung_at := -10.0
var _page := -1
var _mem_at := 0.0


static func off() -> bool:
	return me == null or me.muted or (me._away and not me.tool) or not me._unlocked


static func is_muted() -> bool:
	return me != null and me.muted


## The mute key: all sound off or on, kept.
static func set_muted(value: bool) -> void:
	if me == null:
		return
	me.muted = value
	me._save()
	me._apply()


## A bus's level, 0..1 ("music", "effects", "voices"), kept.
static func set_level(bus: String, v: float) -> void:
	if me == null or not me.levels.has(bus):
		return
	me.levels[bus] = clampf(v, 0.0, 1.0)
	me._save()
	me._apply_levels()


## Plays effect `name` (missing files are skipped): `db` added, `pitch` times its own.
static func play(name: String, db := 0.0, pitch := 1.0) -> void:
	if me != null:
		me._play(name, db, pitch)


## A ship blown up at `pos` (Main._blast): a fighter-sized one small; fainter with distance from your ship.
static func blast(pos: Vector3, size: float) -> void:
	if me == null or me._main == null or not is_instance_valid(me._main) or (me._main as Main).ship == null:
		return
	var d := pos.distance_to((me._main as Main).ship.global_position)
	if d >= HEAR * 2.0:
		return
	# one big bang at a time: a second within BIG_GAP plays small (the workshop's rule, so a pile-up never clips)
	var big := size >= 6.0 and me.clock - float(me._last.get("explosion", -10.0)) >= BIG_GAP
	play("explosion" if big else "explosion_small", -20.0 * log(maxf(d, 80.0) / 80.0) / log(10.0))
	if big:
		me.dip()


## The battle music steps back DIP dB for DIP_TIME under a big moment (an explosion, a shield giving out).
func dip() -> void:
	_dip_until = clock + DIP_TIME


func _ready() -> void:
	me = self
	process_mode = Node.PROCESS_MODE_ALWAYS
	for b: String in BUSES:
		if AudioServer.get_bus_index(b) < 0:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, b)
			AudioServer.set_bus_send(i, "Master")
	# a limiter on the master, so stacked loud moments (a kill, the battle_end sting, your guns) never clip. (Web
	# effects play as browser samples, which skip bus effects: there the files' own headroom has to do it.)
	var lim := AudioEffectHardLimiter.new()
	lim.ceiling_db = -1.0
	AudioServer.add_bus_effect(0, lim)
	var cfg := ConfigFile.new()
	if cfg.load(SAVE) == OK:
		muted = bool(cfg.get_value("sound", "muted", false))
		for k: String in levels:
			levels[k] = float(cfg.get_value("sound", k, levels[k]))
	if OS.has_feature("web"):
		var q := str(JavaScriptBridge.eval("location.search", true))
		for d in ["off", "nomusic", "nofx"]:
			if ("snd=" + d) in q:
				_diag = d
	if _diag == "off":
		muted = true
		set_process(false)
		return
	for n: String in (FX if _diag != "nofx" else {}):
		_fx[n] = _load_set("sfx/" + n)
	for n: String in (LOOPS if _diag != "nofx" else []):
		var set := _load_set("sfx/" + n)
		if set.is_empty():
			continue
		var st: AudioStream = set[0]
		if st is AudioStreamWAV:
			st = _seamless(st as AudioStreamWAV)
		var p := AudioStreamPlayer.new()
		p.bus = "Effects"
		p.stream = st
		p.volume_db = -80.0
		add_child(p)
		_loops[n] = p
	for i in FX_PLAYERS:
		var p := AudioStreamPlayer.new()
		p.bus = "Effects"
		add_child(p)
		_pool.append(p)
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.bus = "Music"
		p.playback_type = AudioServer.PLAYBACK_TYPE_STREAM # (never decoded whole into the page's memory)
		p.volume_db = -80.0
		add_child(p)
		_mus.append(p)
	_sting = AudioStreamPlayer.new()
	_sting.bus = "Music"
	_sting.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	add_child(_sting)
	if OS.has_feature("web"):
		_js_cb = JavaScriptBridge.create_callback(_on_visibility)
		JavaScriptBridge.get_interface("document").addEventListener("visibilitychange", _js_cb)
		JavaScriptBridge.get_interface("window").addEventListener("pagehide", _js_cb)
		# every effect handed to the browser now, so the first play doesn't stall on it
		for n: String in _fx:
			for st: AudioStream in _fx[n]:
				AudioServer.register_stream_as_sample(st)
		for n: String in _loops:
			AudioServer.register_stream_as_sample(_loops[n].stream)
	get_tree().node_added.connect(_on_node)
	_apply_levels()
	_apply()
	_hook_tree.call_deferred(get_tree().root)
	# music loads only once the first screen is up
	get_tree().create_timer(1.5, true, false, true).timeout.connect(func() -> void: _music_ok = true)


## A loop that joins without a tick: Godot's mixer reads a few samples past the loop's end (its interpolation) and
## finds silence there, which ticked at every join (measured: a step 7-8x the loop's usual at each 4 s). So a copy
## with the loop's first samples written again after its end, the loop still ending where the file did. The loops
## import as plain 16-bit (compress/mode=0 in their .import) so the data can be read.
func _seamless(st: AudioStreamWAV) -> AudioStreamWAV:
	if st.format != AudioStreamWAV.FORMAT_16_BITS or st.stereo:
		st.loop_mode = AudioStreamWAV.LOOP_FORWARD
		return st
	var n := st.data.size() / 2
	var out := st.duplicate() as AudioStreamWAV
	var d := st.data.duplicate()
	d.append_array(st.data.slice(0, 64 * 2))
	out.data = d
	out.loop_mode = AudioStreamWAV.LOOP_FORWARD
	out.loop_begin = 0
	out.loop_end = n
	return out


func _load_set(base: String) -> Array:
	var out: Array = []
	for path in [DIR + base + ".wav", DIR + base + ".ogg"]:
		if ResourceLoader.exists(path):
			out.append(load(path))
	for k in range(1, 9):
		var path := DIR + "%s_%d.wav" % [base, k]
		if not ResourceLoader.exists(path):
			break
		out.append(load(path))
	return out


func _save() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SAVE)
	cfg.set_value("sound", "muted", muted)
	for k: String in levels:
		cfg.set_value("sound", k, levels[k])
	cfg.save(SAVE)


func _apply_levels() -> void:
	for k: String in levels:
		var i := AudioServer.get_bus_index(k.capitalize())
		if i >= 0:
			var v := float(levels[k])
			AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.0001)) + (_duck if k == "music" else 0.0))
			AudioServer.set_bus_mute(i, v <= 0.001)


func _apply() -> void:
	var o := off()
	AudioServer.set_bus_mute(0, o)
	if o:
		for p in _pool:
			p.stop()
		if Voice.me != null:
			Voice.me.silence()


func _input(e: InputEvent) -> void:
	if _unlocked:
		return
	if (e is InputEventScreenTouch or e is InputEventMouseButton or e is InputEventKey) and e.is_pressed():
		_unlocked = true
		_apply()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_WINDOW_FOCUS_OUT:
			_set_away(true)
		NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_APPLICATION_RESUMED, NOTIFICATION_WM_WINDOW_FOCUS_IN:
			_set_away(false)


func _on_visibility(_args: Array) -> void:
	_set_away(String(JavaScriptBridge.get_interface("document").visibilityState) != "visible")


func _set_away(v: bool) -> void:
	if v == _away:
		return
	_away = v
	_apply()


# ---------------------------------------------------------------- effects

func _play(name: String, db: float, pitch: float) -> void:
	if off() or not FX.has(name):
		return
	var row: Dictionary = FX[name]
	var set: Array = _fx.get(name, [])
	if set.is_empty() and row.has("alt"):
		set = _fx.get(row["alt"], [])
		pitch *= float(row.get("alt_pitch", 1.0))
	if set.is_empty():
		return
	var now := clock
	if now - float(_last.get(name, -10.0)) < float(row.get("gap", 0.0)):
		return
	var at_once := 0
	var free: AudioStreamPlayer = null
	var oldest: AudioStreamPlayer = null
	for p in _pool:
		if p.playing:
			if _playing.get(p, "") == name:
				at_once += 1
			if oldest == null or p.get_playback_position() > oldest.get_playback_position():
				oldest = p
		elif free == null:
			free = p
	if at_once >= int(row.get("max", 2)):
		return
	if free == null:
		free = oldest # (the cap: the longest-playing gives way)
	_last[name] = now
	var spread := float(row.get("pitch", 0.0))
	free.stream = set[randi() % set.size()]
	free.volume_db = float(row.get("db", 0.0)) + db
	free.pitch_scale = pitch * (1.0 + randf_range(-spread, spread))
	free.play()
	_playing[free] = name
	if trace:
		print("SOUND %.2f %s" % [now, name])


# ---------------------------------------------------------------- hooks

func _hook_tree(n: Node) -> void:
	_on_node(n)
	for c in n.get_children():
		_hook_tree(c)


func _on_node(n: Node) -> void:
	# a node can reach here twice (node_added and the first walk of the tree): hook it once, or its sounds play double
	if n.has_meta("_sound_hooked"):
		return
	n.set_meta("_sound_hooked", true)
	if n is BaseButton:
		var b := n as BaseButton
		if not b.pressed.is_connected(_on_button):
			b.pressed.connect(_on_button.bind(b))
	elif n is Main:
		_main = n
	elif n is Piracy:
		var pr := n as Piracy
		pr.shield_hit.connect(func(_a: float) -> void: play("shield_hit"))
		pr.shield_broke.connect(func() -> void:
			play("shield_break")
			dip())
		pr.downed.connect(func(_by: String) -> void: play("hand_lost"))
	elif n is TalkBox:
		var tb := n as TalkBox
		tb.speaker.connect(func(_s: Dictionary) -> void: play("holo_on"))
		tb.folded.connect(func() -> void: play("holo_off"))
	elif n is TradeExchange:
		var te := n as TradeExchange
		te.cue.connect(_on_cue)
		te.paid.connect(func(a: int, b: int) -> void:
			_approve_at = -1.0
			_paid_at = clock
			play("confirm")
			play("coins_gain" if b >= a else "coins_pay"))
	elif n is NoticeProjector:
		_np = n
	elif n.has_signal("sprung") and n.has_signal("spark") and n.has_method("nearby"): # Derelicts (acd1e's)
		_wrecks = n
		n.connect("spark", func(at: Vector3) -> void: play("spark", _far_db(at)))
		n.connect("taken", func(_at: Vector3) -> void: play("card_pick"))
		n.connect("sprung", func(_at: Vector3) -> void:
			_sprung_at = clock
			play("trap_sprung"))
	elif n is CardTow:
		(n as CardTow).card_arrived.connect(func(_c: int, _at: Vector2) -> void: play("spice_burn"))


func _on_button(b: BaseButton) -> void:
	if b.name == "Approve":
		if _paid_at != clock: # (this very press has paid: the clock stands still within a frame)
			_approve_at = clock # (no payment within a moment: refused)
		return
	play("tap")


func _on_cue(what: String) -> void:
	match what:
		"card":
			play("card_deal")
		"cross":
			play("card")
		"land":
			play("card_land")
		"lock":
			play("key", -4.0)
		"burn":
			play("spice_burn")
		"base": # (a sale scoring: a coin a card, a key a part, each a little higher than the last)
			play("coin_tick", 0.0, _score_step())
		"mult":
			play("key", -5.0, _score_step())
		"prize":
			play("confirm", -4.0)
		"total":
			play("card_land", -2.0)
			_score_n = 0


## The pitch of the next beat of a sale scoring: up SCORE_RISE a beat to a fifth at most, from the start again at a new sum.
func _score_step() -> float:
	if clock - _score_at > SCORE_GAP:
		_score_n = 0
	_score_at = clock
	_score_n += 1
	return minf(1.0 + SCORE_RISE * (_score_n - 1), 1.5)


# ---------------------------------------------------------------- each frame

func _process(delta: float) -> void:
	clock += delta
	if OS.has_feature("web") and clock - _mem_at > 1.0: # (Godot's own count and peak, for the page's memory checks)
		_mem_at = clock
		JavaScriptBridge.eval("window.__gmem=[%d,%d]" % [OS.get_static_memory_usage(), OS.get_static_memory_peak_usage()])
	if _approve_at > 0.0 and clock - _approve_at > 0.15:
		_approve_at = -1.0
		play("refused")
	if _main != null and is_instance_valid(_main):
		_read_game()
	_step_music(delta)
	var speak := Voice.me != null and Voice.me.speaking()
	var d := move_toward(_duck, DUCK if speak else 0.0, delta * (30.0 if speak else 8.0))
	if d != _duck:
		_duck = d
		_apply_levels()


func _read_game() -> void:
	var m := _main as Main
	var st: int = m.state
	if st != _state:
		if _state == Main.S.FLY and st == Main.S.PORT:
			play("dock")
		elif _state == Main.S.PORT and st == Main.S.FLY:
			play("launch")
		_state = st
	var fight := false
	if m.lanes != null and m.lanes.piracy != null and m.lanes.piracy.fight != null:
		fight = m.lanes.piracy.fight.in_fight()
	if fight != _fight:
		if trace:
			print("FIGHT %s" % fight)
		_fight = fight
	# music
	match st:
		Main.S.PORT:
			var f := Data.planet_faction(m.docked_at) if m.docked_at >= 0 else -1
			_want_music(SHOP_OF[f] if f >= 0 and f < SHOP_OF.size() else "shop_ossuren")
		Main.S.END:
			_want_music("")
		_:
			_want_music("battle" if fight else "flying")
	_read_shots(m)
	_read_desk(m)
	_engine(m)


## Fainter with distance from your ship, as the blasts are.
func _far_db(at: Vector3) -> float:
	if _main == null or not is_instance_valid(_main) or (_main as Main).ship == null:
		return 0.0
	var d := at.distance_to((_main as Main).ship.global_position)
	return -20.0 * log(maxf(d, 80.0) / 80.0) / log(10.0)


func _read_shots(m: Main) -> void:
	var now := {}
	for b: Dictionary in m.bullets:
		var node: Node3D = b.get("node")
		if node == null:
			continue
		var id := node.get_instance_id()
		now[id] = true
		if _seen.has(id):
			continue
		if bool(b.get("mine", false)):
			play("laser_player")
		elif m.ship != null:
			var d := node.global_position.distance_to(m.ship.global_position)
			if d < HEAR:
				play("laser_enemy", -20.0 * log(maxf(d, 60.0) / 60.0) / log(10.0))
	_seen = now


func _read_desk(m: Main) -> void:
	var c = m.hud.console if m.hud != null else null
	if c == null:
		return
	var pr: Dictionary = c.get("_press") if c.get("_press") is Dictionary else {}
	for k: String in pr:
		var v := float(pr[k])
		if v > float(_console_press.get(k, 0.0)) + 0.5:
			play("key")
		_console_press[k] = v
	var dp := float(c.get("_dock_press")) if c.get("_dock_press") != null else 0.0
	if dp > _dock_press + 0.5:
		play("key")
	_dock_press = dp
	var fire_obj = c.get("fire")
	var f: bool = fire_obj != null and bool(fire_obj.get("held"))
	if f and not _fire:
		play("fire_dome")
	_fire = f
	var model = c.get("model")
	if model != null and model.get("_kick") != null:
		var k := float(model.get("_kick"))
		if k > _kick + 0.15:
			play("refused")
		_kick = k
	var scr = c.get("screen")
	if scr != null and scr.get("page") != null: # (the page tapped to, not the radar a fight brings up)
		var pg := int(scr.get("page"))
		if _page >= 0 and pg != _page:
			play("page", -6.0)
		_page = pg
	if _np != null and is_instance_valid(_np):
		var cur = _np.get("_cur")
		var on: bool = cur is Dictionary and not (cur as Dictionary).is_empty()
		if on and not _notice:
			play("notice_on")
		_notice = on


func _engine(m: Main) -> void:
	var flying: bool = m.state in [Main.S.FLY, Main.S.POPUP, Main.S.MAP] and m.ship != null and m.ship.visible
	var spd := 0.0
	var hk := 1.0
	var mode := 0
	if flying:
		spd = clampf(m.ship.speed / maxf(m.ship.max_speed, 1.0), 0.0, 1.2)
		hk = clampf(1.0 - (m.ship_size() - 2.5) / (5.83 - 2.5) * 0.25, 0.75, 1.0) # (x0.75 for the biggest, the Barge)
		if m.fold != null:
			mode = int(m.fold.mode)
	if mode != _fold:
		if mode == FoldDrive.F.CHARGE:
			play("lever_down") # (thrown)
			play("fold_charge")
		elif mode == FoldDrive.F.FOLD:
			play("fold_open")
		elif mode == FoldDrive.F.IDLE and _fold != FoldDrive.F.IDLE:
			if _fold == FoldDrive.F.FOLD:
				play("fold_drop")
			play("lever_up") # (let back up)
		_fold = mode
	var dt := get_process_delta_time()
	var fold_k := 1.0 if mode == FoldDrive.F.FOLD else 0.0
	var s1 := minf(spd, 1.0)
	# (pitch ranges as built: low 0.9-1.5, high 0.75-1.1, the fold loop held at 1; fold_loop cut in 0.1 s at the drop)
	_loop("engine_low", (1.0 - s1) if flying else 0.0, lerpf(0.9, 1.5, s1) * hk, dt, 2.0)
	_loop("engine_high", s1 if flying else 0.0, lerpf(0.75, 1.1, s1) * hk, dt, 2.0)
	_loop("fold_loop", fold_k if flying else 0.0, 1.0, dt, 2.0 if fold_k > 0.0 else 10.0)
	# a derelict's far fire and creaks, by the nearest one
	var wk := 0.0
	if flying and _wrecks != null and is_instance_valid(_wrecks):
		for w: Dictionary in _wrecks.call("nearby"):
			var dw := (w["pos"] as Vector3).distance_to(m.ship.global_position)
			wk = maxf(wk, 1.0 - smoothstep(WRECK_NEAR, WRECK_FAR, dw))
	_loop("derelict_loop", wk, 1.0, dt, 1.0)


func _loop(name: String, v: float, pitch: float, dt: float, rate: float) -> void:
	var p: AudioStreamPlayer = _loops.get(name)
	if p == null:
		return
	var cur := db_to_linear(p.volume_db - ENGINE_DB) if p.playing else 0.0
	var nv := move_toward(cur, v, dt * rate)
	if nv <= 0.001:
		if p.playing:
			p.stop()
		return
	if not p.playing and not off():
		p.play()
	p.volume_db = linear_to_db(nv) + ENGINE_DB
	p.pitch_scale = clampf(pitch, 0.3, 3.0)


# ---------------------------------------------------------------- music

## How each change of track goes (the sound agent's notes, LIST.md): `out` seconds for the old one to fade, `wait`
## before the new one starts, `in` its fade in (0: at full strength), `sting` a one-shot played at the change.
func _change(from: String, to: String) -> Dictionary:
	if to == "battle" and clock - _sprung_at < 3.0: # a trap: its own sting, the battle in from 0.6 s (LIST.md)
		return {"out": 0.5, "wait": maxf(0.0, 0.6 - (clock - _sprung_at)), "in": 0.0, "sting": ""}
	if to == "battle":
		return {"out": 0.8, "wait": 1.667, "in": 0.0, "sting": "battle_start"} # (battle.ogg 1.667 s into the sting)
	if from == "battle":
		return {"out": 0.2, "wait": 5.0, "in": 3.0, "sting": "battle_end"} # (its tail rings, then flying comes back)
	if to.begins_with("shop"):
		return {"out": 1.5, "wait": 0.0, "in": 0.6, "sting": ""}
	return {"out": FADE, "wait": 0.0, "in": FADE, "sting": ""}


func _want_music(name: String) -> void:
	if not _music_ok or _diag == "nomusic":
		return
	if name != "" and not _tracks.has(name):
		var path := DIR + "music/%s.ogg" % name
		if not ResourceLoader.exists(path):
			return
		_tracks[name] = load(path) # (a streamed ogg: only its packets, small and quick)
	_want = name


func _stinger(name: String) -> void:
	var path := DIR + "music/%s.ogg" % name
	if off() or not ResourceLoader.exists(path):
		return
	if not _tracks.has(name):
		_tracks[name] = load(path)
	_sting.stream = _tracks[name]
	_sting.play()


func _step_music(delta: float) -> void:
	var now := clock
	if _mus_name[_cur] != _want and _start_at < 0.0:
		var from: String = _mus_name[_cur]
		var ch := _change(from, _want)
		# the one playing fades out over `out`, keeping its place (flying and the shops resume; battle and shops
		# start from their top)
		var old := _cur
		_fade[old] = 60.0 / maxf(float(ch["out"]), 0.05)
		if _mus[old].playing and from != "":
			_resume[from] = _mus[old].get_playback_position()
		if String(ch["sting"]) != "":
			_stinger(ch["sting"])
		_cur = 1 - _cur
		_mus_name[_cur] = _want
		_fade_in = float(ch["in"])
		_start_at = now + float(ch["wait"])
		if trace:
			print("MUSIC %.2f %s -> %s" % [now, from, _want])
	if _start_at >= 0.0 and now >= _start_at:
		_start_at = -1.0
		var p := _mus[_cur]
		var name: String = _mus_name[_cur]
		if name != "" and _tracks.has(name):
			p.stream = _tracks[name]
			p.volume_db = 0.0 if _fade_in <= 0.0 else -60.0
			_fade[_cur] = 60.0 / maxf(_fade_in, 0.05)
			var from_s := 0.0 if name == "battle" or name.begins_with("shop") else float(_resume.get(name, 0.0))
			p.play(from_s)
		else:
			p.stop()
	for i in 2:
		var p := _mus[i]
		if not p.playing:
			continue
		var rate := float(_fade[i]) * delta
		if i == _cur and _start_at < 0.0:
			var top := DIP if clock < _dip_until else 0.0
			p.volume_db = move_toward(p.volume_db, top, maxf(rate, 30.0 * delta) if top < 0.0 else rate)
		else:
			p.volume_db = move_toward(p.volume_db, -60.0, rate)
			if p.volume_db <= -59.9:
				var nm: String = _mus_name[i]
				if nm != "" and i != _cur:
					_resume[nm] = p.get_playback_position()
				p.stop()
				if i != _cur:
					_mus_name[i] = ""
					# a shop's tune is let go once faded out (they start from the top anyway); flying and battle
					# stay, they come back often. Keeps at most ~2.5 MB of music in the page's memory.
					if nm.begins_with("shop") and nm != _want:
						p.stream = null
						_tracks.erase(nm)
