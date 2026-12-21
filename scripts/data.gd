class_name Data
extends RefCounted
## Fixed tables: goods, planets, upgrades. All names and numbers are placeholders (Claude's picks).

const GOODS := [
	{"name": "Water", "base": 24, "color": Color(0.45, 0.75, 0.95)},
	{"name": "Spice", "base": 140, "color": Color(0.95, 0.5, 0.12)},
	{"name": "Ore", "base": 45, "color": Color(0.62, 0.56, 0.5)},
	{"name": "Silk", "base": 95, "color": Color(0.88, 0.42, 0.72)},
	{"name": "Parts", "base": 75, "color": Color(0.5, 0.78, 0.55)},
	{"name": "Glass", "base": 60, "color": Color(0.55, 0.95, 0.92)},
	{"name": "Relics", "base": 240, "color": Color(0.98, 0.85, 0.3)},
]

# Solar systems spread over the flight plane, each a star with planets close round it: trips between
# systems are the long legs, hops inside one are short. Each system leans to a trade (what its planets
# make), and no planet wants what another planet of its own system makes, so the money is between systems.
# pos: the star's place on the plane; star: its radius; col: its light, corona and far-off point;
# hot / cool: its surface, from the bright middle of the disc to the dim edge and the dark cells;
# flow: how fast its surface churns (2026-12-20, Claude's picks: a yellow sun, a small hot blue-white one,
# a big slow red one and a pale white one).
const SYSTEMS := [
	{"name": "Khamsin", "pos": Vector2(-1170, 765), "star": 80.0, "col": Color(1.0, 0.8, 0.5),
		"hot": Color(1.0, 0.95, 0.75), "cool": Color(0.95, 0.42, 0.1), "flow": 1.0},
	{"name": "Haboob", "pos": Vector2(1070, 1070), "star": 58.0, "col": Color(0.66, 0.8, 1.0),
		"hot": Color(0.92, 0.97, 1.0), "cool": Color(0.3, 0.5, 1.0), "flow": 1.6},
	{"name": "Simoom", "pos": Vector2(-970, -1380), "star": 108.0, "col": Color(1.0, 0.45, 0.25),
		"hot": Color(1.0, 0.72, 0.4), "cool": Color(0.6, 0.1, 0.04), "flow": 0.55},
	{"name": "Harmattan", "pos": Vector2(1275, -1070), "star": 72.0, "col": Color(1.0, 0.94, 0.82),
		"hot": Color(1.0, 1.0, 0.95), "cool": Color(0.92, 0.66, 0.4), "flow": 0.8},
]

# system: which star it circles; angle (degrees) and orbit place it round that star.
# cheap: goods made there (about half price); dear: goods wanted there (about 1.75x).
# look: how the planet is drawn (2026-12-20, Claude's picks after the user's "different atmospheres, oceans, etc."):
#   kind   how tools/bake_planets.gd paints its surface (desert, glass, ice, gas, ocean, rock, lava, salt)
#   land   colour ramp from low ground to high; seed: its own noise
#   sea    share of the surface under liquid (0 none), deep and shallow colours; liquid: water, glass, acid
#          (all shiny) or lava (glows); caps: polar ice reach (0 none); craters: how many
#   clouds cover 0-1 (0 none) and colour; storms: [latitude, longitude, size] in degrees (they turn and drift
#          in the cloud layer, after Atlas's hurricanes); atmo: rim and haze colour, strength (0 airless), shell thickness
#          as a share of the radius; dot: its colour on the star chart
# Colours are baked once into assets/planets/<name>_surface.png and _clouds.png (re-run the bake after a change);
# only the cloud drift, the rim against the sun and the shine or glow of liquid are live in the shaders.
const PLANETS := [
	# Khamsin (home): spice and glass
	{"name": "Zahra", "system": 0, "angle": 10.0, "orbit": 300.0, "radius": 60.0, "cheap": [1], "dear": [0, 4],
		"look": {"kind": "desert", "seed": 11, "dot": Color(0.95, 0.62, 0.3),
			"land": [Color(0.55, 0.24, 0.1), Color(0.8, 0.45, 0.18), Color(0.93, 0.7, 0.4), Color(0.98, 0.86, 0.62)],
			"sea": 0.0, "caps": 0.045, "craters": 0,
			"clouds": 0.28, "cloud_col": Color(1.0, 0.92, 0.8), "storms": [[18.0, 40.0, 33.0], [-26.0, 200.0, 24.0]],
			"atmo": Color(1.0, 0.68, 0.38), "atmo_k": 0.75, "atmo_thick": 0.07}},
	{"name": "Ennedi", "system": 0, "angle": 230.0, "orbit": 430.0, "radius": 72.0, "cheap": [5], "dear": [3, 0],
		"look": {"kind": "glass", "seed": 23, "dot": Color(0.4, 0.72, 0.72),
			"land": [Color(0.16, 0.1, 0.08), Color(0.36, 0.2, 0.12), Color(0.7, 0.42, 0.2), Color(0.86, 0.66, 0.4)],
			"sea": 0.34, "sea_deep": Color(0.03, 0.12, 0.14), "sea_shallow": Color(0.18, 0.5, 0.5), "liquid": "glass",
			"caps": 0.0, "craters": 0, "clouds": 0.0,
			"atmo": Color(0.62, 0.48, 1.0), "atmo_k": 0.45, "atmo_thick": 0.05}},
	# Haboob: water and silk
	{"name": "Kesh", "system": 1, "angle": 190.0, "orbit": 280.0, "radius": 48.0, "cheap": [0], "dear": [1, 2],
		"look": {"kind": "ice", "seed": 31, "dot": Color(0.82, 0.92, 1.0),
			"land": [Color(0.52, 0.66, 0.8), Color(0.74, 0.85, 0.94), Color(0.93, 0.96, 1.0), Color(1.0, 1.0, 1.0)],
			"sea": 0.14, "sea_deep": Color(0.04, 0.1, 0.24), "sea_shallow": Color(0.16, 0.36, 0.55), "liquid": "water",
			"caps": 0.0, "craters": 6,
			"clouds": 0.35, "cloud_col": Color(0.95, 0.98, 1.0), "storms": [[-30.0, 120.0, 30.0]],
			"atmo": Color(0.45, 0.7, 1.0), "atmo_k": 0.9, "atmo_thick": 0.08}},
	{"name": "Ourika", "system": 1, "angle": 300.0, "orbit": 400.0, "radius": 55.0, "cheap": [3], "dear": [6, 1],
		"look": {"kind": "gas", "seed": 41, "dot": Color(0.9, 0.55, 0.72), "bands": 9.0,
			"land": [Color(0.36, 0.14, 0.3), Color(0.72, 0.34, 0.52), Color(0.95, 0.62, 0.68), Color(1.0, 0.88, 0.82)],
			"sea": 0.0, "caps": 0.0, "craters": 0, "spot": Color(1.0, 0.95, 0.9),
			"clouds": 0.3, "cloud_col": Color(1.0, 0.82, 0.86), "storms": [[22.0, 0.0, 27.0], [-15.0, 160.0, 21.0]],
			"atmo": Color(1.0, 0.45, 0.75), "atmo_k": 1.3, "atmo_thick": 0.12}},
	{"name": "Nefta", "system": 1, "angle": 70.0, "orbit": 360.0, "radius": 62.0, "cheap": [0, 3], "dear": [2, 6],
		"look": {"kind": "ocean", "seed": 53, "dot": Color(0.3, 0.75, 0.78),
			"land": [Color(0.7, 0.56, 0.34), Color(0.6, 0.38, 0.2), Color(0.42, 0.36, 0.2), Color(0.86, 0.78, 0.6)],
			"sea": 0.7, "sea_deep": Color(0.02, 0.14, 0.22), "sea_shallow": Color(0.1, 0.55, 0.58), "liquid": "water",
			"caps": 0.035, "craters": 0,
			"clouds": 0.5, "cloud_col": Color(1.0, 1.0, 1.0), "storms": [[16.0, 30.0, 36.0], [-18.0, 150.0, 30.0], [28.0, 260.0, 24.0]],
			"atmo": Color(0.35, 0.85, 0.95), "atmo_k": 1.0, "atmo_thick": 0.09}},
	# Simoom: ore and parts
	{"name": "Siwa", "system": 2, "angle": 40.0, "orbit": 320.0, "radius": 65.0, "cheap": [4, 2], "dear": [1],
		"look": {"kind": "rock", "seed": 61, "dot": Color(0.62, 0.68, 0.5),
			"land": [Color(0.2, 0.22, 0.18), Color(0.38, 0.4, 0.32), Color(0.56, 0.55, 0.46), Color(0.74, 0.7, 0.6)],
			"sea": 0.16, "sea_deep": Color(0.12, 0.2, 0.04), "sea_shallow": Color(0.42, 0.55, 0.12), "liquid": "acid",
			"caps": 0.0, "craters": 40,
			"clouds": 0.18, "cloud_col": Color(0.86, 0.9, 0.62), "storms": [[20.0, 90.0, 24.0]],
			"atmo": Color(0.8, 0.95, 0.4), "atmo_k": 0.55, "atmo_thick": 0.06}},
	{"name": "Tamar", "system": 2, "angle": 180.0, "orbit": 420.0, "radius": 70.0, "cheap": [2], "dear": [5, 0],
		"look": {"kind": "lava", "seed": 71, "dot": Color(0.95, 0.38, 0.15),
			"land": [Color(0.05, 0.03, 0.03), Color(0.14, 0.08, 0.06), Color(0.3, 0.16, 0.1), Color(0.46, 0.3, 0.22)],
			"sea": 0.07, "sea_deep": Color(1.0, 0.45, 0.06), "sea_shallow": Color(1.0, 0.78, 0.3), "liquid": "lava",
			"glow": Color(1.0, 0.42, 0.08),
			"caps": 0.0, "craters": 0,
			"clouds": 0.3, "cloud_col": Color(0.22, 0.16, 0.14), "storms": [[10.0, 60.0, 33.0], [-24.0, 220.0, 27.0]],
			"atmo": Color(1.0, 0.3, 0.12), "atmo_k": 0.9, "atmo_thick": 0.08}},
	# Harmattan (far): relics
	{"name": "Hadra", "system": 3, "angle": 150.0, "orbit": 310.0, "radius": 50.0, "cheap": [6], "dear": [4, 3],
		"look": {"kind": "salt", "seed": 83, "dot": Color(0.95, 0.92, 0.84),
			"land": [Color(0.42, 0.36, 0.3), Color(0.74, 0.68, 0.58), Color(0.92, 0.88, 0.8), Color(1.0, 0.98, 0.94)],
			"sea": 0.0, "caps": 0.0, "craters": 70, "clouds": 0.0,
			"atmo": Color(0, 0, 0), "atmo_k": 0.0, "atmo_thick": 0.0}},
	{"name": "Dakhla", "system": 3, "angle": 320.0, "orbit": 420.0, "radius": 66.0, "cheap": [6], "dear": [5, 4],
		"look": {"kind": "gas", "seed": 97, "dot": Color(0.88, 0.74, 0.5), "bands": 13.0,
			"land": [Color(0.42, 0.24, 0.12), Color(0.72, 0.5, 0.28), Color(0.9, 0.76, 0.52), Color(0.98, 0.93, 0.8)],
			"sea": 0.0, "caps": 0.0, "craters": 0, "spot": Color(0.65, 0.28, 0.12),
			"clouds": 0.3, "cloud_col": Color(1.0, 0.92, 0.75), "storms": [[-20.0, 300.0, 30.0]],
			"atmo": Color(1.0, 0.8, 0.42), "atmo_k": 1.1, "atmo_thick": 0.11}},
]

# how far from a star its system reaches (encounters are rarer inside; the chart draws this)
const SYSTEM_REACH := 560.0
const WORLD_EDGE := 2600.0

const UPGRADE_KEYS := ["hold", "hull", "engine", "guns"]
const UPGRADE_ICONS := {"hold": "crate", "hull": "hull", "engine": "engine", "guns": "fire"}
const UPGRADE_COSTS := {
	"hold": [500, 1100, 2300, 4200],
	"hull": [400, 900, 1900, 3600],
	"engine": [600, 1300, 2600, 4800],
	"guns": [450, 1000, 2100, 3900],
}

# Hulls you can fly, bought at any port's shipyard (Trade Winds style). Base values; the four upgrades stack on
# top (+15 hold, +40 hull, +9 speed, +6 guns a level) and carry over when you change hull. model: the glb in
# assets/models/ships/ (the user's turnaround sheets); size: its largest dimension in m (tools/fleet_ships.py).
# Names, stats and prices are Claude's picks (2026-12-20). The pirates fly PIRATE_MODEL, never for sale.
# engine: the glow at its nozzles (scripts/fx/engine_glow.gd; the user's ask, looks Claude's picks 2026-12-20):
#   style jet (tight plume), flare (wide flickering fan), pulse (throbbing knots), ring (a glowing ring);
#   col the glow, core the hot middle; nozzles: places on the model (m, nose -Z), read off its rear view with
#   tools/engine_probe.gd; size: nozzle radius (m); len: plume at full throttle (m); ring: ring radius (m).
const HULLS := [
	{"name": "Drifter", "model": "dune_ship", "size": 6.0, "hold": 20, "hull": 100, "speed": 40, "guns": 10, "price": 0,
		"engine": {"style": "flare", "col": Color(1.0, 0.55, 0.16), "core": Color(1.0, 0.9, 0.6), "size": 0.28, "len": 3.2,
			"nozzles": [Vector3(-0.77, 0.3, 2.8), Vector3(0.77, 0.3, 2.8), Vector3(-0.77, -0.33, 2.8), Vector3(0.77, -0.33, 2.8)]}},
	{"name": "Mantle", "model": "flying_wing_dropship", "size": 7.0, "hold": 40, "hull": 120, "speed": 38, "guns": 10, "price": 2500,
		"engine": {"style": "jet", "col": Color(0.2, 1.0, 0.6), "core": Color(0.85, 1.0, 0.9), "size": 0.32, "len": 4.5,
			"nozzles": [Vector3(-0.96, 0.08, 2.4), Vector3(0.96, 0.08, 2.4)]}},
	{"name": "Lancer", "model": "twin_hull_gunship", "size": 7.0, "hold": 26, "hull": 160, "speed": 44, "guns": 18, "price": 3500,
		"engine": {"style": "pulse", "col": Color(0.85, 0.3, 1.0), "core": Color(1.0, 0.85, 1.0), "size": 0.3, "len": 4.2,
			"nozzles": [Vector3(-1.05, 0.38, 3.35), Vector3(1.05, 0.38, 3.35), Vector3(-1.05, -0.43, 3.35), Vector3(1.05, -0.43, 3.35)]}},
	{"name": "Barge", "model": "monolith_cruiser", "size": 14.0, "hold": 75, "hull": 200, "speed": 30, "guns": 8, "price": 6000,
		"engine": {"style": "flare", "col": Color(1.0, 0.36, 0.08), "core": Color(1.0, 0.8, 0.45), "size": 0.45, "len": 6.5,
			"nozzles": [Vector3(0.0, -0.05, 7.05), Vector3(0.0, -0.7, 7.05)]}},
	# RETIRED from the shipyard (2026-12-21): the Wheel's model is now the gates' long tube (scripts/gates.gd). The row
	# stays, so hull numbers (RunState.kind) keep their places; for_sale() skips it.
	{"name": "Wheel", "retired": true, "model": "spacing_guild", "size": 13.0, "hold": 90, "hull": 150, "speed": 32, "guns": 10, "price": 8500,
		"engine": {"style": "ring", "col": Color(0.6, 0.45, 1.0), "core": Color(0.92, 0.88, 1.0), "size": 0.45, "len": 7.0,
			"ring": 4.8, "nozzles": [Vector3(0.0, 0.0, 35.0)]}},
	{"name": "Veil", "model": "bene_gesserit", "size": 6.5, "hold": 22, "hull": 180, "speed": 58, "guns": 14, "price": 9000,
		"engine": {"style": "jet", "col": Color(0.3, 0.55, 1.0), "core": Color(0.9, 0.95, 1.0), "size": 0.2, "len": 6.0,
			"nozzles": [Vector3(0.0, -0.1, 3.15)]}},
	{"name": "Regent", "model": "imperial", "size": 9.0, "hold": 55, "hull": 200, "speed": 50, "guns": 16, "price": 13000,
		"engine": {"style": "jet", "col": Color(1.0, 0.85, 0.5), "core": Color(1.0, 1.0, 0.92), "size": 0.34, "len": 5.0,
			"nozzles": [Vector3(-0.92, 0.46, 4.4), Vector3(0.92, 0.46, 4.4), Vector3(-0.92, -0.92, 4.4), Vector3(0.92, -0.92, 4.4)]}},
]
const PIRATE_MODEL := "harkonnen"
# the pirates' engines: harsh red, four round nozzles
const PIRATE_ENGINE := {"style": "jet", "col": Color(1.0, 0.16, 0.08), "core": Color(1.0, 0.7, 0.5), "size": 0.4, "len": 4.0,
	"nozzles": [Vector3(-1.03, 0.69, 3.9), Vector3(1.03, 0.69, 3.9), Vector3(-1.03, -0.69, 3.9), Vector3(1.03, -0.69, 3.9)]}
const TRADER_MODELS := ["flying_wing_dropship", "twin_hull_gunship", "imperial"]
# a hull you leave is taken back for this share of its price
const TRADE_IN := 0.5


## Can hull h be bought at a shipyard (not a retired row)?
static func for_sale(h: int) -> bool:
	return not bool(HULLS[h].get("retired", false))


static func hull_stat(h: int, k: String) -> int:
	return int(HULLS[h][k])


## The engine glow row for a fleet model: its hull's row, or the pirates' (scripts/fx/engine_glow.gd).
static func engine_for(model: String) -> Dictionary:
	if model == PIRATE_MODEL:
		return PIRATE_ENGINE
	for h in HULLS:
		if h["model"] == model:
			return h.get("engine", {})
	return {}


static func system_pos(s: int) -> Vector3:
	var p: Vector2 = SYSTEMS[s]["pos"]
	return Vector3(p.x, 0.0, p.y)


static func star_radius(s: int) -> float:
	return float(SYSTEMS[s]["star"])


static func system_name(s: int) -> String:
	return String(SYSTEMS[s]["name"])


static func planet_system(i: int) -> int:
	return int(PLANETS[i]["system"])


static func planet_pos(i: int) -> Vector3:
	var d: Dictionary = PLANETS[i]
	var a: float = deg_to_rad(float(d["angle"]))
	return system_pos(int(d["system"])) + Vector3(cos(a), 0.0, sin(a)) * float(d["orbit"])


## The system whose reach the point is in, or -1 in open space.
static func system_at(p: Vector3) -> int:
	for s in SYSTEMS.size():
		if Vector2(p.x - system_pos(s).x, p.z - system_pos(s).z).length() < SYSTEM_REACH:
			return s
	return -1


static func planet_radius(i: int) -> float:
	return float(PLANETS[i]["radius"])


static func planet_name(i: int) -> String:
	return String(PLANETS[i]["name"])


static func planet_look(i: int) -> Dictionary:
	return PLANETS[i]["look"]


## The planet's colour on the star chart.
static func planet_color(i: int) -> Color:
	return planet_look(i)["dot"]


static func good_color(g: int) -> Color:
	return GOODS[g]["color"]


static func good_base(g: int) -> int:
	return int(GOODS[g]["base"])


# ---------------------------------------------------------------- the Milky Way: real places to game places
# The one mapping from real galactic positions to the map (the user, 2026-12-21: "the galaxy should be the milky way
# and the systems based on real stars"). Everything placed from the real sky goes through it: the systems' stars,
# the destinations (Sagittarius A*, nebulae, the Crab pulsar) and every star and arm of the galaxy under the plane,
# so things land in the arms they are really in. Real places are given as catalogue values: galactic longitude l
# (degrees; 0 toward the galactic centre, 90 the way the Sun goes round) and distance from the Sun in light years.
# Directions are kept; distance d is squeezed: h(d) = GAL_CORE x f(d) / f(26,700), f(d) = d / GAL_LIN + ln(1 + d / GAL_D0).
# The log term spreads the neighbourhood the systems sit in (Sirius ~18, 300 ly ~320, Betelgeuse ~440, Orion Nebula
# ~670, Deneb ~900, Carina ~1490); the straight term keeps the galaxy's shape further off, so the barred spiral still
# reads from above (a pure log folded the far side into a thin rim). Sagittarius A* is the game's origin (the
# galaxy's core and bulge); the Sun is GAL_CORE toward +z from it, so a ship with heading 0 (forward -z) flies toward
# the core. Seen from above (galactic north = +y), longitude runs anticlockwise: l 90 is -x. Numbers Claude's picks
# (2026-12-21), shared by the system and destination agents.
const GAL_SUN_CORE_LY := 26700.0 # the Sun's real distance from the galactic centre
const GAL_D0 := 100.0 # light years: the near stars spread out over this (a log term)
const GAL_LIN := 2860.0 # light years: and a straight term, so the galaxy far off keeps its shape
const GAL_CORE := 3200.0 # game units from the Sun to Sagittarius A* (the origin)


## Game distance from the Sun for a real distance d (light years).
static func galactic_dist(d_ly: float) -> float:
	return GAL_CORE * _gal_f(d_ly) / _gal_f(GAL_SUN_CORE_LY)


static func _gal_f(d: float) -> float:
	return d / GAL_LIN + log(1.0 + d / GAL_D0)


## The Sun's place on the map.
static func sun_pos() -> Vector3:
	return Vector3(0.0, 0.0, GAL_CORE)


## A real place by galactic longitude (degrees) and distance from the Sun (light years) -> its place on the plane.
static func galactic(l_deg: float, d_ly: float) -> Vector3:
	var l := deg_to_rad(l_deg)
	return sun_pos() + Vector3(-sin(l), 0.0, -cos(l)) * galactic_dist(d_ly)


## A real place given as an offset from the Sun in light years, in the map's axes (x: toward l 270, y: toward l 180,
## i.e. away from the core) -> its place on the plane. The galaxy's generator uses this with galactocentric points.
static func from_sun(v_ly: Vector2) -> Vector3:
	var d := v_ly.length()
	if d < 0.001:
		return sun_pos()
	return sun_pos() + Vector3(v_ly.x, 0.0, v_ly.y) / d * galactic_dist(d)


## A real place given as an offset from the galactic centre in light years (same axes) -> its place on the plane.
static func from_core(v_ly: Vector2) -> Vector3:
	return from_sun(v_ly - Vector2(0.0, GAL_SUN_CORE_LY))


## The other way: a place on the map -> its real offset from the galactic centre in light years (same axes).
static func to_core(p: Vector3) -> Vector2:
	var v := Vector2(p.x, p.z - sun_pos().z)
	var h := v.length()
	if h < 0.001:
		return Vector2(0.0, GAL_SUN_CORE_LY)
	var goal := h / GAL_CORE * _gal_f(GAL_SUN_CORE_LY)
	var d := GAL_LIN * goal # Newton from above (f is concave past its log start)
	for _n in 12:
		d = maxf(d - (_gal_f(d) - goal) / (1.0 / GAL_LIN + 1.0 / (GAL_D0 + d)), 0.0)
	return v / h * d + Vector2(0.0, GAL_SUN_CORE_LY)
