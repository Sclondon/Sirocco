class_name Derelicts
extends Node
## Derelicts (the user, 2026-12-23: "We should add derelicts, sparking smoking ships in space with a random card to
## pick up", "Some pirates set them as traps", "And they show up on the map as distress signals"). They replace
## Traffic's old wrecks (the box with board or leave).
##   - The run keeps a short list (`list`): AT_ONCE slots, each one derelict after another, rolled from the run's seed
##     and the day (place, first day, day it falls silent, card, trap or not). Places are in open space between two
##     systems, off the lanes. A slot rolls its next when its derelict is emptied or silent and out of sight.
##   - Heard within HEAR of the ship (once heard it stays heard): `signals()` for the chart, never with a trap flag.
##     The first hearing in a while puts "Distress signal" on the notice projector.
##   - Built when the ship comes within BUILD: a dead ship of the fleet or the houses' designs, hull darkened and
##     scorched, engines and lights out, listing and tumbling slowly, two or three plates drifting with it; smoke from
##     a broken place in soft puffs that catch the light, sparks from it in short bursts with a flicker on the hull,
##     now and then a small flash inside; far off a faint smoky glint with an occasional spark (FarSize's curve).
##     All Fx sprites and the materials the models already have: no new shader, effects only within FX_NEAR.
##   - One card floats turning beside it in a soft glow (a "drift" book drawn by CardTow's loose cards). Fly into it
##     and it swings onto the end of your line; with a full hold it stays and "Hold full" shows.
##   - Traps (TRAP_SHARE): a pirate band lies dark beyond the wreck, engines off. Taking the card or coming within
##     SPRING lights them up and they attack at once (no hail, no box: a box never opens in a fight, and an ambush
##     doesn't talk first); you keep the card and can fight or fold. None near home in the first days (Traffic's
##     SAFE_DAYS, SAFE_REACH). Tells, always true, never on a real one: the smoke thin and in an even beat, the sparks
##     in a beat, the hull clean (dimmed, no scorch), a faint engine glint behind it. The prize is rolled twice and
##     the better kept.
##   - Solid: the player's ship is pushed off its hull, free ships steer round it (Solids.near).
## Numbers Claude's picks (DESIGN.md "Derelicts").

const AT_ONCE := 4 # derelicts in the galaxy at a time
const LIFE_MIN := 10.0 # days a distress signal lasts
const LIFE_MAX := 20.0
const GAP_MAX := 3.0 # days between one ending and the slot's next starting
const HEAR := 3600.0 # heard within this of the ship
const BUILD := 1050.0 # built when the ship comes this near (past FarSize.GONE: grows from nothing)
const DROP := 1250.0 # freed past this (out of sight)
const FX_NEAR := 420.0 # smoke, sparks and flashes only this near
const SIZE := 46.0 # the wreck's largest dimension (m)
const TRAP_SHARE := 0.25
const SPRING := 140.0 # a trap springs when you come this near the wreck (or take the card)
const NOTICE_GAP := 45.0 # seconds of flight between two "Distress signal" notices
const OPEN := 450.0 # a derelict lies at least this far outside any system's reach
const LANE_CLEAR := 320.0 # ... and this far off any lane
const MODELS := ["fleet:flying_wing_dropship", "fleet:imperial", "fleet:monolith_cruiser", "fleet:twin_hull_gunship",
	"fleet:dune_ship", "fleet:bene_gesserit", "house:vael", "house:karst", "house:sable", "house:rhime",
	"house:solenne", "house:lirr", "house:nacre", "house:ossuren", "house:rusk", "house:aurelline", "house:verdane"]
## Rank odds for a derelict's card, 2 to A (Claude's pick: low ranks common, the spices now and then, the Ace rare).
const RANK_W := [10.0, 10.0, 9.0, 9.0, 8.0, 7.0, 6.0, 5.0, 4.0, 3.0, 2.0, 1.2, 0.5]
const SCORCH := Color(0.3, 0.25, 0.21) # a real wreck's hull: darkened and burnt warm
const CLEAN := Color(0.52, 0.53, 0.56) # a trap's: only dimmed (a tell)

signal spark(at: Vector3) # (for sound: a burst of sparks)
signal flash(at: Vector3) # a small flash inside
signal taken(at: Vector3) # the card swung onto your line
signal sprung(at: Vector3) # a trap's band lit up

var main: Main
var piracy: Piracy
var list: Array = [] # per slot: {id, slot, n, pos, start, end, card, trap, heard, taken, w (the built wreck or {})}
var _run: RunState
var _seed := 0
var _next_id := 1
var _notice_t := 0.0
var _dev: Array = [] # dev-spawned: like the list's, never rolled on


func _process(delta: float) -> void:
	if main == null or main.run == null or main.ship == null:
		return
	if main.run != _run:
		_reset()
	var run := main.run
	_notice_t = maxf(0.0, _notice_t - delta)
	var me := main.ship.position
	me.y = 0.0
	for e in list + _dev:
		var live := _live(e)
		var d := Vector2(e.pos.x - me.x, e.pos.z - me.z).length()
		if live and not e.heard and d < HEAR and main.state == Main.S.FLY:
			e.heard = true
			if _notice_t <= 0.0 and d > FarSize.GONE:
				_notice_t = NOTICE_GAP
				main.hud.toast("warn", "Distress signal", Color(1.0, 0.7, 0.4))
		var w: Dictionary = e.w
		if w.is_empty():
			if live and d < BUILD:
				_build(e)
			elif not live and run.day >= float(e.end) or e.taken:
				if e in list:
					_roll_next(e)
			continue
		if d > DROP:
			_free(e)
			continue
		_step(e, delta, d)


## The heard distress signals, for the chart: {id, pos (y 0), left (days), life (days)}. Never says which are traps.
func signals() -> Array:
	var out: Array = []
	for e in list + _dev:
		if e.heard and _live(e):
			out.append({"id": e.id, "pos": e.pos, "left": float(e.end) - main.run.day, "life": float(e.end) - float(e.start)})
	return out


## The wrecks built near you now (the radar's small dim marks): {id, pos}.
func nearby() -> Array:
	var out: Array = []
	for e in list + _dev:
		if not (e.w as Dictionary).is_empty():
			out.append({"id": e.id, "pos": (e.w.root as Node3D).position})
	return out


## Dev panel and shots: a derelict `ahead` m in front of the ship now (trap 1 a trap, 0 not, -1 by the odds).
func dev_spawn(ahead := 160.0, trap := -1, side := 0.0) -> Dictionary:
	var s := main.ship
	var p := s.position + s.forward() * ahead + s.right() * side
	p.y = 0.0
	var r := RandomNumberGenerator.new()
	r.seed = hash([_seed, "dev", _next_id])
	var e := _entry(-1, _next_id, p, main.run.day, main.run.day + 15.0, r)
	if trap >= 0:
		e.trap = trap == 1
		e.card = _card(r, e.trap)
	e.heard = true
	_dev.append(e)
	return e


# ---------------------------------------------------------------- the list

func _reset() -> void:
	for e in list + _dev:
		_free(e)
	list.clear()
	_dev.clear()
	_run = main.run
	_seed = hash([main.run.rng.seed, "derelicts"])
	for k in AT_ONCE:
		var r := _rng(k, 0)
		var life := r.randf_range(LIFE_MIN, LIFE_MAX)
		var start := main.run.day - r.randf_range(0.0, life * 0.7) # (some already calling when the run starts)
		list.append(_entry(k, 0, _place(r), start, start + life, r))


func _rng(slot: int, n: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash([_seed, slot, n])
	return r


func _entry(slot: int, n: int, p: Vector3, start: float, end: float, r: RandomNumberGenerator) -> Dictionary:
	var trap := r.randf() < TRAP_SHARE
	if start < Traffic.SAFE_DAYS and p.distance_to(Data.planet_pos(main.run.home)) < Traffic.SAFE_REACH:
		trap = false # (no bands near home in the first days)
	var id := _next_id
	_next_id += 1
	return {"id": id, "slot": slot, "n": n, "pos": p, "start": start, "end": end, "card": _card(r, trap), "trap": trap,
		"heard": false, "taken": false, "w": {}, "model": String(MODELS[r.randi() % MODELS.size()]), "r": r.randi()}


func _roll_next(e: Dictionary) -> void:
	var r := _rng(int(e.slot), int(e.n) + 1)
	var start := maxf(main.run.day, float(e.end) if not e.taken else main.run.day) + r.randf_range(0.0, GAP_MAX)
	var ne := _entry(int(e.slot), int(e.n) + 1, _place(r), start, start + r.randf_range(LIFE_MIN, LIFE_MAX), r)
	list[list.find(e)] = ne


func _live(e: Dictionary) -> bool:
	return not e.taken and main.run.day >= float(e.start) and main.run.day < float(e.end)


## A random card: rank by RANK_W, any suit; a trap's prize is rolled twice and the better kept.
func _card(r: RandomNumberGenerator, trap: bool) -> int:
	var tot := 0.0
	for x in RANK_W:
		tot += x
	var best := -1
	for k in (2 if trap else 1):
		var u := r.randf() * tot
		var rank := 2
		for j in RANK_W.size():
			u -= float(RANK_W[j])
			if u <= 0.0:
				rank = j + 2
				break
		best = maxi(best, rank)
	return Cards.make(r.randi() % Cards.SUITS.size(), best)


## Open space between two systems, off the lanes, inside the map.
func _place(r: RandomNumberGenerator) -> Vector3:
	var n := Data.SYSTEMS.size()
	var best := Vector3.INF
	for tries in 40:
		var a := r.randi() % n
		var b := r.randi() % n
		if a == b:
			continue
		var pa := Data.system_pos(a)
		var pb := Data.system_pos(b)
		var gap := pa.distance_to(pb)
		if gap < 1400.0 or gap > 4200.0:
			continue
		var along := (pb - pa).normalized()
		var p := pa.lerp(pb, r.randf_range(0.3, 0.7)) + Vector3(-along.z, 0.0, along.x) * r.randf_range(-700.0, 700.0)
		p.y = 0.0
		if p.length() > Data.WORLD_EDGE - 400.0:
			continue
		best = p
		if _open(p):
			return p
	return best if best != Vector3.INF else Vector3(0, 0, 4000)


func _open(p: Vector3) -> bool:
	for s in Data.SYSTEMS.size():
		if p.distance_to(Data.system_pos(s)) < Data.system_reach(s) + OPEN:
			return false
	if main.wonders != null:
		for c: Vector3 in main.wonders.places:
			if Vector2(c.x - p.x, c.z - p.z).length() < OPEN * 2.0:
				return false
	if main.lanes != null and float(main.lanes.nearest(p, true)[0]) < LANE_CLEAR:
		return false
	return true


# ---------------------------------------------------------------- the wreck

func _build(e: Dictionary) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = int(e.r)
	var root := Node3D.new()
	root.name = "Derelict%d" % int(e.id)
	main.add_child(root)
	root.position = e.pos
	var pivot := Node3D.new() # (it lists and tumbles)
	root.add_child(pivot)
	var mname := String(e.model)
	var model: Node3D = Models.fleet(mname.substr(6)) if mname.begins_with("fleet:") else Models.house_ship(mname.substr(6))
	pivot.add_child(model)
	var box := _box(model)
	var k := SIZE / maxf(maxf(box.size.x, box.size.y), maxf(box.size.z, 0.1))
	model.scale = Vector3.ONE * k
	model.position = -box.get_center() * k
	_darken(model, CLEAN if e.trap else SCORCH)
	pivot.rotation = Vector3(r.randf_range(0.25, 0.55) * (1.0 if r.randf() < 0.5 else -1.0), r.randf() * TAU,
		r.randf_range(-0.6, 0.6))
	var spin := Vector3(r.randf_range(-1, 1), r.randf_range(-0.4, 0.4), r.randf_range(-1, 1)).normalized()
	# the broken place: a point on the hull's box, where smoke and sparks come out
	var dir := Vector3(r.randf_range(-1, 1), r.randf_range(0.2, 1.0), r.randf_range(-1, 1)).normalized()
	var brk := Vector3(dir.x * box.size.x, dir.y * box.size.y, dir.z * box.size.z) * 0.45 * k
	# plates drifting with it
	var plates: Array = []
	var pm := Models.mat(Color(0.22, 0.2, 0.19))
	for j in r.randi_range(2, 3):
		var bm := BoxMesh.new()
		bm.size = Vector3(r.randf_range(1.6, 3.6), 0.18, r.randf_range(1.2, 2.8))
		var mi := MeshInstance3D.new()
		mi.mesh = bm
		mi.material_override = pm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
		var a := r.randf() * TAU
		plates.append({"mi": mi, "a": a, "rad": r.randf_range(14.0, 24.0), "y": r.randf_range(-4.0, 4.0),
			"w": r.randf_range(0.02, 0.05) * (1.0 if r.randf() < 0.5 else -1.0),
			"spin": Vector3(r.randf(), r.randf(), r.randf()).normalized(), "sw": r.randf_range(0.2, 0.6)})
	# far off: a faint smoky glint (FarSize's speck curve)
	var glint := Fx.sprite("glow", Color(0.75, 0.55, 0.4) * 0.7, 1.0)
	glint.visible = false
	root.add_child(glint)
	# by the break: a flicker on the hull while sparks fly
	var flick := Fx.sprite("glow", Color(1.0, 0.7, 0.4), 1.0)
	flick.visible = false
	pivot.add_child(flick)
	flick.position = brk
	# the card beside it, in a soft glow
	var side := Vector3(cos(r.randf() * TAU), 0.0, sin(r.randf() * TAU)).normalized()
	var book := -1
	var glow: MeshInstance3D = null
	if not e.taken:
		book = main.run.book_new("drift", [int(e.card)])
		piracy.lanes.tow.drift(book, e.pos + side * (SIZE * 0.5 + 9.0), 1e12)
		(piracy.lanes.tow.loose[book] as Dictionary).offs = [Vector3.ZERO]
		glow = Fx.sprite("glow", Color(1.0, 0.85, 0.55) * 0.9, 24.0)
		root.add_child(glow)
	var w := {"root": root, "pivot": pivot, "model": model, "spin": spin, "spin_w": r.randf_range(0.05, 0.11),
		"brk": brk, "plates": plates, "glint": glint, "flick": flick, "side": side, "book": book, "glow": glow,
		"drift": Vector3(r.randf_range(-1, 1), 0.0, r.randf_range(-1, 1)).normalized() * r.randf_range(0.3, 0.8),
		"puffs": [], "puff_t": 0.0, "spark_t": r.randf_range(0.3, 1.5), "flash_t": r.randf_range(4.0, 10.0),
		"burst": [], "flick_k": 0.0, "t": 0.0, "warned": false, "band": [], "rng": r, "rad": SIZE * 0.42}
	e.w = w
	if e.trap:
		_lay_band(e, w)


## The bounding box of every mesh under n, in n's own space.
func _box(n: Node3D) -> AABB:
	var out := AABB()
	var first := true
	var stack: Array = [[n, Transform3D()]]
	while not stack.is_empty():
		var it: Array = stack.pop_back()
		var node: Node = it[0]
		var t: Transform3D = it[1]
		for c in node.get_children():
			if c is Node3D:
				var ct: Transform3D = t * (c as Node3D).transform
				if c is MeshInstance3D and (c as MeshInstance3D).mesh != null:
					var b := ct * (c as MeshInstance3D).mesh.get_aabb()
					out = b if first else out.merge(b)
					first = false
				stack.append([c, ct])
	return out if not first else AABB(Vector3(-1, -1, -1), Vector3(2, 2, 2))


## Dead: each surface's material copied (same shader, no new program) with its colour multiplied by tone and its
## lights out (emission energy 0).
func _darken(n: Node, tone: Color) -> void:
	for c in n.get_children():
		if c is EngineGlow:
			continue # (its own sprites: left alone)
		if c is MeshInstance3D and (c as MeshInstance3D).material_override == null:
			var mi := c as MeshInstance3D
			for s in mi.get_surface_override_material_count():
				var m := mi.get_active_material(s)
				if m is BaseMaterial3D:
					var d := (m as BaseMaterial3D).duplicate() as BaseMaterial3D
					d.albedo_color = d.albedo_color * tone
					d.emission_energy_multiplier = 0.0
					mi.set_surface_override_material(s, d)
		_darken(c, tone)


func _undarken(n: Node) -> void:
	for c in n.get_children():
		if c is EngineGlow:
			continue
		if c is MeshInstance3D and (c as MeshInstance3D).material_override == null:
			var mi := c as MeshInstance3D
			for s in mi.get_surface_override_material_count():
				mi.set_surface_override_material(s, null)
		_undarken(c)


## A trap's band: two ships (three after day 40) lying dark beyond the wreck as seen from where you come, engines
## all but off (a faint glint: a tell).
func _lay_band(e: Dictionary, w: Dictionary) -> void:
	var r: RandomNumberGenerator = w.rng
	var away: Vector3 = e.pos - main.ship.position
	away.y = 0.0
	away = away.normalized() if away.length() > 1.0 else Vector3.FORWARD
	var side := Vector3(-away.z, 0.0, away.x)
	var n := 3 if main.run.day > 40.0 and r.randf() < 0.5 else 2
	var day := main.run.day
	for j in n:
		var pr := Pirate.new()
		pr.setup(Models.fleet(Data.PIRATE_MODEL))
		pr.position = e.pos + away * r.randf_range(48.0, 66.0) + side * (j - (n - 1) * 0.5) * 20.0
		pr.position.y = 0.0
		var to: Vector3 = main.ship.position - pr.position
		pr.heading = atan2(-to.x, -to.z) + r.randf_range(-0.5, 0.5)
		pr.rotation.y = pr.heading
		pr.max_speed = 44.0 + day * 0.07
		pr.hp = 25.0 + day * 0.35
		pr.damage = 5.0 + day / 25.0
		pr.slot = Vector3(j * 16.0, 0.0, j * 9.0)
		main.add_child(pr)
		pr.model.scale = Vector3.ONE * 0.001
		_darken(pr.model, Color(0.5, 0.5, 0.5))
		pr.glow.power = 0.0
		# engines all but off: a faint glint at the stern (a tell)
		var gl := Fx.sprite("glow", Color(1.0, 0.4, 0.15) * 0.5, 2.6)
		gl.name = "Idle"
		pr.model.add_child(gl)
		gl.position = Vector3(0.0, 0.0, 3.5)
		(w.band as Array).append(pr)


func _spring(e: Dictionary, w: Dictionary) -> void:
	var band: Array = w.band
	w.band = []
	if band.is_empty():
		return
	for pr: Pirate in band:
		if not is_instance_valid(pr):
			continue
		_undarken(pr.model)
		var gl := pr.model.get_node_or_null("Idle")
		if gl != null:
			gl.queue_free()
		Fx.burst(main, pr.position, "flash", Color(1.0, 0.45, 0.25) * 1.8, 14.0, 0.3, 0.4, 1.2)
		main.pirates.append(pr)
	main.hud.toast("pirate", "", Color(1.0, 0.4, 0.3))
	sprung.emit(e.pos)


func _free(e: Dictionary) -> void:
	var w: Dictionary = e.w
	if w.is_empty():
		return
	for pr in w.band:
		if is_instance_valid(pr):
			(pr as Node).queue_free()
	for p in w.puffs:
		if is_instance_valid(p.mi):
			(p.mi as Node).queue_free()
	if int(w.book) >= 0:
		main.run.books.erase(int(w.book))
		piracy.lanes.tow.loose.erase(int(w.book))
	if is_instance_valid(w.root):
		(w.root as Node).queue_free()
	e.w = {}


func _step(e: Dictionary, delta: float, d: float) -> void:
	var w: Dictionary = e.w
	var root: Node3D = w.root
	var pivot: Node3D = w.pivot
	w.t = float(w.t) + delta
	var t := float(w.t)
	root.position += (w.drift as Vector3) * delta
	pivot.rotate(w.spin, float(w.spin_w) * delta)
	var cp: Vector3 = main.cam.global_position
	# sized as other ships are: true size near, shrinking, a speck far off
	var mk := FarSize.model_k(d)
	pivot.visible = mk > 0.0
	pivot.scale = Vector3.ONE * maxf(mk, 0.001)
	var lk := FarSize.light_k(d)
	var glint: MeshInstance3D = w.glint
	glint.visible = lk > 0.0
	if glint.visible:
		var tw := 1.0
		if not e.trap and fmod(t * 0.37 + float(e.id), 1.0) < 0.05:
			tw = 2.4 # (now and then a spark shows from afar)
		glint.scale = Vector3.ONE * maxf(root.global_position.distance_to(cp) * FarSize.PX * 0.8 * lk * tw, 0.001)
	for p in w.plates:
		p.a = float(p.a) + float(p.w) * delta
		var mi: MeshInstance3D = p.mi
		mi.position = Vector3(cos(p.a), 0.0, sin(p.a)) * float(p.rad) * mk + Vector3.UP * float(p.y) * mk
		mi.rotate(p.spin, float(p.sw) * delta)
		mi.scale = Vector3.ONE * maxf(mk, 0.001)
		mi.visible = mk > 0.0
	# the card: beside the hull, turning, in a soft glow
	var book := int(w.book)
	if book >= 0 and piracy.lanes.tow.loose.has(book):
		var at: Vector3 = root.position + (w.side as Vector3).rotated(Vector3.UP, t * 0.05) * (SIZE * 0.5 + 9.0)
		var lw: Dictionary = piracy.lanes.tow.loose[book]
		lw.at = at
		lw.offs = [Vector3.ZERO]
		var g: MeshInstance3D = w.glow
		if g != null:
			g.position = at - root.position + Vector3.UP * sin(t * 1.3) * 1.2
			g.scale = Vector3.ONE * 24.0 * (0.9 + 0.1 * sin(t * 2.0)) * maxf(mk, 0.001)
		_take(e, w, at)
	# solid
	var me := main.ship.position
	var off := Vector3(me.x - root.position.x, 0.0, me.z - root.position.z)
	var keep := float(w.rad) + main.ship_size() * 2.0
	if off.length() < keep and not main.ship.sphere:
		me += off.normalized() * (keep - off.length())
		main.ship.position = Vector3(me.x, main.ship.position.y, me.z)
	Solids.near.append([root.position, root.position, float(w.rad), -1])
	# a trap springs
	if e.trap and not (w.band as Array).is_empty():
		for pr in w.band:
			if is_instance_valid(pr):
				(pr as Pirate).model.scale = Vector3.ONE * maxf(FarSize.model_k(d), 0.001)
				(pr as Pirate).glow.power = 0.0
		if d < SPRING and main.state == Main.S.FLY:
			_spring(e, w)
	if d < FX_NEAR:
		_fx(e, w, delta, mk)
	_step_puffs(w, delta)


## Flown into, the card swings onto the end of your line; with the hold full it stays and "Hold full" shows.
func _take(e: Dictionary, w: Dictionary, at: Vector3) -> void:
	var me := main.ship.position
	var dd := Vector2(at.x - me.x, at.z - me.z).length()
	var reach := main.ship_size() * 3.0 + 8.0
	if dd > reach:
		if dd > reach * 3.0:
			w.warned = false
		return
	var run := main.run
	if run.space() <= 0:
		if not w.warned:
			w.warned = true
			main.hud.toast("warn", "Hold full", Icon.AMBER)
		return
	var got := run.book_take(int(w.book))
	if got.is_empty():
		return
	var tow: CardTow = piracy.lanes.tow
	var line: Dictionary = tow.line_of(-1)
	var tail: Vector3 = (line.pts as Array)[-1] if not line.is_empty() and not (line.pts as Array).is_empty() else me
	var q := at + Vector3.UP * CardTow.LOOSE_H * 0.5
	Fx.burst(main, q, "flash", Color(1.0, 0.9, 0.6) * 1.6, 6.0, 0.2, 0.4, 1.2)
	tow.fly(int(got[0]), q, tail, 0.45, 4.0, false, 10.0)
	get_tree().create_timer(0.45).timeout.connect(func(): Fx.burst(main, tail, "flash", Color(1.0, 0.9, 0.6) * 1.6, 7.0, 0.22, 0.4, 1.3))
	main.hud.toast("check", "+1", Color(0.5, 0.95, 0.7))
	tow.loose.erase(int(w.book))
	w.book = -1
	if w.glow != null:
		(w.glow as Node).queue_free()
		w.glow = null
	e.taken = true
	taken.emit(at)
	if e.trap:
		_spring(e, w)


## Smoke, sparks and the odd flash. A real wreck's come unevenly; a trap's in a beat, its smoke thin.
func _fx(e: Dictionary, w: Dictionary, delta: float, mk: float) -> void:
	var r: RandomNumberGenerator = w.rng
	var pivot: Node3D = w.pivot
	var brk: Vector3 = pivot.global_transform * (w.brk as Vector3)
	var out := (brk - (w.root as Node3D).global_position)
	out = out.normalized() if out.length() > 0.1 else Vector3.UP
	var rise := (out * 0.4 - (w.drift as Vector3).normalized() + Vector3.UP * 0.3).normalized() # (smoke trails off behind its drift, across the view)
	w.puff_t = float(w.puff_t) - delta
	if float(w.puff_t) <= 0.0 and (w.puffs as Array).size() < 30:
		var thin := bool(e.trap)
		w.puff_t = 0.8 if thin else r.randf_range(0.12, 0.4)
		var s0 := (3.5 if thin else r.randf_range(5.0, 8.0)) * mk
		var mi := Fx.sprite("neb_puff", Color.BLACK, s0)
		main.add_child(mi)
		mi.global_position = brk
		mi.rotation.z = r.randf() * TAU
		var v := (rise * (3.0 if thin else r.randf_range(2.0, 3.5)) + Vector3(r.randf_range(-1, 1), r.randf_range(-0.5, 0.5),
			r.randf_range(-1, 1)) * (0.4 if thin else 0.8)) * mk
		(w.puffs as Array).append({"mi": mi, "t": 0.0, "life": 3.0 if thin else r.randf_range(6.0, 9.0), "v": v,
			"s0": s0, "s1": (12.0 if thin else r.randf_range(26.0, 38.0)) * mk, "a": 0.24 if thin else r.randf_range(0.5, 0.65)})
	w.spark_t = float(w.spark_t) - delta
	if float(w.spark_t) <= 0.0:
		var n := 3 if e.trap else r.randi_range(2, 5)
		w.spark_t = 1.5 if e.trap else r.randf_range(0.5, 3.2)
		var burst: Array = w.burst
		for j in n:
			burst.append(j * (0.09 if e.trap else r.randf_range(0.04, 0.12)))
		spark.emit(brk)
	var burst: Array = w.burst
	for j in range(burst.size() - 1, -1, -1):
		burst[j] = float(burst[j]) - delta
		if float(burst[j]) <= 0.0:
			burst.remove_at(j)
			_sparks(brk, out, mk, r)
			w.flick_k = 1.0
	w.flick_k = maxf(0.0, float(w.flick_k) - delta * 7.0)
	var flick: MeshInstance3D = w.flick
	flick.visible = float(w.flick_k) > 0.02
	if flick.visible:
		var fk := float(w.flick_k) * (0.6 + 0.4 * r.randf())
		(flick.material_override as StandardMaterial3D).albedo_color = Color(1.0, 0.65, 0.35) * 1.4 * fk
		flick.scale = Vector3.ONE * 16.0
	w.flash_t = float(w.flash_t) - delta
	if float(w.flash_t) <= 0.0:
		w.flash_t = r.randf_range(5.0, 13.0)
		var at := (w.root as Node3D).global_position + (brk - (w.root as Node3D).global_position) * 0.3
		Fx.burst(main, at, "flash", Color(1.0, 0.55, 0.25) * 1.3, 11.0 * mk, 0.35, 0.3, 1.0)
		Fx.burst(main, at, "glow", Color(1.0, 0.5, 0.2) * 0.8, 18.0 * mk, 0.5, 0.5, 1.2)
		flash.emit(at)


func _sparks(at: Vector3, out: Vector3, mk: float, r: RandomNumberGenerator) -> void:
	Fx.burst(main, at, "flash", Color(1.0, 0.8, 0.5) * 1.4, 3.5 * mk, 0.12, 0.4, 1.0)
	for i in 4:
		var s := Fx.sprite("glow", Color(1.0, 0.78, 0.45) * 2.0, 0.9 * mk)
		main.add_child(s)
		s.global_position = at
		var dir := (out + Vector3(r.randf_range(-1, 1), r.randf_range(-1, 1), r.randf_range(-1, 1)) * 0.8).normalized()
		var m := s.material_override as StandardMaterial3D
		var tw := s.create_tween()
		tw.set_parallel(true)
		var life := r.randf_range(0.3, 0.55)
		tw.tween_property(s, "global_position", at + dir * r.randf_range(4.0, 9.0) * mk, life).set_ease(Tween.EASE_OUT)
		tw.tween_property(s, "scale", Vector3.ONE * 0.15, life)
		tw.tween_property(m, "albedo_color", Color(0, 0, 0), life).set_ease(Tween.EASE_IN)
		tw.chain().tween_callback(s.queue_free)


## Smoke puffs: they drift off, grow and fade; lit warm grey (additive: a dark puff would not show over space).
func _step_puffs(w: Dictionary, delta: float) -> void:
	var puffs: Array = w.puffs
	for j in range(puffs.size() - 1, -1, -1):
		var p: Dictionary = puffs[j]
		var mi: MeshInstance3D = p.mi
		p.t = float(p.t) + delta
		var k := float(p.t) / float(p.life)
		if k >= 1.0 or not is_instance_valid(mi):
			if is_instance_valid(mi):
				mi.queue_free()
			puffs.remove_at(j)
			continue
		mi.global_position += (p.v as Vector3) * delta
		p.v = (p.v as Vector3) * (1.0 - 0.25 * delta)
		mi.scale = Vector3.ONE * lerpf(float(p.s0), float(p.s1), sqrt(k))
		var a := float(p.a) * smoothstep(0.0, 0.12, k) * (1.0 - k) * (1.0 - k)
		(mi.material_override as StandardMaterial3D).albedo_color = Color(0.78, 0.66, 0.56) * a
