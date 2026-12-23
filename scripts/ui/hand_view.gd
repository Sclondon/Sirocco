class_name HandView
extends Control
## The hand opened in flight (the user, 2026-12-23: "To see your hand you should tap on it following you"). A tap on
## the towed line (CardTow.card_at, acd1e's) sweeps the cards up from their places behind the ship into a large
## overlapping row above the desk (two rows past SPLIT cards), the world dimmed and held (Main's POPUP state, as the
## encounter box; the tow's line fades while it is up, `CardTow.hide_line`). In it:
## - a tap on a card raises it large in the middle; a tap anywhere lowers it again;
## - the sort key orders by rank or by faction (as the trade tray's);
## - the sets key groups the cards into the sets they make (Cards.partition at base values) and names each;
## - a spice card pulled onto the desk's fuel bubble (Console.bubble, af50922's) dissolves into the tank
##   (RunState.consume_spice); the bubble shows what it would add while one is held, if it can (`preview`).
## - strong sets the hand is one card short of (NearSets: four of a kind, full house, run or flush of five, the four
##   spices; the best two) show the missing card as a ghost beside its fellows, with the set's multiplier: in the sets
##   view as a group of their own, named; in the plain view quietly, after the last of its fellows.
## A tap outside the cards (or on their place behind the ship) sweeps them back. No selling. An empty hand has
## nothing to tap. The first time the ship carries cards one soft pulse runs along the line (settings hand/hinted).
## Everything is hit-tested here (`_input`), so the stick, the dash and the console never see a touch while it is up.
## Layout and numbers Claude's.

const SWEEP := 0.3 # s each way
const SPLIT := 6 # more cards than this: two rows (portrait)
const SHOW := 0.5 # the share of each overlapped card left showing (rank and emblem sit in the left 30%)
const TAP_MOVE := 22.0 # units: more is a drag
const TAP_TIME := 0.35
const KEY := 96.0
const HINT_TIME := 1.8

var main: Main
var open := false
var sort_by_suit := false
var sets_on := false

var _t := 0.0 # 0 shut .. 1 open
var _dir := 0 # 1 opening, -1 closing, 0 still
var _cards: Array = [] # {node: GoodsCard, i: hand index, from: pose, cur: pose}
var _home: Dictionary = {} # hand index -> pose where it hung in the line when opened
var _raised := -1 # hand index raised large, -1 none
var _labels: Array = [] # set names while sets_on
var _ghosts: Array = [] # NearSets.Ghost, one a draw shown
var _gpose: Array = [] # each ghost's pose now
var _dim: ColorRect
var _deck: Control # the cards' parent
var _sort_b: Button
var _sets_b: Button
var _sort_mark
var _held := -1 # touch index down
var _down_at := Vector2.ZERO
var _down_time := 0.0
var _down_card := -1 # hand index under the press
var _dragging := false
var _finger := Vector2.ZERO
var _gulp: Dictionary = {} # a card flying into the bubble: {node, from, t}
var _hint_t := -1.0
var _carry_t := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dim = ColorRect.new()
	_dim.color = Color(0, 0, 0, 0)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dim)
	_deck = Control.new()
	_deck.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_deck.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_deck)
	theme = Skins.theme("desert")
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_sort_b = _key("Sort")
	_sort_mark = TradeExchange._SortMark.new()
	_sort_mark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sort_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sort_b.add_child(_sort_mark)
	_sets_b = _key("Sets")
	var sm = TradeExchange._SetsMark.new()
	sm.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sets_b.add_child(sm)
	visible = true


func _key(n: String) -> Button:
	var b := Button.new()
	b.name = n
	b.theme_type_variation = "RoundButton"
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE # (hit-tested in _input)
	b.size = Vector2(KEY, KEY)
	b.visible = false
	add_child(b)
	return b


static func is_up(m: Main) -> bool:
	var h: HandView = m.hud.get("hand_view") if m != null and m.hud != null else null
	return h != null and is_instance_valid(h) and (h.open or h._dir != 0)


func _tow() -> CardTow:
	return main.lanes.tow if main != null and main.lanes != null else null


func _to_local(p: Vector2) -> Vector2:
	return get_global_transform_with_canvas().affine_inverse() * p


func _px() -> float: # viewport units per local unit
	return get_global_transform_with_canvas().get_scale().x


## The top of the desk, local.
func _desk() -> float:
	var c: Console = main.hud.console
	if c != null and c.is_visible_in_tree():
		return c.top()
	return size.y


# ---------------------------------------------------------------- opening and closing

func open_at(_k := -1) -> void:
	var tow := _tow()
	if tow == null or main.run.hand.is_empty() or open:
		return
	_home.clear()
	for e: Dictionary in tow.screen_cards: # (read before hiding: it empties while hidden)
		_home[int(e.i)] = {"pos": _to_local(e.pos), "w": (e.size as Vector2).x / _px(), "a": float(e.angle)}
	tow.hide_line = true
	open = true
	_dir = 1
	_raised = -1
	main.state = Main.S.POPUP
	mouse_filter = Control.MOUSE_FILTER_STOP
	_rebuild()
	for c: Dictionary in _cards:
		c.from = _home_of(int(c.i))
		c.cur = c.from.duplicate()


func close() -> void:
	if not open or _dir == -1:
		return
	_dir = -1
	_raised = -1
	_end_drag()
	for c: Dictionary in _cards:
		c.from = c.cur.duplicate()


func _shut() -> void:
	open = false
	_dir = 0
	_t = 0.0
	for c: Dictionary in _cards:
		(c.node as Node).queue_free()
	_cards.clear()
	_clear_labels()
	for gh: Control in _ghosts:
		gh.visible = false
	for d in _gpose.size():
		_gpose[d] = {}
	_sort_b.visible = false
	_sets_b.visible = false
	_dim.color.a = 0.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tow := _tow()
	if tow != null:
		tow.hide_line = false
	if main.state == Main.S.POPUP:
		main.state = Main.S.FLY


func _home_of(i: int) -> Dictionary:
	if _home.has(i):
		return (_home[i] as Dictionary).duplicate()
	return {"pos": Vector2(size.x * 0.5, _desk() - 20.0), "w": 40.0, "a": 0.0} # (not drawn: from behind the desk)


func _rebuild() -> void:
	for c: Dictionary in _cards:
		(c.node as Node).queue_free()
	_cards.clear()
	var hand: Array = main.run.hand
	for i in hand.size():
		var g := GoodsCard.new()
		g.mouse_filter = Control.MOUSE_FILTER_IGNORE
		TradeExchange._face(g, int(hand[i]))
		var paid: int = int((main.run.hand_from[i] as Array)[2]) if i < main.run.hand_from.size() else 0
		g.price = paid if paid > 0 else roundi(Cards.base_value(int(hand[i]))) # (what you paid; else its base value)
		_deck.add_child(g)
		_cards.append({"node": g, "i": i, "from": _home_of(i), "cur": _home_of(i)})


# ---------------------------------------------------------------- layout

## The order shown: by rank (or faction), or grouped into sets.
func _order() -> Array:
	var hand: Array = main.run.hand
	var idx: Array = []
	for i in hand.size():
		idx.append(i)
	var by_suit := sort_by_suit
	idx.sort_custom(func(a: int, b: int) -> bool:
		var ca: int = hand[a]
		var cb: int = hand[b]
		var ra := 15 if Cards.is_joker(ca) else Cards.rank(ca)
		var rb := 15 if Cards.is_joker(cb) else Cards.rank(cb)
		var sa := 4 if Cards.is_joker(ca) else Cards.suit(ca)
		var sb := 4 if Cards.is_joker(cb) else Cards.suit(cb)
		if by_suit and sa != sb:
			return sa < sb
		if ra != rb:
			return ra < rb
		return sa < sb)
	return idx


## Sets the hand makes: [[hand indices...], name, draw] for each set of two or more, best first, then the singles.
## The draws (NearSets) come first, each its cards and its ghost (-1 - draw index in the list) and the set's name;
## the rest grouped by Cards.partition. draw: the draw's index, or -1.
func _groups(order: Array, draws: Array) -> Array:
	var hand: Array = main.run.hand
	var out: Array = []
	var used := {}
	for d in draws.size():
		var cs: Array = []
		for x: int in draws[d].cards:
			if not used.has(x):
				cs.append(x)
				used[x] = true
		cs.sort_custom(func(a: int, b: int) -> bool: return order.find(a) < order.find(b))
		out.append([cs + [-1 - d], String(draws[d].name), d])
	var left: Array = []
	var vals: Array = []
	for x: int in order:
		if not used.has(x):
			left.append(hand[x])
			vals.append(Cards.base_value(int(hand[x])))
	var idx: Array = order.filter(func(x: int) -> bool: return not used.has(x))
	var part := Cards.partition(left, vals, {})
	for m0: Dictionary in part.get("melds", []):
		var m := m0.duplicate()
		m.cards = (m0.cards as Array).map(func(k: int) -> int: return idx[k])
		if (m.cards as Array).size() < 2:
			continue
		var cs: Array = (m.cards as Array).duplicate()
		cs.sort_custom(func(a: int, b: int) -> bool: return order.find(a) < order.find(b))
		out.append([cs, "%s x%s" % [String(Cards.KIND_NAME.get(m.kind, m.kind)), TradeExchange._num(float(m.mult))], -1])
		for x: int in cs:
			used[x] = true
	var rest: Array = []
	for x: int in order:
		if not used.has(x):
			rest.append(x)
	if not rest.is_empty():
		out.append([rest, "", -1])
	return out


## The plain view: the order with each draw's ghost (-1 - d) after the last of its fellows.
func _with_ghosts(order: Array, draws: Array) -> Array:
	var seq := order.duplicate()
	for d in draws.size():
		var last := -1
		for x: int in draws[d].cards:
			last = maxi(last, seq.find(x))
		seq.insert(last + 1, -1 - d)
	return seq


## Target poses: {hand index: {pos, w, a}}, and the set names' places.
func _targets() -> Dictionary:
	var order := _order()
	var draws := NearSets.find(main.run.hand, main.run.mods())
	var groups: Array = _groups(order, draws) if sets_on else [[_with_ghosts(order, draws), "", -1]]
	var n := 0
	for g: Array in groups:
		n += (g[0] as Array).size()
	var wide := size.x > size.y
	var rows := 1 if (n <= SPLIT or wide) else 2
	var desk := _desk()
	var top := size.y * (0.1 if wide else 0.16)
	var room := Rect2(24.0, top, size.x - 48.0, desk - top - 24.0)
	# lay the cards out in rows, each row's groups with a gap between them
	var seq: Array = [] # [hand index, group start?]
	for g: Array in groups:
		for k in (g[0] as Array).size():
			seq.append([g[0][k], k == 0])
	var per := ceili(float(n) / rows)
	if sets_on and rows == 2: # (the rows part between sets, nearest the middle, so a set is never split)
		var best := -1
		for k in range(1, n):
			if bool(seq[k][1]) and (best < 0 or absi(k * 2 - n) < absi(best * 2 - n)):
				best = k
		if best > 0:
			per = best
	var row_of: Array = []
	for k in n:
		row_of.append(mini(k / per, rows - 1))
	var gap_k := 0.35 # (a gap between sets, in card widths)
	var w := INF
	for r in rows:
		var steps := 0.0
		var first := true
		for k in n:
			if row_of[k] != r:
				continue
			if not first:
				steps += SHOW + (gap_k if sets_on and seq[k][1] else 0.0)
			first = false
		w = minf(w, room.size.x / (1.0 + steps))
	var h_room := room.size.y - KEY - 16.0
	var h := minf(w * 5.0 / 3.0, h_room / (1.0 + (rows - 1) * 0.6))
	w = minf(minf(h * 0.6, size.x * (0.4 if not wide else 0.2)), w)
	h = w * 5.0 / 3.0
	var out := {}
	var ghosts := {} # draw index -> pose
	var labels: Array = []
	var bottom := room.end.y
	for r in rows:
		var ks: Array = []
		for k in n:
			if row_of[k] == r:
				ks.append(k)
		var span := w
		for j in range(1, ks.size()):
			span += w * (SHOW + (gap_k if sets_on and seq[ks[j]][1] else 0.0))
		var x := size.x * 0.5 - span * 0.5 + w * 0.5
		var cy := bottom - h * 0.5 - (rows - 1 - r) * h * 0.6
		var m := ks.size()
		for j in m:
			var k: int = ks[j]
			if j > 0:
				x += w * (SHOW + (gap_k if sets_on and seq[k][1] else 0.0))
			var f := (j - (m - 1) * 0.5) / maxf(1.0, (m - 1) * 0.5)
			var pose := {"pos": Vector2(x, cy + f * f * h * 0.05), "w": w, "a": f * 0.06, "z": r * 20 + j}
			if int(seq[k][0]) < 0:
				pose["shown"] = 1.0 if j == m - 1 else SHOW + (gap_k if sets_on and seq[ks[j + 1]][1] else 0.0)
				ghosts[-1 - int(seq[k][0])] = pose
			else:
				out[seq[k][0]] = pose
		pass
	if sets_on:
		for g: Array in groups:
			if String(g[1]) == "":
				continue
			var first: int = g[0][0]
			var p0: Dictionary = out[first] if first >= 0 else ghosts[-1 - first]
			labels.append([String(g[1]), p0.pos + Vector2(-w * 0.5, -h * 0.5 - 8.0), int(g[2]) >= 0])
	if _raised >= 0 and out.has(_raised):
		var bw := minf(size.x * (0.62 if not wide else 0.3), (room.size.y - 20.0) * 0.6)
		out[_raised] = {"pos": room.get_center(), "w": bw, "a": 0.0, "z": 100}
	var keys_y := bottom - h - (rows - 1) * h * 0.6 - KEY * 0.5 - 12.0 - (48.0 if sets_on else 0.0) # (over the set names)
	return {"cards": out, "labels": labels, "keys": keys_y, "w": w, "ghosts": ghosts, "draws": draws}


# ---------------------------------------------------------------- each frame

func _process(delta: float) -> void:
	if main == null or main.run == null:
		return
	_step_hint(delta)
	if not open:
		return
	if main.state != Main.S.POPUP and _dir != -1: # (something else took the screen: a fight's end, a dock)
		_shut()
		return
	if _dir != 0:
		_t = clampf(_t + _dir * delta / SWEEP, 0.0, 1.0)
		if _dir == 1 and _t >= 1.0:
			_dir = 0
		elif _dir == -1 and _t <= 0.0:
			_shut()
			return
	var tg := _targets()
	var cards: Dictionary = tg.cards
	var n := _cards.size()
	var desk := _desk()
	_dim.position = Vector2.ZERO
	_dim.size = Vector2(size.x, desk)
	_dim.color = Color(0.0, 0.0, 0.02, 0.6 * _ease(_t))
	for k in n:
		var c: Dictionary = _cards[k]
		var i: int = c.i
		var want: Dictionary = cards.get(i, c.cur)
		if _dragging and i == _down_card:
			want = {"pos": _finger + Vector2(0, -float(tg.w) * 0.4), "w": float(tg.w) * 1.1, "a": 0.0, "z": 200}
		var pose: Dictionary
		if _dir == 1:
			var u := _ease(clampf(_t * 1.3 - 0.3 * k / maxf(1.0, n - 1.0), 0.0, 1.0))
			pose = _mix(c.from, want, u)
		elif _dir == -1:
			var u := _ease(clampf((1.0 - _t) * 1.3 - 0.3 * (n - 1 - k) / maxf(1.0, n - 1.0), 0.0, 1.0))
			pose = _mix(c.from, _home_of(i), u)
		else:
			pose = _mix(c.cur, want, 1.0 - exp(-16.0 * delta))
		pose["z"] = want.get("z", 0)
		c.cur = pose
		_place(c.node, pose)
		(c.node as GoodsCard).modulate.a = 1.0 if (_raised < 0 or _raised == i) else 0.55
		(c.node as GoodsCard).state = GoodsCard.DRAGGED if (_dragging and i == _down_card) else (GoodsCard.PENDING if _raised == i else GoodsCard.NORMAL)
		(c.node as GoodsCard).covered = false
	_lay_ghosts(tg, delta)
	_step_gulp(delta)
	# keys over the row's left and right ends
	var kv := _dir == 0 and _raised < 0
	_sort_b.visible = kv
	_sets_b.visible = kv
	var ky: float = tg.keys
	_sort_b.position = Vector2(size.x - 24.0 - KEY, ky - KEY * 0.5)
	_sets_b.position = Vector2(24.0, ky - KEY * 0.5)
	_lay_labels(tg.labels if _dir == 0 and _raised < 0 else [])
	_bubble_preview()


## The ghosts: one a draw, eased to its place; faded in and out with the sweep, faint while a card is raised.
func _lay_ghosts(tg: Dictionary, delta: float) -> void:
	var draws: Array = tg.draws
	var gp: Dictionary = tg.ghosts
	while _ghosts.size() < draws.size():
		var gh := NearSets.Ghost.new()
		_deck.add_child(gh)
		_ghosts.append(gh)
		_gpose.append({})
	for d in _ghosts.size():
		var gh: NearSets.Ghost = _ghosts[d]
		if d >= draws.size() or not gp.has(d):
			gh.visible = false
			_gpose[d] = {}
			continue
		var want: Dictionary = gp[d]
		var cur: Dictionary = _gpose[d]
		if cur.is_empty() or str(gh.draw_.get("need", "")) != str(draws[d].need):
			cur = want.duplicate()
		else:
			cur = _mix(cur, want, 1.0 - exp(-16.0 * delta))
		cur["z"] = want.get("z", 0)
		_gpose[d] = cur
		gh.draw_ = draws[d]
		gh.strong = sets_on
		gh.shown = float(want.get("shown", SHOW))
		gh.visible = true
		var w: float = maxf(4.0, cur.w)
		gh.size = Vector2(w, w * 5.0 / 3.0)
		gh.pivot_offset = gh.size * 0.5
		gh.position = (cur.pos as Vector2) - gh.size * 0.5
		gh.rotation = cur.a
		gh.z_index = int(cur.z)
		gh.modulate.a = _ease(_t) * (1.0 if _raised < 0 else 0.4)


static func _ease(u: float) -> float:
	return 1.0 - pow(1.0 - u, 3.0)


static func _mix(a: Dictionary, b: Dictionary, u: float) -> Dictionary:
	return {"pos": (a.pos as Vector2).lerp(b.pos, u), "w": lerpf(a.w, b.w, u), "a": lerp_angle(a.a, b.a, u)}


func _place(g: GoodsCard, pose: Dictionary) -> void:
	var w: float = maxf(4.0, pose.w)
	var s := Vector2(w, w * 5.0 / 3.0)
	g.size = s
	g.pivot_offset = s * 0.5
	g.position = (pose.pos as Vector2) - s * 0.5
	g.rotation = pose.a
	g.z_index = int(pose.get("z", 0))


func _clear_labels() -> void:
	for l: Node in _labels:
		l.queue_free()
	_labels.clear()


func _lay_labels(list: Array) -> void:
	while _labels.size() > list.size():
		(_labels.pop_back() as Node).queue_free()
	while _labels.size() < list.size():
		var l := Label.new()
		l.add_theme_font_size_override("font_size", 34)
		l.add_theme_color_override("font_color", GoodsCard.TEAL)
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
		l.add_theme_constant_override("outline_size", 8)
		l.z_index = 150
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(l)
		_labels.append(l)
	for k in list.size():
		var l: Label = _labels[k]
		l.text = String(list[k][0])
		l.add_theme_color_override("font_color", GoodsCard.GOLD if list[k].size() > 2 and bool(list[k][2]) else GoodsCard.TEAL)
		l.reset_size()
		l.position = (list[k][1] as Vector2) - Vector2(0, l.size.y)


# ---------------------------------------------------------------- touches

func _input(e: InputEvent) -> void:
	if main == null or main.run == null:
		return
	var touch := e is InputEventScreenTouch
	var mouse := e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT \
			and e.device != InputEvent.DEVICE_ID_EMULATION
	var drag := e is InputEventScreenDrag or (e is InputEventMouseMotion and e.device != InputEvent.DEVICE_ID_EMULATION)
	if not open:
		if touch or mouse:
			_closed_touch(e, (e as InputEventScreenTouch).index if touch else 0)
		return
	if e is InputEventMouse and e.device == InputEvent.DEVICE_ID_EMULATION:
		get_viewport().set_input_as_handled() # (the touch's own copy)
		return
	if not (touch or mouse or drag):
		return
	get_viewport().set_input_as_handled()
	if _dir != 0:
		return
	var at := _to_local(e.position)
	var idx: int = (e as InputEventScreenTouch).index if touch else ((e as InputEventScreenDrag).index if e is InputEventScreenDrag else 0)
	if touch or mouse:
		if e.pressed:
			if _held >= 0:
				return
			_held = idx
			_down_at = at
			_finger = at
			_down_time = Time.get_ticks_msec() / 1000.0
			_down_card = _card_at(at)
			_dragging = false
		elif idx == _held:
			_held = -1
			_release(at)
	elif drag and idx == _held:
		_finger = at
		if not _dragging and _down_card >= 0 and _raised < 0 and at.distance_to(_down_at) > TAP_MOVE:
			_dragging = true


func _closed_touch(e: InputEvent, idx: int) -> void:
	var at := _to_local(e.position)
	if e.pressed:
		_held = idx
		_down_at = at
		_down_time = Time.get_ticks_msec() / 1000.0
		return
	if idx != _held:
		return
	_held = -1
	var quick := Time.get_ticks_msec() / 1000.0 - _down_time <= TAP_TIME and at.distance_to(_down_at) <= TAP_MOVE
	if not quick or not can_open():
		return
	var c: Console = main.hud.console
	if c.has_method("plate_rect") and c.plate_rect().grow(12.0).has_point(e.position):
		return # (the Leave plate standing out of the desk is its own key, even over the line)
	var tow := _tow()
	var k := tow.card_at(e.position, 48.0)
	if k >= 0:
		open_at(k)


## Whether a tap on the line may open the hand now.
func can_open() -> bool:
	if main == null or main.run == null or main.state != Main.S.FLY or main.run.hand.is_empty():
		return false
	if main.get("_land") != null and int(main.get("_land")) >= 0:
		return false
	var c: Console = main.hud.console
	if c == null or not c.is_visible_in_tree():
		return false
	if c.bubble != null and c.bubble.picking: # (the bubble's own pick takes taps on the line)
		return false
	return _tow() != null and not _tow().screen_cards.is_empty()


func _card_at(at: Vector2) -> int:
	var best := -1
	var best_z := -INF
	for c: Dictionary in _cards:
		var p: Dictionary = c.cur
		var w: float = p.w
		var q := (at - (p.pos as Vector2)).rotated(-float(p.a))
		if absf(q.x) <= w * 0.5 and absf(q.y) <= w * 5.0 / 6.0:
			var z := float(p.get("z", 0))
			if z > best_z:
				best_z = z
				best = int(c.i)
	return best


func _release(at: Vector2) -> void:
	if _dragging:
		var i := _down_card
		_end_drag()
		if _on_bubble(at):
			_drink(i)
		return
	_dragging = false
	var on := _card_at(at)
	for gh: Control in _ghosts: # (a ghost is not a card: a tap on it does nothing, even over the card under it)
		if gh.visible and _ghost_has(gh, at) and (on < 0 or gh.z_index > _z_of(on)):
			return
	if _raised >= 0:
		_raised = -1
		return
	if _sort_b.visible and Rect2(_sort_b.position, _sort_b.size).grow(8.0).has_point(at):
		sort_by_suit = not sort_by_suit
		_sort_mark.by_suit = sort_by_suit
		_sort_mark.queue_redraw()
		return
	if _sets_b.visible and Rect2(_sets_b.position, _sets_b.size).grow(8.0).has_point(at):
		sets_on = not sets_on
		return
	if on >= 0:
		_raised = on
		return
	close()


func _z_of(i: int) -> int:
	for c: Dictionary in _cards:
		if int(c.i) == i:
			return int(c.cur.get("z", 0))
	return -1


func _ghost_has(gh: Control, at: Vector2) -> bool:
	var q := (at - gh.position - gh.size * 0.5).rotated(-gh.rotation)
	return absf(q.x) <= gh.size.x * 0.5 and absf(q.y) <= gh.size.y * 0.5


func _end_drag() -> void:
	_dragging = false
	_down_card = -1
	_held = -1


# ---------------------------------------------------------------- the fuel bubble

func _bubble():
	var c: Console = main.hud.console if main != null and main.hud != null else null
	return c.bubble if c != null else null


func _bubble_at() -> Vector2:
	var b = _bubble()
	return _to_local(b.get_global_transform_with_canvas() * (b.size * 0.5)) if b != null else Vector2.INF


func _on_bubble(at: Vector2) -> bool:
	var b = _bubble()
	if b == null:
		return false
	var r: float = (b.reach() if b.has_method("reach") else 60.0) / _px()
	return at.distance_to(_bubble_at()) <= maxf(r * 1.3, 70.0)


func _bubble_preview() -> void:
	var b = _bubble()
	if b == null or not ("preview" in b):
		return
	var v := 0.0
	if _dragging and _down_card >= 0:
		v = main.run.spice_fill(_down_card) / maxf(1.0, main.run.fuel_max())
	b.set("preview", v)


## Hand card i dissolves into the tank: it flies into the bubble, shrinking, and the bubble takes its colour.
func _drink(i: int) -> void:
	var run := main.run
	var c: int = run.hand[i]
	var add := run.consume_spice(i)
	var b = _bubble()
	if add <= 0.0:
		if b != null and b.has_method("shake"):
			b.shake() # (refused: not spice, or the tank is full)
		return
	var k := -1
	for x in _cards.size():
		if int(_cards[x].i) == i:
			k = x
	if k >= 0:
		var e: Dictionary = _cards[k]
		_cards.remove_at(k)
		_gulp = {"node": e.node, "from": e.cur, "t": 0.0, "card": c}
	for e: Dictionary in _cards:
		if int(e.i) > i:
			e.i = int(e.i) - 1
	if _raised == i:
		_raised = -1
	if run.hand.is_empty():
		close()


func _step_gulp(delta: float) -> void:
	if _gulp.is_empty():
		return
	_gulp.t = float(_gulp.t) + delta / 0.3
	var u := clampf(_gulp.t, 0.0, 1.0)
	var to := {"pos": _bubble_at(), "w": 10.0, "a": 0.0}
	var pose := _mix(_gulp.from, to, u * u)
	pose["z"] = 300
	_place(_gulp.node, pose)
	(_gulp.node as GoodsCard).modulate.a = 1.0 - u * 0.6
	if u >= 1.0:
		var b = _bubble()
		var c: int = _gulp.card
		if b != null:
			if b.has_method("drank"):
				b.drank(c)
		(_gulp.node as Node).queue_free()
		_gulp = {}


# ---------------------------------------------------------------- the first-time hint

func _step_hint(delta: float) -> void:
	if _hint_t >= 0.0:
		_hint_t += delta
		queue_redraw()
		if _hint_t > HINT_TIME:
			_hint_t = -1.0
			queue_redraw()
		return
	if open or main.state != Main.S.FLY or main.run.hand.is_empty() or _tow() == null or _tow().screen_cards.is_empty():
		_carry_t = 0.0
		return
	_carry_t += delta
	if _carry_t < 2.0:
		return
	var cfg := ConfigFile.new()
	cfg.load("user://settings.cfg")
	if bool(cfg.get_value("hand", "hinted", false)):
		_carry_t = -INF # (never again this session)
		return
	cfg.set_value("hand", "hinted", true)
	cfg.save("user://settings.cfg")
	_hint_t = 0.0


func _draw() -> void:
	if _hint_t < 0.0 or _tow() == null:
		return
	var cards: Array = _tow().screen_cards
	var n := cards.size()
	for k in n:
		var e: Dictionary = cards[k] # (far to near: from the ship down the line)
		var ph := _hint_t / HINT_TIME * (n + 3.0) - k
		var a := clampf(1.0 - absf(ph - 1.0), 0.0, 1.0)
		if a <= 0.0:
			continue
		var p := _to_local(e.pos)
		var s: Vector2 = (e.size as Vector2) / _px()
		draw_set_transform(p, float(e.angle))
		draw_rect(Rect2(-s * 0.5 - Vector2(6, 6), s + Vector2(12, 12)), Color(1.0, 0.8, 0.5, 0.35 * a), false, 4.0)
		draw_rect(Rect2(-s * 0.5, s), Color(1.0, 0.85, 0.6, 0.12 * a))
	draw_set_transform(Vector2.ZERO)
