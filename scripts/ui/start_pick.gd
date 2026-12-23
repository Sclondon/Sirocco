class_name StartPick
extends Control
## Choosing where and in what a run starts (the user, 2026-12-23: "Instead of choosing a starting faction, you choose
## a starting planet (ergo faction as well), which also determines your starting hand (each planet has is own weighted
## randkm starting hand). You should also be able to choose your starting ship out of the 4 basic, and unlock the
## others as starters somehow", then "The starter ships should be comparable, the other ships should be the expensive
## ones to buy"). It replaced FactionPick (retired, kept). Two pages over the title scene:
##   planet: the four sides' emblems as tabs, that side's three start worlds as round portraits (the chosen one is the
##     title scene itself, the real world behind; portraits baked by tools/bake_start_planets.gd), and a block with
##     the side's arcana, the world's name, the side's trait and the cards it tends to deal, likeliest first.
##   ship: the hull turning in its own view, its hand size, speed, shield and tank as symbol bars; locked hulls a dark
##     silhouette with a lock, the goal in a few words and its progress.
## The last planet and hull are remembered (START_CFG), so a new run is two taps. The rules (the worlds, the odds,
## the starters and unlocks) are RunState's / Data's (afd3's). Look, layout and numbers Claude's.

signal chosen(planet: int, hull: int)
signal back

const START_CFG := "user://start.cfg"
const FONT := preload("res://assets/fonts/Rajdhani-Bold.ttf")
const GLOW := preload("res://assets/fx/glow.png")
const PORTRAITS := "res://assets/ui/start/%s.png" # (by Data.planet_key)
const SPIN := 0.45 # the hull's turn, radians a second
const SETTLE := 9.0
const STAT_ICONS := ["crate", "engine", "hull", "fuel"]
const COLLECTION := -2 # the ship page's last tile: the house ships, won ones lit
const SHIP_PICS := "res://assets/ui/start/ship_%s.png" # (tools/bake_start_ships.gd, by lower-case hull name)

var title: TitleView
var page := 0 # 0 planet, 1 ship
var side := 0
var spot := 0 # which of the side's worlds
var hull_id := -1 # the hull shown (a Data.HULLS index, or COLLECTION)
var _ship_pics := {} # house hull -> its small picture (only while the collection is shown)
var _crests: MapUI # (only for its house emblems, MapUI._crest_on; never in the tree)
var _arcana: Texture2D
var _portraits := {} # planet -> Texture2D (only the side shown)
var _back: Button
var _next: Button
var _next_icon: Icon
var _left: Button
var _right: Button
var _tabs: Array[Button] = []
var _deal: Array[GoodsCard] = []
var _stat_icons: Array[Icon] = []
var _view: SubViewportContainer
var _vp: SubViewport
var _pivot: Node3D
var _cam: Camera3D
var _model: Node3D
var _model_h := -1
var _drag := false
var _drag_x := 0.0
var _moved := 0.0
var _slide := 0.0 # the hull's sideways ease after a step


# ---------------------------------------------------------------- the rules' calls (afd3's)

## Side f's three start worlds, the seat first.
static func starts(f: int) -> Array[int]:
	return Data.starts(f)


## The ranks world p tends to deal, likeliest first (at most n).
static func odds(p: int, n := 4) -> Array[int]:
	var out: Array[int] = []
	for r: Array in RunState.start_deal_odds(p):
		if out.size() < n and not out.has(int(r[0])):
			out.append(int(r[0]))
	return out


## The ship page from start world p (the user: "You should also be able ro use your planers ship as an option, ans
## unlock it if you win with jt"): p's own house ship, the four basics, the other house ships won, Barge and Regent,
## then the collection tile.
static func hulls_for(p: int) -> Array[int]:
	var out: Array[int] = []
	var own := Data.house_hull(p)
	if own >= 0:
		out.append(own)
	for n: String in Data.STARTER_HULLS:
		out.append(Data.hull_index(n))
	for h in Data.house_hulls():
		if h != own and RunState.house_won(h):
			out.append(h)
	for n: String in Data.BIG_HULLS:
		out.append(Data.hull_index(n))
	out.append(COLLECTION)
	return out


static func is_house(h: int) -> bool:
	return h >= 0 and String(Data.HULLS[h].get("class", "")) == "house"


static func _unlock_id(h: int) -> String:
	return String(RunState.LOCKED_STARTERS.get(String(Data.HULLS[h]["name"]), ""))


static func is_locked(h: int, p: int) -> bool:
	return h == COLLECTION or not RunState.start_ok(h, p)


static func goal(h: int) -> String:
	var id := _unlock_id(h)
	return "" if id == "" else RunState.short_goal(id)


## (have, need); need 0 when there is no count.
static func progress(h: int) -> Vector2:
	var id := _unlock_id(h)
	return Vector2.ZERO if id == "" else RunState.unlock_progress(id)


## The four bars: hand size, speed, shield, tank.
static func stats(h: int) -> Array[float]:
	var row: Dictionary = Data.HULLS[h]
	return [float(RunState.HOLD_CARDS.get(String(row["name"]), 7)), float(row["speed"]),
		float(row["hull"]) * RunState.SHIELD_PER_HULL, float(row["tank"])]


static func last() -> Vector2i:
	var cf := ConfigFile.new()
	if cf.load(START_CFG) == OK:
		return Vector2i(int(cf.get_value("run", "planet", -1)), int(cf.get_value("run", "hull", -1)))
	return Vector2i(-1, -1)


## The start world chosen last (the first side's first world before any choice).
static func last_planet() -> int:
	var p := last().x
	return p if p >= 0 else starts(0)[0]


## The hull chosen last (the first starter before any choice).
static func last_hull() -> int:
	var h := last().y
	return h if h >= 0 else Data.hull_index(String(Data.STARTER_HULLS[0]))


static func save(p: int, h: int) -> void:
	var cf := ConfigFile.new()
	cf.set_value("run", "planet", p)
	cf.set_value("run", "hull", h)
	cf.save(START_CFG)


# ---------------------------------------------------------------- building

func setup(tv: TitleView) -> void:
	title = tv
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_view = SubViewportContainer.new()
	_view.stretch = true
	_view.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_view)
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_view.add_child(_vp)
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_CLEAR_COLOR
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.7, 0.68, 0.65)
	e.ambient_light_energy = 0.75
	we.environment = e
	_vp.add_child(we)
	for l in [[Vector3(-45, 35, 0), 1.5, Color(1.0, 0.92, 0.82)], [Vector3(-15, 210, 0), 0.8, Color(0.7, 0.8, 1.0)]]:
		var d := DirectionalLight3D.new()
		d.rotation_degrees = l[0]
		d.light_energy = l[1]
		d.light_color = l[2]
		_vp.add_child(d)
	_pivot = Node3D.new()
	_vp.add_child(_pivot)
	_cam = Camera3D.new()
	_cam.fov = 34.0
	_vp.add_child(_cam)
	for f in 4:
		var b := Button.new()
		b.name = "Side%d" % f
		b.focus_mode = Control.FOCUS_NONE
		b.theme = Skins.theme("desert")
		b.theme_type_variation = "RoundButton"
		var mark := Control.new()
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mark.draw.connect(func() -> void:
			var sz := mark.size
			var e2 := sz.x * 0.62
			var c: Color = GoodsCard.SUITS[f].metal.lerp(Color.WHITE, 0.25)
			if f != side:
				c = c.darkened(0.5)
			mark.draw_texture_rect_region(GoodsCard.atlas(), Rect2((sz - Vector2(e2, e2)) * 0.5, Vector2(e2, e2)), GoodsCard.emblem_small_rect(f), c))
		b.add_child(mark)
		b.pressed.connect(func() -> void: pick_side(f))
		add_child(b)
		_tabs.append(b)
	for k in 4:
		var c := GoodsCard.new()
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(c)
		_deal.append(c)
	for k in 4:
		var ic := Icon.make(String(STAT_ICONS[k]), 56)
		add_child(ic)
		_stat_icons.append(ic)
	_next = Button.new()
	_next.name = "Next"
	_next.focus_mode = Control.FOCUS_NONE
	_next.theme = Skins.theme("desert")
	_next.theme_type_variation = "BuyButton"
	_next.pressed.connect(_on_next)
	add_child(_next)
	_next_icon = Icon.make("right", 56, Color(0.85, 1.0, 0.95))
	_next.add_child(_next_icon)
	_left = Icon.button("left", Vector2(104, 104))
	_left.pressed.connect(func() -> void: step(-1))
	add_child(_left)
	_right = Icon.button("right", Vector2(104, 104))
	_right.pressed.connect(func() -> void: step(1))
	add_child(_right)
	_back = Icon.button("back", Vector2(96, 96))
	_back.pressed.connect(_on_back)
	add_child(_back)
	for b in [_left, _right, _back]:
		TitleView.style_button(b)
	resized.connect(_layout)
	hide()


func open() -> void:
	if _arcana == null and ResourceLoader.exists(FactionPick.ARCANA_PATH):
		var img: Image = (load(FactionPick.ARCANA_PATH) as Image).duplicate()
		img.generate_mipmaps()
		_arcana = ImageTexture.create_from_image(img)
	var lp := last_planet()
	side = 0
	spot = 0
	for f in 4:
		var i := starts(f).find(lp)
		if i >= 0:
			side = f
			spot = i
	hull_id = last_hull()
	_load_portraits()
	_show_world()
	show()
	_set_page(0)


## Frees what only this screen uses: the arcana, the portraits and the hull model.
func close() -> void:
	hide()
	title.main.ship.visible = true
	_arcana = null
	_portraits.clear()
	_ship_pics.clear()
	if _crests != null:
		_crests.free()
		_crests = null
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if _model != null:
		_model.queue_free()
		_model = null
		_model_h = -1


func planet() -> int:
	var s := starts(side)
	return s[clampi(spot, 0, s.size() - 1)]


## The ship page's list from the chosen world.
func ships() -> Array[int]:
	return hulls_for(planet())


func hull() -> int:
	var l := ships()
	return hull_id if l.has(hull_id) else l[0]


func locked() -> bool:
	return is_locked(hull(), planet())


func pick_side(f: int) -> void:
	if f == side:
		return
	side = f
	spot = 0
	_load_portraits()
	_show_world()


func step(d: int) -> void:
	if page == 0:
		spot = posmod(spot + d, starts(side).size())
		_show_world()
	else:
		var l := ships()
		hull_id = l[posmod(l.find(hull()) + d, l.size())]
		_slide = -float(d)
		_show_hull()


func _set_page(p: int) -> void:
	page = p
	for b in _tabs:
		b.visible = p == 0
	for ic in _stat_icons:
		ic.visible = p == 1
	_left.visible = p == 1
	_right.visible = p == 1
	_view.visible = p == 1
	title.main.ship.visible = p == 0 # (the title's own ship would sit behind the hull shown)
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if p == 1 else SubViewport.UPDATE_DISABLED
	_next_icon.set_kind("right" if p == 0 else "launch", Color(0.85, 1.0, 0.95))
	if p == 1:
		_show_hull()
	_refresh()
	_layout()


func _on_next() -> void:
	if page == 0:
		_set_page(1)
	elif not locked():
		save(planet(), hull())
		chosen.emit(planet(), hull())


func _on_back() -> void:
	if page == 1:
		_set_page(0)
	else:
		back.emit()


func _load_portraits() -> void:
	_portraits.clear()
	for p in starts(side):
		var path := PORTRAITS % Data.planet_key(p)
		if ResourceLoader.exists(path):
			_portraits[p] = load(path)


func _show_world() -> void:
	title.set_home(planet())
	_refresh()


## The deal fan, the tabs' marks, the next key.
func _refresh() -> void:
	var o := odds(planet(), _deal.size())
	for k in _deal.size():
		var c := _deal[k]
		c.visible = page == 0 and k < o.size()
		if k < o.size():
			c.deal(side, o[k])
	for b in _tabs:
		b.get_child(0).queue_redraw()
	var off := page == 1 and locked()
	_next.disabled = off
	_next_icon.modulate.a = 0.35 if off else 1.0
	for ic in _stat_icons:
		ic.modulate.a = 0.55 if off else 1.0
		ic.visible = page == 1 and hull() != COLLECTION
	queue_redraw()


func _show_hull() -> void:
	var h := hull()
	if h == COLLECTION:
		_view.modulate.a = 0.0
		for hh in Data.house_hulls():
			var path := SHIP_PICS % String(Data.HULLS[hh].name).to_lower()
			if not _ship_pics.has(hh) and ResourceLoader.exists(path):
				_ship_pics[hh] = load(path)
		_refresh()
		return
	_ship_pics.clear()
	if _model_h != h:
		if _model != null:
			_model.queue_free()
		_model = Models.hull_ship(h)
		_pivot.add_child(_model)
		_model_h = h
		_pivot.rotation.y = 0.6
		var box := _bounds(_model)
		_model.global_position -= box.get_center()
		var r := box.size.length() * 0.5
		var dist := r / tan(deg_to_rad(_cam.fov * 0.5)) * 1.12
		_cam.position = Vector3(0, r * 0.5, dist)
		_cam.look_at(Vector3.ZERO, Vector3.UP)
	# a locked hull is a dark shape: the view's picture drawn nearly black over a warm glow
	_view.modulate = Color(0.03, 0.025, 0.04, 1.0) if locked() else Color.WHITE
	_refresh()


static func _bounds(n: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for m in n.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if _in_glow(mi):
			continue # (engine glows are big soft quads, not the hull)
		var b := mi.global_transform * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box


static func _in_glow(n: Node) -> bool:
	while n != null:
		if n is EngineGlow:
			return true
		n = n.get_parent()
	return false


func _process(delta: float) -> void:
	if not visible:
		return
	if page == 1 and _pivot != null:
		_pivot.rotation.y += SPIN * delta
		_slide = lerpf(_slide, 0.0, 1.0 - exp(-SETTLE * delta))
		_view.position.x = _view_rect().position.x + _slide * size.x * 0.25


# ---------------------------------------------------------------- layout and drawing

func _s() -> float:
	return clampf(minf(size.x, size.y) / 720.0, 0.55, 1.2)


func _portrait() -> bool:
	return size.y >= size.x


## The hull's view (ship page).
func _view_rect() -> Rect2:
	var s := _s()
	if _portrait():
		return Rect2(Vector2(0, 130.0 * s), Vector2(size.x, size.y * 0.5))
	return Rect2(Vector2(size.x * 0.03, 100.0 * s), Vector2(size.x * 0.52, size.y - 130.0 * s))


## The stat bars' panel (ship page).
func _bars_rect() -> Rect2:
	var s := _s()
	var vr := _view_rect()
	if _portrait():
		return Rect2(Vector2(28.0 * s, vr.end.y + 20.0 * s), Vector2(size.x - 56.0 * s, 190.0 * s))
	return Rect2(Vector2(size.x * 0.58, 110.0 * s), Vector2(size.x * 0.39, 300.0 * s))


## The info block (planet page): arcana at its left, name, trait and the deal to its right.
func _info_rect() -> Rect2:
	var s := _s()
	if _portrait():
		var next_top := size.y * 0.9 - 60.0 * s # (the next key, 120 s high, centred at 0.9 of the height)
		return Rect2(Vector2(28.0 * s, minf(size.y * 0.645, next_top - 300.0 * s)), Vector2(size.x - 56.0 * s, 280.0 * s))
	return Rect2(Vector2(size.x * 0.55, 150.0 * s), Vector2(size.x * 0.43, 280.0 * s))


## The three portraits' row (planet page).
func _row_rect() -> Rect2:
	var s := _s()
	if _portrait():
		var ir := _info_rect()
		return Rect2(Vector2(0, ir.position.y - 180.0 * s), Vector2(size.x, 160.0 * s))
	return Rect2(Vector2(0, size.y - 190.0 * s), Vector2(size.x * 0.5, 160.0 * s))


func _layout() -> void:
	if size.x <= 0.0:
		return
	var s := _s()
	var b := 120.0 * s
	_back.size = Vector2(88, 88) * s
	_back.position = Vector2(24, 24) * s
	var tw := 100.0 * s
	var gap := 18.0 * s
	var row_w := tw * 4 + gap * 3
	var ir := _info_rect()
	var tx := (size.x - row_w) * 0.5 if _portrait() else ir.position.x + (ir.size.x - row_w) * 0.5
	for f in 4:
		_tabs[f].size = Vector2(tw, tw)
		_tabs[f].position = Vector2(tx + f * (tw + gap), 26.0 * s)
	_next.size = Vector2(b * 2.1, b)
	var ny := size.y * 0.9 if _portrait() else size.y - b * 0.5 - 24.0 * s
	var nx := size.x * 0.5 if _portrait() else size.x * 0.77
	_next.position = Vector2(nx - b * 1.05, ny - b * 0.5)
	_next_icon.size = Vector2(b, b) * 0.6
	_next_icon.position = (_next.size - _next_icon.size) * 0.5
	var vr := _view_rect()
	_view.position = vr.position
	_view.size = vr.size
	var w := 96.0 * s
	_left.size = Vector2(w, w)
	_right.size = Vector2(w, w)
	_left.position = Vector2(vr.position.x + 12.0 * s, vr.get_center().y - w * 0.5)
	_right.position = Vector2(vr.end.x - w - 12.0 * s, vr.get_center().y - w * 0.5)
	# the deal fan, right of the arcana in the info block
	var cw := 80.0 * s
	var ch := cw * 5.0 / 3.0
	var fx := ir.position.x + 186.0 * s
	for k in _deal.size():
		var c := _deal[k]
		c.size = Vector2(cw, ch)
		c.pivot_offset = Vector2(cw * 0.5, ch)
		c.rotation = deg_to_rad((k - 1.5) * 6.0)
		c.position = Vector2(fx + k * cw * 0.78, ir.end.y - ch - 16.0 * s)
	# the stat icons, one to a cell of the bars' panel
	var br := _bars_rect()
	for k in 4:
		var cell := _cell(br, k)
		var isz := minf(56.0 * s, cell.size.y * 0.7)
		_stat_icons[k].size = Vector2(isz, isz)
		_stat_icons[k].position = cell.position + Vector2(20.0 * s, (cell.size.y - isz) * 0.5)
	queue_redraw()


func _cell(br: Rect2, k: int) -> Rect2:
	if _portrait():
		return Rect2(br.position + Vector2((k % 2) * br.size.x * 0.5, (k / 2) * br.size.y * 0.5), br.size * 0.5)
	return Rect2(br.position + Vector2(0, k * br.size.y * 0.25), Vector2(br.size.x, br.size.y * 0.25))


func _draw() -> void:
	if page == 0:
		_draw_planet_page(_s())
	else:
		_draw_ship_page(_s())


func _panel(r: Rect2) -> void:
	var sb := StyleBoxFlat.new() # a soft dark shade under words over the world
	sb.bg_color = Color(0, 0, 0, 0.45)
	sb.set_corner_radius_all(int(28 * _s()))
	sb.shadow_color = Color(0, 0, 0, 0.25)
	sb.shadow_size = int(14 * _s())
	draw_style_box(sb, r)


func _draw_planet_page(s: float) -> void:
	var metal: Color = GoodsCard.SUITS[side].metal
	# the three worlds: the chosen one larger and ringed (it is the world behind)
	var rr := _row_rect()
	var ps := starts(side)
	for k in ps.size():
		var p := ps[k]
		var on := k == spot
		var d := (136.0 if on else 100.0) * s
		var c := Vector2(rr.position.x + rr.size.x * (k + 0.5) / ps.size(), rr.get_center().y)
		draw_circle(c, d * 0.5 + 6.0 * s, Color(0, 0, 0, 0.45), true, -1.0, true)
		var tex: Texture2D = _portraits.get(p)
		if tex:
			draw_texture_rect(tex, Rect2(c - Vector2(d, d) * 0.5, Vector2(d, d)), false, Color(1, 1, 1, 1.0 if on else 0.65))
		else:
			var col: Color = Data.planet_look(p).get("chart", Color(0.6, 0.6, 0.6))
			draw_circle(c, d * 0.44, col.darkened(0.0 if on else 0.4), true, -1.0, true)
		draw_arc(c, d * 0.5 + 3.0 * s, 0.0, TAU, 64, metal.lerp(Color.WHITE, 0.3) if on else Color(metal, 0.35), (3.5 if on else 1.5) * s, true)
	# the info block
	var ir := _info_rect()
	_panel(ir)
	var cw := 148.0 * s
	var ch := cw * float(FactionPick.CARD.y) / FactionPick.CARD.x
	ch = minf(ch, ir.size.y - 24.0 * s)
	cw = ch * float(FactionPick.CARD.x) / FactionPick.CARD.y
	var ar := Rect2(ir.position + Vector2(14.0 * s, (ir.size.y - ch) * 0.5), Vector2(cw, ch))
	if _arcana:
		draw_texture_rect_region(_arcana, ar, FactionPick.card_rect(side))
	var x := ir.position.x + 186.0 * s
	var room := ir.end.x - x - 18.0 * s
	var name_ := Data.planet_name(planet())
	var fs := int(56 * s)
	var nw := FONT.get_string_size(name_, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	if nw > room:
		fs = int(fs * room / nw)
	draw_string(FONT, Vector2(x, ir.position.y + 60.0 * s), name_, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, metal.lerp(Color.WHITE, 0.6))
	var line := String(FactionPick.SAY[side])
	var ls := int(32 * s)
	var lw := FONT.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, ls).x
	if lw > room:
		ls = int(ls * room / lw)
	draw_string(FONT, Vector2(x, ir.position.y + 100.0 * s), line, HORIZONTAL_ALIGNMENT_LEFT, -1, ls, Color(1, 0.94, 0.85, 0.8))


func _draw_ship_page(s: float) -> void:
	var h := hull()
	var vr := _view_rect()
	var off := locked()
	var gc := vr.get_center()
	var gr := minf(vr.size.x, vr.size.y) * 0.6 # a soft glow behind the hull (so a locked one's dark shape reads)
	draw_texture_rect(GLOW, Rect2(gc - Vector2(gr, gr), Vector2(gr, gr) * 2.0), false, Color(1.0, 0.78, 0.5, 0.4 if off else 0.14))
	var hs := ships()
	var fs := int(62 * s)
	var all := Data.house_hulls()
	var won := 0
	for hh in all:
		if RunState.house_won(hh):
			won += 1
	var name_ := "%d / %d" % [won, all.size()] if h == COLLECTION else String(Data.HULLS[h]["name"])
	var nw := FONT.get_string_size(name_, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var ny := 86.0 * s
	draw_string(FONT, Vector2(gc.x - nw * 0.5, ny), name_, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 0.9, 0.7, 0.6 if off and h != COLLECTION else 1.0))
	if is_house(h): # its house's emblem before the name, after it a star: filled once won
		var cr := 22.0 * s
		var cy := ny - fs * 0.3
		var fac := Data.start_side(planet())
		var mc: Color = GoodsCard.SUITS[fac].metal.lerp(Color.WHITE, 0.3) if fac >= 0 and fac < 4 else Color(1, 0.9, 0.7)
		if _crests == null:
			_crests = MapUI.new()
		_crests._crest_on(self, String(Data.HULLS[h].house), Vector2(gc.x - nw * 0.5 - cr - 16.0 * s, cy), cr, mc)
		_star(Vector2(gc.x + nw * 0.5 + cr + 16.0 * s, cy), cr, RunState.house_won(h))
	for k in hs.size(): # the dots: which ship, the ones you can't take hollow, the collection a ring of dots
		var q := Vector2(gc.x + (k - (hs.size() - 1) * 0.5) * 30.0 * s, vr.end.y - 10.0 * s)
		var on := hs[k] == h
		var r := (8.0 if on else 5.5) * s
		var c := Color(1, 0.85, 0.6, 1.0 if on else 0.5)
		if hs[k] == COLLECTION:
			for i in 6:
				draw_circle(q + Vector2.from_angle(TAU * i / 6.0) * r, 1.8 * s, c, true, -1.0, true)
		elif is_locked(hs[k], planet()):
			draw_arc(q, r, 0.0, TAU, 20, c, 1.8 * s, true)
		else:
			draw_circle(q, r, c, true, -1.0, true)
	if h == COLLECTION:
		_draw_collection(vr, s, all)
		return
	if off: # a padlock, the goal, its progress
		_lock(gc + Vector2(0, -vr.size.y * 0.02), 30.0 * s)
		var gtxt := goal(h)
		var gs := int(40 * s)
		var gw := FONT.get_string_size(gtxt, HORIZONTAL_ALIGNMENT_LEFT, -1, gs).x
		draw_string(FONT, Vector2(gc.x - gw * 0.5, vr.end.y - 40.0 * s), gtxt, HORIZONTAL_ALIGNMENT_LEFT, -1, gs, Color(1, 0.9, 0.72))
		var pr := progress(h)
		if pr.y > 0.0:
			var pc := gc + Vector2(0, -vr.size.y * 0.02)
			var prr := 44.0 * s
			draw_arc(pc, prr, 0.0, TAU, 40, Color(1, 1, 1, 0.18), 5.0 * s, true)
			draw_arc(pc, prr, -PI * 0.5, -PI * 0.5 + TAU * clampf(pr.x / pr.y, 0.0, 1.0), 40, Color(1.0, 0.8, 0.4), 5.0 * s, true)
	# the four bars against the best of all the ships on the page
	var st := stats(h)
	var top: Array[float] = [1.0, 1.0, 1.0, 1.0]
	for hh in hs:
		if hh != COLLECTION:
			var o := stats(hh)
			for k in 4:
				top[k] = maxf(top[k], o[k])
	var br := _bars_rect()
	_panel(br)
	for k in 4:
		var cell := _cell(br, k)
		var ic := _stat_icons[k]
		var x0 := ic.position.x + ic.size.x + 14.0 * s
		var segs := 6
		var n := clampi(roundi(st[k] / top[k] * segs), 1, segs)
		var sw := (cell.end.x - x0 - 22.0 * s) / segs
		for i in segs:
			var r := Rect2(Vector2(x0 + i * sw, cell.get_center().y - 9.0 * s), Vector2(sw - 5.0 * s, 18.0 * s))
			draw_rect(r, Color(1.0, 0.72, 0.3, 0.45 if off else 0.95) if i < n else Color(1, 1, 1, 0.12))


## The collection: every house ship, won ones in colour with a filled star, the rest dark shapes.
func _draw_collection(vr: Rect2, s: float, all: Array[int]) -> void:
	var cols := 3 if _portrait() else 4
	var rows := ceili(all.size() / float(cols))
	var area := vr.grow(-28.0 * s)
	area.size.y -= 20.0 * s
	var cell := minf(area.size.x / cols, area.size.y / rows)
	var o := area.get_center() - Vector2(cell * cols, cell * rows) * 0.5
	for k in all.size():
		var hh := all[k]
		var c := o + Vector2((k % cols + 0.5) * cell, (k / cols + 0.5) * cell)
		var w := RunState.house_won(hh)
		var tex: Texture2D = _ship_pics.get(hh)
		var d := cell * 0.92
		if tex:
			draw_texture_rect(tex, Rect2(c - Vector2(d, d) * 0.5, Vector2(d, d)), false, Color.WHITE if w else Color(0.2, 0.19, 0.25, 0.85))
		_star(c + Vector2(d * 0.36, -d * 0.36), 8.0 * s, w)


## A five-point star: hollow to fill, filled once won.
func _star(c: Vector2, r: float, filled: bool) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		pts.append(c + Vector2.from_angle(-PI * 0.5 + PI * i / 5.0) * (r if i % 2 == 0 else r * 0.45))
	var gold := Color(1.0, 0.82, 0.4)
	if filled:
		draw_colored_polygon(pts, gold)
	else:
		pts.append(pts[0])
		draw_polyline(pts, Color(gold, 0.8), maxf(1.5, r * 0.14), true)


func _lock(c: Vector2, r: float) -> void:
	var gold := Color(1.0, 0.82, 0.5)
	var w := r * 0.17
	draw_arc(c + Vector2(0, -r * 0.3), r * 0.48, PI, TAU, 24, gold, w, true)
	draw_line(c + Vector2(-r * 0.48, -r * 0.3), c + Vector2(-r * 0.48, 0), gold, w, true)
	draw_line(c + Vector2(r * 0.48, -r * 0.3), c + Vector2(r * 0.48, 0), gold, w, true)
	draw_rect(Rect2(c + Vector2(-r * 0.75, -r * 0.05), Vector2(r * 1.5, r * 1.05)), gold)
	draw_circle(c + Vector2(0, r * 0.4), r * 0.16, Color(0.05, 0.04, 0.03), true, -1.0, true)


func _gui_input(e: InputEvent) -> void:
	var press := e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT
	if e is InputEventScreenTouch or press:
		var down: bool = e.pressed
		var at: Vector2 = e.position
		if down:
			_drag = true
			_drag_x = at.x
			_moved = 0.0
		elif _drag:
			_drag = false
			if _moved > 60.0 * _s():
				step(-1 if at.x > _drag_x else 1)
			elif page == 0: # a tap on a portrait picks it
				var rr := _row_rect()
				if rr.has_point(at):
					var n := starts(side).size()
					var k := clampi(int((at.x - rr.position.x) / rr.size.x * n), 0, n - 1)
					if k != spot:
						spot = k
						_show_world()
		accept_event()
	elif (e is InputEventScreenDrag or e is InputEventMouseMotion) and _drag:
		_moved = maxf(_moved, absf(e.position.x - _drag_x))
		accept_event()
