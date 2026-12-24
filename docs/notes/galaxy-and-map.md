# Sirocco notes: map data, systems, galaxy, destinations, sky

Tables: `scripts/data.gd` (`Data.SYSTEMS`, `Data.PLANETS`, `Data.station`). Places, houses and trades: DESIGN.md
"The map". The chart screen: `star-chart.md`.

## Map data

Port ids run past the planets since stations became ports (c9b1ac9): never index `main.planets` or `Data.PLANETS`
with a course or port id without checking `Data.is_station(p)` (it gave 1,211 errors in one flight;
`tools/station_course_check.gd`). The spice worlds Amaranth and Solferine keep their old map files (`ember`,
`carmine`; `Data.planet_key`).

The map lives in `Data.SYSTEMS` (star places) and `Data.PLANETS` (each with `system`, `angle`, `orbit`); use
`Data.planet_pos`, `Data.system_pos`, `Data.system_at`, never a star at the origin. **Systems sit at their real
places** (the user, 2026-12-21: "yes the center of the milky way is the center of the map", "Their positions should
be accurate"): a row has the real object's `l`, `b`, `ly`, and `system_pos` is `Data.galactic(l, ly x cos b)`, worked
out once. Never place or nudge one by hand; to change where a system is, give it a different real object (looked
up, not from memory). Picks, sources and the table: DESIGN.md "The map".

## One plane, one system at a time

**One plane** (the user, 2026-12-23: "I'm not sure layers are adding anything", then "Yes lets remove layers and put
everything in"). From 2026-12-21 to 2026-12-23 systems and destinations sat on three layers by their real height,
flown one at a time with a dive between them (git tag `layers-v1`: Data.LAYERS, Main.switch_layer, the deep galaxy,
cross-layer tubes). Now every system, destination, gate, lane, outpost and ship is on the one plane; there is no
layer API left (no `current_layer`, `on_layer`, `layer_y`, `markets_here`: use `Data.markets()`, `Gates.here(i)`).
The map is 1.1x larger to fit all 25 systems 1450+ apart (DESIGN.md "One plane"). Systems sit at `galactic(l, ly x
cos b)`; the real height is not drawn.

**One system at a time** (the user, 2026-12-22: "there should only ever be 1 solar system active at 1 time"):
`Main.active_system` (decided in `_scale_systems` by `system_zone_at`) is the only system drawn as a place (star,
planets, outposts, satellites, light, maps loaded); every other is its star point and costs no per-planet work.
Each system owns a zone (`sys_zone`, `_build_zones`): its share of the gap to each neighbour, split by
their reaches, less `zone_slack` (40), at most `point_far`, so zones never touch and flying between two there is
a stretch where none is active. Its shrink (`_zone`) is squeezed into the zone, true size past its outer planets
and a point by the zone's edge. Gate tubes count as their home system's zone (`_by_gate`): coming out of one makes
that system active at once, drawn small and growing as you fly in. Through the live gate mouth the far system is
drawn as well (`gate_view`), so the portal view is right and its maps are in before you come out: the one time
two are drawn. Where two systems truly overlap (Nacre-Sol, Sable-Sol: their planets' reaches cross) their zones
do too, and the one the ship is in keeps it, else the nearer star. Measured (desktop): a system's maps load in
30-130 ms when it opens (Sol the most), texture memory peaks at ~125 MB with Sol open. Trade, the chart, the
scanner, saves and lane traffic read `Data`, not what is drawn, so they work for every system. Numbers Claude's.

## Distant systems are drawn shrunk

Distant systems are drawn shrunk about their star (the user, 2026-12-20): `Main._scale_systems` moves and scales
the `planets` nodes, star nodes and light reach each frame. So `planets[i].position` is where a planet is DRAWN;
game logic (docking, collisions, bot, course, towing) must use `Data.planet_pos(i)`. On-screen marks use the drawn
place and `main.system_scale(s)`. Since the user's "star point" call (2026-12-20): a system shrinks to 0.04 by
1400 from its star, and beyond `point_far` (1500) its star, planets and light are hidden and one glowing point in
the star's colour (`system_points`, the galaxy's glow texture, a steady size on screen) stands in; it fades in over
the last third before that. Numbers Claude's, all on the dev panel.

## Labels only on what the ship points at

**Now (checked in the code 2026-12-24):** wrecks are `Derelicts` (`piracy-and-fights.md`), found through distress
signals on the chart and radar.

**Labels only on what the ship points at** (the user, 2026-12-20). `scripts/ui/markers.gd` names one thing: of the
planets of the system you are in, the course planet and the other systems, the one nearest the ship's heading
within 12 degrees (on the plane), with days away. Claude's pick: aim by heading, not by screen centre or a tap,
because steering already points the ship on touch and keys alike and the chase camera looks down past the ship.
No edge arrows except one for the course target (so it stays findable) and one for a wreck to salvage; rings on
the course target, pirates and wrecks when on screen. The star chart still sets the course.

## The galaxy is built of single stars

**Decision: the galaxy is built of single stars, like Spore's** (the user, 2026-12-20: "The galaxy is too far down,
and also needs to be constructed like the spore galaxy"). `scripts/galaxy.gd` (`Galaxy`, built by `Main._build_galaxy`):
~79,400 stars from a seeded generator (same every run). **It is the Milky Way** (the user, 2026-12-21: "the galaxy
should be the milky way and the systems based on real stars"): a barred spiral laid out in real light years
(`Galaxy.MW_ARMS`: Scutum-Centaurus and Perseus leaving the ends of a bar 27 degrees off the Sun-centre line,
Sagittarius-Carina and Norma-Outer between them, pitch 12 degrees, and the Orion Spur through the Sun; rounded from
Reid et al. 2019) and carried onto the map by **`Data.from_core` / `Data.galactic`, the one real-to-map mapping**
(Sagittarius A* at the origin, the Sun at (0, 0, 3520) since one plane (3200 before), directions true, distance squeezed by
f(d) = d / 2860 + ln(1 + d / 100) light years; shared with the systems and the destinations, so they land in their
real arms). The squeeze stretches the Sun's neighbourhood and draws the far side small, so the arms are paths on
the map and their stars are spread evenly along them as drawn (`arm_fast`): a warm bulge (8k), the bar (6k), arm
stars blue-white warming inward (50k, dimmed in a dust lane along each arm's inner edge), a field between the arms
(15k, thinning with the real distance from the centre) and 40 pink and blue star-forming knots. Since "galaxy needs to be just
below the movement plane and look more 3D" (the user) the node's origin is the galaxy's TOP and every star lies
below it, down to `DEPTH_MAX` (2200): arms ~90-470 deep (deeper toward the core), a deep thin field, and 40 nebula
clumps of 10 big faint puffs each (220-800 down, never wider than their
depth). **The bulge rises through the plane** (the user, 2026-12-20: "The galaxy should bulge up into the center
of the play area past the plane"; since the Milky Way it is at the core, Sagittarius A*, the map's origin; above
the plane it keeps `CLEAR_SPOT` (300) clear of the system stars; Corith is 587 from the core), and the bulge is a
lens `BULGE_UP` (330) above the top at
the middle, tapering over `BULGE_SPREAD` (650) to the disc, plus 30 big faint warm core puffs. Stars above the top
skip `squash`. The star shader fades only stars above the top within `near_fade` (30-160) of the camera, so ships,
labels and planets in the bulge stay clear; the stir's depth factor is capped at 1 above the top. Numbers Claude's.
Stars near the top are drawn small (fine dust seen from close by), deeper ones full size. Stars and puffs:
ONE
MultiMesh of billboard quads with ONE StandardMaterial3D (built-in billboard, keep scale = star size), one baked
64 px glow (`assets/galaxy/star_glow.png`), colour per instance; plus the baked
core and bar glow, violet/blue haze along the arms with pink and teal knots and dark dust lanes (`assets/galaxy/haze.png`,
1024 px over a square `HAZE_HALF` (5610) each way round `HAZE_MID` (1210 toward the Sun from the core); both 1.1x since one plane) drawn at three
depths (40, 280, 750 under the top, each turned and scaled a little about the core) as a second MultiMesh of flat
quads: two draw batches in all. Both
additive, unlit, no depth write, mipmaps on in their .import. Bake: `tools/bake_galaxy.gd` (`-s`, then `--import`);
it shares `Galaxy.arm_point` so the haze lies on the stars. Since the map is this view from above (2026-12-22) the haze
is brightest where the arms leave the bar and fades along them by real radius (`ARM_FADE`), so the far wraps
don't draw rings; a warm inner disc and a long bar glow join the bulge to the arms (no dark moat); dust lanes are
blurred into streaks (small puffs drew dotted chains). Top 25 below the flight plane (before: mid-plane 2400, 650,
220; the user: "still too low", then "just below the movement plane"): under the ships, with the planets' lower
halves sitting in the top layer of stars (Claude's pick over keeping 90+ clear, which left the near stars too slow).
Brightness 1. Both on the dev panel. Building the stars takes ~240 ms
on the desktop at start (was ~120 before the Milky Way's paths). Why: the user's ask; one MultiMesh + one material + baked textures is the
usual cheap way to draw a star field on phones and WebGL (one draw call, one shader program, colour in data).
Alternatives: GPU particles (not in Compatibility/WebGL), one picture (what it replaced, flat). Look and numbers
are Claude's picks, after Spore's galaxy view; no Spore assets.

## Destinations between the systems

**Decision: destinations between the systems** (the user, 2026-12-21: "add other destinations to the galaxy, such
as comets, black holes, nebula, plusars, and other astronomical features", made real by the coordinator's brief):
`scripts/wonders.gd` (`Wonders`, `Main.wonders`), its own list `Wonders.LIST` apart from the systems: Sagittarius
A* (the black hole at the core: a dark sphere, a turning accretion disc, and one billboard with the photon ring and
the disc's far side bent over the top, the lensing look), the Crab Pulsar (a small hot star, two beams sweeping a
cone, in the Crab's filaments), the Orion, Carina and Eagle nebulae (puffs to fly into, a flat glow under them that
tints the galaxy seen through them, young stars; the Eagle's pillars), the Cat's Eye (a dying star in its shells)
and Halley's Comet and Hale-Bopp on long ellipses round Sol (Kepler's equation), tails away from the star, longer
near it. Placed exactly at their real galactic longitude and distance (d x cos b) through `Data.galactic`
(`Wonders.layout`; the user: "Their positions should be accurate", so no pushing clear of systems), all on the one
plane. Far off a point, nearer shrunk by the systems' curve,
named on look by Markers; destinations only (no trade, no harm). The black hole and the pulsar keep the ship and
camera outside them and can be orbited: `Wonders.body_pos` / `body_radius` / `body_reach` for Main's bodies
numbered after the stars. Drawn only with programs already compiled: Fx's flat and billboard additive setups with
textures baked by `tools/bake_wonders.gd` into `assets/fx/` (bh_disc, bh_lens, beam, neb_puff, comet_tail,
cats_eye), the star shader (the shadow is a star with no light), and the galaxy's star shader for nebula puffs (so
they fade near the camera; each billboard is turned by a hash of its place, so the shared puff picture does not
repeat the same way up: the Eagle's pillars read as a chain of identical rings). Why: the user's ask; no new shader
program on phones. Alternatives: a lensing shader
(screen distortion: another program and a screen read), particles (not in Compatibility). Looks, places and
numbers Claude's picks.

## Retired galaxy pictures

Retired, unused, kept on disk: `assets/galaxy/galaxy.png` and
`galaxy_stars.png` (the old flat baked layers) and
`tools/make_galaxy.gd` that made them.

## The sky

**The sky** (the user, 2026-12-20: "There should be nebulas and other galaxies in the skybox"): one baked
equirectangular panorama, `assets/sky/sky.png` (4096x2048), on a PanoramaSkyMaterial, made by `tools/bake_sky.gd`
(`-s`, ~45 s, then `--import`). Fourteen wispy layered nebulae (two hues each), sixteen far galaxies (spirals
face-on and tilted, ellipticals, edge-on discs with dust lanes), ~11k faint stars and 300 brighter ones, over the
whole sphere since orbit lets the camera face any way: six big nebulae and nine galaxies round the horizon (the
richest band), fewer and fainter up to and over straight up, and below the horizon everything at `BELOW` (0.35),
because the near galaxy is drawn added over the sky there and stays the main show. Nebulae are worked out by
direction with 3D noise, so they keep their shape at the poles. Imported Lossy (WebP 0.8, like the ship textures;
~0.1 MB in the pck), no mipmaps. Placement, hues and
strengths are Claude's picks. The old code-drawn sky (`Main._star_texture`, a warm band and stars) is retired,
unused, in `scripts/retired/main_retired.gd.txt` (out of what the game loads since 2026-12-23).
