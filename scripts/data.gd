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
# pos: the star's place on the plane; star: its radius; col: its light.
const SYSTEMS := [
	{"name": "Khamsin", "pos": Vector2(-1170, 765), "star": 80.0, "col": Color(1.0, 0.82, 0.55)},
	{"name": "Haboob", "pos": Vector2(1070, 1070), "star": 70.0, "col": Color(0.75, 0.85, 1.0)},
	{"name": "Simoom", "pos": Vector2(-970, -1380), "star": 90.0, "col": Color(1.0, 0.55, 0.35)},
	{"name": "Harmattan", "pos": Vector2(1275, -1070), "star": 75.0, "col": Color(1.0, 0.95, 0.8)},
]

# system: which star it circles; angle (degrees) and orbit place it round that star.
# cheap: goods made there (about half price); dear: goods wanted there (about 1.75x).
const PLANETS := [
	# Khamsin (home): spice and glass
	{"name": "Zahra", "system": 0, "angle": 10.0, "orbit": 300.0, "radius": 60.0,
		"c1": Color(0.78, 0.45, 0.2), "c2": Color(0.98, 0.8, 0.52), "cheap": [1], "dear": [0, 4]},
	{"name": "Ennedi", "system": 0, "angle": 230.0, "orbit": 430.0, "radius": 72.0,
		"c1": Color(0.45, 0.28, 0.12), "c2": Color(0.9, 0.66, 0.3), "cheap": [5], "dear": [3, 0]},
	# Haboob: water and silk
	{"name": "Kesh", "system": 1, "angle": 190.0, "orbit": 280.0, "radius": 48.0,
		"c1": Color(0.55, 0.68, 0.8), "c2": Color(0.95, 0.96, 0.98), "cheap": [0], "dear": [1, 2]},
	{"name": "Ourika", "system": 1, "angle": 300.0, "orbit": 400.0, "radius": 55.0,
		"c1": Color(0.4, 0.22, 0.45), "c2": Color(0.92, 0.6, 0.7), "cheap": [3], "dear": [6, 1]},
	{"name": "Nefta", "system": 1, "angle": 70.0, "orbit": 360.0, "radius": 62.0,
		"c1": Color(0.2, 0.4, 0.45), "c2": Color(0.7, 0.9, 0.85), "cheap": [0, 3], "dear": [2, 6]},
	# Simoom: ore and parts
	{"name": "Siwa", "system": 2, "angle": 40.0, "orbit": 320.0, "radius": 65.0,
		"c1": Color(0.3, 0.36, 0.3), "c2": Color(0.7, 0.75, 0.6), "cheap": [4, 2], "dear": [1]},
	{"name": "Tamar", "system": 2, "angle": 180.0, "orbit": 420.0, "radius": 70.0,
		"c1": Color(0.42, 0.14, 0.08), "c2": Color(0.85, 0.35, 0.2), "cheap": [2], "dear": [5, 0]},
	# Harmattan (far): relics
	{"name": "Hadra", "system": 3, "angle": 150.0, "orbit": 310.0, "radius": 50.0,
		"c1": Color(0.7, 0.62, 0.5), "c2": Color(0.98, 0.95, 0.88), "cheap": [6], "dear": [4, 3]},
	{"name": "Dakhla", "system": 3, "angle": 320.0, "orbit": 420.0, "radius": 66.0,
		"c1": Color(0.5, 0.42, 0.28), "c2": Color(0.85, 0.8, 0.62), "cheap": [6], "dear": [5, 4]},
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
const HULLS := [
	{"name": "Drifter", "model": "dune_ship", "size": 6.0, "hold": 20, "hull": 100, "speed": 40, "guns": 10, "price": 0},
	{"name": "Mantle", "model": "flying_wing_dropship", "size": 7.0, "hold": 40, "hull": 120, "speed": 38, "guns": 10, "price": 2500},
	{"name": "Lancer", "model": "twin_hull_gunship", "size": 7.0, "hold": 26, "hull": 160, "speed": 44, "guns": 18, "price": 3500},
	{"name": "Barge", "model": "monolith_cruiser", "size": 14.0, "hold": 75, "hull": 200, "speed": 30, "guns": 8, "price": 6000},
	{"name": "Wheel", "model": "spacing_guild", "size": 13.0, "hold": 90, "hull": 150, "speed": 32, "guns": 10, "price": 8500},
	{"name": "Veil", "model": "bene_gesserit", "size": 6.5, "hold": 22, "hull": 180, "speed": 58, "guns": 14, "price": 9000},
	{"name": "Regent", "model": "imperial", "size": 9.0, "hold": 55, "hull": 200, "speed": 50, "guns": 16, "price": 13000},
]
const PIRATE_MODEL := "harkonnen"
const TRADER_MODELS := ["flying_wing_dropship", "twin_hull_gunship", "imperial"]
# a hull you leave is taken back for this share of its price
const TRADE_IN := 0.5


static func hull_stat(h: int, k: String) -> int:
	return int(HULLS[h][k])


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


static func good_color(g: int) -> Color:
	return GOODS[g]["color"]


static func good_base(g: int) -> int:
	return int(GOODS[g]["base"])
