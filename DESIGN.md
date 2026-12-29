# Sirocco design

The rules, numbers and the user's words, in the order they were made: **later ones usually replace
earlier ones, and where two disagree the code is right**. Trading, fuel, shields, factions and starts are in "Card trading". How things are built is in `docs/notes/`.

## The user's direction (their words)

- "Trade Winds inspired gameplay but with the visuals and aesthetics of Dune and Treasure Planet. So basically, you
  'sail' between planets to trade and explore and upgrade your ship. ... I want it to be duney and cool and weird.
  The planets will be spheres you fly up to, and there needs to be encounters like pirates and stuff" (2026-12-19).
- After the first concept art (wooden galleons): "Way too much treasure planet influence they should be space ships
  not boats. Also build the game first we cane change visuals after" (2026-12-19).

- "rather than a star and planets- we should be traveling between solar systems, and the planets shouldnt have
  rings" (2026-12-20).
- "remove the dust storms" (2026-12-20, after asking what the random clouds in space were).

- "Can we do an effect where distant systems shrink in size and only grow to true size once you approach. Also
  under the plane you move on, there should be a galaxy to give the play area some depth" (2026-12-20).

- "The 9 are much better looking, lets add them, the player ship should be the top left" (2026-12-20, of the
  fleet models made from their ship sheets), then "Actually we dont need the ornithopter though" (same day).

- "The ships engines need different glows, the lasers need better effects, the ship should have a "folding space"
  drive to travel far distances that you have to activate and should leave a trippie "wake" through the interstellar
  medium like rhat scene in interstellar or star trek beyond" (2026-12-20).

So: ships are spaceships (no boat hulls, no sails); gameplay first, looks after; the map is several solar systems you
travel between; no dust storms. (No rings on planets was replaced 2026-12-21: "we need more ringed planets and some ice
giants like uranus and neptune".)

## Everything below is Claude's pick, not confirmed by the user

### Loop
- A run is 150 days. Days pass while flying (one day per 4 s of flight) and one day per dock. Score: net worth at
  the end (gold, cards at base value, the tank, half the hull's price), more if your side takes the throne ("Your
  side" below). Best score kept on the device.
- Start docked at the seat of the side you pick, in the ship you pick, with a small hand of cards ("Starts" below; 650 gold,
  evened by start).

### The map: the Milky Way, twelve houses, the throne and Sol (2026-12-21)
The user (2026-12-21): "Lets have 12 systems that make up the great houses and an imperial world. Earth and our
system should be added as well, and planets should have moons you can visit / orbit as well (and for gas giants with
many, some out of plane you can't, theyre just for setting.)", then "the galaxy should be the milky way and the
systems based on real stars", then "yes the center of the milky way is the center of the map", "Their positions
should be accurate". (Layers came and went: see "One plane" below.)
Every system sits on a real star, cluster or star-forming region at its REAL place (`Data.SYSTEMS`: `real`, `type`,
galactic longitude `l`, latitude `b`, distance `ly`): `Data.system_pos` is `Data.galactic(l, ly x cos b)` (the
galaxy agent's mapping: Sagittarius A* at the origin, the Sun 3520 toward +z (3200 before one plane), directions true, distance squeezed), and
nothing is nudged by hand. Values looked up 2026-12-21: maser parallaxes from Reid et al. 2019 (VizieR J/ApJ/885/131),
globular clusters from Baumgardt & Vasiliev 2021, stars from Gaia-era papers (Eta Carinae 2.3 kpc, LBV 1806-20 8.7
kpc Bibby 2008, Westerlund 1 ~4.1 kpc, Rho Cassiopeiae 2.8 kpc). The core is the middle of the map: to have systems
round it, the houses moved from their first near stars (Alpha Centauri, Vega...) to objects spread over the disc,
the Perseus and Outer arms, Norma, one beyond the core and globular clusters of the halo (Claude's picks, keeping
1450+ between any two, reaches clear, and the throne clear of Sgr A* itself). The throne, Corith, is LBV 1806-20, one of the most luminous stars
known, 590 from Sgr A*. Sol stays on the Sun.

**One plane** (the user, 2026-12-23: "I'm not sure layers are adding anything", then "Yes lets remove layers and put
everything in"). From 2026-12-21 to 2026-12-23 the systems were on three layers by their real height (ly x sin b),
flown one at a time with a dive between them (git tag `layers-v1` holds that version). Now all 25 systems and every
destination are on the one plane, at d x cos b; the real height is not drawn. To fit them all with every pair 1450+
apart and reaches clear, the map is 1.1x larger (`Data.GAL_CORE` 3520, the galaxy's haze square scaled to match:
`HAZE_MID` 1210, `HAZE_HALF` 5610), twelve systems moved to new real objects, and nine names traded places so each
faction's houses lie near its seat (a name keeps its planets, house, stock and danger; the place keeps the real
object and the star). The four spice worlds, one per faction: Ochre (Rusk), Ember
(now at Aurelline; renamed Amaranth), Cerule (now at Astrel, Vael's) and Carmine (new, at Sable, Karst's; renamed Solferine). Still nearer a rival seat than their own: Lirr (Ossuren 2544
against Karst 2852) and Aurelline (Vael 3013 against Nacre 3185); no real place within the rules fixes those.
**Lirr and Astrel swap sides** (the user, 2026-12-29: "Lirrs seems to fit in more with the Karst group", then "Swap em" to
the coordinator's proposal): Karst's side is Karst, Sable, Lirr; Vael's is Vael, Rhime, Astrel. Claude's picks that go with it:
the two names traded places on the map as nine did before (Lirr is at W51, Astrel at NGC 5286), since left where they stood
Vael's houses would lie up to 5060 apart (now 3067) and Karst's 6068 (now 3982); so the ground, the fronts and the war's balance
are as they were. Cerule went with the place to Astrel, so each side keeps one spice world: the same spot on the map,
the same star, planet number and map (and since then its own daylight, so it reads blue: `docs/notes/planets-and-stars.md`). Vael's side makes ore and relics it did not, and has a port more (Grail); Karst's
makes glass and has one fewer. No price or number changed. Lirr's ship is repainted for its new side (`docs/notes/ships.md`).
The galaxy keeps the old middle layer's look (the top 25 under the plane, the bulge through it); the deep stars and
lower haze sheets made for the lower layer are gone. Real objects and the trade are Claude's picks.
Stars are drawn at sizes by type (60 to 150); five have a companion drawn beside them (`pair`, scenery). Reach per
system 420 to 820. `WORLD_EDGE` 6900 from Sgr A*. The real name shows small on the zoomed star chart only.

| # | House | Real object | Planets (capital first; moons under their planet) |
| --- | --- | --- | --- |
| 0 | Ossuren (home) | Rho Cassiopeiae (yellow hypergiant) | Zahra, Ennedi |
| 1 | Vael | NGC 3603 (young massive cluster) | Nefta, Kesh, Ourika |
| 2 | Karst | Westerlund 1 (red supergiant W26) | Siwa, Tamar |
| 3 | Aurelline | NGC 2298 (globular) | Dakhla, Hadra, Amaranth (spice world) |
| 4 | Nacre | Sh2-269 (Perseus arm) | Corvel, Brisk (no port) |
| 5 | Rusk | G097.53+03.18 (Outer arm) | Ochre (spice world), Tallow (gas, no port; moon Sennet) |
| 6 | Astrel | NGC 5286 (globular) | Vesper, Grail, Cerule (spice world) |
| 7 | Verdane | G240.31+00.07 (Perseus arm) | Lumen (moon Pell, no port), Halcyon (no port) |
| 8 | Corith, the throne | LBV 1806-20 | Aurel, Regalia (gas, no port; moon Crest), Bastion |
| 9 | Lirr | W51 (pair) | Cinder, Mire (no port) |
| 10 | Rhime | Eta Carinae (pair) | Glacis, Pale (gas, no port; moon Sleet, no port) |
| 11 | Solenne | G075.29+01.32 (Outer arm) | Mirage |
| 12 | Sable | G031.24-00.11 (Perseus arm) | Shroud, Solferine (spice world) |
| 13 | Sol | the Sun | Mercury, Venus, Earth (Moon), Mars, Jupiter (Io, Europa, Ganymede, Callisto), Saturn (Titan), Uranus, Neptune |
| 14 | Ivren | IC 1257 (globular) | Halde, Wenna |
| 15 | Calder | NGC 5634 (globular) | Brae, Tolt |
| 16 | Thessa | NGC 6426 (globular) | Cairn, Mereth |
| 17 | Ombral | NGC 6356 (globular) | Sorrel, Parr |
| 18 | Fenn | G048.60+00.02 (Perseus arm) | Ashby, Wick |
| 19 | Yarrow | BH 176 (globular) | Tarn, Gorse |
| 20 | Sedge | Pal 1 (globular) | Quill, Dross |
| 21 | Varn | NGC 5986 (globular) | Lusk, Scree |
| 22 | Ilis | M54 (heart of the Sagittarius dwarf galaxy, beyond the core) | Rook, Hollin |
| 23 | Tamsin | NGC 1261 (globular) | Fable, Gloam |
| 24 | Orrin | G007.47+00.05 (beyond the core) | Wold, Cress |

Sol is scaled to game distances (orbits 200-760, Jupiter 74 and Earth 30 across in radius, not true ratios) and uses
real names and looks: Earth's map by latitude (green tropics, desert belts, forest, tundra, ice caps; `kind` "earth"),
Jupiter's bands with the Great Red Spot, Neptune's dark spot, Venus under cloud, Titan in orange haze. Saturn has
its ring (`ring` in its row), and since 2026-12-21 so do some made-up giants:
a flat alpha-blended band, each with its own baked `<name>_ring.png` (no new shader).

**Moons** (`parent` in a `Data.PLANETS` row; `angle` and `orbit` are round the planet): orbited with the full sphere
orbit, docked at if they have a port, shrunk and grown with their system. The orbit catches the NEAREST body whose
reach the ship is in, and leaving a moon heads out away from its planet, so it never drops the ship into the planet's
orbit; catch zones are at least 25 apart. **Scenery moons** (`scenery`: radius, distance, tilt, angle, which moon's
map) are small spheres on tilted orbits out of the plane, children of their planet: no catching, labels or collision.
Jupiter, Saturn, Tallow, Regalia and Pale have them. **Ports**: 53 of the 69 bodies (every world of the eleven systems off the house list has a port) (`market`, default true;
`Data.markets()`); docking, traders and the bot use only those. Small moons' maps bake at 512 (`res`). Planet maps are
loaded only while their system is drawn (`Models.set_maps`, from `Main._scale_systems`), so a phone never holds them all.

The table below is from the goods market (2026-12-21), before cards: `Data.PLANETS` is the truth. Parts are gone, and Salt,
Labor, Organics and Xenon are not in it; Ember is Amaranth now, at Aurelline, and Cerule is at Astrel.

| System | Port | Cheap (made there) | Dear (wanted) |
| --- | --- | --- | --- |
| Ossuren (home) | Zahra | Ore | Water, Parts |
| | Ennedi | Glass | Silk, Water |
| Vael | Kesh | Water | Ore |
| | Ourika | Silk | Relics |
| | Nefta | Water, Silk | Ore, Relics |
| Karst | Siwa | Parts, Ore | Glass |
| | Tamar | Ore | Glass, Water |
| Aurelline | Hadra | Relics | Parts, Silk |
| | Dakhla | Relics | Glass, Parts |
| Nacre | Corvel | Water, Glass | Relics |
| Rusk | Ochre | **Spice**, Ore | Water, Silk |
| | Sennet | Glass | Parts |
| Astrel | Vesper | Ore, Parts | Water, Silk |
| | Grail | Relics | Glass |
| Verdane | Lumen | Water, Silk | Ore, Parts |
| Corith | Aurel | Silk, Relics | Glass, Ore |
| | Crest | Parts | Water |
| | Bastion | Parts | Water |
| Lirr | Cinder | Glass, Ore | Water, Silk |
| Rhime | Glacis | Water, Relics | Parts |
| Solenne | Mirage | Glass, Silk | Ore, Relics |
| | Ember | **Spice** | Ore, Water |
| Sable | Shroud | Relics, Ore | Water, Parts |
| | Cerule | **Spice** | Water, Glass |
| Sol | Earth | Silk, Parts | Relics |
| | Mars | Ore | Relics |
| | Moon | Glass | Relics |
| | Europa | Water | Relics |
| | Titan | Ore | Relics |
| Systems 14-24 | (two ports per system) | see each row's cheap / dear in `Data.PLANETS` | |

No port wants what another port of its own system makes, so the money is in the trips between systems. Systems,
planets, looks, places and trades are Claude's picks.

### Spice is fuel; three spice worlds (2026-12-21)
**Mostly replaced 2026-12-23** by "Fuel is spice cards" and "The spices" below: four spice worlds, gold buys no fuel,
only folding burns it, and running dry only means no fold. Still true: the price by distance from the source
(`Data.SPICE_CURVE`), and one tank with one number. What follows is the first version.
The user (2026-12-21): "Spice should work as gas for ships and there's should only be 3 spice planets in the galaxy
(desert planets of different exotic colors orange, magenta, blue iridescent)". Spice is made only on **Ochre** (Rusk,
Aldebaran: deep orange ergs, an ex-raider house's capital), **Ember** (Solenne, Deneb, far west: magenta) and
**Cerule** (Sable, Eta Carinae, far east: blue sand that shifts toward teal and violet across its dunes; it was Scald,
a lava world with no port). Spread west, south and east; Sable is pirate country (`danger` 1.8 in its SYSTEMS row,
pirates 1.8x as likely inside it), and pirates also count spice in the hold as loot. All three baked as whole-planet
ergs (crossing crescent dune sets, slip-face shadows, dust bands; looks `dunes`, `dust`, `iridescent`): the
shimmer is in the map, no shader change.
- **Price**: 0.5x base on a spice world; anywhere else 1.3x plus 0.35x per 1000 units from the nearest spice world,
  up to 2.6x (`Data.spice_markup`), with the usual drift and the 2.5% per unit bought or sold. Spice is on no
  port's cheap or dear list but the three.
- **Three grades** (the user, 2026-12-22: "we need 3 types of spice from teh 3 spice planets as well, of different
  grades"; one grade per world is the coordinator's reading, the rest Claude's picks): **Spice** (good 1, Ochre, orange,
  common: base 140, 1 tank unit a crate), **Rose** (good 7, Ember, magenta, finer: base 250, 1.6 a crate), **Azure**
  (good 8, Cerule, iridescent blue, rarest: base 420, 2.5 a crate). Each is 0.5x base only on its own world and
  priced elsewhere by distance from it (`Data.SPICE_CURVE`: next door 1.3 / 1.0 / 0.8x, +0.35 / 0.3 / 0.3 per 1000,
  at most 2.6 / 2.1 / 1.75x), so better grades pay more per crate on a long haul but need more gold up front and
  little next door. Sums over the real map (`tools/spice_sums.gd`, prices at rest): best single crate Spice Ochre to
  Ember +294 (4.2x the gold), Rose Ember to Cress +400 (3.2x), Azure Cerule to Halde +525 (2.5x); 20 crates sold in a
  row +4,028 / +5,195 / +6,380; next door +123 / +195 (Mirage) / +149 (Tarn). The best other good is Relics, +288 a
  crate (2.2x). One tank, one number: a crate of any grade fills it by its strength. A fill uses hold spice first,
  lowest grade first, whole crates while they fit, then buys the grade cheapest per tank unit at that port (Azure at
  36 ports, Rose at 14, Spice at 1 on the map as it is), the last part pro rata; so no port leaves you stranded.
  Runs are not saved, so no old saves to convert (only the best score is kept); good 1 keeps its number.
- **Tank**: its own tank, not the hold (Claude's pick: cargo you carry to sell and fuel you burn are different
  decisions, and a separate gauge is clearer). Drifter 10, Lancer and Veil 10-12, Mantle 16, Regent 18, Barge 24;
  the tank upgrade (shipyard, after guns) adds 6 a level for 400 / 900 / 1800 / 3400. Starts full. At a port one
  tap fills it (`RunState.fill`): spice from the hold first, then bought at the port's spice price.
- **Burn** (`Data.burn`, a second): cruise 0.025 at full speed (by the speed share; drifting burns nothing, nor does
  docking), the fold 0.35 while it runs, each fighter out 0.004; times (hull size / 6)^0.6 (a Barge ~1.66x).
  About 1 unit to cruise between neighbouring systems, ~1.75 to fold it.
- **Dry**: no fold (the lever refuses, `FoldDrive.available`), top speed down to 30% (reserve thrust), and a card
  offers a tow to the nearest port for 120 + 0.08 per unit of distance and 3 days, or crawl on.
- The smoke bot fills its tank at every port and is never left dry.
Numbers are Claude's picks.

Base prices are `Data.GOODS` (Water 24 to Relics 225, the spices from 250 up). Cheap is about
0.55x, dear about 1.75x. Each planet's price per good also has a factor that drifts back toward 1 and wanders a little each day; each
card bought raises it 6% (`RunState.CARD_STEP`), each card sold lowers it the same.
The star chart is the real galaxy seen from above (`docs/notes/star-chart.md`): tap a system to zoom in on its planets and
moons, tap one to set course.

### Distant systems shrink; a galaxy below (the user's ask, numbers Claude's)
Each system is drawn shrunk about its star by the ship's distance from that star: true size within 650 units
(a system reaches 560, so docking and everything near a planet is always at true size), 0.04 of true size at 1400
and beyond, eased (smoothstep) in between. Star, halo, planets, their spacing and the light's reach all scale.
Beyond 1500 a system is only a glowing point in its star's colour (the user: "they should just look like a star
point from a distance"); the point fades in from 1000. Names show only on what the ship is pointed at (within 12
degrees of its heading); the course target keeps a ring and one edge arrow.
Only the drawing shrinks: docking, collisions, the bot, the course and the chart use the true places. Labels and
rings follow what is drawn. The title view measures from the camera's spot over the plane.
Under the plane: a spiral galaxy built like Spore's (the user, 2026-12-20: "too far down, and also needs to be
constructed like the spore galaxy", then "still too low, and needs to be bigger"): 80,000 single stars in a disc
11,000 in radius, its core under the middle of the map, no star more than 90 off the disc's mid-plane, which lies 220
below the flight plane (was 2400, then 650). A yellow-white bulge, five spiral arms of blue-white
stars, warmer and denser toward the core, coloured haze along the arms. Depth and brightness are on the dev panel.

### Shipyard: ship parts
**Parts are the only upgrades** (the user, 2026-12-26: "the only way to upgrade should be those parts"). The component
levels sold until then (hold, shield, engine, guns, tank, four each) are retired; ship parts take their place, in the same slots as the
trading parts. There is no hull and no repair (2026-12-23). The parts, numbers and prices are Claude's:

| Part | Gives | Price | Was, by level |
| --- | --- | --- | --- |
| Shield Coil | shield +40, recharge +2.5 a second | 500 | +25, +1.5 a level: 400 / 900 / 1,900 / 3,600 |
| Heavy Coil | shield +90, recharge +5.5 | 4,000 | |
| Long Guns | damage +9, 0.06 s less between shots | 600 | +6, 0.04 s a level: 450 / 1,000 / 2,100 / 3,900 |
| Heavy Guns | damage +20, 0.13 s less (never under 0.13) | 4,000 | |
| Tuned Engine | speed +14 | 700 | +9 a level: 600 / 1,300 / 2,600 / 4,800 |
| Racing Engine | speed +27 | 4,500 | |
| Deep Hold | 2 more cards | 900 | +1 card, once: 500 |
| Spare Tank | tank +10 | 400 | +6 a level: 400 / 900 / 1,800 / 3,400 |

A plain part and its heavy one add up if both are fitted (two slots). Every hull has one slot more than before
(`RunState.SHIP_SLOT`), since levels took none. Worth on day
150, captain, medians averaged over the four sides (card_sim, 24 runs a side, no fights in it): 19,300 with the levels
(one hold level bought: `--ship_slot=0 --fit=level`), 17,900 with a Shield Coil and a Deep Hold fitted, 18,600 without the
extra slot (within the noise). Where they are sold: `docs/notes/trade-desk-and-port.md`.

### Shipyard: modular ships (the user's ask, 2026-12-22; the system and every number Claude's pick)
The user: "a separate system where we can build modular space ships (still in this style), with real components like
weapons, bodys, engines etc". Built on its own in `shipyard/`, not wired into the game. Nothing in it is loaded at
start, and `shipyard/*` is in the web export's exclude filter. Open `res://shipyard/builder.tscn` to try it.
- **Decision: typed snap points + a parts list as data + one merged mesh.** This is the usual way to do it (Starfield,
  No Man's Sky, KSP-style builders: a typed attach point only takes a part of the same kind and size, so snapping
  is predictable).
  - Each part is a Blender-built glb with named Empties for its joints.
  - A ship is only a list: part, parent, socket, mirror twin (`shipyard/ships/*.json`). Placements are worked out
    from the joints and never stored, so a rebuilt part carries its children along.
  - In play a finished ship would be ONE ArrayMesh with one shared material (`ShipPlan.merged_mesh()`): one draw
    call and no new shader program.
  - Alternatives:
    - free placement with collision tests (harder to make look designed, fiddly on a phone);
    - a hand-built model for each combination (what the fleet is; cannot grow);
    - keeping each part a separate node in play (a draw call per part).
  - Phone cost: the six examples are 7.2-14.6k triangles (the fleet models are 7-10k; the long hauler and the
    winged and podded ships are over). Two 3072x2048 textures are shared by every part (colour and normal map,
    with mipmaps). They import GPU-compressed (VRAM compressed: BC1 colour, RGTC normal map on desktop, ETC2 on
    phones, `textures/vram_compression/import_etc2_astc` on in project.godot): ~4.2 MB + ~8.4 MB = ~12.6 MB of GPU
    memory, against ~67 MB uncompressed before (2048 px uncompressed would have been ~30 MB). The builder adds a per-part mesh copy for
    tapping, and part pictures rendered once (one frame each at start).
- **Decision: the parts are cut out of the approved fleet ships** (the coordinator, 2026-12-22, after hand-made
  kits v1 and v2 came out as "thin sticks with parts bolted on" beside the fleet's "thick, single sculpted masses
  with detail sunk into them": "Cut the parts out of the approved ships"; after v3: "the mixed ships look like they
  belong in the fleet. Keep this method"). Like kit-bashing: sections of finished hulls joined at a shared
  cross-section keep one look, where small pieces on stalks did not.
  `shipyard/tools/build_cut_parts.py` (Blender, ~3 min) copies fleet ships from `assets/models/ships/` (left
  untouched), welds and cleans them (all are closed, single shells) and cuts them up. 17 parts (v4, 2026-12-22):
  - **Spine** (nose, body, engine block): from the Drifter (`dune_*`), the Lancer (`twin_*`), the Regent (`imp_*`)
    and the pirates' ship (`hark_*`; its intake pods cut off first, the wall left behind plated in hull paint). The
    pirate's body is the long one (5.4 m, two top and two side sockets; the others are 1.7-2.9 m).
  - **Side parts** (plug `side_M`): the Mantle's wing with its nacelle (`wing_delta`, `flying_wing_dropship` cut
    along x = 1.0) and the pirate's intake pod (`hark_pod`, cut along x = 1.55). Each root is sunk 0.3 m into the
    flank it plugs into. Every body has a side socket (`side_M_N_R`, mirrored to `_L`) on its skin, found by a ray.
  - **Guns** (plug `top_S`, v5 2026-12-22): none of the fleet has separate guns, so three are modelled in the
    script, low, half buried (sunk 0.3 m into the body's back), no barrels or upright boxes (the coordinator: v4's
    "read as tank turrets and a box with camouflage-like smears"): `gun_rail` (a long rail laid in a split ridge,
    two sloped ridges with a dark slot between), `gun_eye` (a flush dome with a dark curved slit across its
    front), `gun_hatch` (four angled hatches lifted out of a sloped fairing, dark openings under their lips, aimed
    up and forward). Paint: clean sand plates (the hull's sand, a few plates a step lighter or darker, thin dark
    seams pressed into the normal map, soft broad wear), box-projected; slots and openings dark gunmetal. The v4
    guns (`gun_cannon`, `gun_turret`, `gun_missiles`) are retired in `shipyard/art/retired_v4_guns/`. Top sockets (`top_S_N`) sit on the highest
    point of the skin under a gun's footprint, so guns stand on ribs, not inside them.
  - **The joint section, v4:** each spine PART is scaled on its own (x and y by one factor, z kept within 0.75-1.15
    of it) so its cut sections are about the standard 3.3 x 1.9 m. Then, over half the part's length (at most
    1.4 m, smootherstep), each vertex is scaled out from the joint axis by the ratio, at its angle, of the standard
    section to the hull's own outline at the cut (its outer envelope in 72 angle bins, smoothed, mirror-even). So
    the outline at every cut is the standard while panels, dents and ridges keep their depth. Why: v3 pulled every
    point near a cut onto the section, a smooth waist ring at each joint, and one scale per ship left a narrow
    nose bulging out to a wide body (the coordinator's "ring" and "bulging shoulder"). The cut face is filled with
    the hull's own section in a seam colour (a step darker than the sand), so a notch in one part shows the other
    part's face, never a hole; a plain standard plate 1 cm inside is added only if a fill leaves a gap (none do).
  - Joints: plug `body_M` at a body's front with socket `cockpit_M_0` there, and `body_M_0` / `engine_M_0` at its
    tail; noses plug `cockpit_M`, engines `engine_M`. Engine glow points sit on the source ship's nozzles (its
    `Data.HULLS` engine row, or `Data.PIRATE_ENGINE`), carried through the same scale and ease, with that hull's
    glow style and colour.
  - **Colour:** the five ships' colour and normal maps in one 3072x2048 atlas (`shipyard/parts/parts_albedo.png`,
    `parts_normal.png`), a 1024 tile each; the sixth tile holds the seam colour, dark gunmetal and the guns' two
    paint patches. Each ship's colour is scaled by channel so its mean matches the Drifter's sand (the Regent's white
    turns sand); the pirate's near-black is moved to the Drifter's mean AND spread (a gain only lifted its noise),
    then three quarters of the way to the sand's hue (its brightness kept), so it reads only a little cooler. One StandardMaterial3D with the normal map (`Parts.material()`);
    tangents are made after each part is placed (`Parts.mesh_of`).
  - Parts are cut down to at most 2,600 triangles (the long body 3,600, side parts 2,200; guns 110-260).
  - **Inside-out checks:** the build prints, per cut part, faces whose normal points into the part (a ray from the
    face along its normal, and a second slightly turned, both crossing the skin an odd number of times; the joint
    faces left out). The fleet sources give 0-2 of 9,000-9,500; the parts 0 to 15 of ~1,300-3,300 except the
    pirate's engine block (81 of 2,300, around where its pods were cut off: overlapping fill pieces, nothing seen
    from any side). Guns: every closed piece has positive signed volume (0 of 30 inside out). By eye: `sheets.gd`
    renders every part and example from behind, front, both sides, above and below with back faces culled (no holes),
    and close-ups at every joint.
  - Examples (`shipyard/ships/`, as different as the kit allows): corsair (pirate nose, long body, engine, a pair
    of pods, rail and eye), dart (Lancer nose, Drifter body and engine, a pair of wings, hatches), hauler
    (Regent nose, two Regent bodies, Regent engine, pods on the rear body, eye), lancer (all Lancer, rail),
    regent (Regent nose and engine on the long body, wings, hatches and eye), skiff (all Drifter, eye).
  - Part pictures (tray and sheets) look at each kind's outside, not its cut faces (`Parts.view_yaw`).
  - Retired: the hand-made v1 kit in `shipyard/art/retired_v1/`; v2 in `shipyard/art/retired_v2/`; v3 (the nine
    first cut parts, their atlas and voxels, `build_cut_parts_v3.py` and its six examples) in
    `shipyard/art/retired_v3/`.
  - Not yet: fins as parts (the fleet's fins are thin blades grown from the hull sides), more side and top sources,
    weapons on noses or engines.
- **The joint standard:**
  - **Plug:** every part has one, `<id>__plug_<type>_<size>`, at its origin. The Empty's axes are basis.y out of the
    part toward its parent, and basis.z its "ref" (up for things on the front and back, forward for things on top or
    the sides).
  - **Sockets:** `<id>__sock_<type>_<size>_<n>[_R]`.
  - **Types:** body, engine, weapon, cockpit, wing, utility.
  - **Sizes:** S, M and L (the hand-made kits' pads were 0.42, 0.72 and 1.12 m round; the cut kit's M is a 3.3 x 1.9 m
    section).
  - **Fit:** a plug fits a socket of the same type and size.
  - **Placement:** child = parent x socket x (half turn about the ref) x plug⁻¹, so they meet exactly.
  - **Mirrored pairs:** only right-hand sockets are modelled (`_R`). The left twin (`_L`) is made by reflecting the
    right-hand placement across the parent's own middle. A part on a mirrored part's socket follows the mirror,
    so the pair always matches.
  - **One part per place:** sockets on the same spot share it (a body's nose takes a cockpit OR a spinal weapon; its
    tail takes an engine OR another body). A body chained behind another loses the front places its plug uses.
  - Engines carry `glow_N` points (EngineGlow rows in `Parts.PARTS`), guns carry `muzzle_N`.
- **Stats** are summed in the game's names: hold, tank, hull, guns, and burn (spice from the engines). Speed is
  46 x thrust / mass, capped at 70, so a heavier ship needs more engine. They are sized so 6-14 parts land in the
  fleet's ranges.
- **Room check** (the coordinator: "Stop two parts overlapping by greying out a socket that has no room"): each
  part's solid is written as a 0.2 m voxel grid (`shipyard/parts/<id>.vox.json`, Godot axes) by the build, from a
  nearest-surface inside test (the cut hulls are not watertight). `ShipPlan.room(part, parent, socket, mirror)`
  places the part (and its mirror twin) and counts its filled cells inside other parts, skipping round every joint
  (spine joints: a collar sphere and a thin slab both ways across the flush section; side and top parts: a 0.5 m
  sphere and only their 0.3 m sunk root on the parent's side); 3 or more is a clash. The builder draws such sockets
  small and grey and ignores taps and drops on them. `ShipPlan.clashes()` lists the saved ships' clashes
  (`sheets.gd` prints them; the six examples have none). In use: a second pair of pods or wings on the long body's
  free flank runs into the first pair, so those sockets go grey (`touch_drive.gd` finds them on corsair and regent
  and checks a tap there does nothing).
- **Files:**
  - `shipyard/tools/build_cut_parts.py` (Blender, ~3 min): the 17 parts into `shipyard/parts/*.glb`, the atlas and
    the voxel grids; then `--import` (the normal map's `.import` has `compress/normal_map=1` and mipmaps on).
  - `scripts/parts.gd` holds the data and loader, `scripts/ship_plan.gd` the assembly, mirror, undo data, stats,
    room check and merge.
  - `scripts/builder.gd` + `tray.gd` are the builder: portrait; the ship turns in the middle; parts sit in a
    scrolling tray; tap or drag a part up and its open sockets light; tap a part on the ship to remove it with
    everything on it; mirror is on by default; there is undo, the example ships, save to `user://shipyard/`, and
    stat bars. The tray's pictures are lit with an ambient fill; parts that can't go on now are greyed but readable.
  - `shipyard/tools/sheets.gd` renders the parts and ships sheets, every part and ship from six sides
    (`parts_sides.png`, `ships_sides.png`) and joint close-ups (`joints.png`), and checks the joints (gap,
    facing) and clashes;
    `--compare=fleet:x,house:y,plan:z,part:w[@pitch@yaw@zoom]` renders any of them side by side in the same light.
  - `shipyard/tools/touch_drive.gd` drives the builder with fake touches at 390x844: tap a body on, scroll the
    tray, drag an engine up onto its socket, tap it off, undo, pinch, and the grey sockets on the examples.
- **Known limits:**
  - Engines are meant for rear sockets only (the plume points aft).

### Hulls (the fleet in play: which ship is the player's is the user's call, the rest Claude's)
The first ship was the user's top-left one (Drifter); now you pick a start ship ("Starts" below). The ships page shows one
hull at a time, its stats against yours and its price. Upgrades stack on the hull's base values
and carry over to a new hull; the hull you leave is taken back at half its price (so the button shows the price less
that); cargo comes with you, and a hull whose hold is too small for it cannot be bought. Net worth counts the hull you fly at its trade-in value, so buying one does not
sink the score. In-game names are original (no film or book names).

**Now** (`Data.HULLS`, `RunState.HOLD_CARDS`, `PART_SLOTS`; the first table under it is history):

| Hull | Hand | Shield | Speed | Tank | Guns | Part slots | Fighters | Price |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Drifter | 7 | 50 | 40 | 10 | 10 | 3 | 0 | 1,500 |
| Lancer | 7 | 60 | 42 | 10 | 18 | 2 | 0 | 1,500 |
| Mantle | 8 | 50 | 38 | 12 | 8 | 2 | 2 | 1,500 |
| Veil | 6 | 40 | 52 | 12 | 12 | 3 | 0 | 1,500 |
| Barge | 11 | 100 | 30 | 24 | 8 | 5 | 6 | 12,000 |
| Regent | 10 | 100 | 50 | 18 | 16 | 5 | 4 | 16,000 |

The first version (2026-12-20):

| Hull | Model | Hold | Hull | Speed | Guns | Price |
| --- | --- | --- | --- | --- | --- | --- |
| Drifter (start) | 00 dune_ship | 20 | 100 | 40 | 10 | - |
| Mantle | 03 flying wing | 40 | 120 | 38 | 10 | 2500 |
| Lancer | 04 twin hull | 26 | 160 | 44 | 18 | 3500 |
| Barge | 01 monolith | 75 | 200 | 30 | 8 | 6000 |
| Wheel | 08 ring | 90 | 150 | 32 | 10 | 8500 |
| Veil | 06 | 22 | 180 | 58 | 14 | 9000 |
| Regent | 07 | 55 | 200 | 50 | 16 | 13000 |

Mantle has a card more and two fighters; Lancer is the fighter; Barge the big slow hauler; Veil the fast one with a small
hold; Regent good at everything and dear. The Wheel is not a ship any more: its model is the highliners' tube.
Pirates fly 05 (the dark ribbed one), never for sale; traders one of 03, 04 or 07, flying their routes. The chase camera sits further back for bigger hulls, and bigger
hulls are a little easier to hit.

### Encounters: ships met out there (the user's call; placement and numbers Claude's)
(How it works now: `docs/notes/encounters-and-talk-box.md`, `docs/notes/traffic.md` and `docs/notes/piracy-and-fights.md`. The
traders are the lane traffic's, wrecks are the derelicts, and there is no hull.)
The user (2026-12-20): "The events shouldnt just randomly pop up, you should have to run into the pirates, traders
etc going about their business". So there is no timer or random roll any more: pirates, traders and wrecks are out
in the world (`scripts/traffic.gd`), and an encounter starts only when the ship actually meets one.
- **Around the player:** pirate ships are made 840-1100 units away (mostly ahead) and removed past 1250; at most 2
  groups at once. Each is seen from afar by a soft glow in its engine colour (red pirates,
  amber traders) that keeps a few pixels on screen however far it is.
- **Pirate groups** turn up about every 10-16 s, kept or not by the danger where they would be: 1.4 on the lanes
  between systems, 1 in other open space, 0.4 inside other systems, 0.12 in the home system, times up to 1.6 for a
  valuable hold. Half the time on a lane they patrol up and down it, otherwise they lurk round a spot.
  They see the ship within 240, come for it (a skull toast says so), and the card opens when they are within 75.
  Outrun them past 520 and they go back to their beat for 20 s.
- **Traders** are the 48 real ones of the lane traffic ("Lane traders are real traders" below). Fly up to one on purpose
  and it hails you (`Traffic.may_hail`).
- **Wrecks** are the derelicts with their distress signals: five in the galaxy at a time, some of them traps.
- **Nothing starts** during a fold (you fold past ships; dropping out next to one is fine), in a planet's orbit (pirates
  hunting the ship hold off just outside it and wait), or during another card or fight.
- The dev panel's pirates / wreck / trader buttons still make one meet the ship at once.
- **Pirates** (most likely, more so the more cargo is carried): 2 ships, 3 from day 40, stronger by day.
  When they reach the ship their leader speaks (the encounter box): pay them off (about 12% of net worth), fight, or
  fold away (needs the fold drive and spice). They chase, lead their shots and fire when lined up;
  outrun them (past about 450 units) or shoot them down for gold.
- **Wreck**: no box: fly into the card turning beside it to take it.
- **Trader**: when hailed, its captain (in their house's voice) shows a real hand to buy from and sell to, two cards a
  meeting.
- **Words**: every line is in `scripts/encounter_lines.gd`, several variants each so repeats differ; plain, dry, a
  bit strange, at most three short sentences (Claude's words).
- Hit with the shield down is not the end: the hand goes to the pirates or burns, five days pass and the ship is towed
  to the nearest port ("Shields are all" below).

### Fold drive: a second travel mode (the user's ask and call; the details are Claude's picks)
The user: "it should just be a different travel mode no rules" (2026-12-20, after not following the first set of
rules). The fold lever on the desk (or F) switches it on and off; the name "skein drive" is only used in these notes.
- **Any time, anywhere** the ship is flying with fuel in the tank: inside systems, near planets, with pirates about. A
  tap: a half-second charge-up, then 8 times the ship's top speed. Another tap drops out at once.
- **Steering** works while folding. With a course set roughly ahead, the ship steers itself to it until you steer.
- **Drops out by itself** on reaching the course planet (so it never overshoots), just short of any planet or star
  straight ahead (so it never folds into one), and at the edge of the map.
- **Days** pass by distance, as if the ship had cruised the same way at full speed: it is travel time, so the
  150-day economy is unchanged.
- **Encounters** don't start mid-fold: you fold past ships, and can drop out next to one.
- **Wake** (the looks below were replaced: since 2026-12-23 the wake is only bent space, a screen distortion with no
  light or lines of its own; `docs/notes/fold-and-wake.md`): the user (2026-12-20): "The jump drive shouldnt be a tunnel but a wake like the boats in gulp", then "The
  wake should be left in like the galaxy soup medium". So the tunnel, ribbons and edge streaks are gone (their
  textures retired, unused), and the wake is the galaxy itself, the cloud of stars and haze just under the plane,
  stirred like water behind a boat. The ship leaves a trail of places (`Galaxy.stir`, up to 64, one every 26 units);
  each leaves a trough and sends out a ring at 140 a second. Stars near the top of the cloud are pushed out of the
  trough and outward by the rings (folding, the ship outruns its rings, so they make a V, as in Gulp's Kelvin wake),
  and glow in a cool blue while stirred; the haze thins in the lane and glows along it and the crests. It settles back
  over about 5 s, where the ship passed. Ordinary flight leaves an eighth of it (Claude's pick). A light camera kick
  and a small view stretch while folding. Gulp's boat wake runs a wave simulation on the GPU; here a trail of points
  read by the galaxy's own shader does it (`scripts/fx/wake.gdshader`, now the stars' and haze's shader: no extra
  programs or render passes on phones). Then the user, of the live build: "the jump wake doesnt work at all, its just
  a glow on the bottom of the screen, should be coming off the ship, and the galaxy is still too low". So a ribbon
  now comes off the ship along the same trail: from just under the engines, a white-blue churn down the middle and
  two bright crests spreading into a V (about the Kelvin angle, up to 230 each side), sinking into the soup over 250
  behind and fading over about 5.5 s (mode 2 of the same shader, rebuilt each frame; strong only when folding).
  After the user's phone check ("You can barely see the wake still and its glitchy"): the path is resampled every 12
  units with its direction taken over several samples (the uneven trail places drew kinks), the churn is a drifting
  pattern fixed in the world instead of stripes along the strip, and it is wider, brighter and lasts longer. And
  the galaxy's depth is squashed (`Galaxy.squash`): the bulk of the stars and the brightest haze now lie within about
  150 of the flight plane, with a faint tail to about 270. Speed, charge time and wake strength are on the dev panel.

### Highliner tolls (the user's ask; the rules and numbers Claude's picks)
The user (2026-12-22): "The high liners should charge a toll to pass through" (the highliners are the Wheel gates'
long tubes). What we picked, from the coordinator's brief:
- **The toll** is per pair, the same from either end: 40 + 0.04 x the gap the pair jumps, rounded to tens
  (`Gates.toll`): 90-370 for the nine pairs. A passage now takes 1 day (`gate_days`, was 2; at 2 the short pairs
  took longer than folding the same gap). Against folding the gap (320 a second at 0.35 spice a second), each pair
  saves 0-5.5 days and 1.5-9 spice (~200-1,270 gold at the common grade's base), so a toll is about a third of the
  spice it saves; against cruising it saves 7-51 days. `tools/toll_table.gd` prints the table:

  | Pair | Toll | Days saved vs folding | Spice saved | Days saved vs cruising |
  | --- | --- | --- | --- | --- |
  | Verdane - Sol | 90 | 0.0 | 1.5 | 7.4 |
  | Rhime - Solenne | 100 | 0.1 | 1.6 | 8.2 |
  | Core - Sable | 120 | 0.5 | 2.1 | 10.8 |
  | Aurelline - Rusk | 170 | 1.6 | 3.6 | 19.8 |
  | Core - Nacre | 180 | 1.8 | 4.0 | 21.6 |
  | Lirr - Sol | 210 | 2.3 | 4.6 | 25.5 |
  | Thessa - Fenn | 220 | 2.5 | 4.9 | 26.7 |
  | Sedge - Tamsin | 250 | 3.0 | 5.6 | 31.1 |
  | Ilis - Orrin | 370 | 5.5 | 9.0 | 50.7 |

  A starting ship (600 gold) can pay any of them; a good cargo (~1,000-2,500 a trip) pays one easily, an empty hold
  rarely should.
- **The chart** (map agent): the route card shows the total toll (red over the gold carried); the planner skips routes
  whose tolls are more than the gold carried and scores the rest as days + (tolls + spice burned x its price) / 100
  (`DAY_GOLD`: a day's trade earnings, our estimate), so a tube is taken only when it pays for itself.
- **Seen before you commit**: the toll under the tube's look-at label (a coin, red while the mouth is shut to you)
  and beside its mark on the console scanner.
- **Paying**: the first time in a run, the keeper hails as you line up for a mouth (within 260): "Pay N" or "Turn
  away" in the encounter box. After that, flying through pays by itself at the crossing (the plane halfway down) with
  a "-N" note. Once a passage: turning round inside, or back through before leaving both tubes, is free; backing out
  before the plane costs nothing. No sound of its own.
- **Can't pay, or turned away**: the plane is a dim red field (the portal shader's `shut`), solid like the walls;
  the keeper says so in a short note and the ship glances off it. Turning away also brings the ship about. The fold
  drive drops out short of a tube as before, so nobody is trapped; the long way is always open. Other ships pass
  free. Words in `encounter_lines.gd` (voice "keeper", "Highliner Authority"; names are placeholders).
- `tools/toll_check.gd` flies all of it: pay, turn round inside, the second passage, turn away, too poor, folding at
  a shut mouth.
- The table above is for the old nine fixed pairs. Since the highliners move, a pair's toll is worked out from
  wherever it is parked (the same sum); retuning for the scarcer tubes is milestone 3 of the moving highliners.

### Moving highliners (the user's ask; the schedule, rules and numbers Claude's picks)
The user (2026-12-23, through the coordinator): "There should only ever be 6, and they should move around the map" (and, while there were layers, "And they should
do cross layer"; gone with the layers); then "Do the highliners teleport? They should actually move around".
- **Six tubes, three pairs.** Each pair parks 12-20 days (its own clock; the first stops are staggered), then both
  ends fly to a new place as ships. Under way they can't be crossed (the mouths are dark) but are drawn, solid and met.
- **The journey** (since 2026-12-23; it replaced the fold-away): the mouths go dark and lights run along the hull
  (0.3 day), each tube swings slowly onto its course (0.8 day), its engines (four glows the size of houses and a long
  plume at the end it flies from) light, and it flies its own way, round anything solid (planned once when it leaves:
  bends beside what is in the way, smoothed, then eased clear), at 320 units a day (twice cruise) with 0.8 day to
  get up to speed and to stop, a big slow bow wave in the wake lens the whole way. At the new place it turns to its
  new axis (0.8 day) and waits dark; the pair lights up and opens (0.3 day) when the later one is in. A tube flies
  nose first whichever end turns least (the tube is the same both ends), and the ends are matched to the new places
  the shorter way round. Journeys come to 5-10 days.
- **Near enough**: a new stop is taken only if the journey is at most a third of its life (journey and the days it
  will stand), by the ways as they will be flown; if none of 80 fits, the shortest found. Over 150 days a pair is
  open about two thirds of the time (62-69%); the worst journey was 41% of its stop.
- **Where next**: each end is scored by gap (far apart is better; under 1800 is never picked), days since that place
  was last visited (capped at 60) and a random share; Sol and the core get a bonus 30% of the time. Ends come from
  every system and the core. An end is
  placed by the old rules (just past the system's furthest planet, up to 50 degrees round, clear of other systems)
  and also 700 from every other tube, including the stretch a leaving tube runs out along, clear of
  stations and waystations, and off the trade lanes when that fits.
- **The same each run with the same seed**: the run's own seed (from its random generator) and the day decide every
  stop; another run, other stops.
- **Never with you in it**: a pair waits past its day while the player is in either tube, lined up to enter, inside
  a paid passage or with the camera still behind; its journey starts from when it went.
- **In the way**: ships ahead of a moving tube (up to 260 ahead while its engines burn) and beside it are eased
  aside at up to 40 units a second, gentler further off, never shoved; its hull slides them along with no bump.
  Far off it is a moving point of light, by the same curve as a parked one.
- **The chart** shows each tube that is there, its link, days left, and in the last
  3 days the next stop, faint and dashed; a tube on its way where it is now, a dashed course to its new place, the
  days until the pair opens and a faint link between the two new places. The planner leaves out tubes that will have gone by the time you get there. A planned tube that leaves anyway: the
  keeper says "the highliner has gone" (`tube_gone`), and the route is planned again.
- **Crossing** is seamless: same heading and speed, the far side seen through the mouth, and once out the far end's
  system is the active one.
- **Lane traffic** no longer runs through tubes (so it never waits on one).
- Measured on one plane (`tools/highliner_check.gd --log`, 150 days, 2026-12-23, flying): at most six tubes, two
  parked tubes never within 1012, 18 stops, open 67% of the time, longest journey 10.1 days. `--event` sets the
  ship beside a tube's way: it passes 88 off the hull with no step over 2.7 a frame, bow wave on, and opens at its
  new places.

### Ship effects (the user's ask; looks Claude's picks)
Every hull has its own engine glow, set in its row of `Data.HULLS` and placed on that model's nozzles: Drifter four
wide amber flares, Mantle two green jets, Lancer four violet pulses, Barge a deep orange flare from its rear slot,
Wheel a violet ring of light round its ring of nozzles, Veil one tight blue jet, Regent four white-gold jets; pirates
four harsh red jets. The glow grows with the throttle and stretches out in a fold. Lasers: the player's are cyan,
the pirates' red; each bolt has a white-hot core, a flash at the gun, and on a hit a flash, sparks and a ring of
shimmer on the shield of whatever was hit.

### Controls and screens
Phone portrait first. A 3D desk along the bottom: the stick steers and thrusts, the fold lever, hold-to-fire, the radar
glass (which becomes the dock key when you can dock), a leave plate in orbit, chart, overlay and ship keys, money and
cards on the left panel, fuel on the right, the shield over the radar (`docs/notes/console.md`). Keys are extra
shortcuts. Symbols over words; numbers where they are needed.

### Placeholders to replace
The name Sirocco and the system and planet names.

### Card trading (branch `cards`, milestone 1; the user's asks, the rules and numbers Claude's picks)
The user (2026-12-23): "i think it might be interesting to turn trading into a card game rather than pure money",
then "I dont need a separate game for the card game just implement it", "Yes lets do poker hands but I'm not sure I
like those suits, I feel like the spice should be like, a fave card you know? A 2 is a low value common commodity,
higher are rarer like gold or relics or whatever", and "The suit should instead be the faction, maybe lets make only
4 factions"; the four below were approved ("Yes rhats good").
- **Rank is the commodity**, common to rare (`Cards.RANK_GOOD`): 2 Water, 3 Labor, 4 Salt, 5 Ore, 6 Glass, 7 Silk,
  8 Organics, 9 Xenon, 10 Relics, J Ochre, Q Amaranth, K Cerule, A Solferine; the joker is contraband (the final deck,
  2026-12-23; then "Get rid of grain": Labor, crews for hire, is row 10 where Grain was, the 3 at the 3's old price,
  Salt the 4 at the 4's). Salt, Labor, Organics and Xenon are `Data.GOODS` rows 9-12. The goods' bases climb about 1.3x a rank (now Water 24 to Relics 225 and Solferine 560); a card
  is a lot of `Cards.LOT` (2.5) crates at the port's price, so a Drifter's 8 cards carry what its 20 crates did.
  A card feels a port's cheap or dear lean only to the power `RunState.LEAN_POW` (0.5: cheap 0.74, dear 1.32), so a
  plain cheap-to-dear haul is about 1.8x and sets are the big money. Each card bought or sold moves its good's price
  there by `CARD_STEP` (6%). Fuel is cheaper than the goods market had it: `RunState.FUEL_BASE` 60 a tank unit (was
  140, priced for 20-crate holds), 29 to 166 gold by the spice price's lean; a hop inside a system ~0.5 units, a jump
  between systems ~2.2. The run starts with 800 gold (was 600).
- **Suit is the faction** whose worlds made the crate (`Data.FACTIONS`, the coordinator's four, approved): Ossuren
  (with Rusk, Solenne), Vael (Rhime, Astrel), Karst (Sable, Lirr; those two swapped sides 2026-12-29, the user's call), Nacre (Verdane, Aurelline). The other eight houses
  are no longer factions; their systems, planets and ship designs stay, flying in their faction's fleet. Corith, Sol
  and the unclaimed systems are nobody's and deal every suit alike (`RunState.NOBODY_SUIT`), so they are where pairs
  are matched; faction ports deal mostly their own suit (`OWN_SUIT` 1 against `OTHER_SUIT` 0.12), so flushes are
  built in one faction's space. Ports per suit (layer +1 / 0 / -1): Ossuren 2/4/0, Vael 0/5/0, Karst 0/6/0, Nacre
  2/2/0, nobody 10/8/12 (`tools/card_suits.gd`). The lower layer has no faction seat: its tables are all mixed suits.
- **Sets** (`Cards.meld`, `KINDS`) multiply the cards' summed sale there: pair 1.8, two pair 2.3, three 2.8, run of
  3 2.3, of 4 3.2, of 5 4.3 (one suit x1.3), flush of 4 2.8, of 5 3.7, full house 3.9, four of a kind 4.8, the four
  spices 6.0. **The cards you sell combo with the cards on the port's table** (the user, 2026-12-23: "When you sell
  it should combo with whats on the planet no?"; their earlier words were "selling cards to make poker hands on the
  planet", and sets from your cards alone had read them wrong). It works like the shared cards in Hold'em. A set has
  at least one of your cards and at most five cards. Each table card joins one set at most. The table's cards count
  for the kind, the want, house orders and parts; they are not sold and stay on the table. Only your cards are paid
  for, and with table cards in it **you are paid your cards' share of the set's bonus**: 1 + (multiplier - 1) x your
  cards / all its cards (`Cards.TABLE_POW` 1). So one Water onto a table Water is a pair at 1.4, onto a table pair
  three of a kind at 1.6, and your own pair with a table Water three of a kind at 2.2 a card. A set you carry
  whole pays the full multiplier. A table card being bought in the same deal has moved to your side and joins
  nothing. A table card that has joined a set you sold is used until the port lays a fresh table
  (`RunState.table_used`), so selling one Water after another onto the same pair pays the set once. The card you
  sold goes to the back room as before. Traders' cards combo with the table the same way and use nothing up.
  Selling groups everything the best way for you (`Cards.partition`; with a table, every set the pooled cards can
  make, then the best packing, exact). The rule, the share and keeping the sold card off the table are
  Claude's picks for the user's ask (the coordinator's reading). Measured (card_sim, captain, 12 starts x 30 runs,
  seeds 5000; the bots use the rule and judge far ports by the table they last saw there), worth by day 20/40/85/150:
  3,930 / 4,617 / 8,155 / 13,468 against 3,576 / 4,441 / 8,403 / 13,659 before (+10%, +4%, -3%, -1%). Barge
  median day 73 against 78. Sets sold went from 13 to 20 a run, 17 of them with table cards (8 with only one card of
  yours, about 580 gold each). The bot's hand joins the table on 65% of landings, a random hand of its size on
  87%. Paid in full (`TABLE_POW` 0), day 150 was +48%. Big kinds sold went from 1 to 4 a run, mostly built on the table and
  paid at your share. `tools/combo_check.gd` checks the rules.
- **Wants**: each port wants one thing (`Cards.want`): another faction's suit, one commodity, runs, sets or the
  spices; a set that answers it pays x2 once, then the port is sated for 3 days (`RunState.sated_until`).
- **Tables**: a port lays out 3 + dev + res cards (3-9) from its back room every 3 days, never three of a kind
  (pairs only when it can't fill otherwise); sold cards go to its back room; back-room cards drift between ports.
  A card can't be sold back where it was bought until that port has restocked. The pool is 2.2x the cards on show,
  copies by rank 6 (2-5) down to 2 (K, A) per suit. Buying costs 1.05x the sale value there.
- **Stations are ports of their own** (the user, 2026-12-23: "When you dock on a station why does it send you to a
  planet", then "The stations are their own shop, but max of 3"; read as three cards). Every capital's station (25)
  and every waystation (20, halfway between the two capitals of a trade lane in open space) has its own table of at
  most 3 cards in one row, its own back room, prices and want (`Data.station`, port ids after the planets; the port
  helpers take them). Why stop there: a crossroads, every suit alike and every good (`STATION_W` 0.04 a card toward
  its back room against a planet's own suit at 1, so back rooms hold about what planets' do for their tables), the
  higher ranks a little likelier (`STATION_HIGH` 0.5: an Ace 1.5x a 2) and the spices twice as likely as off their
  worlds; dearer to buy (`STATION_BUY_K` 1.8 on top of 1.05). Selling there is as at a port (sets, its want); a
  capital's station sways its system's war like its planets, a waystation nobody's, and a waystation is nobody's so
  its table is never shut to the wanted. Trade only: no parts, hulls or upgrades, no orders posted there; back rooms
  pass cards on to planets only. Measured (card_sim, captain, 12 starts x 30 runs): the bot stops at a station on 12-13 of its ~28 landings and buys ~8 cards there a run; worth by day 150 13,659 against 12,494 with the bot keeping off them (+9%; 1.2-1.6 gave +16-30%: short hops to a fresh table by every capital), throne by side 43/43/59/43% against 54/44/66/41% (noise, ~5 points). Numbers Claude's.
- **Fuel is spice cards** (the user, 2026-12-23: "The fuel gauge should be a little bubble filled with your spice
  melange fluid, and you should have to consume spice cards to fill it up"; the rest is the coordinator's reading and
  Claude's numbers). Gold buys no fuel (`fill` / `fill_cost` / `can_fill` retired to 0 / false). The tank fills only
  by `RunState.consume_spice(i)`, a hand card, in flight or at port, gone for good (counted in `destroyed`): a share
  of the tank by rarity (`SPICE_FILL`: Ochre 0.5, Amaranth 0.7, Cerule 0.95, Solferine 1.3; x1.5 with the feeder
  part), overfill lost, refused while the tank lacks under 10%. `fuel_mix` keeps each spice's share in the tank for
  the gauge. A run starts with a full tank of Ochre. **Only folding burns spice** (`BURN_FOLD` 0.6 a second, about 0.3 a
  day of distance folded, so an Ochre card folds ~17 days of travel); cruising burns none (the coordinator: "Cruising
  must never need fuel"; `BURN_CRUISE` 0, `RESERVE_SPEED` 1), so dry only means no fold: never a dead end, also after
  being downed with an empty hand. A spice card costs ~1,000 gold at most ports, so folding is a luxury and spice a
  real choice: burn, sell or keep for the set. Ochre is dealt at every port (5 copies a suit, was 3). Vael's trait: "Spice lasts longer"
  (burns at 0.85). The bots fold with a spice card that makes no pair and buy none just to fold (`BUY_SPICE`); measured (16 runs a side):
  captains burn 1-2 a run, careless ones 1-1.5, and folding every long leg would take 2-4 tanks a run, about an Ochre
  every 20-25 days (`tools/card_sim.gd` SPICE line).
- **The hold** is counted in cards (`RunState.HOLD_CARDS`: Drifter 7, Lancer 7, Mantle 8, Veil 6, Regent 10, Barge 11), +1
  for the one hold upgrade, never more than 12 (`HAND_MAX`).
- **Hull prices** (history; the table under "Hulls" is now): Mantle 4,000 (was 2,500), Lancer 6,000 (3,500), Barge 20,000
  (6,000), Veil 18,000 (9,000), Regent 32,000 (13,000).
- **Bots** (`tools/card_sim.gd`, 10 runs of 150 days, flying by distance with spice, no gates or pirates; net worth
  starts ~1,380 with the tank). The "captain" is the sensible player the numbers are tuned for (remembers tables, buys
  toward sets, weighs wants, sale, table and spice per day of the trip). Median / best net worth at day 5, 10, 20, 40,
  80, 150: 1,377/1,392, 1,566/2,126, 2,519/7,096, 3,736/6,307, 18,124/55,629, 74,173/107,200; first upgrade day 11,
  Mantle day 38 (earliest 19), Barge day 82 (earliest 57, 9 of 10 runs). The hauler (singles, buys what sells for more
  nearby): 1,384, 1,505, 1,783, 1,856, 2,301, 2,491 (a Mantle in 1 run of 10). The clumsy bot: 1,266, 1,246, 1,129,
  1,070, 457, 0: it limps, broke only late. At landing the captain sees a three, run or flush mark 69% of the time,
  any mark 85%. Wanted full houses, pairs and two pairs earn the most. A whole table bought and sold at the best port
  nearby: median 3.6x, tenth best 5x, best 6.8x (Shroud to Corvel, with sets and a want); selling back where you
  bought is blocked, so it is a route, not a loop. The targets are the coordinator's (2x by day 20, Mantle day 35-45,
  Barge day 80-100).
- **The big hands** (the coordinator, 2026-12-23: "the best hands in the game are hardly ever seen ... make them
  reachable with a plan"). Counted as four of a kind, full house, the four spices, run of 5 and flush of 5
  (`tools/card_sim.gd` BIG line; the earlier "0.1 a run" counted only fours and the four spices). The captain sells
  1.1-1.7 a run (in 70-90% of runs), mostly flushes of 5 and full houses; about half of all its sets are pairs. A
  "planner" bot (a captain that keeps its pairs and threes and buys toward the big hands, selling small sets only late
  or when broke) sells 2.4-3.6 a run in every run, about 1.5-2 of them full houses, 0.2-1 fours, and ends about as rich
  (day 150 within -33% to +42% of the captain by side, noisy at 10 runs): with no rule change, a plan already gets
  one in most good runs, and pairs stay the captain's bread (50-65 sold in 10 runs against the planner's 5-21). The
  four spices are the exception: 1 in 160 runs. Each spice is dealt mostly at its own spice world, one per side and
  far apart, and Solferine (the Ace) has about 3 copies a suit. Tried in the sim, no gain: a part that lays a card of a
  rank you hold two of on each table (`--lever=seek`, 3.4 against 3.3 a run) and spice worlds dealing the other three
  spices as freely as their own (`--lever=spices`, still 0-1). Not built; the ways proposed are in the coordinator's
  report (2026-12-23).
- **Milestone 2** (the coordinator's brief, 2026-12-23: a gentle first trip, then parts and the great houses' demands
  as late-game sinks; all names, effects and numbers Claude's picks, tuned with `tools/card_sim.gd`):
  - **The first hand** (`RunState._start_hand`): two cards, one whose match lies on the table of the nearest market
    in the home system (Zahra's: Ennedi), held there until you arrive, and a Water to fill. The game sets the first
    course to that port (`RunState.first_port`, `Main.start_run`). Buy the match, sell the pair at the next port.
    Bots' first set sale: captain day 7 (28 s), hauler day 11.
  - **Parts** (`Cards.PARTS`, `RunState.parts`, `offers`, `buy_part`, `sell_part`, `mods`): fitted in part slots by
    hull (`RunState.PART_SLOTS`: Drifter 3, Veil 3, Lancer 2, Mantle 2, Barge 5, Regent 5), bought at ports (as many
    on offer as the port's development, changing every 12 days; tier 1 anywhere, 2 at developed ports, 3 at the most
    developed; charters only in their faction's space), sold back for half. As they read in the game:
    Spice Feeder 1,200 "Spice cards burn for half again as much fuel"; Ace Wheel 1,500 "Aces also count as 1 in runs"; Haggler 3,000 "Cards cost 15% less"; Fence 4,000 "Single cards x1.25"; Collector 4,000 "Flushes from 3
    cards" (Flush of 3, x1.8); Ossuren / Vael / Karst / Nacre Charter 4,500 "<house> sets and singles x1.3"; Open Berths 8,000 "+0.25 on every set for each empty berth"; Broker 9,000 "+0.5 on every set"; Spice Mill 12,000
    "Sets of spices x1.5"; Reliquary 14,000 "+0.5 on a set for each 10 in it"; Twin Mirror 18,000 "Pairs pay as
    three of a kind"; Patron's Ear 25,000 "Wants pay x3". Each shows as a step in the sale's sum.
  - **Card variety** (the user, 2026-12-26: "Lets do A B and E"; numbers Claude's; how and why in
    `docs/notes/cards-and-goods.md`): ten special parts (Long Ledger 6,000, Clean Streak 5,000, Hungry Furnace 5,000, Low
    Ballast 4,000, Third Key 7,000, Cold Vault 7,000, Finisher 8,000, Gap Bridge 9,000, Relay 12,000, Shill 20,000); slots
    count left to right; treated cards (Gilded x1.5, Wild any house, Volatile x3 but 1 in 4 burns); 11 ports with a rule (no
    pairs, others x1.5; one card at x5, up to 2,000; your cards alone x1.4; 2 to 6 x2.5 and spices half; only sets of five x2).
  - **Great-house demands** (`RunState.demands`, `NEEDS`, `_tick_demands`, `demand_text`, `seat_port`): the four
    factions and the throne post up to 2 at once, one every 9 days (4 after one is met), each open 25 days: three of a
    kind, a pair or more of a named good, a run of 4, a flush of the faction's suit, a set of spices or a full house,
    sold at the poster's seat. Prize 1,200-4,000 by need, grown by 1 + day/40 (so x4.75 at day 150). `quote` adds the
    prize to the deal (`demand`, `prize`); `met` keeps the record.
  - **Hull prices** then Mantle 9,000, Lancer 7,500, Barge 30,000, Veil 20,000, Regent 40,000; start gold 650 (was 800).
  - **Bots after milestone 2** (12 runs; the captain buys parts and swaps a cheap one for one at least twice its
    price, and chases demands): captain median / best at day 5, 10, 20, 40, 80, 150: 1,388/1,464, 2,127/2,192,
    3,417/3,928, 7,269/19,792, 22,462/28,478, 32,644/102,822; Mantle day 41 (earliest 23), Barge day 92 (11 of 12).
    It bought 89 parts in 12 runs, every kind but two charters. Hauler 1,498, 1,606, 1,883, 1,732, 2,629, 2,694;
    clumsy goes broke by day 150. Net worth does not count parts, so the late curve flattening is the sink working.
  - **Demands met far more often** (the coordinator, 2026-12-23: they are the goal a player flies toward; about 3-5 a
    run for the sensible bot): up to 3 open, one every 6 days, 30 days to meet; taken at any port of a system the
    poster holds now (`RunState.takes`; the throne at Corith); kinds come in by day (a pair of a good and three of a
    kind from the start, a flush from day 12, a run of 4 from 20, spices from 35, a full house from 45); 70% are built
    on the hand (a pair of a good it holds, a flush of its strongest suit). Prizes 700-3,000 x (1 + day / 50).
    `RunState.toward(d)` says how far the hand is toward one (0..1), for the screens; `meets_open` for bots.
  - **Tables at most 6 cards** (the user: "6 should just be the max, depends on the development and resources of
    the planet"): `table_size` = 1 + dev + res, 3 to 6 (was 3 + dev + res, up to 9). Set multipliers raised about 15%
    to make up for it. The first hand's match is held on its table until the player deals there (at most 15 days).
- **Territory** (the user, 2026-12-23: "The factions should vye for territory over the map over time as well"; rules
  the coordinator's reading, numbers Claude's, `RunState` "territory"): the seats, Corith and Sol never change hands.
  Every other system with a market has a holder (a faction or nobody) and at most one rival, the faction with the most
  pull there (held systems nearby, a seat counting 1.6, pull halving at 1,400; a faction past three systems pulls
  less), or nobody's unrest (stronger the more the holder holds). The rival's gain drifts each day by pull against
  hold plus chance and changes hands at 1; a new holder starts at -0.2. No faction holds more than 6 systems; free
  systems never fall under a third. Sets sold of the rival's suit there push it on (+0.04), the holder's hold it back;
  a met demand pushes its poster on round that port (+0.25). Past 0.35 a system is contested and deals the rival's
  suit too. `RunState.territory` (system -> {f, rival, gain}) is what the chart reads; `Data.held` carries holdings so
  `Data.system_faction` is live everywhere; `RunState.news` lines are shown as toasts by `Main._take_news`, which also
  calls `Lanes.refresh_factions`. `tools/territory_sim.gd` (no player, 20 runs, before layers were removed): changes
  median 10 (7-18), biggest holder 6, free share at least 0.37, fixed systems never moved. With bots (12 runs each):
  ~11-12 changes a run. On the one-plane map (2026-12-23, 40 runs): median 12 changes (6-21), 3 by day 20. Each
  faction's pull is scaled by `FAC_K` [0.74, 1.08, 0.75, 1.46] (tuned with `territory_sim.gd`, lane traders on):
  left alone the throne goes Ossuren 56, Vael 39, Karst 51, Nacre 54 of 200 (2026-12-23), so `ALONE_WIN` is [0.28,
  0.195, 0.255, 0.27]. A set sold pushes at `INF_K` 0.45 (was 0.05). Fronts: any system within `FRONT_DIST` (2,200) of one your side holds (2-5 at the start);
  `best_fronts(n)` ranks them for the chart.
- **Starts: a side and a ship** (**Now**, the user, 2026-12-26: "Rather than picking planet, it should just be faction": you pick one of the four sides and start at its seat, Zahra, Nefta, Siwa or Corvel, with any of the side's three house ships open;
  the twelve start worlds below are kept for the sims only. Before, the user, 2026-12-23: "Instead of choosing a starting faction, you choose a starting
  planet (ergo faction as well), which also determines your starting hand (each planet has is own weighted randkm
  starting hand). You should also be able to choose your starting ship out of the 4 basic, and unlock the others as
  starters somehow", then "The starter ships should be comparable, the other ships should be the expensive ones to
  buy", then "You should also be able ro use your planers ship as an option, ans unlock it if you win with jt"; the
  readings below are the coordinator's, the numbers Claude's). Twelve starts, `Data.starts(f)`: the main port of each
  of a side's three systems; the side is `Data.start_side(p)` (its system's faction at the start; a system that later
  falls changes nothing). `RunState.new(seed, 0, planet, hull)`. The first hand (`_start_hand`): `START_HAND` 3 cards
  from `start_deal_odds(p)` (its cheap goods x5, what it sells x2, others 0.6, its dear goods 0.2, Relics half, spice
  0.08, 0.25 on a spice world, its own spice 1.2), 65% in the side's suit, redrawn up to 24 times toward
  `START_WORTH` (500 at home) with the gold evening the rest; with no pair, a 4-10 card's match is laid on the nearest
  port's table (`first_port`). Gold by start (`START_ADJ`, -700 to +800, replacing `SIDE_GOLD`) evens day-20 worth over
  the twelve (captains in the basic ships, `tools/card_sim.gd --start=all`). The old fixed deal is `_start_hand_v1`,
  unused. **Ships** (hand / shield / speed / tank / guns / part slots / fighters / price): basic, all 1,500 (a switch
  costs 750): Drifter 7/50/40/10/10/3/0, all round; Lancer 7/60/42/10/18/2/0, guns; Mantle 8/50/38/12/8/2/2, a card more
  and fighters, slow; Veil 6/40/52/12/12/3/0, fast and frail. Big: Barge 11/100/30/24/8/5/6 at 12,000, Regent
  10/100/50/18/16/5/4 at 16,000 (captains in basic ships bought the Barge around day 45-70 at 9,000, so it rose). **House
  ships**: each start planet's own house design (`class` "house", `Data.house_hull(p)`, `house_hulls()`), Drifter's
  numbers with one lean that fits the house (Ossuren a card more and slower, Rusk guns, Solenne tank, Vael shield,
  Rhime tank and shield, Lirr speed, Karst guns, Sable shield, Astrel parts, Nacre parts, Verdane fighters, Aurelline a
  card more and frailer), sold only at its own system's ports (`for_sale_at`); always a start choice for its own side
  (`start_ok`), for any once won with. **Unlocks** kept between runs (`user://unlocks.cfg`, `note_unlocks()` once at a
  run's end, never from tools; `unlocked`, `unlock_progress`, `short_goal`, `house_won`): Barge by earning 25,000 from
  deals in a run (`run.earned`), Regent by your side taking the throne without switching, a house ship by taking the
  throne in a run begun in it (by the ship started in, the coordinator's pick). A big start scores without the
  trade-in it was given (`start_gift`): started in a Barge or Regent, captains ended ~15% richer and took the throne
  about as often, so that is the whole of its price.
- **Campaigns** (the coordinator, 2026-12-23, after the first time-lapse: "the war doesn't look like a war"; nearly
  every sworn system was contested all the time and the map hardly changed). `RunState` "campaigns", numbers
  Claude's, `tools/territory_sim.gd`. Each side presses one aim at a time: a system it borders (within `FRONT_DIST`),
  scored by its reach there, free systems x3, spice worlds x1.5, the leader's systems x1.3, one it lost in the last 30
  days x2.5 (the counter-push), and pushes from sets sold there. A campaign runs 10-16 days. Its gain grows each day
  by the side's pull against the holder's hold, plus a drive (`CAMP_DRIVE` x the side's `CAMP_K`, evened so each
  side takes the throne about as often alone) and chance. Past 0.35 the system is contested (`contested_by`) and
  stays so until the campaign ends: taken at 1, or thrown back (at -0.5 or when time runs out). A side thrown back
  leaves that system alone for 25 days and rests 3-8 days before its next aim. A loser drops a weak campaign
  elsewhere to win its system back. Pushes from sets sold (yours, traders') feed the campaign, and a strong hand sold
  for the campaigning side moves its gain at once (`HAND_GAIN` 0.15 of its push), so a pushed system falls within a
  couple of strong hands. Push of 1.5 in a system no side is pressing starts a campaign there (a second one at most).
  Only campaign targets are ever contested. Systems not under campaign settle. A side past 5 systems presses less.
  The war goes out as `RunState.war_events` ({kind move / taken / held / broke, s, to, from, day}); the overlay and
  chart show them as symbols (the map agent's). `tools/territory_timelapse.gd` films the chart a day a frame, with no
  player marks and the news beside it.
  Measured (`tools/territory_sim.gd`, 200 runs, no player): 19 changes a run (10-31), at most 3-4 contested at once
  (mean 1.1), contests 5 days (3-10), free systems 11 at the start and 7-8 from day 60, the free share never under
  0.37, end sizes like 6/4/3/3 and 5/5/3/3; throne alone 25/27/24/24% (`ALONE_WIN`), after `CAMP_K` [0.38, 1.48,
  0.39, 1.75] (each side's drive; tuning `FAC_K` instead had to take Ossuren to 0.02). With a strong captain
  (`tools/card_sim.gd`, 40 runs a side) the throne went 20/25/12/14 of 40 with `SIDE_PUSH_K` (the player's push for
  their own side, by side) at [0.65, 0.55, 2.0, 4.5] (Karst now 1.8); the weight moves it weakly and noisily (Karst 47% at 1.6, 37% at
  2.5, 30% at 2.0), so the gap between Ossuren/Vael and Karst/Nacre under campaigns is open. One system can change
  hands back and forth (Tamsin four times in 40 days in the film); holding a new conquest from its loser (`CAMP_HOLD`)
  8 or 15 days tipped the throne to Vael (35 and 54 of 60), so it is off. Film: `art/territory/war_timelapse_v2.mp4`
  (seed 7, the chart with no fronts or letters, the war's events beside it).
  **The ground, evened** (the coordinator, 2026-12-23: "look at the ground first ... rather than more weights";
  `tools/ground_probe.gd` prints it). Within `FRONT_DIST` Karst bordered five systems, Vael three, Ossuren and Nacre
  two (both of Nacre's pressed by Vael too) and Sedge nobody, so it never changed hands; Karst's seat world (Siwa)
  trades among Vael's systems and Nacre's (Corvel) in a corner by Sol. Now every side's aims are its systems within
  `FRONT_DIST` plus, at least, the `REACH_N` (3) nearest to what it holds (`RunState.reach_set`; Ossuren and Nacre
  gain Sedge), for its campaigns, the player's fronts and the traders alike. With that the drives come out near 1
  (`CAMP_K` [0.85, 1.1, 1.18, 0.97], against 0.38-1.75) and the player's push needs no weight (`SIDE_PUSH_K` 1).
  A strong captain over all twelve starts (15 runs each) takes the throne 57/55/44/46% by side (Ossuren, Vael,
  Karst, Nacre), against 64/55/48/33% before; alone 16/32/31/21% (both before the brake below; `ALONE_WIN` now holds the brake's). A taken system resists its last
  owner for `CAMP_HOLD` 6 days: take-backs within 20 days fell from 7.1 a run to 2.7, changes 20 to 18. Tried and
  dropped: counting only the nearest three, not the distance (the war swung to whoever was ahead: one side 70-100%),
  an unclaimed system (Tamsin) held by Nacre from the start (no gain for a Nacre player), sending a sale's push in an
  unpressed home system to the side's war (`WAR_CHEST_K`, off: every side rose alike). Still: ends are more lopsided
  (often 7/6/2/1, a side down to its seat: 90 of 120 runs alone). So a side short
  of systems defends harder (`STAND_K` 1: its hold x 2 at 3 systems, x 3 at 2, x 4 at its seat alone; `TIRE_K`, a
  tiring leader, did little and is 0), with `CAMP_K` [0.72, 1.22, 1.06, 1.0] picked in a calm region (a 0.05 step of
  one side moves the shares about as much as the noise) and checked on fresh seeds: seat-only ends 7 of 160, ends like
  6/4/3/3, the captain's throne by side 57/47/50/41%, alone 18/20/44/18% (Karst, with the most fronts, wins most
  wars on its own). Film v3: `art/territory/war_timelapse_v3.mp4` (seed 7, the ship's mark
  parked off the chart).
- **The Emperor** (the user, 2026-12-23: "Sol should have its own territory as the emperor"; the rest is the
  coordinator's reading): a fifth holder, `Data.EMPEROR` (4), `EMPEROR_ROW`, holding Sol (the seat) and Corith (a
  distant holding by the core, its art kept). Not a card suit, not a side, not in the race for the throne, so
  `system_faction` stays -1 there and only `Data.system_holder(s)` / `holder_row(h)` report it (the chart, curtains,
  fleets). Its systems never fall and are never campaigned against; trade there pushes no side. The throne's orders
  are taken at Sol (`seat_port(-1)`, `takes(-1, p)`). No standing with the Emperor; a crime seen in its space adds
  0.5 to your bounty. Pirates don't sell there (`lawless_port`).
- **Your side** (the user: "Yes backing a faction sounds fun", then "I think you should just pick a faction at the
  beginning"; traits and numbers Claude's; since "Starts" above has its own hand and gold, the
  start, hand and gold in this bullet are history): you start docked at the side's seat (Ossuren Zahra, Vael Nefta, Karst
  Siwa, Nacre Corvel) with the gentle two-card hand (its match at the nearest port of the seat's system, else the
  nearest port; Corvel's system has Brisk as a small second port since 2026-12-23). The first hand's match is now
  picked by value: a middle card (4-10) whose sale at home is nearest 200 gold and whose match is on that port's
  table. Starts are evened with a little gold by side (`SIDE_GOLD` 200 / 0 / 100 / 100: Vael's first hand sells best).
  Traits, as the game words them (`RunState.trait_text`, agreed with the faction screen):
  - Ossuren: "Cards carried far sell for more (+8% per 1,000 flown, up to +40%)": `haul_k`, from where the card was
    bought to where it is sold, shown in `sell_value(p, i)`. It replaced "singles and pairs x1.15", which wasn't hauling.
  - Vael: "Spice lasts longer" (`VAEL_FUEL_K` 0.85, the burn rate; was "Fuel costs 15% less" while gold bought fuel).
  - Karst: "Ships and parts 20% cheaper, shields 20% stronger".
  - Nacre: "Planets' wants pay x2.5". Sets sold push territory for the port's holder, more for your own side, double where contested, and on a
  front for your side. On the last day the faction holding most systems takes the throne. Score: gold x1 if your side
  lost; if it won, x(1 + 0.25 / its share of thrones when left alone), 2 to 3 (`ALONE_WIN`, measured without the
  player, so hanging back can't steer it).
- **Reputation** (the user: "We need a reputation screen for the factions then probably"; steps and numbers Claude's):
  -100..100 per faction, five steps Hostile, Cold, Neutral, Friendly, Sworn. Card prices x1.2 / 1.08 / 1 / 0.96 / 0.92;
  tables 2 and 1 cards smaller at Hostile and Cold; patrols attack / stop / ignore / help / help; Hostile won't sell
  parts or take orders. Moved by sets sold in its suit, wants met, orders met (+12), fighting its patrols (-15),
  contraband (-10), refused inspections (-8), and rests toward its start (your side 40, others -20). `rep_view(f)`.
- **Bribes** (the user: "Maybe they can try to bribe you to switch sides mid game via event"): at most 2 envoys a run,
  12 days apart: switch (gold, cards, a part or a system), refuse (+300 and thanks), or play along (a smaller sum, 40%
  risk of being found out, shown only as "Risky"). A turncoat's win bonus is x 0.75 x (1 - switch day / run length).
- **Bot checks** (`card_sim.gd`, captain, 12 runs a side, 2026-12-23, hull prices Mantle 5,500, Lancer 4,500, Veil
  11,000, Regent 22,000, Barge 16,000): first upgrade median day 8-31 by side, Mantle day 45-93, Barge in 4-8 of 12
  runs (median day 93-139). A captain that values its own side's push (`--bias=2.5`) wins the throne Ossuren 8,
  Vael 8, Karst 3, Nacre 9 of 12; Karst lags. Holds 7-9 (base) beat smaller and larger tables on money for three sides
  of four, so kept. Bribes always taken: score medians within ~5% of never (money up, win bonus down). 110 days: thrones
  5-7 of 12 a side (closer but the captain matters less); 150 kept.
- **The spices** (the user, 2026-12-23: "Spice needs renamed as together they are known as 'Spice'", "They should be
  named after their planets", "Amaranth and Solferine"): J Ochre, Q Amaranth (was Rose/Ember, Nacre's world), K Cerule
  (was Azure), A Solferine (was Carmine, Karst's world); "Spice" means all four. Planets carry the same names; map
  files keep their old keys (`Data.planet_key`). Each spice world deals all four spices, mostly its own (x6) and in
  its holder's suit only (re-suited when the world changes hands); other spices turn up elsewhere at 0.4.
- **Envoys come spread out**: the n-th no sooner than day 20 + 45n (`BRIBE_SPREAD`), so a late offer exists to take.
- **Lane traders are real traders** (the user, 2026-12-23: "The npc traders should be real traders, and should haul
  their hands behind them"; rules and numbers Claude's, `scripts/lane_traders.gd`, `RunState.traders`): 48 traders as
  data, seeded. Each holds a real hand (3-7 cards by ship) bought off port tables and sold into back rooms, so no card
  is made or lost; is loyal to a side (65%) or free; and has one goal: a suit, a rank, a run, or hauling cheap to
  dear. Daily, a trader that has arrived sells (a set meeting its goal, singles that pay 1.2x what it paid, anything
  when full), buys (at most 2, leaving at least 3 on the table, never at the player's first port) and picks its next
  port by its hand's value there, wanted cards on tables, loyalty and distance. A set it sells pushes territory like
  the player's at 0.15 of the strength (`INF_SHARE`), for its side where that side holds or borders the system.
  Meeting one in flight shows its real hand (`Main.meet_lane_trader`): buy a card (it asks 1.15x, 1.6x for one its
  goal needs) or sell one (it bids 0.8x, 1.35x for one it needs), up to two deals. The old made-up trader offers are
  unused. Back rooms drift slower (`DRIFT` 0.2, was 0.35) now that traders carry cards. Checks: `tools/trader_check.gd`
  (cards conserved, tables under 2 cards on 0-0.6% of port-days, the first hand's match kept),
  `tools/lane_trader_meet.gd` (a buy, a sale and Done; cards counted).
- **Piracy** (the user, 2026-12-23: "You should be able to shoot other ships such as traders, if you kill them you can
  steal the cards, but shooting the cards destroys them as well (if you get their shields down)", then "It should
  effect reputation (if detected eg in controlled space or seen by nearby ships) and yes pirates and patrols should
  attack this way was well, but the pirates shouldn't try to destroy your cargo just steal it"). The fighting and
  what is seen are the flight's; the rules (`RunState` "piracy", numbers Claude's):
  - Every card is always somewhere: a table, a back room, a hand (yours or a trader's), a book (a pirate's hold, a
    wreck, cards drifting: `book_new`, `book_take`, `book_burn`, `book_close`) or destroyed for good (`destroyed`).
    `card_total()` counts them all. Pirates carry small hands taken from lawless back rooms (`pirate_hand`); they cut
    your cards loose and tow them (`lose_hand_card(k, "cut")`), never burn them; patrols' stray shots burn
    (`"burn"`). What a pirate gets away with is sold at a lawless port (`lawless_port`).
  - `act(f, what, seen, s)`: only a seen deed counts. Standing -6 for firing on a side's ship, -18 for killing its
    trader, -25 for a convoy ship; twice that against your own side, whose perks then stop for 20 days. The victim's
    chief rival is pleased (+3). A wanted level with the victim's side (+0.5 / 1.5 / 2, falling 0.04 a day): from 0.5
    its patrols stop you, from 1 its tables are shut to you, from 2 its patrols attack. Free traders raise a bounty
    instead (bounty hunters from 1). Paid off at 350 a level at one of that side's ports (a bounty at any port).
    Seen loot is marked: contraband with that side's patrols until sold. Unseen kills leave clean cards.
  - A convoy killed in a contested system pushes against its side there (0.06), seen or not.
  - **Shields are all** (the user, 2026-12-23: "I think you should only have a shield gauge its just about protecting
    the cards, if you get hit without shields thats it"). Hull and repair are gone from the rules (`run.hull` and
    `max_hull()` remain only as other names for the shield; `repair()` refills it free when docked). Every ship's base
    shield is half its old hull row (Drifter 50, Barge and Regent 100), +25 a level (the shipyard's shield row took
    the hull row's place and prices: 400 / 900 / 1,900 / 3,600), recharging 4 a second +1.5 a level after 3 s out
    of fire; Karst's are 20% stronger. Hit with the shield down: `run.downed(by, port, dist)` (the coordinator's
    default until the user answers): the whole hand goes to the pirates' book (they own it) or burns, a tow to the
    nearest port that never leaves you under 250 gold, and two cheap cards from its back room if you have none; play
    goes on. `END_ON_DOWN` (false) is the switch for ending and scoring the run there instead. Repairs cost the bots
    nothing before (they took no damage), so no prices moved for them.
  - Four or more kills and the end title is a pirate's: Raider, Corsair, Dread Corsair, Pirate King (with the throne).
  - The pirate bot (`card_sim.gd --styles=pirate`): trades as the captain and kills a lane trader about every second
    leg (seen 70% in a side's space, 35% outside), half the loot burnt in the fight, 350 in repairs, patrols and
    hunters cost it cards and gold while wanted, and it pays fines when it can spare twice the sum.
    Results (24 runs a side): 6.5-7.2 kills and 9-11 cards
    destroyed a run; worth at day 150 6,800-8,500 against the captain's 6,300-7,700, score medians 8,200-14,300
    against 7,300-12,200. About a good trader's money, with the fights' risk the sim can't count.
- **Bot checks with traders in** (`card_sim.gd`, captain, `--bias=2.5`, 60 runs a side, 2026-12-23; Mantle 4,800,
  Barge 11,500): day-20 median worth Ossuren 2,013, Vael 2,220, Karst 2,057, Nacre 2,242 (within 11%). Mantle median
  day 45 / 34 / 52 / 52, Barge in 27-31 of 60 runs (was 19-27 at 13,000). The captain's side takes the throne
  Ossuren 31, Vael 36, Karst 33, Nacre 35 of 60 (52-60%; Karst was 25%; aimed for 60-75%, short by a few). Envoys
  taken late (`--bribe=late`, 24 runs a side): 6-9 switches a side, score medians within the never-taken spread. The
  clumsy bot (30 runs a side) is broke (gold and hand under 150) at median day 68-91, earliest 37-53.

### Houses (the user's ask; names, traits and looks Claude's picks)
The user (2026-12-21): "We should make up some of the great houses and have concept art so they can have unique
identity in their ships and buildings etc." Twelve great houses, each holding one system, plus the imperial throne;
our own Solar System is apart from them. Which real star each house holds: see The map above (Claude's pick). The worlds' lore is
on screen since 2026-12-25 (`scripts/lore.gd`, a page per planet from the chart, written by ChatGPT, the user's call); the houses' table lives here. Concept sheets: `art/concept/houses/`. Every name is original (no film or book names).

| House | Character | Colours | Emblem | Ships (hull, material, engine glow) | Architecture |
| --- | --- | --- | --- | --- | --- |
| Vael | water and ice merchants; value purity and patience | sea-glass teal, pearl white, silver | a drop inside a ring | smooth teardrop hulls of tinted glass over pale ceramic, water tanks seen through the skin; pale aqua | glass domes over still pools, cisterns, terraced aqueducts |
| Ossuren | bone-and-sand nomads, caravan haulers and salvagers; value kin and the long road | bone white, ochre, faded indigo | a rib arch over a single star | ribbed hulls of bleached bone-like plates lashed over frames, tattered cloth vanes; dusty yellow | hide domes over rib arches, crawler cities on legs |
| Aurelline | baroque bankers of luxury, perfume and art; value splendour | gold, crimson, ivory | a sunburst crown | swollen ornate hulls with gilt filigree, prow statues, stained glass; warm gold | domed palaces, colonnades, gilded spires |
| Karst | stark black foundry house of ore, metal and arms; value output and discipline | black, steel grey, hazard orange | a square anvil | blocky black slab hulls, open girders, stacks; furnace red | smelter towers, chimneys, slag-black blocks |
| Verdane | gardeners and terraformers, seed vaults and food; value growth | deep green, terracotta, cream | a sprouting seed in a circle | rounded pod hulls with greenhouse canopies, vine-like trusses; soft green | stepped hanging gardens, greenhouse ziggurats |
| Sable | couriers and spies, maps and secrets; value silence | midnight violet, black, silver | a closed eye | thin needle hulls of matte black facets; dim violet | windowless obelisks, antenna forests |
| Rhime | frost miners of ice and coolant; value endurance | ice blue, white, slate | a six-pointed frost star | heavy icebreaker wedge hulls in frost-white armour; cold blue-white | buried bunkers, low domes, ice spires |
| Solenne | sun-priests who sell power and light; value radiance | white, saffron, sun orange | a sun disc with long rays | slim hulls ringed by mirror petals and solar vanes; bright white | mirror fields, solar towers, white pyramids |
| Rusk | scrappers and ex-raiders gone legal; value freedom | rust red, dirty yellow, black | a broken chain | patched mismatched plates, spikes and hooks; sputtering orange | stacked containers, gutted hulks turned into homes |
| Lirr | crystal growers of lenses, glass and gems; value precision | ember crystal, black iron, a little copper (clear quartz and copper until 2026-12-29) | a faceted crystal | faceted grown-crystal hulls with iron ribs; ember red-orange | grown crystal spires, prism halls |
| Nacre | biotech house of medicine and grown things; value life | mother-of-pearl, coral pink, sea green | a spiral shell | living shell hulls, grown not built, ridged and pearly; soft rose | coral towers, shell domes, grown arches |
| Astrel | navigators and astronomers, star charts and clocks; value knowledge | deep blue, bronze, parchment | an astrolabe ring | bronze hulls wrapped in turning armillary rings, clockwork; deep indigo | observatory domes, orreries, tall bronze towers |
| Corith (the Throne) | the imperial house that rules the others; values order and the line | marble white, gold, black | a crowned eight-pointed star | white stepped pyramid hulls with gold lines (the fleet's white-and-gold ship); pale gold | vast white ziggurats, processional avenues, a palace city |
