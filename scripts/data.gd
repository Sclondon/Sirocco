class_name Data
extends RefCounted
## Fixed tables: goods, planets, upgrades. All names and numbers are placeholders (Claude's picks).

const GOODS := [ # goods: 0 water, 1 spice, 2 ore, 3 silk, 4 parts (retired), 5 glass, 6 relics, 7 rose, 8 azure, 9 salt, 10 labor (was grain), 11 medicine, 12 gold, 13 carmine (1, 7, 8, 13 the spices)
	{"name": "Water", "base": 24, "color": Color(0.45, 0.75, 0.95)},
	{"name": "Ochre", "base": 250, "color": Color(0.95, 0.5, 0.12), "fuel": 1.0, "grade": 1, "from": "Ochre"},
	{"name": "Ore", "base": 46, "color": Color(0.62, 0.56, 0.5)},
	{"name": "Silk", "base": 115, "color": Color(0.88, 0.42, 0.72)},
	{"name": "Parts", "base": 88, "color": Color(0.5, 0.78, 0.55), "retired": true, "instead": 11}, # retired (the user, 2026-12-23: "Replace parts with salt"): no card; its places go to Organics
	{"name": "Glass", "base": 68, "color": Color(0.55, 0.95, 0.92)},
	{"name": "Relics", "base": 225, "color": Color(0.98, 0.85, 0.3)},
	# the finer spices (the user, 2026-12-22: "we need 3 types of spice from teh 3 spice planets as well, of different
	# grades"): one grade per spice world, after the common Spice above (see SPICES below)
	{"name": "Amaranth", "base": 330, "color": Color(0.92, 0.3, 0.72), "fuel": 1.6, "grade": 2, "from": "Amaranth"},
	{"name": "Cerule", "base": 430, "color": Color(0.35, 0.7, 1.0), "fuel": 2.5, "grade": 3, "from": "Cerule"},
	# four more commodities for the card ranks (the coordinator's ladder for the user's "A 2 is a low value common
	# commodity, higher are rarer", 2026-12-23): Salt, Grain, Organics (was Medicine), Xenon (was Gold) (Cards.RANK_GOOD)
	# Then "Get rid of grain" (the user, 2026-12-23): row 10 is Labor, the 3, with the 3's old price; Salt is the 4 with the
	# 4's, so values by rank are as before. Grain's model is retired in art/goods/retired_deck_v1/, its scene stays in the baker.
	{"name": "Salt", "base": 38, "color": Color(0.92, 0.9, 0.84)},
	{"name": "Labor", "base": 31, "color": Color(0.78, 0.46, 0.28)},
	{"name": "Organics", "base": 150, "color": Color(0.55, 0.9, 0.6)},
	{"name": "Xenon", "base": 195, "color": Color(1.0, 0.78, 0.25)},
	# the fourth spice (the user, 2026-12-23: "There should be 4 spice producing planets one for each faction at the start",
	# "The new space should replace relic as a face card"): Karst's, from Solferine, the Ace (named after its world, the user, 2026-12-23: "Amaranth and Solferine")
	{"name": "Solferine", "base": 560, "color": Color(0.72, 0.08, 0.16), "fuel": 3.5, "grade": 4, "from": "Solferine"},
]

# The map: twelve great houses, the imperial world and our own Solar System (the user, 2026-12-21: "Lets have 12
# systems that make up the great houses and an imperial world. Earth and our system should be added as well", then
# "the galaxy should be the milky way and the systems based on real stars", then "yes the center of the milky way is
# the center of the map" and "Their positions should be accurate"). Every system sits on a real star, cluster or
# star-forming region AT ITS REAL PLACE: galactic longitude l, latitude b and distance ly from the Sun (looked up
# 2026-12-21: Reid et al. 2019 maser parallaxes, Baumgardt & Vasiliev 2021 for the globular clusters, Gaia-era papers
# for the stars; sources in DESIGN.md "The map"), carried onto the map by Data.galactic(l, ly x cos b) (Sagittarius A*
# at the origin, the Sun GAL_CORE toward +z, distance squeezed), all on one plane (the real height ly x sin b is not
# drawn: the layers were taken out, 2026-12-23). Nothing is placed by hand: to spread the systems round the core, Claude
# picked objects across the whole disc (the far side of the core, the Perseus and Outer arms, Norma) and globular
# clusters, keeping every two systems 1450+ apart and clear of the bulge (Claude's picks). The houses moved
# to these stars from their first, near ones (Alpha Centauri, Vega...); Sol stays on the Sun.
# A system is named for the house that holds it (the houses, their trades and colours are in DESIGN.md "### Houses",
# from the concept agent); the Solar System keeps its real names; the systems with no house have
# made-up names in the same style. The real object's name ("real") is shown small on the star chart only. Each house
# leans to a trade (what its markets make); the money is between systems.
# l, b, ly: the real object (degrees, degrees, light years); star: its radius; reach: how far its planets go (the
# chart's ring, encounters); col: its light, corona and far-off point; hot / cool: its surface, from the bright middle
# of the disc to the dim edge and the dark cells; flow: how fast its surface churns; pair: a companion star, scenery
# only (no catching, no collision): its radius, colours and place off the main star, out of the plane (it swells and
# shrinks with it). For a cluster or a nebula the star drawn is one of its stars, its look Claude's pick.
# One plane (2026-12-23): names were traded between places so each faction's houses lie near its seat (the
# coordinator's call, the user's factions kept): a name keeps its planets, moons, stations, house look, stock and spice
# world; the place keeps its real object, position and star. Each name now stands where the second one stood before:
# Rusk - Aurelline, Solenne - Verdane, Rhime - Sable, Lirr - Rusk, Sable - Solenne, Verdane - Fenn, Aurelline - Orrin,
# Fenn - Rhime, Orrin - Lirr.
# Then Lirr and Astrel traded places the same way (2026-12-29), when the user had the two houses swap sides ("Swap em"),
# so each still lies by its own seat and the map's ground is as it was.
const SYSTEMS := [
	{"name": "Ossuren", "real": "Rho Cassiopeiae", "type": "yellow hypergiant", "house": true, "l": 115.301, "b": -4.525, "ly": 9200.0,
		"star": 115.0, "reach": 500.0, "col": Color(1.0, 0.86, 0.58),
		"hot": Color(1.0, 0.95, 0.74), "cool": Color(0.92, 0.46, 0.12), "flow": 0.6},
	{"name": "Vael", "real": "NGC 3603", "type": "young massive cluster", "house": true, "l": 291.594, "b": -0.512, "ly": 23500.0,
		"star": 74.0, "reach": 480.0, "col": Color(0.72, 0.82, 1.0),
		"hot": Color(0.94, 0.97, 1.0), "cool": Color(0.36, 0.52, 1.0), "flow": 1.5},
	{"name": "Karst", "real": "Westerlund 1", "type": "young massive cluster: red supergiant W26", "house": true, "l": 339.546, "b": -0.401, "ly": 13500.0,
		"star": 150.0, "reach": 600.0, "col": Color(1.0, 0.45, 0.24),
		"hot": Color(1.0, 0.66, 0.36), "cool": Color(0.55, 0.08, 0.03), "flow": 0.4},
	{"name": "Aurelline", "real": "NGC 2298", "type": "globular cluster", "house": true, "l": 245.630, "b": -16.000, "ly": 35225.0,
		"star": 88.0, "reach": 520.0, "col": Color(1.0, 0.88, 0.64),
		"hot": Color(1.0, 0.95, 0.8), "cool": Color(0.9, 0.5, 0.16), "flow": 0.9},
	{"name": "Nacre", "real": "Sh2-269", "type": "HII region, Perseus arm", "house": true, "l": 196.455, "b": -1.672, "ly": 13500.0,
		"star": 70.0, "reach": 480.0, "col": Color(0.84, 0.9, 1.0),
		"hot": Color(0.96, 0.98, 1.0), "cool": Color(0.5, 0.62, 1.0), "flow": 1.3,
		"pair": {"r": 11.0, "at": Vector3(170.0, 95.0, 110.0), "col": Color(0.9, 0.94, 1.0),
			"hot": Color(1.0, 1.0, 1.0), "cool": Color(0.72, 0.8, 1.0)}},
	{"name": "Rusk", "real": "G097.53+03.18", "type": "star-forming region, Outer arm", "house": true, "l": 97.53, "b": 3.18, "ly": 24526.0,
		"star": 100.0, "reach": 560.0, "col": Color(1.0, 0.96, 0.88),
		"hot": Color(1.0, 1.0, 0.96), "cool": Color(0.94, 0.72, 0.46), "flow": 0.8},
	{"name": "Astrel", "real": "NGC 5286", "type": "globular cluster: old red giants", "house": true, "l": 311.610, "b": 10.570, "ly": 38160.0,
		"star": 120.0, "reach": 500.0, "col": Color(1.0, 0.6, 0.32),
		"hot": Color(1.0, 0.8, 0.5), "cool": Color(0.72, 0.22, 0.05), "flow": 0.6},
	{"name": "Verdane", "real": "G240.31+00.07", "type": "star-forming region, Perseus arm", "house": true, "l": 240.310, "b": 0.070, "ly": 17441.0,
		"star": 60.0, "reach": 490.0, "col": Color(0.8, 0.88, 1.0),
		"hot": Color(0.96, 0.98, 1.0), "cool": Color(0.5, 0.62, 1.0), "flow": 1.2},
	{"name": "Corith", "real": "LBV 1806-20", "type": "luminous blue variable", "house": false, "imperial": true, "l": 9.997, "b": -0.245, "ly": 28400.0,
		"star": 95.0, "reach": 540.0, "col": Color(0.84, 0.9, 1.0),
		"hot": Color(0.97, 0.98, 1.0), "cool": Color(0.52, 0.62, 1.0), "flow": 1.1},
	{"name": "Lirr", "real": "W51", "type": "massive star-forming region", "house": true, "l": 49.49, "b": -0.38, "ly": 17600.0,
		"star": 70.0, "reach": 480.0, "col": Color(0.76, 0.85, 1.0),
		"hot": Color(0.94, 0.97, 1.0), "cool": Color(0.42, 0.56, 1.0), "flow": 1.3,
		"pair": {"r": 52.0, "at": Vector3(-150.0, 60.0, 140.0), "col": Color(1.0, 0.72, 0.42),
			"hot": Color(1.0, 0.86, 0.6), "cool": Color(0.82, 0.36, 0.1)}},
	{"name": "Rhime", "real": "Eta Carinae", "type": "LBV hypergiant + O/WR", "house": true, "l": 287.597, "b": -0.630, "ly": 7500.0,
		"star": 140.0, "reach": 540.0, "col": Color(0.86, 0.9, 1.0),
		"hot": Color(0.96, 0.97, 1.0), "cool": Color(0.75, 0.42, 0.5), "flow": 2.2,
		"pair": {"r": 60.0, "at": Vector3(200.0, 110.0, 170.0), "col": Color(0.7, 0.82, 1.0),
			"hot": Color(0.94, 0.97, 1.0), "cool": Color(0.4, 0.55, 1.0)}},
	{"name": "Solenne", "real": "G075.29+01.32", "type": "star-forming region, Outer arm", "house": true, "l": 75.29, "b": 1.32, "ly": 30204.0,
		"star": 76.0, "reach": 600.0, "col": Color(0.66, 0.78, 1.0),
		"hot": Color(0.9, 0.95, 1.0), "cool": Color(0.3, 0.45, 1.0), "flow": 1.8},
	{"danger": 1.8, "name": "Sable", "real": "G031.24-00.11", "type": "star-forming region, Perseus arm", "house": true, "l": 31.24, "b": -0.11, "ly": 42921.0,
		"star": 140.0, "reach": 620.0, "col": Color(0.92, 0.95, 1.0),
		"hot": Color(1.0, 1.0, 1.0), "cool": Color(0.6, 0.7, 1.0), "flow": 0.7},
	{"name": "Sol", "real": "the Sun", "type": "G2 V", "house": false, "sol": true, "l": 0.0, "b": 0.0, "ly": 0.0,
		"star": 70.0, "reach": 820.0, "col": Color(1.0, 0.92, 0.78),
		"hot": Color(1.0, 0.97, 0.82), "cool": Color(0.97, 0.52, 0.16), "flow": 1.0},
	# globular clusters with no house (made-up names, Claude's picks)
	{"name": "Ivren", "real": "IC 1257", "type": "globular cluster", "house": false, "l": 16.540, "b": 15.150, "ly": 81539.0,
		"star": 90.0, "reach": 500.0, "col": Color(1.0, 0.78, 0.5),
		"hot": Color(1.0, 0.9, 0.66), "cool": Color(0.85, 0.36, 0.1), "flow": 0.7},
	{"name": "Calder", "real": "NGC 5634", "type": "globular cluster", "house": false, "l": 342.210, "b": 49.260, "ly": 82191.0,
		"star": 66.0, "reach": 440.0, "col": Color(0.74, 0.84, 1.0),
		"hot": Color(0.94, 0.97, 1.0), "cool": Color(0.4, 0.55, 1.0), "flow": 1.4},
	{"name": "Thessa", "real": "NGC 6426", "type": "globular cluster", "house": false, "l": 28.090, "b": 16.230, "ly": 67188.0,
		"star": 105.0, "reach": 480.0, "col": Color(1.0, 0.62, 0.36),
		"hot": Color(1.0, 0.8, 0.52), "cool": Color(0.7, 0.2, 0.05), "flow": 0.5},
	{"name": "Ombral", "real": "NGC 6356", "type": "globular cluster", "house": false, "l": 6.720, "b": 10.220, "ly": 49250.0,
		"star": 80.0, "reach": 460.0, "col": Color(1.0, 0.9, 0.7),
		"hot": Color(1.0, 0.97, 0.84), "cool": Color(0.9, 0.55, 0.2), "flow": 0.9},
	{"name": "Fenn", "real": "G048.60+00.02", "type": "star-forming region, Perseus arm", "house": false, "l": 48.60, "b": 0.02, "ly": 35075.0,
		"star": 110.0, "reach": 420.0, "col": Color(1.0, 0.94, 0.8),
		"hot": Color(1.0, 0.98, 0.9), "cool": Color(0.92, 0.6, 0.3), "flow": 0.8,
		"pair": {"r": 26.0, "at": Vector3(-210.0, 120.0, -90.0), "col": Color(1.0, 0.97, 0.9),
			"hot": Color(1.0, 1.0, 0.95), "cool": Color(0.95, 0.75, 0.5)}},
	{"name": "Yarrow", "real": "BH 176", "type": "globular cluster", "house": false, "l": 328.410, "b": 4.340, "ly": 61643.0,
		"star": 110.0, "reach": 480.0, "col": Color(1.0, 0.7, 0.4),
		"hot": Color(1.0, 0.86, 0.58), "cool": Color(0.78, 0.26, 0.06), "flow": 0.6},
	{"name": "Sedge", "real": "Pal 1", "type": "globular cluster", "house": false, "l": 130.060, "b": 19.030, "ly": 36203.0,
		"star": 70.0, "reach": 440.0, "col": Color(0.7, 0.8, 1.0),
		"hot": Color(0.92, 0.96, 1.0), "cool": Color(0.34, 0.5, 1.0), "flow": 1.5},
	{"name": "Varn", "real": "NGC 5986", "type": "globular cluster", "house": false, "l": 337.020, "b": 13.270, "ly": 33920.0,
		"star": 95.0, "reach": 470.0, "col": Color(1.0, 0.82, 0.56),
		"hot": Color(1.0, 0.93, 0.72), "cool": Color(0.88, 0.42, 0.12), "flow": 0.8},
	{"name": "Ilis", "real": "M54", "type": "globular cluster", "house": false, "l": 5.610, "b": -14.090, "ly": 86431.0,
		"star": 85.0, "reach": 460.0, "col": Color(1.0, 0.66, 0.4),
		"hot": Color(1.0, 0.84, 0.56), "cool": Color(0.74, 0.24, 0.06), "flow": 0.6},
	{"name": "Tamsin", "real": "NGC 1261", "type": "globular cluster", "house": false, "l": 270.540, "b": -52.120, "ly": 53163.0,
		"star": 72.0, "reach": 450.0, "col": Color(0.78, 0.86, 1.0),
		"hot": Color(0.95, 0.98, 1.0), "cool": Color(0.46, 0.6, 1.0), "flow": 1.3},
	{"name": "Orrin", "real": "G007.47+00.05", "type": "star-forming region beyond the core", "house": false, "l": 7.47, "b": 0.05, "ly": 66571.0,
		"star": 86.0, "reach": 460.0, "col": Color(0.62, 0.74, 1.0),
		"hot": Color(0.88, 0.94, 1.0), "cool": Color(0.26, 0.4, 1.0), "flow": 1.7,
		"pair": {"r": 54.0, "at": Vector3(130.0, 70.0, -150.0), "col": Color(0.7, 0.8, 1.0),
			"hot": Color(0.92, 0.96, 1.0), "cool": Color(0.36, 0.5, 1.0)}},
]

# system: which star it circles; angle (degrees) and orbit place it round that star. A moon has parent: its planet's
# index (always earlier in the list), and angle and orbit are round that planet; it is reached, orbited and docked
# like a planet (in the plane). market: false for worlds with no port (you can orbit them, not dock); capital: the
# house's seat. cheap: goods made there (about half price); dear: goods wanted there (about 1.75x).
# dev (0-3): how built up a port is; res (0-3): what the world yields. Together they set what it sells (Data.stock).
# scenery: moons for setting only, tilted out of the plane, no catching, no labels, no collision:
#   [radius, distance from the planet's centre, tilt (degrees, out of the plane), angle round it, the moon whose map it wears]
# ring: [inner, outer (times the radius), tilt degrees] (Saturn only; the user's "no rings" was for the made-up planets)
# look: how the planet is drawn (2026-12-20, Claude's picks after the user's "different atmospheres, oceans, etc."):
#   kind   how tools/bake_planets.gd paints its surface (desert, glass, ice, gas, ocean, rock, lava, salt, earth)
#   land   colour ramp from low ground to high; seed: its own noise; freq: size of its land masses (lower: bigger)
#   sea    share of the surface under liquid (0 none), deep and shallow colours; liquid: water, glass, acid
#          (all shiny) or lava (glows); caps: polar ice reach (0 none); craters: how many; crack: ice crack colour
#   bands, spot, spot_k: a gas giant's bands and its one big storm (spot_k 0: none)
#   clouds cover 0-1 (0 none) and colour; storms: [latitude, longitude, size] in degrees (they turn and drift
#          in the cloud layer, after Atlas's hurricanes); atmo: rim and haze colour, strength (0 airless), shell thickness
#          as a share of the radius; dot: its colour on the star chart; res: map width (default 1024; small moons 512)
# Colours are baked once into assets/planets/<name>_surface.png and _clouds.png (re-run the bake after a change);
# only the cloud drift, the rim against the sun and the shine or glow of liquid are live in the shaders.
const PLANETS := [
	# 0-1 Ossuren (Rho Cassiopeiae, a yellow hypergiant, home): spice and glass
	{"name": "Zahra", "dev": 3, "res": 3, "system": 0, "angle": 10.0, "orbit": 300.0, "radius": 60.0, "capital": true, "cheap": [2], "dear": [0, 4],
		"look": {"gen": {"type": "desert", "plates": 12, "cont": 0.5, "mountains": 0.3, "hills": 0.2, "relief": 0.08, "crags": 0.03, "erg": 0.35, "massif_at": 0.9, "frost": 0.9, "draa_n": 22, "bend": 0.11, "dune_k": 0.4, "slip_k": 0.25, "reg": 0.52, "tone": 0.62, "tone_k": 0.2, "crescents": 0.0, "star_f": 20.0, "rock": Color(0.42, 0.18, 0.08), "salt": Color(0.98, 0.9, 0.74)},
			"kind": "desert", "seed": 11, "dot": Color(0.95, 0.62, 0.3),
			"land": [Color(0.55, 0.24, 0.1), Color(0.8, 0.45, 0.18), Color(0.93, 0.7, 0.4), Color(0.98, 0.86, 0.62)],
			"sea": 0.0, "caps": 0.045, "craters": 0,
			"clouds": 0.28, "cloud_col": Color(1.0, 0.92, 0.8), "storms": [[18.0, 40.0, 33.0], [-26.0, 200.0, 24.0]],
			"atmo": Color(1.0, 0.68, 0.38), "atmo_k": 0.75, "atmo_thick": 0.07}},
	{"name": "Ennedi", "dev": 2, "res": 2, "system": 0, "angle": 230.0, "orbit": 430.0, "radius": 72.0, "cheap": [5], "dear": [3, 0],
		"look": {"gen": {"type": "terra", "plates": 18, "cont": 0.55, "mountains": 0.4, "hills": 0.25, "continents": 0.3, "wet": -0.6, "belts": 0.1, "warm": 0.3, "relief": 0.08, "crags": 0.04, "fine": 0.02, "veg": Color(0.36, 0.2, 0.12), "sand": Color(0.7, 0.42, 0.2), "rock": Color(0.16, 0.1, 0.08), "shelf": Color(0.4, 0.85, 0.8)},
			"kind": "glass", "seed": 23, "dot": Color(0.4, 0.72, 0.72),
			"land": [Color(0.16, 0.1, 0.08), Color(0.36, 0.2, 0.12), Color(0.7, 0.42, 0.2), Color(0.86, 0.66, 0.4)],
			"sea": 0.34, "sea_deep": Color(0.03, 0.12, 0.14), "sea_shallow": Color(0.18, 0.5, 0.5), "liquid": "glass",
			"caps": 0.0, "craters": 0, "clouds": 0.0,
			"atmo": Color(0.62, 0.48, 1.0), "atmo_k": 0.45, "atmo_thick": 0.05}},
	# 2-4 Vael (NGC 3603): water and silk
	{"name": "Kesh", "dev": 2, "res": 2, "system": 1, "angle": 190.0, "orbit": 280.0, "radius": 48.0, "cheap": [0], "dear": [2],
		"look": {"gen": {"type": "ice", "plates": 12, "cont": 0.5, "mountains": 0.4, "hills": 0.22, "relief": 0.05, "crags": 0.02, "leads_n": 8, "lead_w": 0.007, "leads_open": 0.25, "plains": 1.0, "open_at": 0.75, "snow_blue": 0.22, "blue_ice": Color(0.42, 0.66, 0.86), "rock": Color(0.28, 0.3, 0.34)},
			"kind": "ice", "seed": 31, "dot": Color(0.82, 0.92, 1.0),
			"land": [Color(0.52, 0.66, 0.8), Color(0.74, 0.85, 0.94), Color(0.93, 0.96, 1.0), Color(1.0, 1.0, 1.0)],
			"sea": 0.07, "sea_deep": Color(0.04, 0.1, 0.24), "sea_shallow": Color(0.16, 0.36, 0.55), "liquid": "water",
			"caps": 0.0, "craters": 6,
			"clouds": 0.35, "cloud_col": Color(0.95, 0.98, 1.0), "storms": [[-30.0, 120.0, 30.0]],
			"atmo": Color(0.45, 0.7, 1.0), "atmo_k": 0.9, "atmo_thick": 0.08}},
	{"name": "Ourika", "dev": 2, "res": 1, "system": 1, "angle": 300.0, "orbit": 400.0, "radius": 55.0, "cheap": [3], "dear": [6],
		"ring": [1.5, 2.0, 24.0], "ring_tex": "ourika",
		"look": {"gen": {"type": "giant", "bands": 16, "contrast": 0.7, "turb": 0.8, "festoons": 0.5, "curls": 0.8, "edge": 0.1, "streak": 0.12, "polar": 60.0, "polar_col": Color(0.5, 0.24, 0.42), "pearls": 6,
				"hues": [Color(0.98, 0.78, 0.72), Color(0.7, 0.32, 0.55)], "ovals": [[-22.0, 60.0, 5.0, Color(0.98, 0.9, 0.85)], [30.0, 200.0, 3.0, Color(0.55, 0.2, 0.42)]],
				"ring": {"kind": "narrow", "seed": 21, "count": 5}},
			"kind": "gas", "seed": 41, "dot": Color(0.9, 0.55, 0.72), "bands": 9.0,
			"land": [Color(0.36, 0.14, 0.3), Color(0.72, 0.34, 0.52), Color(0.95, 0.62, 0.68), Color(1.0, 0.88, 0.82)],
			"sea": 0.0, "caps": 0.0, "craters": 0, "spot": Color(1.0, 0.95, 0.9),
			"clouds": 0.0, "cloud_col": Color(1.0, 0.82, 0.86), "storms": [[22.0, 0.0, 27.0], [-15.0, 160.0, 21.0]],
			"atmo": Color(1.0, 0.45, 0.75), "atmo_k": 1.3, "atmo_thick": 0.12}},
	{"name": "Nefta", "dev": 3, "res": 3, "system": 1, "angle": 70.0, "orbit": 360.0, "radius": 62.0, "capital": true, "cheap": [0, 3], "dear": [2, 6],
		"look": {"gen": {"type": "terra", "plates": 22, "cont": 0.5, "mountains": 0.35, "hills": 0.22, "continents": 0.22, "wet": 0.05, "belts": 0.38, "relief": 0.05, "crags": 0.02, "fine": 0.02, "veg": Color(0.22, 0.48, 0.22), "sand": Color(0.9, 0.76, 0.52), "rock": Color(0.55, 0.5, 0.45), "shelf": Color(0.32, 0.66, 0.74)},
			"kind": "ocean", "seed": 53, "dot": Color(0.3, 0.75, 0.78),
			"land": [Color(0.7, 0.56, 0.34), Color(0.6, 0.38, 0.2), Color(0.42, 0.36, 0.2), Color(0.86, 0.78, 0.6)],
			"sea": 0.6, "sea_deep": Color(0.03, 0.15, 0.36), "sea_shallow": Color(0.09, 0.4, 0.62), "liquid": "water",
			"caps": 0.035, "craters": 0,
			"clouds": 0.5, "cloud_col": Color(1.0, 1.0, 1.0), "storms": [[16.0, 30.0, 36.0], [-18.0, 150.0, 30.0], [28.0, 260.0, 24.0]],
			"atmo": Color(0.42, 0.68, 1.0), "atmo_k": 0.7, "atmo_thick": 0.09}},
	# 5-6 Karst (Westerlund 1, round its red supergiant: its worlds sit well out): ore and parts
	{"name": "Siwa", "dev": 3, "res": 2, "system": 2, "angle": 40.0, "orbit": 440.0, "radius": 65.0, "capital": true, "cheap": [4, 2], "dear": [5],
		"look": {"gen": {"warm": 0.25, "type": "terra", "plates": 18, "cont": 0.55, "mountains": 0.4, "hills": 0.25, "continents": 0.35, "wet": -0.1, "belts": 0.3, "relief": 0.07, "crags": 0.03, "fine": 0.02, "veg": Color(0.38, 0.42, 0.3), "sand": Color(0.72, 0.68, 0.52), "rock": Color(0.28, 0.3, 0.24), "shelf": Color(0.6, 0.7, 0.3)},
			"kind": "rock", "seed": 61, "dot": Color(0.62, 0.68, 0.5),
			"land": [Color(0.2, 0.22, 0.18), Color(0.38, 0.4, 0.32), Color(0.56, 0.55, 0.46), Color(0.74, 0.7, 0.6)],
			"sea": 0.16, "sea_deep": Color(0.12, 0.2, 0.04), "sea_shallow": Color(0.42, 0.55, 0.12), "liquid": "acid",
			"caps": 0.0, "craters": 40,
			"clouds": 0.18, "cloud_col": Color(0.86, 0.9, 0.62), "storms": [[20.0, 90.0, 24.0]],
			"atmo": Color(0.8, 0.95, 0.4), "atmo_k": 0.55, "atmo_thick": 0.06}},
	{"name": "Tamar", "dev": 2, "res": 2, "system": 2, "angle": 180.0, "orbit": 540.0, "radius": 70.0, "cheap": [2], "dear": [5, 0],
		"look": {"gen": {"type": "lava", "plates": 13, "crust_lift": 1.3, "relief": 0.07, "crags": 0.025, "fine": 0.008, "cont": 0.5, "mountains": 0.3, "hills": 0.09, "volcanoes": 11},
			"kind": "lava", "seed": 71, "dot": Color(0.95, 0.38, 0.15),
			"land": [Color(0.05, 0.03, 0.03), Color(0.14, 0.08, 0.06), Color(0.3, 0.16, 0.1), Color(0.46, 0.3, 0.22)],
			"sea": 0.16, "sea_deep": Color(1.0, 0.45, 0.06), "sea_shallow": Color(1.0, 0.78, 0.3), "liquid": "lava",
			"glow": Color(1.0, 0.42, 0.08),
			"caps": 0.0, "craters": 0,
			"clouds": 0.2, "cloud_col": Color(0.3, 0.24, 0.22), "storms": [[10.0, 60.0, 33.0], [-24.0, 220.0, 27.0]],
			"atmo": Color(1.0, 0.3, 0.12), "atmo_k": 0.9, "atmo_thick": 0.08}},
	# 7-8 Aurelline (NGC 2298): relics, and Amaranth (was Ember), a spice world (its row is under Solenne's)
	{"name": "Hadra", "dev": 2, "res": 1, "system": 3, "angle": 150.0, "orbit": 340.0, "radius": 50.0, "cheap": [6], "dear": [4, 3],
		"look": {"gen": {"type": "desert", "plates": 14, "cont": 0.5, "mountains": 0.3, "hills": 0.2, "relief": 0.1, "crags": 0.04, "erg": -0.6, "massif_at": 0.88, "pans": 0.45, "reg": 0.3, "tone": 0.5, "tone_k": 0.1, "crescents": 0.0, "rock": Color(0.3, 0.25, 0.2), "salt": Color(1, 0.98, 0.94)},
			"kind": "salt", "seed": 83, "dot": Color(0.95, 0.92, 0.84),
			"land": [Color(0.42, 0.36, 0.3), Color(0.74, 0.68, 0.58), Color(0.92, 0.88, 0.8), Color(1.0, 0.98, 0.94)],
			"sea": 0.0, "caps": 0.0, "craters": 70, "clouds": 0.0,
			"atmo": Color(0, 0, 0), "atmo_k": 0.0, "atmo_thick": 0.0}},
	{"name": "Dakhla", "dev": 3, "res": 1, "system": 3, "angle": 320.0, "orbit": 440.0, "radius": 66.0, "capital": true, "cheap": [6], "dear": [5, 4],
		"look": {"gen": {"type": "giant", "bands": 26, "contrast": 1.0, "turb": 1.0, "festoons": 1.0, "curls": 1.0, "edge": 0.08, "pearls": 14, "streak": 0.1,
				"hues": [Color(0.55, 0.58, 0.62), Color(0.96, 0.92, 0.84), Color(0.5, 0.26, 0.16), Color(0.78, 0.6, 0.5)], "polar": 60.0, "polar_col": Color(0.64, 0.58, 0.54), "accent": Color(0.62, 0.34, 0.2),
				"ovals": [[-20.0, 300.0, 9.0, Color(0.82, 0.42, 0.22)], [-34.0, 60.0, 3.5, Color(0.97, 0.94, 0.88)], [-35.0, 130.0, 2.6, Color(0.97, 0.94, 0.88)],
					[-33.0, 200.0, 3.0, Color(0.96, 0.93, 0.86)], [27.0, 160.0, 4.5, Color(0.62, 0.4, 0.28)], [14.0, 30.0, 2.2, Color(0.98, 0.95, 0.9)]]},
			"kind": "gas", "seed": 97, "dot": Color(0.88, 0.74, 0.5), "bands": 13.0,
			"land": [Color(0.42, 0.24, 0.12), Color(0.72, 0.5, 0.28), Color(0.9, 0.76, 0.52), Color(0.98, 0.93, 0.8)],
			"sea": 0.0, "caps": 0.0, "craters": 0, "spot": Color(0.65, 0.28, 0.12),
			"clouds": 0.0, "cloud_col": Color(1.0, 0.92, 0.75), "storms": [[-20.0, 300.0, 30.0]],
			"atmo": Color(1.0, 0.8, 0.42), "atmo_k": 1.1, "atmo_thick": 0.11}},
	# 9-10 Nacre (Sh2-269): water and glass
	{"name": "Corvel", "dev": 3, "res": 3, "system": 4, "angle": 40.0, "orbit": 300.0, "radius": 58.0, "capital": true, "cheap": [0, 5], "dear": [6],
		"look": {"gen": {"warm": 0.18, "sea_deep": Color(0.04, 0.1, 0.22), "sea_shallow": Color(0.2, 0.42, 0.5), "type": "terra", "plates": 20, "cont": 0.5, "mountains": 0.35, "hills": 0.22, "continents": 0.3, "wet": 0.1, "belts": 0.3, "relief": 0.05, "crags": 0.02, "fine": 0.02, "veg": Color(0.7, 0.4, 0.42), "sand": Color(0.92, 0.84, 0.78), "rock": Color(0.5, 0.46, 0.44), "shelf": Color(0.45, 0.72, 0.72)},
			"kind": "ocean", "seed": 101, "dot": Color(0.95, 0.7, 0.72), "freq": 1.6,
			"land": [Color(0.86, 0.62, 0.6), Color(0.74, 0.5, 0.5), Color(0.5, 0.62, 0.5), Color(0.95, 0.9, 0.88)],
			"sea": 0.62, "sea_deep": Color(0.02, 0.12, 0.2), "sea_shallow": Color(0.2, 0.6, 0.56), "liquid": "water",
			"caps": 0.08, "craters": 0,
			"clouds": 0.42, "cloud_col": Color(0.98, 0.96, 0.98), "storms": [[30.0, 80.0, 30.0], [-24.0, 250.0, 26.0]],
			"atmo": Color(0.6, 0.85, 0.9), "atmo_k": 1.0, "atmo_thick": 0.09}},
	{"name": "Brisk", "dev": 1, "res": 2, "system": 4, "angle": 210.0, "orbit": 420.0, "radius": 40.0, "cheap": [2, 9], "dear": [10, 3], # (a port since 2026-12-23, so Nacre's seat has a neighbour like the other three)
		"look": {"gen": {"type": "real", "src": "mercury_grey.png", "flip": "hv", "shift": 0.37, "contrast": 1.1, "trim": [0.04, 0.08],
				"tint": [Color(0.3, 0.28, 0.27), Color(0.5, 0.48, 0.46), Color(0.68, 0.66, 0.63), Color(0.86, 0.85, 0.83)]},
			"kind": "rock", "seed": 107, "dot": Color(0.6, 0.6, 0.66),
			"land": [Color(0.18, 0.18, 0.2), Color(0.34, 0.34, 0.38), Color(0.5, 0.5, 0.54), Color(0.7, 0.7, 0.74)],
			"sea": 0.0, "caps": 0.0, "craters": 55, "clouds": 0.0,
			"atmo": Color(0, 0, 0), "atmo_k": 0.0, "atmo_thick": 0.0}},
	# 11-13 Rusk (G097.53+03.18): spice and ore
	{"name": "Ochre", "dev": 3, "res": 3, "system": 5, "angle": 120.0, "orbit": 400.0, "radius": 62.0, "capital": true, "spice": true, "cheap": [1, 2], "dear": [0, 3],
		"look": {"gen": {"type": "desert", "plates": 12, "cont": 0.45, "mountains": 0.25, "hills": 0.2, "relief": 0.08, "crags": 0.03, "dune_k": 0.4, "slip_k": 0.25, "reg": 0.56, "tone": 0.62, "tone_k": 0.2, "crescents": 0.0, "rock": Color(0.46, 0.19, 0.08), "salt": Color(0.98, 0.85, 0.66)},
			"kind": "desert", "seed": 113, "dot": Color(1.0, 0.5, 0.1), "dunes": 1.0,
			"land": [Color(0.5, 0.14, 0.02), Color(0.86, 0.36, 0.04), Color(1.0, 0.56, 0.12), Color(1.0, 0.76, 0.36)],
			"dust": Color(0.62, 0.2, 0.04),
			"sea": 0.0, "caps": 0.0, "craters": 0,
			"clouds": 0.16, "cloud_col": Color(1.0, 0.7, 0.4), "storms": [[12.0, 100.0, 16.0]],
			"atmo": Color(1.0, 0.62, 0.3), "atmo_k": 0.5, "atmo_thick": 0.06}},
	{"name": "Tallow", "system": 5, "angle": 290.0, "orbit": 500.0, "radius": 76.0, "market": false, "cheap": [], "dear": [],
		"ring": [1.3, 2.3, 18.0], "ring_tex": "tallow",
		"look": {"gen": {"type": "giant", "bands": 22, "contrast": 0.45, "turb": 0.5, "festoons": 0.2, "curls": 0.4, "edge": 0.14, "streak": 0.08, "polar": 66.0, "polar_col": Color(0.62, 0.55, 0.4), "pearls": 4,
				"hues": [Color(0.96, 0.88, 0.7)], "ovals": [[42.0, 120.0, 4.0, Color(1, 0.96, 0.88)]],
				"ring": {"kind": "broad", "seed": 31, "gaps": 3}},
			"kind": "gas", "seed": 127, "dot": Color(0.9, 0.78, 0.6), "bands": 11.0,
			"land": [Color(0.5, 0.36, 0.22), Color(0.78, 0.62, 0.42), Color(0.92, 0.82, 0.64), Color(1.0, 0.95, 0.85)],
			"sea": 0.0, "caps": 0.0, "craters": 0, "spot": Color(0.95, 0.9, 0.8), "spot_k": 0.6,
			"clouds": 0.0, "cloud_col": Color(1.0, 0.94, 0.84), "storms": [],
			"atmo": Color(1.0, 0.86, 0.6), "atmo_k": 1.0, "atmo_thick": 0.1},
		"scenery": [[7.0, 140.0, 28.0, 60.0, "callisto"], [5.0, 175.0, -35.0, 200.0, "moon"]]},
	{"name": "Sennet", "dev": 1, "res": 1, "system": 5, "parent": 12, "angle": 110.0, "orbit": 175.0, "radius": 14.0, "cheap": [5], "dear": [4],
		"look": {"gen": {"type": "real", "src": "europa.png", "flip": "hv", "shift": 0.3, "fill_poles": true, "eq": 0.8, "soften": 0.4, "contrast": 0.6,
				"tint": [Color(0.6, 0.7, 0.76), Color(0.82, 0.88, 0.92), Color(0.94, 0.96, 0.98), Color(1, 1, 1)]},
			"kind": "ice", "seed": 131, "dot": Color(0.84, 0.9, 0.96), "res": 512,
			"land": [Color(0.56, 0.62, 0.7), Color(0.76, 0.82, 0.88), Color(0.9, 0.93, 0.96), Color(1.0, 1.0, 1.0)],
			"sea": 0.0, "caps": 0.0, "craters": 20, "crack": Color(0.5, 0.42, 0.36), "clouds": 0.0,
			"atmo": Color(0, 0, 0), "atmo_k": 0.0, "atmo_thick": 0.0}},
	# 14-15 Astrel (NGC 5286): parts and relics, and Cerule, a spice world (its row is under Sable's)
	{"name": "Vesper", "dev": 3, "res": 2, "system": 6, "angle": 70.0, "orbit": 320.0, "radius": 60.0, "capital": true, "cheap": [2, 4], "dear": [0, 3],
		"look": {"gen": {"type": "lava", "plates": 11, "crust_lift": 1.5, "relief": 0.08, "crags": 0.03, "fine": 0.01, "cont": 0.55, "mountains": 0.35, "hills": 0.12, "volcanoes": 6, "ash": Color(0.42, 0.4, 0.46)},
			"kind": "lava", "seed": 139, "dot": Color(0.5, 0.5, 0.8),
			"land": [Color(0.1, 0.1, 0.16), Color(0.22, 0.22, 0.32), Color(0.4, 0.38, 0.46), Color(0.6, 0.56, 0.5)],
			"sea": 0.05, "sea_deep": Color(1.0, 0.36, 0.1), "sea_shallow": Color(1.0, 0.7, 0.32), "liquid": "lava",
			"glow": Color(1.0, 0.36, 0.1), "caps": 0.0, "craters": 10,
			"clouds": 0.22, "cloud_col": Color(0.5, 0.5, 0.6), "storms": [[-14.0, 40.0, 26.0]],
			"atmo": Color(0.55, 0.6, 1.0), "atmo_k": 0.6, "atmo_thick": 0.06}},
	{"name": "Grail", "dev": 2, "res": 1, "system": 6, "angle": 250.0, "orbit": 430.0, "radius": 46.0, "cheap": [6], "dear": [5],
		"look": {"gen": {"type": "desert", "plates": 9, "cont": 0.45, "mountains": 0.35, "hills": 0.2, "relief": 0.09, "crags": 0.03, "erg": -0.5, "massif_at": 0.78, "canyon_at": 0.9, "pans": 0.55, "reg": 0.28, "tone": 0.5, "tone_k": 0.1, "crescents": 0.0, "rock": Color(0.24, 0.2, 0.3), "salt": Color(0.97, 0.96, 1)},
			"kind": "salt", "seed": 149, "dot": Color(0.9, 0.86, 0.95),
			"land": [Color(0.4, 0.36, 0.44), Color(0.68, 0.64, 0.74), Color(0.88, 0.86, 0.92), Color(0.98, 0.97, 1.0)],
			"sea": 0.0, "caps": 0.0, "craters": 45, "clouds": 0.0,
			"atmo": Color(0.7, 0.66, 1.0), "atmo_k": 0.3, "atmo_thick": 0.04}},
	# 16-18 Verdane (G240.31+00.07): water and silk
	{"name": "Lumen", "dev": 3, "res": 3, "system": 7, "angle": 160.0, "orbit": 320.0, "radius": 60.0, "capital": true, "cheap": [0, 3], "dear": [2, 4],
		"look": {"gen": {"sea_deep": Color(0.01, 0.12, 0.16), "sea_shallow": Color(0.05, 0.42, 0.45), "type": "terra", "plates": 34, "cont": 0.35, "mountains": 0.3, "hills": 0.2, "continents": 0.12, "wet": 0.25, "belts": 0.2, "warm": 0.3, "relief": 0.05, "crags": 0.02, "fine": 0.02, "veg": Color(0.12, 0.38, 0.14), "sand": Color(0.88, 0.82, 0.6), "rock": Color(0.45, 0.42, 0.36), "shelf": Color(0.3, 0.78, 0.72)},
			"kind": "ocean", "seed": 151, "dot": Color(0.3, 0.75, 0.4), "freq": 1.4,
			"land": [Color(0.2, 0.42, 0.18), Color(0.16, 0.36, 0.16), Color(0.5, 0.36, 0.26), Color(0.8, 0.76, 0.62)],
			"sea": 0.6, "sea_deep": Color(0.0, 0.16, 0.2), "sea_shallow": Color(0.06, 0.62, 0.6), "liquid": "water",
			"caps": 0.03, "craters": 0,
			"clouds": 0.45, "cloud_col": Color(0.96, 1.0, 1.0), "storms": [[20.0, 0.0, 34.0], [-26.0, 180.0, 28.0]],
			"atmo": Color(0.3, 0.9, 0.7), "atmo_k": 1.0, "atmo_thick": 0.09}},
	{"name": "Pell", "system": 7, "parent": 16, "angle": 40.0, "orbit": 165.0, "radius": 12.0, "market": false, "cheap": [], "dear": [],
		"look": {"gen": {"type": "real", "src": "moon.jpg", "flip": "v", "shift": 0.55, "contrast": 0.8,
				"tint": [Color(0.5, 0.5, 0.52), Color(0.7, 0.7, 0.72), Color(0.86, 0.86, 0.87), Color(0.97, 0.97, 0.98)]},
			"kind": "rock", "seed": 157, "dot": Color(0.66, 0.64, 0.6), "res": 512,
			"land": [Color(0.24, 0.23, 0.22), Color(0.42, 0.4, 0.38), Color(0.6, 0.58, 0.55), Color(0.78, 0.76, 0.72)],
			"sea": 0.0, "caps": 0.0, "craters": 50, "clouds": 0.0,
			"atmo": Color(0, 0, 0), "atmo_k": 0.0, "atmo_thick": 0.0}},
	{"name": "Halcyon", "system": 7, "angle": 330.0, "orbit": 450.0, "radius": 44.0, "market": false, "cheap": [], "dear": [],
		"look": {"gen": {"type": "ice", "plates": 10, "cont": 0.5, "mountains": 0.5, "hills": 0.25, "relief": 0.07, "crags": 0.03, "plains": 0.6, "snow_blue": 0.35, "blue_ice": Color(0.36, 0.6, 0.88), "rock": Color(0.3, 0.34, 0.42)},
			"kind": "ice", "seed": 163, "dot": Color(0.8, 0.9, 1.0),
			"land": [Color(0.46, 0.6, 0.76), Color(0.68, 0.8, 0.92), Color(0.88, 0.94, 1.0), Color(1.0, 1.0, 1.0)],
			"sea": 0.0, "caps": 0.0, "craters": 12, "clouds": 0.15, "cloud_col": Color(0.95, 0.98, 1.0), "storms": [],
			"atmo": Color(0.6, 0.8, 1.0), "atmo_k": 0.5, "atmo_thick": 0.05}},
	# 19-22 Corith (LBV 1806-20, near the core): the imperial world. Wants spice, glass and ore; sells silk and relics
	{"name": "Aurel", "dev": 3, "res": 3, "system": 8, "angle": 90.0, "orbit": 340.0, "radius": 70.0, "capital": true, "cheap": [3, 6], "dear": [5, 2],
		"look": {"gen": {"sea_deep": Color(0.02, 0.16, 0.28), "sea_shallow": Color(0.1, 0.5, 0.6), "type": "terra", "plates": 16, "cont": 0.55, "mountains": 0.4, "hills": 0.25, "continents": 0.35, "wet": -0.25, "belts": 0.45, "warm": 0.3, "relief": 0.06, "crags": 0.025, "fine": 0.02, "veg": Color(0.6, 0.55, 0.3), "sand": Color(0.95, 0.9, 0.78), "rock": Color(0.7, 0.62, 0.45), "shelf": Color(0.5, 0.8, 0.8)},
			"kind": "ocean", "seed": 167, "dot": Color(1.0, 0.86, 0.45), "freq": 1.7,
			"land": [Color(0.86, 0.84, 0.78), Color(0.94, 0.92, 0.86), Color(0.8, 0.7, 0.42), Color(1.0, 0.98, 0.94)],
			"sea": 0.45, "sea_deep": Color(0.03, 0.06, 0.16), "sea_shallow": Color(0.16, 0.3, 0.52), "liquid": "water",
			"caps": 0.04, "craters": 0,
			"clouds": 0.3, "cloud_col": Color(1.0, 0.98, 0.92), "storms": [[24.0, 300.0, 26.0]],
			"atmo": Color(1.0, 0.85, 0.55), "atmo_k": 1.0, "atmo_thick": 0.09}},
	{"name": "Regalia", "system": 8, "angle": 220.0, "orbit": 470.0, "radius": 80.0, "market": false, "cheap": [], "dear": [],
		"ring": [1.5, 2.5, 18.0], "ring_tex": "regalia",
		"look": {"gen": {"type": "giant", "bands": 18, "contrast": 0.85, "turb": 0.9, "festoons": 0.6, "curls": 0.7, "edge": 0.08, "streak": 0.12,
				"polar": 62.0, "polar_col": Color(0.36, 0.3, 0.6), "accent": Color(0.95, 0.8, 0.5), "pearls": 8,
				"hues": [Color(0.95, 0.82, 0.55), Color(0.85, 0.8, 0.98), Color(0.3, 0.22, 0.5)],
				"ovals": [[18.0, 100.0, 6.0, Color(0.95, 0.75, 0.95)], [-30.0, 250.0, 3.0, Color(0.98, 0.9, 0.7)], [40.0, 300.0, 2.5, Color(0.5, 0.36, 0.75)]],
				"ring": {"kind": "broad", "seed": 11}},
			"kind": "gas", "seed": 173, "dot": Color(0.7, 0.6, 0.95), "bands": 12.0,
			"land": [Color(0.22, 0.16, 0.42), Color(0.42, 0.34, 0.7), Color(0.7, 0.62, 0.9), Color(0.92, 0.88, 1.0)],
			"sea": 0.0, "caps": 0.0, "craters": 0, "spot": Color(0.95, 0.75, 0.95),
			"clouds": 0.0, "cloud_col": Color(0.9, 0.86, 1.0), "storms": [[18.0, 100.0, 24.0]],
			"atmo": Color(0.6, 0.5, 1.0), "atmo_k": 1.2, "atmo_thick": 0.11},
		"scenery": [[8.0, 150.0, 32.0, 330.0, "europa"], [6.0, 185.0, -26.0, 80.0, "moon"], [5.0, 210.0, 44.0, 150.0, "callisto"]]},
	{"name": "Crest", "dev": 1, "res": 1, "system": 8, "parent": 20, "angle": 330.0, "orbit": 190.0, "radius": 16.0, "cheap": [4], "dear": [0],
		"look": {"gen": {"type": "real", "src": "io.png", "flip": "v", "shift": 0.6, "contrast": 0.9,
				"tint": [Color(0.16, 0.12, 0.2), Color(0.34, 0.27, 0.38), Color(0.56, 0.48, 0.56), Color(0.78, 0.7, 0.74)]},
			"kind": "glass", "seed": 179, "dot": Color(0.6, 0.85, 0.9), "res": 512,
			"land": [Color(0.14, 0.12, 0.16), Color(0.3, 0.26, 0.32), Color(0.52, 0.46, 0.5), Color(0.72, 0.66, 0.7)],
			"sea": 0.3, "sea_deep": Color(0.04, 0.12, 0.2), "sea_shallow": Color(0.3, 0.6, 0.7), "liquid": "glass",
			"caps": 0.0, "craters": 12, "clouds": 0.0,
			"atmo": Color(0, 0, 0), "atmo_k": 0.0, "atmo_thick": 0.0}},
	{"name": "Bastion", "dev": 2, "res": 2, "system": 8, "angle": 340.0, "orbit": 440.0, "radius": 48.0, "cheap": [4], "dear": [0],
		"look": {"gen": {"type": "desert", "plates": 13, "cont": 0.55, "mountains": 0.45, "hills": 0.3, "relief": 0.12, "crags": 0.05, "erg": -0.35, "massif_at": 0.55, "canyon_at": 0.9, "terraces": 6.0, "frost": 1.0, "draa_n": 20, "dune_k": 0.3, "slip_k": 0.2, "reg": 0.55, "tone": 0.6, "tone_k": 0.15, "crescents": 0.0, "pans": 0.05, "rock": Color(0.14, 0.14, 0.15), "salt": Color(0.92, 0.9, 0.86)},
			"kind": "rock", "seed": 181, "dot": Color(0.7, 0.66, 0.62),
			"land": [Color(0.12, 0.12, 0.13), Color(0.3, 0.3, 0.3), Color(0.6, 0.57, 0.52), Color(0.9, 0.88, 0.84)],
			"sea": 0.0, "caps": 0.06, "craters": 30, "clouds": 0.1, "cloud_col": Color(0.9, 0.9, 0.92), "storms": [],
			"atmo": Color(0.7, 0.75, 0.85), "atmo_k": 0.35, "atmo_thick": 0.04}},
	# 23-24 Lirr (W51): glass and ore
	{"name": "Cinder", "dev": 3, "res": 2, "system": 9, "angle": 20.0, "orbit": 330.0, "radius": 56.0, "capital": true, "cheap": [5, 2], "dear": [0, 3],
		"look": {"gen": {"type": "lava", "plates": 17, "crust_lift": 1.1, "relief": 0.07, "crags": 0.025, "fine": 0.008, "cont": 0.45, "mountains": 0.3, "hills": 0.09, "volcanoes": 16},
			"kind": "lava", "seed": 191, "dot": Color(0.9, 0.55, 0.3),
			"land": [Color(0.08, 0.05, 0.04), Color(0.2, 0.12, 0.08), Color(0.36, 0.22, 0.14), Color(0.52, 0.38, 0.28)],
			"sea": 0.1, "sea_deep": Color(1.0, 0.5, 0.08), "sea_shallow": Color(1.0, 0.82, 0.36), "liquid": "lava",
			"glow": Color(1.0, 0.48, 0.1), "caps": 0.0, "craters": 0,
			"clouds": 0.25, "cloud_col": Color(0.3, 0.24, 0.22), "storms": [[16.0, 200.0, 28.0]],
			"atmo": Color(1.0, 0.45, 0.2), "atmo_k": 0.8, "atmo_thick": 0.07}},
	{"name": "Mire", "system": 9, "angle": 200.0, "orbit": 440.0, "radius": 50.0, "market": false, "cheap": [], "dear": [],
		"look": {"gen": {"type": "terra", "plates": 30, "cont": 0.4, "mountains": 0.2, "hills": 0.15, "continents": 0.15, "wet": 0.45, "belts": 0.1, "warm": 0.45, "relief": 0.04, "crags": 0.01, "fine": 0.03, "veg": Color(0.24, 0.28, 0.12), "sand": Color(0.55, 0.52, 0.36), "rock": Color(0.3, 0.3, 0.2), "shelf": Color(0.45, 0.5, 0.2)},
			"kind": "rock", "seed": 193, "dot": Color(0.6, 0.7, 0.3),
			"land": [Color(0.16, 0.18, 0.1), Color(0.3, 0.32, 0.18), Color(0.46, 0.46, 0.28), Color(0.62, 0.6, 0.42)],
			"sea": 0.3, "sea_deep": Color(0.14, 0.24, 0.02), "sea_shallow": Color(0.5, 0.62, 0.1), "liquid": "acid",
			"caps": 0.0, "craters": 10,
			"clouds": 0.4, "cloud_col": Color(0.78, 0.84, 0.5), "storms": [[10.0, 30.0, 30.0]],
			"atmo": Color(0.75, 0.9, 0.3), "atmo_k": 0.8, "atmo_thick": 0.08}},
	# 25-27 Rhime (Eta Carinae): water and relics
	{"name": "Glacis", "dev": 3, "res": 2, "system": 10, "angle": 280.0, "orbit": 360.0, "radius": 58.0, "capital": true, "cheap": [0, 6], "dear": [4],
		"look": {"gen": {"type": "ice", "plates": 14, "cont": 0.5, "mountains": 0.35, "hills": 0.2, "relief": 0.05, "crags": 0.02, "leads_n": 5, "lead_w": 0.006, "leads_open": 0.4, "plains": 0.8, "open_at": 0.65, "snow_blue": 0.15, "blue_ice": Color(0.45, 0.66, 0.86), "rock": Color(0.3, 0.32, 0.36)},
			"kind": "ice", "seed": 197, "dot": Color(0.86, 0.94, 1.0),
			"land": [Color(0.42, 0.48, 0.56), Color(0.66, 0.76, 0.86), Color(0.88, 0.94, 1.0), Color(1.0, 1.0, 1.0)],
			"sea": 0.2, "sea_deep": Color(0.03, 0.08, 0.2), "sea_shallow": Color(0.14, 0.32, 0.5), "liquid": "water",
			"caps": 0.0, "craters": 4,
			"clouds": 0.38, "cloud_col": Color(0.96, 0.98, 1.0), "storms": [[40.0, 60.0, 28.0]],
			"atmo": Color(0.55, 0.78, 1.0), "atmo_k": 0.9, "atmo_thick": 0.08}},
	{"name": "Pale", "system": 10, "angle": 110.0, "orbit": 470.0, "radius": 72.0, "market": false, "cheap": [], "dear": [],
		"ring": [1.6, 2.1, 62.0], "ring_tex": "pale",
		"look": {"gen": {"type": "giant", "bands": 9, "contrast": 0.3, "turb": 0.25, "festoons": 0.0, "polar": 52.0, "hood": 0.55, "hood_col": Color(0.86, 0.96, 0.96),
				"polar_col": Color(0.72, 0.87, 0.88), "ovals": [[-24.0, 140.0, 5.0, Color(0.32, 0.48, 0.58)]], "ring": {"kind": "narrow", "seed": 5, "count": 9}},
			"kind": "gas", "seed": 199, "dot": Color(0.75, 0.88, 0.9), "bands": 6.0,
			"land": [Color(0.5, 0.66, 0.7), Color(0.66, 0.8, 0.82), Color(0.8, 0.9, 0.9), Color(0.92, 0.97, 0.97)],
			"sea": 0.0, "caps": 0.0, "craters": 0, "spot": Color(0.9, 0.95, 0.95), "spot_k": 0.0,
			"clouds": 0.0, "cloud_col": Color(0.95, 1.0, 1.0), "storms": [],
			"atmo": Color(0.6, 0.9, 0.95), "atmo_k": 1.1, "atmo_thick": 0.1},
		"scenery": [[6.0, 150.0, 36.0, 0.0, "europa"], [5.0, 180.0, -30.0, 140.0, "moon"]]},
	{"name": "Sleet", "system": 10, "parent": 26, "angle": 240.0, "orbit": 175.0, "radius": 13.0, "market": false, "cheap": [], "dear": [],
		"look": {"gen": {"type": "moon", "base": 0.78, "mottle": 0.1, "craters": 150, "rays": 0, "north_craters": 0.9, "crater_k": 1.1, "lineae": 34, "linea_col": Color(0.42, 0.66, 0.72), "stripes": [3, -1.0, 80.0, Color(0.35, 0.62, 0.72)]},
			"kind": "ice", "seed": 211, "dot": Color(0.9, 0.94, 1.0), "res": 512,
			"land": [Color(0.6, 0.66, 0.72), Color(0.78, 0.84, 0.9), Color(0.92, 0.95, 0.98), Color(1.0, 1.0, 1.0)],
			"sea": 0.0, "caps": 0.0, "craters": 25, "crack": Color(0.42, 0.5, 0.62), "clouds": 0.0,
			"atmo": Color(0, 0, 0), "atmo_k": 0.0, "atmo_thick": 0.0}},
	# 28-29 Solenne (G075.29+01.32): glass and silk
	{"name": "Mirage", "dev": 3, "res": 2, "system": 11, "angle": 60.0, "orbit": 420.0, "radius": 64.0, "capital": true, "cheap": [5, 3], "dear": [2, 6],
		"look": {"gen": {"type": "terra", "plates": 26, "cont": 0.4, "mountains": 0.3, "hills": 0.2, "continents": 0.15, "wet": -0.6, "belts": 0.1, "warm": 0.35, "relief": 0.06, "crags": 0.02, "fine": 0.02, "veg": Color(0.8, 0.6, 0.3), "sand": Color(0.98, 0.88, 0.6), "rock": Color(0.6, 0.42, 0.24), "shelf": Color(0.75, 0.95, 0.9)},
			"kind": "glass", "seed": 223, "dot": Color(1.0, 0.8, 0.4),
			"land": [Color(0.8, 0.6, 0.3), Color(0.92, 0.74, 0.4), Color(0.98, 0.88, 0.6), Color(1.0, 0.97, 0.88)],
			"sea": 0.4, "sea_deep": Color(0.3, 0.16, 0.04), "sea_shallow": Color(0.95, 0.7, 0.3), "liquid": "glass",
			"caps": 0.0, "craters": 0,
			"clouds": 0.15, "cloud_col": Color(1.0, 1.0, 1.0), "storms": [],
			"atmo": Color(1.0, 0.85, 0.5), "atmo_k": 0.7, "atmo_thick": 0.07}},
	{"name": "Amaranth", "map": "ember", "dev": 2, "res": 3, "system": 3, "angle": 230.0, "orbit": 600.0, "radius": 52.0, "spice": true, "cheap": [7], "dear": [2, 0],
		"look": {"gen": {"type": "desert", "plates": 15, "cont": 0.5, "mountains": 0.4, "hills": 0.25, "relief": 0.1, "crags": 0.04, "erg": 0.0, "massif_at": 0.72, "canyon_at": 0.9, "draa_n": 16, "bend": 0.16, "dune_k": 0.35, "slip_k": 0.25, "reg": 0.42, "tone": 0.6, "tone_k": 0.22, "crescents": 0.0, "rock": Color(0.26, 0.04, 0.16), "salt": Color(1, 0.82, 0.92), "pans": 0.06},
			"kind": "desert", "seed": 227, "dot": Color(1.0, 0.3, 0.75), "dunes": 1.0,
			"land": [Color(0.36, 0.04, 0.24), Color(0.7, 0.1, 0.46), Color(0.94, 0.3, 0.68), Color(1.0, 0.62, 0.86)],
			"dust": Color(0.5, 0.06, 0.32),
			"sea": 0.0, "caps": 0.0, "craters": 0,
			"clouds": 0.16, "cloud_col": Color(1.0, 0.72, 0.9), "storms": [[-12.0, 140.0, 28.0]],
			"atmo": Color(1.0, 0.4, 0.8), "atmo_k": 0.85, "atmo_thick": 0.07}},
	# 30-31 Sable (G031.24-00.11): relics and ore, and Solferine (was Carmine), a spice world (the last row) (pirate country: "danger")
	{"name": "Shroud", "dev": 3, "res": 2, "system": 12, "angle": 150.0, "orbit": 440.0, "radius": 60.0, "capital": true, "cheap": [6, 2], "dear": [0, 4],
		"look": {"gen": {"type": "terra", "plates": 14, "cont": 0.55, "mountains": 0.45, "hills": 0.25, "continents": 0.4, "wet": 0.1, "belts": 0.25, "warm": 0.15, "relief": 0.08, "crags": 0.04, "fine": 0.02, "veg": Color(0.32, 0.24, 0.44), "sand": Color(0.6, 0.55, 0.7), "rock": Color(0.2, 0.16, 0.26), "shelf": Color(0.35, 0.4, 0.62)},
			"kind": "rock", "seed": 229, "dot": Color(0.6, 0.45, 0.85),
			"land": [Color(0.1, 0.08, 0.14), Color(0.22, 0.18, 0.3), Color(0.38, 0.32, 0.48), Color(0.62, 0.58, 0.7)],
			"sea": 0.12, "sea_deep": Color(0.06, 0.04, 0.14), "sea_shallow": Color(0.3, 0.22, 0.5), "liquid": "water",
			"caps": 0.0, "craters": 20,
			"clouds": 0.4, "cloud_col": Color(0.7, 0.62, 0.85), "storms": [[22.0, 20.0, 32.0], [-18.0, 230.0, 26.0]],
			"atmo": Color(0.7, 0.5, 1.0), "atmo_k": 0.9, "atmo_thick": 0.08}},
	# a spice world (was Scald, a lava world with no port, until 2026-12-21): blue sand that shifts hue across its dunes.
	# Vael's, at Astrel (at Lirr until the two houses swapped sides, 2026-12-29) since one spice world per faction (the user, 2026-12-23: "There should be 4 spice producing planets
	# one for each faction at the start"); it was at Sable, where Solferine (last row) now stands
	{"name": "Cerule", "dev": 2, "res": 3, "system": 6, "angle": 320.0, "orbit": 560.0, "radius": 56.0, "spice": true, "cheap": [8], "dear": [0, 5],
		"look": {"gen": {"type": "desert", "plates": 11, "cont": 0.45, "mountains": 0.3, "hills": 0.2, "relief": 0.08, "crags": 0.03, "erg": 0.25, "massif_at": 0.86, "draa_n": 30, "bend": 0.07, "dune_k": 0.4, "slip_k": 0.3, "reg": 0.45, "tone": 0.6, "tone_k": 0.25, "crescents": 0.0, "star_f": 16.0, "rock": Color(0.04, 0.08, 0.26), "salt": Color(0.85, 0.95, 1)},
			"kind": "desert", "seed": 233, "dot": Color(0.3, 0.6, 1.0), "dunes": 1.0, "iridescent": 1.0,
			"sun": Color(0.9, 0.86, 1.04), # (its own daylight: Astrel's orange star turned the blue sand murky green)
			"land": [Color(0.04, 0.1, 0.34), Color(0.1, 0.3, 0.7), Color(0.26, 0.58, 0.95), Color(0.66, 0.86, 1.0)],
			"dust": Color(0.08, 0.16, 0.46),
			"sea": 0.0, "caps": 0.0, "craters": 0,
			"clouds": 0.14, "cloud_col": Color(0.75, 0.88, 1.0), "storms": [[20.0, 220.0, 26.0]],
			"atmo": Color(0.4, 0.65, 1.0), "atmo_k": 0.9, "atmo_thick": 0.07}},
	# 32-39 Sol: our own system, real names and looks, squeezed to the game's distances. Earth and Mars are markets.
	{"name": "Mercury", "system": 13, "angle": 30.0, "orbit": 200.0, "radius": 14.0, "market": false, "cheap": [], "dear": [],
		"look": {"gen": {"type": "real", "src": "mercury.png", "patch": "mercury_grey.png", "trim": [0.04, 0.08], "detail": 0.2,
				"poles_at": 66.0, "poles_gen": {"type": "moon", "base": 0.5, "mottle": 0.18, "fine": 0.1, "fine_f": 25.0, "crater_k": 0.8, "craters": 220, "rays": 3, "spread": 1.0}, "sat": 0.7, "contrast": 1.7, "gain": 1.95}, "kind": "rock", "seed": 239, "dot": Color(0.66, 0.62, 0.58), "res": 512,
			"land": [Color(0.22, 0.2, 0.19), Color(0.38, 0.36, 0.34), Color(0.54, 0.51, 0.48), Color(0.68, 0.65, 0.62)],
			"sea": 0.0, "caps": 0.0, "craters": 90, "clouds": 0.0,
			"atmo": Color(0, 0, 0), "atmo_k": 0.0, "atmo_thick": 0.0}},
	{"name": "Venus", "system": 13, "angle": 150.0, "orbit": 230.0, "radius": 27.0, "market": false, "cheap": [], "dear": [],
		"look": {"gen": {"type": "real", "src": "venus.png", "sat": 0.35, "contrast": 0.7, "gain": 0.95, "deck": "venus"}, "cloud_grain": 0.15, "kind": "desert", "seed": 241, "dot": Color(0.95, 0.85, 0.6),
			"land": [Color(0.5, 0.36, 0.2), Color(0.66, 0.5, 0.3), Color(0.78, 0.64, 0.42), Color(0.86, 0.76, 0.56)],
			"sea": 0.0, "caps": 0.0, "craters": 0,
			"clouds": 0.92, "cloud_col": Color(1.0, 0.92, 0.7), "storms": [],
			"atmo": Color(1.0, 0.88, 0.6), "atmo_k": 1.3, "atmo_thick": 0.1}},
	{"name": "Earth", "dev": 3, "res": 3, "system": 13, "angle": 250.0, "orbit": 310.0, "radius": 30.0, "cheap": [3, 4], "dear": [6],
		"look": {"gen": {"type": "real", "src": "earth.jpg", "water": true, "sat": 1.05, "gain": 1.04}, "kind": "earth", "seed": 251, "dot": Color(0.3, 0.55, 0.95), "freq": 1.05,
			"land": [Color(0.22, 0.4, 0.16), Color(0.3, 0.44, 0.2), Color(0.46, 0.42, 0.28), Color(0.62, 0.58, 0.52)],
			"sea": 0.68, "sea_deep": Color(0.01, 0.06, 0.2), "sea_shallow": Color(0.06, 0.3, 0.5), "liquid": "water",
			"caps": 0.09, "craters": 0,
			"clouds": 0.5, "cloud_col": Color(1.0, 1.0, 1.0), "storms": [[18.0, 300.0, 22.0], [-20.0, 80.0, 20.0], [45.0, 170.0, 26.0]],
			"atmo": Color(0.38, 0.62, 1.0), "atmo_k": 1.0, "atmo_thick": 0.08}},
	{"name": "Mars", "dev": 2, "res": 2, "system": 13, "angle": 10.0, "orbit": 400.0, "radius": 19.0, "cheap": [2], "dear": [6],
		"look": {"gen": {"type": "real", "src": "mars.png", "sat": 1.15, "contrast": 1.5, "gain": 1.4}, "kind": "rock", "seed": 257, "dot": Color(0.85, 0.42, 0.24),
			"land": [Color(0.36, 0.16, 0.1), Color(0.6, 0.28, 0.14), Color(0.74, 0.4, 0.22), Color(0.84, 0.56, 0.36)],
			"sea": 0.0, "caps": 0.07, "craters": 30,
			"clouds": 0.08, "cloud_col": Color(0.98, 0.86, 0.74), "storms": [],
			"atmo": Color(0.95, 0.6, 0.45), "atmo_k": 0.45, "atmo_thick": 0.05}},
	{"name": "Jupiter", "system": 13, "angle": 110.0, "orbit": 520.0, "radius": 74.0, "market": false, "cheap": [], "dear": [],
		"look": {"gen": {"type": "real", "src": "jupiter.png", "red_boost": 0.9, "sat": 1.12, "contrast": 1.08}, "kind": "gas", "seed": 263, "dot": Color(0.86, 0.72, 0.56), "bands": 14.0,
			"land": [Color(0.48, 0.32, 0.22), Color(0.74, 0.58, 0.42), Color(0.9, 0.82, 0.68), Color(0.98, 0.95, 0.88)],
			"sea": 0.0, "caps": 0.0, "craters": 0, "spot": Color(0.78, 0.36, 0.22), "spot_k": 1.0,
			"clouds": 0.0, "cloud_col": Color(1.0, 0.95, 0.88), "storms": [],
			"atmo": Color(0.95, 0.85, 0.7), "atmo_k": 0.9, "atmo_thick": 0.08},
		"scenery": [[5.0, 395.0, 22.0, 20.0, "callisto"], [4.0, 420.0, -30.0, 160.0, "moon"], [4.0, 440.0, 40.0, 250.0, "europa"], [3.5, 470.0, -48.0, 300.0, "callisto"]]},
	{"name": "Saturn", "system": 13, "angle": 205.0, "orbit": 640.0, "radius": 62.0, "market": false, "cheap": [], "dear": [],
		"look": {"gen": {"type": "giant", "bands": 20, "contrast": 0.8, "turb": 0.35, "festoons": 0.1, "curls": 0.3, "edge": 0.16, "streak": 0.1, "polar": 72.0, "polar_col": Color(0.6, 0.62, 0.6), "pearls": 2,
				"hues": [Color(0.95, 0.86, 0.62)], "ovals": [[42.0, 300.0, 2.5, Color(1, 0.97, 0.88)]],
				"ring": {"kind": "saturn", "seed": 3}},
			"kind": "gas", "seed": 269, "dot": Color(0.92, 0.84, 0.6), "bands": 10.0,
			"land": [Color(0.74, 0.56, 0.3), Color(0.9, 0.74, 0.44), Color(0.98, 0.87, 0.6), Color(1.0, 0.96, 0.8)],
			"sea": 0.0, "caps": 0.0, "craters": 0, "spot": Color(0.9, 0.84, 0.62), "spot_k": 0.0,
			"clouds": 0.0, "cloud_col": Color(1.0, 0.96, 0.84), "storms": [],
			"atmo": Color(0.96, 0.9, 0.7), "atmo_k": 0.8, "atmo_thick": 0.08},
		"ring": [1.25, 2.25, 14.0], "ring_tex": "saturn",
		"scenery": [[4.0, 200.0, 18.0, 300.0, "europa"], [5.0, 240.0, -24.0, 40.0, "moon"], [3.5, 280.0, 36.0, 120.0, "callisto"], [6.0, 320.0, -14.0, 200.0, "europa"]]},
	{"name": "Uranus", "system": 13, "angle": 320.0, "orbit": 700.0, "radius": 40.0, "market": false, "cheap": [], "dear": [],
		"ring": [1.6, 2.0, 82.0], "ring_tex": "uranus",
		"look": {"gen": {"type": "giant", "bands": 7, "contrast": 0.12, "turb": 0.15, "festoons": 0.0, "curls": 0.0, "edge": 0.3, "streak": 0.03, "polar": 50.0, "polar_col": Color(0.8, 0.94, 0.95), "hood": 0.5, "hood_col": Color(0.9, 0.98, 0.98),
				"ring": {"kind": "narrow", "seed": 13, "count": 11}},
			"kind": "gas", "seed": 271, "dot": Color(0.62, 0.86, 0.9), "bands": 3.0,
			"land": [Color(0.5, 0.76, 0.8), Color(0.58, 0.82, 0.86), Color(0.66, 0.88, 0.9), Color(0.74, 0.92, 0.94)],
			"sea": 0.0, "caps": 0.0, "craters": 0, "spot": Color(0.7, 0.9, 0.92), "spot_k": 0.0,
			"clouds": 0.0, "atmo": Color(0.6, 0.9, 0.95), "atmo_k": 1.0, "atmo_thick": 0.08}},
	{"name": "Neptune", "system": 13, "angle": 60.0, "orbit": 760.0, "radius": 39.0, "market": false, "cheap": [], "dear": [],
		"look": {"gen": {"type": "giant", "bands": 9, "contrast": 0.5, "turb": 0.5, "festoons": 0.0, "curls": 0.3, "edge": 0.2, "streak": 0.22, "polar": 68.0, "polar_col": Color(0.18, 0.3, 0.75), "pearls": 4,
				"ovals": [[-22.0, 120.0, 6.5, Color(0.06, 0.1, 0.36)], [-28.0, 150.0, 1.8, Color(0.95, 0.97, 1)], [-55.0, 250.0, 2.0, Color(0.95, 0.97, 1)]]},
			"kind": "gas", "seed": 277, "dot": Color(0.28, 0.44, 0.95), "bands": 5.0,
			"land": [Color(0.1, 0.18, 0.55), Color(0.16, 0.28, 0.72), Color(0.26, 0.42, 0.85), Color(0.5, 0.66, 0.95)],
			"sea": 0.0, "caps": 0.0, "craters": 0, "spot": Color(0.06, 0.1, 0.36), "spot_k": 1.0,
			"clouds": 0.0, "cloud_col": Color(0.9, 0.95, 1.0), "storms": [],
			"atmo": Color(0.36, 0.55, 1.0), "atmo_k": 1.0, "atmo_thick": 0.08}},
	# 40-45 Sol's moons you can reach (in the plane): the Moon; Jupiter's four Galileans; Saturn's Titan
	{"name": "Moon", "dev": 1, "res": 1, "system": 13, "parent": 34, "angle": 140.0, "orbit": 120.0, "radius": 9.0, "cheap": [5], "dear": [6],
		"look": {"gen": {"type": "real", "src": "moon.jpg", "contrast": 1.55, "sat": 0.8, "gain": 0.95}, "kind": "rock", "seed": 281, "dot": Color(0.8, 0.8, 0.8), "res": 512, "freq": 1.1,
			"land": [Color(0.24, 0.24, 0.25), Color(0.46, 0.46, 0.46), Color(0.66, 0.66, 0.65), Color(0.78, 0.78, 0.77)],
			"sea": 0.0, "caps": 0.0, "craters": 80, "clouds": 0.0,
			"atmo": Color(0, 0, 0), "atmo_k": 0.0, "atmo_thick": 0.0}},
	{"name": "Io", "system": 13, "parent": 36, "angle": 200.0, "orbit": 175.0, "radius": 9.0, "market": false, "cheap": [], "dear": [],
		"look": {"gen": {"type": "real", "src": "io.png", "sat": 1.08, "contrast": 1.05}, "kind": "lava", "seed": 283, "dot": Color(0.95, 0.85, 0.4), "res": 512,
			"land": [Color(0.6, 0.5, 0.2), Color(0.85, 0.74, 0.32), Color(0.95, 0.88, 0.5), Color(0.98, 0.95, 0.75)],
			"sea": 0.05, "sea_deep": Color(0.2, 0.08, 0.04), "sea_shallow": Color(0.9, 0.4, 0.1), "liquid": "lava",
			"glow": Color(1.0, 0.45, 0.1), "caps": 0.0, "craters": 0, "clouds": 0.0,
			"atmo": Color(0, 0, 0), "atmo_k": 0.0, "atmo_thick": 0.0}},
	{"name": "Europa", "dev": 1, "res": 1, "system": 13, "parent": 36, "angle": 260.0, "orbit": 215.0, "radius": 8.0, "cheap": [0], "dear": [6],
		"look": {"gen": {"type": "real", "src": "europa.png", "fill_poles": true, "eq": 0.8, "eq_con": 0.5, "soften": 0.4, "contrast": 0.75,
				"poles_at": 62.0, "poles_gen": {"type": "moon", "base": 0.72, "mottle": 0.1, "lineae": 40, "chaos": 0.0, "linea_col": Color(0.62, 0.42, 0.3), "craters": 2, "rays": 0},
				"tint": [Color(0.48, 0.3, 0.2), Color(0.76, 0.62, 0.5), Color(0.92, 0.87, 0.79), Color(0.99, 0.97, 0.93)]},
			"kind": "ice", "seed": 293, "dot": Color(0.92, 0.88, 0.8), "res": 512,
			"land": [Color(0.72, 0.66, 0.58), Color(0.84, 0.8, 0.74), Color(0.92, 0.9, 0.86), Color(0.98, 0.97, 0.95)],
			"sea": 0.0, "caps": 0.0, "craters": 2, "crack": Color(0.55, 0.32, 0.2), "clouds": 0.0,
			"atmo": Color(0, 0, 0), "atmo_k": 0.0, "atmo_thick": 0.0}},
	{"name": "Ganymede", "system": 13, "parent": 36, "angle": 320.0, "orbit": 270.0, "radius": 13.0, "market": false, "cheap": [], "dear": [],
		"look": {"gen": {"type": "real", "src": "ganymede.png", "fill_poles": true, "eq": 0.5,
				"tint": [Color(0.24, 0.21, 0.18), Color(0.44, 0.4, 0.35), Color(0.66, 0.63, 0.58), Color(0.86, 0.84, 0.8)]}, "kind": "rock", "seed": 307, "dot": Color(0.7, 0.66, 0.6), "res": 512,
			"land": [Color(0.3, 0.27, 0.24), Color(0.46, 0.42, 0.38), Color(0.64, 0.6, 0.56), Color(0.82, 0.8, 0.76)],
			"sea": 0.0, "caps": 0.05, "craters": 45, "clouds": 0.0,
			"atmo": Color(0, 0, 0), "atmo_k": 0.0, "atmo_thick": 0.0}},
	{"name": "Callisto", "system": 13, "parent": 36, "angle": 40.0, "orbit": 330.0, "radius": 12.0, "market": false, "cheap": [], "dear": [],
		"look": {"gen": {"type": "real", "src": "callisto.png", "fill_poles": true, "eq": 0.95, "eq_grid": 96, "eq_con": 0.6, "soften": 0.25, "detail": 0.35,
				"poles_at": 58.0, "poles_gen": {"type": "moon", "base": 0.5, "mottle": 0.22, "fine": 0.3, "fine_f": 25.0, "crater_k": 1.5, "craters": 220, "rays": 0, "spread": 1.0},
				"tint": [Color(0.4, 0.36, 0.3), Color(0.6, 0.55, 0.48), Color(0.8, 0.76, 0.69), Color(1.0, 1.0, 0.98)], "contrast": 1.35, "gain": 1.25}, "kind": "rock", "seed": 311, "dot": Color(0.5, 0.46, 0.42), "res": 512,
			"land": [Color(0.14, 0.12, 0.11), Color(0.26, 0.23, 0.2), Color(0.4, 0.36, 0.32), Color(0.66, 0.62, 0.58)],
			"sea": 0.0, "caps": 0.0, "craters": 120, "clouds": 0.0,
			"atmo": Color(0, 0, 0), "atmo_k": 0.0, "atmo_thick": 0.0}},
	{"name": "Titan", "dev": 1, "res": 1, "system": 13, "parent": 37, "angle": 120.0, "orbit": 165.0, "radius": 13.0, "cheap": [2], "dear": [6],
		"look": {"gen": {"type": "real", "src": "titan.png", "fill_poles": true, "eq": 0.8, "eq_grid": 96, "eq_con": 0.5, "soften": 0.3, "detail": 0.15, "contrast": 0.85, "deck": "titan",
				"poles_at": 58.0, "poles_gen": {"type": "moon", "base": 0.5, "mottle": 0.2, "fine": 0.15, "maria": 0.3, "craters": 4, "rays": 0, "spread": 1.0},
				"tint": [Color(0.34, 0.2, 0.08), Color(0.58, 0.37, 0.16), Color(0.8, 0.57, 0.3)]}, "cloud_grain": 0.1, "kind": "desert", "seed": 313, "dot": Color(0.9, 0.62, 0.3), "res": 512,
			"land": [Color(0.32, 0.22, 0.12), Color(0.5, 0.34, 0.18), Color(0.62, 0.46, 0.26), Color(0.72, 0.58, 0.38)],
			"sea": 0.0, "caps": 0.0, "craters": 0,
			"clouds": 0.85, "cloud_col": Color(0.92, 0.6, 0.26), "storms": [],
			"atmo": Color(1.0, 0.62, 0.25), "atmo_k": 1.3, "atmo_thick": 0.12}},
	# 46-47 Ivren (IC 1257)
	{"name": "Halde", "dev": 1, "res": 2, "system": 14, "angle": 40.0, "orbit": 280.0, "radius": 56.0, "cheap": [2, 3], "dear": [0, 4],
		"look": {"gen": {"type": "desert", "plates": 16, "cont": 0.55, "mountains": 0.3, "hills": 0.3, "relief": 0.12, "crags": 0.05, "erg": -0.3, "massif_at": 0.5, "canyon_at": 0.86, "terraces": 14.0, "erode": 0.9, "draa_n": 20, "dune_k": 0.3, "slip_k": 0.2, "reg": 0.55, "tone": 0.6, "tone_k": 0.15, "crescents": 0.0, "frost": 0.6, "rock": Color(0.5, 0.24, 0.12), "salt": Color(0.98, 0.9, 0.78)},
			"kind": "desert", "seed": 401, "dot": Color(0.88, 0.66, 0.44),
			"land": [Color(0.4, 0.2, 0.12), Color(0.7, 0.42, 0.24), Color(0.88, 0.66, 0.44), Color(0.98, 0.88, 0.7)],
			"sea": 0.0, "caps": 0.04, "craters": 0,
			"clouds": 0.22, "cloud_col": Color(0.98, 0.88, 0.7), "storms": [[20.0, 60.0, 28.0]],
			"atmo": Color(1, 0.7, 0.45), "atmo_k": 0.75, "atmo_thick": 0.07}},
	{"name": "Wenna", "dev": 1, "res": 1, "system": 14, "angle": 220.0, "orbit": 400.0, "radius": 70.0, "cheap": [5], "dear": [6],
		"ring": [1.6, 2.2, 70.0], "ring_tex": "wenna",
		"look": {"gen": {"type": "giant", "bands": 12, "contrast": 0.5, "turb": 0.6, "festoons": 0.3, "curls": 0.9, "edge": 0.12, "streak": 0.1, "polar": 58.0, "polar_col": Color(0.42, 0.3, 0.5), "hood": 0.3, "hood_col": Color(0.9, 0.82, 0.92), "pearls": 3,
				"ovals": [[-34.0, 300.0, 6.0, Color(0.3, 0.2, 0.36)]], "ring": {"kind": "narrow", "seed": 41, "count": 12}},
			"kind": "gas", "seed": 407, "dot": Color(0.8, 0.66, 0.82), "bands": 10.0,
			"land": [Color(0.3, 0.2, 0.36), Color(0.56, 0.4, 0.62), Color(0.8, 0.66, 0.82), Color(0.96, 0.9, 0.96)],
			"sea": 0.0, "caps": 0.0, "craters": 0, "spot": Color(0.96, 0.9, 0.96), "spot_k": 0.7,
			"clouds": 0.0, "cloud_col": Color(0.96, 0.9, 0.96), "storms": [[-18.0, 120.0, 26.0]],
			"atmo": Color(0.8, 0.6, 1), "atmo_k": 1.1, "atmo_thick": 0.11}},
	# 48-49 Calder (NGC 5634)
	{"name": "Brae", "dev": 1, "res": 2, "system": 15, "angle": 120.0, "orbit": 260.0, "radius": 46.0, "cheap": [0, 5], "dear": [2],
		"look": {"gen": {"type": "ice", "plates": 12, "cont": 0.45, "mountains": 0.3, "hills": 0.2, "relief": 0.04, "crags": 0.02, "leads_n": 12, "lead_w": 0.005, "leads_open": 0.2, "plains": 1.0, "open_at": 0.6, "snow_blue": 0.1, "blue_ice": Color(0.5, 0.68, 0.86), "rock": Color(0.34, 0.34, 0.36)},
			"kind": "ice", "seed": 413, "dot": Color(0.88, 0.93, 0.98),
			"land": [Color(0.5, 0.6, 0.72), Color(0.7, 0.8, 0.9), Color(0.88, 0.93, 0.98), Color(1, 1, 1)],
			"sea": 0.1, "sea_deep": Color(0.04, 0.1, 0.24), "sea_shallow": Color(0.16, 0.36, 0.55), "liquid": "water",
			"caps": 0.0, "craters": 8,
			"clouds": 0.3, "cloud_col": Color(0.95, 0.98, 1.0), "storms": [],
			"atmo": Color(0.5, 0.72, 1), "atmo_k": 0.8, "atmo_thick": 0.07}},
	{"name": "Tolt", "dev": 1, "res": 2, "system": 15, "angle": 300.0, "orbit": 380.0, "radius": 40.0, "cheap": [4], "dear": [3, 6],
		"look": {"gen": {"type": "real", "src": "ganymede.png", "flip": "v", "shift": 0.4, "fill_poles": true, "eq": 0.8, "eq_grid": 96, "eq_con": 0.5, "soften": 0.25, "detail": 0.3,
				"poles_at": 58.0, "poles_gen": {"type": "moon", "base": 0.55, "mottle": 0.15, "fine": 0.3, "fine_f": 25.0, "crater_k": 1.5, "craters": 120, "rays": 0, "spread": 1.0},
				"tint": [Color(0.32, 0.3, 0.32), Color(0.5, 0.47, 0.47), Color(0.7, 0.67, 0.65), Color(0.88, 0.86, 0.84)]},
			"kind": "rock", "seed": 419, "dot": Color(0.56, 0.54, 0.52),
			"land": [Color(0.2, 0.19, 0.2), Color(0.38, 0.36, 0.36), Color(0.56, 0.54, 0.52), Color(0.76, 0.74, 0.72)],
			"sea": 0.0, "caps": 0.0, "craters": 50, "clouds": 0.0,
			"atmo": Color(0, 0, 0), "atmo_k": 0.0, "atmo_thick": 0.0}},
	# 50-51 Thessa (NGC 6426)
	{"name": "Cairn", "dev": 1, "res": 2, "system": 16, "angle": 200.0, "orbit": 270.0, "radius": 50.0, "cheap": [2, 4], "dear": [0, 6],
		"look": {"gen": {"type": "lava", "plates": 9, "crust_lift": 1.3, "relief": 0.09, "crags": 0.04, "fine": 0.01, "cont": 0.5, "mountains": 0.45, "hills": 0.15, "volcanoes": 24},
			"kind": "lava", "seed": 425, "dot": Color(0.95, 0.4, 0.15),
			"land": [Color(0.12, 0.08, 0.07), Color(0.26, 0.16, 0.12), Color(0.42, 0.26, 0.18), Color(0.6, 0.42, 0.3)],
			"sea": 0.18, "sea_deep": Color(0.25, 0.05, 0.02), "sea_shallow": Color(1.0, 0.45, 0.1), "liquid": "lava",
			"glow": Color(1.0, 0.42, 0.1), "caps": 0.0, "craters": 0,
			"clouds": 0.2, "cloud_col": Color(0.4, 0.36, 0.34), "storms": [],
			"atmo": Color(1.0, 0.45, 0.2), "atmo_k": 0.6, "atmo_thick": 0.06}},
	{"name": "Mereth", "dev": 1, "res": 3, "system": 16, "angle": 30.0, "orbit": 390.0, "radius": 60.0, "cheap": [3, 5], "dear": [6],
		"look": {"gen": {"sea_deep": Color(0.04, 0.08, 0.13), "sea_shallow": Color(0.16, 0.3, 0.36), "type": "terra", "plates": 12, "cont": 0.6, "mountains": 0.45, "hills": 0.2, "continents": 0.45, "wet": 0.0, "belts": 0.3, "warm": 0.05, "relief": 0.06, "crags": 0.03, "fine": 0.02, "veg": Color(0.3, 0.36, 0.2), "sand": Color(0.76, 0.7, 0.54), "rock": Color(0.46, 0.42, 0.36), "shelf": Color(0.3, 0.55, 0.6)},
			"kind": "ocean", "seed": 431, "dot": Color(0.14, 0.5, 0.6),
			"land": [Color(0.62, 0.52, 0.34), Color(0.5, 0.42, 0.26), Color(0.38, 0.4, 0.24), Color(0.84, 0.8, 0.66)],
			"sea": 0.66, "sea_deep": Color(0.03, 0.12, 0.24), "sea_shallow": Color(0.14, 0.5, 0.6), "liquid": "water",
			"caps": 0.05, "craters": 0,
			"clouds": 0.45, "cloud_col": Color(1.0, 1.0, 1.0), "storms": [[18.0, 40.0, 32.0], [-22.0, 210.0, 26.0]],
			"atmo": Color(0.4, 0.8, 0.95), "atmo_k": 1.0, "atmo_thick": 0.09}},
	# 52-53 Ombral (NGC 6356)
	{"name": "Sorrel", "dev": 1, "res": 1, "system": 17, "angle": 80.0, "orbit": 270.0, "radius": 52.0, "cheap": [5, 6], "dear": [0, 2],
		"look": {"gen": {"type": "terra", "plates": 16, "cont": 0.5, "mountains": 0.3, "hills": 0.2, "continents": 0.3, "wet": -0.4, "belts": 0.2, "warm": 0.2, "relief": 0.06, "crags": 0.02, "fine": 0.02, "veg": Color(0.78, 0.7, 0.62), "sand": Color(0.96, 0.93, 0.88), "rock": Color(0.6, 0.52, 0.46), "shelf": Color(0.85, 0.8, 0.45)},
			"kind": "salt", "seed": 437, "dot": Color(0.94, 0.9, 0.86),
			"land": [Color(0.7, 0.62, 0.56), Color(0.84, 0.78, 0.72), Color(0.94, 0.9, 0.86), Color(1, 0.98, 0.96)],
			"sea": 0.2, "sea_deep": Color(0.1, 0.16, 0.2), "sea_shallow": Color(0.5, 0.7, 0.72), "liquid": "acid",
			"caps": 0.0, "craters": 0,
			"clouds": 0.12, "cloud_col": Color(1.0, 1.0, 1.0), "storms": [],
			"atmo": Color(0.9, 0.85, 0.8), "atmo_k": 0.6, "atmo_thick": 0.06}},
	{"name": "Parr", "dev": 1, "res": 1, "system": 17, "angle": 250.0, "orbit": 390.0, "radius": 66.0, "cheap": [4], "dear": [3],
		"look": {"gen": {"type": "giant", "bands": 28, "contrast": 1.1, "turb": 1.1, "festoons": 1.2, "curls": 1.1, "edge": 0.08, "streak": 0.14, "polar": 62.0, "polar_col": Color(0.48, 0.38, 0.3), "pearls": 18,
				"hues": [Color(0.9, 0.6, 0.3), Color(0.98, 0.94, 0.86), Color(0.5, 0.3, 0.2)],
				"ovals": [[-20.0, 230.0, 8.0, Color(0.85, 0.42, 0.22)], [34.0, 90.0, 3.5, Color(0.98, 0.95, 0.88)], [-40.0, 20.0, 2.5, Color(0.98, 0.95, 0.88)]]},
			"kind": "gas", "seed": 443, "dot": Color(0.88, 0.74, 0.52), "bands": 12.0,
			"land": [Color(0.44, 0.3, 0.18), Color(0.7, 0.52, 0.32), Color(0.88, 0.74, 0.52), Color(0.98, 0.92, 0.8)],
			"sea": 0.0, "caps": 0.0, "craters": 0, "spot": Color(0.98, 0.92, 0.8), "spot_k": 0.7,
			"clouds": 0.0, "cloud_col": Color(0.98, 0.92, 0.8), "storms": [[-18.0, 120.0, 26.0]],
			"atmo": Color(1, 0.82, 0.5), "atmo_k": 1.1, "atmo_thick": 0.11}},
	# 54-55 Fenn (G048.60+00.02)
	{"name": "Ashby", "dev": 1, "res": 2, "system": 18, "angle": 160.0, "orbit": 250.0, "radius": 48.0, "cheap": [5], "dear": [0, 2],
		"look": {"gen": {"type": "terra", "plates": 14, "cont": 0.55, "mountains": 0.5, "hills": 0.3, "continents": 0.3, "wet": -0.6, "belts": 0.1, "warm": 0.2, "relief": 0.1, "crags": 0.05, "fine": 0.02, "veg": Color(0.3, 0.24, 0.32), "sand": Color(0.55, 0.46, 0.6), "rock": Color(0.12, 0.1, 0.14), "shelf": Color(0.7, 0.55, 0.9)},
			"kind": "glass", "seed": 449, "dot": Color(0.34, 0.46, 0.8),
			"land": [Color(0.14, 0.12, 0.16), Color(0.3, 0.24, 0.32), Color(0.56, 0.46, 0.6), Color(0.8, 0.72, 0.86)],
			"sea": 0.3, "sea_deep": Color(0.04, 0.08, 0.16), "sea_shallow": Color(0.34, 0.46, 0.8), "liquid": "glass",
			"caps": 0.0, "craters": 0, "clouds": 0.0,
			"atmo": Color(0.6, 0.6, 1), "atmo_k": 0.45, "atmo_thick": 0.05}},
	{"name": "Wick", "dev": 1, "res": 2, "system": 18, "angle": 340.0, "orbit": 360.0, "radius": 44.0, "cheap": [3, 6], "dear": [4],
		"look": {"gen": {"type": "desert", "plates": 13, "cont": 0.5, "mountains": 0.25, "hills": 0.3, "relief": 0.1, "crags": 0.04, "erg": -0.4, "massif_at": 0.8, "pans": 0.16, "draa_n": 24, "dune_k": 0.3, "slip_k": 0.2, "reg": 0.42, "tone": 0.6, "tone_k": 0.15, "crescents": 0.0, "frost": 0.7, "rock": Color(0.26, 0.22, 0.18), "salt": Color(0.96, 0.95, 0.9)},
			"kind": "desert", "seed": 455, "dot": Color(0.8, 0.74, 0.62),
			"land": [Color(0.36, 0.3, 0.24), Color(0.6, 0.52, 0.42), Color(0.8, 0.74, 0.62), Color(0.94, 0.9, 0.82)],
			"sea": 0.0, "caps": 0.04, "craters": 0,
			"clouds": 0.22, "cloud_col": Color(0.94, 0.9, 0.82), "storms": [[20.0, 60.0, 28.0]],
			"atmo": Color(0.9, 0.8, 0.66), "atmo_k": 0.75, "atmo_thick": 0.07}},
	# 56-57 Yarrow (BH 176)
	{"name": "Tarn", "dev": 1, "res": 3, "system": 19, "angle": 10.0, "orbit": 290.0, "radius": 58.0, "cheap": [0, 4], "dear": [6, 5],
		"look": {"gen": {"sea_deep": Color(0.02, 0.12, 0.12), "sea_shallow": Color(0.1, 0.36, 0.32), "type": "terra", "plates": 40, "cont": 0.3, "mountains": 0.25, "hills": 0.25, "continents": 0.08, "wet": 0.15, "belts": 0.25, "warm": 0.25, "relief": 0.05, "crags": 0.02, "fine": 0.025, "veg": Color(0.3, 0.34, 0.18), "sand": Color(0.78, 0.66, 0.48), "rock": Color(0.42, 0.34, 0.26), "shelf": Color(0.35, 0.62, 0.6)},
			"kind": "ocean", "seed": 461, "dot": Color(0.1, 0.46, 0.56),
			"land": [Color(0.66, 0.5, 0.36), Color(0.5, 0.36, 0.24), Color(0.32, 0.36, 0.22), Color(0.86, 0.8, 0.7)],
			"sea": 0.66, "sea_deep": Color(0.02, 0.1, 0.2), "sea_shallow": Color(0.1, 0.46, 0.56), "liquid": "water",
			"caps": 0.05, "craters": 0,
			"clouds": 0.45, "cloud_col": Color(1.0, 1.0, 1.0), "storms": [[18.0, 40.0, 32.0], [-22.0, 210.0, 26.0]],
			"atmo": Color(0.4, 0.75, 1), "atmo_k": 1.0, "atmo_thick": 0.09}},
	{"name": "Gorse", "dev": 1, "res": 2, "system": 19, "angle": 190.0, "orbit": 400.0, "radius": 42.0, "cheap": [2], "dear": [3],
		"look": {"gen": {"type": "real", "src": "callisto.png", "flip": "h", "shift": 0.2, "fill_poles": true, "eq": 0.95, "eq_grid": 96, "eq_con": 0.6, "soften": 0.25, "detail": 0.35, "contrast": 0.85,
				"poles_at": 58.0, "poles_gen": {"type": "moon", "base": 0.5, "mottle": 0.22, "fine": 0.3, "fine_f": 25.0, "crater_k": 1.5, "craters": 220, "rays": 0, "spread": 1.0},
				"tint": [Color(0.36, 0.26, 0.2), Color(0.52, 0.4, 0.3), Color(0.7, 0.58, 0.46), Color(0.9, 0.82, 0.72)]},
			"kind": "rock", "seed": 467, "dot": Color(0.68, 0.56, 0.46),
			"land": [Color(0.3, 0.22, 0.18), Color(0.5, 0.38, 0.3), Color(0.68, 0.56, 0.46), Color(0.84, 0.76, 0.68)],
			"sea": 0.0, "caps": 0.0, "craters": 50, "clouds": 0.0,
			"atmo": Color(0, 0, 0), "atmo_k": 0.0, "atmo_thick": 0.0}},
	# 58-59 Sedge (Pal 1)
	{"name": "Quill", "dev": 1, "res": 2, "system": 20, "angle": 260.0, "orbit": 280.0, "radius": 50.0, "cheap": [0, 3], "dear": [2, 4],
		"look": {"gen": {"type": "ice", "plates": 16, "cont": 0.55, "mountains": 0.55, "hills": 0.3, "relief": 0.08, "crags": 0.04, "plains": 0.3, "open_at": 0.5, "snow_blue": 0.45, "blue_ice": Color(0.3, 0.56, 0.86), "rock": Color(0.22, 0.24, 0.3)},
			"kind": "ice", "seed": 473, "dot": Color(0.86, 0.9, 0.96),
			"land": [Color(0.46, 0.56, 0.66), Color(0.66, 0.76, 0.86), Color(0.86, 0.9, 0.96), Color(1, 1, 1)],
			"sea": 0.1, "sea_deep": Color(0.04, 0.1, 0.24), "sea_shallow": Color(0.16, 0.36, 0.55), "liquid": "water",
			"caps": 0.0, "craters": 8,
			"clouds": 0.3, "cloud_col": Color(0.95, 0.98, 1.0), "storms": [],
			"atmo": Color(0.55, 0.78, 1), "atmo_k": 0.8, "atmo_thick": 0.07}},
	{"name": "Dross", "dev": 1, "res": 2, "system": 20, "angle": 90.0, "orbit": 380.0, "radius": 46.0, "cheap": [6], "dear": [5],
		"look": {"gen": {"type": "lava", "plates": 14, "crust_lift": 1.4, "relief": 0.06, "crags": 0.02, "fine": 0.01, "cont": 0.5, "mountains": 0.25, "hills": 0.1, "volcanoes": 8, "ash": Color(0.52, 0.48, 0.42)},
			"kind": "lava", "seed": 479, "dot": Color(0.95, 0.4, 0.15),
			"land": [Color(0.1, 0.07, 0.07), Color(0.22, 0.14, 0.12), Color(0.36, 0.22, 0.16), Color(0.54, 0.38, 0.28)],
			"sea": 0.18, "sea_deep": Color(0.25, 0.05, 0.02), "sea_shallow": Color(1.0, 0.45, 0.1), "liquid": "lava",
			"glow": Color(1.0, 0.42, 0.1), "caps": 0.0, "craters": 0,
			"clouds": 0.2, "cloud_col": Color(0.4, 0.36, 0.34), "storms": [],
			"atmo": Color(1.0, 0.45, 0.2), "atmo_k": 0.6, "atmo_thick": 0.06}},
	# 60-61 Varn (NGC 5986)
	{"name": "Lusk", "dev": 1, "res": 1, "system": 21, "angle": 140.0, "orbit": 300.0, "radius": 72.0, "cheap": [5, 3], "dear": [6],
		"look": {"gen": {"type": "giant", "bands": 8, "contrast": 0.55, "turb": 0.6, "festoons": 0.0, "curls": 0.5, "edge": 0.18, "streak": 0.15, "polar": 64.0, "polar_col": Color(0.2, 0.3, 0.55), "pearls": 5,
				"ovals": [[-22.0, 150.0, 7.0, Color(0.12, 0.18, 0.42)], [-30.0, 190.0, 2.0, Color(0.95, 0.97, 1)]]},
			"kind": "gas", "seed": 485, "dot": Color(0.54, 0.68, 0.86), "bands": 8.0,
			"land": [Color(0.18, 0.26, 0.44), Color(0.3, 0.44, 0.66), Color(0.54, 0.68, 0.86), Color(0.86, 0.92, 0.98)],
			"sea": 0.0, "caps": 0.0, "craters": 0, "spot": Color(0.86, 0.92, 0.98), "spot_k": 0.7,
			"clouds": 0.0, "cloud_col": Color(0.86, 0.92, 0.98), "storms": [[-18.0, 120.0, 26.0]],
			"atmo": Color(0.5, 0.7, 1), "atmo_k": 1.1, "atmo_thick": 0.11}},
	{"name": "Scree", "dev": 1, "res": 2, "system": 21, "angle": 320.0, "orbit": 410.0, "radius": 38.0, "cheap": [2, 4], "dear": [0],
		"look": {"gen": {"type": "real", "src": "moon.jpg", "flip": "h", "shift": 0.15, "contrast": 1.2, "two_tone": [0.85, Color(0.22, 0.15, 0.1)],
				"tint": [Color(0.42, 0.4, 0.42), Color(0.62, 0.6, 0.62), Color(0.82, 0.8, 0.82), Color(0.95, 0.94, 0.95)]},
			"kind": "rock", "seed": 491, "dot": Color(0.6, 0.58, 0.6),
			"land": [Color(0.22, 0.2, 0.22), Color(0.42, 0.4, 0.42), Color(0.6, 0.58, 0.6), Color(0.8, 0.78, 0.8)],
			"sea": 0.0, "caps": 0.0, "craters": 50, "clouds": 0.0,
			"atmo": Color(0, 0, 0), "atmo_k": 0.0, "atmo_thick": 0.0}},
	# 62-63 Ilis (M54)
	{"name": "Rook", "dev": 1, "res": 2, "system": 22, "angle": 300.0, "orbit": 270.0, "radius": 54.0, "cheap": [6, 2], "dear": [0, 4],
		"look": {"gen": {"type": "desert", "plates": 14, "cont": 0.55, "mountains": 0.35, "hills": 0.25, "relief": 0.1, "crags": 0.04, "erg": -0.25,
				"massif_at": 0.6, "canyon_at": 0.92, "frost": 0.85, "rift": [80.0, 40.0, 0.06], "terraces": 9.0, "draa_n": 18, "bend": 0.14, "rock": Color(0.42, 0.16, 0.08), "salt": Color(0.95, 0.88, 0.8),
				"dune_k": 0.35, "slip_k": 0.22, "reg": 0.5, "tone": 0.58, "tone_k": 0.15, "crescents": 0.0},
			"kind": "desert", "seed": 497, "dot": Color(0.88, 0.56, 0.3),
			"land": [Color(0.46, 0.18, 0.1), Color(0.72, 0.34, 0.16), Color(0.88, 0.56, 0.3), Color(0.98, 0.8, 0.58)],
			"sea": 0.0, "caps": 0.04, "craters": 0,
			"clouds": 0.22, "cloud_col": Color(0.98, 0.8, 0.58), "storms": [[20.0, 60.0, 28.0]],
			"atmo": Color(1, 0.6, 0.36), "atmo_k": 0.75, "atmo_thick": 0.07}},
	{"name": "Hollin", "dev": 1, "res": 1, "system": 22, "angle": 120.0, "orbit": 390.0, "radius": 48.0, "cheap": [5], "dear": [3, 4],
		"look": {"gen": {"type": "terra", "plates": 24, "cont": 0.45, "mountains": 0.3, "hills": 0.2, "continents": 0.2, "wet": -0.4, "belts": 0.2, "warm": -0.1, "relief": 0.06, "crags": 0.02, "fine": 0.02, "veg": Color(0.74, 0.7, 0.74), "sand": Color(0.95, 0.94, 0.96), "rock": Color(0.55, 0.5, 0.54), "shelf": Color(0.7, 0.85, 0.55)},
			"kind": "salt", "seed": 503, "dot": Color(0.92, 0.9, 0.92),
			"land": [Color(0.66, 0.6, 0.62), Color(0.8, 0.76, 0.78), Color(0.92, 0.9, 0.92), Color(1, 1, 1)],
			"sea": 0.2, "sea_deep": Color(0.1, 0.16, 0.2), "sea_shallow": Color(0.5, 0.7, 0.72), "liquid": "acid",
			"caps": 0.0, "craters": 0,
			"clouds": 0.12, "cloud_col": Color(1.0, 1.0, 1.0), "storms": [],
			"atmo": Color(0.9, 0.88, 0.95), "atmo_k": 0.6, "atmo_thick": 0.06}},
	# 64-65 Tamsin (NGC 1261)
	{"name": "Fable", "dev": 1, "res": 3, "system": 23, "angle": 60.0, "orbit": 280.0, "radius": 60.0, "cheap": [0, 3], "dear": [2, 6],
		"look": {"gen": {"warm": 0.2, "sea_deep": Color(0.02, 0.08, 0.26), "sea_shallow": Color(0.08, 0.36, 0.62), "type": "terra", "plates": 22, "cont": 0.5, "mountains": 0.35, "hills": 0.22, "continents": 0.25, "wet": 0.05, "belts": 0.35, "relief": 0.05, "crags": 0.02, "fine": 0.02, "veg": Color(0.28, 0.42, 0.2), "sand": Color(0.86, 0.76, 0.56), "rock": Color(0.5, 0.44, 0.36), "shelf": Color(0.32, 0.64, 0.7)},
			"kind": "ocean", "seed": 509, "dot": Color(0.16, 0.52, 0.62),
			"land": [Color(0.7, 0.56, 0.4), Color(0.56, 0.44, 0.3), Color(0.4, 0.42, 0.28), Color(0.88, 0.84, 0.72)],
			"sea": 0.66, "sea_deep": Color(0.03, 0.1, 0.22), "sea_shallow": Color(0.16, 0.52, 0.62), "liquid": "water",
			"caps": 0.05, "craters": 0,
			"clouds": 0.45, "cloud_col": Color(1.0, 1.0, 1.0), "storms": [[18.0, 40.0, 32.0], [-22.0, 210.0, 26.0]],
			"atmo": Color(0.45, 0.8, 1), "atmo_k": 1.0, "atmo_thick": 0.09}},
	{"name": "Gloam", "dev": 1, "res": 2, "system": 23, "angle": 240.0, "orbit": 380.0, "radius": 46.0, "cheap": [5, 4], "dear": [2],
		"look": {"gen": {"type": "desert", "plates": 14, "cont": 0.5, "mountains": 0.4, "hills": 0.25, "relief": 0.1, "crags": 0.05, "erg": 0.05, "massif_at": 0.66, "canyon_at": 0.92, "pans": 0.14, "draa_n": 18, "bend": 0.12, "dune_k": 0.35, "slip_k": 0.25, "reg": 0.4, "tone": 0.62, "tone_k": 0.15, "crescents": 0.0, "rock": Color(0.08, 0.05, 0.05), "salt": Color(0.98, 0.7, 0.3)},
			"kind": "glass", "seed": 515, "dot": Color(0.24, 0.54, 0.5),
			"land": [Color(0.18, 0.1, 0.08), Color(0.38, 0.22, 0.14), Color(0.68, 0.44, 0.24), Color(0.88, 0.7, 0.46)],
			"sea": 0.3, "sea_deep": Color(0.06, 0.12, 0.12), "sea_shallow": Color(0.24, 0.54, 0.5), "liquid": "glass",
			"caps": 0.0, "craters": 0, "clouds": 0.0,
			"atmo": Color(0.7, 0.5, 1), "atmo_k": 0.45, "atmo_thick": 0.05}},
	# 66-67 Orrin (G007.47+00.05)
	{"name": "Wold", "dev": 1, "res": 2, "system": 24, "angle": 180.0, "orbit": 290.0, "radius": 58.0, "cheap": [2, 6], "dear": [0, 5],
		"look": {"gen": {"type": "desert", "plates": 10, "cont": 0.45, "mountains": 0.3, "hills": 0.15, "relief": 0.08, "crags": 0.03, "erg": 0.5, "massif_at": 0.92, "draa_n": 12, "bend": 0.05, "dune_k": 0.5, "slip_k": 0.35, "reg": 0.5, "tone": 0.6, "tone_k": 0.12, "crescents": 0.0, "frost": 0.8, "rock": Color(0.3, 0.18, 0.1), "salt": Color(0.98, 0.94, 0.82)},
			"kind": "desert", "seed": 521, "dot": Color(0.86, 0.72, 0.5),
			"land": [Color(0.42, 0.28, 0.16), Color(0.68, 0.5, 0.3), Color(0.86, 0.72, 0.5), Color(0.96, 0.9, 0.74)],
			"sea": 0.0, "caps": 0.04, "craters": 0,
			"clouds": 0.22, "cloud_col": Color(0.96, 0.9, 0.74), "storms": [[20.0, 60.0, 28.0]],
			"atmo": Color(1, 0.78, 0.5), "atmo_k": 0.75, "atmo_thick": 0.07}},
	{"name": "Cress", "dev": 1, "res": 2, "system": 24, "angle": 20.0, "orbit": 400.0, "radius": 44.0, "cheap": [4], "dear": [3],
		"look": {"gen": {"type": "terra", "plates": 18, "cont": 0.5, "mountains": 0.35, "hills": 0.22, "continents": 0.25, "wet": 0.1, "belts": 0.2, "warm": -0.25, "relief": 0.05, "crags": 0.02, "fine": 0.02, "veg": Color(0.32, 0.38, 0.3), "sand": Color(0.7, 0.7, 0.62), "rock": Color(0.44, 0.44, 0.46), "shelf": Color(0.4, 0.62, 0.72)},
			"kind": "ice", "seed": 527, "dot": Color(0.88, 0.92, 0.96),
			"land": [Color(0.52, 0.6, 0.68), Color(0.72, 0.8, 0.86), Color(0.88, 0.92, 0.96), Color(1, 1, 1)],
			"sea": 0.1, "sea_deep": Color(0.04, 0.1, 0.24), "sea_shallow": Color(0.16, 0.36, 0.55), "liquid": "water",
			"caps": 0.0, "craters": 8,
			"clouds": 0.3, "cloud_col": Color(0.95, 0.98, 1.0), "storms": [],
			"atmo": Color(0.6, 0.8, 1), "atmo_k": 0.8, "atmo_thick": 0.07}},
	# Solferine (named 2026-12-23; its maps keep the file name carmine), Karst's spice world at Sable, in Cerule's old place (the user, 2026-12-23: "There should be
	# 4 spice producing planets one for each faction at the start"): a crimson, near-black glassy desert. Baked
	# 2026-12-23 by bake_worlds.gd to match its marble (the Ace's card): black-glass dunes with a thin crimson gleam on
	# the crests, thin broken fissures glowing ember red ("veins": lava, so they glow on the night side) and a few hot
	# specks; no orange plains, so it never reads as Mars. Last in the table so no planet changes index.
	{"name": "Solferine", "map": "carmine", "dev": 2, "res": 3, "system": 12, "angle": 320.0, "orbit": 540.0, "radius": 54.0, "spice": true, "cheap": [13], "dear": [0, 5],
		"look": {"gen": {"type": "desert", "plates": 11, "cont": 0.45, "mountains": 0.3, "hills": 0.2, "relief": 0.08, "crags": 0.03, "erg": 0.25, "massif_at": 0.86, "draa_n": 30, "bend": 0.07, "dune_k": 0.45, "slip_k": 0.35, "reg": 0.3,
				"rock": Color(0.05, 0.008, 0.014), "salt": Color(0.16, 0.02, 0.035),
				"glass": 1.0, "gleam": Color(0.95, 0.3, 0.32), "veins": 1.0, "vein_w": 0.035, "vein_f": 2.2, "specks": 1.0,
				"hot": Color(1.0, 0.12, 0.06), "pale": Color(1.0, 0.65, 0.35)},
			"kind": "desert", "seed": 541, "dot": Color(0.85, 0.12, 0.2), "dunes": 1.0,
			"liquid": "lava", "glow": Color(1.0, 0.12, 0.06),
			"land": [Color(0.025, 0.0, 0.006), Color(0.1, 0.008, 0.018), Color(0.26, 0.018, 0.035), Color(0.42, 0.03, 0.05)],
			"dust": Color(0.12, 0.01, 0.025),
			"sea": 0.0, "caps": 0.0, "craters": 0,
			"clouds": 0.12, "cloud_col": Color(0.45, 0.16, 0.16), "storms": [[16.0, 120.0, 24.0]],
			"atmo": Color(0.85, 0.12, 0.16), "atmo_k": 0.8, "atmo_thick": 0.07}},
]

# the default reach of a system (each has its own "reach", Data.system_reach); kept for older code
const SYSTEM_REACH := 560.0
# the edge of the map, about Sagittarius A* (the origin): Betelgeuse sits ~6100 out
const WORLD_EDGE := 6900.0

const UPGRADE_KEYS := ["hold", "shield", "engine", "guns", "tank"] # ("hull" retired 2026-12-23: the shield is all)
const UPGRADE_ICONS := {"hold": "crate", "hull": "hull", "shield": "hull", "engine": "engine", "guns": "fire", "tank": "fuel"} # (shield wears the hull icon until it has its own)
const UPGRADE_COSTS := {
	"hold": [500, 1100, 2300, 4200],
	"hull": [400, 900, 1900, 3600],
	"engine": [600, 1300, 2600, 4800],
	"guns": [450, 1000, 2100, 3900],
	"tank": [400, 900, 1800, 3400], # +TANK_STEP spice each
	"shield": [400, 900, 1900, 3600], # +RunState.SHIELD_STEP each and faster recharge (took the retired hull row's prices)
}

# Hulls you can fly, bought at any port's shipyard (Trade Winds style). Base values; the four upgrades stack on
# top (+15 hold, +40 hull, +9 speed, +6 guns a level) and carry over when you change hull. model: the glb in
# assets/models/ships/ (the user's turnaround sheets); size: its largest dimension in m (tools/fleet_ships.py).
# Names, stats and prices are Claude's picks (2026-12-20). The pirates fly PIRATE_MODEL, never for sale.
# bay: how many fighters the hull carries and launches (the user, 2026-12-21: "The ship(s) we fly should be large
#   carriers ... smaller fighters that some ships can launch like the barge"; which hulls and how many: Claude's picks).
# engine: the glow at its nozzles (scripts/fx/engine_glow.gd; the user's ask, looks Claude's picks 2026-12-20):
#   style jet (tight plume), flare (wide flickering fan), pulse (throbbing knots), ring (a glowing ring);
#   col the glow, core the hot middle; nozzles: places on the model (m, nose -Z), read off its rear view with
#   tools/engine_probe.gd; size: nozzle radius (m); len: plume at full throttle (m); ring: ring radius (m).
# Every hull you fly is a carrier, drawn CARRIER_SCALE times its model's size (the user, 2026-12-21; same models).
# Pirates, traders and fighters stay at model size. 2.5 (Claude's pick): the Drifter 15 m against an 8 m pirate,
# the Barge 35 m; any more and a carrier dwarfs the planets it orbits (radius 48-72).
const CARRIER_SCALE := 2.5
const HULLS := [
	{"name": "Drifter", "model": "dune_ship", "size": 6.0, "hold": 20, "tank": 10, "hull": 100, "speed": 40, "guns": 10, "price": 1500, "class": "basic",
		"engine": {"style": "flare", "col": Color(1.0, 0.55, 0.16), "core": Color(1.0, 0.9, 0.6), "size": 0.28, "len": 3.2,
			"nozzles": [Vector3(-0.8, 0.37, 2.86), Vector3(0.8, 0.37, 2.86), Vector3(-0.79, -0.37, 2.78), Vector3(0.79, -0.37, 2.78)]}},
	{"name": "Mantle", "model": "flying_wing_dropship", "size": 7.0, "bay": 2, "hold": 40, "tank": 12, "hull": 100, "speed": 38, "guns": 8, "price": 1500, "class": "basic",
		"engine": {"style": "jet", "col": Color(0.2, 1.0, 0.6), "core": Color(0.85, 1.0, 0.9), "size": 0.32, "len": 4.5,
			"nozzles": [Vector3(-1.05, 0.13, 2.62), Vector3(1.05, 0.13, 2.62)]}},
	{"name": "Lancer", "model": "twin_hull_gunship", "size": 7.0, "hold": 26, "tank": 10, "hull": 120, "speed": 42, "guns": 18, "price": 1500, "class": "basic",
		"engine": {"style": "pulse", "col": Color(0.85, 0.3, 1.0), "core": Color(1.0, 0.85, 1.0), "size": 0.3, "len": 4.2,
			"nozzles": [Vector3(-1.1, 0.32, 3.38), Vector3(1.1, 0.32, 3.38), Vector3(-1.09, -0.49, 3.29), Vector3(1.09, -0.49, 3.29)]}},
	{"name": "Barge", "model": "monolith_cruiser", "size": 14.0, "bay": 6, "hold": 75, "tank": 24, "hull": 200, "speed": 30, "guns": 8, "price": 12000, "class": "big",
		# it flies standing (fin up, 14 m tall, 5.1 m long): the three big nozzles down the rear face's lower half
		"engine": {"style": "flare", "col": Color(1.0, 0.36, 0.08), "core": Color(1.0, 0.8, 0.45), "size": 0.44, "len": 6.5,
			"nozzles": [Vector3(0.0, -1.25, 2.6), Vector3(0.0, -2.89, 2.6), Vector3(0.0, -4.33, 2.36)]},
		"bays": [Vector3(0.25, -5.6, -1.9)]}, # (under the prow: the grey door)
	# RETIRED from the shipyard (2026-12-21): the Wheel's model is now the gates' long tube (scripts/gates.gd). The row
	# stays, so hull numbers (RunState.kind) keep their places; for_sale() skips it.
	{"name": "Wheel", "retired": true, "model": "spacing_guild", "size": 13.0, "hold": 90, "tank": 24, "hull": 150, "speed": 32, "guns": 10, "price": 8500,
		"engine": {"style": "ring", "col": Color(0.6, 0.45, 1.0), "core": Color(0.92, 0.88, 1.0), "size": 0.45, "len": 7.0,
			"ring": 4.8, "nozzles": [Vector3(0.0, 0.0, 35.0)]}},
	{"name": "Veil", "model": "bene_gesserit", "size": 6.5, "hold": 22, "tank": 12, "hull": 80, "speed": 52, "guns": 12, "price": 1500, "class": "basic",
		"engine": {"style": "jet", "col": Color(0.3, 0.55, 1.0), "core": Color(0.9, 0.95, 1.0), "size": 0.2, "len": 6.0,
			"nozzles": [Vector3(0.0, -0.07, 3.0)]}},
	{"name": "Regent", "model": "imperial", "size": 9.0, "bay": 4, "hold": 55, "tank": 18, "hull": 200, "speed": 50, "guns": 16, "price": 16000, "class": "big",
		"engine": {"style": "jet", "col": Color(1.0, 0.85, 0.5), "core": Color(1.0, 1.0, 0.92), "size": 0.34, "len": 5.0,
			"nozzles": [Vector3(-1.33, -0.08, 4.35), Vector3(1.33, -0.08, 4.35), Vector3(-1.33, -1.41, 4.35), Vector3(1.33, -1.41, 4.35)]},
		# where fighters come out and go in (Wing; the starboard side, model metres): the four bays along each flank
		"bays": [Vector3(1.8, -0.74, -0.35), Vector3(1.8, -0.74, -1.15), Vector3(1.8, -0.74, 0.73), Vector3(1.8, -0.74, -2.08)]},
	# HOUSE SHIPS as hulls (the user, 2026-12-23: "You should also be able ro use your planers ship as an option, ans
	# unlock it if you win with jt"): one per start planet, its house's design (HOUSE_SHIPS), comparable with the basic
	# four (Drifter's numbers, one lean each that fits its house). "class": "house", "house": the system it is from.
	# Bought only at that system's ports (for_sale_at); a start choice for its own side, for any once unlocked
	# (RunState.unlocked). "engine" here is a stand-in: the flight uses the house's own row in HOUSE_SHIPS. Leans Claude's.
	{"name": "Ossuren", "house": "Ossuren", "class": "house", "model": "house:ossuren", "size": 7.0, "hold": 20, "tank": 10, "hull": 100, "speed": 36, "guns": 10, "price": 1500,
		"engine": {"style": "pulse", "col": Color(0.95, 0.75, 0.36), "core": Color(1.0, 0.95, 0.8), "size": 0.35, "len": 2.5, "nozzles": [Vector3(0.0, 0.0, 3.0)]}},
	{"name": "Rusk", "house": "Rusk", "class": "house", "model": "house:rusk", "size": 7.0, "hold": 20, "tank": 10, "hull": 90, "speed": 40, "guns": 16, "price": 1500,
		"engine": {"style": "flare", "col": Color(0.95, 0.75, 0.36), "core": Color(1.0, 0.95, 0.8), "size": 0.35, "len": 2.5, "nozzles": [Vector3(0.0, 0.0, 3.0)]}},
	{"name": "Solenne", "house": "Solenne", "class": "house", "model": "house:solenne", "size": 7.0, "hold": 20, "tank": 14, "hull": 100, "speed": 42, "guns": 8, "price": 1500,
		"engine": {"style": "pulse", "col": Color(0.95, 0.75, 0.36), "core": Color(1.0, 0.95, 0.8), "size": 0.35, "len": 2.5, "nozzles": [Vector3(0.0, 0.0, 3.0)]}},
	{"name": "Vael", "house": "Vael", "class": "house", "model": "house:vael", "size": 7.0, "hold": 20, "tank": 10, "hull": 130, "speed": 36, "guns": 10, "price": 1500,
		"engine": {"style": "pulse", "col": Color(0.32, 0.48, 0.98), "core": Color(0.85, 0.9, 1.0), "size": 0.35, "len": 2.5, "nozzles": [Vector3(0.0, 0.0, 3.0)]}},
	{"name": "Rhime", "house": "Rhime", "class": "house", "model": "house:rhime", "size": 7.0, "hold": 20, "tank": 14, "hull": 110, "speed": 36, "guns": 10, "price": 1500,
		"engine": {"style": "jet", "col": Color(0.32, 0.48, 0.98), "core": Color(0.85, 0.9, 1.0), "size": 0.35, "len": 2.5, "nozzles": [Vector3(0.0, 0.0, 3.0)]}},
	{"name": "Lirr", "house": "Lirr", "class": "house", "model": "house:lirr", "size": 7.0, "hold": 20, "tank": 10, "hull": 90, "speed": 50, "guns": 10, "price": 1500,
		"engine": {"style": "flare", "col": Color(0.78, 0.3, 0.33), "core": Color(1.0, 0.6, 0.5), "size": 0.35, "len": 2.5, "nozzles": [Vector3(0.0, 0.0, 3.0)]}},
	{"name": "Karst", "house": "Karst", "class": "house", "model": "house:karst", "size": 7.0, "hold": 20, "tank": 10, "hull": 100, "speed": 36, "guns": 18, "price": 1500,
		"engine": {"style": "flare", "col": Color(0.78, 0.3, 0.33), "core": Color(1.0, 0.6, 0.5), "size": 0.35, "len": 2.5, "nozzles": [Vector3(0.0, 0.0, 3.0)]}},
	{"name": "Sable", "house": "Sable", "class": "house", "model": "house:sable", "size": 7.0, "hold": 20, "tank": 10, "hull": 120, "speed": 40, "guns": 12, "price": 1500,
		"engine": {"style": "pulse", "col": Color(0.78, 0.3, 0.33), "core": Color(1.0, 0.6, 0.5), "size": 0.35, "len": 2.5, "nozzles": [Vector3(0.0, 0.0, 3.0)]}},
	{"name": "Astrel", "house": "Astrel", "class": "house", "model": "house:astrel", "size": 7.0, "hold": 20, "tank": 10, "hull": 100, "speed": 40, "guns": 10, "price": 1500,
		"engine": {"style": "pulse", "col": Color(0.32, 0.48, 0.98), "core": Color(0.85, 0.9, 1.0), "size": 0.35, "len": 2.5, "nozzles": [Vector3(0.0, 0.0, 3.0)]}},
	{"name": "Nacre", "house": "Nacre", "class": "house", "model": "house:nacre", "size": 7.0, "hold": 20, "tank": 10, "hull": 100, "speed": 40, "guns": 8, "price": 1500,
		"engine": {"style": "pulse", "col": Color(0.62, 0.4, 0.9), "core": Color(0.95, 0.9, 1.0), "size": 0.35, "len": 2.5, "nozzles": [Vector3(0.0, 0.0, 3.0)]}},
	{"name": "Verdane", "house": "Verdane", "class": "house", "model": "house:verdane", "size": 7.0, "bay": 2, "bays": [Vector3(0.45, -0.75, -0.86)], "hold": 20, "tank": 10, "hull": 100, "speed": 36, "guns": 8, "price": 1500,
		"engine": {"style": "jet", "col": Color(0.62, 0.4, 0.9), "core": Color(0.95, 0.9, 1.0), "size": 0.35, "len": 2.5, "nozzles": [Vector3(0.0, 0.0, 3.0)]}},
	{"name": "Aurelline", "house": "Aurelline", "class": "house", "model": "house:aurelline", "size": 7.0, "hold": 20, "tank": 10, "hull": 80, "speed": 40, "guns": 10, "price": 1500,
		"engine": {"style": "jet", "col": Color(0.62, 0.4, 0.9), "core": Color(0.95, 0.9, 1.0), "size": 0.35, "len": 2.5, "nozzles": [Vector3(0.0, 0.0, 3.0)]}},
]
## Two classes of ship (the user, 2026-12-23: "The starter ships should be comparable, the other ships should be the
## expensive ones to buy"): four basic ships of about equal worth and price, each leaning one way (Drifter all round,
## Lancer guns, Mantle a card more and two fighters but slow, Veil fast and frail with the fewest cards), and two
## big ships, dear and clearly better (Barge the biggest hand, Regent the best all round), a goal for the middle of a
## run. Which ship is in which class: the coordinator's reading. Hand sizes are RunState.HOLD_CARDS, part slots
## RunState.PART_SLOTS. A big ship starts a run only once unlocked (RunState.LOCKED_STARTERS).
const STARTER_HULLS := ["Drifter", "Lancer", "Mantle", "Veil"]
const BIG_HULLS := ["Barge", "Regent"]


static func hull_index(name_: String) -> int:
	for i in HULLS.size():
		if String(HULLS[i].name) == name_:
			return i
	return 0


## The four basic hulls' indices, then the two big ones.
static func starter_hulls() -> Array[int]:
	var out: Array[int] = []
	for n in STARTER_HULLS + BIG_HULLS:
		out.append(hull_index(n))
	return out


## The start planets of side f (the user, 2026-12-23: "Instead of choosing a starting faction, you choose a starting
## planet"): the main port of each of its three systems, the seat first. The side of a start is
## system_faction(planet_system(p)) at the start; a system that later falls changes nothing.
static func starts(f: int) -> Array[int]:
	var out: Array[int] = []
	for sn in FACTIONS[f].systems:
		var best := -1
		for i in PLANETS.size():
			if is_market(i) and system_name(int(PLANETS[i].system)) == String(sn):
				if best < 0 or (bool(PLANETS[i].get("capital", false)) and not bool(PLANETS[best].get("capital", false))):
					best = i
		if best >= 0:
			out.append(best)
	return out


const PIRATE_MODEL := "harkonnen"
# the pirates' engines: harsh scarlet, four round nozzles (pushed toward orange 2026-12-23 so Karst's crimson fleet lights
# are not taken for pirates: was 1.0, 0.16, 0.08)
const PIRATE_ENGINE := {"style": "jet", "col": Color(1.0, 0.26, 0.04), "core": Color(1.0, 0.72, 0.45), "size": 0.4, "len": 4.0,
	"nozzles": [Vector3(-1.21, 0.68, 3.86), Vector3(1.21, 0.68, 3.86), Vector3(-1.21, -0.8, 3.86), Vector3(1.21, -0.8, 3.86)]}
const TRADER_MODELS := ["flying_wing_dropship", "twin_hull_gunship", "imperial"]
# The carriers' fighters (scripts/wing.gd). Shared numbers here; each kind's model is in assets/models/fighters/fighters.glb
# (tools/build_fighters_v2.py, from art/concept/fighters/01_carrier_fighters.png), drawn `scale` times its size (3-5 m).
# Numbers Claude's picks (2026-12-21).
const FIGHTER := {"scale": 1.0, "speed": 72.0, "turn": 3.2, "hp": 14.0, "guns": 5.0,
	"fire": 0.45, "range": 160.0, "cost": 180}
# The four kinds and their engine glows (rows as in HULLS; nozzles read off each model's rear, m, nose -Z).
# size: the model's largest dimension in m (tools/fighters.py).
const FIGHTER_KINDS := {
	"interceptor": {"size": 5.0, "engine": {"style": "jet", "col": Color(1.0, 0.5, 0.15), "core": Color(1.0, 0.88, 0.6),
		"size": 0.14, "len": 2.2, "nozzles": [Vector3(-0.55, 0.26, 2.48), Vector3(0.55, 0.26, 2.48),
			Vector3(-0.55, -0.11, 2.32), Vector3(0.55, -0.11, 2.32), Vector3(-1.78, -0.11, 1.8), Vector3(1.78, -0.11, 1.8)]}},
	"bomber": {"size": 4.5, "engine": {"style": "flare", "col": Color(1.0, 0.45, 0.12), "core": Color(1.0, 0.85, 0.55),
		"size": 0.28, "len": 2.0, "nozzles": [Vector3(-0.75, 0.41, 1.81), Vector3(0.75, 0.41, 1.81),
			Vector3(-2.0, -0.04, 0.8), Vector3(2.0, -0.04, 0.8)]}},
	"drone": {"size": 3.2, "engine": {"style": "pulse", "col": Color(1.0, 0.55, 0.15), "core": Color(1.0, 0.9, 0.65),
		"size": 0.12, "len": 1.4, "nozzles": [Vector3(-0.28, 0.11, 1.37), Vector3(0.28, 0.11, 1.37),
			Vector3(-1.45, 0.56, 0.79), Vector3(1.45, 0.56, 0.79), Vector3(-1.46, -0.3, 0.8), Vector3(1.46, -0.3, 0.8)]}},
	"scout": {"size": 4.5, "engine": {"style": "jet", "col": Color(1.0, 0.62, 0.2), "core": Color(1.0, 0.92, 0.7),
		"size": 0.18, "len": 1.8, "nozzles": [Vector3(-0.36, -0.34, 1.93), Vector3(0.36, -0.34, 1.93),
			Vector3(-1.8, -0.49, 1.18), Vector3(1.8, -0.49, 1.18), Vector3(-0.75, -0.75, 0.71), Vector3(0.75, -0.75, 0.71)]}},
}
# Each carrier's wing by hull name, one kind per launch slot (repeated if the bay is bigger). Claude's picks.
const WINGS := {
	"Mantle": ["interceptor", "interceptor", "scout"],
	"Regent": ["interceptor", "bomber", "interceptor", "bomber"],
	"Barge": ["bomber", "drone", "drone", "bomber", "drone", "scout"],
}
# a hull you leave is taken back for this share of its price
const TRADE_IN := 0.5


## Can hull h be bought at a shipyard (not a retired row)?
static func for_sale(h: int) -> bool:
	return not bool(HULLS[h].get("retired", false)) and String(HULLS[h].get("class", "")) != "house"


## For sale at port p: the general list, plus a house ship at its own system's ports.
static func for_sale_at(h: int, p: int) -> bool:
	if is_station(p):
		return false # (a station trades only)
	if String(HULLS[h].get("class", "")) == "house":
		return system_name(planet_system(p)) == String(HULLS[h].house)
	return for_sale(h)


## The side a start planet gives (its system's faction in FACTIONS, not the live holdings, which a running war changes).
static func start_side(p: int) -> int:
	return start_faction(planet_system(p))


## All twelve house hulls, in the order of their start planets (Data.starts).
static func house_hulls() -> Array[int]:
	var out: Array[int] = []
	for f in 4:
		for p in starts(f):
			if house_hull(p) >= 0:
				out.append(house_hull(p))
	return out


## The side house hull h belongs to (its house's system in FACTIONS), or -1.
static func house_side(h: int) -> int:
	for f in 4:
		if FACTIONS[f].systems.has(String(HULLS[h].get("house", ""))):
			return f
	return -1


## The house ship of start planet p (its system's design), or -1.
static func house_hull(p: int) -> int:
	var sn := system_name(planet_system(p))
	for i in HULLS.size():
		if String(HULLS[i].get("house", "")) == sn:
			return i
	return -1


static func hull_stat(h: int, k: String) -> int:
	return int(HULLS[h][k])


# ---------------------------------------------------------------- spice: the ships' fuel (the user, 2026-12-21:
# "Spice should work as gas for ships and there's should only be 3 spice planets in the galaxy"). The ship has its
# own tank (RunState.fuel, up to fuel_max: the hull's "tank" plus TANK_STEP per tank upgrade), filled at a port from
# spice in the hold first, then bought at the port's spice price. Numbers Claude's picks.
const SPICE := 1 # the common grade (Ochre's), the good that stands for fuel (its colour is the tank's)
## The three grades, one per spice world, lowest first (the user, 2026-12-22: "3 types of spice from teh 3 spice
## planets as well, of different grades"). Each row of GOODS says its "grade" (1-3, pips on the stall), "fuel" (tank
## units a crate gives: better grades burn longer) and "from" (the planet it is made on, the one place it is cheap).
## One tank, one fuel number: any grade fills it by its strength. Numbers Claude's picks.
const SPICES: Array[int] = [1, 7, 8, 13]
## Each grade's price away from its source: [share next door, rise per 1000 units from the source, most]. The better
## grades start dearer (their base) but sell for less next door and stop lower, so a long haul of Azure pays most per crate but
## costs the most gold up front, and no one run beats the rest (DESIGN.md "Three grades").
const SPICE_CURVE := {1: [1.3, 0.35, 2.6], 7: [1.0, 0.3, 2.1], 8: [0.8, 0.3, 1.75], 13: [0.75, 0.3, 1.6]}
const TANK_STEP := 6 # spice per tank upgrade
const BURN_CRUISE := 0.0 # spice a second at full speed: none since spice cards are the only fuel (the coordinator: "Cruising must never need fuel"; was 0.025)
const BURN_FOLD := 0.6 # spice a second while the fold drive runs, the only burn: about 0.3 a day of distance folded, so an Ochre card (half a Drifter tank) folds ~17 days of travel (0.35 while gold bought fuel)
const BURN_FIGHTER := 0.004 # spice a second for each fighter out
const RESERVE_SPEED := 1.0 # dry: top speed share (was 0.3 reserve thrust; since cruising burns nothing, dry only means no fold)
const SPICE_AT_SOURCE := 0.5 # price share on a spice world
const SPICE_NEAR := 1.3 # price share at a port next to a spice world ...
const SPICE_PER_1000 := 0.35 # ... rising this much per 1000 units from the nearest one ...
const SPICE_MAX := 2.6 # ... up to this


## Spice burnt a second: speed_share is the ship's speed over its top speed (0 drifting), folding while the fold
## drive runs, h the hull (bigger carriers burn more), fighters how many are out. Orbit burns like cruising.
static func burn(speed_share: float, folding: bool, h: int, fighters: int) -> float:
	var b := BURN_FOLD if folding else BURN_CRUISE * clampf(speed_share, 0.0, 1.0)
	return b * pow(float(HULLS[h]["size"]) / 6.0, 0.6) + BURN_FIGHTER * fighters


## The three spice worlds, the only places spice is made.
static func spice_worlds() -> Array[int]:
	var out: Array[int] = []
	for i in PLANETS.size():
		if bool(PLANETS[i].get("spice", false)):
			out.append(i)
	return out


static func is_spice(g: int) -> bool:
	return SPICES.has(g)


## Tank units one crate of good g gives (0 for goods that are not spice).
static func fuel_per(g: int) -> float:
	return float(GOODS[g].get("fuel", 0.0))


static func grade(g: int) -> int:
	return int(GOODS[g].get("grade", 0))


## The planet spice grade g is made on (-1 if none).
static func spice_source(g: int) -> int:
	if not _spice_from.has(g):
		_spice_from[g] = _spice_source(g)
	return _spice_from[g]


static var _spice_from := {}


static func _spice_source(g: int) -> int:
	var named := String(GOODS[g].get("from", ""))
	for i in PLANETS.size():
		if String(PLANETS[i]["name"]) == named:
			return i
	return -1


## A spice grade's price share at port p: cheap on its own world, dearer with distance from it (SPICE_CURVE).
## (g defaults to the common grade, for old callers.)
static func spice_markup(p: int, g: int = SPICE) -> float:
	var src := spice_source(g)
	if p == src:
		return SPICE_AT_SOURCE
	var c: Array = SPICE_CURVE.get(g, [SPICE_NEAR, SPICE_PER_1000, SPICE_MAX])
	var d := planet_pos(p).distance_to(planet_pos(src)) if src >= 0 else 0.0
	return minf(float(c[0]) + float(c[1]) * d / 1000.0, float(c[2]))


## How likely pirates are in system s, times the usual (Sable, pirate country round a spice world: 1.8).
static func system_danger(s: int) -> float:
	return float(SYSTEMS[s].get("danger", 1.0))


## How many fighters hull h carries (0: none).
static func hull_bay(h: int) -> int:
	return int(HULLS[h].get("bay", 0))


## The fighter kind in launch slot k of hull h's wing (FIGHTER_KINDS; interceptors if the hull has no list).
static func wing_kind(h: int, k: int) -> String:
	var w: Array = WINGS.get(String(HULLS[h]["name"]), ["interceptor"])
	return String(w[k % w.size()])


## The great houses' own warships (the user, 2026-12-21: the house ships "all unified in a jodorowsky and villenueve
## dune aesthetic, a more brutalist, otherworldly vibe", sheets 1, 4, 6, 7, 8, 10, 11 of art/concept/houses/v2/ picked).
## By house (system) name: the model in assets/models/houses/ (tools/house_ships.py) and its engine row (the colour
## is the house's, set by Lanes). Houses without a row fly NAVY_FALLBACK. Lane patrols and convoy escorts use them.
## Engine places read off each model's stern; Sable and Solenne fly standing up, so theirs sit low on the back.
const NAVY_FALLBACK := "twin_hull_gunship"
const HOUSE_SHIPS := {
	"Vael": {"model": "vael", "engine": {"style": "pulse", "size": 0.4, "len": 3.0, "nozzles": [Vector3(0.0, 0.0, 6.9)]}},
	"Karst": {"model": "karst", "engine": {"style": "flare", "size": 0.4, "len": 4.0,
		"nozzles": [Vector3(-0.55, -0.1, 7.4), Vector3(0.55, -0.1, 7.4)]}},
	"Sable": {"model": "sable", "engine": {"style": "pulse", "size": 0.35, "len": 2.5,
		"nozzles": [Vector3(-0.8, -6.0, 1.55), Vector3(0.8, -6.0, 1.55)]}},
	"Rhime": {"model": "rhime", "engine": {"style": "jet", "size": 0.35, "len": 4.0,
		"nozzles": [Vector3(-0.6, 0.3, 7.4), Vector3(0.6, 0.3, 7.4)]}},
	"Solenne": {"model": "solenne", "engine": {"style": "pulse", "size": 0.35, "len": 2.5,
		"nozzles": [Vector3(-0.9, 0.1, 5.55), Vector3(0.9, 0.1, 5.55)]}},
	"Lirr": {"model": "lirr", "engine": {"style": "flare", "size": 0.35, "len": 3.5,
		"nozzles": [Vector3(-0.5, 0.1, 7.4), Vector3(0.5, 0.1, 7.4), Vector3(0.0, -0.5, 7.4)]}},
	"Nacre": {"model": "nacre", "engine": {"style": "pulse", "size": 0.32, "len": 2.6,
		"nozzles": [Vector3(-0.9, 0.38, 7.2), Vector3(0.9, 0.38, 7.2), Vector3(0.0, 0.38, 7.2)]}},
	# v3 and v4 sheets (the user approved them 2026-12-21); Ossuren flies horns first, so its engines sit on the belly
	"Ossuren": {"model": "ossuren", "engine": {"style": "pulse", "size": 0.35, "len": 2.5,
		"nozzles": [Vector3(-1.0, -0.2, 3.4), Vector3(1.0, -0.2, 3.4), Vector3(0.0, -0.2, 3.45)]}},
	"Rusk": {"model": "rusk", "engine": {"style": "flare", "size": 0.45, "len": 4.0,
		"nozzles": [Vector3(-1.0, 0.0, 7.4), Vector3(1.0, 0.0, 7.4), Vector3(0.0, 1.2, 7.4), Vector3(0.0, -1.2, 7.4)]}},
	"Astrel": {"model": "astrel", "engine": {"style": "pulse", "size": 0.36, "len": 2.6,
		"nozzles": [Vector3(-1.13, 0.07, 7.25), Vector3(1.13, 0.07, 7.25), Vector3(0.0, 0.07, 7.25)]}},
	"Corith": {"model": "corith", "engine": {"style": "pulse", "size": 0.4, "len": 2.5,
		"nozzles": [Vector3(-2.09, -1.44, 6.95), Vector3(2.09, -1.44, 6.95)]}},
	"Aurelline": {"model": "aurelline", "engine": {"style": "jet", "size": 0.25, "len": 3.5,
		"nozzles": [Vector3(-1.7, 0.3, 7.1), Vector3(-1.02, 0.3, 7.25), Vector3(-0.34, 0.3, 7.4),
			Vector3(0.34, 0.3, 7.4), Vector3(1.02, 0.3, 7.25), Vector3(1.7, 0.3, 7.1)]}},
	"Verdane": {"model": "verdane", "engine": {"style": "jet", "size": 0.35, "len": 3.5,
		"nozzles": [Vector3(-0.86, 0.62, 7.42), Vector3(0.86, 0.62, 7.42), Vector3(-0.86, -0.62, 7.42), Vector3(0.86, -0.62, 7.42)]}},
}


## The warship model house (system) `house` flies on the lanes: "house:<model>" for its own, else the gunship.
static func navy_model(house: String) -> String:
	return "house:" + String(HOUSE_SHIPS[house]["model"]) if HOUSE_SHIPS.has(house) else NAVY_FALLBACK


## The engine glow row for a fleet model: its hull's row, or the pirates' (scripts/fx/engine_glow.gd); "house:<model>"
## takes its house ship's row.
static func engine_for(model: String) -> Dictionary:
	if model.begins_with("house:"):
		for k in HOUSE_SHIPS:
			if HOUSE_SHIPS[k]["model"] == model.substr(6):
				return HOUSE_SHIPS[k]["engine"]
	if model == PIRATE_MODEL:
		return PIRATE_ENGINE
	for h in HULLS:
		if h["model"] == model:
			return h.get("engine", {})
	return {}


## Where system s's star is on the plane: its real object through galactic (worked out once, then kept).
static func system_pos(s: int) -> Vector3:
	if _sys_pos.size() != SYSTEMS.size():
		_sys_pos.clear()
		for r in SYSTEMS:
			var b := deg_to_rad(float(r.get("b", 0.0)))
			_sys_pos.append(galactic(float(r["l"]), float(r["ly"]) * cos(b)))
	return _sys_pos[s]


static var _sys_pos: Array[Vector3] = []


static func star_radius(s: int) -> float:
	return float(SYSTEMS[s]["star"])


static func system_name(s: int) -> String:
	return String(SYSTEMS[s]["name"])


static func planet_system(i: int) -> int:
	if i >= PLANETS.size():
		return int(station(i)["system"])
	return int(PLANETS[i]["system"])


# ---------------------------------------------------------------- the four factions (the user, 2026-12-23: "The suit
# should instead be the faction, maybe lets make only 4 factions"). Each holds its own system and two sworn to it; the
# other houses' systems keep their names, planets and ships, which now fly in their faction's fleet. Corith (the
# throne), Sol and the unclaimed systems belong to nobody. A card's suit is the faction whose worlds made it (Cards).
# The four, their members and colours are the coordinator's proposal, put to the user 2026-12-23: change them here.
# Lirr and Astrel swapped sides 2026-12-29 (the user: "Lirrs seems to fit in more with the Karst group", "Swap em").
# Colours follow the cards (GoodsCard.SUITS, the user: "The blue should be deeper, and the pink more purple, the red more
# maroon"): "col" is the card's metal (lines, text, glows on dark), "dark" its deep body colour (big areas).
const FACTIONS := [
	{"name": "Ossuren", "systems": ["Ossuren", "Rusk", "Solenne"], "look": "bone and sand",
		"col": Color(0.95, 0.75, 0.36), "dark": Color(0.62, 0.43, 0.10)},
	{"name": "Vael", "systems": ["Vael", "Rhime", "Astrel"], "look": "water and ice",
		"col": Color(0.32, 0.48, 0.98), "dark": Color(0.06, 0.15, 0.60)},
	{"name": "Karst", "systems": ["Karst", "Sable", "Lirr"], "look": "iron and fire",
		"col": Color(0.78, 0.30, 0.33), "dark": Color(0.36, 0.03, 0.07)},
	{"name": "Nacre", "systems": ["Nacre", "Verdane", "Aurelline"], "look": "life and grown things",
		"col": Color(0.88, 0.70, 1.0), "dark": Color(0.34, 0.10, 0.55)},
]


## The Emperor (the user, 2026-12-23: "Sol should have its own territory as the emperor"): a fifth holder on the map,
## seated at Sol, holding Corith by the core as a distant holding. Not a card suit, not a side you can pick, not in the
## race for the throne, so it is NOT in FACTIONS and system_faction stays -1 there (every loop over the four is safe);
## readers that draw holders (the chart, curtains, fleets, stations) use system_holder / holder_row. Its systems never
## fall and nobody campaigns against them (RunState.fixed_system). Colours Claude's: imperial silver and gold.
const EMPEROR := 4
const EMPEROR_ROW := {"name": "the Emperor", "short": "Imperial", "systems": ["Sol", "Corith"], "seat": "Sol",
	"look": "silver and gold", "col": Color(0.93, 0.89, 0.74), "dark": Color(0.42, 0.38, 0.28)}


static func imperial_system(s: int) -> bool:
	if s < 0:
		return false
	return (EMPEROR_ROW.systems as Array).has(system_name(s))


## Who holds system s for drawing: a faction 0-3, EMPEROR (4) for the Emperor's, -1 nobody.
static func system_holder(s: int) -> int:
	return EMPEROR if imperial_system(s) else system_faction(s)


## A holder's row (name, col, dark): FACTIONS[h], EMPEROR_ROW for 4, {} for nobody.
static func holder_row(h: int) -> Dictionary:
	if h == EMPEROR:
		return EMPEROR_ROW
	return FACTIONS[h] if h >= 0 and h < FACTIONS.size() else {}


## The faction (FACTIONS index) holding system s, or -1 for nobody's (and for the Emperor's: system_holder).
## Who holds system s now: the territory game (RunState._tick_territory) writes changes into held; read live, never
## cache it (the user, 2026-12-23: "The factions should vye for territory over the map over time as well").
static var held := {}


static func system_faction(s: int) -> int:
	if s < 0:
		return -1 # (a waystation: nobody's)
	if held.has(s):
		return int(held[s])
	return start_faction(s)


## Who held system s at the start (Data.FACTIONS), -1 nobody.
static func start_faction(s: int) -> int:
	if _start_f.is_empty(): # (a fixed table, by name: read once)
		for k in SYSTEMS.size():
			var n := system_name(k)
			var at := -1
			for f in FACTIONS.size():
				if (FACTIONS[f]["systems"] as Array).has(n):
					at = f
					break
			_start_f.append(at)
	return _start_f[s]


static var _start_f := PackedInt32Array()


static func planet_faction(i: int) -> int:
	if i >= PLANETS.size() and int(station(i)["system"]) < 0:
		return -1 # (a waystation is nobody's)
	return system_faction(planet_system(i))


## The faction's name for system s ("" for nobody's): the key for voices, colours and emblems.
static func faction_name(s: int) -> String:
	var f := system_faction(s)
	return "" if f < 0 else String(FACTIONS[f]["name"])


## The daylight on planet i: its star's colour, or its own ("sun" in its look; Main adds what the star's light lacks).
static func planet_sun(i: int) -> Color:
	return planet_look(i).get("sun", SYSTEMS[planet_system(i)]["col"])


## Where planet (or moon) i is: round its star, or round its parent planet. True places; Main draws them shrunk.
static func planet_pos(i: int) -> Vector3:
	if i < _ppos.size() and i >= 0:
		return _ppos[i]
	if i >= PLANETS.size():
		return station(i)["pos"]
	if _ppos.is_empty() and not _ppos_busy: # (places never change: worked out once, asked for hundreds of times a frame)
		_ppos_busy = true
		var all := PackedVector3Array()
		for k in PLANETS.size():
			all.append(_planet_pos(k))
		_ppos = all
		return _ppos[i]
	return _planet_pos(i)


static var _ppos := PackedVector3Array()
static var _ppos_busy := false


static func _planet_pos(i: int) -> Vector3:
	var d: Dictionary = PLANETS[i]
	var a: float = deg_to_rad(float(d["angle"]))
	if d.has("parent"):
		return _planet_pos(int(d["parent"])) + Vector3(cos(a), 0.0, sin(a)) * float(d["orbit"])
	var s := int(d["system"])
	return system_pos(s) + Vector3(cos(a), 0.0, sin(a)) * (float(d["orbit"]) + system_push(s))


# Planets kept well clear of their star (the user, 2026-12-21: "Stars are too easy to orbit or planets are too close
# to their stars ... you can accidentally leave a planet and get sucked into its star"): every planet of system s
# sits system_push(s) further out than its row's orbit, just enough that the innermost planet's surface is
# STAR_CLEAR_K x the star's radius (its largest drawn size, Main.star_big) + STAR_CLEAR out from the star's centre.
# The system's reach grows by the same. Numbers Claude's picks.
const STAR_CLEAR_K := 1.25
const STAR_CLEAR := 170.0
static var _push: Array[float] = []


static func system_push(s: int) -> float:
	if _push.size() != SYSTEMS.size():
		_push.clear()
		for k in SYSTEMS.size():
			var inner := INF
			for i in PLANETS.size():
				if int(PLANETS[i]["system"]) == k and not PLANETS[i].has("parent"):
					inner = minf(inner, float(PLANETS[i]["orbit"]) - float(PLANETS[i]["radius"]))
			_push.append(maxf(0.0, star_radius(k) * STAR_CLEAR_K + STAR_CLEAR - inner) if inner < INF else 0.0)
	return _push[s]


## The planet moon i circles, or -1 for a planet.
static func planet_parent(i: int) -> int:
	if i >= PLANETS.size():
		return -1
	return int(PLANETS[i].get("parent", -1))


## Does planet i have a port (docking, market, shipyard)? Worlds without one can be orbited, not docked at.
static func is_market(i: int) -> bool:
	if i >= PLANETS.size():
		return true
	return bool(PLANETS[i].get("market", true))


## What a port sells: one to STOCK_MAX kinds of goods (the user, 2026-12-23: "each planet should only be able to sell
## 6 different item types max", then "Some should have less than 6, 6 should just be the max, depends on the
## development and resources of the planet"). It buys anything you bring; this limits only its shelves. Fixed for the
## whole run, from two numbers in its row (Claude's picks, easy to tune there):
## - dev, 0-3, how built up it is: house seats, the throne world and Earth 3, other house and Sol worlds 2, moons and
##   the unclaimed systems 1, never 0 for a port with a market;
## - res, 0-3, what the world yields: lush, ocean and spice worlds 3, desert, rock, ice, lava and glass 2, salt and gas
##   giants 1, moons 1.
## It sells dev + res kinds (at least 1, at most STOCK_MAX):
## - always what it makes (its cheap goods), never what it wants (its dear goods: it imports them);
## - common Spice at the spice world, every house seat, and in a system with no seat its first port, so every
##   region has some; Rose and Azure only at their own world and its system's seat (rare away from home);
## - raw goods (water, ore, glass) by resources, up to res of them, those its kind can't yield left out
##   (STOCK_LACKS: a gas giant has no ore or sand for glass, dry worlds no water to spare);
## - made goods (silk, parts, relics) by development, up to dev of them (ice and lava worlds grow no silk, moons
##   make no relics);
## - which raw and made goods come first turns with the port's number, so neighbours differ.
## Refuelling (RunState.fill) is a service, not the shelves: it works at every port. Traders and wrecks are not bound.
const STOCK_MAX := 6
const RAW := [0, 9, 2, 10, 5, 12] # water, salt, ore, labor, glass, xenon
const MADE := [3, 11, 6] # silk, organics, relics (parts retired)
const STOCK_LACKS := {"gas": [2, 5, 10, 11], "ice": [3, 11], "lava": [0, 3, 11, 12], "salt": [0], "desert": [0, 12]} # (Organics from living worlds, Xenon from gas giants, moons and ice: the user's renames 2026-12-23; Labor, crews for hire, from any world with ground)
static var _stock: Array = []


static func stock(p: int) -> Array[int]:
	if p >= PLANETS.size():
		return STATION_STOCK.duplicate()
	if _stock.size() != PLANETS.size():
		_build_stock()
	var out: Array[int] = []
	out.assign(_stock[p])
	return out


static func sells(p: int, g: int) -> bool:
	return p >= 0 and (p < PLANETS.size() or is_station(p)) and g in (STATION_STOCK if p >= PLANETS.size() else _stock_of(p))


static func _stock_of(p: int) -> Array: # (stock without a copy, to look in)
	if _stock.size() != PLANETS.size():
		_build_stock()
	return _stock[p]


static func port_dev(p: int) -> int:
	if p >= PLANETS.size():
		return 1
	return int(PLANETS[p].get("dev", 1))


static func port_res(p: int) -> int:
	if p >= PLANETS.size():
		return 1
	return int(PLANETS[p].get("res", 1))


static func _build_stock() -> void:
	_stock.clear()
	var seat := {} # system -> the port that sells common spice there
	for p in markets():
		if is_capital(p):
			seat[planet_system(p)] = p
	for p in markets():
		if not seat.has(planet_system(p)):
			seat[planet_system(p)] = p
	for p in PLANETS.size():
		var row: Dictionary = PLANETS[p]
		if not is_market(p):
			_stock.append([])
			continue
		var s := planet_system(p)
		var dear: Array = row.get("dear", [])
		var kind := String((row.get("look", {}) as Dictionary).get("kind", ""))
		var lacks: Array = STOCK_LACKS.get(kind, []).duplicate()
		if row.has("parent"):
			lacks.append(6)
		var n := clampi(port_dev(p) + port_res(p), 1, STOCK_MAX)
		var out: Array[int] = []
		for g in row.get("cheap", []):
			if GOODS[int(g)].get("retired", false):
				g = int(GOODS[int(g)].get("instead", g))
			if not int(g) in out:
				out.append(int(g))
		for g in SPICES:
			var home := spice_source(g)
			var ok := false
			if g == SPICES[0]:
				ok = p == home or seat.get(s, -1) == p
			else:
				ok = p == home or (home >= 0 and planet_system(home) == s and is_capital(p))
			ok = ok or bool(row.get("spice", false)) # a spice world deals all four (its own most: RunState._home_for)
			if ok and not g in out and not g in dear:
				out.append(g)
		for pair in [[RAW, port_res(p)], [MADE, port_dev(p)]]:
			var kinds: Array = pair[0]
			var took := 0
			for k in kinds.size():
				var g: int = kinds[(k + p) % kinds.size()]
				if took >= int(pair[1]):
					break
				if g in dear or g in lacks:
					continue
				took += 1
				if not g in out:
					out.append(g)
		_stock.append(out.slice(0, n))


static func is_capital(i: int) -> bool:
	if i >= PLANETS.size():
		return false
	return bool(PLANETS[i].get("capital", false))


## Every planet and moon with a port.
static func markets() -> Array[int]:
	var out: Array[int] = []
	for i in PLANETS.size():
		if is_market(i):
			out.append(i)
	return out


# ---------------------------------------------------------------- stations are ports of their own (the user,
# 2026-12-23: "When you dock on a station why does it send you to a planet", then "The stations are their own shop,
# but max of 3"). Every capital's station and every waystation is a port with its own table of at most three cards
# (RunState.STATION_TABLE), back room, prices and standing; never its planet's. A station's port id comes after the
# planets: PLANETS.size() + k (is_station, station, stations). The port helpers above take those ids too (planet_pos,
# planet_name, planet_system: -1 at a waystation, planet_faction: the system's holder, nobody's at a waystation,
# planet_radius: the rim, sells: everything). This table is the one source of where they are: Lanes builds its
# stations from it. Markets() stays planets only, so orders, the market panel's history and the traders' legs are
# planets' alone. Places: a capital's station as Lanes had it (off the capital's far side from its star, past the
# patrol loop); a waystation halfway between the two capitals of each trade lane (each capital to its two nearest
# systems'), where that is in open space, 260 clear of every planet. Names and rules Claude's picks.
const STATION_LOOK := {"kind": "station", "dot": Color(0.78, 0.8, 0.84)}
const STATION_STOCK: Array[int] = [0, 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13] # a crossroads: every good (not retired) passes through
static var _stations: Array = []


static func stations() -> Array[int]:
	if _stations.is_empty():
		_build_stations()
	var out: Array[int] = []
	for k in _stations.size():
		out.append(PLANETS.size() + k)
	return out


static func is_station(p: int) -> bool:
	if _stations.is_empty():
		_build_stations()
	return p >= PLANETS.size() and p < PLANETS.size() + _stations.size()


## Station port p's row: {name, kind ("station" / "waystation"), system (-1 a waystation), planet (the capital it
## serves, -1), pos, rim, big (the double wheel)}.
static func station(p: int) -> Dictionary:
	if _stations.is_empty():
		_build_stations()
	return _stations[p - PLANETS.size()]


## Every port: planets with a market, then the stations.
static func ports() -> Array[int]:
	var out := markets()
	out.append_array(stations())
	return out


## The planet a system's capital station serves: its capital, else its first port (Lanes._capital).
static func system_capital(s: int) -> int:
	var first := -1
	for i in PLANETS.size():
		if planet_system(i) != s or not is_market(i):
			continue
		if is_capital(i):
			return i
		if first < 0:
			first = i
	return first


## The four seats, Corith and Sol have the double wheel (Lanes._great_station).
static func great_station(s: int) -> bool:
	if imperial_system(s):
		return true
	for f in FACTIONS:
		if String((f["systems"] as Array)[0]) == system_name(s):
			return true
	return false


static func _build_stations() -> void:
	_stations.clear()
	var caps: Array[int] = []
	for s in SYSTEMS.size():
		caps.append(system_capital(s))
	for s in SYSTEMS.size():
		var cap := caps[s]
		if cap < 0:
			continue
		var c := system_pos(s)
		var cp := planet_pos(cap)
		var out := cp - c
		out = out.normalized() if out.length() > 1.0 else Vector3.RIGHT
		var big := great_station(s)
		var rim := Lanes.station_rim("station", big)
		_stations.append({"name": system_name(s) + " Station", "kind": "station", "system": s, "planet": cap, "big": big,
			"rim": rim, "pos": cp + out.rotated(Vector3.UP, 0.5) * (planet_radius(cap) + 230.0 + rim)})
	var done := {}
	var wr := Lanes.station_rim("waystation")
	for s in SYSTEMS.size():
		if caps[s] < 0:
			continue
		var near: Array = []
		for o in SYSTEMS.size():
			if o != s and caps[o] >= 0:
				near.append([system_pos(s).distance_to(system_pos(o)), o])
		near.sort_custom(func(x, y): return x[0] < y[0])
		for n in mini(2, near.size()):
			var o: int = near[n][1]
			var key := "%d-%d" % [mini(s, o), maxi(s, o)]
			if done.has(key):
				continue
			done[key] = true
			var p := (planet_pos(caps[s]) + planet_pos(caps[o])) * 0.5 + Vector3(0, 0, wr + 40.0)
			var open := true
			for t in SYSTEMS.size():
				if Vector2(p.x - system_pos(t).x, p.z - system_pos(t).z).length() < system_reach(t):
					open = false
			for i in PLANETS.size():
				if planet_pos(i).distance_to(p) < planet_radius(i) + 260.0:
					open = false
			if open:
				_stations.append({"name": "%s-%s Waystation" % [system_name(mini(s, o)), system_name(maxi(s, o))],
					"kind": "waystation", "system": -1, "planet": -1, "big": false, "rim": wr, "pos": p})


## How far system s's planets go from its star.
static func system_reach(s: int) -> float:
	if _reach.is_empty():
		var all := PackedFloat64Array()
		for k in SYSTEMS.size():
			all.append(float(SYSTEMS[k].get("reach", SYSTEM_REACH)) + system_push(k))
		_reach = all
	return _reach[s]


static var _reach := PackedFloat64Array()


## The real star a system is (shown small on the star chart).
static func system_real(s: int) -> String:
	return String(SYSTEMS[s].get("real", ""))


## The system whose reach the point is in, or -1 in open space.
static func system_at(p: Vector3) -> int:
	for s in SYSTEMS.size():
		if Vector2(p.x - system_pos(s).x, p.z - system_pos(s).z).length() < system_reach(s):
			return s
	return -1


static func planet_radius(i: int) -> float:
	if i >= PLANETS.size():
		return float(station(i)["rim"])
	return float(PLANETS[i]["radius"])


static func planet_name(i: int) -> String:
	if i >= PLANETS.size():
		return String(station(i)["name"])
	return String(PLANETS[i]["name"])


## The file key of planet i's baked maps (assets/planets/<key>_surface.png): its row's "map", else its name in lower case
## (Amaranth and Solferine were renamed 2026-12-23 and keep their maps' old names).
static func planet_key(i: int) -> String:
	if i >= PLANETS.size():
		return planet_key(int(station(i)["planet"])) if int(station(i)["planet"]) >= 0 else "station"
	return String(PLANETS[i].get("map", String(PLANETS[i]["name"]).to_lower()))


static func planet_look(i: int) -> Dictionary:
	if i >= PLANETS.size(): # (a station: the look of the world it serves, a waystation a plain grey one)
		return planet_look(int(station(i)["planet"])) if int(station(i)["planet"]) >= 0 else STATION_LOOK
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
const GAL_CORE := 3520.0 # game units from the Sun to Sagittarius A* (the origin); 3200 until one plane (2026-12-23): x1.1 so every system keeps ~1450 apart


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
	# Newton from above: each term alone gives an upper bound (f is the sum of both, rising and concave)
	var d := minf(GAL_LIN * goal, GAL_D0 * (exp(minf(goal, 60.0)) - 1.0))
	for _n in 6:
		d = maxf(d - (_gal_f(d) - goal) / (1.0 / GAL_LIN + 1.0 / (GAL_D0 + d)), 0.0)
	return v / h * d + Vector2(0.0, GAL_SUN_CORE_LY)
