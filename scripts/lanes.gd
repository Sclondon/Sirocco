class_name Lanes
extends Node3D
## The lived-in galaxy, after Freelancer (the user, 2026-12-21: "There needs to be traffic along trade routes, fleets,
## satellite starion outposts etc like Freelancer"). Everything is generated from Data at start, so it follows the map:
##   - Routes (polylines, bent round stars): each system's capital to its other markets; capital to capital between
##     neighbouring systems (the trade lanes); capital out through a Wheel gate and on from the partner; a patrol loop
##     round each capital.
##   - Groups stream along them: lone traders, freighter convoys with two escorts, house patrols of three in
##     formation. A group is one place on its route; its ships are slots round it.
##   - Far off, every ship is one light in its engine colour (one MultiMesh per colour, the system points' material:
##     no new shader); only the few nearest the player are full models with glows (pooled), and only they hail you
##     (traders, the old trader card) or fight (patrols chase pirate bands near you, so you can watch or join).
##   - Spice convoys (2026-12-21, spice is fuel): two spice freighters under three escorts of the spice world's house,
##     from each of the three spice worlds out along the trade lanes and gates to the capitals. Pirate bands favour
##     them (Traffic waits off their way ahead: spice_ahead); their escorts, like any convoy's, shoot pirates in reach.
##     AI ships burn no spice: no fuel is simulated for them (the coordinator's brief).
##   - Outposts: a station by each capital (dock there for the capital's market) and on each lane, satellites (relays,
##     beacons, survey probes) round systems and gate mouths. Placeholders until the concept models land: a model at
##     assets/models/outposts/<kind>.glb replaces the placeholder of that kind by name.
## Numbers, kinds, colours and placement are Claude's picks (2026-12-21); house engine colours from DESIGN.md's houses.

const MAX_NEAR := 16 # at most this many full models (the nearest; FarSize says how big each is drawn)
const CAP_EASE := 60.0 # past the cap's cut a model shrinks out over this many metres, its speck standing in
const ENTRY_RUN := 160.0 # a ship ending at a planet starts down this far out from its surface (true metres)
const ENTRY_LAT := 1.0 # going down it curves this far (radians) up over the face the chase camera sees from above
const ENTRY_LAND := 0.8 # share of the way from the run's top to the planet's centre where it is on the ground
const PORTAL_ONLY := 1 << 18 # render layer 19: seen by the gate portal's camera only (Main's camera leaves it out)
const SPLIT := 1300.0 # beyond this from the camera a group is drawn as one light (a convoy as one bigger one)
# going round what is solid (the user, 2026-12-22: "ships shouldint just fly straight through planets and stations etc"):
# routes are bent once round planets, moons, suns, stations and gates (Solids.all_on), the bends rounded, and groups
# keep to the right of their way so the two directions pass; overtakers swing out (all Claude's picks)
const LANE_PAD := 70.0 # a route keeps this clear of anything solid: a convoy's half width, the side it keeps to, room
const KEEP_RIGHT := 30.0 # groups fly this far to the right of their route
const PASS_WIDE := 50.0 # an overtaking group swings out this much further
const FILLET := 320.0 # bends are rounded to about this radius (less where the room is short)
const MOUTH_RUN := 70.0 # a bend before a gate mouth ends this far outside it, so ships enter the tube along its axis
const TRADER_COL := Color(1.0, 0.75, 0.35)
const FREIGHT_COL := Color(1.0, 0.9, 0.72)
const SPICE_COL := Color(1.0, 0.5, 0.18) # spice freighters' engines (and a spice convoy's one far light)
const FREIGHT_MODEL := "monolith_cruiser"
const NAVY_MODEL := "twin_hull_gunship"
const OUTPOST_MODEL := {"station": "station", "waystation": "station", "relay": "relay", "beacon": "beacon",
	"survey": "survey"}
# Sizes are target radii (half the widest side across), so a rebuilt model drops in at the right size: each model is
# scaled to fit when loaded (_fit). The user, 2026-12-22: "the space stations also need to be smaller"; a capital
# station was 79 (bigger than its planet, radius 48-72). Now a quarter of a planet's radius (30 m across: under the
# Barge carrier's 35 m height, twice the Drifter carrier's 15 m length).
const STATION_R := 15.0 # capital stations: their rim on the plane (push), docking reaches 70 past it
const WAY_K := 0.75     # waystations: a smaller single wheel (rim 11.25)
# half widths. Small beside the ship riding an orbit (the Drifter carrier drawn ~7.8 long there; the user, 2026-12-23:
# "The satellites and surverours etc need to be much smaller"): the survey probe's body ~1.6 across (3.9 to its
# antenna tip, a fifth of the ship), the relay 2 m across (3.3 to its dish), the beacon a 4.3 m spindle. They always
# sit at orbit height, the ship's own orbit stage (FlightScale 1), so these are their sizes beside it there; past
# the orbit the ship is drawn twice as long and they look half as big against it, as ships landing do. Far off the
# glint (sat_glint) carries them. Were relay 3, beacon 1.2, survey 4 (a little over the ship in orbit).
const SAT_R := {"relay": 1.0, "beacon": 0.35, "survey": 0.8}
const SAT_SCALE := 2.5 # retired, unused (the old satellites were drawn at this scale)
# each house's engine glow (DESIGN.md, "Houses"), by the system it holds
const HOUSE_GLOW := {
	"Vael": Color(0.55, 1.0, 0.95), "Ossuren": Color(1.0, 0.85, 0.45), "Aurelline": Color(1.0, 0.75, 0.3),
	"Karst": Color(1.0, 0.25, 0.1), "Verdane": Color(0.55, 1.0, 0.5), "Sable": Color(0.6, 0.4, 1.0),
	"Rhime": Color(0.75, 0.9, 1.0), "Solenne": Color(1.0, 1.0, 0.95), "Rusk": Color(1.0, 0.5, 0.15),
	"Lirr": Color(1.0, 0.36, 0.12), "Nacre": Color(1.0, 0.6, 0.7), "Astrel": Color(0.4, 0.4, 1.0),
	"Corith": Color(1.0, 0.88, 0.55),
}
const THRONE := "Corith" # the one house outside the four factions that keeps warships, at home only
const THRONE_COL := Color(0.85, 0.9, 1.0) # its fleet's light: pale silver, apart from the four sides' colours
## Warships' hulls are multiplied this far toward their side's hue (the coordinator, 2026-12-23: "a multiply on the
## shared material, 20 to 30 percent"): one copy of each of the design's materials per colour, cached (_tinted).
const HULL_TINT := 0.28
## A side's lights where its card metal will not do as a glow: Karst's maroon (0.78, 0.3, 0.33) read as rose beside the
## pirates' red, and a crimson (0.86, 0.12, 0.3) read hot pink: its engines, banners and far lights are a deep dark red with
## no blue, darker and redder than the pirates' orange, its engine core the same red brightened, not white (a white
## core washes red to pink; the coordinator, 2026-12-23).
const FLEET_LIGHT := {"Karst": Color(0.7, 0.06, 0.08)}
## Faction patrols toward the player follow run.patrol_mood(f) (afd3's reputation steps): "help" go after the pirates
## fighting you (as before), "ignore" leave your fights alone, "stop" close in and inspect you (Main.meet_patrol),
## "attack" turn on you: their warships become hostile ships for the fight (turn_hostile) and the group is hidden
## until it is out of sight. Each group stops or attacks you once a run; meetings share Traffic's pause (may_stop).
## An inspection is signalled from CALL_REACH: the patrol leaves its route and closes in at PURSUE_SPEED (over the
## carriers' cruise, so only a fold or fast engines get away); within STOP_REACH the box opens. Outrun past GONE it
## counts as a refusal. At most one inspection every INSPECT_DAYS in a side's space, INSPECT_SEAT near its seat (the
## group is from it), INSPECT_CONTRA with contraband aboard (the coordinator, 2026-12-23: rivals start "Cold", so
## this must not nag). A call held CALL_GIVE_UP seconds (you sat in orbit or in a fight) is dropped without blame.
const CALL_REACH := 420.0
const STOP_REACH := 220.0
const PURSUE_SPEED := 62.0
const INSPECT_DAYS := 7.0
const INSPECT_SEAT := 3.0
const INSPECT_CONTRA := 2.0
const CALL_GIVE_UP := 40.0
const ATTACK_REACH := 320.0
var _inspected := -1000.0 # the day of the last inspection call
var skirmish: Skirmish # holder against rival in a contested system, near the player (scripts/skirmish.gd)
var piracy: Piracy # shooting any ship, shields, cards taken by force (scripts/piracy.gd)
var tow: CardTow # the hands hauled behind traders and the player (scripts/card_tow.gd)
const PATROL_HP := 45.0 # a warship turned on you (a pirate has 30)
const BANNER_K := 0.45 # a banner light's size against the warship's widest (was 0.3; "half as big again")

# outposts shrink with the ship's distance like planets do, only harder (the user, 2026-12-22: "the space stations
# should not be big from far away"): true size within outpost_near of the rim, outpost_min beyond outpost_far, the
# size between growing by the same ratio for every unit flown (so it reads as flying up to it, not inflating), and a
# capital's station held under outpost_cap x its planet's drawn radius far off, that hold let go between
# outpost_cap_from and outpost_cap_to from the rim
var outpost_near := 120.0
var outpost_far := 1200.0
var outpost_min := 0.15
var outpost_cap := 0.5
var outpost_cap_from := 500.0
var outpost_cap_to := 1100.0
# satellites circle the planets (the user, 2026-12-22: "satellites should be orbiting the planets"): this far over
# the orbit catch (so they never cross the ship's orbit), a turn every SAT_PERIOD seconds or so
const SAT_PERIOD := Vector2(80.0, 150.0)
var sat_clear := 12.0
# half of each planet's satellites fly a low band, under the orbit camera and over the ship's held height, so they pass
# through the view while you ride (the coordinator, 2026-12-22: they "must be noticeable near a planet and
# recognisable in orbit"); they step aside from the ship (sat_dodge, drawn) if it climbs into them
const SAT_LOW := Vector2(9.0, 15.0) # over the ground
const SAT_LOW_PERIOD := Vector2(40.0, 70.0)
var sat_dodge := 12.0
var sat_glint := 0.035 # far off a satellite is a small light: its width as a share of its distance from the camera

var main: Main
var density := 1.0 # groups per route, times this (set before build)
var routes: Array[Dictionary] = [] # {pts, cum, len, kind, sys, link_end, link_start, loop}
var groups: Array[Dictionary] = [] # {kind, route, d, dir, speed, members: [{model, col, slot, node}], hailed, chase, free}
var outposts: Array[Dictionary] = [] # {node, pos, sys, kind, market, base, spin}
var rng := RandomNumberGenerator.new()
var _ends := {} # place key -> [[route, at_end], ...]
var _buckets := {} # colour key -> {mm, mi}
var _pool := {} # model|colour -> Array[Node3D]
var _tints := {} # material instance id|colour -> its tinted copy (warship hulls)
var _house_mats := {} # house -> its outposts' one material
var _near_count := 0
var _reach := 1.0 # how far specks show, times FarSize's (longer at fold speed)
var _cut := 0.0 # the cap's cut, eased
var _fire_t := 0.0
var _frame := 0
var _reslot := false # a group re-dressed: its ships' lights move to their new colours' buffers



func build() -> void:
	rng.seed = 2112
	skirmish = Skirmish.new()
	skirmish.main = main
	add_child(skirmish)
	piracy = Piracy.new()
	piracy.main = main
	piracy.lanes = self
	add_child(piracy)
	tow = CardTow.new()
	tow.lanes = self
	tow.main = main
	add_child(tow)
	tow.setup()
	_build_routes()
	_build_groups()
	_build_outposts()
	_bend_routes()
	_mark_traders()
	_place_members()
	_slot_lights()
	if main.cam != null:
		main.cam.set_cull_mask_value(19, false) # (PORTAL_ONLY)


# ---------------------------------------------------------------- routes

func _capital(s: int) -> int:
	var first := -1
	for i in Data.PLANETS.size():
		if Data.planet_system(i) != s or not _market(i):
			continue
		if bool(Data.PLANETS[i].get("capital", false)):
			return i
		if first < 0:
			first = i
	return first


func _market(i: int) -> bool:
	return bool(Data.PLANETS[i].get("market", true))


func _key(p: Vector3) -> String:
	return "%d,%d" % [roundi(p.x), roundi(p.z)]


## a to b, bent out round any star near the way. A bend goes only where it is clear of every keep-out (further
## out, or round the other side), and a star whose keep-out holds an end (a port close to its sun) is kept out only
## to just inside that end, so it converges (a bend inside another keep-out used to bend again and again). The
## 24-point cap stays as a safety net.
func _detour(a: Vector3, b: Vector3) -> Array[Vector3]:
	var stars: Array = [] # [centre, keep-out radius]
	for s in Data.SYSTEMS.size():
		var c := Data.system_pos(s)
		var r := Data.star_radius(s) * maxf(main.star_big, 1.0) + 70.0
		r = minf(r, minf(c.distance_to(a), c.distance_to(b)) * 0.9) # (an end inside it: keep out only to just inside the end)
		stars.append([c, r])
	var pts: Array[Vector3] = [a, b]
	for pass_n in 2:
		var k := 0
		while k < pts.size() - 1:
			if pts.size() > 24: # (a safety net: it converges now, see above)
				break
			var p0 := pts[k]
			var p1 := pts[k + 1]
			var bent := false
			for st in stars:
				var c: Vector3 = st[0]
				var r: float = st[1]
				var ab := p1 - p0
				var t := clampf((c - p0).dot(ab) / maxf(ab.length_squared(), 0.01), 0.0, 1.0)
				if t <= 0.02 or t >= 0.98:
					continue
				var q := p0 + ab * t
				if q.distance_to(c) < r:
					var out := q - c
					if out.length() < 1.0:
						out = Vector3(-ab.z, 0.0, ab.x)
					var bend := _clear_bend(c, out.normalized(), r, stars)
					if bend == Vector3.INF:
						continue # (nowhere clear to bend: leave this segment as it is)
					pts.insert(k + 1, bend)
					bent = true
					break
			if not bent:
				k += 1
	return pts


## A bend point round the star at c (keep-out r), on the side `out` if it is clear of every keep-out, else further
## out or round the other side; INF if none is clear.
func _clear_bend(c: Vector3, out: Vector3, r: float, stars: Array) -> Vector3:
	for dir in [out, -out]:
		for m in [1.2, 1.6, 2.2]:
			var p: Vector3 = c + dir * r * m
			var clear := true
			for st in stars:
				if p.distance_to(st[0]) < float(st[1]) * 1.05:
					clear = false
					break
			if clear:
				return p
	return Vector3.INF


func _add_route(pts: Array[Vector3], kind: String, sys: int, loop := false) -> int:
	var cum := PackedFloat32Array([0.0])
	for k in range(1, pts.size()):
		cum.append(cum[k - 1] + pts[k - 1].distance_to(pts[k]))
	var i := routes.size()
	routes.append({"pts": pts, "cum": cum, "len": cum[cum.size() - 1], "kind": kind, "sys": sys, "loop": loop,
		"link_end": -1, "link_start": -1})
	if not loop:
		for e in [[pts[0], false], [pts[pts.size() - 1], true]]:
			var key := _key(e[0])
			if not _ends.has(key):
				_ends[key] = []
			_ends[key].append([i, e[1]])
	return i


func _build_routes() -> void:
	var caps: Array[int] = []
	for s in Data.SYSTEMS.size():
		caps.append(_capital(s))
	for s in Data.SYSTEMS.size():
		var cap := caps[s]
		if cap < 0:
			continue
		var cp := Data.planet_pos(cap)
		# the capital to each other market of its system
		for i in Data.PLANETS.size():
			if i != cap and Data.planet_system(i) == s and _market(i):
				_add_route(_detour(cp, Data.planet_pos(i)), "local", s)
		# a patrol loop round the capital
		var loop: Array[Vector3] = []
		var lr := Data.planet_radius(cap) + 170.0
		for k in 25:
			var a := TAU * k / 24.0
			loop.append(cp + Vector3(cos(a), 0.0, sin(a)) * lr)
		_add_route(loop, "loop", s, true)
	# each spice world to its system's capital (the spice convoys' way out to the lanes)
	for w in Data.spice_worlds():
		var ws := Data.planet_system(w)
		if caps[ws] >= 0 and caps[ws] != w:
			_add_route(_detour(Data.planet_pos(w), Data.planet_pos(caps[ws])), "spice", ws)
	# the trade lanes: each capital to its two nearest systems' capitals
	var done := {}
	for s in Data.SYSTEMS.size():
		if caps[s] < 0:
			continue
		var near: Array = []
		for o in Data.SYSTEMS.size():
			if o != s and caps[o] >= 0:
				near.append([Data.system_pos(s).distance_to(Data.system_pos(o)), o])
		near.sort_custom(func(x, y): return x[0] < y[0])
		for n in mini(2, near.size()):
			var o: int = near[n][1]
			var key := "%d-%d" % [mini(s, o), maxi(s, o)]
			if done.has(key):
				continue
			done[key] = true
			_add_route(_detour(Data.planet_pos(caps[s]), Data.planet_pos(caps[o])), "lane", s)
	# (no routes out through the Wheel gates since 2026-12-23: the six highliners move, and lane traffic must not
	# depend on them; the user: "There should only ever be 6, and they should move around the map")


func _nearest_system(p: Vector3) -> int:
	var best := -1
	var bd := INF
	for s in Data.SYSTEMS.size():
		var d := p.distance_to(Data.system_pos(s))
		if d < bd:
			bd = d
			best = s
	return best


## [place, way along] at distance d along route r.
func _at(r: Dictionary, d: float) -> Array:
	var pts: Array[Vector3] = r["pts"]
	var cum: PackedFloat32Array = r["cum"]
	d = clampf(d, 0.0, r["len"])
	var k := cum.bsearch(d) - 1
	k = clampi(k, 0, pts.size() - 2)
	var seg := maxf(cum[k + 1] - cum[k], 0.001)
	var u := (d - cum[k]) / seg
	var dirv := (pts[k + 1] - pts[k]) / seg
	return [pts[k].lerp(pts[k + 1], u), dirv]


## The nearest point on any lane to p: [distance, direction, point] (Traffic puts pirate bands on lane edges).
## in_system: the ways inside a system count too (local and spice routes; pirate country such as Sable).
func nearest(p: Vector3, in_system := false) -> Array:
	var best := [INF, Vector3.FORWARD, p]
	for r in routes:
		if r["kind"] != "lane" and not (in_system and r["kind"] in ["local", "spice"]):
			continue
		var pts: Array[Vector3] = r["pts"]
		for k in pts.size() - 1:
			var ab := pts[k + 1] - pts[k]
			var t := clampf((p - pts[k]).dot(ab) / maxf(ab.length_squared(), 0.01), 0.0, 1.0)
			var q := pts[k] + ab * t
			var d := p.distance_to(q)
			if d < best[0]:
				best = [d, ab.normalized(), q]
	return best


# ---------------------------------------------------------------- the traders' own legs

## The route a group flies: its own leg (a lane trader between two ports) or a lane.
func _rt(g: Dictionary) -> Dictionary:
	return g["leg"] if g.has("leg") else routes[g["route"]]


## The first LaneTraders.COUNT plain trader groups are the run's traders (run.traders.list, matched by index: afd3's
## rules); the rest stay plain lights that never hail.
func _mark_traders() -> void:
	var n := 0
	for g in groups:
		if g["duty"] == "trader" and n < LaneTraders.COUNT:
			g["lt"] = n
			n += 1


## Places lane trader g from its data: between ports at and to, (day - left) / (eta - left) of the way along its own
## leg (the straight way bent round solids like a lane, so it lifts off and lands like lane ships), hidden while in
## port. Its hand is the tow's. False when there is no data (it then flies its lane as before).
var _legs_left := 1000 # (all of them at the start of a run)


func _lane_trader(g: Dictionary) -> bool:
	if main.run == null or main.run.traders == null or int(g["lt"]) >= main.run.traders.list.size():
		return false
	var t: Dictionary = main.run.traders.list[int(g["lt"])]
	g["hand"] = t.hand
	g["side"] = int(t.side)
	if g.get("struck", false): # (you fired on it: it flies as Piracy's ship until you are well away)
		g["away"] = true
		return true
	var a := int(t.at)
	var b := int(t.to)
	var span := float(t.eta) - float(t.left)
	var u := clampf((main.run.day - float(t.left)) / span, 0.0, 1.0) if span > 0.001 else 1.0
	if a == b or u >= 1.0:
		g["away"] = true
		return true
	var key := Vector3(a, b, float(t.left))
	if g.get("leg_key", Vector3.INF) != key:
		if _legs_left <= 0: # (a day begins with a dozen new legs: two a frame, the rest wait in port a moment)
			g["away"] = true
			g["leg_wait"] = true
			return true
		_legs_left -= 1
		g["leg"] = _leg_route(a, b)
		g["leg_key"] = key
		g["met"] = false # (a new trip: it may hail again)
	var waited: bool = g.get("leg_wait", false) # (it was only waiting its turn above: not late)
	if waited:
		g.erase("leg_wait")
	if not waited and g.get("away", false) and g["near"] and float(g["members"][0].get("dock", 1.0)) > 0.0 and u > 0.08:
		return true # (became due in view: wait for the next leg rather than appear mid-way)
	g["away"] = false
	g["dir"] = 1.0
	g["d"] = u * float(g["leg"]["len"])
	return true


## A leg's route from port a to port b: straight, bent round every solid between (not its two planets) like the lanes.
func _leg_route(a: int, b: int) -> Dictionary:
	var pa := Data.planet_pos(a)
	var pb := Data.planet_pos(b)
	var pts: Array[Vector3] = [pa, pb]
	var keep: Array = []
	for sd in Solids.all(main):
		var ca := Solids.on_seg(sd[0], sd[1], pa)
		var cb := Solids.on_seg(sd[0], sd[1], pb)
		if ca.distance_to(pa) < 1.0 or cb.distance_to(pb) < 1.0:
			continue
		var rr: float = minf(float(sd[2]) + LANE_PAD, minf(ca.distance_to(pa), cb.distance_to(pb)) * 0.9)
		if (_seg_seg(pa, pb, sd[0], sd[1])[3] as float) < rr + 400.0:
			keep.append([sd[0], sd[1], rr])
	if not keep.is_empty():
		pts = _round(_bend(pts, keep, false), keep, false)
	var cum := PackedFloat32Array([0.0])
	for k in range(1, pts.size()):
		cum.append(cum[k - 1] + pts[k - 1].distance_to(pts[k]))
	return {"pts": pts, "cum": cum, "len": cum[cum.size() - 1], "kind": "leg", "sys": -1, "loop": false,
		"link_end": -1, "link_start": -1}


## The traders' day: cards sold sink into the port (seen only near it), a lost trader's group is hidden till its
## replacement sets out. Buys need nothing here: the new cards are in the hand it lifts off with.
func _trader_events() -> void:
	if main.run == null or main.run.traders == null:
		return
	for e: Dictionary in main.run.traders.take_events():
		var p := int(e.get("port", -1))
		var cards: Array = e.get("cards", [])
		if p < 0 or cards.is_empty() or tow == null:
			continue
		if String(e.kind) == "sell":
			tow.sink(cards, p)

# ---------------------------------------------------------------- groups

func _build_groups() -> void:
	for ri in routes.size():
		var r: Dictionary = routes[ri]
		var n := 0
		match r["kind"]:
			"lane":
				n = 3
			"local":
				n = 1
			"gate":
				n = 1
			"loop":
				n = 1
		n = roundi(n * density)
		for k in n:
			var kind := "trader"
			if r["kind"] == "loop":
				kind = "patrol"
			elif r["kind"] == "lane":
				kind = ["trader", "convoy", "patrol"][k % 3]
			elif r["kind"] == "gate":
				kind = "convoy" if rng.randf() < 0.5 else "trader"
			_add_group(kind, ri, rng.randf() * float(r["len"]))
		if r["kind"] == "local" and rng.randf() < 0.5 * density:
			_add_group("trader", ri, rng.randf() * float(r["len"]))
	_spice_convoys()


## Two spice convoys from each spice world, setting out on the ways that leave it (its spice route, or the lanes
## and gates when it is the capital), some way along already.
func _spice_convoys() -> void:
	for w in Data.spice_worlds():
		var opts: Array = []
		for o in _ends.get(_key(Data.planet_pos(w)), []):
			if routes[o[0]]["kind"] in ["spice", "lane", "gate"]:
				opts.append(o)
		for k in maxi(1, roundi(2 * density)):
			if opts.is_empty():
				break
			var o: Array = opts[k % opts.size()]
			var r: Dictionary = routes[o[0]]
			var along := rng.randf_range(0.1, 0.7) * float(r["len"])
			_add_group("spice", o[0], float(r["len"]) - along if o[1] else along, Data.planet_system(w))
			groups[groups.size() - 1]["dir"] = -1.0 if o[1] else 1.0


## Who keeps warships for system s (the four factions, the user, 2026-12-23; Data.FACTIONS): [colour, designs with
## the lead first, faction], or [] where nobody does (Sol and unclaimed space: plain traders and pirates there).
## A faction's fleet flies its three houses' own ship designs, the lead the design of the house whose system it is
## from, so all twelve stay in use; engines, banner lights and scanner marks in the faction's colour. Corith (the
## throne) flies its own at home. Read live (Data.system_faction): a system that changes hands sends out its new
## side's ships from their next trip (_redress), and ships already flying finish theirs in the old colours.
func fleet_for(s: int) -> Array:
	var f := Data.system_faction(s) if s >= 0 else -1
	if f >= 0:
		var fr: Dictionary = Data.FACTIONS[f]
		var lead := Data.system_name(s)
		var designs: Array = [Data.navy_model(lead)]
		for n in fr["systems"]:
			if String(n) != lead:
				designs.append(Data.navy_model(String(n)))
		return [FLEET_LIGHT.get(fr["name"], fr["col"]) as Color, designs, f]
	if s >= 0 and Data.imperial_system(s): # (the Emperor's: Sol and Corith, in Corith's design and his pale colours)
		return [Data.EMPEROR_ROW.col as Color, [Data.navy_model(THRONE)], -1]
	return []


## Warship i of a fleet (fleet_for): its design and colour; with no fleet, a hired gunship in a trader's colours.
func _warship(fleet: Array, i: int, slot: Vector2) -> Dictionary:
	if fleet.is_empty():
		return {"model": NAVY_MODEL, "col": TRADER_COL, "slot": slot}
	var designs: Array = fleet[1]
	return {"model": designs[i % designs.size()], "col": fleet[0], "slot": slot, "banner": true}


## A group's ships for its kind and its home system's fleet: [kind, members, speed]. A patrol from where nobody keeps
## warships stands down as a lone trader (its "duty" stays patrol, so it is a patrol again if a faction takes its home).
func _crew(duty: String, home: int, salt: int) -> Array:
	var fleet := fleet_for(home)
	var kind := duty
	var members: Array = []
	var speed := 34.0
	if duty == "patrol" and fleet.is_empty():
		kind = "trader"
	match kind:
		"trader":
			members.append({"model": Data.TRADER_MODELS[salt % Data.TRADER_MODELS.size()], "col": TRADER_COL, "slot": Vector2.ZERO})
		"convoy":
			speed = 26.0
			for j in 3:
				members.append({"model": FREIGHT_MODEL, "col": FREIGHT_COL, "slot": Vector2(0.0, j * 34.0)})
			members.append(_warship(fleet, 0, Vector2(-22.0, 10.0)))
			members.append(_warship(fleet, 1 + salt % 2, Vector2(22.0, 58.0)))
		"spice":
			speed = 24.0
			for j in 2:
				members.append({"model": FREIGHT_MODEL, "col": SPICE_COL, "slot": Vector2(0.0, j * 34.0)})
			members.append(_warship(fleet, 0, Vector2(0.0, -26.0)))
			members.append(_warship(fleet, 1, Vector2(-22.0, 20.0)))
			members.append(_warship(fleet, 2, Vector2(22.0, 46.0)))
		"patrol":
			speed = 42.0
			members.append(_warship(fleet, 0, Vector2.ZERO))
			members.append(_warship(fleet, 1, Vector2(-16.0, 14.0)))
			members.append(_warship(fleet, 2, Vector2(16.0, 14.0)))
	for m in members:
		m["node"] = null
		m["pos"] = Vector3.ZERO
	return [kind, members, speed]


func _add_group(kind: String, ri: int, d: float, house_sys := -1) -> void:
	var r: Dictionary = routes[ri]
	var home: int = r["sys"] if house_sys < 0 else house_sys
	var salt := rng.randi_range(0, 1 << 20)
	var c := _crew(kind, home, salt)
	groups.append({"kind": c[0], "duty": kind, "home": home, "salt": salt, "fac": Data.system_faction(home) if home >= 0 else -1,
		"route": ri, "d": d, "dir": 1.0 if rng.randf() < 0.5 else -1.0, "speed": c[2],
		"members": c[1], "hailed": false, "chase": null, "free": Vector3.INF, "p": Vector3.ZERO, "near": false,
		"had": false})


## Between trips: a group whose home has changed hands since it set out takes its new side's ships and colours (none
## of its ships drawn as a model just then, so nothing swaps in view; else at its next trip's end).
func _redress(g: Dictionary) -> void:
	var home: int = g.get("home", -1)
	var f := Data.system_faction(home) if home >= 0 else -1
	if f == int(g.get("fac", -1)) or g["had"] or g["chase"] != null:
		return
	for m in g["members"]:
		if m["node"] != null:
			return
	var c := _crew(String(g["duty"]), home, int(g["salt"]))
	g["kind"] = c[0]
	g["members"] = c[1]
	g["speed"] = c[2]
	g["fac"] = f
	_reslot = true


## Stations take their system's side's palette again, and groups re-dress at their next trip's end: call when a
## system changes hands (the territory game, afd3's).
func refresh_factions() -> void:
	for o in outposts:
		if String(OUTPOST_MODEL.get(String(o["kind"]), "")) != "station" or int(o.get("market", -1)) < 0:
			continue
		if o.has("wheel"):
			(o["wheel"] as StationWheel).dress(StationWheel.side_of(_palette(int(o["sys"])))) # (lights out, the new dress, lights on)
			continue
		var mats := _palette(int(o["sys"]))
		for c in (o["node"] as Node3D).find_children("*", "MeshInstance3D", true, false):
			var mi := c as MeshInstance3D
			mi.material_override = _house_mat(mats, mi.mesh.surface_get_material(0), "station")


## The station palette a system's outposts wear: its faction's (the four houses' own palettes), else its own house's
## (Corith), else neutral.
func _palette(s: int) -> String:
	var f := Data.system_faction(s) if s >= 0 else -1
	if f >= 0:
		return String(Data.FACTIONS[f]["name"]).to_lower()
	if s >= 0 and Data.imperial_system(s):
		return "corith" # (the Emperor's dress, Sol's too)
	return Data.system_name(s).to_lower() if s >= 0 else "neutral"


## Called by Main._fly (and on the title, so the sky is busy there too).
func step(delta: float) -> void:
	_trader_events()
	_legs_left = 2
	for g in groups:
		if g.has("lt") and g["chase"] == null and _lane_trader(g):
			continue
		if g["chase"] != null or g["free"] != Vector3.INF:
			_step_free(g, delta)
			continue
		var r: Dictionary = routes[g["route"]]
		g["d"] = float(g["d"]) + float(g["dir"]) * float(g["speed"]) * delta
		if r["loop"]:
			if float(g["d"]) > float(r["len"]) or float(g["d"]) < 0.0:
				g["d"] = fposmod(float(g["d"]), float(r["len"]))
				_redress(g) # (a home patrol's trip is a lap: it never comes to a route's end, and kept the old side's ships for good)
		elif float(g["d"]) > float(r["len"]) or float(g["d"]) < 0.0:
			_turnout(g)
	_overtake(delta)
	_place_members()


## At the end of a route: on through a gate, or onto another route from that place (or back the way it came).
func _turnout(g: Dictionary) -> void:
	_redress(g)
	var r: Dictionary = routes[g["route"]]
	var at_end := float(g["d"]) >= float(r["len"])
	if at_end and int(r["link_end"]) >= 0:
		# through the gate: on from the partner's middle, outward along its way home (run backwards)
		var nr: Dictionary = routes[r["link_end"]]
		g["route"] = r["link_end"]
		g["d"] = float(nr["len"])
		g["dir"] = -1.0
		g["hailed"] = false
		return
	var pts: Array[Vector3] = r["pts"]
	var place: Vector3 = pts[pts.size() - 1] if at_end else pts[0]
	var opts: Array = _ends.get(_key(place), [])
	var pick: Array = []
	for o in opts:
		if o[0] != g["route"] and not (g["kind"] == "patrol" and routes[o[0]]["kind"] == "gate") \
				and not (g["kind"] == "spice" and routes[o[0]]["kind"] not in ["spice", "lane", "gate"]):
			pick.append(o)
	g["hailed"] = false
	if pick.is_empty() or rng.randf() < 0.25:
		g["dir"] = -float(g["dir"])
		g["d"] = clampf(float(g["d"]), 0.0, float(r["len"]))
		return
	var o: Array = pick[rng.randi_range(0, pick.size() - 1)]
	g["route"] = o[0]
	var nr2: Dictionary = routes[o[0]]
	if o[1]: # it meets this place at its end: run it backwards
		g["d"] = float(nr2["len"])
		g["dir"] = -1.0
	else:
		g["d"] = 0.0
		g["dir"] = 1.0


## A group's place and heading: on its route, or free (chasing pirates, or flying back to its route).
func _group_frame(g: Dictionary) -> Array:
	if g["free"] != Vector3.INF:
		var f: Vector3 = g.get("free_dir", Vector3.FORWARD)
		return [g["free"], f]
	var at := _at(_rt(g), g["d"])
	return [at[0], (at[1] as Vector3) * float(g["dir"])]


func _place_members() -> void:
	var cam_p := main.cam.global_position if main.cam != null else Vector3.ZERO
	for gi in groups.size():
		var g: Dictionary = groups[gi]
		# far groups: a third of them a frame, the third whose lights are drawn next (_draw_lights)
		if not g.get("near", true) and g["chase"] == null and g["free"] == Vector3.INF and (gi + _frame + 1) % 3 != 0:
			continue
		var fr := _group_frame(g)
		var p: Vector3 = fr[0]
		var f: Vector3 = fr[1]
		g["p"] = p
		g["near"] = p.distance_to(cam_p) < SPLIT # (far off a group is one light: its ships aren't placed)
		if not g["near"] and g["chase"] == null:
			continue
		for m in g["members"]:
			m["pos"] = member_at(g, m, p, f)
			m["fwd"] = f


## Where member m of group g flies, the group at p heading f: its formation slot, to the right of the route by
## KEEP_RIGHT (plus PASS_WIDE while overtaking), and squeezed onto the axis going into a gate's tube.
func member_at(g: Dictionary, m: Dictionary, p: Vector3, f: Vector3) -> Vector3:
	var side := Vector3(-f.z, 0.0, f.x)
	var sl: Vector2 = m["slot"]
	var sq := 1.0
	if g["free"] == Vector3.INF:
		var r: Dictionary = _rt(g)
		if r["kind"] == "gate": # (its end is the gate's middle)
			sq = smoothstep(Gates.HALF + 30.0, Gates.HALF + 260.0, float(r["len"]) - float(g["d"]))
	var right := (float(g.get("kr", KEEP_RIGHT)) + float(g.get("pass", 0.0))) * sq
	return p + side * (sl.x * lerpf(0.15, 1.0, sq) + right) - f * sl.y + (g.get("dodge", Vector3.ZERO) as Vector3)


## Overtaking, near the player only: a group closing on a slower one ahead on its way swings out, and back after.
func _overtake(delta: float) -> void:
	var on_lane: Array = [] # (who may be ahead of whom: near, on its lane, no leg of its own)
	for g in groups:
		if g["near"] and g["free"] == Vector3.INF and not g.has("leg"):
			on_lane.append(g)
	for g in groups:
		if not g["near"] and g["free"] == Vector3.INF and not g.has("dodge") and float(g.get("kr", 0.0)) == KEEP_RIGHT \
				and float(g.get("pass", 0.0)) == 0.0:
			continue # (far off and settled on its lane: most of them, every frame)
		g["kr"] = move_toward(float(g.get("kr", KEEP_RIGHT)), KEEP_RIGHT if g["free"] == Vector3.INF else 0.0, 15.0 * delta) # (off its route it flies on its own line)
		# a highliner on its way: the whole formation eases aside (Gates.nudge) and drifts back onto its lane after
		var dg: Vector3 = g.get("dodge", Vector3.ZERO)
		var dn := main.gates.nudge((g["p"] as Vector3) + dg, 30.0, delta) if g["near"] and main.gates != null else Vector3.ZERO
		dg = dg + dn if dn != Vector3.ZERO else dg.move_toward(Vector3.ZERO, 15.0 * delta)
		if dg == Vector3.ZERO:
			g.erase("dodge")
		else:
			g["dodge"] = dg
		if not g["near"] or g["free"] != Vector3.INF:
			if g.has("pass"):
				g["pass"] = 0.0
			continue
		var want := 0.0
		for o: Dictionary in on_lane if not g.has("leg") else []:
			if o["route"] != g["route"] or is_same(o, g) or float(o["dir"]) != float(g["dir"]):
				continue
			var ahead := (float(o["d"]) - float(g["d"])) * float(g["dir"])
			if ahead > -70.0 and ahead < 160.0 and float(g["speed"]) > float(o["speed"]):
				want = PASS_WIDE
				break
		g["pass"] = move_toward(float(g.get("pass", 0.0)), want, 14.0 * delta)


## Bends every route round what is solid (not round the planets it starts or ends at, nor the gate it
## runs into), then rounds the bends. Run once, after the outposts are placed. Groups keep their route and place.
func _bend_routes() -> void:
	var t0 := Time.get_ticks_usec()
	var solids := Solids.all(main)
	var left := 0
	for r in routes:
		var pts: Array[Vector3] = r["pts"]
		var a := pts[0]
		var b := pts[pts.size() - 1]
		var keep: Array = []
		for s in solids:
			var ca := Solids.on_seg(s[0], s[1], a)
			var cb := Solids.on_seg(s[0], s[1], b)
			if (int(s[3]) >= 0 or int(s[3]) == -2) and (ca.distance_to(a) < 1.0 or cb.distance_to(b) < 1.0):
				continue # (its own end: a planet it docks at, a gate it runs into)
			var rr: float = float(s[2]) + LANE_PAD
			if not r["loop"]:
				rr = minf(rr, minf(ca.distance_to(a), cb.distance_to(b)) * 0.9) # (an end inside it: only to just inside that end)
			# only what comes near this route at all
			var close := false
			for k in pts.size() - 1:
				if (_seg_seg(pts[k], pts[k + 1], s[0], s[1])[3] as float) < rr + 400.0:
					close = true
					break
			if close:
				keep.append([s[0], s[1], rr])
		if keep.is_empty():
			continue
		var np := _bend(pts, keep, r["loop"])
		np = _round(np, keep, r["kind"] == "gate")
		var cum := PackedFloat32Array([0.0])
		for k in range(1, np.size()):
			cum.append(cum[k - 1] + np[k - 1].distance_to(np[k]))
		var old_len := float(r["len"])
		r["pts"] = np
		r["cum"] = cum
		r["len"] = cum[cum.size() - 1]
		for g in groups: # (same share of the way along)
			if routes[g["route"]] == r:
				g["d"] = float(g["d"]) / maxf(old_len, 0.001) * float(r["len"])
		if not _clear_poly(np, keep):
			left += 1
	print_verbose("Lanes: routes bent round solids in %d ms, %d still touching" % [(Time.get_ticks_usec() - t0) / 1000, left])


## pts bent out round each keep-out [a, b, r] its segments cut (between their ends): a bend point beside it, on
## the side the way already passes, further out or round the other side if that is not clear.
func _bend(pts_in: Array[Vector3], keep: Array, loop := false) -> Array[Vector3]:
	var pts: Array[Vector3] = pts_in.duplicate()
	# a corner inside a keep-out is moved out to its edge first (a loop's first and last, one place, together)
	for k in pts.size():
		if not loop and (k == 0 or k == pts.size() - 1):
			continue
		for s in keep:
			var c := Solids.on_seg(s[0], s[1], pts[k])
			var dl := pts[k].distance_to(c)
			if dl < float(s[2]):
				pts[k] = c + (pts[k] - c) / maxf(dl, 0.001) * float(s[2]) * 1.1
	if loop:
		pts[pts.size() - 1] = pts[0]
	for pass_n in 3:
		var k := 0
		while k < pts.size() - 1:
			if pts.size() > 60:
				return pts
			var bent := false
			for s in keep:
				var cl := _seg_seg(pts[k], pts[k + 1], s[0], s[1])
				var t: float = cl[2]
				if t <= 0.01 or t >= 0.99 or float(cl[3]) >= float(s[2]):
					continue
				var out: Vector3 = (cl[0] as Vector3) - (cl[1] as Vector3)
				if out.length() < 1.0:
					var ab := pts[k + 1] - pts[k]
					out = Vector3(-ab.z, 0.0, ab.x)
				var bend := _clear_pt(cl[1], out.normalized(), float(s[2]), keep)
				if bend == Vector3.INF:
					continue
				pts.insert(k + 1, bend)
				bent = true
				break
			if not bent:
				k += 1
	return pts


func _clear_pt(c: Vector3, out: Vector3, r: float, keep: Array) -> Vector3:
	for dir in [out, -out]:
		for m in [1.3, 1.7, 2.3]:
			var p: Vector3 = c + dir * r * m
			var ok := true
			for s in keep:
				if Solids.on_seg(s[0], s[1], p).distance_to(p) < float(s[2]) * 1.05:
					ok = false
					break
			if ok:
				return p
	return Vector3.INF


## Each bend rounded: a curve from FILLET x tan(half the turn) before the corner to as far after it (less where
## the segments are short), tightened until it keeps clear. into_gate: the last bend (at the mouth) ends MOUTH_RUN
## after it, so the way into the tube is along its axis.
func _round(pts: Array[Vector3], keep: Array, into_gate: bool) -> Array[Vector3]:
	if pts.size() < 3:
		return pts
	var out: Array[Vector3] = [pts[0]]
	for k in range(1, pts.size() - 1):
		var a := pts[k - 1]
		var b := pts[k]
		var c := pts[k + 1]
		var lu := a.distance_to(b)
		var lv := b.distance_to(c)
		if lu < 1.0 or lv < 1.0:
			out.append(b)
			continue
		var u := (b - a) / lu
		var v := (c - b) / lv
		var turn := u.angle_to(v)
		if turn < 0.03:
			out.append(b)
			continue
		var td := FILLET * tan(minf(turn, 2.6) * 0.5)
		var t_in := minf(td, lu * 0.45)
		var t_out := minf(td, lv * 0.45)
		if into_gate and k == pts.size() - 2:
			t_out = minf(t_out, MOUTH_RUN)
		var n := ceili(turn / 0.1) + 1
		var curve: Array[Vector3] = []
		for tries in 4:
			curve.clear()
			var p1 := b - u * t_in
			var p2 := b + v * t_out
			for j in n + 1:
				var s := float(j) / float(n)
				curve.append(p1.lerp(b, s).lerp(b.lerp(p2, s), s))
			if _clear_poly(curve, keep):
				break
			t_in *= 0.5
			t_out *= 0.5
		out.append_array(curve)
	out.append(pts[pts.size() - 1])
	return out


func _clear_poly(pts: Array[Vector3], keep: Array) -> bool:
	for k in range(1, pts.size() - 1):
		for s in keep:
			if Solids.on_seg(s[0], s[1], pts[k]).distance_to(pts[k]) < float(s[2]) * 0.98:
				return false
	for k in pts.size() - 1:
		for s in keep:
			var cl := _seg_seg(pts[k], pts[k + 1], s[0], s[1])
			if float(cl[2]) > 0.01 and float(cl[2]) < 0.99 and float(cl[3]) < float(s[2]) * 0.98:
				return false
	return true


## Nearest points of segments p0-p1 and q0-q1: [on p, on q, how far along p (0..1), the distance] (Ericson).
func _seg_seg(p0: Vector3, p1: Vector3, q0: Vector3, q1: Vector3) -> Array:
	var d1 := p1 - p0
	var d2 := q1 - q0
	var r := p0 - q0
	var a := d1.dot(d1)
	var e := d2.dot(d2)
	var f := d2.dot(r)
	var s := 0.0
	var t := 0.0
	if a < 0.0001 and e < 0.0001:
		return [p0, q0, 0.0, p0.distance_to(q0)]
	if a < 0.0001:
		t = clampf(f / e, 0.0, 1.0)
	else:
		var c := d1.dot(r)
		if e < 0.0001:
			s = clampf(-c / a, 0.0, 1.0)
		else:
			var bb := d1.dot(d2)
			var den := a * e - bb * bb
			s = clampf((bb * f - c * e) / den, 0.0, 1.0) if den > 0.0001 else 0.0
			t = (bb * s + f) / e
			if t < 0.0:
				t = 0.0
				s = clampf(-c / a, 0.0, 1.0)
			elif t > 1.0:
				t = 1.0
				s = clampf((bb - c) / a, 0.0, 1.0)
	var cp := p0 + d1 * s
	var cq := q0 + d2 * t
	return [cp, cq, s, cp.distance_to(cq)]


# ---------------------------------------------------------------- patrols and pirates

func _pirates_near(p: Vector3, reach: float) -> Pirate:
	var best: Pirate = null
	var bd := reach
	var all: Array = main.pirates.duplicate()
	if main.traffic != null:
		for tg in main.traffic.groups:
			all.append_array(tg["ships"])
	for pr in all:
		if is_instance_valid(pr):
			var d: float = (pr as Pirate).position.distance_to(p)
			if d < bd:
				bd = d
				best = pr
	return best


## Patrols near the player go after pirate bands within reach, shoot them down, then fly back to their route.
func _patrols(delta: float) -> void:
	if main.run == null or main.state != Main.S.FLY:
		return
	_fire_t -= delta
	var fire := _fire_t <= 0.0
	if fire:
		_fire_t = 0.45
	for g in groups:
		if g["kind"] == "convoy" or g["kind"] == "spice":
			# escorts keep station and shoot pirates that come within reach of the convoy
			if fire and (g["p"] as Vector3).distance_to(main.ship.position) < FarSize.GONE: # (only where they can be seen)
				var pr := _pirates_near(g["p"], 160.0)
				if pr != null:
					_shoot(g, pr)
			continue
		if g["kind"] != "patrol":
			continue
		var fr := _group_frame(g)
		var p: Vector3 = fr[0]
		var to_me := p.distance_to(main.ship.position)
		if g.get("away", false):
			# turned on you: hidden until out of sight, then back on its route whole
			if to_me > FarSize.GONE + 200.0:
				g["away"] = false
			continue
		if g.get("calling", false):
			_calling(g, to_me, delta)
			continue
		if to_me > FarSize.GONE: # (only fights that can be seen)
			continue
		var mood := patrol_mood(g)
		var may: bool = not g.get("stopped", false) and main.traffic != null and main.traffic.may_stop()
		if mood == "attack" and may and to_me < ATTACK_REACH:
			g["stopped"] = true
			main.meet_patrol(g, mood)
			continue
		if mood == "stop" and may and to_me < CALL_REACH and inspection_due(g):
			# signal: leave the route and close in (_step_free pursues while "calling")
			g["calling"] = true
			g["call_t"] = 0.0
			g["chase"] = null
			g["free"] = p
			g["free_dir"] = fr[1]
			_inspected = main.run.day
			var v := String(Data.FACTIONS[int(g["fac"])].name)
			main.hud.toast("warn", EncounterLines.line("patrol_call", v, rng), Data.FACTIONS[int(g["fac"])].col)
			continue
		var target: Pirate = g["chase"] if g["chase"] != null and is_instance_valid(g["chase"]) else null
		if target == null:
			g["chase"] = null
			target = _pirates_near(p, 650.0)
			if target != null and target.has_meta("kill"):
				target = null # (a side's warship fighting you is no pirate: patrols leave it to you)
			if target != null and mood != "help" and main.pirates.has(target) and not Data.imperial_system(int(g["home"])):
				target = null # (your fight: only a side that likes you joins it; the Emperor's keep the peace for anyone)
			if target != null:
				g["chase"] = target
				g["free"] = p
				g["free_dir"] = fr[1]
		if target != null and fire and target.position.distance_to(p) < 190.0:
			_shoot(g, target)


## What group g's side does about the player (run.patrol_mood; "help" before the reputation step existed).
func patrol_mood(g: Dictionary) -> String:
	if main.run == null or not main.run.has_method("patrol_mood"):
		return "help"
	return String(main.run.patrol_mood(int(g.get("fac", -1))))


## Days between inspection calls for group g's side: shorter from its seat and with contraband aboard.
func inspection_gap(g: Dictionary) -> float:
	var gap := INSPECT_DAYS
	var f := int(g.get("fac", -1))
	if f >= 0 and int(g.get("home", -1)) >= 0 \
			and Data.system_name(int(g["home"])) == String((Data.FACTIONS[f].systems as Array)[0]):
		gap = INSPECT_SEAT
	for c in main.run.hand:
		if Cards.is_joker(c):
			return minf(gap, INSPECT_CONTRA)
	return gap


func inspection_due(g: Dictionary) -> bool:
	return float(main.run.day) - _inspected >= inspection_gap(g)


## A patrol that signalled you: close enough (and nothing else on: no orbit, fold or fight) the inspection opens;
## outrun past GONE it is a refusal; held too long it gives up.
func _calling(g: Dictionary, to_me: float, delta: float) -> void:
	g["call_t"] = float(g.get("call_t", 0.0)) + delta
	var f := int(g.get("fac", -1))
	if to_me < STOP_REACH and main.traffic != null and main.traffic._free():
		g["calling"] = false
		g["stopped"] = true
		main.meet_patrol(g, "stop")
	elif to_me > FarSize.GONE:
		g["calling"] = false
		g["stopped"] = true
		if f >= 0:
			main.run.rep_event(f, "refused_inspection")
			var v := String(Data.FACTIONS[f].name)
			main.hud.toast("cross", EncounterLines.line("patrol_ran", v, rng), Color(1.0, 0.45, 0.35))
	elif float(g["call_t"]) > CALL_GIVE_UP:
		g["calling"] = false


## A warship as a free-flying ship (Pirate) in its design, hull tint and engine colour, PATROL_HP: a patrol turned on
## you, or a side in a skirmish (scripts/skirmish.gd).
func warship(model: String, col: Color) -> Pirate:
	var t := Models.house_ship(model.substr(6)) if model.begins_with("house:") else Models.fleet(model)
	if model.begins_with("house:"):
		_tint_hull(t, col)
	var e := Data.engine_for(model).duplicate(true)
	e["col"] = col
	e["core"] = col.lerp(Color.WHITE, 0.6) if col.v > 0.75 else col * 1.4
	var pr := Pirate.new()
	pr.setup(t, e)
	pr.hp = PATROL_HP
	return pr


## Group g turns on the player: each warship becomes a hostile ship (Pirate) where it is drawn, in its own design and
## engine colour, and the group is hidden (away) until it is out of sight. Returns the ships for Main's fight.
func turn_hostile(g: Dictionary) -> Array:
	var out: Array = []
	for m in g["members"]:
		var model := String(m["model"])
		if not (model == NAVY_MODEL or model.begins_with("house:")):
			continue
		var pr := warship(model, m["col"])
		pr.set_meta("kill", true) # (fights to kill: its shots burn towed cards; Piracy)
		pr.set_meta("fac", int(g.get("fac", -1)))
		var at: Vector3 = m["dp"] if m.has("dp") else m["pos"]
		at.y = 0.0
		pr.position = at
		var to := main.ship.position - at
		pr.heading = atan2(-to.x, -to.z)
		pr.rotation.y = pr.heading
		main.add_child(pr)
		out.append(pr)
		if m["node"] != null:
			_release(m)
	g["away"] = true
	return out


## One shot from one of group g's warships at a pirate: a bullet of yours in your fight, else a hit on the spot.
func _shoot(g: Dictionary, target: Pirate) -> void:
	var guns: Array = []
	for m in g["members"]:
		if m["model"] == NAVY_MODEL or String(m["model"]).begins_with("house:"):
			guns.append(m)
	if guns.is_empty():
		return
	var m: Dictionary = guns[rng.randi_range(0, guns.size() - 1)]
	var from: Vector3 = m["pos"] if g["near"] or g["free"] != Vector3.INF else g["p"]
	var to := target.position - from
	if main.pirates.has(target):
		main._spawn_bullet(from + to.normalized() * 4.0, to.normalized() * 170.0, true, 8.0) # helps your fight
	else:
		Fx.burst(main, target.position, "flash", Color(1.0, 0.6, 0.3) * 0.6, 6.0, 0.2, 0.3, 1.0)
		target.hp -= 8.0
		if target.hp <= 0.0:
			main._blast(target.position, 9.0, Color(1.0, 0.55, 0.2))
			for tg in main.traffic.groups:
				(tg["ships"] as Array).erase(target)
			target.queue_free()
			g["chase"] = null


func _step_free(g: Dictionary, delta: float) -> void:
	var p: Vector3 = g["free"]
	var goal: Vector3
	var speed := 58.0
	var target: Pirate = g["chase"] if g["chase"] != null and is_instance_valid(g["chase"]) else null
	if g.get("calling", false):
		goal = main.ship.position + (p - main.ship.position).normalized() * 100.0 # (an inspection: draw up beside the player)
		speed = PURSUE_SPEED
	elif target != null:
		goal = target.position + (p - target.position).normalized() * 110.0 # stand off and shoot
	else:
		g["chase"] = null
		goal = _at(routes[g["route"]], g["d"])[0] # back to where it left its route
		if p.distance_to(goal) < 20.0:
			g["free"] = Vector3.INF
			return
	var to := goal - p
	to.y = 0.0
	if to.length() > 1.0:
		var want := Solids.steer(p, to.normalized(), speed, 55.0) # (round anything solid in the way)
		var f: Vector3 = (g.get("free_dir", to.normalized()) as Vector3).slerp(want, minf(1.0, delta * 2.0)).normalized()
		g["free_dir"] = f
		g["free"] = p + f * minf(speed * delta, to.length())


# ---------------------------------------------------------------- drawing

func _process(delta: float) -> void:
	if main == null or main.cam == null or routes.is_empty():
		return
	Solids.update(main) # (what free ships steer round, near the player)
	if _reslot:
		_reslot = false
		_slot_lights()
	if main.state != Main.S.FLY and main.state != Main.S.PORT:
		step(delta) # the title and menus: keep it moving (Main._fly steps it in flight)
	_patrols(delta)
	var cam_p := main.cam.global_position
	var me := main.ship.position if main.ship.visible else Vector3(cam_p.x, 0.0, cam_p.z)
	if main.gates != null:
		me -= main.gates.cam_shift
	_frame += 1
	# at fold speed specks show from further off, so ships grow out of nothing instead of bursting up ahead
	var flying := main.state == Main.S.FLY and main.ship.visible
	_reach = move_toward(_reach, FarSize.reach_for(main.ship.speed) if flying else 1.0, delta * 1.5)
	# each group's frame of drawing: its system's shrink where it is
	for gi in groups.size():
		var g: Dictionary = groups[gi]
		if (gi + _frame) % 15 == 0 or not g.has("sys"):
			g["sys"] = _sys_at(g["p"]) # (re-checked every 15 frames, a few at a time)
		if not g["near"] and g.has("ke") and (gi + _frame) % 3 != 0:
			continue # (far off: only the third drawn this frame; "away" below holds from its last turn)
		_group_view(g)
		if g.get("away", false):
			g["ke"] = 0.0 # (turned on you: its lights hidden too)
	# every ship of a near group: its drawn place, distance, and shares as a model and as a speck
	var near: Array = []
	var pick := FarSize.SPECK + FarSize.MODEL_FADE # (no model past this: it has shrunk to nothing)
	for g in groups:
		if not g["near"] or g.get("away", false):
			continue
		var live := main.state == Main.S.FLY
		for m in g["members"]:
			_entry(g, m) # (its drawn place, landing or lifting off at a planet)
			var dp: Vector3 = m["dp"]
			var d := main.gates.seen(me, dp) if main.gates != null else me.distance_to(dp)
			m["d"] = d
			if live and d < pick and float(m["dock"]) > 0.0:
				near.append([d, m, g])
	near.sort_custom(func(x, y): return x[0] < y[0])
	# a cap on full models: past the MAX_NEAR-th nearest they shrink out over CAP_EASE (a cut that moves smoothly),
	# so the ones dropped are the farthest, already small, and they stay as specks
	var want_cut := pick
	if near.size() > MAX_NEAR:
		want_cut = maxf(float(near[MAX_NEAR - 1][0]) + CAP_EASE * 0.5, FarSize.NEAR)
	_cut = want_cut if _cut <= 0.0 else move_toward(_cut, want_cut, delta * 400.0)
	var keep := {}
	for e in near:
		var cf := 1.0 - smoothstep(_cut - CAP_EASE, _cut, float(e[0]))
		(e[1] as Dictionary)["cap"] = cf
		if cf > 0.0 and keep.size() < MAX_NEAR + 4:
			keep[e[1]] = true
	for g in groups:
		if not g.get("had", false):
			continue
		g["had"] = false
		for m in g["members"]:
			if m["node"] != null:
				if keep.has(m):
					g["had"] = true
				else:
					_release(m)
	_near_count = keep.size()
	_read_wait = maxi(0, _read_wait - 1)
	_read_ahead(delta)
	for e in near:
		var m: Dictionary = e[1]
		var g: Dictionary = e[2]
		if not keep.has(m):
			continue
		g["had"] = true
		if m["node"] == null:
			# a model not read yet is a long frame (100 ms on a slow phone; lifting off met six at once): one, then a
			# few frames' rest. Until its turn a ship stays the light it was (_draw_lights).
			if not _read(m["model"]):
				if _read_wait > 0:
					continue
				_read_wait = READ_GAP
				_held[m["model"]] = load(Models.lane_path(m["model"]))
			m["node"] = _take(m["model"], m["col"])
		var n: Node3D = m["node"]
		n.position = m["dp"]
		var f: Vector3 = m["fwd"]
		if m["efwd"] != null: # (landing or lifting off: along its curve)
			n.quaternion = Quaternion(Basis.looking_at(m["efwd"], Vector3.UP))
		else:
			n.rotation = Vector3(0.0, atan2(-f.x, -f.z), 0.0)
		_heat(n, float(m["heat"]))
		var s := FarSize.model_k(float(e[0])) * float(m["cap"]) * float(g["ke"]) * float(m["dock"]) \
			* float(n.get_meta("fight_k", 1.0)) # (drawn larger while it is the fight's target: Fight._grow)
		n.scale = Vector3.ONE * maxf(s, 0.001)
		# sized by the distance through a live gate mouth when that is shorter: then it is drawn for the portal's view
		# only, so the main view doesn't show it full size far off beyond the mouth
		_portal_only(n, float(e[0]) < (m["dp"] as Vector3).distance_to(me) - 1.0)
		# hails: never from a ship landing or lifting off (efwd set), never the same group twice (met), and only by
		# Traffic.may_hail's shared rules (a pause after any encounter, flown up to on purpose, clear of planets)
		if g["kind"] == "trader" and not g.get("met", false) and m["efwd"] == null \
				and (g.has("lt") or main.run == null or main.run.traders == null) \
				and main.traffic != null and main.traffic.may_hail(m["pos"]):
			g["hailed"] = true
			g["met"] = true
			if g.has("lt"):
				n.set_meta("trader", int(g["lt"]))
			elif n.has_meta("trader"):
				n.remove_meta("trader")
			main.meet_trader(n)
	_draw_lights(cam_p, me)
	_draw_outposts(delta)



const READ_GAP := 5 # frames between two ship models read for the first time
const AHEAD_SECS := 1.2 # docked, one of the models flying near is read each this often, before you lift off among them
var _held := {} # model -> its scene, kept from its first reading (they are shared by every ship of the design)
var _read_wait := 0
var _ahead_t := 0.0
var _ahead_n := 0
const AHEAD_MOST := 4 # a docking (each model holds up to ~1 MB of GPU memory)


func _read(model: String) -> bool:
	return _held.has(model) or ResourceLoader.has_cached(Models.lane_path(model))


func _read_ahead(delta: float) -> void:
	if main.state != Main.S.PORT:
		_ahead_t = 0.0
		_ahead_n = 0
		return
	_ahead_t += delta
	if _ahead_n >= AHEAD_MOST or _ahead_t < AHEAD_SECS * 2.0: # (not while the port's own pages come in)
		return
	for g in groups:
		if not g["near"]:
			continue
		for m in g["members"]:
			if not _read(m["model"]):
				_held[m["model"]] = load(Models.lane_path(m["model"]))
				_ahead_t = AHEAD_SECS
				_ahead_n += 1
				return
	_ahead_t = AHEAD_SECS


## The heat streak of a ship going down through a planet's cloud layer: a glow round it and a plume trailing up
## behind it (Fx's sprite and plume, no new shader), made once per pooled model and hidden when cold.
func _heat(n: Node3D, heat: float) -> void:
	var h: Node3D = n.get_node_or_null("Heat")
	if h == null:
		if heat <= 0.01:
			return
		h = Node3D.new()
		h.name = "Heat"
		h.add_child(Fx.sprite("glow", Color(1.0, 0.55, 0.2) * 2.2, 1.0))
		h.add_child(Fx.plume("comet_tail", Color(1.0, 0.5, 0.2) * 1.8, 1.0, 1.0))
		n.add_child(h)
	h.visible = heat > 0.01
	if h.visible:
		(h.get_child(0) as Node3D).scale = Vector3.ONE * 14.0 * heat
		(h.get_child(1) as Node3D).scale = Vector3(5.0 * heat, 5.0 * heat, 45.0 * heat) # (along +Z: behind the nose)

## Puts a model on the portal camera's layer only (thru), or back on the ordinary one; only when it changes.
func _portal_only(n: Node3D, thru: bool) -> void:
	if bool(n.get_meta("thru", false)) == thru:
		return
	n.set_meta("thru", thru)
	for v in n.find_children("*", "VisualInstance3D", true, false):
		(v as VisualInstance3D).layers = PORTAL_ONLY if thru else 1


## Group g's view this frame: "ke" its system's shrink where it is (blended in from the edge of the system's reach, so a ship flying
## into a system that is drawn small shrinks into it smoothly instead of jumping), "c" that system's star.
func _group_view(g: Dictionary) -> void:
	var sys: int = g["sys"]
	var ke := 1.0
	var c := Vector3.ZERO
	if sys >= 0:
		c = Data.system_pos(sys)
		var r := Data.system_reach(sys)
		var q: Vector3 = g["p"]
		var dc := Vector2(q.x - c.x, q.z - c.z).length()
		ke = lerpf(1.0, main.sys_scale[sys], smoothstep(r, r * 0.8, dc))
	g["ke"] = ke
	g["c"] = c


## Where a ship of group g at true place p is drawn (its system's shrink).
func _drawn_at(g: Dictionary, p: Vector3) -> Vector3:
	var c: Vector3 = g["c"]
	return c + (p - c) * float(g["ke"]) if int(g["sys"]) >= 0 else p



## A ship at its route's end planet lands, and one setting out from it lifts off (the user, 2026-12-22: "a leaving
## the planet animation where the ships grow from tiny size, and a atmostphere entry one where they get small and
## land"): within ENTRY_RUN of the surface it is drawn curving down over the planet's face (up to ENTRY_LAT toward
## the pole that faces the camera) to the ground as drawn, sized by FlightScale from open space through orbit to the
## surface, and gone there; with air, a short heat streak as it passes the cloud layer going down. Leaving is the
## same curve backwards, growing from a speck. Sets m's "dp" (drawn place), "dock" (size share), "efwd" (the way the
## curve goes, or null) and "heat". Only near groups' ships are worked out (Lanes._process), so the rest cost nothing.
func _entry(g: Dictionary, m: Dictionary) -> void:
	var p: Vector3 = m["pos"]
	m["dp"] = _drawn_at(g, p)
	m["dock"] = 1.0
	m["efwd"] = null
	m["heat"] = 0.0
	var r: Dictionary = _rt(g)
	if g["free"] != Vector3.INF or r["loop"]:
		return
	if not r.has("ends"):
		var pts: Array[Vector3] = r["pts"]
		r["ends"] = [_planet_at(pts[0]), _planet_at(pts[pts.size() - 1])]
	for i: int in r["ends"]:
		if i < 0 or Data.planet_pos(i).distance_to(p) >= Data.planet_radius(i) + ENTRY_RUN:
			continue
		var f: Vector3 = m.get("fwd", Vector3.FORWARD)
		var at := _entry_at(g, i, p)
		var ahead := _entry_at(g, i, p + f * 2.0)
		m["dp"] = at[0]
		var e: float = at[1]
		var way: Vector3 = (ahead[0] as Vector3) - (at[0] as Vector3)
		if way.length() > 0.0001:
			m["efwd"] = way.normalized()
		m["dock"] = FlightScale.k(2.0 - 2.0 * e) * (1.0 - smoothstep(0.9, 1.0, e)) if e < 1.0 else 0.0
		var going_in := f.dot(Data.planet_pos(i) - p) > 0.0
		var air := float((Data.PLANETS[i]["look"] as Dictionary).get("atmo_k", 0.0)) > 0.0
		if going_in and air:
			m["heat"] = sin(PI * clampf((e - 0.45) / 0.4, 0.0, 1.0)) # (through the cloud layer)
		return


## Where a ship of group g at true place p near planet i (one end of its route) is drawn on its way down, and how
## far down it is (0 at the top of the run, 1 on the ground): about the planet as drawn (both its shrinks), so the
## run starts where the ordinary place is and ends on the drawn surface, never inside it.
func _entry_at(g: Dictionary, i: int, p: Vector3) -> Array:
	var c := Data.planet_pos(i)
	var off := p - c
	off.y = 0.0
	var q := off.length()
	var big := Data.planet_radius(i)
	var span := big + ENTRY_RUN
	var t := clampf((1.0 - q / span) / ENTRY_LAND, 0.0, 1.0)
	var e := t * t * (3.0 - 2.0 * t)
	var pc: Vector3 = main.planets[i].position if i < main.planets.size() else _drawn_at(g, c)
	var dirh := off / q if q > 0.001 else Vector3.RIGHT
	var rho := lerpf(span * float(g["ke"]), big * float(main.planet_k[i]) * 1.005, e)
	var lat := ENTRY_LAT * e
	return [pc + (dirh * cos(lat) + Vector3.UP * sin(lat)) * rho, t]

## The planet whose centre is at p (a route's end), or -1.
func _planet_at(p: Vector3) -> int:
	for i in Data.PLANETS.size():
		if Data.planet_pos(i).distance_to(p) < 0.5:
			return i
	return -1


## The system whose reach p is in, or -1.
func _sys_at(p: Vector3) -> int:
	for s in Data.SYSTEMS.size():
		if Vector2(p.x - Data.system_pos(s).x, p.z - Data.system_pos(s).z).length() < Data.system_reach(s):
			return s
	return -1


## How far reaches grow with the hull (the carrier agent's Main.reach_k when it is there).
func _reach_k() -> float:
	return float(main.call("reach_k")) if main.has_method("reach_k") else main.ship_size()



## Where p is drawn: pulled in toward its star as that system is drawn shrunk; INF where the system is only a point.
func _drawn(p: Vector3) -> Vector3:
	var s := Data.system_at(p)
	if s < 0:
		return p
	if not main.stars[s].visible:
		return Vector3.INF
	var c := Data.system_pos(s)
	return c + (p - c) * main.sys_scale[s]


func _bucket(c: Color) -> Dictionary:
	var key := c.to_html()
	if not _buckets.has(key):
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = Fx.quad()
		mm.instance_count = 64
		mm.visible_instance_count = 0
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = Fx.sprite_mat("glow", c * 1.6)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.custom_aabb = AABB(Vector3(-20000, -2000, -20000), Vector3(40000, 4000, 40000))
		add_child(mi)
		_buckets[key] = {"mm": mm, "list": [], "buf": PackedFloat32Array()}
	return _buckets[key]


## Every ship has a fixed slot in its colour's light buffer (_slot_lights, at start); each frame the slots are
## written in place and each buffer handed over once. Far off a group is one light (its first ship's slot, bigger;
## the others drawn at size 0); a ship drawn as a full model has no light.
func _slot_lights() -> void:
	for b in _buckets.values():
		(b["list"] as Array).clear()
	for gi in groups.size():
		var g: Dictionary = groups[gi]
		g["i"] = gi
		var first := true
		for m in g["members"]:
			var b := _bucket(m["col"])
			m["lead"] = first
			m["zero"] = false
			first = false
			(b["list"] as Array).append([g, m])
	for b in _buckets.values():
		var n: int = (b["list"] as Array).size()
		var mm: MultiMesh = b["mm"]
		mm.instance_count = n
		mm.visible_instance_count = n
		var buf := PackedFloat32Array()
		buf.resize(n * 12)
		b["buf"] = buf


func _draw_lights(cam_p: Vector3, me: Vector3) -> void:
	for b in _buckets.values():
		var buf: PackedFloat32Array = b["buf"]
		var list: Array = b["list"]
		for j in list.size():
			var e: Array = list[j]
			var g: Dictionary = e[0]
			var m: Dictionary = e[1]
			var near: bool = g["near"]
			if not near and (int(g["i"]) + _frame) % 3 != 0:
				continue # far groups move little on screen: a third of them each frame
			if not near and not m["lead"] and m["zero"]:
				continue # (already hidden in the group's one light)
			var sz := 0.0
			var p := Vector3.ZERO
			var share := float(g["ke"])
			if share > 0.0:
				if near:
					# its speck: growing in as its model shrinks out (and standing in for a model the cap dropped)
					var d: float = m["d"]
					var l := FarSize.light_k(d, _reach)
					if d < FarSize.SPECK + FarSize.MODEL_FADE:
						var cf: float = m.get("cap", 1.0) if m["node"] != null else 0.0
						l = maxf(l, 1.0 - cf)
					l *= share * float(m["dock"])
					if l > 0.001:
						p = m["dp"]
						sz = cam_p.distance_to(p) * FarSize.PX * l
				elif m["lead"]:
					# far off: the group as one light, a convoy's bigger
					p = _drawn_at(g, g["p"])
					var d := main.gates.seen(me, p) if main.gates != null else me.distance_to(p)
					var l := FarSize.light_k(d, _reach) * share
					if l > 0.001:
						sz = cam_p.distance_to(p) * FarSize.PX * l * (1.0 + 0.25 * ((g["members"] as Array).size() - 1))
			m["zero"] = sz == 0.0
			var o := j * 12
			buf[o] = sz
			buf[o + 5] = sz
			buf[o + 10] = sz
			buf[o + 3] = p.x
			buf[o + 7] = p.y
			buf[o + 11] = p.z
		(b["mm"] as MultiMesh).buffer = buf
		b["buf"] = buf


func _take(model: String, c: Color) -> Node3D:
	var key := "%s|%s" % [model, c.to_html()]
	var list: Array = _pool.get(key, [])
	if not list.is_empty():
		var n: Node3D = list.pop_back()
		n.show()
		return n
	var t := Models.house_ship(model.substr(6)) if model.begins_with("house:") else Models.fleet(model)
	if model.begins_with("house:"):
		_tint_hull(t, c) # before the engine glow joins it
	var e := Data.engine_for(model).duplicate(true)
	e["col"] = c
	e["core"] = c.lerp(Color.WHITE, 0.6) if c.v > 0.75 else c * 1.4 # (dark lights keep their hue in the core)
	var tg := EngineGlow.new()
	t.get_child(0).add_child(tg)
	tg.setup(e)
	tg.power = 0.8
	if model.begins_with("house:"): # a warship flies its side's light over its spine (the hull keeps its own texture)
		var box := Main._model_box(t)
		var bl := Fx.sprite("glow", c * 1.5, maxf(maxf(box.size.x, box.size.z) * BANNER_K, 3.0))
		bl.name = "Banner"
		bl.position = Vector3(box.get_center().x, box.end.y + 0.4, box.get_center().z)
		t.add_child(bl)
	t.set_meta("pool", key)
	add_child(t)
	return t


## Multiplies a warship's hull gently toward its side's hue (HULL_TINT): its texture kept, the albedo colour of a
## copy of each material, one copy per material and colour for every ship of that design and side. A pale colour
## (the throne's silver) keeps its paleness; others are taken at full saturation so the tint reads at that strength.
func _tint_hull(t: Node3D, c: Color) -> void:
	var hue := Color.from_hsv(c.h, c.s if c.s < 0.3 else 0.9, 1.0)
	var mul := Color.WHITE.lerp(hue, HULL_TINT)
	for n in t.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		for k in mi.mesh.get_surface_count():
			var src := mi.get_active_material(k) as BaseMaterial3D
			if src == null:
				continue
			var key := "%d|%s" % [src.get_instance_id(), c.to_html()]
			if not _tints.has(key):
				var cp := src.duplicate() as BaseMaterial3D
				cp.albedo_color = src.albedo_color * mul
				_tints[key] = cp
			mi.set_surface_override_material(k, _tints[key])


func _release(m: Dictionary) -> void:
	var n: Node3D = m["node"]
	m["node"] = null
	n.hide()
	var key: String = n.get_meta("pool")
	if not _pool.has(key):
		_pool[key] = []
	_pool[key].append(n)


# ---------------------------------------------------------------- outposts

## The model for an outpost kind (assets/models/stations, the station agent's): capital stations and waystations
## are the wheel stations (StationWheel; station.glb is retired), relays sat_comms, beacons sat_beacon, survey probes sat_survey. house: the palette it wears
## (assets/models/stations/palettes/<house>.png and _emit.png; "neutral" if none). One material per house, shared
## by every outpost of that house (the models share the palette's layout), so a house is one material, not one per
## outpost.
func _outpost_model(kind: String, house: String, big := false) -> Node3D:
	var file: String = OUTPOST_MODEL.get(kind, "relay")
	var root := Node3D.new()
	if file == "station":
		# the wheel stations (v3, StationWheel; the user: "single and double wheel"): the double for the four seats,
		# Corith and Sol, the single elsewhere, smaller at waystations; dressed by the side holding the system
		var w := StationWheel.make("double" if big else "single", StationWheel.side_of(house))
		w.scale = Vector3.ONE * (STATION_R / StationWheel.RADIUS["single"]) * (WAY_K if kind == "waystation" else 1.0)
		root.add_child(w)
		return root
	if file != "station":
		# satellites (assets/models/satellites, 3dc560e): Guild-made, one shared material of their own, no house palette
		var sm := (load("res://assets/models/satellites/%s.glb" % file) as PackedScene).instantiate() as Node3D
		sm.scale = Vector3.ONE * float(SAT_R.get(kind, 2.0)) / _half_width(sm, file)
		root.add_child(sm)
		return root
	var m := (load("res://assets/models/stations/%s.glb" % file) as PackedScene).instantiate() as Node3D
	m.scale = Vector3.ONE * STATION_R / _half_width(m, file)
	root.add_child(m)
	for c in m.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		mi.material_override = _house_mat(house, mi.mesh.surface_get_material(0), file)
	return root


## Half the widest side across (x or z) of a model file at scale 1, measured once per file.
var _widths := {}
func _half_width(m: Node3D, file: String) -> float:
	if not _widths.has(file):
		var box := Main._model_box(m)
		_widths[file] = maxf(maxf(box.size.x, box.size.z) * 0.5, 0.01)
	return _widths[file]


## A house's outpost material: the models' own material with the house's palette pair, made once per house.
func _house_mat(house: String, base: Material, file := "") -> Material:
	# keyed by house and model file: each model keeps its own material setup (the station's detail layer on UV2)
	if _house_mats.has(house + "|" + file):
		return _house_mats[house + "|" + file]
	var path := "res://assets/models/stations/palettes/%s.png" % house
	if not ResourceLoader.exists(path):
		house = "neutral"
		path = "res://assets/models/stations/palettes/neutral.png"
		if _house_mats.has(house + "|" + file):
			return _house_mats[house + "|" + file]
	var mat := base.duplicate() as StandardMaterial3D
	mat.albedo_texture = load(path)
	mat.emission_texture = load(path.replace(".png", "_emit.png"))
	_house_mats[house + "|" + file] = mat
	return mat


func _add_outpost(kind: String, p: Vector3, market := -1, house := "neutral", big := false) -> void:
	var n := _outpost_model(kind, house, big)
	n.position = p
	add_child(n)
	outposts.append({"node": n, "pos": p, "kind": kind, "market": market, "spin": rng.randf_range(-0.1, 0.1),
		"phase": rng.randf() * TAU, "sys": _sys_at(p), "k": -1.0, "own": -1.0,
		"rim": station_rim(kind, big) if String(OUTPOST_MODEL.get(kind, "")) == "station" else float(SAT_R.get(kind, 4.0)),
		"lamp": n.find_child("Lamp", true, false) if kind == "beacon" else null})
	if n.get_child(0) is StationWheel:
		outposts[-1]["wheel"] = n.get_child(0)


## A station's rim as drawn at true size: the single wheel STATION_R, the double 4/3 of it, a waystation WAY_K.
static func station_rim(kind: String, big := false) -> float:
	var r := STATION_R * (StationWheel.RADIUS["double"] / StationWheel.RADIUS["single"] if big else 1.0)
	return r * (WAY_K if kind == "waystation" else 1.0)


## The four seats, Corith and Sol have the double wheel.
func _great_station(s: int) -> bool:
	if Data.imperial_system(s):
		return true
	for f in Data.FACTIONS:
		if String((f["systems"] as Array)[0]) == Data.system_name(s):
			return true
	return false


func _build_outposts() -> void:
	for s in Data.SYSTEMS.size():
		var cap := _capital(s)
		if cap < 0:
			continue
		var c := Data.system_pos(s)
		var cp := Data.planet_pos(cap)
		var out := cp - c
		out = out.normalized() if out.length() > 1.0 else Vector3.RIGHT
		# the capital's station, off its far side from the star: dock there for the capital's market
		var house := _palette(s) # (its side's palette: the faction's, Corith's own, else neutral)
		var big := _great_station(s)
		var sport := _station_port(s)
		var sp: Vector3 = Data.station(sport)["pos"] if sport >= 0 else cp + out.rotated(Vector3.UP, 0.5) * (Data.planet_radius(cap) + 230.0 + station_rim("station", big)) # (Data's table is the one source of station places)
		_add_outpost("station", sp, cap, house, big) # (outside the patrol loop)
		outposts[-1]["port"] = sport # (its own port since the user's "The stations are their own shop": Data.station)
		outposts[-1]["sys"] = s # (it may sit past the system's reach: it is still that system's, drawn and opened with it)
		# its bay (the wheel's -Z) faces in toward its star, where ships come from (the station is drawn only while
		# its system is the active one, so from outside it is never seen)
		var wn: Node3D = outposts[-1]["wheel"]
		var inward := Vector3(c.x - sp.x, 0.0, c.z - sp.z).normalized()
		wn.basis = Basis.looking_at(inward, Vector3.UP).scaled(wn.scale)
		# satellites circling its planets (not moons): four round the capital, three round other ports, one elsewhere;
		# every other one in the low band (one of each kind round a port)
		var kinds := ["survey", "relay", "beacon"] # (a survey probe first, so every port has one on the low band)
		for i in Data.PLANETS.size():
			if Data.planet_system(i) != s or Data.planet_parent(i) >= 0:
				continue
			var high_ok := _sat_room(i)
			var count := 4 if i == cap else (3 if Data.is_market(i) else 1)
			for j in count:
				var low := j % 2 == 0 if count > 1 else false
				if not low and not high_ok:
					continue
				_add_outpost(kinds[j % 3], Data.planet_pos(i), -1, house)
				var o: Dictionary = outposts[-1]
				o["sys"] = s
				var ax := Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)).normalized()
				var u := ax.cross(Vector3.UP if absf(ax.y) < 0.9 else Vector3.RIGHT).normalized()
				var per := SAT_LOW_PERIOD if low else SAT_PERIOD
				o["orbit"] = {"planet": i, "u": u, "v": ax.cross(u), "low": low,
					"h": rng.randf_range(SAT_LOW.x, SAT_LOW.y) if low else rng.randf_range(0.0, 18.0),
					"w": TAU / rng.randf_range(per.x, per.y) * (1.0 if rng.randf() < 0.5 else -1.0), "a": rng.randf_range(0.0, TAU)}
				var gl := Fx.sprite("glow", Color(1.0, 0.3, 0.25) * 1.6 if o["kind"] == "beacon" else Color(0.85, 0.95, 1.0) * 1.3, 1.0)
				gl.name = "Glint"
				(o["node"] as Node3D).add_child(gl)
				o["glint"] = gl
	# a waystation halfway along each trade lane, where that is out in open space: Data's table (Data._build_stations,
	# halfway between the two capitals; it was halfway along the lane as bent round stars, the same place in open space)
	for p in Data.stations():
		if Data.station(p)["kind"] == "waystation":
			_add_outpost("waystation", Data.station(p)["pos"], -1, "neutral") # (beside the lane, not in it; its bay faces the lane)
			outposts[-1]["port"] = p
	# (the beacons by each gate mouth ride with the highliners now: Gates._beacons)

func _draw_outposts(delta: float) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	var cam_p := main.cam.global_position
	var from := main.ship.position if main.ship != null and main.ship.visible else Vector3(cam_p.x, 0.0, cam_p.z)
	for o in outposts:
		var n: Node3D = o["node"]
		var s: int = o["sys"]
		var k := main.sys_scale[s] if s >= 0 else 1.0
		var vis: bool = (main.stars[s].visible if s >= 0 else cam_p.distance_to(o["pos"]) < 2500.0)
		if vis != n.visible:
			n.visible = vis
		if not vis:
			continue
		if o.has("orbit"):
			_circle(o, t)
		elif k != float(o["k"]): # (moved only when its system's drawn size changes)
			o["k"] = k
			n.position = Data.system_pos(s) + ((o["pos"] as Vector3) - Data.system_pos(s)) * k if s >= 0 else o["pos"]
		# its own shrink on top of the system's, about its own centre (its place, rim, docking and push stay true)
		var rim := float(o["rim"]) * k
		var d := (main.gates.seen(from, n.position) if main.gates != null else from.distance_to(n.position)) - rim
		var own := pow(clampf(outpost_min, 0.001, 1.0), clampf((d - outpost_near) / maxf(outpost_far - outpost_near, 1.0), 0.0, 1.0))
		var m := int(o["market"])
		if m >= 0:
			var cap := outpost_cap * Data.planet_radius(m) * main.planet_k[m] / maxf(rim, 0.001)
			own = lerpf(own, minf(own, cap), smoothstep(outpost_cap_from, outpost_cap_to, d))
		if absf(k * own - float(o["own"])) > 0.001 * k * own:
			o["own"] = k * own
			n.scale = Vector3.ONE * (k * own)
		if o.has("glint"):
			var gl: Node3D = o["glint"]
			var cd := cam_p.distance_to(n.position)
			var rr := float(o["rim"]) * k * own # its drawn half width
			var w := cd * sat_glint # a light of steady size on screen
			var f := clampf((w - rr * 0.6) / maxf(w, 0.001), 0.0, 1.0) # gone once the model is wider than the light
			if o["kind"] == "beacon":
				f *= 1.0 if fmod(t + float(o["phase"]), 1.4) < 0.3 else 0.25
			gl.visible = f > 0.02
			if gl.visible:
				gl.scale = Vector3.ONE * maxf(w * (0.5 + 0.5 * f), 0.01) / maxf(n.scale.x, 0.0001)
		if o.has("wheel"):
			if k > 0.5 and cam_p.distance_to(n.position) < 1500.0:
				(o["wheel"] as StationWheel).spin(delta) # (the rings turn; the bay keeps facing its way)
		elif k > 0.5 and cam_p.distance_to(n.position) < 1500.0 and not o.has("orbit"):
			n.rotate_y(float(o["spin"]) * delta)
			if o["lamp"] != null:
				(o["lamp"] as Node3D).visible = fmod(t + float(o["phase"]), 1.4) < 0.3 # a blink


## Is p at least pad clear of every planet's surface (so a waystation is not on a world's doorstep, among its
## satellites)?
func _clear_of_planets(p: Vector3, pad: float) -> bool:
	for i in Data.PLANETS.size():
		if Data.planet_pos(i).distance_to(p) < Data.planet_radius(i) + pad:
			return false
	return true


## Room round planet i for satellites: no moon's surface within the highest satellite orbit (plus a margin).
func _sat_room(i: int) -> bool:
	var top := Data.planet_radius(i) * (1.0 + Models.CLOUD_HIGH) + main.orbit_reach + sat_clear + 18.0 + 5.0 + 20.0
	for m in Data.PLANETS.size():
		if Data.planet_parent(m) == i and Data.planet_pos(m).distance_to(Data.planet_pos(i)) - Data.planet_radius(m) < top:
			return false
	return true


## A satellite's place on its orbit at time t: drawn round its planet as drawn, its true place kept in "pos" (the
## scanner and the chart read that). Its height is over the cloud tops and past the orbit catch, so it never
## crosses the ship's orbit; it passes behind the planet on the far side.
func _circle(o: Dictionary, t: float) -> void:
	var ob: Dictionary = o["orbit"]
	var i := int(ob["planet"])
	var a := float(ob["a"]) + float(ob["w"]) * t
	var dirn: Vector3 = (ob["u"] as Vector3) * cos(a) + (ob["v"] as Vector3) * sin(a)
	var r := Data.planet_radius(i) + float(ob["h"]) if bool(ob.get("low", false)) \
		else Data.planet_radius(i) * (1.0 + Models.CLOUD_HIGH) + main.orbit_reach + sat_clear + float(ob["h"])
	o["pos"] = Data.planet_pos(i) + dirn * r
	var n: Node3D = o["node"]
	n.position = main.planets[i].position + dirn * r * main.planet_k[i]
	if main.ship != null and main.ship.sphere:
		# never in the ship's way: it gives way, along the surface and up (well aside while landing or lifting off)
		var landing: bool = main._land >= 0 or main._landed
		var room := sat_dodge * (6.0 if landing else 1.0)
		var away := n.position - main.ship.position
		var dd := away.length()
		if dd < room and dd > 0.001:
			n.position += away / dd * (room - dd)
		# and never nearer the camera than the ship is (a probe drifting past the lens dwarfed the ship)
		var cp := main.cam.global_position
		var near := cp.distance_to(main.ship.position) + float(o["rim"]) * main.planet_k[i] + (60.0 if landing else 0.0)
		var dc := cp.distance_to(n.position)
		if dc < near and dc > 0.001:
			n.position = cp + (n.position - cp) / dc * near
	# the probe's scanner cameras (along -Z) look out sideways from its orbit and a little down at the planet, so
	# they show in profile from the ship riding below; the others face along their way
	var tang := (ob["v"] as Vector3) * cos(a) - (ob["u"] as Vector3) * sin(a)
	var look := n.position + tang * signf(float(ob["w"]))
	if o["kind"] == "survey":
		look = n.position - dirn.cross(tang) - dirn * 0.6
	if n.is_inside_tree() and n.position.distance_to(look) > 0.01:
		n.look_at(look, dirn)


## Main._fly: the station within docking reach, as its own port (Data.station; the user, 2026-12-23: "When you dock on
## a station why does it send you to a planet", "The stations are their own shop"): the dock key, docking, pirates
## holding off; -1 if none.
func dock_market(p: Vector3) -> int:
	for o: Dictionary in main._nb_stations if main._nb(p) else outposts:
		if int(o.get("port", -1)) >= 0 and p.distance_to(o["pos"]) < float(o["rim"]) + 70.0:
			return o["port"]
	return -1


## The outposts entry of station port p ({} if none).
func outpost_of(p: int) -> Dictionary:
	for o in outposts:
		if int(o.get("port", -1)) == p:
			return o
	return {}


## The station port serving system s's capital (-1 none).
func _station_port(s: int) -> int:
	for p in Data.stations():
		if int(Data.station(p)["system"]) == s:
			return p
	return -1


## Main._push_out: keeps n outside every station's rim on the plane (the satellites are too small to matter).
func push(n: Node3D, pad: float, among := outposts) -> void:
	if absf(n.position.y) > 60.0 or (n == main.ship and main.ship.sphere):
		return
	for o in among:
		if not String(o["kind"]).ends_with("station"):
			continue
		var d: Vector3 = n.position - (o["pos"] as Vector3)
		d.y = 0.0
		var r := float(o["rim"]) + pad
		var l := d.length()
		if l < r:
			n.position += (d / l if l > 0.01 else Vector3.RIGHT) * (r - l)


## The spice convoy nearest p within reach, on its route (not off chasing): [group, a point `ahead` along its way,
## its heading], or [] (Traffic's pirates wait off that point for it).
func spice_ahead(p: Vector3, reach: float, ahead: float) -> Array:
	var best: Array = []
	var bd := reach
	for g in groups:
		if g["kind"] != "spice" or g["free"] != Vector3.INF:
			continue
		var d := (g["p"] as Vector3).distance_to(p)
		if d < bd:
			var at := _at(routes[g["route"]], float(g["d"]) + float(g["dir"]) * ahead)
			bd = d
			best = [g, at[0], (at[1] as Vector3) * float(g["dir"])]
	return best


## For the perf line: groups, ships, full models now.
func counts() -> Vector3i:
	var ships := 0
	for g in groups:
		ships += (g["members"] as Array).size()
	return Vector3i(groups.size(), ships, _near_count)
