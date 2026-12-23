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

var lanes: Lanes
var main: Main
var _trains := {} # key -> {pts: Array[Vector3], seen: frame}
var _frame := 0
var _t := 0.0
var _box := {} # model name -> length (m)
var _mat: ShaderMaterial
var fake := false # made-up hands for traders without one (the look, before the trading rules give them)
var _tilt := {} # card -> its turn about the view axis now (eased to its place's side: left, right, left...)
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


## The instance data for card c: [rank, suit (+10 dimmed), scene slot].
static func card_data(c: int, dim: bool) -> Vector3:
	if Cards.is_joker(c):
		return Vector3(15.0, 4.0 + (10.0 if dim else 0.0), float(GoodsCard.SCENES.find("Joker")))
	var r := Cards.rank(c)
	var slot := GoodsCard.SCENES.find(String(GoodsCard.RANK_GOODS.get(r, "")))
	return Vector3(float(r), float(Cards.suit(c)) + (10.0 if dim else 0.0), float(maxi(slot, 0)))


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
		var len := _length(String(m["model"]), n) * n.scale.x
		var h := len * TRADER_CARD
		var back := -n.global_basis.z.normalized() * -1.0 # (the model's nose is -Z: back is +Z)
		var anchor := n.global_position + n.global_basis.z.normalized() * len * 0.5
		var pts := _chain(int(g.get("i", 0)), anchor, back, hand.size(), h * TRADER_GAP, delta).duplicate()
		for k in pts.size(): # (a little below the hull, so the line reads under it from behind)
			pts[k] = (pts[k] as Vector3) - Vector3.UP * h * 0.3
		i = _draw_train(mm, i, pts, hand, h, cam, false, 1.0)
		counts[0] += hand.size()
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
		dir = dir.slerp(back, minf(1.0, delta * 0.6)) if k == 0 else dir # (the first card eases in line behind)
		var want := prev + dir * gap
		p = want if l > gap else p.lerp(want, minf(1.0, delta * 2.5)) # (slack: gathers in, doesn't snap)
		pts[k] = p
		prev = p
	_trains[key] = {"pts": pts, "anchor": anchor, "seen": _frame}
	return pts


## Writes a train's cards and the cable between them from instance i; returns the next free instance.
func _draw_train(mm: MultiMesh, i: int, pts: Array, hand: Array, h: float, cam: Camera3D, mine: bool, alpha: float,
		fades: Array = []) -> int:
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
		mm.set_instance_transform(i, Transform3D(b.scaled_local(Vector3.ONE * h), at))
		var d := card_data(int(hand[k]), mine and Cards.is_joker(int(hand[k])))
		mm.set_instance_custom_data(i, Color(d.x, d.y, d.z, a))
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
## solitaire: the first card of the hand at the ship, the last nearest you. Room and spacing are worked out on the
## screen (the band between the stern and the console's top, so the last card always ends above the console at full
## brightness, on any screen and hull), then carried back into the world as the length of each link; the cards hang
## on those links follow-the-leader, so a turn swings the tail out like a train, a stop bunches it, a fold pulls it
## straight. Sizes even out the perspective: about one size on screen, a touch larger toward you. A thin cable of
## light runs through all. Faded only right at the lens.
func _player(mm: MultiMesh, i: int, cam: Camera3D, delta: float) -> int:
	var hand: Array = main.run.hand.slice(0, PLAYER_MAX)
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
	var boxed := (main.talk != null and main.talk.is_open()) or SwapView.is_up(main)
	var shown: float = _trains.get(-4, {"v": 1.0})["v"]
	shown = move_toward(shown, 0.0 if boxed else 1.0, delta * 4.0)
	_trains[-4] = {"v": shown, "seen": _frame}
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
	var step_k := lerpf(0.45, 0.22, clampf((n - 2) / 10.0, 0.0, 1.0)) # (roomy for a few, tighter for many)
	var chh := minf(vp.y * 0.1, band * 0.92 / (1.12 + (n - 1) * step_k))
	var dy := (band - chh * 1.12) / maxf(n - 1, 1) if n > 1 else 0.0
	# each card's distance back along the line, read off the screen
	var dist: Array = []
	var hs: Array = []
	var last := 0.0
	for c in n:
		var grow := 1.0 + 0.12 * float(c) / maxf(n - 1, 1)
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
		dir = dir.slerp(want_dir, minf(1.0, delta * stiff * (2.0 if c == 0 else 1.0))).normalized()
		p = prev + dir * link
		pts[c] = p
		prev = p
		prev_s = float(dist[c])
	pts.resize(n)
	_trains[-1] = {"pts": pts, "anchor": stern, "seen": _frame}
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
		mm.set_instance_transform(i, Transform3D(b.scaled_local(Vector3.ONE * h), at))
		var d := card_data(int(hand[c]), false)
		mm.set_instance_custom_data(i, Color(d.x, d.y, d.z, a))
		i += 1
	counts[1] += n
	return i


## Loose cards: each flies from a to b over dur seconds (eased), turning a little, fading over its last third.
## Used by ports (sold cards sinking into the world), wrecks and thefts.
func fly(c: int, a: Vector3, b: Vector3, dur: float, h: float, dim := false) -> void:
	if flyers.size() < 60:
		flyers.append({"c": c, "a": a, "b": b, "t": 0.0, "dur": maxf(dur, 0.05), "h": h, "spin": randf_range(-1.5, 1.5),
			"dim": dim})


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
			flyers.remove_at(k)
			continue
		if i >= MAX - 1:
			continue
		var e := u * u * (3.0 - 2.0 * u)
		var at: Vector3 = (f.a as Vector3).lerp(f.b, e)
		var h: float = f.h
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
