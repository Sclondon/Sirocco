class_name CardTow
extends MultiMeshInstance3D
## Hands hauled behind ships (the user, 2026-12-23: "The npc traders should be real traders, and should haul their
## hands behind them", then "You should haul your hand behind you as well"). Each trader drawn as a model tows its
## cards in a line, like barges on a cable; the player's ship tows its hand (run.hand, up to PLAYER_MAX) in a line
## behind it, read from the chase camera as a column of cards. Every card and the cable between them is ONE MultiMesh of quads
## (tow_card.gdshader: each drawn from the goods cards' atlas, no names or prices), placed each frame on the CPU:
## a follow-the-leader chain (each card kept a spacing behind the one before, so the line trails through turns),
## faces turned to the camera, a slow sway. Sized with their ship (FarSize, the system shrink, the flight curve), so
## they shrink and grow with it and never pop. Pure looks: no weight, no collision. Look and numbers Claude's.

const MAX := 200 # instances (cards and cable pieces)
const ASPECT := 0.6 # card width / height
## Traders: card height against the ship's length, the gap between cards against card height
const TRADER_CARD := 0.8
const TRADER_GAP := 1.2
## The player's line: at most this many cards; each card's step down the screen against its height (the top strip
## that shows: rank and emblem); how far the cards lean back
const PLAYER_MAX := 12
const PLAYER_TILT := 0.22
const SWAY := 0.12
const LAY := 0.16 # (about 9 degrees)
# The turn (the user, 2026-12-23: "The hauled cards need to rotate/ spin a little so we can see the backs too", then
# "The cards should always be slowly spinning, and then they should react to your turns or other things"): every card
# turns about its own long axis all the time, slowly and evenly (SPIN_TURN s a turn, face and back alike), each place
# SPIN_LAG behind the one before so a wave runs down the line, each a touch faster or slower so they never fall into
# step. What happens to the ship is weight on the cable: it pushes their spin (the last card most) and they ease back
# into the slow turn at SPIN_EASE (see _stir for what the player's line answers). Traders' and pirates' lines turn
# too, slower, answering only their own turns. Face on and still while the hand is read (_calm). Edge on, a card is a
# thin lit line (the shader, from the custom data).
const SPIN_TURN := 7.0
const SPIN_LAG := 0.6
const SPIN_EASE := 1.1
const SPIN_TRADER := 1.25
var _sp := {} # line key -> {th: angles, w: spins (rad/s), yaw, seen}
var _kicks: Array = [] # jolts running down the player's line: {t, at, amt, step, alt, near}
var _calm := 0.0 # 0..1: the player's cards turned face on to be read (the fuel bubble, the opened hand)
var _was := {} # the player's ship last frame: yaw, speed, dodging, fold, count
var _hooked := false

var lanes: Lanes
var main: Main
var _trains := {} # key -> {pts: Array[Vector3], seen: frame}
var _frame := 0
var _t := 0.0
var _box := {} # model name -> length (m)
var _mat: ShaderMaterial
var fake := false # made-up hands for traders without one (the look, before the trading rules give them)
var _tilt := {} # card -> its turn about the view axis now (eased to its place's side: left, right, left...)
var attached := {} # key -> {node, hand (the live array), model, dim}: towing out of the lanes
const LOOSE_H := 8.0 # a loose card's height (m): big enough to read as cards from a fight's distance
const SIZE_OF := 3 # the towed hand is drawn as a hand of this many would fill the room; more run on behind the desk
var loose := {} # book id -> {at, offs, pts, t, life}: a wreck's cards drifting
signal card_arrived(card: int, screen: Vector2) # a burn_into flight has reached its screen point (flash there)
var cut_tail := 0 # cards at the tail not drawn (Piracy: the hand leaving one by one when you are downed)
var gone_line := false # (Piracy: you were robbed; nothing of the line shows until the box after it has closed)
var hide_line := false # (the opened hand, a785's: the line fades out while it is up)
var lit: Array = [] # hand indices to light (the fuel bubble, af50922's): while not empty the other cards dim
var screen_cards: Array = [] # the player's cards as drawn last: {i, card, pos, size, angle} on screen, far to near
var lines := {} # train key -> {pts, h, seen}: where each towed line was drawn last (Piracy's hits)
var flyers: Array = [] # loose cards on their way: {c, a, b, t, dur, h, spin, dim}
var counts := [0, 0] # cards drawn last frame: [traders', player's]




func setup() -> void:
	var q := QuadMesh.new()
	q.size = Vector2(ASPECT, 1.0)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = q
	mm.instance_count = MAX
	mm.visible_instance_count = 0
	multimesh = mm
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/tow_card.gdshader")
	_mat.set_shader_parameter("atlas", GoodsCard.atlas())
	_mat.set_shader_parameter("back_tex", GoodsCard.back_tex()) # (the card back, shared with the trade screen's)
	material_override = _mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-1e6, -1e5, -1e6), Vector3(2e6, 2e5, 2e6)) # (placed in world space)


## A made-up hand for trader group g (3-7 cards from its salt), until the trading rules give one (g["hand"]).
static func fake_hand(g: Dictionary) -> Array:
	var r := RandomNumberGenerator.new()
	r.seed = int(g.get("salt", 0)) * 7919 + 17
	var out: Array = []
	for i in r.randi_range(3, 7):
		out.append(Cards.JOKER if r.randf() < 0.04 else r.randi_range(0, 51))
	return out


## The instance data for card c: [rank (+16 x its treatment, Cards.treat), suit (+10 dimmed), scene slot].
static func card_data(c: int, dim: bool) -> Vector3:
	if Cards.is_joker(c):
		return Vector3(15.0, 4.0 + (10.0 if dim else 0.0), float(GoodsCard.SCENES.find("Joker")))
	var r := Cards.rank(c)
	var slot := GoodsCard.SCENES.find(String(GoodsCard.RANK_GOODS.get(r, "")))
	return Vector3(float(r + 16 * Cards.treat(c)), float(Cards.suit(c)) + (10.0 if dim else 0.0), float(maxi(slot, 0)))


func _length(model: String, n: Node3D) -> float:
	if not _box.has(model):
		var box := AABB()
		var first := true
		for mi in n.find_children("*", "MeshInstance3D", true, false):
			var m := mi as MeshInstance3D
			var b := (n.global_transform.affine_inverse() * m.global_transform) * m.get_aabb()
			box = b if first else box.merge(b)
			first = false
		# (the box is in the node's own frame, so its scale is already out of it)
		_box[model] = maxf(maxf(box.size.z, box.size.x), 2.0) if not first else 10.0
	return float(_box[model])


func _process(delta: float) -> void:
	if main == null or lanes == null or main.cam == null:
		return
	_frame += 1
	_t += delta
	var mm := multimesh
	var cam: Camera3D = main.cam
	var i := 0
	counts = [0, 0]
	var flying := main.state == Main.S.FLY or main.state == Main.S.POPUP or main.state == Main.S.MAP
	# traders drawn as models
	for g in lanes.groups:
		if g["kind"] != "trader":
			continue
		var m: Dictionary = g["members"][0]
		var n: Node3D = m["node"]
		if n == null or not n.visible or n.scale.x < 0.01:
			continue
		var hand: Array = g["hand"] if g.has("hand") else (fake_hand(g) if fake else [])
		if hand.is_empty():
			continue
		i = _tow(mm, i, "g%d" % int(g.get("lt", g.get("i", 0))), n, String(m["model"]), hand, cam, delta)
		counts[0] += hand.size()
	# ships towing out of the lanes (Piracy: traders under fire, pirates with cards they took)
	for key in attached.keys():
		var e: Dictionary = attached[key]
		if not is_instance_valid(e.node) or not (e.node as Node3D).is_inside_tree():
			attached.erase(key)
			continue
		var n: Node3D = e.node
		var hand: Array = e.hand
		if hand.is_empty() or not n.visible:
			continue
		i = _tow(mm, i, key, n, String(e.model), hand, cam, delta, bool(e.get("dim", false)), float(e.get("k", -1.0)))
	# loose cards drifting by a wreck, glowing (Piracy scoops them)
	for id in loose.keys():
		var lw: Dictionary = loose[id]
		var cards: Array = main.run.book_cards(int(id)) if main.run != null else []
		if cards.is_empty():
			loose.erase(id)
			continue
		var offs: Array = lw.offs
		while offs.size() < cards.size():
			offs.append(Vector3(randf_range(-1, 1), 0.0, randf_range(-1, 1)).normalized() * randf_range(4.0, 14.0))
		var pts: Array = []
		lw.t = float(lw.t) + delta
		for k in cards.size():
			var o: Vector3 = (offs[k] as Vector3).rotated(Vector3.UP, float(lw.t) * 0.15)
			pts.append((lw.at as Vector3) + o * (1.0 + float(lw.t) * 0.01) + Vector3.UP * sin(float(lw.t) * 1.3 + k) * 1.2)
		lw.pts = pts
		var glow := 0.75 + 0.25 * sin(float(lw.t) * 3.0)
		var fade := clampf((float(lw.get("life", 60.0)) - float(lw.t)) / 5.0, 0.0, 1.0)
		i = _draw_loose(mm, i, pts, cards, LOOSE_H, cam, glow * fade)
	# the player's hand
	if flying and main.run != null and main.ship != null and main.ship.visible and main.ship.model != null \
			and main.ship.model.visible:
		i = _player(mm, i, cam, delta)
	i = _draw_flyers(mm, i, cam, delta)
	mm.visible_instance_count = i
	if _frame % 120 == 0: # forget trains not drawn for a while
		for k in _trains.keys():
			if _frame - int(_trains[k]["seen"]) > 120:
				_trains.erase(k)
		for k in _sp.keys():
			if _frame - int(_sp[k]["seen"]) > 120:
				_sp.erase(k)


## The follow-the-leader chain for key: count points, each `gap` behind the one before (the first behind anchor along
## back). A jump of the anchor (a tube's passage) moves the whole chain with it.
func _chain(key, anchor: Vector3, back: Vector3, count: int, gap: float, delta: float) -> Array:
	var tr: Dictionary = _trains.get(key, {})
	var pts: Array = tr.get("pts", [])
	var last: Vector3 = tr.get("anchor", anchor)
	if pts.size() != count or anchor.distance_to(last) > gap * 6.0 + 60.0:
		var shift := anchor - last
		if pts.size() == count:
			for k in count:
				pts[k] = (pts[k] as Vector3) + shift
		else:
			pts = []
			for k in count:
				pts.append(anchor + back * gap * (k + 1))
	var prev := anchor
	for k in count:
		var p: Vector3 = pts[k]
		var d := p - prev
		var l := d.length()
		var dir := d / l if l > 0.01 else back
		if k == 0: # (the first card eases in line behind; a lerp, as a slerp between opposite ways has no axis)
			var eased := dir.lerp(back, minf(1.0, delta * 0.6))
			dir = eased.normalized() if eased.length() > 0.001 else back
		var want := prev + dir * gap
		p = want if l > gap else p.lerp(want, minf(1.0, delta * 2.5)) # (slack: gathers in, doesn't snap)
		pts[k] = p
		prev = p
	_trains[key] = {"pts": pts, "anchor": anchor, "seen": _frame}
	return pts


## Writes a train's cards and the cable between them from instance i; returns the next free instance.
func _draw_train(mm: MultiMesh, i: int, pts: Array, hand: Array, h: float, cam: Camera3D, mine: bool, alpha: float,
		fades: Array = [], turns: Array = []) -> int:
	var cp := cam.global_position
	var prev := Vector3.INF
	for k in pts.size():
		if i >= MAX - 1:
			break
		var p: Vector3 = pts[k]
		var a := alpha * (float(fades[k]) if k < fades.size() else 1.0)
		a *= clampf(((pts[k] as Vector3).distance_to(cp) - h * 1.5) / (h * 2.0), 0.0, 1.0) # (never up against the lens)
		var bob := Vector3(0.0, sin(_t * 1.1 + k * 0.9) * h * 0.06, 0.0)
		var at := p + bob
		if prev != Vector3.INF and a > 0.02:
			i = _cable(mm, i, prev, at, h * 0.035, cp, a)
		prev = at
		if a <= 0.02:
			continue
		var to_cam := (cp - at).normalized()
		var right := Vector3.UP.cross(to_cam).normalized()
		if right.length() < 0.1:
			right = Vector3.RIGHT
		var up := to_cam.cross(right).normalized()
		var roll := _laid(int(hand[k]), k) + sin(_t * 0.8 + k * 1.7) * SWAY * 0.3
		at += right * signf(roll) * h * ASPECT * 0.16
		var b := Basis(right, up, to_cam).rotated(to_cam, roll)
		var cx := cos(float(turns[k]) if k < turns.size() else 0.0)
		mm.set_instance_transform(i, Transform3D(b.scaled_local(Vector3(h * signf(cx if cx != 0.0 else 1.0) * maxf(absf(cx), 0.04), h, h)), at))
		var d := card_data(int(hand[k]), mine and Cards.is_joker(int(hand[k])))
		mm.set_instance_custom_data(i, Color(d.x, d.y, d.z + _edge(cx), a))
		i += 1
	return i


func _cable(mm: MultiMesh, i: int, a: Vector3, b: Vector3, w: float, cp: Vector3, alpha: float) -> int:
	var mid := (a + b) * 0.5
	var along := b - a
	var l := along.length()
	if l < 0.01:
		return i
	var x := along / l
	var to_cam := (cp - mid).normalized()
	var y := to_cam.cross(x).normalized()
	var z := x.cross(y)
	# the quad is ASPECT wide by 1 tall: x stretched to the length, y to the width
	var basis := Basis(x * (l / ASPECT), y * w, z)
	mm.set_instance_transform(i, Transform3D(basis, mid))
	mm.set_instance_custom_data(i, Color(0.0, 0.0, 0.0, alpha))
	return i + 1


## The player's hand towed in a line behind the ship (the user, 2026-12-23: "Your hand should be towed in a line
## behind you"). Seen from the chase camera the line runs down the screen from the engines toward the console, each
## nearer card over the lower part of the one before, so every card's top (rank and emblem) shows, like a column in
## solitaire: the first card of the hand at the ship, the last nearest you. Size and spacing are worked out on the
## screen (the band between the stern and the console's top filled by a hand of SIZE_OF, on any screen and hull; a
## longer hand runs on behind the desk, never shrunk), then carried back into the world as the length of each link; the cards hang
## on those links follow-the-leader, so a turn swings the tail out like a train, a stop bunches it, a fold pulls it
## straight. Sizes even out the perspective: about one size on screen, a touch larger toward you. A thin cable of
## light runs through all. Faded only right at the lens.
func _player(mm: MultiMesh, i: int, cam: Camera3D, delta: float) -> int:
	var hand: Array = main.run.hand.slice(0, maxi(0, mini(PLAYER_MAX, main.run.hand.size() - cut_tail)))
	var n := hand.size()
	if n == 0 or main.state == Main.S.MAP:
		_trains.erase(-1)
		return i
	var model: Node3D = main.ship.model
	var gb := model.global_basis
	var k := model.scale.x / Data.CARRIER_SCALE # the flight curve's share (orbit, landing)
	var half: Vector3 = main.ship_half() * k
	var fwd := -gb.z.normalized()
	var up := gb.y.normalized()
	var vp := get_viewport().get_visible_rect().size
	var cp := cam.global_position
	var top_y := main.hud.console.top() if main.hud != null and main.hud.console != null else vp.y
	var speed := clampf(main.ship.speed / maxf(main.ship.max_speed, 1.0), 0.0, 1.0)
	var fold: float = _trains.get(-3, {"v": 0.0})["v"]
	fold = move_toward(fold, 1.0 if main.fold != null and main.fold.busy() else 0.0, delta * 2.5)
	_trains[-3] = {"v": fold, "seen": _frame}
	# an encounter box or the swap view open over it: the line fades out (it would show through their glass)
	var boxed := (main.talk != null and main.talk.is_open()) or SwapView.is_up(main) or hide_line
	var shown: float = _trains.get(-4, {"v": 1.0})["v"]
	shown = move_toward(shown, 0.0 if boxed else 1.0, delta * 4.0)
	if gone_line:
		shown = 0.0 # (at once: the hand has just flown off with the thief, so no ghost of it under the ship)
	_trains[-4] = {"v": shown, "seen": _frame}
	# landing: the line fades at once (the cards keep their size while the ship shrinks); lifting off it comes back at the end
	if main._land >= 0:
		var lt: float = main._land_t
		shown *= 1.0 - smoothstep(0.0, 0.18, lt) if main._land_dir > 0 else smoothstep(0.85, 1.0, lt)
	elif main.view_k < 1.0: # (a lift-off skipped: the ship is still growing back)
		shown *= smoothstep(0.85, 1.0, main.view_k)
	screen_cards.clear()
	if shown <= 0.01:
		return i
	# the line hangs from under the stern, clear of the engines' flames
	var stern := model.global_position - fwd * half.z * 1.05 - up * half.y * 0.9
	if cam.is_position_behind(stern):
		return i
	var s_st := cam.unproject_position(stern)
	var plane := Plane(up, stern)
	# the band on screen, and the card size and step that fill it
	var ya := s_st.y + vp.y * 0.012
	var yb := top_y - 3.0
	if yb - ya < 80.0:
		ya = yb - 80.0
	var band := yb - ya
	# one card size and one spacing whatever the count, those of a hand of three (the user, 2026-12-23: "The cards
	# shouldn't shrink to show the whole hand its fine if they get hidden by the panel"): a longer hand runs on down
	# behind the desk. While the fuel bubble lights spice cards (lit) the spacing closes up so every card is in view.
	var step_k := 0.45
	var chh := minf(vp.y * 0.1, band * 0.92 / (1.12 + (SIZE_OF - 1) * step_k))
	var dy := (band - chh * 1.12) / float(SIZE_OF - 1)
	var fit: float = _trains.get(-5, {"v": 0.0})["v"]
	fit = move_toward(fit, 1.0 if not lit.is_empty() else 0.0, delta * 3.0)
	_trains[-5] = {"v": fit, "seen": _frame}
	var turns := _stir(n, delta, fold)
	if n > SIZE_OF and fit > 0.0:
		dy = lerpf(dy, minf(dy, (band - chh * 1.12) / float(n - 1)), fit)
	# each card's distance back along the line, read off the screen
	var dist: Array = []
	var hs: Array = []
	var last := 0.0
	for c in n:
		var grow := 1.0 + 0.06 * float(mini(c, SIZE_OF - 1)) # (a touch larger toward you, the same for every hand)
		var y := ya + chh * grow * 0.5 + dy * c
		var hit = plane.intersects_ray(cam.project_ray_origin(Vector2(s_st.x, y)), cam.project_ray_normal(Vector2(s_st.x, y)))
		var p: Vector3 = hit if hit != null else stern - fwd * (last + chh * 0.1)
		var s := maxf((p - stern).dot(-fwd), last + 0.5)
		var ppu := (cam.unproject_position(p + cam.global_basis.x) - cam.unproject_position(p)).length()
		dist.append(s)
		hs.append(chh * grow / maxf(ppu, 0.01))
		last = s
	# hang them on their links: follow-the-leader, the line easing back in line behind the ship
	var tr: Dictionary = _trains.get(-1, {})
	var pts: Array = tr.get("pts", [])
	var was: Vector3 = tr.get("anchor", stern)
	var jump := stern.distance_to(was) > 80.0
	var bunch := lerpf(0.8, 1.0, maxf(speed, fold)) # (stopped, the links slacken a little)
	var stiff := lerpf(1.6, 9.0, fold) # (how fast the line straightens behind the ship)
	var prev := stern
	var prev_s := 0.0
	for c in n:
		var link: float = (float(dist[c]) - prev_s) * bunch
		var want_dir := -fwd
		if c >= pts.size():
			pts.append(prev + want_dir * link)
		elif jump:
			pts[c] = (pts[c] as Vector3) + (stern - was)
		var p: Vector3 = pts[c]
		var dir := p - prev
		dir -= up * dir.dot(up) # (on the line's plane)
		dir = dir.normalized() if dir.length() > 0.001 else want_dir
		var to_want := dir.lerp(want_dir, minf(1.0, delta * stiff * (2.0 if c == 0 else 1.0))) # (a lerp: a slerp between opposite ways has no axis)
		dir = to_want.normalized() if to_want.length() > 0.001 else want_dir
		p = prev + dir * link
		pts[c] = p
		prev = p
		prev_s = float(dist[c])
	pts.resize(n)
	_trains[-1] = {"pts": pts, "anchor": stern, "seen": _frame}
	lines[-1] = {"pts": pts.duplicate(), "h": float(hs[n - 1]), "seen": _frame}
	# the cable through all, then the cards from the ship outward (each nearer one over the one before)
	var cam_up := cam.global_basis.y.normalized()
	var at_prev := stern
	for c in n:
		var top_pt: Vector3 = (pts[c] as Vector3) + cam_up * float(hs[c]) * 0.42
		i = _cable(mm, i, at_prev, top_pt, float(hs[c]) * 0.022, cp, 0.8 * shown)
		at_prev = top_pt
	for c in n:
		if i >= MAX - 1:
			break
		var h: float = hs[c]
		var p: Vector3 = pts[c]
		var a := clampf((p.distance_to(cp) - h * 1.2) / (h * 1.5), 0.0, 1.0) * shown # (only right at the lens)
		if not lit.is_empty() and not lit.has(c):
			a *= 0.3
		if a <= 0.02:
			continue
		var tl := _lay_tilt(int(hand[c]), c, delta) * (1.0 - fold)
		var at := p + cam_up * sin(_t * 1.1 + c * 0.9) * h * 0.025 + cam.global_basis.x * signf(tl) * h * ASPECT * 0.16 * (1.0 - fold)
		var to_cam := (cp - at).normalized()
		var r := cam_up.cross(to_cam).normalized()
		if r.length() < 0.1:
			r = cam.global_basis.x
		var u2 := to_cam.cross(r).normalized()
		var b := Basis(r, u2, to_cam).rotated(r, -PLAYER_TILT).rotated(to_cam, tl + sin(_t * 0.8 + c * 1.7) * SWAY * 0.2)
		var turn := wrapf(float(turns[c]), -PI, PI) * (1.0 - _calm)
		var cx := cos(turn)
		mm.set_instance_transform(i, Transform3D(b.scaled_local(Vector3(h * signf(cx if cx != 0.0 else 1.0) * maxf(absf(cx), 0.04), h, h)), at))
		var d := card_data(int(hand[c]), false)
		mm.set_instance_custom_data(i, Color(d.x, d.y, d.z + _edge(cx), a))
		i += 1
		if not cam.is_position_behind(at):
			var sc := cam.unproject_position(at)
			var hp := absf(cam.unproject_position(at + u2 * h * 0.5).y - sc.y) * 2.0
			screen_cards.append({"i": c, "card": int(hand[c]), "pos": sc, "size": Vector2(hp * ASPECT, hp), "angle": -tl, "world": at, "h": h})
	counts[1] += n
	return i


## Loose cards: each flies from a to b over dur seconds (eased), turning a little, fading over its last third.
## Used by ports (sold cards sinking into the world), wrecks and thefts.
func fly(c: int, a: Vector3, b: Vector3, dur: float, h: float, dim := false, arc := 0.0) -> void:
	if flyers.size() < 60:
		flyers.append({"c": c, "a": a, "b": b, "t": 0.0, "dur": maxf(dur, 0.05), "h": h, "spin": randf_range(-1.5, 1.5),
			"dim": dim, "arc": arc}) # (arc: how high it rises on its way, m)


## A trader's sold cards sink into port p's world, when that world is drawn near the player.
func sink(cards: Array, p: int) -> void:
	if main == null or main.ship == null or p >= main.planets.size() or not main.planets[p].visible:
		return
	var c := main.planets[p].global_position
	var r := Data.planet_radius(p) * main.planet_scale(p)
	if c.distance_to(main.ship.position) > r + 700.0:
		return
	var out := (main.ship.position - c)
	out.y = 0.0
	out = out.normalized() if out.length() > 0.01 else Vector3.FORWARD
	var side := Vector3(-out.z, 0.0, out.x)
	for k in cards.size():
		var a := c + out * r * 1.15 + side * (k - cards.size() * 0.5) * 5.0 + Vector3.UP * 6.0
		fly(int(cards[k]), a, c + out * r * 0.9, 1.6 + k * 0.12, 4.0)


func _draw_flyers(mm: MultiMesh, i: int, cam: Camera3D, delta: float) -> int:
	var cp := cam.global_position
	for k in range(flyers.size() - 1, -1, -1):
		var f: Dictionary = flyers[k]
		f.t = float(f.t) + delta
		var u := float(f.t) / float(f.dur)
		if u >= 1.0:
			if f.has("to_screen"):
				card_arrived.emit(int(f.c), f.to_screen)
			flyers.remove_at(k)
			continue
		if i >= MAX - 1:
			continue
		var e := u * u * (3.0 - 2.0 * u)
		var at: Vector3 = (f.a as Vector3).lerp(f.b, e) + Vector3.UP * float(f.get("arc", 0.0)) * 4.0 * e * (1.0 - e)
		var h: float = float(f.h) * (1.0 - 0.75 * e if f.has("to_screen") else 1.0)
		var a := clampf((1.0 - u) * 3.0, 0.0, 1.0) * clampf((at.distance_to(cp) - h * 1.2) / (h * 1.5), 0.0, 1.0)
		if a <= 0.02:
			continue
		var to_cam := (cp - at).normalized()
		var r := Vector3.UP.cross(to_cam).normalized()
		if r.length() < 0.1:
			r = Vector3.RIGHT
		var b := Basis(r, to_cam.cross(r).normalized(), to_cam).rotated(to_cam, float(f.spin) * float(f.t))
		mm.set_instance_transform(i, Transform3D(b.scaled_local(Vector3.ONE * h), at))
		var d := card_data(int(f.c), bool(f.dim))
		mm.set_instance_custom_data(i, Color(d.x, d.y, d.z, a))
		i += 1
	return i


## A card's slow spin at place p (rad/s): a touch different by place, so the line never falls into step.
func _base_w(p: int, slow: float) -> float:
	return TAU / (SPIN_TURN * slow) * (1.0 + float(posmod(p * 37 + 11, 9) - 4) * 0.018)


## Steps line key's n cards one frame and returns their angles (0 face on). Each eases toward its slow spin plus push
## (rad/s, the line's stir, the last card most); jig shakes them alternately (a wobble); the player's jolts land here.
func _spins(key, n: int, delta: float, slow: float, push: float, jig: float) -> Array:
	var sp: Dictionary = _sp.get(key, {})
	var th: Array = sp.get("th", [])
	var w: Array = sp.get("w", [])
	while th.size() < n:
		var p := th.size()
		th.append(-float(p) * SPIN_LAG)
		w.append(_base_w(p, slow))
	th.resize(n)
	w.resize(n)
	for c in n:
		var wc: float = w[c]
		wc = lerpf(wc, _base_w(c, slow) + push * (1.0 + 0.25 * float(c)), minf(1.0, delta * SPIN_EASE))
		wc += jig * delta * (1.0 if c % 2 == 0 else -1.0)
		if typeof(key) == TYPE_INT and key == -1:
			for k in _kicks:
				var at := float(k.at) + float(c) * float(k.step) # (when the jolt reaches this card)
				if float(k.t) - delta <= at and at < float(k.t) and (int(k.near) < 0 or absi(c - int(k.near)) <= 1):
					wc += float(k.amt) * ((1.0 if c % 2 == 0 else -1.0) if bool(k.alt) else 1.0)
		w[c] = wc
		th[c] = fposmod(float(th[c]) + wc * delta + PI, TAU * 64.0) - PI
	sp["th"] = th
	sp["w"] = w
	sp["seen"] = _frame
	_sp[key] = sp
	return th


## A jolt down the player's line: amt rad/s added to each card's spin, step s apart from the ship back (0: all at
## once), alternate signs if alt (a rocking), only the cards beside place near if near >= 0.
func _kick(amt: float, step: float, alt := false, near := -1) -> void:
	if _kicks.size() < 12:
		_kicks.append({"t": 0.0, "at": 0.0, "amt": amt, "step": step, "alt": alt, "near": near})


## How edge-on a card is, for the shader's lit line (0 open .. 0.9 edge on): added to the scene slot in custom z.
func _edge(cx: float) -> float:
	return 0.9 * (1.0 - smoothstep(0.04, 0.3, absf(cx)))


## The player's line, as weight on a cable (the coordinator's list, 2026-12-23): turning spins them the way of the
## turn, the harder the faster (the line swings out by itself on _player's links); speeding up quickens them, braking
## wobbles and slows them; a dash whips down the line card by card; folding spins them fast (the line is pulled
## straight) and dropping out leaves them tumbling; a shield hit jolts down the line, a broken shield harder; a card
## joining, leaving or burned rocks its neighbours. Not answered: passing close by planets, ships or a highliner's
## wave. Face on and still while the hand is read. Returns the cards' angles.
func _stir(n: int, delta: float, fold: float) -> Array:
	if not _hooked and lanes.piracy != null:
		_hooked = true
		lanes.piracy.shield_hit.connect(func(_a): _kick(5.0, 0.035))
		lanes.piracy.shield_broke.connect(func(): _kick(13.0, 0.035))
	var sh = main.ship
	var yaw := 0.0
	var accel := 0.0
	var spd: float = clampf(sh.speed / maxf(sh.max_speed, 1.0), 0.0, 2.0) if sh != null else 0.0
	if sh != null and delta > 0.0 and _was.has("yaw"):
		var dh := wrapf(sh.heading - float(_was.yaw), -PI, PI)
		yaw = dh / delta if absf(dh) < 0.5 else 0.0 # (a jump, a tube or a set place, is no turn)
		accel = (spd - float(_was.spd)) / delta if absf(spd - float(_was.spd)) < 0.5 else 0.0
	var dodging: bool = main.dash != null and main.dash.dodging
	if dodging and not bool(_was.get("dash", false)):
		_kick(11.0, 0.06) # (the whip)
	var fold_was: float = _was.get("fold", fold)
	if fold_was >= 0.5 and fold < 0.5 and fold < fold_was:
		_kick(7.0, 0.05, true) # (dropping out: a loose tumble)
	var n_was: int = _was.get("n", n)
	if n != n_was:
		_kick(5.0, 0.0, true, mini(n, n_was) - 1) # (a card joined, left or burned: its neighbours rock)
	_was = {"yaw": sh.heading if sh != null else 0.0, "spd": spd, "dash": dodging, "fold": fold, "n": n}
	var push := -yaw * 3.0 + fold * 10.0 + maxf(accel, 0.0) * 2.5 + minf(accel, 0.0) * 1.5
	var jig := maxf(-accel, 0.0) * 14.0 # (braking: a wobble)
	for k in range(_kicks.size() - 1, -1, -1):
		_kicks[k].t = float(_kicks[k].t) + delta
		if float(_kicks[k].t) > float(_kicks[k].step) * PLAYER_MAX + 0.2:
			_kicks.remove_at(k)
	var read := (not lit.is_empty()) or hide_line
	_calm = move_toward(_calm, 1.0 if read else 0.0, delta * 3.0)
	return _spins(-1, n, delta, 1.0, push, jig)


## A card's lie in a towed line, as if laid by hand: turned about the view axis left, right, left... by its place
## (LAY, radians), plus a small fixed turn of its own from its value.
func _laid(card: int, place: int) -> float:
	return (LAY if place % 2 == 0 else -LAY) + float(posmod(card * 7919, 7) - 3) * 0.012


## The player's card's turn, eased when its place changes side (a card ahead sold or cut away), so it never flips.
func _lay_tilt(card: int, place: int, delta: float) -> float:
	var want := _laid(card, place)
	var now: float = _tilt.get(card, want)
	now = move_toward(now, want, delta * 0.8)
	_tilt[card] = now
	return now


## One ship's towed line: hand behind node n (its model's length sets the card size), a little below the hull so the
## line reads under it from behind; laid left, right, left like the player's. Remembered in lines[key] for hits.
func _tow(mm: MultiMesh, i: int, key, n: Node3D, model: String, hand: Array, cam: Camera3D, delta: float, dim := false, own_k := -1.0) -> int:
	var len := _length(model, n) * (n.scale.x if own_k < 0.0 else own_k) # (k: a size of its own, not the node's: a fight draws ships larger, not their cards)
	var h := len * TRADER_CARD
	var back := n.global_basis.z.normalized() # (the model's nose is -Z: back is +Z)
	var anchor := n.global_position + back * len * 0.5
	var pts := _chain(key, anchor, back, hand.size(), h * TRADER_GAP, delta).duplicate()
	for k in pts.size():
		pts[k] = (pts[k] as Vector3) - Vector3.UP * h * 0.3
	lines[key] = {"pts": pts, "h": h, "seen": _frame}
	# only its own turns stir its cards (its yaw rate)
	var fw := -n.global_basis.z
	var yaw := atan2(fw.x, fw.z)
	var was: float = (_sp.get(key, {}) as Dictionary).get("yaw", yaw)
	var dy := wrapf(yaw - was, -PI, PI)
	var rate := dy / delta if delta > 0.0 and absf(dy) < 0.5 else 0.0
	var turns := _spins(key, hand.size(), delta, SPIN_TRADER, -rate * 2.5, 0.0)
	_sp[key]["yaw"] = yaw
	return _draw_train(mm, i, pts, hand, h, cam, dim, 1.0, [], turns)


## Where towed line key was drawn last: {pts, h}, or {} (Piracy tests shots and grabs against it). The player's
## line is key -1, its tail (nearest the camera) last.
func line_of(key) -> Dictionary:
	var e: Dictionary = lines.get(key, {})
	return e if not e.is_empty() and _frame - int(e.seen) <= 2 else {}


## A wreck's loose cards (book id), drifting round at, glowing, for life seconds (Piracy closes the book after).
func drift(id: int, at: Vector3, life := 60.0) -> void:
	loose[id] = {"at": at, "offs": [], "pts": [], "t": 0.0, "life": life}


func _draw_loose(mm: MultiMesh, i: int, pts: Array, cards: Array, h: float, cam: Camera3D, glow: float) -> int:
	var cp := cam.global_position
	for k in pts.size():
		if i >= MAX - 1:
			break
		var at: Vector3 = pts[k]
		var a := clampf((at.distance_to(cp) - h * 1.2) / (h * 1.5), 0.0, 1.0) * glow
		if a <= 0.02:
			continue
		var to_cam := (cp - at).normalized()
		var r := Vector3.UP.cross(to_cam).normalized()
		if r.length() < 0.1:
			r = Vector3.RIGHT
		var b := Basis(r, to_cam.cross(r).normalized(), to_cam).rotated(to_cam, sin(_t * 0.7 + k * 2.1) * 0.5)
		mm.set_instance_transform(i, Transform3D(b.scaled_local(Vector3.ONE * h), at))
		var d := card_data(int(cards[k]), false)
		mm.set_instance_custom_data(i, Color(d.x, d.y, d.z, a))
		i += 1
	return i


## A card burning where it hung: a flash in its suit's colour and the card thrown off, shrinking and fading.
func burn(c: int, at: Vector3, h: float) -> void:
	var col: Color = GoodsCard.SUITS[Cards.suit(c)].metal if not Cards.is_joker(c) else Color(0.9, 0.3, 0.9)
	Fx.burst(main, at, "flash", col * 2.2, h * 2.5, 0.35, 0.3, 1.2)
	Fx.burst(main, at, "glow", col * 1.6, h * 3.0, 0.6, 0.5, 1.5)
	fly(c, at, at + Vector3(randf_range(-1, 1), 0.6, randf_range(-1, 1)) * h * 1.5, 0.5, h, true)


## Which card of your hand (its index in run.hand) is at screen point pt, -1 none: the nearest drawn on top wins;
## a card counts at least min_px wide (and 4/3 of that high) round its middle, so a thin card is still easy to tap.
func card_at(pt: Vector2, min_px := 48.0) -> int:
	for k in range(screen_cards.size() - 1, -1, -1):
		var e: Dictionary = screen_cards[k]
		var sz: Vector2 = (e.size as Vector2).max(Vector2(min_px, min_px * 4.0 / 3.0))
		var q := (pt - (e.pos as Vector2)).rotated(-float(e.angle))
		if absf(q.x) <= sz.x * 0.5 and absf(q.y) <= sz.y * 0.5:
			return int(e.i)
	return -1


## Card c flies from world point from (its place in the line: line_of(-1).pts[k] is run.hand[k]) to screen point
## to, shrinking, and card_arrived(c, to) is emitted as it gets there (the fuel bubble flashes and fills).
func burn_into(c: int, from: Vector3, to: Vector2, dur := 0.45) -> void:
	var line: Dictionary = line_of(-1)
	var h: float = float(line.get("h", 1.0))
	fly(c, from, main.cam.project_position(to, 6.0), dur, h * 0.8, false)
	flyers[-1]["to_screen"] = to


## Hand card k flies from its place in the line to screen point pt over dur seconds, shrinking and fading as it
## goes (the fuel bubble's spice card dissolving). Does nothing if k is not drawn.
func fly_to_screen(k: int, pt: Vector2, dur := 0.6) -> void:
	var cam := main.cam
	for e in screen_cards:
		if int(e.i) == k:
			var to := cam.project_position(pt, cam.near * 4.0 + 0.5)
			fly(int(e.card), e.world, to, dur, float(e.h) * 0.5, false)
			return
