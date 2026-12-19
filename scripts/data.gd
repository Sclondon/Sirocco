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

# angle (degrees) and dist place each planet on the flight plane round the star at the origin.
# cheap: goods made there (about half price); dear: goods wanted there (about 1.75x).
const PLANETS := [
	{"name": "Zahra", "angle": 0.0, "dist": 520.0, "radius": 60.0,
		"c1": Color(0.78, 0.45, 0.2), "c2": Color(0.98, 0.8, 0.52), "cheap": [1], "dear": [0, 4]},
	{"name": "Kesh", "angle": 55.0, "dist": 820.0, "radius": 48.0,
		"c1": Color(0.55, 0.68, 0.8), "c2": Color(0.95, 0.96, 0.98), "cheap": [0, 5], "dear": [1, 3]},
	{"name": "Tamar", "angle": 110.0, "dist": 600.0, "radius": 70.0,
		"c1": Color(0.42, 0.14, 0.08), "c2": Color(0.85, 0.35, 0.2), "cheap": [2], "dear": [5, 0]},
	{"name": "Ourika", "angle": 165.0, "dist": 1050.0, "radius": 55.0,
		"c1": Color(0.4, 0.22, 0.45), "c2": Color(0.92, 0.6, 0.7), "cheap": [3], "dear": [2, 6]},
	{"name": "Siwa", "angle": 220.0, "dist": 760.0, "radius": 65.0,
		"c1": Color(0.3, 0.36, 0.3), "c2": Color(0.7, 0.75, 0.6), "cheap": [4, 2], "dear": [1]},
	{"name": "Hadra", "angle": 280.0, "dist": 1300.0, "radius": 50.0,
		"c1": Color(0.7, 0.62, 0.5), "c2": Color(0.98, 0.95, 0.88), "cheap": [6], "dear": [4, 3]},
	{"name": "Ennedi", "angle": 330.0, "dist": 980.0, "radius": 75.0,
		"c1": Color(0.45, 0.28, 0.12), "c2": Color(0.9, 0.66, 0.3), "cheap": [5], "dear": [6, 0]},
]

const UPGRADE_KEYS := ["hold", "hull", "engine", "guns"]
const UPGRADE_ICONS := {"hold": "crate", "hull": "hull", "engine": "engine", "guns": "fire"}
const UPGRADE_COSTS := {
	"hold": [500, 1100, 2300, 4200],
	"hull": [400, 900, 1900, 3600],
	"engine": [600, 1300, 2600, 4800],
	"guns": [450, 1000, 2100, 3900],
}

const STAR_RADIUS := 150.0


static func planet_pos(i: int) -> Vector3:
	var d: Dictionary = PLANETS[i]
	var a: float = deg_to_rad(float(d["angle"]))
	return Vector3(cos(a), 0.0, sin(a)) * float(d["dist"])


static func planet_radius(i: int) -> float:
	return float(PLANETS[i]["radius"])


static func planet_name(i: int) -> String:
	return String(PLANETS[i]["name"])


static func good_color(g: int) -> Color:
	return GOODS[g]["color"]


static func good_base(g: int) -> int:
	return int(GOODS[g]["base"])
