class_name TradeDesk
extends Control
## The trade screen's lower part as one physical desk in the flight console's family (the user, 2026-12-23: "The trade
## panel should be in the 3d model style of the controls. The buttons on the bottom should be rounded like so, the
## trade button being in the center", then "The 3d spice gauge should go here"). The model is
## tools/build_trade_desk.py's (assets/models/trade_desk.glb, its baked atlas, and trade_desk.json: outlines and places
## in metres, X across and up from the screen's foot; 7.2 m is the canvas's width), drawn by the console's one unshaded
## shader through orthographic cameras in a few little views that share one world and are redrawn only on a change:
## - "foot": the desk under the lip (the three keys' housings, the money and hold glasses, the globe's collar);
## - the spice globe: FuelBubble's quad (the flight desk's), over the collar, its liquid's range fitted to the part that
##   shows over the trade key (_globe_level: empty a thin layer just over the key, the tank's share by height above);
## - "front": the trade key, its trim and the globe's claws, over the globe;
## - "tray": the lip with its card lamps, and the tray behind the hand (felt bed, posts, the arched rim);
## - the round keys, each in its own small view: the deal row's leave and accept, the lip's sets and sort.
## Upright they stack as modelled across the canvas (`lay_portrait`); held sideways the page puts the tray and the foot
## where it wants them (`lay_wide`), the tray stretched to its height.
## Symbols (teal, inlaid) are drawn in 2D over the keys. The money (the user, 2026-12-23: "There should be a spinning coin
## here in the center under the deal value, and slightly under that should be your money"): the crest, a round dark
## glass in a bronze ring set on the arch's rail at the middle, holds the flight desk's turning coin (Ledger's baked
## strip, Ledger._Coin: faster and brighter as money comes in, a turn back as it goes) with the money over its lower
## part, counting to a new sum, red while a pending deal (set_deal) would cost more than you have.
## The page's owner lays the rest out: the hand's feet on `lip_y()`, the deal keys' centres to `place`, and asks
## `key_at(point)` which key a touch is on (`press(key)` sinks it). Nothing here takes touches.

const MODEL := "res://assets/models/trade_desk.glb"
const ATLAS := "res://assets/console/trade_desk_atlas.png"
const LAYOUT := "res://assets/models/trade_desk.json"
const CONSOLE_SHADER := "res://shaders/console.gdshader"
const SHINE := {"ceramic": 0.12, "bronze": 0.6, "glass": 0.8, "felt": 0.0}
const FRONT := ["KeyTrade", "TradeTrim", "Claws"]
const ROUND := {"KeyLeave": 3, "KeyAccept": 4, "KeySets": 5, "KeySort": 6} # own views (render layers)
const PAGE_KEYS := ["KeyTrade", "KeyYard", "KeyShips"] # by PortUI's tab number
## The keys' medallions (DeskMedal, cut whole from the user's approved picture; leave wears a back arrow on a blank one, the user, 2026-12-26: "should be like a back arrow")
const SYMBOLS := {"KeyYard": "yard", "KeyTrade": "trade", "KeyShips": "ships", "KeyLeave": "blank", "KeyAccept": "accept"}
## Medallion sides in metres on the page keys (as big as each key allows); the round keys' medallions are their faces,
## the frame on the key's bronze rim (medal_side)
const SYMBOL_K := {"KeyTrade": 1.05, "KeyYard": 1.15, "KeyShips": 1.15}
const ROUND_RIM := 0.085 # m: a round key's bronze rim past its glass (tools/build_trade_desk.py round_key)
const OFF_K := 0.62 # brightness of a medallion not lit (the page keys not open, accept with no deal)
const TEAL := Color(0.45, 0.97, 0.87)
const LAMP_ON := Color(1.0, 0.62, 0.25)
const LAMP_FREE := Color(0.12, 0.28, 0.25)
const KEY_LIT := Color(0.012, 0.045, 0.038)
## The upright face bakes greyer than the flight desk's ceramic (lit from above there): lifted to match it (measured
## on the two pictures, 2026-12-23: ~157,148,134 against ~193,168,132)
const CERAMIC_WARM := Color(1.2, 1.1, 0.95)
const ACCEPT_LIT := Color(0.05, 0.22, 0.18) # the accept key's glass when a deal can be made (accept_lit)
const SINK := 0.06 # m a pressed key goes down
const SPLIT := 2.02 # m: the foot's view ends here, the tray's begins (just under the lip)
const GLOBE_EMPTY_OVER := 0.12 # m over the trade key's top (with its bezel) where the liquid stands with the tank empty
## A world's look on the ceramic (Skins: desert, glass, iron), as a tint
const TINTS := {"desert": Color(1, 1, 1), "glass": Color(0.86, 0.93, 1.06), "iron": Color(0.74, 0.76, 0.8)}
## The crest's coin and money, as shares of its glass's radius: the coin's radius and its middle's rise over the glass's,
## the money's middle under it and its font size. COUNT: s a new sum takes to count in.
const COIN_K := 0.9
const COIN_UP := 0.12
const MONEY_DOWN := 0.62
const MONEY_FONT := 0.98
const COUNT := 0.7
const MONEY_INK := Color(1.0, 0.93, 0.78)
const MONEY_SHORT := Color(1.0, 0.36, 0.28)

var main: Main
var layout: Dictionary
var bubble: FuelBubble
var page := 0

var _world: World3D
var _model: Node3D
var _views := {} # name -> [SubViewport, Camera3D, TextureRect]
var _xf := {} # "foot" / "tray" -> [world Rect2 (m), canvas Rect2]
var _extra := 0.0 # m the tray's arch is raised over the model's (its bed and posts stretched to it)
var _wide := false
var _wide_rects := [Rect2(), Rect2()]
var _round_at := {} # round key -> its centre (canvas; INF hidden)
var _round_u := {} # round key -> canvas units a metre
var _mats := {} # mesh name -> [ShaderMaterial] (own ones for keys and lamps)
var _parts := {} # mesh name -> MeshInstance3D
var _home := {} # mesh name -> its rest position
var _pressed := ""
var _icons := {} # key -> DeskMedal
var _bare := {} # keys shown dark with no symbol (key_bare)
var _glow: Control # the lit page key's soft glow under its symbol
var _labels := {} # glass name -> [Label, Icon]
var _money := -1
var _hold := Vector2i(-1, -1)
var _accept_on := false
var _coin: _DeskCoin
var _money_l: _Money
var _shown := -1.0 # the money as drawn (counting toward _money)
var _count_from := 0.0
var _count_t := 1.0
var _deal := 0


## Built in steps (a39bb's port build over frames, 2026-12-23: the whole build took 9.5-16.6 ms on the desktop, so
## 40-60 on a phone): `_init` makes only what others hold from the start (the layout, the bubble, the coin and money);
## `build_step(usec)` does the rest a phase at a time. Until `built()` the setters only keep their values and layout
## calls wait; the build's last step lays out and paints with them. Shown before it is built, it finishes at once.
func _init() -> void:
	name = "TradeDesk"
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	layout = JSON.parse_string(FileAccess.get_file_as_string(LAYOUT))
	_world = World3D.new()
	bubble = FuelBubble.new()
	add_child(bubble)
	_coin = _DeskCoin.new()
	add_child(_coin)
	_money_l = _Money.new()
	add_child(_money_l)
	for k in ROUND:
		_round_at[k] = Vector2.INF if k in ["KeyLeave", "KeyAccept"] else Vector2.ZERO
		_round_u[k] = 100.0
	for path in [MODEL, ATLAS, CONSOLE_SHADER]: # (read off the main thread while the port is built)
		if not ResourceLoader.has_cached(path):
			ResourceLoader.load_threaded_request(path)


var _phase := 0
var _paint_left: Array = [] # meshes still to paint (the paint is spread over steps)
var _kids_left: Array = [] # the model's parts still to put back into it
var _shared := {}
var _built := false
var _laying := false # (the build's last steps: laid out, the views' sizes still being set)
var _size_q := {} # view -> its picture's size in pixels, set by the build's last steps
var _skin_want := "desert"


func built() -> bool:
	return _built


## Runs the build's next phases until usec microseconds are spent (at least one phase a call). True once built.
func build_step(usec: int) -> bool:
	var t0 := Time.get_ticks_usec()
	while not _built:
		var waiting := false
		if _phase == 0:
			for path in [MODEL, ATLAS, CONSOLE_SHADER]:
				if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
					waiting = true
		if waiting and usec < (1 << 39):
			break # (still loading: next call)
		var t1 := Time.get_ticks_usec()
		if _build_phase(_phase, t0 + usec):
			_phase += 1
		var t2 := Time.get_ticks_usec()
		# (stop when spent, or when one more phase like the last would go over)
		if t2 - t0 >= usec or t2 - t0 + (t2 - t1) > usec:
			break
	return _built


## Runs phase i; false while it has more to do (it stops by the time until, in Time.get_ticks_usec() microseconds).
func _build_phase(i: int, until: int) -> bool:
	var rounds: Array = ROUND.keys()
	match i:
		0:
			_model = (_res(MODEL) as PackedScene).instantiate()
			_paint_left = _model.find_children("*", "MeshInstance3D", true, false)
		1:
			while not _paint_left.is_empty():
				_paint_one(_paint_left.pop_back())
				if Time.get_ticks_usec() >= until:
					break
			return _paint_left.is_empty()
		2:
			# (the model goes into the world bare and its parts follow over steps: each part's first entry uploads its mesh)
			_kids_left = _model.get_children()
			for c in _kids_left:
				_model.remove_child(c)
			_view("tray", 1)
			(_views["tray"][0] as SubViewport).add_child(_model)
		3:
			while not _kids_left.is_empty():
				_model.add_child(_kids_left.pop_front())
				if Time.get_ticks_usec() >= until:
					break
			return _kids_left.is_empty()
		4:
			_view("foot", 1)
		5:
			_view("front", 2)
		_:
			var j := i - 6
			if j < rounds.size():
				_view(rounds[j], ROUND[rounds[j]])
			elif j == rounds.size():
				_layers()
			elif j == rounds.size() + 1:
				_make_marks()
			elif j == rounds.size() + 2:
				_order()
			elif j == rounds.size() + 3:
				_finish()
			else:
				if not _size_q.is_empty(): # (the views' pictures sized one a step: ~1 ms each; hidden, they wait for the show)
					var nm: String = _size_q.keys()[0]
					if is_visible_in_tree():
						(_views[nm][0] as SubViewport).size = _size_q[nm]
					_size_q.erase(nm)
					return false
				_laying = false
				_built = true
				_redraw()
	return true


## A resource the build asked for in _init (threaded; waited for if still loading), or loaded here if not asked.
func _res(path: String) -> Resource:
	if ResourceLoader.load_threaded_get_status(path) in [ResourceLoader.THREAD_LOAD_LOADED, ResourceLoader.THREAD_LOAD_IN_PROGRESS]:
		return ResourceLoader.load_threaded_get(path)
	return load(path)


func _layers() -> void:
	for mi: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		var nm := String(mi.name)
		_parts[nm] = mi
		_home[nm] = mi.position
		var layer := 1
		if nm in FRONT:
			layer = 2
		for k in ROUND:
			if nm == k or nm == k + "Ring":
				layer = ROUND[k]
			if nm == k + "Cap" or nm == k + "Seam": # (drawn with the lip; shown only while the key is put away)
				mi.visible = false
		mi.layers = 1 << (layer - 1)


func _make_marks() -> void:
	_glow = _Glow.new()
	_glow.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_glow)
	for k in SYMBOLS:
		var ic := DeskMedal.make(SYMBOLS[k], "back" if k == "KeyLeave" else "")
		add_child(ic)
		_icons[k] = ic
	for g in layout["glass"]:
		var l := Label.new()
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.add_theme_color_override("font_color", Icon.AMBER)
		l.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(l)
		var ic := Icon.make("coin" if g == "GlassMoney" else "crate", 34.0, Icon.AMBER)
		ic.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(ic)
		_labels[g] = [l, ic]


## The children in drawing order: views, the bubble under the front view, keys, symbols, labels, the coin and money
## (anything others added stays over them).
func _order() -> void:
	var order: Array[Node] = []
	for nm in ["tray", "foot"]:
		order.append_array([_views[nm][0], _views[nm][2]])
	order.append(bubble)
	order.append_array([_views["front"][0], _views["front"][2]])
	for k in ROUND:
		order.append_array([_views[k][0], _views[k][2]])
	order.append(_glow)
	for k in _icons:
		order.append(_icons[k])
	for g in _labels:
		order.append_array(_labels[g])
	order.append_array([_coin, _money_l])
	for n in order.size():
		move_child(order[n], n)


## The kept values applied and the desk laid out, its views' new sizes kept for the steps after (_size_q).
func _finish() -> void:
	_laying = true
	var hold := _hold
	var acc := _accept_on
	_hold = Vector2i(-1, -1)
	_accept_on = not acc
	set_skin(_skin_want)
	for k in _bare:
		_cap(k, true)
	if hold.x >= 0:
		set_hold(hold.x, hold.y)
	accept_lit(acc)
	if _money >= 0 and _labels.has("GlassMoney"):
		(_labels["GlassMoney"][0] as Label).text = str(_money)
	_relay()


func _view(nm: String, layer: int) -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(2, 2) # (its picture's real size only while shown: _set_view, _notification)
	vp.world_3d = _world
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.cull_mask = 1 << (layer - 1)
	cam.near = 1.0
	cam.far = 40.0
	cam.current = true
	vp.add_child(cam)
	if nm == "tray":
		var env := WorldEnvironment.new()
		env.environment = Environment.new()
		env.environment.background_mode = Environment.BG_CLEAR_COLOR
		vp.add_child(env)
	add_child(vp)
	var tr := TextureRect.new()
	tr.texture = vp.get_texture()
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(tr)
	_views[nm] = [vp, cam, tr]


func _paint_one(mesh: MeshInstance3D) -> void:
	if not _shared.has("_shader"):
		_shared["_shader"] = _res(CONSOLE_SHADER)
		_shared["_atlas"] = _res(ATLAS)
	var shader: Shader = _shared["_shader"]
	var atlas: Texture2D = _shared["_atlas"]
	var shared := _shared
	var nm := String(mesh.name)
	var own := nm.begins_with("Key") or nm.begins_with("Lamp")
	var list: Array = []
	for s in mesh.mesh.get_surface_count():
		var named := mesh.mesh.surface_get_material(s).resource_name
		var m: ShaderMaterial = shared.get(named)
		if m == null or own:
			m = ShaderMaterial.new()
			m.shader = shader
			m.set_shader_parameter(&"atlas", atlas)
			m.set_shader_parameter(&"shine", SHINE.get(named, 0.3))
			m.set_shader_parameter(&"fill", 1e4) # (the console's gauge cut is in model space: here the model is the screen)
			m.set_shader_parameter(&"fill_keep", 1e4)
			m.set_meta("kind", named)
			if not own:
				shared[named] = m
		mesh.set_surface_override_material(s, m)
		list.append(m)
	_mats[nm] = list


## The world's look (Skins: "desert", "glass", "iron") as a tint on the ceramic and felt (the bronze a little).
func set_skin(skin: String) -> void:
	_skin_want = skin
	if not (_built or _laying):
		return
	var c: Color = TINTS.get(skin, TINTS["desert"])
	for nm in _mats:
		for m: ShaderMaterial in _mats[nm]:
			var kind := String(m.get_meta("kind", ""))
			var t := c if kind in ["ceramic", "felt"] else c.lerp(Color.WHITE, 0.6)
			if kind == "ceramic":
				t = t * CERAMIC_WARM
			m.set_shader_parameter(&"tint", t)
	_redraw()


## Round key k put away (on): its glass and bronze ring hidden and the model's plain cap shown in their place (a ceramic
## disc over the socket with a thin bronze seam, <k>Cap and <k>Seam, painted in the bake like the lip), or the key
## again. key_bare on the lip's sets and sort keys; other keys have no cap.
func _cap(k: String, on: bool) -> void:
	if not _parts.has(k + "Cap"):
		return
	for nm in [k, k + "Ring"]:
		if _parts.has(nm):
			(_parts[nm] as Node3D).visible = not on
	for nm in [k + "Cap", k + "Seam"]:
		if _parts.has(nm):
			(_parts[nm] as Node3D).visible = on


## Upright: the desk across the canvas from its foot, the tray's arch raised `extra` canvas units over the model's.
func lay_portrait(extra := 0.0) -> void:
	if not is_finite(extra) or size.x <= 0.0: # (a layout not real yet: the last good one is kept; lay_ok says so)
		lay_ok = false
		return
	_wide = false
	_extra = maxf(0.0, extra) / _portrait_u()
	lay_ok = _relay()


## False after a layout was refused (a rect of no size or not finite, as on a page's first frames: rel4's web build
## held sideways set NaN sizes and the tray never came back) until a good one is laid: whoever lays the desk lays it
## again while this is false.
var lay_ok := false


static func _real(r: Rect2) -> bool:
	return r.position.is_finite() and r.size.is_finite() and r.size.x > 0.5 and r.size.y > 0.5


## Held sideways: the tray (lip, bed, posts, arch) fills tray_rect across, stretched to its height; the foot (keys,
## globe, glasses) fills foot_rect across, standing on its foot. Canvas units.
func lay_wide(tray_rect: Rect2, foot_rect: Rect2) -> void:
	if not _real(tray_rect) or not _real(foot_rect):
		lay_ok = false
		return
	_wide = true
	_wide_rects = [tray_rect, foot_rect]
	var u := tray_rect.size.x / _width()
	_extra = maxf(0.0, tray_rect.size.y / u - (_top0() - SPLIT))
	lay_ok = _relay()


## How far under its place the desk stands now (canvas units): DeskSwap raises and lowers it.
var drop := 0.0


func set_drop(d: float) -> void:
	if d != drop:
		drop = d
		position.y = d


## The desk's transform at rest: what is laid out from the desk is laid from here, not from where it is on its way.
func home_xf() -> Transform2D:
	return get_global_transform().translated_local(Vector2(0.0, -drop))


## The highest point of all it draws (the crest, and the deal keys, which stand over it), in its own units at rest.
func highest() -> float:
	var y := top_y() if not _xf.is_empty() else 0.0
	for k in ["KeyLeave", "KeyAccept"]:
		var c: Vector2 = _round_at[k]
		if c != Vector2.INF:
			y = minf(y, c.y - 0.5 * medal_side(k))
	return maxf(0.0, y - 8.0)


## Where the hand's feet stand (canvas units): the lip's top.
func lip_y() -> float:
	return to_canvas(Vector2(1.0, float(layout["lip"][1]))).y


## The arch's underside at canvas x (canvas units).
func arch_y(x: float) -> float:
	var t: Array = _xf.get("tray", [])
	if t.is_empty():
		return 0.0
	var a: Array = layout["arch"]
	var w := _width()
	var mx := (x - (t[1] as Rect2).position.x) / ((t[1] as Rect2).size.x / w)
	var dx := (mx - w * 0.5) / (w * 0.5)
	var v := float(a[0]) + (float(a[1]) - float(a[0])) * pow(maxf(0.0, cos(dx * PI * 0.5)), 0.7) + _extra
	return to_canvas(Vector2(mx, v)).y


## The deal row's two keys' centres (canvas units; INF hides one) and their size (canvas units a metre; 0: as the foot).
func place(leave_c: Vector2, accept_c: Vector2, u := 0.0) -> void:
	if not is_finite(u) or u < 0.0:
		u = 0.0
	if is_nan(leave_c.x) or is_nan(leave_c.y): # (INF hides a key; NaN is a layout not real yet: hidden too)
		leave_c = Vector2.INF
	if is_nan(accept_c.x) or is_nan(accept_c.y):
		accept_c = Vector2.INF
	_round_at["KeyLeave"] = leave_c
	_round_at["KeyAccept"] = accept_c
	_round_u["KeyLeave"] = u
	_round_u["KeyAccept"] = u
	if not _relay():
		lay_ok = false


## Lights the open page's key (PortUI's tab number: 0 trade, 1 shipyard, 2 ships).
func set_page(i: int) -> void:
	if i == page:
		return
	page = i
	_light_keys()


## Key k dark and without its symbol (on), or back as usual: the yard and ships keys at a station. Kept through
## every layout; redraws only on a change.
func key_bare(k: String, on: bool) -> void:
	if on == _bare.has(k):
		return
	if on:
		_bare[k] = true
	else:
		_bare.erase(k)
	if _built or _laying:
		_cap(k, on)
	_place_marks()
	_light_keys()


## Sinks key k ("" lets it back up).
func press(k: String) -> void:
	if k == _pressed:
		return
	if _pressed != "" and _parts.has(_pressed):
		(_parts[_pressed] as Node3D).position = _home[_pressed]
	_pressed = k
	if k != "" and _parts.has(k):
		(_parts[k] as Node3D).position = _home[k] + Vector3(0, 0, -SINK)
	_place_marks()
	_redraw()


func set_money(n: int) -> void:
	if n == _money:
		return
	if _money >= 0 and _shown >= 0.0:
		if n > _money:
			_coin.gain()
		else:
			_coin.spend()
		_count_from = _shown
		_count_t = 0.0
	else:
		_shown = n
	_money = n
	_paint_money()
	if _labels.has("GlassMoney"):
		(_labels["GlassMoney"][0] as Label).text = str(n)


## The pending deal's money: + it pays you, - it costs (0: none). The money turns red while it costs more than you have.
func set_deal(v: int) -> void:
	if v != _deal:
		_deal = v
		_paint_money()


## The desk's highest point (the crest's ring's top), canvas y: the deal line stays above it.
func top_y() -> float:
	return crest_rect().position.y


## The crest's ring (canvas units).
func crest_rect() -> Rect2:
	var c: Array = layout.get("crest", [])
	if c.is_empty() or _xf.is_empty():
		return Rect2()
	var r := float(c[2]) + float(c[3])
	var a := to_canvas(Vector2(float(c[0]) - r, float(c[1]) + r + _extra))
	var b := to_canvas(Vector2(float(c[0]) + r, float(c[1]) - r + _extra))
	return Rect2(a, b - a)


func _paint_money() -> void:
	if _money_l == null:
		return
	_money_l.text = str(roundi(_shown)) if _shown >= 0.0 else ""
	_money_l.col = MONEY_SHORT if _money >= 0 and _money + _deal < 0 else MONEY_INK
	_money_l.queue_redraw()


## The hold's count on its glass, and the lip's lamps: one a card (amber), dim for the room left, dark past it.
func set_hold(n: int, cap: int) -> void:
	var h := Vector2i(n, cap)
	if h == _hold:
		return
	_hold = h
	if _labels.has("GlassHold"):
		(_labels["GlassHold"][0] as Label).text = "%d/%d" % [n, cap]
	var lamps: Array = layout["lamps"]
	for i in lamps.size():
		var c := Color.BLACK
		if i < n:
			c = LAMP_ON
		elif i < cap:
			c = LAMP_FREE
		for m: ShaderMaterial in _mats.get("Lamp%02d" % i, []):
			m.set_shader_parameter(&"glow", Vector3(c.r, c.g, c.b))
	_redraw()


## Lights the accept key's glass and symbol: a deal can be made.
func accept_lit(on: bool) -> void:
	if on == _accept_on:
		return
	_accept_on = on
	var c := ACCEPT_LIT if on else Color.BLACK
	for m: ShaderMaterial in _mats.get("KeyAccept", []):
		m.set_shader_parameter(&"glow", Vector3(c.r, c.g, c.b))
	if _icons.has("KeyAccept"):
		_icons["KeyAccept"].modulate = Color.WHITE if on else Color(OFF_K, OFF_K, OFF_K)
	_redraw()


## Which key a canvas point is on ("" none): KeyYard, KeyTrade, KeyShips, KeySets, KeySort, KeyLeave, KeyAccept.
func key_at(p: Vector2) -> String:
	if not (_built or _laying):
		return ""
	for k in ROUND:
		var c: Vector2 = _round_at[k]
		if c != Vector2.INF and p.distance_to(c) <= maxf(float(layout["round"][k][2]) * _key_u(k) + 8.0, 48.0):
			return k
	for k in layout["keys"]:
		if Geometry2D.is_point_in_polygon(p, outline(k)):
			return k
	return ""


## A key's outline in canvas units.
func outline(k: String) -> PackedVector2Array:
	var out := PackedVector2Array()
	for q: Array in layout["keys"][k]:
		out.append(to_canvas(Vector2(q[0], q[1])))
	return out


## A model point (m: X across, up from the foot) in canvas units, through the view that draws it.
func to_canvas(m: Vector2) -> Vector2:
	var t: Array = _xf.get("tray" if m.y >= SPLIT else "foot", [])
	if t.is_empty():
		return Vector2.ZERO
	var wr: Rect2 = t[0]
	var cr: Rect2 = t[1]
	return cr.position + Vector2((m.x - wr.position.x) * cr.size.x / wr.size.x, (wr.end.y - m.y) * cr.size.y / wr.size.y)


## Canvas units a metre in the foot's view.
func foot_u() -> float:
	var t: Array = _xf.get("foot", [])
	return (t[1] as Rect2).size.x / (t[0] as Rect2).size.x if not t.is_empty() else _portrait_u()


## Where a key's symbol sits (canvas units).
func symbol_at(k: String) -> Vector2:
	if not (_built or _laying):
		return Vector2.INF
	if _round_at.has(k):
		return _round_at[k]
	if k == "KeyTrade":
		return to_canvas(Vector2(float(layout["dome"][0]), (0.1 + float(layout["dome"][1]) + float(layout["dome"][3])) * 0.5))
	var o := outline(k)
	var lo := Vector2(INF, INF)
	var hi := -lo
	for q in o:
		lo = lo.min(q)
		hi = hi.max(q)
	return Vector2((lo.x + hi.x) * 0.5 + (-0.14 if k == "KeyYard" else 0.14) * foot_u(), lerpf(lo.y, hi.y, 0.58))


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_relay()
	elif what == NOTIFICATION_VISIBILITY_CHANGED and not _views.is_empty():
		# hidden (in flight): the views' pictures are let go (2x2); shown again, laid out and drawn afresh
		if not is_visible_in_tree():
			for nm in _views:
				var vp: SubViewport = _views[nm][0]
				vp.size = Vector2i(2, 2)
				vp.msaa_3d = Viewport.MSAA_DISABLED
		else:
			_money = -1 # (a new visit shows the money you have; it had stood at the last visit's sum and counted up from it)
			_shown = -1.0
			_count_t = 1.0
			_relay()
			_redraw()


func _width() -> float:
	return float(layout["width"])


func _top0() -> float:
	var t := float(layout["arch"][1]) + float(layout["rim"]) + 0.12
	var c: Array = layout.get("crest", [])
	if not c.is_empty(): # (the crest stands over the arch)
		t = maxf(t, float(c[1]) + float(c[2]) + float(c[3]) + 0.06)
	return t


func _portrait_u() -> float:
	return size.x / _width() if size.x > 0.0 else 100.0


## A key's medallion side in canvas units: a round key's frame on its bronze rim, a page key's by SYMBOL_K.
func medal_side(k: String) -> float:
	if layout["round"].has(k):
		return DeskMedal.side_for_frame((float(layout["round"][k][2]) + ROUND_RIM) * _key_u(k))
	return float(SYMBOL_K.get(k, 0.6)) * _key_u(k)


func _key_u(k: String) -> float:
	var u: float = _round_u.get(k, 0.0)
	if u > 0.0:
		return u
	if k in ["KeySets", "KeySort"]:
		var t: Array = _xf.get("tray", [])
		if not t.is_empty():
			return (t[1] as Rect2).size.x / (t[0] as Rect2).size.x
	return foot_u()


func _ppu() -> float:
	return maxf(get_viewport().get_final_transform().get_scale().x, 0.01) if is_inside_tree() else 1.0


## Lays the views out over the canvas and sizes them in pixels.
## Lays the views out; false if the layout asked for is not real (nothing changed then).
func _relay() -> bool:
	if not (_built or _laying) or layout.is_empty() or size.y <= 0.0:
		return false
	var w := _width()
	var top := _top0() + _extra
	var foot_w := Rect2(0.0, -0.06, w, SPLIT + 0.06)
	var tray_w := Rect2(0.0, SPLIT, w, top - SPLIT)
	var xf_foot: Rect2
	var xf_tray: Rect2
	if _wide:
		var tr: Rect2 = _wide_rects[0]
		var fr: Rect2 = _wide_rects[1]
		var fu := fr.size.x / w
		xf_foot = Rect2(fr.position.x, fr.end.y - foot_w.size.y * fu, fr.size.x, foot_w.size.y * fu)
		xf_tray = Rect2(tr.position.x, tr.end.y - tray_w.size.y * tr.size.x / w, tr.size.x, tray_w.size.y * tr.size.x / w)
	else:
		var u := _portrait_u()
		xf_foot = Rect2(0.0, size.y - SPLIT * u, size.x, foot_w.size.y * u)
		xf_tray = Rect2(0.0, size.y - top * u, size.x, tray_w.size.y * u)
	if not is_finite(_extra) or not _real(tray_w) or not _real(xf_foot) or not _real(xf_tray):
		return false # (nothing touched: the last good layout stays)
	_xf["foot"] = [foot_w, xf_foot]
	_xf["tray"] = [tray_w, xf_tray]
	_stretch_tray()
	_set_view("tray", tray_w, _xf["tray"][1])
	_set_view("foot", foot_w, _xf["foot"][1])
	var g: Array = layout["globe"]
	var d: Array = layout["dome"]
	var front_w := Rect2(float(d[0]) - float(d[2]) - 0.3, -0.06, (float(d[2]) + 0.3) * 2.0, float(g[1]) + float(g[2]) + 0.25)
	# (through the foot's view even above SPLIT: sideways the tray's view is elsewhere, and the hump went with it)
	var fx: Array = _xf["foot"]
	var fk := (fx[1] as Rect2).size.x / (fx[0] as Rect2).size.x
	var a := (fx[1] as Rect2).position + Vector2(front_w.position.x - (fx[0] as Rect2).position.x, (fx[0] as Rect2).end.y - front_w.end.y) * fk
	var b := a + front_w.size * fk
	_set_view("front", front_w, Rect2(a, b - a))
	for k in ROUND:
		var r: Array = layout["round"][k]
		if k in ["KeySets", "KeySort"]:
			_round_at[k] = to_canvas(Vector2(r[0], r[1]))
		var on: bool = _round_at[k] != Vector2.INF
		(_views[k][2] as TextureRect).visible = on
		if on:
			var half := float(r[2]) + 0.14
			var cs := Vector2(half, half) * 2.0 * _key_u(k)
			_set_view(k, Rect2(float(r[0]) - half, float(r[1]) - half, half * 2.0, half * 2.0), Rect2(_round_at[k] - cs * 0.5, cs))
	bubble.centre = to_canvas(Vector2(g[0], g[1]))
	bubble.radius = float(g[2]) * foot_u()
	bubble.position = bubble.centre - Vector2(bubble.radius, bubble.radius)
	bubble.size = Vector2(bubble.radius, bubble.radius) * 2.0
	_place_marks()
	_light_keys()
	return true


## One view: the world rect wr (m) drawn into the canvas rect cr.
func _set_view(nm: String, wr: Rect2, cr: Rect2) -> void:
	var v: Array = _views[nm]
	var vp: SubViewport = v[0]
	var cam: Camera3D = v[1]
	var tr: TextureRect = v[2]
	if not _real(cr) or not _real(wr):
		return
	tr.position = cr.position
	tr.size = cr.size
	var px := Vector2i(maxi(4, roundi(cr.size.x * _ppu())), maxi(4, roundi(cr.size.y * _ppu())))
	if not is_visible_in_tree(): # (hidden: the picture stays 2x2, so a port built in flight holds no desk pictures)
		px = Vector2i(2, 2)
	if _laying:
		_size_q[nm] = px
	elif px.x <= 2:
		_late.erase(nm)
		vp.size = px
	elif spread or _late.has(nm):
		if vp.size != px:
			_late[nm] = px
	elif vp.size != px:
		vp.size = px
	# (a canvas rect of another shape than the world's stretches it: only the tray's, along its height, by _extra)
	cam.size = wr.size.y
	cam.position = Vector3(wr.get_center().x, wr.get_center().y, 20.0)
	if not _late.has(nm):
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE


func _stretch_tray() -> void:
	var lip := float(layout["lip"][1])
	var side := float(layout["arch"][0])
	var k := (side + _extra - lip) / maxf(side - lip, 0.01)
	for nm in ["Bed", "Posts"]:
		if _parts.has(nm):
			var n: Node3D = _parts[nm]
			n.scale = Vector3(1, k, 1)
			n.position = Vector3(_home[nm].x, lip - lip * k, _home[nm].z)
	for nm in ["Rim", "Crest", "CrestRing"]:
		if _parts.has(nm):
			(_parts[nm] as Node3D).position = _home[nm] + Vector3(0, _extra, 0)


func _place_marks() -> void:
	for k in _icons:
		var ic: DeskMedal = _icons[k]
		var on: bool = (not _round_at.has(k) or _round_at[k] != Vector2.INF) and not _bare.has(k)
		ic.visible = on
		if not on:
			continue
		var s := medal_side(k)
		var at := symbol_at(k) + (Vector2(0, SINK * _key_u(k) * 0.5) if _pressed == k else Vector2.ZERO)
		ic.self_modulate = Color(0.82, 0.82, 0.82) if _pressed == k else Color.WHITE
		ic.custom_minimum_size = Vector2.ZERO
		ic.size = Vector2(s, s)
		ic.position = at - Vector2(s, s) * 0.5
	for g in _labels:
		var r: Array = layout["glass"][g]
		var a := to_canvas(Vector2(r[0], r[3]))
		var b := to_canvas(Vector2(r[2], r[1]))
		var rect := Rect2(a, b - a).grow(-0.06 * foot_u())
		var ic: Icon = _labels[g][1]
		var s := rect.size.y * 0.8
		ic.custom_minimum_size = Vector2.ZERO
		ic.size = Vector2(s, s)
		ic.position = Vector2(rect.position.x + 0.08 * foot_u(), rect.get_center().y - s * 0.5)
		var l: Label = _labels[g][0]
		l.add_theme_font_size_override("font_size", maxi(8, roundi(0.34 * foot_u())))
		l.position = Vector2(ic.position.x + s, rect.position.y - 0.04 * foot_u())
		l.size = Vector2(rect.end.x - ic.position.x - s, rect.size.y + 0.08 * foot_u())
	var cr := crest_rect()
	if _coin != null and cr.size.x > 0.0:
		var c: Array = layout["crest"]
		var gr := float(c[2]) / (float(c[2]) + float(c[3])) * cr.size.x * 0.5 # the glass's radius (canvas)
		var mid := cr.get_center()
		var cs := Vector2.ONE * gr * COIN_K * 2.0
		_coin.size = cs
		_coin.position = mid - Vector2(0.0, gr * COIN_UP) - cs * 0.5
		_money_l.font_size = maxi(10, roundi(gr * MONEY_FONT))
		_money_l.size = Vector2(gr * 6.0, gr)
		_money_l.position = mid + Vector2(-gr * 3.0, gr * MONEY_DOWN - gr * 0.5)
		_money_l.queue_redraw()


func _light_keys() -> void:
	if not (_built or _laying):
		return
	var lit: String = PAGE_KEYS[clampi(page, 0, 2)]
	for k in PAGE_KEYS:
		var c := KEY_LIT if k == lit and not _bare.has(k) else Color.BLACK
		for m: ShaderMaterial in _mats.get(k, []):
			m.set_shader_parameter(&"glow", Vector3(c.r, c.g, c.b))
		if _icons.has(k):
			_icons[k].modulate = Color.WHITE if k == lit else Color(OFF_K, OFF_K, OFF_K)
	_glow.visible = _icons.has(lit) and not _bare.has(lit)
	if _icons.has(lit):
		var ic: DeskMedal = _icons[lit]
		var s := ic.size.x * 1.35
		_glow.position = ic.position + ic.size * 0.5 - Vector2(s, s) * 0.5
		_glow.size = Vector2(s, s)
	_redraw()


## Shown with this on, the views are given their pictures and drawn one a frame (the small round keys two), the tray first,
## instead of all nine in the frame the port opens in: DeskSwap has the desk under the screen meanwhile.
var spread := false
var _late := {} # view -> its picture's size, still to be drawn


func _draw_late() -> void:
	var n := 0
	while not _late.is_empty() and n < 2:
		var nm: String = _late.keys()[0]
		if n == 1 and not ROUND.has(nm):
			break
		var vp: SubViewport = _views[nm][0]
		vp.size = _late[nm]
		vp.msaa_3d = _msaa()
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		_drawn_at = Engine.get_frames_drawn()
		_late.erase(nm)
		n += 1 if ROUND.has(nm) else 2
	if _late.is_empty():
		spread = false


var _drawn_at := -1 # (Engine frames drawn) when the views were last asked to draw, -1 once their MSAA is let go


## Draws every view once, with 4x MSAA only for that draw: the multisampled buffers (~30 bytes a pixel, ~5.5 MB at
## 390x844) are let go once it is drawn (_process); the drawn picture is kept, it is the render target's own texture.
## On dense screens (2x and 3x phones: the browser's pixel ratio) 2x MSAA: the buffers grow with the pixels, and on a
## 390-wide 2x screen they were ~21 MB for the one draw (the memory pass, 2026-12-23: the docking peak), ~46 MB at 3x;
## a pixel there is a half or a third of a point, where 2x reads as 4x does at 1x.
func _redraw() -> void:
	for nm in _views:
		if _late.has(nm):
			continue # (its turn comes)
		var vp: SubViewport = _views[nm][0]
		vp.msaa_3d = _msaa()
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	_drawn_at = Engine.get_frames_drawn()


func _msaa() -> Viewport.MSAA:
	return Viewport.MSAA_2X if DisplayServer.screen_get_scale() >= 1.75 else Viewport.MSAA_4X


func _process(delta: float) -> void:
	if not _built:
		if not is_visible_in_tree():
			return
		build_step(1 << 40) # (shown before the port finished it: the rest at once)
	if not _late.is_empty():
		_draw_late()
	if _drawn_at >= 0 and Engine.get_frames_drawn() > _drawn_at + 1: # (drawn: the multisampled buffers go, the picture stays;
		_drawn_at = -1 # the node's update mode still reads ONCE after the draw, so it is counted in frames)
		for nm in _views:
			(_views[nm][0] as SubViewport).msaa_3d = Viewport.MSAA_DISABLED
	if main == null or bubble == null or _xf.is_empty():
		return
	var g: Array = layout["globe"]
	bubble.step(delta, to_canvas(Vector2(g[0], g[1])), float(g[2]) * foot_u(), main)
	# the liquid's range fitted to what shows over the trade key: empty a thin layer at its top, full the whole ball
	bubble.mat.set_shader_parameter(&"level", _globe_level(bubble._level) if bubble._level > 0.003 else 0.0)
	if main.run != null:
		set_money(main.run.gold)
		set_hold(main.run.hand.size(), main.run.capacity())
	if _coin != null and is_visible_in_tree():
		_coin.step(delta)
		if _count_t < 1.0:
			_count_t = minf(1.0, _count_t + delta / COUNT)
			var e := 1.0 - pow(1.0 - _count_t, 3.0)
			_shown = lerpf(_count_from, float(_money), e)
			_paint_money()
		elif _shown != float(_money) and _money >= 0:
			_shown = _money
			_paint_money()


## The tank's share (0..1) as the ball's volume share, so that the liquid's surface moves evenly in height over the part
## of the globe that shows above the trade key (FuelBubble's level is a share of the ball's volume).
func _globe_level(tank: float) -> float:
	var g: Array = layout["globe"]
	var d: Array = layout["dome"]
	var y0 := clampf((float(d[1]) + float(d[3]) + GLOBE_EMPTY_OVER - float(g[1])) / float(g[2]), -1.0, 0.9)
	var y := y0 + (1.0 - y0) * clampf(tank, 0.0, 1.0)
	return (y + 1.0) * (y + 1.0) * (2.0 - y) / 4.0


## A soft teal glow under the lit key's inlay.
class _Glow:
	extends Control

	func _draw() -> void:
		var c := size * 0.5
		for i in 6:
			draw_circle(c, size.x * 0.5 * (1.0 - i * 0.14), Color(0.45, 0.97, 0.87, 0.035))


## The crest's coin: Ledger's turning coin, drawn bright (it is the crest's own picture, not dimmed into a glass).
class _DeskCoin:
	extends Ledger._Coin

	func _draw() -> void:
		if _frame < 0:
			return
		var px := Ledger.COIN_TEX.get_width() / Ledger.COIN_COLS
		var src := Rect2((_frame % Ledger.COIN_COLS) * px, (_frame / Ledger.COIN_COLS) * px, px, px)
		draw_texture_rect_region(Ledger.COIN_TEX, Rect2(Vector2.ZERO, size), src, Color(0.92, 0.88, 0.8).lerp(Color(1.15, 1.08, 0.95), _lit))


## The money over the coin's lower part: large figures with a dark edge, centred.
class _Money:
	extends Control
	var text := ""
	var col := Color.WHITE
	var font_size := 24

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		if text == "":
			return
		var font := Skins.font()
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var at := Vector2((size.x - w) * 0.5, size.y * 0.5 + font_size * 0.36)
		draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, maxi(4, font_size / 5), Color(0.05, 0.03, 0.02, 0.85))
		draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, col)
