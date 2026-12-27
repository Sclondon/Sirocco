class_name StartPick
extends Control
## Choosing your side and ship for a run (the user, 2026-12-26: "Rather than picking planet, it should just be faction".
## It replaced their call of 2026-12-23, "Instead of choosing a starting faction, you choose a starting planet"; that
## screen is retired/start_pick_worlds_v1.gd.txt). Of that day's words these stand: "You should also be able to choose
## your starting ship out of the 4 basic, and unlock the others as starters somehow", "The starter ships should be
## comparable, the other ships should be the expensive ones to buy", "You should also be able ro use your planers ship
## as an option, ans unlock it if you win with jt". Over the title scene, dimmed:
##   side: the four faction arcana, as FactionPick had them (the user then: "best cards yet"): one large, its neighbours
##     peeking in, swiped, stepped or tapped, the row going round; the side's seat behind, moved to under a short dark;
##     the side's trait in a line, and the cards it tends to deal as a fan of faces, likeliest first.
##   ship: the seat's house ship first (its house emblem, a star filled once won), the four basics, the side's two other
##     house ships, those of other sides won, Barge and Regent, then the collection of house ships
##     (tools/bake_start_ships.gd). The ship fills the width and turns; what it is good at in a few words (from its
##     numbers against the Drifter's) and four bars; ships you can't take are dark shapes with a rim of light, a lock,
##     the goal and its progress.
##   deal: on launch the run's hand comes out of the seat's world face down and turns over, under 3 s (a tap skips), while
##     the title glides down to the port; then the screen fades away.
## Nothing is drawn again while nothing changes (a page redrawn every frame was most of its cost on a phone).
## The last side (as its seat) and hull are remembered (START_CFG), so a new run is two taps. The rules (the seats, the odds,
## the starters and unlocks, the traits) are RunState's / Data's (afd3's). Look, layout, words and numbers Claude's.

signal chosen(planet: int, hull: int)
signal back

const START_CFG := "user://start.cfg"
var FONT: Font = Fonts.text() # (sentences; names in Fonts.display())
# a soft round glow, white to clear at its edge (Fx's glow.png is an additive sprite: drawn plainly here its square
# edge showed over the galaxy's haze as a pale box)
static var GLOW: Texture2D = _soft_glow()


static func _soft_glow() -> Texture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.45, Color(1, 1, 1, 0.35))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 128
	t.height = 128
	return t
const SHIP_PICS := "res://assets/ui/start/ship_%s.png" # (by lower-case hull name)
const SPIN := 0.45 # the hull's turn, radians a second
const WORLD_SPIN := 0.12 # the world's
const SETTLE := 9.0
const STAT_ICONS := ["crate", "engine", "hull", "fuel"]
const COLLECTION := -2 # the ship page's last tile: the house ships, won ones lit
const DIM := 0.55 # the title scene's darkening under the screen
const SIDE_DIM := 0.3 # and on the side page, where the seat is seen
const DARK := 0.22 # s, the dark coming and going while the title moves to another seat
const DEAL_GAP := 0.09 # s between cards leaving the world
const DEAL_FLY := 0.5 # s a card's flight
const DEAL_HOLD := 0.5 # s the dealt hand stays after the last turns
const DEAL_FADE := 0.4 # s the screen's fade at the end
const TURN_TIME := 0.3

var title: TitleView
var page := 0 # 0 side, 1 ship, 2 the deal
var side := 0
var pos := 0.0 # the arcana row's place, a float while it moves
var target := 0 # where it is going (the row goes round: both run on past 3 and below 0)
var _shown := 0 # the side whose trait and cards are up: the nearest card's
var _seat := -1 # the side whose seat the title stands over (-1 none yet)
var _dark := 0.0 # 0 clear .. 1 dark
var _leaving := false # back to the title once dark
var _drag_from := 0.0
var _vel := 0.0
var _seal: Control # the side's crest on the key that takes it
var hull_id := -1 # the hull shown (a Data.HULLS index, or COLLECTION)
var _arcana: Texture2D
var _ship_pics := {} # house hull -> its small picture (only while the collection is shown)
var _crests: MapUI # (only for its house emblems, MapUI._crest_on; never in the tree)
var _back: Button
var _next: Button
var _next_icon: Icon
var _left: Button
var _right: Button
var _fan: Array[GoodsCard] = []
var _stat_icons: Array[Icon] = []
var _view: SubViewportContainer
var _vp: SubViewport
var _pivot: Node3D
var _cam: Camera3D
var _ship_lights: Array[DirectionalLight3D] = [] # key, fill, rim
var _env: Environment
var _sun: OmniLight3D
var _model: Node3D
var _model_h := -1
var _world: Node3D
var _world_p := -1
var _drag := false
var _drag_x := 0.0
var _moved := 0.0
var _slide := 0.0 # the view's sideways ease after a step
var _dealt: Array[GoodsCard] = []
var _deal_t := -1.0
var _fade := 1.0 # the whole screen's alpha in the deal's end


# ---------------------------------------------------------------- the rules' calls (afd3's)

## Where side f starts, its seat's port. (An array: the tools take the first.)
static func starts(f: int) -> Array[int]:
	return [RunState.home_port(f)]


## The ranks world p tends to deal, likeliest first (at most n).
static func odds(p: int, n := 4) -> Array[int]:
	var out: Array[int] = []
	for r: Array in RunState.start_deal_odds(p):
		if out.size() < n and not out.has(int(r[0])):
			out.append(int(r[0]))
	return out


## The ship page from start world p: p's own house ship, the four basics, its side's two other house ships, those of
## other sides won, Barge and Regent, then the collection tile.
static func hulls_for(p: int) -> Array[int]:
	var out: Array[int] = []
	var own := Data.house_hull(p)
	if own >= 0:
		out.append(own)
	for n: String in Data.STARTER_HULLS:
		out.append(Data.hull_index(n))
	for h in Data.house_hulls():
		if h != own and Data.house_side(h) == Data.start_side(p):
			out.append(h)
	for h in Data.house_hulls():
		if not out.has(h) and RunState.house_won(h):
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
	if is_house(h):
		return "Win in it"
	var id := _unlock_id(h)
	return "" if id == "" else RunState.short_goal(id)


## (have, need); need 0 when there is no count.
static func progress(h: int) -> Vector2:
	var id := _unlock_id(h)
	return Vector2.ZERO if id == "" or is_house(h) else RunState.unlock_progress(id)


## The four bars: hand size, speed, shield, tank.
static func stats(h: int) -> Array[float]:
	var row: Dictionary = Data.HULLS[h]
	return [float(RunState.HOLD_CARDS.get(String(row["name"]), 7)), float(row["speed"]),
		float(row["hull"]) * RunState.SHIELD_PER_HULL, float(row["tank"])]


## What hull h is good at, at most two words each, from its numbers against the first basic's (the Drifter's).
static func strengths(h: int) -> Array[String]:
	var base := Data.hull_index(String(Data.STARTER_HULLS[0]))
	var a := _all_stats(h)
	var b := _all_stats(base)
	var words := ["Big hand", "Fast", "Strong shield", "Long range", "Heavy guns", "More parts", "Fighters"]
	var gains := []
	for k in a.size():
		var g := (a[k] - b[k]) / maxf(b[k], 1.0)
		if g > 0.001:
			gains.append([g, words[k]])
	gains.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) > float(y[0]))
	var out: Array[String] = []
	for g: Array in gains:
		if out.size() < 2:
			out.append(String(g[1]))
	if out.is_empty():
		out.append("All-round")
	return out


static func _all_stats(h: int) -> Array[float]:
	var st := stats(h)
	var row: Dictionary = Data.HULLS[h]
	var n := String(row["name"])
	st.append(float(row.get("guns", 0)))
	st.append(float(RunState.PART_SLOTS.get(n, 3)))
	st.append(float(Data.hull_bay(h)))
	return st


## The side's trait in a line (RunState.trait_text, its first clause).
static func trait_line(f: int) -> String:
	var t := RunState.trait_text(f)
	var cut := t.find(" (")
	return t if cut < 0 else t.substr(0, cut)


static func last() -> Vector2i:
	var cf := ConfigFile.new()
	if cf.load(START_CFG) == OK:
		return Vector2i(int(cf.get_value("run", "planet", -1)), int(cf.get_value("run", "hull", -1)))
	return Vector2i(-1, -1)


## Where the last run's side starts (the first side before any choice; a world kept from before 2026-12-26 counts as its
## side's seat).
static func last_planet() -> int:
	var p := last().x
	return RunState.home_port(maxi(0, Data.start_side(p)) if p >= 0 else 0)


## The hull chosen last (the first basic before any choice).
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
	_view.stretch = false # (true only while open: see close)
	_view.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# the clear view holds colour already times its alpha (blended clouds at the limb, the added air), so it is laid
	# over the screen premultiplied: drawn plainly, the thin edge of the clouds came out as a hard dark ring
	var pm := CanvasItemMaterial.new()
	pm.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	_view.material = pm
	add_child(_view)
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.msaa_3d = Viewport.MSAA_2X
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_vp.size = Vector2i(2, 2) # (not the 512x512 a new one has, 3 MB with MSAA, until open)
	_view.add_child(_vp)
	var we := WorldEnvironment.new()
	_env = Environment.new()
	_env.background_mode = Environment.BG_CLEAR_COLOR
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color(0.7, 0.68, 0.65)
	_env.ambient_light_energy = 0.75
	we.environment = _env
	_vp.add_child(we)
	# the ship's lights: key, fill and a rim from behind (the locked ships' only light)
	for l in [[Vector3(-45, 35, 0), 1.5, Color(1.0, 0.92, 0.82)], [Vector3(-15, 210, 0), 0.8, Color(0.7, 0.8, 1.0)],
			[Vector3(-10, 180, 0), 0.8, Color(1.0, 0.85, 0.6)]]:
		var d := DirectionalLight3D.new()
		d.rotation_degrees = l[0]
		d.light_energy = l[1]
		d.light_color = l[2]
		_vp.add_child(d)
		_ship_lights.append(d)
	_sun = OmniLight3D.new() # the world's own star (planets read their sun from their material; this lights the air)
	_sun.omni_range = 1e6
	_sun.omni_attenuation = 0.0
	_sun.light_energy = 1.6
	_sun.light_cull_mask = 0xFFFFF
	_vp.add_child(_sun)
	_pivot = Node3D.new()
	_vp.add_child(_pivot)
	_cam = Camera3D.new()
	_cam.fov = 30.0
	_cam.cull_mask = 0xFFFFF
	_vp.add_child(_cam)
	for k in 4:
		var c := GoodsCard.new()
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.bare = true
		add_child(c)
		_fan.append(c)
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
	_seal = Control.new()
	_seal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_seal.draw.connect(func() -> void: GoodsCard.draw_logo(_seal, Rect2(Vector2.ZERO, _seal.size), _shown, true))
	_next.add_child(_seal)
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
	side = maxi(0, Data.start_side(last_planet()))
	target = side
	pos = side
	_shown = side
	_seat = -1
	_dark = 0.0
	_leaving = false
	hull_id = last_hull()
	_deal_t = -1.0
	_fade = 1.0
	modulate.a = 1.0
	_view.stretch = true
	show()
	_set_page(0)


## Frees what only this screen uses: the arcana, the pictures, the world and the hull.
func close() -> void:
	hide()
	if get_parent() != title:
		reparent(title)
	title.hide_home(false)
	if title.main.state == Main.S.TITLE or title.main.state == Main.S.PORT:
		title.main.ship.visible = true
	_arcana = null
	_ship_pics.clear()
	if _crests != null:
		_crests.free()
		_crests = null
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	# closed, the view holds no picture: stretched, it took the screen's new size when the phone turned behind it
	# (896x896 with MSAA, 6 MB, after turning while docked)
	_view.stretch = false
	_vp.size = Vector2i(2, 2)
	_drop_model()
	_drop_world()
	for c in _dealt:
		c.queue_free()
	_dealt.clear()
	_deal_t = -1.0


## Where the run would start: the side's seat.
func planet() -> int:
	return RunState.home_port(side)


## The ship page's list from the chosen world.
func ships() -> Array[int]:
	return hulls_for(planet())


func hull() -> int:
	var l := ships()
	return hull_id if l.has(hull_id) else l[0]


func locked() -> bool:
	return is_locked(hull(), planet())


## Turns the row to side f, the short way round.
func pick_side(f: int) -> void:
	if page == 0:
		_turn_to(target + posmod(f - side + 1, 4) - 1)


func _turn_to(t: int) -> void:
	target = t
	side = posmod(t, 4)


func step(d: int) -> void:
	if page == 0:
		_turn_to(target + d)
		return
	elif page == 1:
		var l := ships()
		hull_id = l[posmod(l.find(hull()) + d, l.size())]
		_show_hull()
	_slide = -float(d)


func _set_page(p: int) -> void:
	page = p
	_left.visible = p != 2
	_right.visible = p != 2
	_seal.visible = p == 0
	_back.visible = p != 2
	_next.visible = p != 2
	_view.visible = p != 0
	# the title's own ship would sit in front of what is chosen, and in the deal it glided across the world: shown
	# again on close. Behind the ship only the galaxy and stars stay; the side page and the deal show the real seat.
	title.main.ship.visible = false
	if p == 1:
		pos = target
		_shown = side
		_dark = 0.0
		_seat = side
		title.set_home(planet())
	title.hide_home(p == 1)
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED if p == 0 else SubViewport.UPDATE_ALWAYS
	_next_icon.set_kind("check" if p == 0 else "launch", Color(0.85, 1.0, 0.95))
	if p == 1:
		_drop_world()
		_show_hull()
	elif p == 2:
		_drop_model()
		_show_world()
	else:
		_drop_model()
		_drop_world()
	_refresh()
	_layout()


func _on_next() -> void:
	if page == 0:
		_set_page(1)
	elif page == 1 and not locked():
		save(planet(), hull())
		chosen.emit(planet(), hull())


func _on_back() -> void:
	if page == 1:
		_set_page(0)
	elif page == 0:
		_leaving = true # (the title comes back out of the dark, over its own world)


## The seat's world for the deal: the title scene stands over it (the glide starts there) and it turns large in the view.
func _show_world() -> void:
	var p := planet()
	title.set_home(p)
	if _world_p != p:
		_drop_world()
		_world = Models.planet(p)
		var at := Data.planet_pos(p)
		_world.position = at
		_vp.add_child(_world)
		_world.set_meta("tier", 2) # (the full maps, Models.set_detail's top tier: the world fills a third of the screen here)
		Models.set_maps(_world, true)
		var air := _world.find_child("Air", true, false) # (added light on a clear view leaves its alpha as a dark ring: the glow behind stands in)
		if air != null:
			air.visible = false
		_world_p = p
		var sun := Data.system_pos(Data.planet_system(p))
		_sun.position = sun
		var r := Data.planet_radius(p)
		var to_sun := (sun - at).normalized()
		var from := to_sun.rotated(Vector3.UP, deg_to_rad(100.0)) # sunlit from the side
		var dist := r * 1.12 / sin(deg_to_rad(_cam.fov * 0.5))
		_cam.position = at + (from + Vector3(0, 0.22, 0)).normalized() * dist
		_cam.look_at(at, Vector3.UP)
		_cam.far = dist * 4.0
		_cam.near = dist * 0.05
	for l in _ship_lights:
		l.visible = false
	_sun.visible = true
	_env.ambient_light_energy = 0.25
	_refresh()


func _drop_world() -> void:
	if _world != null:
		_world.queue_free()
		_world = null
		_world_p = -1


func _drop_model() -> void:
	if _model != null:
		_model.queue_free()
		_model = null
		_model_h = -1


## The fan, the crest, the next key.
func _refresh() -> void:
	var o := odds(RunState.home_port(_shown), _fan.size())
	for k in _fan.size():
		var c := _fan[k]
		c.visible = page == 0 and k < o.size()
		if k < o.size():
			c.deal(_shown, o[k])
	_seal.queue_redraw()
	var off := page == 1 and locked()
	_next.disabled = off
	_next_icon.modulate.a = 0.35 if off else 1.0
	for ic in _stat_icons:
		ic.visible = page == 1 and hull() != COLLECTION
		ic.modulate.a = 0.55 if off else 1.0
	queue_redraw()


func _show_hull() -> void:
	var h := hull()
	_sun.visible = false
	if h == COLLECTION:
		_drop_model()
		for hh in Data.house_hulls():
			var path := SHIP_PICS % String(Data.HULLS[hh].name).to_lower()
			if not _ship_pics.has(hh) and ResourceLoader.exists(path):
				_ship_pics[hh] = load(path)
		_refresh()
		return
	_ship_pics.clear()
	if _model_h != h:
		_drop_model()
		_model = Models.hull_ship(h)
		_pivot.add_child(_model)
		_model_h = h
		_pivot.rotation.y = 0.6
		_frame_hull()
	# a ship you can't take is a dark shape: only the rim light from behind
	var off := locked()
	_ship_lights[0].visible = not off
	_ship_lights[1].visible = not off
	_ship_lights[2].visible = true
	_ship_lights[2].light_energy = 3.2 if off else 0.9
	_env.ambient_light_energy = 0.03 if off else 0.75
	_refresh()


## Fits the hull to the view: its widest turn across the view's width, its height in the view's height.
func _frame_hull() -> void:
	var box := _bounds(_model)
	_model.global_position -= box.get_center()
	var across := Vector2(box.size.x, box.size.z).length() * 0.5 # (the most it reaches out as it turns)
	var up := box.size.y * 0.5
	var vr := _view_rect()
	var aspect := vr.size.x / maxf(vr.size.y, 1.0)
	var tv := tan(deg_to_rad(_cam.fov * 0.5))
	# upright, a locked ship keeps above its padlock and goal (they stand in the view's lower part): its height fits the
	# part above them and it is lifted into it (the Barge stood over its goal, 2026-12-24); held sideways they are beside it
	var hf := 1.0
	if locked() and _portrait():
		hf = clampf((vr.size.y * 0.8 - 40.0 * _s()) / maxf(vr.size.y, 1.0), 0.4, 1.0)
	var dist := maxf(across / (tv * aspect) * 0.9, maxf(up, across * 0.45) / (tv * hf) * 1.05) # (fills the width between the arrows at its widest turn)
	var pitch := deg_to_rad(16.0)
	# (never so near that the longest hull leaves the view side on: its own half length, square to the pivot. A hull of many
	# parts measures smaller across, turned, than the same hull in one mesh, and Karst ran off both edges)
	var turned := _pivot.rotation.y
	_pivot.rotation.y = 0.0
	var own := _bounds(_model)
	_pivot.rotation.y = turned
	var c := _pivot.global_position
	var half := maxf(maxf(own.end.x - c.x, c.x - own.position.x), maxf(own.end.z - c.z, c.z - own.position.z))
	var near := minf(minf(own.size.x, own.size.z) * 0.5, half * 0.25) # (its side toward the camera is that much nearer)
	dist = maxf(dist, half / (tv * aspect) * 1.04 + near)
	_cam.position = Vector3(0, sin(pitch), cos(pitch)) * dist
	_cam.look_at(Vector3.ZERO, Vector3.UP)
	_cam.position -= _cam.global_basis.y * (1.0 - hf) * tv * dist
	_cam.near = maxf(0.05, dist * 0.02)
	_cam.far = dist * 4.0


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
	if _model != null:
		_pivot.rotation.y += SPIN * delta
	if _world != null:
		_world.rotate_y(WORLD_SPIN * delta)
	_slide = lerpf(_slide, 0.0, 1.0 - exp(-SETTLE * delta))
	_view.position.x = _view_rect().position.x + _slide * size.x * 0.18
	if _deal_t >= 0.0:
		_deal_step(delta)
	if page == 0:
		_side_step(delta)


## The side page: the row easing onto its card, the trait and cards changing over with it, the title moved to the side's
## seat in the dark once the row is nearly still.
func _side_step(delta: float) -> void:
	var was := Vector2(pos, _dark)
	if not _drag:
		pos = lerpf(pos, float(target), 1.0 - exp(-SETTLE * delta))
		if absf(pos - target) < 0.002:
			pos = target
	var near := posmod(roundi(pos), 4)
	if near != _shown:
		_shown = near
		_refresh()
	var still := not _drag and absf(pos - target) < 0.2
	if _leaving or (still and _seat != side):
		_dark = minf(1.0, _dark + delta / DARK)
		if _dark >= 1.0:
			if _leaving:
				_leaving = false
				back.emit()
				return
			_seat = side
			title.set_home(planet())
	else:
		_dark = maxf(0.0, _dark - delta / DARK)
	if was != Vector2(pos, _dark):
		var a := clampf(1.0 - absf(_off(_shown)) * 2.6, 0.0, 1.0)
		for c in _fan:
			c.modulate.a = a
		queue_redraw()


## How far side f's card is from the middle, the short way round the row (-2..2).
func _off(f: int) -> float:
	return fposmod(f - pos + 2.0, 4.0) - 2.0


# ---------------------------------------------------------------- the deal

## Plays the run's hand coming out of the world face down and turning over (called once the run exists, while the
## title glides down to the port); the screen then fades and closes itself. A tap skips to the fade.
func deal_hand(hand: Array[int]) -> void:
	var host := title.get_parent() # (the title is hidden as the port opens: the deal stands over both)
	if get_parent() != host:
		reparent(host)
		host.move_child(self, -1)
	page = 2
	_drop_model()
	_show_world()
	_set_page(2)
	for c in _dealt:
		c.queue_free()
	_dealt.clear()
	for k in hand.size():
		var c := GoodsCard.new()
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.bare = true
		var id := hand[k]
		if Cards.is_joker(id):
			c.deal(GoodsCard.SUIT_JOKER, 0)
		else:
			c.deal(Cards.suit(id), Cards.rank(id))
		c.face_down = true
		c.visible = false
		add_child(c)
		_dealt.append(c)
	_deal_t = 0.0
	_layout()


func _deal_end() -> float:
	return DEAL_GAP * maxi(0, _dealt.size() - 1) + DEAL_FLY + TURN_TIME + DEAL_HOLD


func _deal_step(delta: float) -> void:
	_deal_t += delta
	var n := _dealt.size()
	var vr := _view_rect()
	var from := vr.get_center()
	for k in n:
		var c := _dealt[k]
		var t0 := k * DEAL_GAP
		var u := clampf((_deal_t - t0) / DEAL_FLY, 0.0, 1.0)
		c.visible = _deal_t >= t0
		var home: Vector2 = c.get_meta("home", from)
		var e := 1.0 - pow(1.0 - u, 3.0)
		var sz: Vector2 = c.get_meta("size", Vector2(60, 100))
		c.size = sz
		c.pivot_offset = sz * 0.5
		c.position = from.lerp(home, e) - sz * 0.5
		c.scale = Vector2.ONE * lerpf(0.25, 1.0, e)
		c.rotation = lerpf(0.0, float(c.get_meta("tilt", 0.0)), e)
		if u >= 1.0 and c.face_down and not c.has_meta("turned"):
			c.set_meta("turned", true)
			c.flip(false, TURN_TIME)
	var end := _deal_end()
	if _deal_t > end:
		_fade = 1.0 - clampf((_deal_t - end) / DEAL_FADE, 0.0, 1.0)
		modulate.a = _fade
		if _fade <= 0.0:
			close()


func _skip_deal() -> void:
	var end := _deal_end()
	if _deal_t < end:
		_deal_t = end
		for c in _dealt:
			c.visible = true
			if c.face_down:
				c.face_down = false


# ---------------------------------------------------------------- layout

func _s() -> float:
	return clampf(minf(size.x, size.y) / 720.0, 0.55, 1.2)


func _portrait() -> bool:
	return size.y >= size.x


func _next_rect() -> Rect2:
	var s := _s()
	var b := 120.0 * s
	if _portrait():
		return Rect2(Vector2(size.x * 0.5 - b * 1.05, size.y * 0.9 - b * 0.5), Vector2(b * 2.1, b))
	return Rect2(Vector2(size.x * 0.77 - b * 1.05, size.y - b - 24.0 * s), Vector2(b * 2.1, b))


## The 3D view: the seat's world (the deal) or the ship (ship page).
func _view_rect() -> Rect2:
	var s := _s()
	if page == 1:
		if _portrait():
			return Rect2(Vector2(0, 120.0 * s), Vector2(size.x, size.y * 0.46))
		return Rect2(Vector2(0, 90.0 * s), Vector2(size.x * 0.56, size.y - 174.0 * s)) # (held sideways: room under it for the dots and the line of what it is good at, 2026-12-24; it was 120 and the line fell off the screen)
	if _portrait():
		var d := minf(size.x * 0.7, size.y * 0.36)
		return Rect2(Vector2(size.x * 0.5 - d * 0.5, maxf(150.0 * s, size.y * 0.33 - d * 0.5)), Vector2(d, d))
	var d2 := minf(size.y * 0.7, size.x * 0.33)
	return Rect2(Vector2(size.x * 0.22 - d2 * 0.5, size.y * 0.5 - d2 * 0.5), Vector2(d2, d2))


## The chosen arcana (side page): upright over the trait and the fan, held sideways at their left.
func _card_box() -> Rect2:
	var s := _s()
	var k := float(FactionPick.CARD.y) / FactionPick.CARD.x
	if _portrait():
		var top := 128.0 * s
		var h := minf(_next_rect().position.y - 20.0 * s - _fan_h() - 118.0 * s - top, size.x * 0.75 * k)
		var room := _next_rect().position.y - 20.0 * s - _fan_h() - 118.0 * s - top
		return Rect2(Vector2(size.x * 0.5 - h / k * 0.5, top + (room - h) * 0.5), Vector2(h / k, h))
	var h2 := minf(size.y * 0.84, size.x * 0.3 * k)
	return Rect2(Vector2(size.x * 0.27 - h2 / k * 0.5, size.y * 0.5 - h2 * 0.5), Vector2(h2 / k, h2))


## The fan's height upright: what a short screen can spare.
func _fan_h() -> float:
	return clampf(size.y * 0.17, 150.0 * _s(), 230.0 * _s())


## The side's trait, a line (side page).
func _caption_y() -> float:
	var s := _s()
	if _portrait():
		return _card_box().end.y + 58.0 * s
	return 150.0 * s


## The fan of faces (side page): the band it fills.
func _fan_rect() -> Rect2:
	var s := _s()
	var nr := _next_rect()
	if _portrait():
		return Rect2(Vector2(24.0 * s, nr.position.y - 20.0 * s - _fan_h()), Vector2(size.x - 48.0 * s, _fan_h()))
	var x0 := size.x * 0.52
	var top2 := _caption_y() + 70.0 * s
	return Rect2(Vector2(x0, top2), Vector2(size.x - x0 - 24.0 * s, nr.position.y - 16.0 * s - top2))


## The dealt hand's band: under the world upright, beside it held sideways.
func _deal_rect() -> Rect2:
	var s := _s()
	var vr := _view_rect()
	if _portrait():
		var top := vr.end.y + 28.0 * s
		return Rect2(Vector2(20.0 * s, top), Vector2(size.x - 40.0 * s, size.y - 36.0 * s - top))
	var x0 := vr.end.x + 32.0 * s
	return Rect2(Vector2(x0, 32.0 * s), Vector2(size.x - x0 - 28.0 * s, size.y - 64.0 * s))


## The ship page's bars.
func _bars_rect() -> Rect2:
	var s := _s()
	var vr := _view_rect()
	if _portrait():
		return Rect2(Vector2(28.0 * s, vr.end.y + 70.0 * s), Vector2(size.x - 56.0 * s, 170.0 * s))
	return Rect2(Vector2(size.x * 0.58, 170.0 * s), Vector2(size.x * 0.39, 260.0 * s))


func _layout() -> void:
	if size.x <= 0.0:
		return
	var s := _s()
	_back.size = Vector2(88, 88) * s
	_back.position = Vector2(24, 24) * s
	var nr := _next_rect()
	_next.position = nr.position
	_next.size = nr.size
	_next_icon.size = Vector2(nr.size.y, nr.size.y) * 0.6
	_next_icon.position = (nr.size - _next_icon.size) * 0.5
	if page == 0: # (a tick beside the side's crest)
		_next_icon.position.x = nr.size.x * 0.3 - _next_icon.size.x * 0.5
		_seal.size = Vector2(nr.size.y, nr.size.y) * 0.66
		_seal.position = Vector2(nr.size.x * 0.69, nr.size.y * 0.5) - _seal.size * 0.5
	var vr := _view_rect()
	_view.position = vr.position
	_view.size = vr.size
	var w2 := 96.0 * s
	_left.size = Vector2(w2, w2)
	_right.size = Vector2(w2, w2)
	_left.position = Vector2(vr.position.x + 8.0 * s, vr.get_center().y - w2 * 0.5)
	_right.position = Vector2(vr.end.x - w2 - 8.0 * s, vr.get_center().y - w2 * 0.5)
	if page == 0: # (either side of the key that takes it)
		_left.position = Vector2(nr.position.x - w2 - 28.0 * s, nr.get_center().y - w2 * 0.5)
		_right.position = Vector2(nr.end.x + 28.0 * s, nr.get_center().y - w2 * 0.5)
	if _model != null:
		_frame_hull()
	# the fan of faces, overlapping a little
	var fr := _fan_rect()
	var ch := minf(fr.size.y, 230.0 * s)
	var cw := ch * 0.6
	var ax := fr.position.x
	var room := fr.end.x - ax
	var step_x := minf(cw * 0.86, (room - cw) / 3.0)
	var fx := ax + (room - (cw + step_x * 3.0)) * 0.5
	for k in _fan.size():
		var c := _fan[k]
		c.size = Vector2(cw, ch)
		c.pivot_offset = Vector2(cw * 0.5, ch)
		c.rotation = deg_to_rad((k - 1.5) * 5.0)
		c.position = Vector2(fx + k * step_x, fr.position.y + (fr.size.y - ch) * 0.5)
	# the dealt hand: as large as the band under the world allows, in whichever number of rows gives the biggest card,
	# the block centred in the band
	var n := _dealt.size()
	if n > 0:
		var dr := _deal_rect()
		var g := 14.0 * s
		var rows := 1
		var dh := 0.0
		for rr in range(1, 4):
			var pr := ceili(n / float(rr))
			var h := minf((dr.size.y - g * (rr - 1)) / rr, (dr.size.x - g * (pr - 1)) / pr / 0.6)
			if h > dh:
				dh = h
				rows = rr
		dh = minf(dh, 330.0 * s)
		var per := ceili(n / float(rows))
		var dw := dh * 0.6
		var sx := dw + g
		var top := dr.position.y + (dr.size.y - (dh * rows + g * (rows - 1))) * 0.5
		for k in n:
			var r := k / per
			var i := k % per
			var in_row := mini(per, n - r * per)
			var row_w2 := dw + sx * (in_row - 1)
			var cx := dr.position.x + (dr.size.x - row_w2) * 0.5 + dw * 0.5 + i * sx
			var cy := top + dh * 0.5 + r * (dh + g)
			_dealt[k].set_meta("home", Vector2(cx, cy))
			_dealt[k].set_meta("size", Vector2(dw, dh))
			_dealt[k].set_meta("tilt", deg_to_rad((i - (in_row - 1) * 0.5) * 2.0))
	# the stat icons, one to a cell of the bars' panel
	var br := _bars_rect()
	for k in 4:
		var cell := _cell(br, k)
		var isz := minf(52.0 * s, cell.size.y * 0.7)
		_stat_icons[k].size = Vector2(isz, isz)
		_stat_icons[k].position = cell.position + Vector2(18.0 * s, (cell.size.y - isz) * 0.5)
	queue_redraw()


func _cell(br: Rect2, k: int) -> Rect2:
	if _portrait():
		return Rect2(br.position + Vector2((k % 2) * br.size.x * 0.5, (k / 2) * br.size.y * 0.5), br.size * 0.5)
	return Rect2(br.position + Vector2(0, k * br.size.y * 0.25), Vector2(br.size.x, br.size.y * 0.25))


# ---------------------------------------------------------------- drawing

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.0, 0.0, 0.02, lerpf(SIDE_DIM, 1.0, _dark) if page == 0 else DIM))
	var s := _s()
	if page == 1:
		_draw_ship_page(s)
	elif page == 0:
		_draw_side_page(s)
	else: # (the deal: a soft glow behind the world in the side's colour)
		var vr := _view_rect()
		draw_texture_rect(GLOW, Rect2(vr.get_center() - vr.size * 0.75, vr.size * 1.5), false, Color(_metal(side), 0.16))


func _panel(r: Rect2) -> void:
	var sb := StyleBoxFlat.new() # a soft dark shade under words
	sb.bg_color = Color(0, 0, 0, 0.4)
	sb.set_corner_radius_all(int(26 * _s()))
	draw_style_box(sb, r)


func _metal(f: int) -> Color:
	return GoodsCard.SUITS[f].metal if f >= 0 and f < 4 else Color(1, 0.9, 0.7)


## The arcana row, far ones first, then the trait and four marks.
func _draw_side_page(s: float) -> void:
	var box := _card_box()
	if _arcana != null:
		var order := [0, 1, 2, 3]
		order.sort_custom(func(a: int, b: int) -> bool: return absf(_off(a)) > absf(_off(b)))
		for f: int in order:
			var off := _off(f)
			var u := clampf(absf(off), 0.0, 1.0)
			var a := 1.0 - clampf((absf(off) - 1.0) * 1.6, 0.0, 1.0)
			if a <= 0.0:
				continue
			var sz := box.size * lerpf(1.0, 0.8, u)
			var c := box.get_center() + Vector2(off * box.size.x * 0.9, absf(off) * box.size.y * 0.04)
			var l := lerpf(1.0, 0.5, u)
			draw_texture_rect_region(_arcana, Rect2(c - sz * 0.5, sz), FactionPick.card_rect(f), Color(l, l, l, a))
	var cx := size.x * 0.5 if _portrait() else size.x * 0.76
	var room := size.x - 28.0 * s if _portrait() else size.x * 0.44
	var y := _caption_y()
	var line := trait_line(_shown)
	var ls := int(42 * s)
	var lw := FONT.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, ls).x
	if lw > room:
		ls = int(ls * room / lw)
		lw = FONT.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, ls).x
	var col := _metal(_shown).lerp(Color.WHITE, 0.7)
	col.a = clampf(1.0 - absf(_off(_shown)) * 2.6, 0.0, 1.0)
	draw_string_outline(FONT, Vector2(cx - lw * 0.5, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, ls, int(8 * s), Color(0, 0, 0, 0.6 * col.a))
	draw_string(FONT, Vector2(cx - lw * 0.5, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, ls, col)
	for k in 4:
		var q := Vector2(cx + (k - 1.5) * 34.0 * s, y + 32.0 * s)
		var r := (8.0 if k == _shown else 5.5) * s
		var mc := _metal(k)
		mc.a = 1.0 if k == _shown else 0.45
		draw_colored_polygon(PackedVector2Array([q + Vector2(0, -r * 1.3), q + Vector2(r, 0), q + Vector2(0, r * 1.3), q + Vector2(-r, 0)]), mc)


func _draw_ship_page(s: float) -> void:
	var h := hull()
	var vr := _view_rect()
	var off := locked()
	var gc := vr.get_center()
	var gr := minf(vr.size.x, vr.size.y) * 0.55
	draw_texture_rect(GLOW, Rect2(gc - Vector2(gr, gr), Vector2(gr, gr) * 2.0), false, Color(1.0, 0.78, 0.5, 0.2 if off else 0.12))
	var hs := ships()
	var fs := Fonts.dsize(int(66 * s))
	var df := Fonts.display()
	var all := Data.house_hulls()
	var won := 0
	for hh in all:
		if RunState.house_won(hh):
			won += 1
	var name_ := "%d / %d" % [won, all.size()] if h == COLLECTION else String(Data.HULLS[h]["name"])
	var nw := df.get_string_size(name_, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	while fs > 20 and nw > (size.x if _portrait() else size.x * 0.46) - 140.0 * s: # (crest and star either side: shrink rather than clip)
		fs -= 2
		nw = df.get_string_size(name_, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var nx := size.x * 0.5 if _portrait() else gc.x
	var ny := 84.0 * s
	draw_string(df, Vector2(nx - nw * 0.5, ny), name_, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 0.9, 0.7, 0.7 if off and h != COLLECTION else 1.0))
	if is_house(h): # its house's emblem before the name, after it a star, filled once won
		var cr := 22.0 * s
		var cy := ny - fs * 0.3
		var logo := Data.FACTIONS.find_custom(func(row: Dictionary) -> bool: return String(row.name) == String(Data.HULLS[h].house))
		if logo >= 0: # (the four that lead a side wear its logo)
			var lr := cr * 1.35
			GoodsCard.draw_logo(self, Rect2(Vector2(nx - nw * 0.5 - lr - 14.0 * s, cy) - Vector2(lr, lr), Vector2(lr, lr) * 2.0), logo, true)
		else:
			if _crests == null:
				_crests = MapUI.new()
			_crests._crest_on(self, String(Data.HULLS[h].house), Vector2(nx - nw * 0.5 - cr - 16.0 * s, cy), cr, _metal(Data.start_side(planet())).lerp(Color.WHITE, 0.3))
		_star(Vector2(nx + nw * 0.5 + cr + 16.0 * s, cy), cr, RunState.house_won(h))
	# (upright, the collection's grid runs down past the view, so its dots go under the grid)
	var dot_y := _bars_rect().end.y + 24.0 * s if h == COLLECTION and _portrait() else vr.end.y + 14.0 * s
	for k in hs.size(): # the dots: which ship, the ones you can't take hollow, the collection a ring of dots
		var q := Vector2(gc.x + (k - (hs.size() - 1) * 0.5) * 30.0 * s, dot_y)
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
	# what it is good at, under the dots
	var good := " · ".join(strengths(h))
	var gs := int(38 * s)
	var gw := FONT.get_string_size(good, HORIZONTAL_ALIGNMENT_LEFT, -1, gs).x
	draw_string(FONT, Vector2(gc.x - gw * 0.5, vr.end.y + 54.0 * s), good, HORIZONTAL_ALIGNMENT_LEFT, -1, gs, Color(0.85, 1.0, 0.95, 0.6 if off else 1.0))
	if off: # a padlock, the goal, its progress
		var lc := gc + Vector2(0, vr.size.y * 0.3)
		if not _portrait(): # (held sideways: under the bars, clear of the ship; over it the goal was hard to read, 2026-12-24)
			lc = Vector2(_bars_rect().get_center().x, lerpf(_bars_rect().end.y, _next_rect().position.y, 0.35))
		var pr := progress(h)
		if pr.y > 0.0:
			var prr := 30.0 * s
			draw_arc(lc, prr, 0.0, TAU, 40, Color(1, 1, 1, 0.18), 4.0 * s, true)
			draw_arc(lc, prr, -PI * 0.5, -PI * 0.5 + TAU * clampf(pr.x / pr.y, 0.0, 1.0), 40, Color(1.0, 0.8, 0.4), 4.0 * s, true)
		_lock(lc, 22.0 * s)
		var gtxt := goal(h)
		var ts := int(38 * s)
		var tw := FONT.get_string_size(gtxt, HORIZONTAL_ALIGNMENT_LEFT, -1, ts).x
		draw_string_outline(FONT, Vector2(lc.x - tw * 0.5, lc.y + 62.0 * s), gtxt, HORIZONTAL_ALIGNMENT_LEFT, -1, ts, int(6 * s), Color(0, 0, 0, 0.7))
		draw_string(FONT, Vector2(lc.x - tw * 0.5, lc.y + 62.0 * s), gtxt, HORIZONTAL_ALIGNMENT_LEFT, -1, ts, Color(1, 0.9, 0.72))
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
		var x0 := ic.position.x + ic.size.x + 12.0 * s
		var segs := 6
		var n := clampi(roundi(st[k] / top[k] * segs), 1, segs)
		var sw := (cell.end.x - x0 - 20.0 * s) / segs
		for i in segs:
			var r := Rect2(Vector2(x0 + i * sw, cell.get_center().y - 8.0 * s), Vector2(sw - 5.0 * s, 16.0 * s))
			draw_rect(r, Color(1.0, 0.72, 0.3, 0.45 if off else 0.95) if i < n else Color(1, 1, 1, 0.12))


## The collection: every house ship, won ones in colour with a filled star, the rest dark shapes with a rim of light.
func _draw_collection(vr: Rect2, s: float, all: Array[int]) -> void:
	var cols := 3 if _portrait() else 4
	var rows := ceili(all.size() / float(cols))
	# (between the arrow keys, clear of them: their outer edge is 8 + 96 in from the view's sides)
	var inset := 120.0 * s
	var area := Rect2(vr.position + Vector2(inset, 0), vr.size - Vector2(inset * 2.0, 0))
	if _portrait():
		area = Rect2(Vector2(inset, vr.position.y), Vector2(size.x - inset * 2.0, _bars_rect().end.y - vr.position.y))
	var cell := minf(area.size.x / cols, area.size.y / rows)
	var o := area.get_center() - Vector2(cell * cols, cell * rows) * 0.5
	var rim := maxf(1.5, 2.2 * s)
	for k in all.size():
		var hh := all[k]
		var c := o + Vector2((k % cols + 0.5) * cell, (k / cols + 0.5) * cell)
		var w := RunState.house_won(hh)
		var tex: Texture2D = _ship_pics.get(hh)
		var d := cell * 0.96
		var r := Rect2(c - Vector2(d, d) * 0.5, Vector2(d, d))
		if tex:
			if w:
				draw_texture_rect(tex, r, false)
			else:
				for i in 8: # the rim: the shape drawn in warm light a little out each way, the dark shape over it
					var off := Vector2.from_angle(TAU * i / 8.0) * rim
					draw_texture_rect(tex, Rect2(r.position + off, r.size), false, Color(4.0, 3.0, 1.8, 0.35))
				draw_texture_rect(tex, r, false, Color(0.06, 0.055, 0.08, 1.0))
		_star(c + Vector2(d * 0.34, -d * 0.3), 9.0 * s, w)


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
		if page == 2:
			if down:
				_skip_deal()
			accept_event()
			return
		if down:
			_drag = true
			_drag_x = at.x
			_moved = 0.0
			_drag_from = pos
			_vel = 0.0
		elif _drag:
			_drag = false
			if page == 0:
				if _moved > 12.0:
					_turn_to(roundi(pos + clampf(_vel * 0.15, -0.6, 0.6)))
				elif at.y < _card_box().end.y: # a tap on a neighbour turns to it
					if at.x < _card_box().position.x:
						step(-1)
					elif at.x > _card_box().end.x and (_portrait() or at.x < size.x * 0.52):
						step(1)
			elif _moved > 60.0 * _s():
				step(-1 if at.x > _drag_x else 1)
		accept_event()
	elif (e is InputEventScreenDrag or e is InputEventMouseMotion) and _drag:
		_moved = maxf(_moved, absf(e.position.x - _drag_x))
		if page == 0:
			var was := pos
			pos = _drag_from - (e.position.x - _drag_x) / (_card_box().size.x * 0.9)
			_vel = (pos - was) / maxf(get_process_delta_time(), 0.001)
		accept_event()
