class_name Galaxy
extends Node3D
## The Milky Way under the flight plane (the user, 2026-12-21: "the galaxy should be the milky way"), built the way
## Spore's galaxy view is (the user, 2026-12-20: "needs to be constructed like the spore galaxy"): many thousands of
## single stars in 3D. A barred spiral laid out in real light years (MW_ARMS: Scutum-Centaurus, Perseus,
## Sagittarius-Carina, Norma-Outer and the Orion Spur through the Sun, a bar 27 degrees off the Sun-centre line) and
## carried onto the map by Data.from_core, the same squeeze as the systems and destinations, so the core
## (Sagittarius A*) is the map's origin and things land in their real arms. A warm yellow-white bulge rising through
## the plane at the core, blue-white arms warming inward, pink star-forming knots, dust lanes dimming the stars along
## the arms' inner edges (and darkening the baked haze there). Arm stars are spread evenly along the arms as drawn,
## so the stretched neighbourhood of the Sun is as full as anywhere.
## Since "galaxy needs to be just below the movement plane and look more 3D" (the user, same day) the node's origin
## is the galaxy's TOP surface, just under the plane, and everything lies below it: a deep cloud of stars down to
## DEPTH_MAX, deeper toward the core, a bulge that swells downward, haze at three depths and nebula clumps of big
## faint puffs, so flying over it is flying just above the surface of a deep cloud of stars, with layered parallax.
##
## Cheap for phones and the web: two draw batches. Stars and nebula puffs are ONE MultiMesh of billboard quads with
## ONE material (one small baked glow texture, colour per instance; drawn by scripts/fx/wake.gdshader, so the ship
## leaves a wake in them: see stir()); the three haze layers are a second MultiMesh of
## flat quads with one material (one baked haze picture, strength per instance). Both additive, unlit, no depth
## write. Colour lives in data and textures (tools/bake_galaxy.gd bakes them), not shader maths. Seeded: the same
## galaxy every run.

const SEED := 20261220
const BULGE := 700.0 # the bulge's scale radius
const STARS_BULGE := 8000
const STARS_BAR := 6000
const BULGE_UP := 330.0 # how high the bulge rises above the galaxy's top at the middle (~300 above the flight plane)
const BULGE_SPREAD := 650.0 # how far out it keeps its height before tapering to the disc
const CORE_PUFFS := 30
const STARS_ARMS := 50000
const STARS_DISC := 15000
const CLUMPS := 40 # nebula clumps with volume...
const PUFFS := 10 # ...each this many big faint puffs at different depths
const DEPTH_MAX := 2200.0 # the deepest star below the top surface, as generated (before squash())
## Depth as drawn (the user, 2026-12-20: "the galaxy is still too low"): the generated depths are squashed so the
## bulk of the stars and the brightest haze lie within about 130 of the top (so within ~150 of the flight plane),
## with a faint tail below: squash(d) = SQUASH_BULK x (1 - e^(-d / SQUASH_SCALE)) + SQUASH_TAIL x d.
const SQUASH_BULK := 110.0
const SQUASH_SCALE := 350.0
const SQUASH_TAIL := 0.06
# haze layers: [depth below the top, turn (radians), scale, strength]. Turned a little each, so the arms seem to
# twist down through the disc and the layers never line up into one flat picture.
const HAZE_LAYERS := [[-40.0, 0.0, 1.0, 0.3], [-280.0, 0.05, 0.97, 0.4], [-750.0, 0.1, 0.93, 0.55]]
const GLOW_PATH := "res://assets/galaxy/star_glow.png" # loaded, not preloaded, so the bake tool can run before they exist
const HAZE_PATH := "res://assets/galaxy/haze.png"
# The galaxy from each layer (the user, 2026-12-22: "you moving down deeper into the galaxy"). The squashed cloud
# above is only ~240 deep, and the lower layer flies 375 under its top, so a second, deep population fills the slab
# round and below it at true depth (not squashed): stars, glowing clouds and two more haze sheets. It shows faintly
# from the middle layer and thickens as the ship dives (place()). Above the middle layer the galaxy rises only
# UP_GAP a layer (systems still move Data.LAYER_GAP), so from the upper layer it is big and close under the ship.
const DEEP_STARS := 16000
const DEEP_TOP := 120.0 # the deep stars' depth range below the top (true units)
const DEEP_BOTTOM := 1050.0
const DEEP_CLUMPS := 26 # glowing clouds in the deep: each DEEP_PUFFS big faint puffs
const DEEP_PUFFS := 8
# deep haze sheets: [depth below the top (true, not squashed), turn, scale, strength]
const DEEP_HAZE := [[-560.0, 0.15, 1.15, 0.42], [-880.0, 0.21, 1.35, 0.38]] # wider, so the lower layer sees less of their edge
const UP_GAP := 150.0 # how far the galaxy drops a layer above the middle one
const DEEP_AT_MID := 0.15 # the deep haze's share of its strength seen from the middle layer (1 on the lower layer)
const DEEP_STARS_AT_MID := 0.35 # the same for the deep stars
const UP_BOOST := 0.35 # the haze this much brighter from the upper layer
# the haze picture's square on the map: centred HAZE_MID toward the Sun from the core, HAZE_HALF each way (the
# squeezed Milky Way reaches ~6100 toward the Sun's side, ~3900 past the core and ~5000 to either side)
const HAZE_MID := 1210.0 # (1100 x the map scale 1.1, Data.GAL_CORE: the baked picture scales with the map)
const HAZE_HALF := 5610.0 # (5100 x 1.1)

var stars: MultiMeshInstance3D
var haze: MultiMeshInstance3D
var deep: MultiMeshInstance3D # the deep stars and clouds (see DEEP_STARS)
var _deep_mat: ShaderMaterial
var _bright := 1.0
var _lf := 0.0 # the layer the galaxy was last placed for (Main.layer_f)
## A highliner passage that changes layer (Gates._change_layer) flips Main.layer_f in one frame. Going down the
## galaxy lands where the portal showed it, but the top layer sits only UP_GAP over it (not LAYER_GAP), so there it
## would jump by the difference: instead it starts where the portal showed it and eases to its place, with its look,
## over EASE_TIME (Claude's pick, the coordinator's: hidden in the tube as far as it can be).
const EASE_TIME := 1.5
var _y_from := 0.0 # the height still to ease out, at the start
var _look_from := 0.0 # the layer look eased from
var _ease_t := 1.0 # 0..1 over EASE_TIME, 1 done
var pre := 0.0 # set by Gates while the ship is inside a tube that crosses layers (set_pre)
var ease_hold := false # the camera has still to cross after the ship (Gates): held where the mouth showed it until then
var _depth := 0.0
var _star_mat: ShaderMaterial
## The wake (the user, 2026-12-20: "The wake should be left in like the galaxy soup medium"): places the ship passed,
## each [x, z, time, strength]; the star shader parts the top of the cloud round them. Claude's numbers.
const TRAIL_MAX := 64
const TRAIL_STEP := 26.0 # a new place every this far...
const TRAIL_EVERY := 0.4 # ...or this long (s)
const TRAIL_LIFE := 12.0 # seconds before a place is forgotten (its stir has long settled by then)
const FOLD_SPEED := 320.0 # speed at which a place gets full strength (the starting ship folding)
var wake_strength := 1.0 # the dev panel's "fold wake strength"
var _trail: Array[Vector4] = []
var _clock := 0.0
var _last := Vector3.INF
var _last_t := 0.0
## The wake as the play camera sees it, coming off the ship (the user: "its just a glow on the bottom of the screen,
## should be coming off the ship"): a strip along the trail from just under the engines down into the soup, rebuilt
## each frame (scripts/fx/wake.gdshader, mode 2). Claude's numbers.
const RIBBON_LEN := 1300.0 # how far back along the path it reaches
const RIBBON_STEP := 12.0 # resampled every this far, so it bends smoothly
const RIBBON_SPREAD := 180.0 # the half-width opens fast behind the stern and levels off over about this far
const RIBBON_WIDE := 230.0 # toward this (wider than a true Kelvin V near the ship, so the V shows between the ship
                           # and the console on a phone)
const RIBBON_FADE := 5.5 # seconds for a stretch of it to fade to a third
const RIBBON_SINK := 140.0 # over this far behind, it sinks from under the ship (5 below) into the top of the soup
const RIBBON_LIFE := 22.0 # seconds a cross-section is kept (its light is under 2% by then)
const RIBBON_MAX := 200 # cross-sections kept at most
const RIBBON_INNER := 0.85 # in a turn the inner side reaches at most this share of the turn's radius (never folds)
const RIBBON_EASE := 0.4 # that limit eases in and out by at most this much across per unit along
const RIBBON_ROUND := 14.0 # and meets the half-width in a curve about this wide
const RIBBON_BLEND := 90.0 # the strength along the strip is softened over about this far
const RIBBON_TIP := 4.0 # the bow wave's rounded point: its half-width there (the crests meet in a curve this wide)
const FREE_REACH := 300.0 # how far a let-go bow wave runs on before it stops, at the end of a short fold
const FREE_SETTLE := 3.5 # and how many seconds it takes to settle; both grow up to 1.5x after a long fold (20 s)
const RELEASE_ON := 0.5 # a wake this strong counts as folding (strength: speed / FOLD_SPEED x wake_strength)
const RELEASE_OFF := 0.35 # and one that falls under this from folding is let go
const RIBBON_COLS := [-1.0, -0.86, -0.74, -0.37, 0.0, 0.37, 0.74, 0.86, 1.0] # across, share of the half-width
var _ribbon: MeshInstance3D
## A wake: the cross-sections it laid, oldest first, each laid once where its stern passed and never moved after
## (where on the plane, the heading then, when, the speed then and the strength), and its head. The ship's own wake
## (`_wave`), or a free one (`_free`) let go at the end of a fold (the user, 2026-12-22: "rather than stopping when
## you do the wave caused should continue and then settle"): its head runs on the way the ship was heading, slowing,
## and its strength settles to nothing, so the bow wave passes ahead of the braking ship, broadens and flattens.
class Wave:
	var p := PackedVector3Array()
	var d := PackedVector3Array()
	var t := PackedFloat32Array()
	var v := PackedFloat32Array()
	var w := PackedFloat32Array()
	var front_w := 0.0 # the live bow wave's strength, eased: it forms at the bow within a third of a second
	var hull := Vector3(2.0, 1.0, 4.0) # the ship's half extents (Main.ship_half) when it made this wave
	var fold_t := 0.0 # how long the ship folded while this was its wake
	var free := false
	var pos := Vector3.ZERO # a free wave's head: where the ship would be had it coasted on
	var dir := Vector3.FORWARD
	var speed := 0.0 # its speed when let go
	var w0 := 0.0 # and strength
	var age := 0.0 # seconds since let go
	var settle := 3.5 # seconds to settle
	var tau := 1.0 # its speed falls by e every this many seconds
	var fade := -1.0 # cleared quickly (a layer change, an orbit): seconds left of a short fade, or -1
	var gain := 1.0 # the whole wave's light, lowered by that fade
	var other := false # made by something other than the ship (a highliner): not counted in the ship's two free waves

	func add(q: Vector3, dd: Vector3, tt: float, vv: float, ww: float) -> void:
		p.append(q)
		d.append(dd)
		t.append(tt)
		v.append(vv)
		w.append(ww)

	func clear() -> void:
		p.clear()
		d.clear()
		t.clear()
		v.clear()
		w.clear()

	func drop_first() -> void:
		p.remove_at(0)
		d.remove_at(0)
		t.remove_at(0)
		v.remove_at(0)
		w.remove_at(0)

var _wave := Wave.new()
var _free: Array[Wave] = []
var _fast_speed := 0.0 # the ship's speed the last frame it was folding (a let-go wave starts at it)
var _stirred := -1 # the frame stir() last built the ribbon (else _process steps the free waves itself)
var _ribbon_mesh: ArrayMesh
var lens: WakeLens # the wake's lens over the finished picture (scripts/fx/wake_lens.gd)
var _ribbon_mat: ShaderMaterial
var _haze_mat: ShaderMaterial


# ---- the Milky Way (the user, 2026-12-21: "the galaxy should be the milky way"). Its arms are laid out in real
# light years about the galactic centre and carried onto the map by Data.from_core (the same squeeze as the systems
# and destinations), so every star and nebula lands in the arm it is really in. Axes as Data's: +y toward the Sun;
# an azimuth beta is measured from the Sun's direction the way the Galaxy turns (toward l 90), point =
# (-R sin beta, R cos beta). Arms are logarithmic spirals R = R0 x e^(-beta tan(pitch)), trailing. Numbers are
# rounded from Reid et al. 2019 and the usual four-arm picture (Claude's picks): two major arms (Scutum-Centaurus,
# Perseus) leave the ends of a central bar 27 degrees off the Sun-centre line, two minor ones (Sagittarius-Carina,
# Norma-Outer) between them, and the Orion Spur, a short arm segment, runs through the Sun.
const MW_PITCH := 12.0 # degrees
const MW_EDGE := 55000.0 # light years: the arms stop here
const MW_BAR_HALF := 14700.0 # the bar's half-length
const MW_BAR_ANGLE := 27.0 # degrees off the Sun-centre line, its near end on the l > 0 side
# [name, R0 at beta 0 (ly), first beta (degrees; the arm runs outward from there to MW_EDGE), last beta or -999,
#  share of the arm stars per unit of length as drawn, width (sigma, ly)]
const MW_ARMS := [
	["Scutum-Centaurus", 16000.0, 27.0, -999.0, 1.0, 1300.0],
	["Perseus", 31200.0, 207.0, -999.0, 1.0, 1300.0],
	["Sagittarius-Carina", 22300.0, 116.0, -999.0, 0.7, 1100.0],
	["Norma-Outer", 43500.0, 296.0, -999.0, 0.6, 1200.0],
	["Orion Spur", 26700.0, 38.0, -32.0, 0.55, 900.0],
]
static var _paths: Array = [] # per arm (and the bar): game points, running length, width, real radius, share
static var _arm_w := PackedFloat32Array() # each arm's pick weight: its length as drawn times its share
static var _arm_sum := 0.0


## The arms and the bar as paths on the map, built once from MW_ARMS through Data.from_core.
static func _make_paths() -> void:
	if not _paths.is_empty():
		return
	var tp := tan(deg_to_rad(MW_PITCH))
	var specs := []
	for a: Array in MW_ARMS:
		var pts: Array[Vector2] = []
		var b := deg_to_rad(float(a[2]))
		var last := deg_to_rad(float(a[3])) if float(a[3]) > -900.0 else -INF
		while b >= last:
			var r := float(a[1]) * exp(-b * tp)
			if r > MW_EDGE:
				break
			pts.append(Vector2(-r * sin(b), r * cos(b)))
			b -= deg_to_rad(0.5)
		specs.append([pts, float(a[4]), float(a[5])])
	# the bar: a straight line through the centre
	var bar: Array[Vector2] = []
	var axis := Vector2(-sin(deg_to_rad(MW_BAR_ANGLE)), cos(deg_to_rad(MW_BAR_ANGLE)))
	for k in 61:
		bar.append(axis * lerpf(-MW_BAR_HALF, MW_BAR_HALF, k / 60.0))
	specs.append([bar, 1.3, 2600.0])
	for sp: Array in specs:
		var real: Array[Vector2] = sp[0]
		var game := PackedVector2Array()
		var cum := PackedFloat32Array()
		var wide := PackedFloat32Array()
		var rr := PackedFloat32Array()
		var total := 0.0
		for k in real.size():
			var g3 := Data.from_core(real[k])
			var g := Vector2(g3.x, g3.z)
			if k > 0:
				var step := g.distance_to(game[k - 1])
				total += step
				# the width as drawn: the real width times how much the map stretches here
				wide.append(float(sp[2]) * step / maxf(real[k].distance_to(real[k - 1]), 1.0))
			else:
				wide.append(0.0)
			game.append(g)
			cum.append(total)
			rr.append(real[k].length())
		wide[0] = wide[1] if wide.size() > 1 else 0.0
		_paths.append({"pts": game, "cum": cum, "wide": wide, "R": rr, "share": float(sp[1]), "len": total})
	for k in _paths.size() - 1:
		_arm_w.append(float(_paths[k]["len"]) * float(_paths[k]["share"]))
		_arm_sum += _arm_w[k]


## A point near an arm (or the bar, when bar is true), spread evenly along the arms as drawn (the map stretches
## them near the Sun, so this keeps the stars as dense there as anywhere). Returns
## {"p": map place (x, z), "r": its distance from the core, "off": signed offset across the arm in widths
## (negative toward the core: the inner edge, where the dust lanes are), "R": real radius in light years}.
static func arm_sample(rng: RandomNumberGenerator, scatter: float, bar := false) -> Dictionary:
	var p := arm_fast(rng, scatter, bar)
	return {"p": p, "r": p.length(), "off": _s_off, "R": _s_real_r}


static var _s_off := 0.0 # arm_fast's other results (no Dictionary per star: 56,000 of them cost ~200 ms)
static var _s_real_r := 0.0


## arm_sample without the Dictionary: returns the map place; the offset and real radius are left in _s_off, _s_real_r.
static func arm_fast(rng: RandomNumberGenerator, scatter: float, bar := false) -> Vector2:
	_make_paths()
	var path: Dictionary
	if bar:
		path = _paths[_paths.size() - 1]
	else:
		var u := rng.randf() * _arm_sum
		path = _paths[0]
		for k in _paths.size() - 1:
			if u < _arm_w[k]:
				path = _paths[k]
				break
			u -= _arm_w[k]
	var cum: PackedFloat32Array = path["cum"]
	var pts: PackedVector2Array = path["pts"]
	var s := rng.randf() * float(path["len"])
	var i := clampi(cum.bsearch(s) - 1, 0, pts.size() - 2)
	var t := clampf((s - cum[i]) / maxf(cum[i + 1] - cum[i], 0.001), 0.0, 1.0)
	var p := pts[i].lerp(pts[i + 1], t)
	var along := (pts[i + 1] - pts[i]).normalized()
	var across := Vector2(-along.y, along.x)
	if across.dot(-p) < 0.0: # make "across" point toward the core
		across = -across
	var off := rng.randfn(0.0, 1.0)
	var w := float((path["wide"] as PackedFloat32Array)[i + 1]) * scatter
	p += across * (-off * w) + along * rng.randfn(0.0, 1.0) * w * 0.3
	_s_off = off
	_s_real_r = (path["R"] as PackedFloat32Array)[i]
	return p


## A point near an arm: (x, z) on the map plus its distance from the core in y. Shared with the haze bake.
static func arm_point(rng: RandomNumberGenerator, scatter: float) -> Vector3:
	var a := arm_sample(rng, scatter)
	var p: Vector2 = a["p"]
	return Vector3(p.x, float(a["r"]), p.y)


func build() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var count := STARS_BULGE + STARS_BAR + STARS_ARMS + STARS_DISC + CLUMPS * PUFFS + CORE_PUFFS
	var buf := PackedFloat32Array()
	buf.resize(count * 16) # 12 floats of transform + 4 of colour per star
	var i := 0
	# the core is Sagittarius A*, the map's origin (Data.from_core); the galaxy lies in map axes, not turned
	position.x = 0.0
	position.z = 0.0
	rotation = Vector3.ZERO
	var keep_clear := _clear_spots()
	for n in STARS_BULGE:
		# the bulge (the user, 2026-12-20: "The galaxy should bulge up into the center of the play area past the
		# plane"): a fat lens of old stars, BULGE_UP tall above the top at the middle, tapering to the thin disc by
		# ~1200 out; as deep below (squashed with the rest). Denser toward the middle.
		var r := BULGE * -log(1.0 - rng.randf() * 0.995) * 0.7
		var a := rng.randf() * TAU
		var hh := BULGE_UP * exp(-pow(r / BULGE_SPREAD, 2.0)) + 30.0
		var y := clampf(rng.randfn(0.0, 0.5), -1.0, 1.0) * hh
		var p := Vector3(cos(a) * r, y, sin(a) * r)
		if y > 0.0 and _near_spot(p, keep_clear):
			p.y = -y # nothing of the bulge stands up round a system's star (the imperial world sits ~750 out)
			y = p.y
		var size := _size(rng) * (1.1 if y > 0.0 else 0.9 * _depth_size(y))
		_put(buf, i, p, size, _warm(rng) * rng.randf_range(0.25, 0.6) * (1.0 if y > 0.0 else 0.35))
		i += 1
	for n in CORE_PUFFS:
		# the core's glow given volume: big faint warm puffs through the bulge, above and below the plane
		var r := absf(rng.randfn(0.0, 1.0)) * BULGE_SPREAD * 0.6
		var a := rng.randf() * TAU
		var hh := BULGE_UP * exp(-pow(r / BULGE_SPREAD, 2.0))
		var p := Vector3(cos(a) * r, rng.randf_range(-0.3, 0.8) * hh, sin(a) * r)
		if p.y > 0.0 and _near_spot(p, keep_clear):
			p.y = -p.y
		_put(buf, i, p, rng.randf_range(220.0, 480.0), _warm(rng) * rng.randf_range(0.06, 0.11))
		i += 1
	for n in STARS_BAR:
		# the bar: old yellow and orange stars along a fat line through the core, under the plane
		var q := arm_fast(rng, 1.0, true)
		var d := absf(rng.randfn(0.0, 1.0)) * 420.0
		_put(buf, i, Vector3(q.x, -d, q.y), _size(rng) * _depth_size(-d), _warm(rng) * rng.randf_range(0.3, 0.7))
		i += 1
	for n in STARS_ARMS:
		var q := arm_fast(rng, 1.0)
		var r := q.length()
		var real_r := _s_real_r
		var off := _s_off
		# deeper toward the core: a few hundred units at the arms' ends, ~400 more near the middle
		var d := absf(rng.randfn(0.0, 1.0)) * (90.0 + 380.0 * exp(-r / 1500.0))
		# arms are young and blue-white; warmer stars mix in toward the core
		var c := _warm(rng) if rng.randf() < 0.15 + 0.6 * exp(-real_r / 9000.0) else _young(rng)
		var k := rng.randf_range(0.3, 0.8)
		if off < -0.25 and off > -1.0: # the dust lane along the arm's inner edge: stars seen through it are dim
			k *= 0.22
		_put(buf, i, Vector3(q.x, -d, q.y), _size(rng) * _depth_size(-d), c * k)
		i += 1
	# the real distance from the centre over the haze square, on a coarse grid (the inverse map per star cost ~200 ms)
	var gn := 96
	var real_grid := PackedFloat32Array()
	real_grid.resize(gn * gn)
	for gy in gn:
		for gx in gn:
			var gp := Vector3(lerpf(-HAZE_HALF, HAZE_HALF, gx / (gn - 1.0)), 0.0, HAZE_MID + lerpf(-HAZE_HALF, HAZE_HALF, gy / (gn - 1.0)))
			real_grid[gy * gn + gx] = Data.to_core(gp).length()
	var placed := 0
	while placed < STARS_DISC:
		# a deep, thin cloud of old stars between and under the arms: even on the map, thinning with the real
		# distance from the centre (exponential disc, 12,000 ly)
		var p := Vector3(rng.randf_range(-HAZE_HALF, HAZE_HALF), 0.0, HAZE_MID + rng.randf_range(-HAZE_HALF, HAZE_HALF))
		var fx := (p.x + HAZE_HALF) / (HAZE_HALF * 2.0) * (gn - 1.0)
		var fz := (p.z - HAZE_MID + HAZE_HALF) / (HAZE_HALF * 2.0) * (gn - 1.0)
		var ix := mini(int(fx), gn - 2)
		var iz := mini(int(fz), gn - 2)
		var tx := fx - ix
		var tz := fz - iz
		var real_r := lerpf(lerpf(real_grid[iz * gn + ix], real_grid[iz * gn + ix + 1], tx),
			lerpf(real_grid[(iz + 1) * gn + ix], real_grid[(iz + 1) * gn + ix + 1], tx), tz)
		if real_r > MW_EDGE or rng.randf() > exp(-real_r / 12000.0) * 1.3:
			continue
		var r := Vector2(p.x, p.z).length()
		var d := pow(rng.randf(), 1.3) * (300.0 + 1300.0 * exp(-r / 1500.0))
		var c := _warm(rng) if rng.randf() < 0.6 else _young(rng)
		_put(buf, i, Vector3(p.x, -d, p.z), _size(rng) * 0.8 * _depth_size(-d), c * rng.randf_range(0.25, 0.6))
		i += 1
		placed += 1
	# star-forming knots along the arms: pink and red glowing gas (H II regions) with a few blue reflection clouds,
	# a few big soft puffs each through a few hundred units of depth
	var tints := [Color(1.0, 0.35, 0.6), Color(1.0, 0.3, 0.45), Color(0.95, 0.4, 0.75), Color(0.4, 0.55, 1.0), Color(0.6, 0.35, 0.95)]
	for n in CLUMPS:
		var at := arm_point(rng, 0.5)
		var depth := rng.randf_range(220.0, 800.0)
		var tint: Color = tints[rng.randi() % tints.size()]
		for m in PUFFS:
			var off := Vector3(rng.randfn(0.0, 1.0) * 160.0, rng.randfn(0.0, 1.0) * 120.0, rng.randfn(0.0, 1.0) * 160.0)
			var p := Vector3(at.x, -depth, at.z) + off
			p.y = minf(p.y, -200.0)
			# never wider than its depth, so no puff swamps the view from just above
			var size := minf(rng.randf_range(160.0, 380.0), squash(-p.y) * 1.2 + 30.0)
			_put(buf, i, p, size, tint * rng.randf_range(0.03, 0.06))
			i += 1

	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true # set before instance_count (GOTCHAS: colour is black otherwise)
	mm.mesh = quad
	mm.instance_count = count
	mm.buffer = buf
	# the stars' own shader: billboards like the StandardMaterial they were, plus the wake (scripts/fx/wake.gdshader)
	_star_mat = ShaderMaterial.new()
	_star_mat.shader = load("res://scripts/fx/wake.gdshader")
	_star_mat.set_shader_parameter("tex", load(GLOW_PATH))
	_star_mat.render_priority = -10
	stars = MultiMeshInstance3D.new()
	stars.multimesh = mm
	stars.material_override = _star_mat
	stars.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(stars)

	_ribbon_mat = ShaderMaterial.new()
	_ribbon_mat.shader = _star_mat.shader
	_ribbon_mat.set_shader_parameter("mode", 2)
	_ribbon_mat.set_shader_parameter("tex", Models.CLOUD_DETAIL) # the clouds' wisps, already loaded: the medium's filaments the wake bends
	_ribbon_mat.set_shader_parameter("ribbon_spread", RIBBON_SPREAD)
	_ribbon_mat.set_shader_parameter("ribbon_wide", RIBBON_WIDE)
	_ribbon_mat.set_shader_parameter("ribbon_base", RIBBON_TIP)
	_ribbon_mat.render_priority = 1
	_ribbon_mesh = ArrayMesh.new()
	_ribbon = MeshInstance3D.new()
	_ribbon.mesh = _ribbon_mesh
	_ribbon.top_level = true # laid in the world, not in the turned galaxy
	_ribbon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ribbon)
	_ribbon.global_transform = Transform3D.IDENTITY
	# the lens: the same mesh drawn as a slope picture, then the finished picture shifted by it (WakeLens)
	lens = WakeLens.new()
	add_child(lens)
	lens.setup(self, _ribbon_mesh, RIBBON_TIP, RIBBON_SPREAD, RIBBON_WIDE)

	# the haze: one flat picture drawn at three depths in one batch
	var hm := MultiMesh.new()
	hm.transform_format = MultiMesh.TRANSFORM_3D
	hm.use_colors = true
	hm.mesh = _two_sided_plane(HAZE_HALF * 2.0) # seen from below too (the lower layer flies under the top sheets)
	hm.instance_count = HAZE_LAYERS.size() + DEEP_HAZE.size()
	for k in HAZE_LAYERS.size() + DEEP_HAZE.size():
		var deep_sheet := k >= HAZE_LAYERS.size()
		var l: Array = DEEP_HAZE[k - HAZE_LAYERS.size()] if deep_sheet else HAZE_LAYERS[k]
		# each layer turned and scaled a little about the core, so the arms seem to twist down through the disc
		var b := Basis(Vector3.UP, float(l[1])).scaled(Vector3.ONE * float(l[2]))
		var hy := float(l[0]) if deep_sheet else -squash(-float(l[0]))
		var t := Transform3D(b, b * Vector3(0, 0, HAZE_MID) + Vector3(0, hy, 0))
		hm.set_instance_transform(k, t)
		var s: float = l[3]
		hm.set_instance_color(k, Color(s, s, s))
	_haze_mat = ShaderMaterial.new() # the same shader as the stars, in its haze mode (the wake thins and lights it)
	_haze_mat.shader = _star_mat.shader
	_haze_mat.set_shader_parameter("tex", load(HAZE_PATH))
	_haze_mat.set_shader_parameter("mode", 1)
	_haze_mat.set_shader_parameter("haze_size", HAZE_HALF * 2.0) # the plane's side, to turn the wake's push into a picture shift
	_haze_mat.render_priority = -11 # under the stars
	haze = MultiMeshInstance3D.new()
	haze.multimesh = hm
	haze.material_override = _haze_mat
	haze.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(haze)
	_build_deep(rng)
	_layer_look()


## bright: 0 is gone, 1 as baked. The haze gets the same.
func set_bright(bright: float) -> void:
	_bright = bright
	_star_mat.set_shader_parameter("bright", bright)
	_haze_mat.set_shader_parameter("bright", bright)
	_layer_look()


## Where the galaxy sits for the layer flown (lf: Main.layer_f, eased through a switch) with its top depth below the
## middle layer's plane: down a whole Data.LAYER_GAP a layer below the middle one (the lower layer is inside it), up
## only UP_GAP a layer above it. Also sets the top for the shader and the layer's look. Main calls it every frame of a
## switch.
func place(lf: float, depth: float) -> void:
	_lf = lf
	_depth = depth
	position.y = _layer_y(lf, depth) + _y_from * (1.0 - smoothstep(0.0, 1.0, _ease_t)) + pre
	set_top()
	_layer_look()


## The galaxy's height for layer lf (its top this far from the flight plane, minus depth).
func _layer_y(lf: float, depth: float) -> float:
	return -depth - (lf * Data.LAYER_GAP if lf < 0.0 else lf * UP_GAP)


## A passage through a highliner has just moved the world from layer lf_before to the layer now placed: start the
## galaxy where it was seen through the mouth (its height then, less the drawn height of the far end) and ease.
func ease_layer(lf_before: float) -> void:
	var seen := _layer_y(lf_before, _depth) + pre - (_lf - lf_before) * Data.LAYER_GAP
	pre = 0.0
	_y_from = seen - _layer_y(_lf, _depth)
	_look_from = lf_before
	_ease_t = 0.0 if absf(_y_from) > 0.5 or absf(_lf - lf_before) > 0.01 else 1.0
	place(_lf, _depth)


## The galaxy's height for layer l (its top, as placed when l is flown).
func layer_height(l: int) -> float:
	return _layer_y(float(l), _depth)


## Gates, each frame: how far to hold the galaxy off its place (inside a tube that crosses layers, so the view through
## the mouth is right by the plane).
func set_pre(v: float) -> void:
	if not is_equal_approx(v, pre):
		pre = v
		place(_lf, _depth)


## The look by layer, eased with lf: the deep haze and stars grow from faint (middle layer) to full (lower layer);
## the haze brightens toward the upper layer.
func _layer_look() -> void:
	if haze == null:
		return
	var lf := lerpf(_look_from, _lf, smoothstep(0.0, 1.0, _ease_t))
	var down := smoothstep(0.0, 1.0, clampf(-lf, 0.0, 1.0))
	var up := smoothstep(0.0, 1.0, clampf(lf, 0.0, 1.0))
	for k in HAZE_LAYERS.size() + DEEP_HAZE.size():
		var s: float
		if k < HAZE_LAYERS.size():
			s = float(HAZE_LAYERS[k][3]) * (1.0 + UP_BOOST * up)
		else:
			s = float(DEEP_HAZE[k - HAZE_LAYERS.size()][3]) * lerpf(DEEP_AT_MID, 1.0, down)
		haze.multimesh.set_instance_color(k, Color(s, s, s))
	if _deep_mat != null:
		_deep_mat.set_shader_parameter("bright", _bright * lerpf(DEEP_STARS_AT_MID, 1.0, down))


## A flat square facing up AND down (both windings), so the haze shows from either side with the shared culling.
func _two_sided_plane(size: float) -> ArrayMesh:
	var pm := PlaneMesh.new()
	pm.size = Vector2.ONE * size
	var a := pm.get_mesh_arrays()
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var both := idx.duplicate()
	for t in range(0, idx.size(), 3):
		both.append(idx[t])
		both.append(idx[t + 2])
		both.append(idx[t + 1])
	a[Mesh.ARRAY_INDEX] = both
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m


## The deep population (see DEEP_STARS): stars along the arms and between them, and glowing clouds, at true depth
## from DEEP_TOP to DEEP_BOTTOM, a third MultiMesh with its own material of the same shader (no new program). Its
## near fade covers every star (top_y far below), so nothing blots the lens as the ship flies through them.
func _build_deep(rng: RandomNumberGenerator) -> void:
	var count := DEEP_STARS + DEEP_CLUMPS * DEEP_PUFFS
	var buf := PackedFloat32Array()
	buf.resize(count * 16)
	var i := 0
	for n in DEEP_STARS:
		var q := arm_fast(rng, 1.6) if rng.randf() < 0.65 else Vector2(rng.randf_range(-HAZE_HALF, HAZE_HALF), HAZE_MID + rng.randf_range(-HAZE_HALF, HAZE_HALF))
		if q.length() > HAZE_HALF * 1.1:
			q = arm_fast(rng, 1.6)
		var d := lerpf(DEEP_TOP, DEEP_BOTTOM, pow(rng.randf(), 0.8))
		var c := _warm(rng) if rng.randf() < 0.45 else _young(rng)
		_put(buf, i, Vector3(q.x, -d, q.y), _size(rng) * 1.05, c * rng.randf_range(0.35, 0.8), true)
		i += 1
	var tints := [Color(1.0, 0.35, 0.6), Color(0.45, 0.55, 1.0), Color(0.6, 0.35, 0.95), Color(0.35, 0.75, 0.9)]
	for n in DEEP_CLUMPS:
		var at := arm_point(rng, 0.6)
		var depth := rng.randf_range(300.0, 950.0)
		var tint: Color = tints[rng.randi() % tints.size()]
		for m in DEEP_PUFFS:
			var p := Vector3(at.x, -depth, at.z) + Vector3(rng.randfn(0.0, 1.0) * 200.0, rng.randfn(0.0, 1.0) * 110.0, rng.randfn(0.0, 1.0) * 200.0)
			p.y = minf(p.y, -DEEP_TOP)
			_put(buf, i, p, rng.randf_range(200.0, 420.0), tint * rng.randf_range(0.035, 0.06), true)
			i += 1
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = quad
	mm.instance_count = count
	mm.buffer = buf
	_deep_mat = ShaderMaterial.new()
	_deep_mat.shader = _star_mat.shader
	_deep_mat.set_shader_parameter("tex", load(GLOW_PATH))
	_deep_mat.set_shader_parameter("top_y", -100000.0)
	_deep_mat.render_priority = -10
	deep = MultiMeshInstance3D.new()
	deep.multimesh = mm
	deep.material_override = _deep_mat
	deep.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(deep)


## Called every frame with the ship: leaves a place in the trail as it moves and hands the trail to the stars.
## Faster is stronger: folding parts the soup, ordinary flight barely ripples it.
func stir(pos: Vector3, speed: float, delta: float, fwd := Vector3.ZERO) -> void:
	if _star_mat == null:
		return
	_clock += delta
	var moved := pos.distance_to(_last) if _last != Vector3.INF else INF
	if speed > 4.0 and (moved > TRAIL_STEP or _clock - _last_t > TRAIL_EVERY):
		var w := clampf(speed / FOLD_SPEED, 0.0, 1.5) * wake_strength
		if moved != INF and moved > TRAIL_STEP * 1.5 and moved < speed * 0.25: # not across a jump (a dock, a tow)
			# fast: fill the gap so the lane has no holes
			var n := mini(int(moved / TRAIL_STEP), 6)
			for k in range(1, n):
				var q := _last.lerp(pos, float(k) / n)
				_trail.append(Vector4(q.x, q.z, lerpf(_last_t, _clock, float(k) / n), w))
		_trail.append(Vector4(pos.x, pos.z, _clock, w))
		_last = pos
		_last_t = _clock
	while _trail.size() > TRAIL_MAX or (_trail.size() > 0 and _clock - _trail[0].z > TRAIL_LIFE):
		_trail.pop_front()
	var live := PackedVector4Array()
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	var oldest := 0.0
	for t in _trail:
		if t.w <= 0.001:
			continue
		var age := _clock - t.z
		live.append(Vector4(t.x, t.y, age, t.w))
		lo = Vector2(minf(lo.x, t.x), minf(lo.y, t.y))
		hi = Vector2(maxf(hi.x, t.x), maxf(hi.y, t.y))
		oldest = maxf(oldest, age)
	var now_w := clampf(speed / FOLD_SPEED, 0.0, 1.5) * wake_strength
	var mn := get_parent()
	if mn != null and mn.has_method("ship_half"):
		_wave.hull = mn.call("ship_half")
	if now_w >= RELEASE_ON:
		_fast_speed = speed
		_wave.fold_t += delta
	elif _wave.front_w >= RELEASE_ON and now_w < RELEASE_OFF and _wave.p.size() > 0:
		_let_go(pos, fwd) # the fold ended (lever, spice, arrival, a stop): the bow wave runs on by itself
	_wave.front_w = move_toward(_wave.front_w, now_w, delta * (3.0 if now_w > _wave.front_w else 1.2))
	_lay_ribbon(_wave, pos, fwd, speed, delta, now_w)
	_step_free(delta)
	_build_ribbons(pos, fwd)
	_stirred = Engine.get_process_frames()
	for m in [_star_mat, _haze_mat]:
		m.set_shader_parameter("trail_count", live.size())
	if live.is_empty():
		return
	live.resize(TRAIL_MAX)
	var reach := minf(140.0 * oldest, 140.0 * 4.0) + 120.0 # the widest ring still worth stirring for (wave_speed 140)
	for m in [_star_mat, _haze_mat]:
		m.set_shader_parameter("trail", live)
		m.set_shader_parameter("box", Vector4(lo.x - reach, lo.y - reach, hi.x + reach, hi.y + reach))
		m.set_shader_parameter("top_y", global_position.y)


## The ribbon's cross-sections (the user, 2026-12-22, of the wake on an iPhone: "glitchy zig zags"). Each is laid once,
## every RIBBON_STEP along the stern's path, and then stays where it was left, as foam does: it only widens and fades
## with its age. Between frames (one every 16 units at 20 fps, 50 in a hitch) the path is filled along the curve the
## ship flew (Hermite from its heading at both ends), and each section lies square to the ship's own heading there,
## not to a difference of sampled places, so a turn reads as a smooth fan. (What it replaced: a strip rebuilt every
## frame from the stern back along the 26-unit trail, its width by distance behind the ship, so in a turn the whole V
## swung with the ship and its inner side, wider than the turn's radius, folded back over itself into saw teeth.)
func _lay_ribbon(wk: Wave, pos: Vector3, fwd: Vector3, speed: float, delta: float, w: float) -> void:
	var p := Vector3(pos.x, 0.0, pos.z)
	var d := Vector3(fwd.x, 0.0, fwd.z)
	if d.length() < 0.01:
		d = wk.d[wk.d.size() - 1] if wk.d.size() > 0 else Vector3.FORWARD
	d = d.normalized()
	p -= d * wk.hull.z # the stern
	var n := wk.p.size()
	if n == 0:
		wk.add(p, d, _clock, speed, w)
	else:
		var a := wk.p[n - 1]
		var moved := a.distance_to(p)
		if moved > maxf(200.0, speed * delta * 3.0 + 60.0): # a jump (a dock, a tow, a gate): start again here
			wk.clear()
			wk.add(p, d, _clock, speed, w)
		elif moved >= RIBBON_STEP:
			var da := wk.d[n - 1]
			var ta := wk.t[n - 1]
			var va := wk.v[n - 1]
			var wa := wk.w[n - 1]
			var steps := mini(ceili(moved / RIBBON_STEP), 16)
			var turn := da.signed_angle_to(d, Vector3.UP)
			for k in range(1, steps + 1):
				var u := float(k) / steps
				# Hermite between the last section and the stern, tangents the headings: the arc the ship flew
				var h00 := 2.0 * u * u * u - 3.0 * u * u + 1.0
				var h10 := u * u * u - 2.0 * u * u + u
				var h01 := -2.0 * u * u * u + 3.0 * u * u
				var h11 := u * u * u - u * u
				var q := a * h00 + da * moved * h10 + p * h01 + d * moved * h11
				wk.add(q, da.rotated(Vector3.UP, turn * u), lerpf(ta, _clock, u), lerpf(va, speed, u), lerpf(wa, w, u))
	while wk.p.size() > RIBBON_MAX or (wk.t.size() > 0 and _clock - wk.t[0] > RIBBON_LIFE):
		wk.drop_first()


## The ribbon as drawn this frame: the live stern, then the laid sections newest first. A section's "back" (UV.y, the
## shader's distance behind) is how far the ship had gone since laying it at the speed it was laid at, so the V opens
## where it was left, the same shape as before on a straight run. Its sides reach the half-width for that, except on the
## inside of a turn, where they stop at RIBBON_INNER of the turn's radius (sections there are rays from the turn's
## middle: past it the inner edge would run backward), and UV.x says how far across that is, so the shader's crests
## and churn keep their places and the inner arm is only cut short.
## Every live wake into the one ribbon mesh (one surface, one draw): the ship's own, then the free ones settling.
## A free wave that draws nothing any more is dropped.
func _build_ribbons(pos: Vector3, fwd: Vector3) -> void:
	_ribbon_mesh.clear_surfaces()
	_ribbon_mat.set_shader_parameter("ribbon_strength", 1.0)
	var parts: Array = []
	var own := _wave_arrays(_wave, pos, fwd, _wave.front_w)
	if not own.is_empty():
		parts.append(own)
	for id in _driven:
		var dw: Wave = _driven[id]
		var da := _wave_arrays(dw, dw.pos, dw.dir, dw.front_w)
		if not da.is_empty():
			parts.append(da)
	var keep: Array[Wave] = []
	for f in _free:
		var a := _wave_arrays(f, f.pos, f.dir, f.front_w)
		if not a.is_empty():
			parts.append(a)
		if (not a.is_empty() or f.age < f.settle) and f.fade != 0.0:
			keep.append(f)
	_free = keep
	if parts.is_empty():
		_ribbon.hide()
		return
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var idx := PackedInt32Array()
	for a in parts:
		var base := verts.size()
		verts.append_array(a[0])
		uvs.append_array(a[1])
		colors.append_array(a[2])
		var ix: PackedInt32Array = a[3]
		for q in ix.size():
			ix[q] += base
		idx.append_array(ix)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = idx
	_ribbon_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_ribbon_mesh.surface_set_material(0, _ribbon_mat)
	_ribbon.show()


## The fold has ended: the ship's wake, bow wave and all, is let go as it is this instant (same place, shape and
## strength, so nothing jumps) and runs on by itself; the ship starts a new, quiet one. At most two free waves: a
## third lets the oldest fade out quickly.
func _let_go(pos: Vector3, fwd: Vector3) -> void:
	var f := _wave
	var d := Vector3(fwd.x, 0.0, fwd.z)
	f.dir = d.normalized() if d.length() > 0.01 else (f.d[f.d.size() - 1] if f.d.size() > 0 else Vector3.FORWARD)
	f.pos = Vector3(pos.x, 0.0, pos.z)
	f.speed = maxf(_fast_speed, 1.0)
	f.w0 = f.front_w
	var long := clampf(f.fold_t / 20.0, 0.0, 1.0)
	f.settle = FREE_SETTLE * lerpf(1.0, 1.5, long)
	f.tau = FREE_REACH * lerpf(1.0, 1.5, long) / f.speed
	f.free = true
	f.age = 0.0
	_free.append(f)
	var mine: Array[Wave] = []
	for o in _free:
		if not o.other:
			mine.append(o)
	if mine.size() > 2:
		mine[0].fade = minf(mine[0].fade, 0.4) if mine[0].fade >= 0.0 else 0.4
		if mine.size() > 3:
			_free.erase(mine[0])
	_wave = Wave.new()
	_wave.hull = f.hull


## The free waves run on: each head slows (its speed falls by e every tau, so it stops after FREE_REACH-ish), keeps
## laying its wake behind it, and its strength settles to nothing over its settle time with no step at the end.
func _step_free(delta: float) -> void:
	for f in _free:
		f.age += delta
		var sp := f.speed * exp(-f.age / f.tau)
		f.pos += f.dir * sp * delta
		var u := f.age / f.settle
		var k := f.w0 * (1.0 - smoothstep(0.0, 1.0, u)) # (no slope at either end: nothing steps)
		if f.fade >= 0.0:
			f.fade = maxf(f.fade - delta, 0.0)
			f.gain = f.fade / 0.4
		f.front_w = k
		_lay_ribbon(f, f.pos, f.dir, sp, delta, k)


## Bow waves of other things (a highliner leaving or arriving, Gates._bow), in the same mesh and lens as the ship's
## (the user's wake-lens style): the caller drives one by its id each frame while the thing moves (its centre, heading,
## speed, strength 0..1 and half extents), then lets it go (wake_let_go), and it runs on and settles like the ship's
## does at the end of a fold. Claude's.
var _driven := {}


func wake_drive(id: int, pos: Vector3, dir: Vector3, speed: float, w: float, half: Vector3, delta: float) -> void:
	if _ribbon_mesh == null:
		return
	var f: Wave = _driven.get(id)
	if f == null:
		f = Wave.new()
		f.other = true
		_driven[id] = f
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	f.hull = half
	f.pos = Vector3(pos.x, 0.0, pos.z)
	f.dir = d
	f.speed = maxf(speed, f.speed * 0.9)
	f.front_w = move_toward(f.front_w, w, delta * 3.0)
	_lay_ribbon(f, f.pos, d, speed, delta, f.front_w)


## Lets a driven bow wave go: it runs on at least at run_on (so a wave whose maker stopped still rolls past it) and
## settles over settle seconds.
func wake_let_go(id: int, run_on := 0.0, settle := FREE_SETTLE) -> void:
	var f: Wave = _driven.get(id)
	if f == null:
		return
	_driven.erase(id)
	if f.p.is_empty():
		return
	f.free = true
	f.speed = maxf(maxf(f.speed, run_on), 1.0)
	f.w0 = f.front_w
	f.settle = settle
	f.tau = FREE_REACH / f.speed
	f.age = 0.0
	_free.append(f)


## Docked, over a planet, in a layer switch (no stir): free waves still settle (and fade) on their own. They hold
## still while the game holds (an encounter box, the chart), like everything else. (If stir ran last frame it runs
## this one too, whichever of the two is processed first.)
func _process(delta: float) -> void:
	if _ease_t < 1.0 and not ease_hold:
		_ease_t = minf(_ease_t + delta / EASE_TIME, 1.0)
		place(_lf, _depth)
	if _ribbon_mesh == null or (_free.is_empty() and _driven.is_empty()) or _stirred >= Engine.get_process_frames() - 1:
		return
	var mn := get_parent()
	if mn != null and "state" in mn and (mn.state == Main.S.POPUP or mn.state == Main.S.MAP):
		return
	_clock += delta
	_step_free(delta)
	_build_ribbons(_wave.p[_wave.p.size() - 1] if _wave.p.size() > 0 else Vector3.ZERO, Vector3.FORWARD)


func _wave_arrays(wk: Wave, pos: Vector3, fwd: Vector3, now_w: float) -> Array:
	var m := wk.p.size()
	if m < 1:
		return []
	var d0 := Vector3(fwd.x, 0.0, fwd.z)
	d0 = d0.normalized() if d0.length() > 0.01 else wk.d[m - 1]
	# the bow wave: the live front, carried with the ship, from its point a little ahead of the nose back to the stern
	# (sections closer together at the point, where it curves most), then the laid sections
	var stern := Vector3(pos.x, 0.0, pos.z) - d0 * wk.hull.z
	var bow := _bow_reach(wk.hull)
	# a let-go wave broadens as it settles: its point rounds out and its whole V opens a little
	var grow := 90.0 * smoothstep(0.0, 1.0, wk.age / wk.settle) if wk.free else 0.0
	var pts: Array[Vector3] = []
	var dirs: Array[Vector3] = []
	var back: Array[float] = []
	var alpha: Array[float] = []
	for f in [0.0, 0.04, 0.12, 0.25, 0.45, 0.7, 1.0]:
		pts.append(stern + d0 * bow * (1.0 - f))
		dirs.append(d0)
		back.append(bow * f + grow)
		alpha.append(wk.gain * _ribbon_alpha(now_w, 0.0))
	var fr := pts.size() - 1 # the stern's index
	var total := 0.0
	for k in range(m - 1, -1, -1):
		var seg := wk.p[k].distance_to(pts[pts.size() - 1])
		if seg < 0.5 and k == m - 1:
			continue # the stern is right on the newest section
		total += seg
		if total > RIBBON_LEN:
			break
		var age := _clock - wk.t[k]
		pts.append(wk.p[k])
		dirs.append(wk.d[k])
		back.append(maxf(bow + grow + maxf(age * wk.v[k], total), back[back.size() - 1])) # never less than the way behind (speeding up)
		alpha.append(wk.gain * _ribbon_alpha(wk.w[k], age))
	var n := pts.size()
	if n < fr + 2 or total < RIBBON_STEP:
		return []
	# where the strength changes in a few units (the ship slowing at a drop-out, speeding up at a start), dim the bright
	# side toward the change over about RIBBON_BLEND (a blurred copy, kept only where it is lower), so the folded V
	# dissolves at its ends instead of a straight cut, and never lends its light to the narrow slow stretch beside it
	var soft := alpha.duplicate()
	for k in range(1, n):
		soft[k] = lerpf(soft[k], soft[k - 1], exp(-pts[k].distance_to(pts[k - 1]) / RIBBON_BLEND))
	for k in range(n - 2, -1, -1):
		soft[k] = lerpf(soft[k], soft[k + 1], exp(-pts[k].distance_to(pts[k + 1]) / RIBBON_BLEND))
	for k in n:
		alpha[k] = minf(alpha[k], soft[k])
	var any := false
	for v in alpha:
		any = any or v > 0.01
	if not any:
		return []
	# how far each side may reach: the half-width, or short of the middle of the turn on the inside
	var sides: Array[Vector3] = []
	var lim_plus: Array[float] = []
	var lim_minus: Array[float] = []
	for k in n:
		sides.append(Vector3(-dirs[k].z, 0.0, dirs[k].x))
		lim_plus.append(INF)
		lim_minus.append(INF)
	# (the live stern and the newest section can be under a unit apart: their bend is not a turn, so it is skipped and
	# the stern takes the newest section's limits below; it pinched one side to a sliver right behind the ship)
	for k in n - 1:
		var seg := maxf(pts[k].distance_to(pts[k + 1]), 0.001)
		if k <= fr and seg < RIBBON_STEP * 0.75:
			continue
		# k is newer than k + 1: the heading's swing toward +side per unit along is the bend toward +side
		var c := (dirs[k] - dirs[k + 1]).dot(sides[k + 1]) / seg
		if absf(c) < 0.00001:
			continue
		var r := RIBBON_INNER / absf(c)
		if c > 0.0:
			lim_plus[k] = minf(lim_plus[k], r)
			lim_plus[k + 1] = minf(lim_plus[k + 1], r)
		else:
			lim_minus[k] = minf(lim_minus[k], r)
			lim_minus[k + 1] = minf(lim_minus[k + 1], r)
	for k in range(fr, -1, -1): # the front takes the stern's limits (it is straight)
		lim_plus[k] = minf(lim_plus[k], lim_plus[k + 1])
		lim_minus[k] = minf(lim_minus[k], lim_minus[k + 1])
	# ease the limits in and out along the strip (at most RIBBON_EASE across per unit along), so the inner edge bends
	# into a turn instead of stepping in where the turn starts
	for lim in [lim_plus, lim_minus]:
		for k in range(1, n):
			lim[k] = _soft_min(lim[k], lim[k - 1] + RIBBON_EASE * pts[k].distance_to(pts[k - 1]))
		for k in range(n - 2, -1, -1):
			lim[k] = _soft_min(lim[k], lim[k + 1] + RIBBON_EASE * pts[k].distance_to(pts[k + 1]))
	var top := global_position.y
	# columns across each section at the shader's lines (edges, crests at 0.74, the churn down the middle), so a fanned
	# quad in a turn can't bend those lines at its diagonal (one quad from edge to edge drew them as zig zags there)
	var cols := RIBBON_COLS.size()
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	verts.resize(n * cols)
	uvs.resize(n * cols)
	colors.resize(n * cols)
	for k in n:
		# just under the ship at the stern, sinking into the soup behind
		var at := pts[k]
		at.y = lerpf(pos.y - 5.0, top - 8.0, smoothstep(0.0, RIBBON_SINK, back[k]))
		var hw := _ribbon_half(back[k])
		var a := _soft_min(hw, lim_minus[k])
		var b := _soft_min(hw, lim_plus[k])
		for j in cols:
			var f: float = RIBBON_COLS[j]
			var across := maxf(f * hw, -a) if f < 0.0 else minf(f * hw, b)
			verts[k * cols + j] = at + sides[k] * across
			uvs[k * cols + j] = Vector2(0.5 + 0.5 * across / hw, back[k])
			# red: how far in from the nearer of the two sides as they really end (a turn can cut one short), for the shader
			# to fade the edges; from the nearer, so a side cut short dims the middle too and both halves fade together
			var inn := minf(across + a, b - across)
			# green and blue: the across direction in the world (the shader's lens shifts the medium that way)
			colors[k * cols + j] = Color(clampf(inn / (0.3 * hw + 2.0), 0.0, 1.0), 0.5 + 0.5 * sides[k].x, 0.5 + 0.5 * sides[k].z, alpha[k])
	# one winding, seen from above (the play camera always is; the wake settles before an orbit): clockwise as seen
	var idx := PackedInt32Array()
	idx.resize((n - 1) * (cols - 1) * 6)
	var i := 0
	for k in n - 1:
		for j in cols - 1:
			var a0 := k * cols + j
			var b0 := a0 + cols
			idx[i] = a0
			idx[i + 1] = a0 + 1
			idx[i + 2] = b0 + 1
			idx[i + 3] = a0
			idx[i + 4] = b0 + 1
			idx[i + 5] = b0
			i += 6
	return [verts, uvs, colors, idx]


## The lesser of a and b, rounded where they meet (never more than either), so the inner edge has no corner there.
func _soft_min(a: float, b: float) -> float:
	if b == INF:
		return a
	if a == INF:
		return b
	var lo := minf(a, b)
	return lo - RIBBON_ROUND * log(1.0 + exp(-absf(a - b) / RIBBON_ROUND))


## The ribbon's half-width at a distance behind the bow wave's point (wake_field.gdshaderinc sums the same): rounded
## at the point (RIBBON_TIP), then opening fast and levelling off.
func _ribbon_half(back: float) -> float:
	var g := RIBBON_WIDE * (1.0 - exp(-back / RIBBON_SPREAD))
	return sqrt(RIBBON_TIP * RIBBON_TIP + g * g)


## How far ahead of the stern the bow wave's point is: a little past the nose, and far enough that the crests (at
## 0.74 of the half-width) pass clear of the hull's widest point beside its middle, for any hull.
func _bow_reach(hull: Vector3) -> float:
	var need := (hull.x * 1.15 + 2.0) / 0.74
	var g := sqrt(maxf(need * need - RIBBON_TIP * RIBBON_TIP, 0.0))
	var at_mid := -RIBBON_SPREAD * log(maxf(1.0 - g / RIBBON_WIDE, 0.05))
	var margin := maxf(0.5 * hull.z + 4.0, at_mid - hull.z)
	return 2.0 * hull.z + margin


## How bright a stretch of ribbon is: strong only when folding (a strength near 1), fading with its age.
func _ribbon_alpha(w: float, age: float) -> float:
	return pow(clampf(w, 0.0, 1.5), 1.5) * exp(-age / RIBBON_FADE)


## Forget the trail (a new run, a dock).
func calm() -> void:
	# (what is drawn fades out over 0.4 s rather than cutting: the ship's wake is let go where it is and fades with
	# the free ones, which carry on settling even while nothing stirs)
	if _wave.p.size() > 0:
		var f := _wave
		f.free = true
		f.dir = f.d[f.d.size() - 1]
		f.pos = f.p[f.p.size() - 1] + f.dir * f.hull.z # (its head: the stern is drawn hull.z behind it)
		f.speed = 0.0
		f.tau = 1.0
		f.w0 = f.front_w
		_free.append(f)
	for id in _driven.keys():
		wake_let_go(id)
	for f in _free:
		f.fade = minf(f.fade, 0.4) if f.fade >= 0.0 else 0.4
	var hull := _wave.hull
	_wave = Wave.new()
	_wave.hull = hull
	_trail.clear()
	_last = Vector3.INF
	if _star_mat != null:
		_star_mat.set_shader_parameter("trail_count", 0)
		_haze_mat.set_shader_parameter("trail_count", 0)


func _additive(tex: Texture2D) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.albedo_texture = tex
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	m.disable_fog = true
	m.disable_receive_shadows = true
	m.render_priority = -10 # behind every other see-through thing
	return m


## System stars the bulge keeps clear of above the plane (its stars there are flipped below it): the middle layer's
## only (the galaxy is built once; the other layers are drawn LAYER_GAP up or down, as points), within CLEAR_SPOT.
## Corith sits 587 from the core, so a wider clearing cut into the bulge.
const CLEAR_SPOT := 300.0


func _clear_spots() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for s in Data.SYSTEMS.size():
		if Data.system_layer(s) == 0:
			out.append(Data.system_pos(s))
	return out


func _near_spot(p: Vector3, spots: Array[Vector3]) -> bool:
	for c in spots:
		if Vector2(p.x - c.x, p.z - c.z).length() < CLEAR_SPOT:
			return true
	return false


## Mostly small stars, a few big bright ones.
func _size(rng: RandomNumberGenerator) -> float:
	return 6.0 + 26.0 * pow(rng.randf(), 6.0)


## Stars near the top are fine dust (they are seen from close by), deeper ones full size.
## A generated depth (>= 0) as drawn: see SQUASH_BULK.
static func squash(d: float) -> float:
	d = clampf(d, 0.0, DEPTH_MAX)
	return SQUASH_BULK * (1.0 - exp(-d / SQUASH_SCALE)) + SQUASH_TAIL * d


func _depth_size(y: float) -> float:
	return clampf(0.12 + squash(-y) / 200.0, 0.12, 0.9) # sized by depth as drawn: the squashed cloud is closer


func _young(rng: RandomNumberGenerator) -> Color:
	var u := rng.randf()
	if u < 0.55:
		return Color(0.62, 0.76, 1.0) # blue-white
	if u < 0.85:
		return Color(0.92, 0.94, 1.0) # white
	return Color(1.0, 0.92, 0.7) # yellow


func _warm(rng: RandomNumberGenerator) -> Color:
	var u := rng.randf()
	if u < 0.35:
		return Color(1.0, 0.93, 0.75) # yellow-white
	if u < 0.65:
		return Color(1.0, 0.8, 0.5) # yellow
	if u < 0.88:
		return Color(1.0, 0.6, 0.35) # orange
	return Color(1.0, 0.42, 0.32) # red


func _put(buf: PackedFloat32Array, i: int, p: Vector3, s: float, c: Color, raw := false) -> void:
	var o := i * 16
	buf[o] = s
	buf[o + 1] = 0.0
	buf[o + 2] = 0.0
	buf[o + 3] = p.x
	buf[o + 4] = 0.0
	buf[o + 5] = s
	buf[o + 6] = 0.0
	buf[o + 7] = p.y if p.y > 0.0 or raw else -squash(-p.y) # the bulge above the top (and the deep) are not squashed
	buf[o + 8] = 0.0
	buf[o + 9] = 0.0
	buf[o + 10] = s
	buf[o + 11] = p.z
	buf[o + 12] = c.r
	buf[o + 13] = c.g
	buf[o + 14] = c.b
	buf[o + 15] = 1.0


## Tell the star and haze materials where the galaxy's top is now (Main calls it whenever it moves the node, as in a
## layer switch): the near fade and the stir only act on stars above that top, and stir() sets it only while stirring.
func set_top() -> void:
	for m in [_star_mat, _haze_mat]:
		if m != null:
			m.set_shader_parameter("top_y", global_position.y)
