class_name CardTow
extends MultiMeshInstance3D
## Hands hauled behind ships (the user, 2026-12-23: "The npc traders should be real traders, and should haul their
## hands behind them", then "You should haul your hand behind you as well"). Each trader drawn as a model tows its
## cards in a line, like barges on a cable; the player's ship tows its hand (run.hand, up to PLAYER_MAX) in two lines
## streaming back and out to the sides in a shallow V. Every card and the cable between them is ONE MultiMesh of quads
## (tow_card.gdshader: each drawn from the goods cards' atlas, no names or prices), placed each frame on the CPU:
## a follow-the-leader chain (each card kept a spacing behind the one before, so the line trails through turns),
## faces turned to the camera, a slow sway. Sized with their ship (FarSize, the system shrink, the flight curve), so
## they shrink and grow with it and never pop. Pure looks: no weight, no collision. Look and numbers Claude's.

const MAX := 200 # instances (cards and cable pieces)
const ASPECT := 0.6 # card width / height
## Traders: card height against the ship's length, the gap between cards against card height
const TRADER_CARD := 0.55
const TRADER_GAP := 1.05
## The player's two lines: card height against the hull's half length, how far out to the sides and down they ride
const PLAYER_MAX := 12
const PLAYER_CARD := 0.32 # (of the hull's length, or height for the standing Barge)
const PLAYER_OUT := 0.6 # first card's side offset past the beam, in hull half widths
const PLAYER_SPREAD := 1.2 # how far out against back the two lines run (a wide V: a portrait phone shows little behind the ship)
const PLAYER_DOWN := 0.35 # below the hull, in hull half heights... and a little more per card
const SWAY := 0.12

var lanes: Lanes
var main: Main
var _trains := {} # key -> {pts: Array[Vector3], seen: frame}
var _frame := 0
var _t := 0.0
var _box := {} # model name -> length (m)
var _mat: ShaderMaterial
var fake := true # made-up hands for traders without one (the look, before the trading rules give them)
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
		var pts := _chain(int(g.get("i", 0)), anchor, back, hand.size(), h * TRADER_GAP, delta)
		i = _draw_train(mm, i, pts, hand, h, cam, false, 1.0)
		counts[0] += hand.size()
	# the player's hand
	if flying and main.run != null and main.ship != null and main.ship.visible and main.ship.model != null \
			and main.ship.model.visible:
		i = _player(mm, i, cam, delta)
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


## The player's lines: each card eased toward its place on the V (anchor + back x gap x (k + 1)) in the ship's own
## frame, the farther ones lagging more, so the V holds at any speed and swings out through turns. A jump (a tube's
## passage, a new run) snaps them.
func _slots(key, anchor: Vector3, back: Vector3, count: int, gap: float, delta: float) -> Array:
	var tr: Dictionary = _trains.get(key, {})
	var pts: Array = tr.get("pts", [])
	var last: Vector3 = tr.get("anchor", anchor)
	var snap := pts.size() != count or anchor.distance_to(last) > gap * 6.0 + 60.0
	for k in count:
		var want := anchor + back * gap * (k + 1)
		if snap:
			if k < pts.size():
				pts[k] = (pts[k] as Vector3) + (anchor - last)
			else:
				pts.append(want)
		var rate := 7.0 / (1.0 + 0.35 * k)
		pts[k] = (pts[k] as Vector3).lerp(want, 1.0 - exp(-rate * delta))
	pts.resize(count)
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
		var roll := sin(_t * 0.8 + k * 1.7) * SWAY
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


## The player's hand: two lines back and out in a shallow V, lower than the hull, faces to the camera; stretched at
## speed, gathered at rest, tucked in tight while folding; faded before they come near the lens or over the console.
func _player(mm: MultiMesh, i: int, cam: Camera3D, delta: float) -> int:
	var hand: Array = main.run.hand.slice(0, PLAYER_MAX)
	if hand.is_empty():
		return i
	var model: Node3D = main.ship.model
	var gb := model.global_basis
	var k := model.scale.x / Data.CARRIER_SCALE # the flight curve's share (orbit, landing)
	var half: Vector3 = main.ship_half() * k
	var fwd := -gb.z.normalized()
	var right := gb.x.normalized()
	var up := gb.y.normalized()
	var top := maxf(main.ship.max_speed, 1.0)
	var speed := clampf(main.ship.speed / top, 0.0, 1.0)
	var fold := 1.0 if main.fold != null and main.fold.busy() else 0.0
	var h := maxf(half.z, half.y) * 2.0 * PLAYER_CARD
	var gap := h * lerpf(lerpf(0.36, 0.6, speed), 0.26, fold)
	var out := lerpf(1.0, 0.5, fold)
	var lines := [[], []]
	var idx := [[], []]
	for c in hand.size():
		lines[c % 2].append(hand[c])
		idx[c % 2].append(c)
	var cp := cam.global_position
	var top_y := main.hud.console.top() if main.hud != null and main.hud.console != null else 1e9
	for side in 2:
		var cards: Array = lines[side]
		if cards.is_empty():
			continue
		var sgn := -1.0 if side == 0 else 1.0
		var anchor := model.global_position - fwd * half.z * 0.6 + right * sgn * half.x * (1.0 + PLAYER_OUT * out) \
				- up * half.y * PLAYER_DOWN
		var back := (-fwd + right * sgn * PLAYER_SPREAD * out - up * 0.08).normalized()
		var pts := _slots(-1 - side, anchor, back, cards.size(), gap, delta)
		# fade a card as it comes near the lens or down over the console
		var fades: Array = []
		for p: Vector3 in pts:
			var f := clampf((p.distance_to(cp) - h * 1.2) / (h * 1.5), 0.0, 1.0)
			if not cam.is_position_behind(p):
				var sy := cam.unproject_position(p).y
				f *= clampf((top_y - sy) / 60.0, 0.0, 1.0)
			else:
				f = 0.0
			fades.append(f)
		i = _draw_train(mm, i, pts, cards, h, cam, true, 1.0, fades)
		counts[1] += cards.size()
	return i
