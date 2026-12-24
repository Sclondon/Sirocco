# Sirocco: notes for future sessions

Read `README.md` (controls, commands, tests owed) and `DESIGN.md` (rules, numbers, the user's words). History of the
user's calls: `C:\Users\stewa\.claude\projects\C--Projects-FrontRangeInstituteGames\memory\sirocco.md`.

## State (2026-12-20)
First playable: flight, docking, market, shipyard, hulls to buy (the user's fleet models), repair, four encounter kinds, map, end of run, dev panel, bot.
On the arcade (live build 43ff170), open to everyone since 2026-12-21 (the user's call, site PR #311; no scores, not
early access, not featured), github.com/Sclondon/Sirocco (branch `master`, Pages
from master /). Export: `"$G" --headless --path . --export-release "Web" build/index.html`, **then always
`node tools/patch_web_gl.js build/index.js`** (without it the page's JS heap grows ~15 MB a minute and phones kill
the tab: Emscripten's GL id tables all grow with one shared counter; since 2026-12-23 it also makes the game heap
grow at most 8 MB past what is asked for, not 20% of its size: 265 -> 229 MB in flight, each grow at load ~1 ms in
Chrome, none in flight, timings in `window.__grows`; the tool's header has the story, its master copy
is GameCommon's `web/patch_web_gl.js` (without the heap step until it has shipped here); `tools/rc_check/serve.js`
refuses a build missing either patch), commit `build/` with the
source, then bump `?v=` on SIROCCO_URL in the site's games.tsx (`arcade-publish` skill). Godot 4.8's export templates
are in the Steam folder's `editor_data/export_templates/4.8.stable` (self-contained mode), not %APPDATA%.
**.import files** (2026-12-23): every `--import` or editor run rewrites all of them with LF line endings;
`.gitattributes` keeps them LF so that no longer shows hundreds as changed. A `.import` with a new uid,
`mipmaps/generate=false`, `compress/mode=0` and no `size_limit` is Godot's default regeneration, not anyone's edit:
it happens when Godot imports while the file is missing or half-written (a run during a merge or checkout), and
for textures extracted from a glb (`generator_parameters` md5) when the glb reimports (the cities). Never run Godot
in a tree mid-merge or mid-checkout; after one, `git diff --ignore-cr-at-eol -- '*.import'` and restore what is only
regeneration (`git checkout -- <file>`, then `--import`).

## Whose calls
- The user's: Trade Winds-style trading between planets you fly up to; encounters like pirates; ships are spaceships,
  not boats; build the game first, visuals later; travel between solar systems, not one star; no rings on planets
  (replaced 2026-12-21: "we need more ringed planets and some ice giants like uranus and neptune"); no dust storms (2026-12-20); distant systems shrink and grow to true size as you approach, and a galaxy under the
  play plane for depth (2026-12-20; the curve, distances and galaxy look are Claude's picks); then, the same day,
  the galaxy closer and built like Spore's, the shrinking "more pronounced, they should just look like a star point
  from a distance", and names "only labeled when looking at them not a bunch of arrows everywhere". Also that day:
  a different engine glow per ship, better laser effects, and a "folding space" drive you switch on that leaves a
  trippy wake "like rhat scene in interstellar or star trek beyond" (its rules, name and looks are Claude's picks,
  in DESIGN.md).
- The user's (2026-12-21): twelve great-house systems, an imperial world and our Solar System with Earth; moons to
  visit and orbit, gas giants with extra scenery moons out of the plane; the galaxy is the Milky Way and the systems
  real stars. Which stars, names, places, moons and trades are Claude's picks (DESIGN.md "The map"). Moons are
  `Data.PLANETS` rows with `parent`; non-port worlds have `market: false` (`Data.is_market`, `Data.markets()`).
- Claude's picks (not confirmed): the old four systems (replaced 2026-12-21), the name
  Sirocco and the planet names; 150 days at 4 s a day; the goods, prices and upgrade
  numbers; flight on a flat plane with a chase camera; the encounter set and odds; web/phone-first GL Compatibility
  (the user was asked web vs PC and did not answer).

## Conventions
- No physics engine in play: ships, shots and hits are moved and checked by distance in `main.gd`.
- Everything happens on the plane y = 0; `Ship.heading` is yaw, forward is `(-sin h, 0, -cos h)`. Except the player's ship
  over a planet (`ship.sphere`, see Orbit): then `ship.forward()` is `ship.dir`, 3D, and `heading` only follows it.
- The map lives in `Data.SYSTEMS` (star places) and `Data.PLANETS` (each with `system`, `angle`, `orbit`); use
  `Data.planet_pos`, `Data.system_pos`, `Data.system_at`, never a star at the origin. **Systems sit at their real
  places** (the user, 2026-12-21: "yes the center of the milky way is the center of the map", "Their positions should
  be accurate"): a row has the real object's `l`, `b`, `ly`, and `system_pos` is `Data.galactic(l, ly x cos b)`, worked
  out once. Never place or nudge one by hand; to change where a system is, give it a different real object (looked
  up, not from memory). Picks, sources and the table: DESIGN.md "The map".
- **One plane** (the user, 2026-12-23: "I'm not sure layers are adding anything", then "Yes lets remove layers and put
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
- Distant systems are drawn shrunk about their star (the user, 2026-12-20): `Main._scale_systems` moves and scales
  the `planets` nodes, star nodes and light reach each frame. So `planets[i].position` is where a planet is DRAWN;
  game logic (docking, collisions, bot, course, towing) must use `Data.planet_pos(i)`. On-screen marks use the drawn
  place and `main.system_scale(s)`. Since the user's "star point" call (2026-12-20): a system shrinks to 0.04 by
  1400 from its star, and beyond `point_far` (1500) its star, planets and light are hidden and one glowing point in
  the star's colour (`system_points`, the galaxy's glow texture, a steady size on screen) stands in; it fades in over
  the last third before that. Numbers Claude's, all on the dev panel.
- **Labels only on what the ship points at** (the user, 2026-12-20). `scripts/ui/markers.gd` names one thing: of the
  planets of the system you are in, the course planet and the other systems, the one nearest the ship's heading
  within 12 degrees (on the plane), with days away. Claude's pick: aim by heading, not by screen centre or a tap,
  because steering already points the ship on touch and keys alike and the chase camera looks down past the ship.
  No edge arrows except one for the course target (so it stays findable) and one for a wreck to salvage; rings on
  the course target, pirates and wrecks when on screen. The star chart still sets the course.
- **Decision: the galaxy is built of single stars, like Spore's** (the user, 2026-12-20: "The galaxy is too far down,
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
  below it, down to `DEPTH_MAX` (2200): arms ~90-470 deep (deeper toward the core), a deep thin field, and 40 nebula clumps of 10 big faint puffs each (220-800 down, never wider than their
  depth). **The bulge rises through the plane** (the user, 2026-12-20: "The galaxy should bulge up into the center
  of the play area past the plane"; since the Milky Way it is at the core, Sagittarius A*, the map's origin; above
  the plane it keeps `CLEAR_SPOT` (300) clear of the system stars; Corith is 587 from the core), and the bulge is a lens `BULGE_UP` (330) above the top at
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
  halves sitting in the top layer of stars (Claude's pick over keeping 90+ clear, which left the near stars too slow). Brightness 1. Both on the dev panel. Building the stars takes ~240 ms
  on the desktop at start (was ~120 before the Milky Way's paths). Why: the user's ask; one MultiMesh + one material + baked textures is the
  usual cheap way to draw a star field on phones and WebGL (one draw call, one shader program, colour in data).
  Alternatives: GPU particles (not in Compatibility/WebGL), one picture (what it replaced, flat). Look and numbers
  are Claude's picks, after Spore's galaxy view; no Spore assets.
- **Decision: destinations between the systems** (the user, 2026-12-21: "add other destinations to the galaxy, such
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
  repeat the same way up: the Eagle's pillars read as a chain of identical rings). Why: the user's ask; no new shader program on phones. Alternatives: a lensing shader
  (screen distortion: another program and a screen read), particles (not in Compatibility). Looks, places and
  numbers Claude's picks.
- Retired, unused, kept on disk: `assets/galaxy/galaxy.png` and
 `galaxy_stars.png` (the old flat baked layers) and
  `tools/make_galaxy.gd` that made them.
- **The sky** (the user, 2026-12-20: "There should be nebulas and other galaxies in the skybox"): one baked
  equirectangular panorama, `assets/sky/sky.png` (4096x2048), on a PanoramaSkyMaterial, made by `tools/bake_sky.gd`
  (`-s`, ~45 s, then `--import`). Fourteen wispy layered nebulae (two hues each), sixteen far galaxies (spirals
  face-on and tilted, ellipticals, edge-on discs with dust lanes), ~11k faint stars and 300 brighter ones, over the
  whole sphere since orbit lets the camera face any way: six big nebulae and nine galaxies round the horizon (the
  richest band), fewer and fainter up to and over straight up, and below the horizon everything at `BELOW` (0.35),
  because the near galaxy is drawn added over the sky there and stays the main show. Nebulae are worked out by
  direction with 3D noise, so they keep their shape at the poles. Imported Lossy (WebP 0.8, like the ship textures; ~0.1 MB in the pck), no mipmaps. Placement, hues and
  strengths are Claude's picks. The old code-drawn sky (`Main._star_texture`, a warm band and stars) is retired,
  unused, in `scripts/retired/main_retired.gd.txt` (out of what the game loads since 2026-12-23).
- **Decision: planets and stars are baked maps + three shared shaders** (four since the cloud layer, below) (2026-12-20; the user asked for planets with
  "different atmospheres, oceans, etc.", better stars, and in-system resizing; the approach follows their rule that
  colour lives in textures and only live effects in shaders). Each planet's look is its `look` in `Data.PLANETS`
  (kind, colour ramp, sea share and liquid, caps, craters, clouds, air colour/strength/thickness, chart colour);
  `tools/bake_planets.gd` turns it into `assets/planets/<name>_surface.png` (1024x512 equirect, alpha = 1 - 0.9 x
  liquid: never 0, because lossy WebP throws away the colour under fully transparent pixels and the land came out as
  blocks) and `_clouds.png` (1024x512 density; `--only=clouds` rebakes just those), sampled from 3D noise on the sphere (no seam, no pinched poles), plus
  the stars' shared `assets/stars/plasma.png` and `corona.png`. Re-run the bake and `--import` after changing a look.
  All import Lossy (WebP 0.8, mipmaps, detect_3d off): set that in a new map's `.import`. Drawn by
  `shaders/planet.gdshader` (map colour; live only: the cloud layer's shadow, glint on liquid,
  lava glow, haze toward the lit limb), `shaders/atmosphere.gdshader` (a shell 5-12% bigger, `cull_front` ON
  PURPOSE: brightness from how close the view ray passes the centre, brighter toward the sun; airless planets have
  none) and `shaders/star.gdshader` (limb dimming, `hot`/`cool`/`flow` from `Data.SYSTEMS`). **Star surfaces move** (the
  user, 2026-12-22: "stars surface texture needs to be animated"; before, the whole map slid sideways at ~1 turn in
  3-10 min, so it read as a still picture): `plasma.png` carries a swirling flow field in B / A (the curl of a slow
  noise, so nothing piles up; A kept 0.1-1, imported lossless) and the shader carries cells, spots and filaments along
  it in two phases cross-faded (the usual flow-map method), each patch starting its cycle at its own time (by the
  big flows and the cells) so the fades never line up into a pulse; no jump offset, so a fade only blurs by part of
  a cell. Flow held still near the poles, where the map squeezes. Bright filaments are a contour of the big flows,
  faded out where thinner than a pixel. Up close (a map texel bigger than a pixel, or riding) the 256 px tiling
  `granules.png` fades in, read three ways on the sphere (no pole pinch) and bent by the churn; riding adds contrast.
  Every time rate is a whole number of cycles an hour, so Godot's hourly TIME rollover lands on the same frame.
  6 texture reads a pixel, +~0.1 MB GPU memory. Second pass (the coordinator, 2026-12-22: motion "too slight", every
  star "the same pattern", the red star "an obvious honeycomb"): the cycle is 6 s (was 9) and the map is carried
  `CARRY` 0.17 a cycle (was 0.05); the filaments' contour wanders (20 s), patches well up and fade on their own
  clocks (12 s), and faint arcs come and go at the rim (15 s). Each star has a `seed` (set in `Models.star` and for
  destinations' stars in `Wonders`) that turns and mirrors the shared map; how blue its `hot` colour is sets the
  look (red: big soft granules, few filaments, softer; blue: fine granules, bright filaments). The granules are
  soft bumps of random size and brightness on two grids, mixed by region, with smooth patches between (a Voronoi
  net read as honeycomb). Numbers Claude's. Corona and wide glow are billboard quads with the StandardMaterial the far points use; Main
  fades the wide glow out within 4-9 star radii of the camera (it washed a phone view warm). Why: one program per
  kind (planet, air, star) instead of one per planet, so the browser compiles three; colour in data and maps.
  Alternatives: a shader per planet or noise maths per pixel live (more programs, slower on phones), Blender models
  (no gain for spheres). Looks, kinds and numbers are Claude's picks. The old primitive planet/star code is gone
  from `models.gd` (it made no assets). Wrecks and blasts are still primitive placeholders. Lighting: planets skip the
  scene's warm ambient (`ambient_light_disabled`, own dim fill `night_fill` in their colours) and sit on layer 2,
  outside the ships' far light (`light_cull_mask = 1`): both turned pale ice tan and grey on the dark side you often
  see at docking. Rim and shell keep 30% on the dark side. Coasts are blended over a height band in the bake (`COAST`),
  not switched per texel (that showed as pixel steps up close).
- **Bodies shrink inside a system too** (the user, 2026-12-20: "the resizing aspect for within a solar system for the
  star and other planets, though to a smaller degree"; then "The shrink grow effect in the solar system should be
  stronger, the sun's shouldnt look so close and huge unless its a very close planet"; then "The stars need to get
  extremely big as you approach, so they need the strongest scaling fake"). On top of the whole-system shrink, each
  planet and star is drawn about its own true centre by the ship's distance to its surface; places do not move.
  Planets, smoothstep: true size within `body_near` (80; docking is within 70), `body_min` 0.45 beyond `body_far` (450).
  Stars, the steepest curve in the game (`Main.star_curve`): `star_min` + (`star_big` - `star_min`) x (1 - t)^`star_pow`,
  t from `star_near` (20) to `star_far` (420), measured to the TRUE surface so the curve never feeds on itself.
  Defaults 0.4 / 1.25 / 3 since the user's "they change size too noticeably" (2026-12-21; were 0.12 / 1.8 / 5, a
  15x swing, now about 3x; planets' `body_min` was 0.15): ~0.4 from far-side planets, ~0.56 from an inner planet's
  sun side. **Outposts shrink too, harder** (the user, 2026-12-22: "the space stations should not be big from far
  away"; before, they only followed their system's shrink, so a 158 m station stood bigger than its planet drawn at
  0.45): `Lanes._draw_outposts` scales each station and satellite about its own centre by the ship's distance to its
  rim: true size within `outpost_near` (120; docking is within 70 of the rim), `outpost_min` (0.15) beyond `outpost_far`
  (1200), growing by the same ratio for every unit flown between (so it reads as flying up to it, not inflating; at
  cruise, 40/s, a capital station goes from a speck to full size evenly over ~30 s), and a capital's station held
  under `outpost_cap` (0.5) x its planet's drawn radius far off, let go over `outpost_cap_from`-`outpost_cap_to`
  (500-1100). **Sizes are target radii** (the user, 2026-12-22: "the space stations also need to be smaller"):
  `Lanes.STATION_R` 15 (capital stations and waystations, 30 m across, a quarter of a planet's radius) and `SAT_R`
  (relay 1.0, survey 0.8, beacon 0.35 since the user's "The satellites and surverours etc need to be much smaller",
  2026-12-23; were 3 / 4 / 1.2: beside the Drifter riding an orbit, drawn ~7.8 long, the survey probe is ~1.6 across
  and 3.9 to its antenna tip, the relay 3.3 to its dish, the beacon a 4.3 m spindle; they never take FlightScale,
  since they always sit at orbit height, the ship's own orbit stage, so the proportion holds there and past the
  orbit, where the ship is drawn twice as long, they look half as big against it, as ships landing do; the
  highliners' mouth beacons keep 1.2, `Gates.MOUTH_BEACON`), each model scaled to fit when loaded
  (`_half_width`: half its widest of x or z), so a rebuilt model drops in at the right size. A capital station counts
  in its system's extent (`Main.sys_outer`: zones and true size reach past it) and near it (`_by_gate`), so its
  planet is whole beside it; inside a system's own extent that system is active even where zones overlap.
  Waystations keep 260 clear of any planet. **Satellites orbit** (the user, same day: "satellites should be orbiting
  the planets"): one round each non-moon planet, two round a capital, none where a moon comes within their orbits
  (`_sat_room`); on tilted circles (`_circle`) over the cloud tops past the orbit catch, so they never cross the
  ship's orbit, a turn every 80-150 s, passing behind the planet. Models `assets/models/satellites/` (Guild-made,
  their own shared `satellite.tres`, no house palette; the beacon's `Lamp` mesh blinks); the old `stations/sat_*.glb`
  are retired. Places, rims, docking and the push stay true. Gates keep the system
  curve (true size within 650, so the tube is whole long before its mouth). Numbers Claude's.
  **Planets sit clear of their stars** (same day: "planets are too close to their stars"): `Data.system_push(s)`
  moves every planet of a system out by the same amount, so the innermost planet's surface is `STAR_CLEAR_K` (1.25,
  = `star_big`) x the star's radius + `STAR_CLEAR` (170) from its centre; `system_reach` grows by the same. Rows keep
  their `orbit`; always place planets with `Data.planet_pos`. **A star catches the ship only on purpose** ("you can
  accidentally leave a planet and get sucked into its star"): its catch is `star_catch` (14) over its surface, only with
  the nose within `star_catch_aim` (35 degrees) of it, never within `star_catch_wait` (4 s) of leaving an orbit or
  within twice a planet's reach of that planet (`Main._star_catchable`). Measured leaving Zahra, Mercury, Halde, Tarn and
  Ochre from three sides with hands off: never caught, nose 110-170 degrees off the star. Ships stop at the drawn surface (`_star_stop` halves for where it meets the
  growing sphere); the fold drive drops out short of `star_big` x radius, the bot steers round it. Above ~2.3 the
  biggest sun (Simoom) would reach Siwa. The old 0.55 cap (`star_max`) is gone. Corona and glow scale with the star.
  `Main.planet_scale(i)` / `star_scale(s)` give the drawn size (markers use them). Numbers Claude's, on the dev panel
  ("planets ..." and "sun ..." sliders).
- **Orbit: flying over the whole planet** (the user, 2026-12-20: "Once you get into the orbit of the of a planet you
  should be able to fly around it", "And then you can leave the planet to return to the interstellar medium", then
  "The orbit movement doesnt work, you should be able to fly over all points north pole south pole etc."; that
  REPLACES Claude's first pick, an equator-only circle on the plane). Within `orbit_reach` (28, was 70; the user: "The
  transition zone to orbit is too far out") of a planet's surface the ship rides the planet as a sphere (`Ship.sphere`, `dir`, `up`; `Main._orbit`): the stick turns the nose
  about the planet's radius and the throttle carries it along the surface, so great circles reach the poles and the
  far side. The stick's up/down climbs and dives (`orbit_climb` 22/s, between `orbit_floor` (1.4 + 1.2 x hull size, level
  flight, so lower than `ship_pad`) and `orbit_reach`), the height is held when let go; on arrival and after undocking
  it settles `orbit_alt` (1.2 x hull size) over the cloud tops, ~3.5-4 over the ground (the user: "You orbit too far off
  the planet you cant even see it behind the ui"; it was ~13). Entering and leaving are one swoop played either way (the user: "The transition to orbit needs to be way faster",
  then "The orbit entrance needs to be just like the exit", then "the ship needs a smooth flydown animarion it feels too
  abrupt and changes the camera angle too much"): `_orbit_t` runs 0..1 over `orbit_transit_time` (1.7 s, dev
  panel "orbit flydown time") on a smoothstep (`orbit_ease`), and that one value sets the height (from where the orbit
  caught the ship to the held height and back), the latitude (in: a soft drift up over the body's northern face,
  `orbit_entry_lat` 30 degrees; out: scaled down to 0 with the ease), the ship's and camera's up (world up to the
  radius) and the camera's move to its orbit frame. **The swoops are blends, not takeovers** (the user, 2026-12-21:
  "You shouldn't lose control of the ship when transitioning from orbit"): the stick turns the ship, the throttle sets
  its speed, guns fire and the stick's up/down climbs the whole way; height and latitude are pulls and drifts layered
  on that (`Main._orbit` / `_leave_step`), and nothing steers for the player. Measured at 390x844, steering hard both
  ways and changing throttle mid-swoop: the nose turns at the full turn rate at once, no position jumps, at most ~2.5
  degrees of camera turn a frame (the up turning plus the player's own steering). The nose is kept level in the ship's turning frame (`_along(dir, up)`),
  so ship, nose and camera tilt together by only as much as the up turns; the flydown starts exactly where the ship is.
  Why a drift north (Claude's pick): the ship arrives on the plane at the equator, where "down" to the planet is
  sideways, so settling there turned the view a quarter turn; drifting up over the top turns it less. In orbit, the camera sits close to the cruise camera's place with that up
  (`orbit_cam_back` 16, `orbit_cam_up` 15, `orbit_cam_pitch` 30 degrees, vs cruise ~17 / ~22 / 33; landscape 1.3x back,
  0.6x up, 10 degrees less), so arriving barely moves the view; the horizon sits about mid-screen. All four (and the
  catch distance and arrival latitude) are on the dev panel.
  **Suns can be orbited too** (the user: "you should be able to orbit suns"): bodies are numbered planets first, then
  stars (`orbit_body`, `body_pos`, `body_radius`, `body_reach`; `orbit_planet` / `orbit_star` split it). A star's
  surface for orbiting is `star_ride_radius` (where its growing drawn surface meets the ship, `_star_stop(s, 0)`), and
  while ridden the star is drawn held at that size (blended in by the flydown), so it is a fixed sphere; its catch is
  `star_catch` and only on purpose (above). `_push_out` keeps the ship `orbit_floor` over it; there is no heat damage, so nothing
  burns. Over a sun: no dock or trade (docking is planets only), no clouds or air, pirates break off as over planets,
  leaving as from a planet. The star shader's `close` uniform (set by Main while riding) dims the face and
  adds a finer grain, and the corona drops to 15%, so the view below the ship doesn't white out.
  This follows the usual spherical-gravity setup (local up = from the centre, the body's basis rebuilt from up and a
  forward kept along the surface each frame, no Euler angles, so nothing locks at the poles). Leaving: the rocket
  button, or climbing out past the top: the swoop out, ending on the plane, heading away from the body (the user, 2026-12-21: "when you leave planets it should point you flying away from
  the planet not towards it"): `_leave_step` eases the nose (rate 5/s) toward outward from the body, blended 30% with
  the old heading when that was outward too, and turned off any line into the planet's star; the stick still turns
  the ship on top of it; the throttle goes to cruise (0.9) when the leave starts and again at the exit; `_just_left` keeps that orbit from catching the ship again until it is out of reach; then ordinary flight (pirates, markers, chart, fold all on the
  plane again). Docking works from anywhere over the planet (the ship waits there; undocking resumes from there).
  While over a planet: pirates break off (it is safe space, Claude's pick), encounters wait (as before), and pressing the fold
  drive swoops out first (~0.9 s) and then folds, as one action (`FoldDrive.waiting`; the user's "no rules"). The bot stays on the plane. `_push_out` leaves the ship's y alone while
  `ship.sphere`. Numbers Claude's (dev panel "orbit ..." sliders).
- **The ship's size runs on one curve from the ground to space** (the user, 2026-12-22: "you should get smaller
  when you go into orbit mode", then "a leaving the planet animation where the ships grow from tiny size, and a
  atmosphere entry one where they get small and land"): `FlightScale.k(stage)` (`scripts/flight_scale.gd`; stage 0
  on the ground, 1 riding an orbit, 2 open space), `surface_k` 0.06 and `orbit_k` 0.5, shared with other ships
  (the carrier agent's). `Main.flight_stage()` maps the flydown (planets and suns) and landing onto it; the camera
  keeps its distance, so the ship is smaller on screen. Docking from orbit plays the drop (`_start_land`,
  `_land_step`, `land_time` 2 s, a tap skips): straight down to 0.25 over the ground, nose over, shrinking, with air
  a heat glow round it and a heat trail streaming up (Fx glow sprite and `comet_tail` plume: no new shader), on an
  airless world a dust puff, on a gas giant (no ground) it fades into the cloud tops (`_land_fade`). Undocking
  after a landing plays the lift-off backwards with the engines bright. **The ship rolls over with the view** (the
  user, 2026-12-23: "your ship should flip upside down as well in time with the rotating planet (or rather the camera
  should rotate with the ship)"): over the landing's first half (`Main.land_roll`, `LAND_ROLL_FROM` 0.06,
  `LAND_ROLL_LEN` 0.5) PortView turns the camera and the ship's model half round about the line from the camera
  through the ship, so the ship stays put on screen while the planet wheels from below to overhead; then the drop
  (`LAND_DOWN_FROM` 0.4 on): the camera rides with the ship (where the chase camera had it, in the ship's frame), so
  it shrinks in place toward the ground, and settles into the docked view over the last half of the drop. **The drop
  ends at the middle of the ground overhead** (the coordinator, 2026-12-23: it drifted off to the side and was lost):
  `PortView.land_target` gives the crest point at the top middle of the docked view, and `Main._land_step` slerps the
  ship's up from where the drop began (`_land_from`) to it (`_land_to`) over the drop, carrying its heading along, so
  it comes down on a gentle curve and stays near the middle of the screen; the cards rise from there. The docked
  view's spot is fixed from the drop's start (`PortView._pose_up`) until the lift-off ends. The
  lift-off is the same backwards. `tools/port_view_shots.gd --ease --film=1` films both (no cuts at Zahra and
  Glacis; at most 9 degrees a frame of roll). The bot docks straight away. Dev sliders
  "ship size in orbit", "ship size landed", "landing time". Numbers Claude's.
- **Decision: prominences and flares are one shared ribbon mesh moved by one shader** (the user, 2026-12-22: "stars
  need flares and arcs"). `scripts/fx/prominences.gd` (`Prominences`, a MeshInstance3D hung on each star's root by
  `Models.star`, so it scales and hides with the star and only the active system's is drawn): one static ArrayMesh
  shared by every star, 5 big loop slots, 6 small ones that crowd round a big one and 3 flare slots, each a loose sheet
  of 10 thin strands (strand 0 a faint soft glow), 40 segments; `shaders/prominence.gdshader` (the one new program;
  unshaded, alpha blend, no depth write) moves it all: each slot picks feet, span, height (the user, 2026-12-23: "The solar flares arcs are too big
  and need to match star color": big loops 12-18% of the radius on narrow feet, small ones 4-8%, a flare at most 25%,
  tapering to nothing; more small than big), lean and twist per cycle from the star's `seed`, rises, sways, then
  sinks back or blows out (bends aside, spreads, the top breaks first), and comes up elsewhere. Strands are soft to
  nothing across, fade where a ribbon is seen end on, are brightest at the feet and broken over the top; a painted
  strip (`assets/stars/prominence.png`, baked by `tools/bake_prominence.gd`) runs down the legs. **Most loops come up
  at the edge as seen**: the node notes the camera's place when it moves far round the star or much nearer (arrival,
  riding it) and loops that begin after that stand just past that edge with their feet along it, so they show
  against space and from orbit on the horizon; loops already up keep their places (`view`, `view_old`, `view_at`),
  so nothing jumps. That needs a clock the script can read, so the node feeds `clock` each frame (wrapping hourly;
  every rate is a whole number of times an hour). By kind (`Prominences.tune`): red stars more loops and frequent
  hard flares, giants wider, slower loops, blue-white fewer, thinner ones. **Loops are the star's own colour** (the
  same ask; this replaced loop colours by kind, an electric blue to violet on blue stars): the star's `hot` a touch
  toward its `cool`, and its `cool` a little deeper, so a red star's are red-orange, a yellow one's gold, a blue one's
  pale blue-white; the corona and wide glow already share that colour. A faint dark veil behind each big loop thins
  the corona where it stands (`veil`). `tools/prominence_shots.gd` takes a red, a yellow, a blue star and a giant
  from a normal flying distance and riding each. Arches vary: lean, uneven legs, now and then a sagging top. Riding a sun, new loops come up past the
  horizon so only their arches rise into view. Over the bright face a loop is a thin faint darker filament. Faded within `near_fade` (40) or half the
  star's drawn radius of the camera, kept low when standing right by the camera (riding the sun), and faded while
  the star is under ~4% of the screen. The hash is sine-free (the sine one put neighbouring slots in clumps).
  `PROJECTION_MATRIX[1][1]` is negative here: the shader uses its abs (GOTCHAS). Cost: ~11k vertices, one draw, one
  uniform a frame; frame time at 390x844 on the desktop within noise of without (+-1 ms). Alternatives: particles
  (not in Compatibility), a rim effect in the star shader (what it had: faint, flat). Looks and numbers Claude's.
- **Decision: clouds are a floating layer** (the user, 2026-12-20: "the atmosphere needs to be a physical floating
  layer kinda like the storms on our earth in the travel planner project", i.e. Atlas). Each planet with clouds gets
  two thin shells hugging its surface, the deck at `Models.CLOUD_LOW` (0.025 of the radius) and thinner tops at
  `CLOUD_HIGH` (0.04) (the user: "the cloud layers are also too high"; they were 0.11 and 0.145), children of the turning Body, drawn by ONE shared `shaders/clouds.gdshader` (blend, no depth write,
  both sides so you see the underside when diving, unshaded with its own day/night from the star). Cover is the
  planet's baked `_clouds.png` drifting in two copies (as the ground used to draw it); storms are Atlas's hurricanes
  baked once into `assets/planets/storm.png` (two arms round a clear eye, `bake_planets.gd --only=storm`) and laid
  over the sphere by each planet's `storms` list in its look ([lat, lon, size] degrees, up to 4): they turn
  (anticlockwise north, clockwise south), drift west and sweep the sky round them clear. Colour per planet from
  `cloud_col` (white swirls on Nefta, tan dust on Zahra, ash on Tamar). The ground now draws only the clouds'
  shadows (`planet.gdshader`, the same drift, slightly offset). Up close they stay soft: a shared 256 px tiling wisp texture
  (`assets/planets/cloud_detail.png`, read at two sizes, flat from above near the poles where the map pinches) frays
  the edges and breaks the bodies into puffs, edges fade over `softness`, and deep bodies are shaded brighter than
  thin wisps. Cloud maps are greyscale with no alpha, so the lossy-alpha trap does not apply; the old hard look came
  from 512 px maps cut with a narrow threshold. Clouds fade within ~14 of the camera so flying
  through doesn't blur the view. Why: the user's ask; baked shapes + a few texture reads keep it cheap on phones,
  where Atlas works its storms out per pixel with noise. Cost: a 4th shared shader program (a transparent layer
  can't share the opaque planet's or the additive air's render modes) and 2 transparent spheres per cloudy planet.
  Alternatives: clouds painted on the ground map (flat, what it replaced), raymarched volumes (too slow for phones).
  Look and numbers Claude's. Desert dust swirls are weather on the planet, not the "dust storms" encounter the user
  had removed.
- **Decision: world maps v2, baked from a planet model, not noise** (the user, 2026-12-21: "Too many of the planets
  have this very obvious noise pattern ... different regions of the planets ... ice on the poles, large oceans,
  desert, lush rocky etc. the jupiter like planets need more complex in the layering too, and we need more ringed
  planets and some ice giants like uranus and neptune, and moons should be based on moons throughout our solar
  system"). `tools/bake_worlds.gd` bakes only looks with a `gen` table (`-s ... -- --only=A,B`, then `--import`);
  the rest still come from `bake_planets.gd`. Before overwriting, it copies the old map to
  `assets/planets/retired_v1/` (`.gdignore`d: retired, not deleted). Method, after the usual procedural-planet
  practice:
  - warped Voronoi plates, continental or oceanic, with mountain belts where plates meet, rifts where they part;
  - domain-warped fbm on top;
  - sea level by area share;
  - temperature (latitude, height) and moisture (distance to the sea) pick the biome colour.
  Per type:
  - **terra:** shelves, lush, dry and polar belts.
  - **ice:** blue ice fields and dark leads.
  - **lava:** dark crust, glowing rifts, lava seas and volcanoes.
  - **desert:** dune seas, gravel plains, massifs, canyons and salt pans. The dunes are seamless waves wrapped round
    the longitude; a sharp slip face drew wood-grain lines, so they are soft.
  - **giant:** many uneven bands with turbulent wavy edges, festoons, ovals of set sizes and colours, polar regions
    and a hood.
  - **moon** (after NASA pictures): lineae arcs and chaos (Europa), tiger stripes (Enceladus), grooves, maria and
    rayed craters.
  Worlds with weather also get a new `_clouds.png` laid out by circulation: an equatorial band, clear subtropics,
  storm tracks with comma cyclones and polar haze. A `ring` table bakes `<key>_ring.png` (512x4), used by
  `Models.planet` through the row's `ring_tex`.
  Giants no longer get a cloud shell (`clouds` 0): their bands and ovals are the map.
  Second pass (2026-12-22): every rocky world gets gentle baked relief shading (`_hill`, light from the north-west as
  on relief maps; `relief`, `crags` and `fine` in `gen`). Further additions:
  - Lava seas are a cooled crust torn into warped plates (cellular noise), bright only in broken cracks and at
    shores, graded through `_heat_col` (white-yellow, orange, deep red, crust). Black volcano flanks with narrow
    flows. A regular Voronoi net read as honeycomb, which the user dislikes.
  - Giants get curls rolling along band edges, thin bands inside wide ones, extra `hues`, `pearls` (small white
    ovals) and turbulent wakes behind big ovals.
  - Ice seas follow a smoothed height, with pressure ridges and glacier tongues.
  - Dunes have lit windward slopes, short slip faces and crests broken into fields.
  - Moons can have fractures in their own colour. Grooves drew a wormy "brain" pattern on Sleet, so it has none.
  The shared planet shader's sun glint is smaller and sharper (power 260, was 90).
  **Map resolution** stays 1024x512. 2048x1024 would cost about +8.4 MB of GPU memory for each world in the loaded
  system (RGBA8 with mipmaps, 11.2 MB against 2.8 MB), so 40-50 MB for a busy system. The download would grow by
  roughly 3-4x per map, about +10-15 MB for all 68. Not done.
  Same resolutions and import settings, so memory is unchanged; the maps compress smaller (the eight samples:
  0.94 -> 0.58 MB as WebP). Samples so far: Nefta, Kesh, Ochre, Tamar, Dakhla, Pale (a new ringed ice giant),
  Europa, Sleet.
  **Real maps for Sol** (the user, 2026-12-22: "Yes the planet style looks good and download the maps"): Mercury,
  Venus, Earth, Mars, Jupiter, the Moon, Io, Europa, Ganymede, Callisto and Titan are baked from NASA/USGS global maps
  (gen type `real`). The originals are kept in `art/nasa_maps/` (not exported: `art/` has a `.gdignore`), with
  `SOURCES.md` listing each file's source, layer and credit. Terms: NASA content is not under copyright in the US
  (credit NASA, no logos, no implied endorsement); USGS data is public domain (credit "U.S. Geological Survey").
  Credit line: "Planet maps: NASA, USGS Astrogeology, NASA Earth Observatory (Blue Marble), NASA SVS CGI Moon Kit."
  The maps run -180..180 with north up and are resampled straight across. Earth was checked on the sphere and is not
  mirrored. Fixes while baking:
  - Mercury: detail patched from the grey map, ragged edges trimmed.
  - The mosaics: polar gaps filled, tile brightness evened.
  - Grey maps tinted by brightness: Europa cream with rust lineae, Titan orange.
  - Europa: contrast evened between tiles, softened, poles painted by the moon generator.
  - Venus calmed, the Moon's contrast lifted, Jupiter's red spot boosted.
  - Touch-up (2026-12-22, the coordinator's review): Mars, Mercury and Callisto brighter with more contrast (Mars no
    longer warmed: that made it a flat brown ball). Venus and Titan get smooth overcast decks, not the circulation
    clouds: gen `deck` ("venus": soft sideways-V streaks; "titan": nearly even, thinner to the north), and the look's
    `cloud_grain` (clouds shader `grain`, 0..1, default 1) turns down the shared wisp texture that speckled them.
  - Rings are alpha-blended (unshaded StandardMaterial, `TRANSPARENCY_ALPHA`), not added: added light washed the
    ring's front over the globe as if the planet were see-through. Ring maps are LA8, density in alpha, imported
    with mipmaps and drawn with anisotropic filtering; the ring colour is the look's `dot`, dimmed (unshaded beside a
    lit globe, full brightness glared). No hairline gaps: they broke into dotted lines at a distance. Saturn's ring
    is its own kind (`"saturn"`: faint C ring, dense B ring, one wide Cassini Division, A ring with a soft dip);
    other broad rings' gaps are ~3% wide and soft, narrow ringlets at least ~2%.
  - The cloud shells drop their far side (back faces) when the camera is outside them: drawn without depth, the
    unlit underside showed as a thin dark arc past the planet's limb (Venus and Titan showed it most).
  Saturn, Uranus and Neptune have no usable map and are painted as giants.
  **Plate edges are smooth** (2026-12-23, the coordinator, after Corvel showed stair-stepped cliffs and dotted lines
  on the title, where its map is ~13 px a texel): every term of `_plate_heights` is continuous where the nearest
  plates swap (the shelf height is a soft mean of all plates by nearness, ridges, trenches and rifts use `_soft_exp`
  and fade where three plates meet, the hills' land or sea strength blends across the edge) and the edges get a
  second, finer warp, so they no longer run dead straight. The 39 plate worlds (terra, ice, lava, desert) were
  rebaked; their maps before are in `assets/planets/retired_v2/` (.gdignore'd).
  **Mosaic moons** (same day): the real maps' evening blurs (`eq`, `eq_con`, `soften`, Mercury's hue) go through
  `_wrap_blur`, which wraps round the longitude (`Image.resize` clamps at the edges, so every evened map had a seam
  down the 0 meridian). Mirrored polar fill pinched into pinwheels on the sphere, so Callisto, Titan, Tolt, Gorse and
  Mercury get caps painted by the moon generator like Europa's (`poles_gen`; new: `fine`/`fine_f` speckle at a few
  texels, `spread` matching the cap's brightness spread to the map's, `poles_side` for one pole only) and finer
  evening (`eq_grid` 96). Europa, Sennet and Ganymede were rebaked for the meridian fix; old maps in `retired_v2/`.
  Left: soft steps where source tiles of different sharpness meet (Callisto, Gorse, Titan's coverage outlines).
  `--res=2048 --outdir=<dir> --suffix=_2k` writes copies at another size elsewhere (used for the Guild Archive video).
  All 68 worlds have a `gen` table since 2026-12-22.
  Method, looks and numbers are Claude's picks.
- **Known, not fixed: the hourly TIME rollover.** `clouds.gdshader` and the planet's cloud shadows drift by Godot's
  `TIME`, which wraps every 3600 s (`rendering/limits/time/time_rollover_secs`), so cloud cover and storms jump once
  an hour. Left as is (the coordinator's call, 2026-12-22). The fix would be a drift uniform fed from script.
- Ennedi's surface map is the one exception to lossy WebP planet maps: its thin teal glass edges against orange rock
  are a colour change, and lossy WebP keeps colour at half resolution, so they came out in 2x2 blocks. It was
  lossless (0.77 MB in the pck); since 2026-12-23 it is Basis Universal (UASTC, RDO 3: 0.46 MB, edges kept, 0.7 MB of
  GPU memory instead of 2.8). If Nefta or Siwa coasts look blocky up close, do the same.
- **Decision: planet maps by drawn size** (the coordinator, 2026-12-23: "a small version for the far bodies of the
  active system, the full map only for the one or two you're near, eased in before it's noticeable", no lower
  resolution up close). Every map is drawn at 256x128, 512x256 or its full 1024x512. The two smaller sizes are
  read out of the full map's own imported file (`Models.tier_tex`): a lossy map's .ctex keeps each mip level as its
  own WebP, so a smaller size is those levels decoded into an ImageTexture, the same pixels (1-3 ms on the desktop;
  Basis maps, i.e. Ennedi, load whole). Copies in the pck (`assets/planets/small/`, `mid/`, `tools/bake_small_maps.gd`)
  cost 6.5 MB of download and are retired (.gdignore'd). A body draws the
  smallest that gives at least a texel a pixel across its disc (a map W wide gives W / pi texels across: small to
  81 px, mid to 163); `Main._map_detail` steps up from 0.8 of that (`detail_up`; mid decoded on the spot, one body a
  frame; full loaded in the background) and steps down under 0.55 (`detail_down`). At the switch the bigger
  map's mip level is the smaller map's size, so nothing changes on screen. Scenery moons stay small. Near Earth at
  390x844: Earth and Saturn full, Jupiter and the Moon mid, the rest small: planet maps 26 MB -> 6 MB of GPU memory.
  Best practice: mipmaps plus loading only the levels in use (texture streaming); Godot 4 has none built in.
  Alternatives: Basis on the full maps (tested on Earth, Nefta, Jupiter, Ennedi: no blocks, colour edges sharper
  than WebP, the sea mask off by up to 100/255 at a few coast pixels; but ~440 KB a map against ~100-200 KB WebP, so
  ~+35 MB in the pck, which the page keeps in its JS heap, to save ~5 MB of GPU memory with the sizes above: not
  done, except Ennedi), one 512 cut for all (lower up close: refused). Numbers Claude's.
- **Mesh buffers** (2026-12-23, the coordinator's "what's in the 57 MB"): every planet, cloud shell, air shell,
  scenery moon and star disc draws one shared sphere of radius 1 per detail (`Models.unit_sphere(segments, rings)`),
  scaled per instance; each had its own SphereMesh, and all 230 bodies are built at start (~16 MB of GPU buffers).
  Children of a Body are in its units (1 = the radius); the air shader's `inner` / `outer` are in the shell's units.
  Never change a shared sphere's segments (the title gives its world a finer shared one per instance). Every glb
  imports with `meshes/create_shadow_meshes=false`: nothing in the game casts shadows (no light has them on), and
  the copies were ~2 MB; set it in a new glb's `.import`. Near Earth at 390x844 the buffer monitor went 45 -> 27 MB:
  ~6 MB is the engine's own, ~5 MB the galaxy's star instances (79,430 x 64 bytes), ~6 MB every mesh in the tree.
  The rest was the 2D renderer: Compatibility keeps canvas instance buffers of `item_buffer_size` x 128 bytes (2 MB
  at the default 16384) and adds one for each canvas pass that runs over, kept for good; with this many viewports
  and layers the web build held 17 (34 MB). `rendering/gl_compatibility/item_buffer_size` is 2048 (256 KB each):
  desktop buffers 27 -> 16 MB, the panel stills unchanged. Planet maps nothing draws (giants' cloud maps, Scald) are
  retired in `assets/planets/retired_v1/unused/`.
- **Decision: fonts are MSDF** (2026-12-23, the memory pass after release 4; Claude's pick under the coordinator's
  "bring the peak back without anything looking worse"). Rajdhani and the display face import with
  `multichannel_signed_distance_field=true`: one glyph set per face (48 px fields, ~1 MB each) draws every size on
  every screen. Before, Godot kept a glyph atlas per size and per oversampled size (the canvas is scaled to the
  screen, so a 3x phone rasterises every size 1.6x larger), on the GPU and as images in the heap: 61 sizes after one
  landing, 12.5 MB of glyph images at 1x, ~20 MB of GPU memory at 2x, and it grew with every new size and every turn
  of the phone. Same canvas program (MSDF is a flag in it); the embolden on the display face still applies; the panel
  stills and their smallest text (390x844) look the same. Best practice for UI text drawn at many scales. Not for
  variable fonts with overlapping contours (GOTCHAS). A new face: set the same in its `.import`.
  Same pass: the title's name art is loaded only while the title shows (`TitleView`, 5.2 MB held all run before),
  `Skins.forget` / `Kit.forget` drop other skins' kit art when the port pages are freed, and `HoloStage` renders at a
  whole fraction of its UI units nearest the pixels (a stretched SubViewportContainer is sized in UI units, 720
  across: at 1x the goods view was 752x1024 for ~406x553 pixels). Web debug build, 390x638, title, dock, chart,
  flight to Earth, Zahra and home, every port page, turned sideways and back while docked: GPU after the landings
  ~99-117 -> ~84-94 MB, the highest 112-123 -> 103, the game heap 253 -> 238 MB, Godot's own count 207 -> 184 MB.
- **The ships in play are the fleet** (2026-12-20; the user: "The 9 are much better looking, lets add them, the player
  ship should be the top left", then "Actually we dont need the ornithopter though"). The player starts in
  `dune_ship` (00, top left of the sheet grid); every hull is a row of `Data.HULLS` (name, model, size, base stats,
  price); pirates fly `harkonnen` (`Data.PIRATE_MODEL`); passing traders one of `Data.TRADER_MODELS` at random. All
  loaded by `Models.fleet(name)`; `Main.refit_ship()` swaps the model after a hull is bought. The chase camera and the
  player's hit distance grow with the hull's size (`Main.ship_size()`). The ornithopter's glb is out of the game, in
  `art/ship/fleet/ornithopter_scout/`. The extracted ship textures import as Lossy (WebP 0.8): lossless made the pck
  28 MB, lossy 7.7 MB. Re-set that in a new texture's `.import` when a ship is added. Names shown in the game are
  original (Drifter, Mantle...): never a film or book name such as the sheet file names use.
- **The ships you fly are carriers** (the user, 2026-12-21: "The ship(s) we fly should be large carriers, keep the
  models but we need concepts for smaller fighters that some ships can launch like the barge"). `Models.hull_ship`
  draws every hull `Data.CARRIER_SCALE` (2.5, Claude's pick) times its model, scaling the root so the engine glow
  grows with it; pirates, traders, lane ships and fighters stay at model size. 2.5 because a Barge is then 35 m
  against an 8 m pirate, and more would dwarf the planets it orbits (radius 48-72). `Main.ship_size()` now includes
  the scale (Drifter 2.5, Barge 5.83), so everything sized by it grew: stop pads, orbit floor and arrival height,
  fold flashes, the chase camera (`k = 0.88 x ship_size^0.75`, look-ahead times k). `Main.ship_beam()` is the
  hull's cross-section radius as drawn (gates' wall pad); `Main.ship_half()` its half width, height and length as
  drawn, from the model's box, for what sits at the bow, keel or sides (gun muzzles, the fighter bay and places, the
  console clearance, the orbit floor, so the standing Barge's keel stays 3 m over the ground); `Main.reach_k()` (sqrt of ship_size) is for gentler
  reaches (trader hails). Heavier: turn, acceleration and bank fall with size (`refit_ship`). Pirates keep a gap of
  12 + 3 x ship_size from the carrier's centre, break off within 1.8 gaps and fire from up to 3 gaps; a shot hits
  the carrier inside its model's box grown by a metre, turned with the hull (`hits_ship`). Gates are scale 7 (traffic agent) for the room.
  **The chase camera keeps the ship above the console and lags a little** (the user, 2026-12-21, on an iPhone: "the
  ui covers the ship", "the camera should lag a bit behind movements"): `Main._clear_console` projects the hull's
  bow, stern and keel each frame and, if any is drawn lower than 3.5% of the screen above `hud.console.top()`, pitches
  the camera down just enough (any screen, any hull, orbit included; no change when already clear).
  `Main._lagged_forward` eases the heading the camera follows over `cam_lag` (0.3 s, dev slider "camera lag"; the
  position's ease rate is 1.2 / cam_lag, 4 a second as before), frame-rate free; the orbit frame blends the lag
  out, and snaps take the ship's heading at once. Numbers Claude's picks.
  **Cruise pitch** (the user, 2026-12-23: "The camera needs to be a tad more top down as well"): `Main.cam_pitch`
  (33 degrees, sideways 10 less; dev slider "camera pitch"; it was ~23.4) is the one number. The camera keeps its
  distance from the ship (`CAM_DIST` 27.6 / 24.2 sideways, times k) and the ship its place on screen (`cam_below`
  3 degrees under the view's centre upright, about half way down a phone, so the hand towed behind hangs below it
  to the console (the coordinator, after the user's "Your hand should be towed in a line behind you"; it was 20.1,
  ~62% down; dev slider "ship below centre"), `CAM_BELOW_WIDE` 11 sideways), so raising the pitch raises and tilts the camera and only the angle
  changes; the look point is where the view's centre meets the plane. Gates still lower it (`gates.cam_up`).
  `tools/cam_shots.gd` (`--pitch=23.4` the old view) takes stills in open space, by a lane, at a planet and folding.
  **The dash** (the user, 2026-12-23: "Lets add a dash / dodge as well, by swiping"): `scripts/dash.gd` (`Dash`,
  `Main.dash`; hooks: `dash.step` after `Ship.step` and before `_sweep`, `dash.lean()` rolls the camera, `stop()` in
  `_clear_space`). A flick on the open view above the console (`SWIPE` 8% of the short side within `SWIPE_TIME` 0.16 s;
  its own touch tracking in `_input`, never handled, so the stick and taps keep theirs): left/right a dodge with a barrel
  roll, up ahead, down brakes and slips back; screen directions as seen, diagonals blend. Keys: double tap or Shift
  with a steering key; a real mouse swipe (emulated mouse ignored). A displacement eased over `TIME` 0.35 s (1.3x for
  the Barge), ~2.6 widths across (1.8 for big hulls), laid over the ship's own move, so speed and heading are kept;
  the sweep walks it, so it never enters a solid. `COOLDOWN` 1.5 s a charge, 2 charges for hulls up to size 3; the
  engines dim while none is left and flash back. Not in orbit, landing, leaving, by a tube, folding or docked; no spice.
  `dodging` (10-65% of the dash) and `dir` for shots, grabs and the tow (acd1e's). A one-time swipe mark over the ship
  the first fight (`user://settings.cfg` dash/hinted). Looks: Fx flash and glow on the far side, a fading streak plume.
  `tools/dash_check.gd` (fake fingers with the stick held, taps, slow drags, stick flicks, charges, keys, folding, a
  planet edge; `--clip`): fails 0 at 390x844, 360x640, 844x390; a dodge 23.24 across at 15, 30 and 60 fps.
  Numbers Claude's.
- **House designs as your hull** (the user, 2026-12-23: "You should also be able ro use your planers ship as an option,
  ans unlock it if you win with jt"; the rows are afd3's, `"class": "house"`, `"model": "house:<model>"`):
  `Models.hull_ship(h)` loads the house glb and scales its own children by `Models.hull_fit(h)` (the row's `size` over
  the model's largest dimension, measured once), so Main's box, muzzles, bay, orbit floor, console clearance, the
  tow's start, the shield ring and the gates' ghost read it like any hull; `Models.hull_engine(h)` is every caller's
  engine row for the player's hull (the house's nozzles from `Data.HOUSE_SHIPS`, fitted, in `Models.PLAYER_ENGINE`
  pale cyan-white). Your ship is never tinted and has no banner light, so a side's patrol (tinted, banner, the side's
  engines) is told from you at a glance. In play their maps stay at the traffic's 512; in the viewer `Models.full_maps` reads
  the 1024 colour maps copied to `assets/models/houses/full/` (a39bb's yes, 2026-12-23: ~5.6 MB GPU for the one hull
  shown, freed with it; ~2.7 MB more download for all 13; colour only, normal and glow maps stay capped). `tools/house_hull_check.gd` (fit, drawn size, nozzles on the stern, stills
  beside a patrol of the same house and in the viewer; fails 0). Fit, colour and check Claude's.
- **House ships** (bb634a2): one model per approved v2 house sheet, flown by that house's patrols and escorts; glbs in
  `assets/models/houses/`, the house-to-model table `Data.HOUSE_SHIPS` (others fall back to `NAVY_FALLBACK`), loaded
  by `Models.house_ship(name)`; pipeline settings in `tools/house_ships.py`. All 13 houses have one: the seven v2
  sheets, Ossuren, Rusk, Astrel and Corith from v3 and Aurelline and Verdane from v4. Row options: `lay_flat`
  (Ossuren's crescent, horns first), `mirror` (Aurelline: the drawn wing kept and mirrored), `match` (Rusk: the hazy far
  copy's colours matched to the cut-off near one), and Astrel's rings and Corith's ring of towers are built AND painted by
  `tools/build_house_scripted.py` (gaps open; textures painted on their own UVs from baked place, normal and part id:
  marble blocks, gold-edged black bands, bronze clamps, a blue sphere with violet lit seams, no painted light, plus a
  faint even fill in the glow map so they read pale in the game's warm light). Don't run build_fighter on those two:
  its projection smeared them (their `scripted`/`core` rows are only that old path's).
  Textures capped from the start in each `.import` (colour 512, normal and glow 256, lossy 0.8).
- **Fighters** (`scripts/wing.gd`, `Main.wing`): hulls with a `bay` in `Data.HULLS` (Mantle 3, Regent 4, Barge 6;
  Claude's picks) launch them from the console's Launch key (right housing, top middle, a delta-fighter symbol; L
  on keys). They drop out under the carrier one by one, take places either side, go for pirates within 280 of the
  carrier, and fly home and dock when recalled or 2 s after the fight ends; a fold, dock or tow puts them straight
  back aboard. Pirates shoot a fighter that is nearer them than the carrier; one shot down is lost (`RunState.wing`)
  and replaced on docking at `Data.FIGHTER.cost` each (`RunState.restock`, a gold toast). One steering rule for
  every mode (velocity turned toward a wanted one at a set rate), Main's ordinary bullets, at most six: cheap on
  phones. Models (26c4ed5): `assets/models/fighters/<kind>.glb` (interceptor, bomber, drone, scout; real size,
  nose -Z), loaded by `Models.fighter(kind)`; each kind's size and engine row in `Data.FIGHTER_KINDS`, each carrier's
  mix by hull name in `Data.WINGS` (`Data.wing_kind(h, slot)`). Stats (speed, hp, guns) are still shared in
  `Data.FIGHTER`. No bay upgrade yet (it would need a port tab).
- **Ships rebuilt with moving parts** (the user, 2026-12-23: "Can you make the ship models way better, with moving
  parts", then of the Drifter "The paint looks fine do the other ships now"). Each has a build script (corners read off
  its sheet, `--look <dir>` for pictures in the sheet's views), a bake script (paint, exports) and a row in
  `ShipRig.HULLS` (`scripts/ship_rig.gd`: its header is the table's format: parts, moves, channels). Shared: `tools/ship_parts.py`,
  `tools/ship_bake.py`, `tools/ship_compare.py`, then `sh tools/ship_import.sh <name>`. Two files a ship: `<name>.glb` in parts
  (`Models.fleet_parts`: your hull, the viewers) and `<name>_far.glb`, one mesh, one draw, wearing `<name>.tres` with the same
  maps (`Models.fleet`: traffic, derelicts, pirates about). `Data` keeps the old model names as keys. The old glbs stay on
  disk, retired, out of the export; `-- --old-ships` flies them. `tools/rig_shots.gd --hull=Name` takes stills and clips;
  `tools/ship_winding.py` the inside-out check for any of the .blends (every loose body closed, wound one way, volume
  positive; `drifter_winding.py`'s rays give false alarms where bodies touch). Hit box, muzzles and camera are measured on the
  closed ship. Code-driven pivots instead of clips, because it all answers the player live (Claude's pick).
  - **Drifter** (`drifter`, sheet 00; 6,306 triangles, 21 parts; before `dune_ship.glb`): its own older scripts
    `tools/build_drifter.py`, `bake_drifter.py`, `drifter_far.py`; sources `art/ship/fleet/dune_ship/v5/`. Fins and
    engine mouths steer, the side hulls part with lit louvres in a fold, fins snap in a dash, belly doors and three legs land it.
    The sheet's top and side views disagree by up to 30 px (chevron, aft corner): the model takes the middle.
  - **Lancer** (`lancer`, sheet 04; 8,650 triangles, 24 parts): sources `art/ship/fleet/twin_hull_gunship/v2/`. Moves as the
    Drifter's, and: the side hulls slide out along lit beams in a fold, the rotary guns come out of their wells and spin
    while you fire (channel `fire`), the light guns kick (`recoil`), four legs. The top view draws it 10% wider than the
    front: the model keeps the front's width (the old model's).
  - **The pirates' ship** (`raider`, sheet 05, key `harkonnen`; 9,228 triangles, 16 parts): sources
    `art/ship/fleet/harkonnen/v2/`. Pirates about are the one-mesh version; `ShipRig.arm` (called by `Main._step_pirates`; row
    flag `fight`) changes one to its parts when it joins a fight, loaded ahead when the first pirate is made. Channel `attack`:
    0.35 with you in reach (the jaw parts), 1 on its run at you: the jaw drops on a lit maw with a glow round it (row `flare`, so it
    is seen at game size), two guns run out, a hatch on each wing pod lifts off a pair, the turret on its back rises; `recoil` at
    each shot. `tools/raider_shots.gd` films a real fight close up or from the game's camera (`--play`).
  - **Veil** (`veil`, sheet 06, key `bene_gesserit`; 8,815 triangles, 13 parts): sources
    `art/ship/fleet/bene_gesserit/v2/`. Smooth, not faceted: one shell lofted through curves read off the sheet
    (`build_veil.place`: along the ship, round it), cut along its gold lines into hull, cowl and two domes; seams and gold are lines on
    the shell measured in space (`bake_veil.path`). A fold opens it like a flower round a lit core; fins steer and spread, two
    guns come out of their slots, the lift domes light to land. `tools/veil_views.py` turns the sheet's upright views.
  - **Dark ships are painted much darker and cooler than their sheets** (pirate, Veil, Regent): the game's warm light turned the
    sheets' own greys brown. Judge paint in `rig_shots.gd` / `raider_shots.gd`, not in Blender.
  - **Mantle** (`mantle`, sheet 03; 5,094 triangles, 18 parts; before `flying_wing_dropship.glb`): `tools/build_mantle.py`,
    `bake_mantle.py`; sources `art/ship/fleet/flying_wing_dropship/v2/`. The outer wings fold down along the seam drawn across
    them in a fold and flex in a turn, the grey flaps roll it, the scoops over the engines open with power, two cargo doors a
    side for the fighters, two ramps and the slab on its back when it lands (it stands on its keel pads). The sheet's front
    view shows dark mouths where its top view has closed panels: those are the scoops. 5.45 m long (was 5.1: the generator
    had squashed it), width and height as before. About the old one's size on disk;
    GPU: +0.1 MB in traffic, +0.3 MB when it is yours (both versions loaded). Parts, moves and paint Claude's picks.
  - **Regent** (`regent`; 12,896 triangles, 19 parts; before `imperial.glb`; the user: "the regent needs a totally new
    model", then yes to the concept with the lower bridge): `tools/build_regent.py`, `bake_regent.py`, after
    `art/concept/regent/regent_turn.png` (its views in `art/ship/fleet/imperial/v2/views/`). Changed from the picture (the
    coordinator): the bridge a third lower on a sunk collar, two more slabs under the hull, fewer steps, and the gold sun (8 long
    and 16 short rays, a hub and disc, its own parts) in a slot cut through the hull. It barely turns at rest; in a fold the rays reach out, it spins up,
    the prow's rails part and the gaps between the bays light. Eight bay doors, four legs. The fighters come out of
    and go home to the bays (`"bays"` in its Data row, read by `Wing._bay(k)`; other hulls keep the belly). 9 m long as before, 4.63 wide (was 5.28),
    5.15 tall with the sun (was 4.44). GPU +0.3 MB in traffic, +0.9 when it is yours. Its paint is
    near black and cool on purpose (sRGB 0.10, 0.11, 0.16; the coordinator): the game's warm light turned a mid grey into dusty brown. Numbers and paint Claude's picks.
  - **Barge** (`barge`, sheet 01; 11,520 triangles, 17 parts; before `monolith_cruiser.glb`; still standing, fin up):
    `tools/build_barge.py`, `bake_barge.py`; sources `art/ship/fleet/monolith_cruiser/v2/`. The sheet's middle view is an oblique
    one, so only the other four are matched. The side slabs and the cargo pods part and the fin rises in a fold with light
    behind them; the fin is the rudder, the keel gun looks where it turns, the grey door under the prow lets the fighters
    out (`"bays"`), four legs. 14 m tall, 5.27 long, 3.14 wide (was 5.1, 3.2). GPU +0.3 MB in traffic, +0.8 when it is yours. Moves and paint Claude's picks.
  - `tools/tube_fit.gd` flies hulls through a highliner tube at rest and spread as in a fold and measures their reach (fails 0:
    Mantle 8.8, Regent 7.3, Barge 18.2 of the bore's 24.5).
- The old player ship (v1: the generator mesh with the sheet projected on it, 6 m, built by
  `tools/build_player_ship.py`) is retired in `art/ship/retired_v1_live/` (glb, textures, imports). v2 (hard-cut
  plates, `build_player_ship_v2.py`) is in `art/ship/retired_v2/`; the user, of v2: "looks way less like the concept
  art than the first". Generator inputs for those: `tools/crop_ship_sheet.py`, `tools/prep_ship_views.py`,
  `art/ship/views*/`; `art/ship/ship_gen_raw.glb` is v1's raw shape (gitignored).
- **The fleet** (2026-12-20; the user: "please create versions of these other ship art I made"): nine models from
  the user's turnaround sheets `art/concept/user_ships/00-08` (one row of five equal-scale views: front, left, top,
  right, rear), in `assets/models/ships/<name>.glb` (used in play: see above). One pipeline, a row per ship in
  `tools/fleet_ships.py` (sizes = largest dimension in m, triangle budgets, upright sheets: Claude's picks):
  `ai3d venv python tools/cut_fleet_sheet.py all` -> start the 2mv server -> `sh tools/gen_fleet.sh 7 <names>` ->
  stop the server -> `sh tools/build_fleet.sh <names>` (Blender, ~1 min each) -> `tools/look_fleet.py look|spin`.
  Each glb: 7-10k triangles, ~0.5-0.9 MB, colour + normal JPEG, nose -Z, centred. `.blend` and texture PNGs in
  `art/ship/fleet/<name>/`; raw generator shapes and `views_gen/` gitignored. 01 monolith and 06 Bene Gesserit are
  drawn nose-up: generated standing (front, left, right, rear as drawn; the middle view unused) and laid down;
  `front_up` picks which face ends on top (Claude's reading: Bene Gesserit smooth face up). **The Barge (01) flies
  standing** (the user, 2026-12-21: "Wasnt the barge supposed to be vertical?"): its row has `stand=True`, so it is
  kept upright as drawn, fin up, the visor face forward and the engine face aft: 14 m tall, 5.1 long, 3.2 wide (35 m
  tall as a carrier). Its engine row sits on the three big rear nozzles. The Veil (06) is still laid down.
- **Decision: ship effects are baked sprites on the galaxy's material setups, plus one wake shader** (2026-12-20,
  Claude's pick for the user's ask). Engine glows (`scripts/fx/engine_glow.gd`), laser bolts, flashes, sparks and
  shield rings (`scripts/fx/fx.gd`) are textured quads and crossed-plane meshes with StandardMaterial3D set up flag
  for flag like the galaxy haze (flat, additive) and the far system points (billboard, additive), so they reuse
  shader programs the game already compiles; two-sided meshes carry both windings instead of turning culling off
  (another program). Colour is in `assets/fx/` textures (baked by `tools/bake_fx.gd`; the bolts are baked in each
  side's colour) and in data (each hull's `engine` row in `Data.HULLS`, `Data.PIRATE_ENGINE`, Fx's laser colours).
  The fold drive's wake is the one new shader (`scripts/fx/wake.gdshader`), since 2026-12-20 the galaxy's own star
  and haze shader (see the fold drive below). Usual practice for cheap web/phone VFX: few
  programs, colour in textures, no GPU particles (not in Compatibility). Alternatives: CPUParticles3D for sparks
  (a particle billboard is another program), a shader per effect (the cost the user wants avoided). Engine nozzle
  places were read off each model's rear view (`tools/engine_probe.gd`); re-read them if a ship model is rebuilt.
- **The fold drive** (`scripts/fold_drive.gd`, the user's ask): Main calls `fold.step()` before the ship moves; it
  sets `ship.boost` (top speed times `speed_mult`) and `ship.glow_extra`. Days during a fold run at
  `fold.day_rate()` (by distance, so the calendar is the same as cruising), meetings wait while `fold.busy()`, and
  `_clear_space` stops it. The bot never folds. Its button is built by the drive into `hud.flight`.
  **Its wake is the galaxy soup** (the user, 2026-12-20: "a wake like the boats in gulp", "left in like the galaxy
  soup medium"): `Galaxy.stir()` (called by the drive each flying frame) keeps up to 64 places the ship passed and
  hands them to the galaxy's star and haze materials, both `scripts/fx/wake.gdshader` (`mode` switches them, a
  uniform, so one program). Stars are pushed out of the trough and by spreading rings; haze slides aside. Only stars inside the trail's box run the loop. Why: Gulp's wake is a GPU wave simulation in SubViewports
  (more programs and passes than a phone build wants); a point trail in the medium's own shader is the cheap form.
  The old tunnel/ribbon/streak textures are retired, unused. A wake ribbon (`Galaxy._build_ribbons`, drawn only by the lens, below)
  comes off the ship along the trail so the play camera sees it (the user: "should be coming off the ship").
  **Since the user's "glitchy zig zags" (2026-12-22) it is built from fixed cross-sections** (`Galaxy._lay_ribbon`):
  one every `RIBBON_STEP` along the stern's path, filled between frames along the arc flown (Hermite from the
  headings), each square to the ship's heading then. A section never moves after it is laid; it only widens
  (its `back` grows with age x the speed it was laid at) and fades. On the inside of a turn a side stops at
  `RIBBON_INNER` (0.85) of the turn's radius, eased along the strip (a plain min) and soft-min'd into the half-width
  over `RIBBON_ROUND` x the wake's size share; the side is squeezed, not cut: every line across keeps its share of
  it, so both arms and their crests stay whole and bunch on the inside (the user, 2026-12-23: "The wake disappears
  when you turn"; before, a soft min chained along the strip crept below zero and pulled the small wake's inner side
  past the middle, and the cut side faded, so in any cruise turn one arm went and the other was faint). Before, the
  strip was rebuilt each frame from the 26-unit trail with its width by distance behind the ship, so in a turn the V
  swung with the ship, and its inner side (half-width ~238 against a ~260 turn radius) folded back over itself.
  `tools/wake_probe.gd` counted hundreds of folded edges in every turn at 60, 30 and 20 fps; now there are 0.
  Columns across each section sit at the shader's lines (`RIBBON_COLS`: edges, crests at 0.74, middle), so fanned
  quads can't kink the crests at their diagonals. It is one indexed ArrayMesh with a single winding, seen from above
  (the camera always is, and the wake settles on orbit). `COLOR.r` fades the edge where a side
  really ends. Cost ~0.5 ms a frame on the
  desktop. `tools/wake_check.gd` takes the phone stills and a clip at ~24 fps with hitches (`--at=x,z` another start,
  e.g. `777,-777` over haze; `--time` frame times cruising against folding; `--twinkle` the stars with the ship still
  and from the chart). Look and numbers are Claude's.
  **Decision: the wake bends space, it gives no light** (the user, 2026-12-22: "the wake needs to look more like a
  distortion in space time rather than white stuff"; the bright foam is retired in
  `scripts/fx/retired/wake_foam_v1.gdshader.txt`). The ribbon is a bow wave's field, `scripts/fx/wake_field.gdshaderinc`:
  each arm a broad swell that carries the picture aside, with a packet of three or four clear ripples on it, strongest on
  the crest and dying away inward, wandering a little as water does. **It is a true bow wave** (the user, drawing on a
  still: "Why doesn't it reach up to the ship?"): `Galaxy._build_ribbon` starts with a live front carried with the
  ship, from a rounded point (`RIBBON_TIP`, the half-width there) a little ahead of the nose back to the stern, then
  the laid sections as before (their `back` counts from the point). `_bow_reach()` sets how far ahead from the
  hull's own size (`Main.ship_half`, read each frame), so the crests clear the widest part of any hull; the
  half-width is `sqrt(tip^2 + g^2)`, the same sum in the shader. The front's strength is eased (`Wave.front_w`): it forms
  at the bow within a third of a second at a fold's start. **At a fold's end the wave rolls on and settles** (the
  user, 2026-12-22: "rather than stopping when you do the wave caused should continue and then settle"): a wake is a
  `Galaxy.Wave` (its laid sections and its head); when the strength falls from folding (0.5+) to under 0.35, however
  the fold ended, `_let_go` hands the ship's whole wave over as a free one, in the same place, shape and strength, and
  the ship starts a new quiet one. The free head runs on the way the ship was heading at release, from the fold speed,
  slowing by e every `tau` (it goes about `FREE_REACH`, 300, and passes ahead of the braking ship by ~200), still
  laying sections behind it; its strength settles to nothing over `FREE_SETTLE` (3.5 s) on a smoothstep (no step at
  either end), and its point broadens (90 more behind the point by the end), so the crest lowers and widens and the
  shader's swells follow it. Both numbers grow up to 1.5x after a 20 s fold. Folding again starts a new wave; at most
  two free ones, a third fades the oldest. `calm()` (entering an orbit, docking, a new run) no longer
  cuts: every wave fades over 0.4 s (`gain`). Free waves keep settling where nothing stirs (`Galaxy._process`:
  docked, in orbit, mid-switch) and hold still while the game holds (encounter box, chart). All waves go into the one
  mesh, so the lens stays on until the last has settled. An arriving wave rolls on into the planet ahead and bends it
  until the orbit catches the ship. Measured (390x844 desktop, over haze): GPU 2.0 ms settling against 1.6 folding,
  CPU unchanged; `tools/wake_check.gd --clip --case=straight|turn|refold|arrive` films each and prints WAVE lines. **The wake is only bent space, at every speed**
  (the user, 2026-12-23, of the small wake: "the wake just looks red and blue rather than refractive"; before that,
  "the wake needs to look more like a distortion in space time rather than white stuff"). The ribbon used to draw dust and
  a blue and a warm line on each crest, and the small wake had only those, no lens. Now nothing of the wake is drawn but
  the lens, and it is on whenever there is a wake. `WakeLens` (`scripts/fx/wake_lens.gd`, built by `Galaxy.build`,
  `galaxy.lens`) draws the ribbon's mesh with `wake_lens.gdshader` into a SubViewport at a third of the UI's size, its
  own World3D, from a camera copying the play camera: rg = the screen shift there (0.5 + shift / `range` / 2), b = the
  light (0.5 + light / 4), blended by the wake's cover, the ship's own wake last (a let-go wave used to hide the small one
  under it). Then `lens_composite.gdshader`, on a ColorRect in a CanvasLayer at layer 0 (under the HUD's 1), reads the
  finished 3D picture (`hint_screen_texture`) shifted by it, so stars, haze, planets, suns and nebulae all bend.
  - *Every part of the field bends by a share of its own width* (`wake_wave`: `bend` and its slope `press`), so the small
    wake bends as plainly as a fold's. `power` 0.95: past about 0.8 the spread sides show a star twice, as a real lens
    does. Ripples under a few pixels of the slope picture fade out (far off they drew as hairline cracks).
  - *Light*, all from the same field, no colour of its own and no red/blue split: what is behind is up to about a third
    brighter where squeezed and darker where spread (`light`, `dark`), and over black there is a breath of neutral pale
    (`glow`). Tried and dropped: one broad ridge an arm (read as a beam of light), strong slanting relief (dark smudges).
  - *Masks* (no shift on them, none read from them): the ship, pirates, fighters (ellipses), towed cards, the pulsar's beams
    and the ship's exhaust (strips; bent, a fold's fire bowed out into wings). All sizes in the shader are UI units, so it
    looks the same at any pixel ratio (they were screen pixels: too big on a 390-wide desktop window).
  - *Cheap enough to be always on*: the rect covers only the wake's box on the screen, not what the console's desk hides
    (`_box`, `_foot`: at cruise about 645x450 of 782x1280, under a third), and a `BackBufferCopy` with a rect copies only
    that much of the screen (**engine trap**: Compatibility takes that rect in the picture's own pixels, ignoring the
    stretch and transform); five texture reads a pixel against 16 before; no wake, or none in view: no copy, no slope
    picture. While only the small wake is drawn the slope picture holds a smaller range (`RANGE_SMALL`), so its 8 bits
    are finer. It is stored raw on the desktop and in WebGL (no wake = 128), so the read-back that guessed at sRGB is gone:
    it could guess wrong and tore the wake along hard edges.
  Cost (2026-12-23), the whole wake against none. Browser (Chromium, 390x638 at 2x, frame rate unlocked, so mostly
  CPU): cruising 0.6-1.1 ms a frame (the old lines 1.0), within the noise. Desktop GPU at 549x900: main pass 0.57-0.62
  ms cruising (0.49-0.80 before) plus 0.35 for the slope picture (0 before); folding as before. Memory: +0.4 MB for the
  slope picture (a third of the UI's size, 258x422); the screen copy (~5 MB at 2x) was already made by the warm-up
  frames. Not measured on an iPhone.
  **The small wake** (the user, 2026-12-23: "You should always leave a small wake"): the same ribbon at any speed,
  from nothing at rest. The strength is speed / 320. At cruise (0.125) it is `SMALL_W` (0.085) of the fold's size (about four ship widths across at the foot of the screen),
  with `SMALL_AMP` (0.65) of its strength (`_small_alpha`), bending `SMALL_BEND` (1.8) times harder than that says. Each section carries its size share and its bend share in
  UV2 (`_shape`, `_bend_share`), so the fold's wave swells out of it and sinks back into it as one ribbon.
  It swells in hard turns (`TURN_W`) and on a dash (`DASH_W`, read from `main.dash._t`), up to `SMALL_TOP`.
  In every turn both arms stay (squeezed on the inside, above). `tools/wake_turn_clip.gd` films cruise, gentle turns,
  full lock both ways, a slalom, a dash in a turn and a fold with a turn at 390x844.
  `tools/wake_check.gd --clip --fps=N` (with Godot's `--fixed-fps N`) films 6 s at true speed
  (straight, turning, dropping out) with the slope picture every 30 frames; `--hull=Barge` another hull.
  Why: the usual way to do screen-space distortion (a distortion buffer of offsets, one composite pass); one 2D
  screen copy under the UI catches the transparent galaxy, which a 3D screen read (taken before transparents) would
  not. Alternatives: bending in each shader (v1: only what that shader draws bends), a 3D screen read. Look and
  numbers Claude's.
  **The galaxy's stars twinkle** (the user, 2026-12-22: "the ambient stars that make up the milky way should sublty
  twinkle"): in the star shader's vertex step, each star breathes about 7% (plus 4% at twice the rate) on its own
  clock and speed from a hash of its place (240-840 cycles an hour, whole numbers, so the hourly TIME wrap is clean);
  one in about 25 also sparkles (+55%, brief) every 30-90 s. Big stars and puffs, stars within ~200 of the camera
  and stars past 5,000-10,000 (the chart's top view, many to a pixel) change least or not at all. Upper field and deep
  layer alike (same material setup); the systems' points and the painted sky are unchanged. Numbers Claude's.
  The galaxy's generated depths go through `Galaxy.squash` (bulk within ~150 of the plane; the user: "still too low").
- **Encounters are ships in the world** (the user, 2026-12-20: "you should have to run into the pirates, traders etc
  going about their business"): `scripts/traffic.gd` (`Main.traffic`) makes pirate groups (patrolling lanes or
  lurking), traders (planet-to-planet routes) and wrecks in a ring round the player, removes them far off, and calls
  `Main.meet_pirates(group)` / `Main.meet_trader(node)` when the ship meets one; then the encounter box and fight run
  (met pirates move into `Main.pirates`). **The encounter box** (the user, 2026-12-22: "the encounters shouldnt just
  have a check or x button, we should have a character text box say something, or the game narrator describes the
  event and your options"): `scripts/ui/talk_box.gd` (`TalkBox`, `Main.talk`, `Main._talk()`) above the console, a
  hologram screen projected from the radar (2026-12-23, the user's drawing; its header has the order) by one straight
  cone of light over the side panels (the user: "Why is the hologram trying to avoid the panel?"), the radar's picture
  off while it projects (`Console.project`, the user's ask); the speaker
  (BustView's model, or a drawn stand-in) behind the frame's arch, rising out of the box's top edge once the arch has
  unfolded (and sinking before it folds), standing in a stage of at most 390x400 units, no wider than the arch (a1d3509
  frames the figure to the stage's height); **the ornate frame** (the user's pick of two, 2026-12-23, after "more
  curved and Indian looking": `TalkBox.frame_shape` 2): an ogee arch with lobes and buds over the box, scooped
  corners, a jali lattice in the arch, the choices as cartouches with buds past their tips (`KEY_PAD` px of room);
  held sideways the box is wide and low, its choices side by side, so the speaker has room in the arch above it.
  Name and house in its top row, or the
  narrator's symbol; lines typing in as Guild runes that turn into English (`RuneText`, the GuildScript font copied
  from GuildArchive), then the full-width choices unfolding in one by one, taking taps only once in; a reply line,
  then flight. `tools/holo_talk_v2.gd` (stills, `--clip`). Every word is in
  `scripts/encounter_lines.gd` (`EncounterLines`: variants per encounter, a voice per house by the system the trader
  flies in, names). Pirates: pay / fight / fold away (new); traders: buy or sell / no; wrecks: board / leave (new: they
  used to be taken on contact; a left wreck is never asked again); dry tank: tow / crawl on; wrecked: go on. The game
  holds (`S.POPUP`); the box may cover the ship (`TalkBox.top_share` is 1, so `_talk_lift` lifts the camera only
  for the swap view). The speaker mumbles as the runes type (`Voice.me.begin`, `shown` by runes arrived, `stop`;
  the typing rests after commas and full stops, `Voice.pause_after`). `tools/encounter_check.gd` opens every
  encounter, takes every choice and takes the phone stills. Words and layout Claude's.
  No timer (`Main.next_encounter` is unused, kept for old tools).
  `traffic.enabled = false` (tools) stops meetings and new ships. Numbers in DESIGN.md, Claude's picks.
  **Hails are run into, not pop-ups** (the coordinator, 2026-12-23, after a release check met ~12 trader hails
  in a row near Earth, from ships landing and lifting off; the user wants encounters to be something you run into):
  `Traffic.may_hail(pos)` is the one rule for lane and Traffic traders: one shared pause after ANY encounter box
  (`hail_days` 3 game days AND `hail_wait` 90 s of flight; `Traffic._process` notes every `S.POPUP`), never from a
  ship landing or lifting off (`efwd` set), never within `hail_planet_clear` (250) of a planet's surface (landing,
  or an orbit about to catch you), never the same ship twice (a group's `met`, a trader's `hailed`, never reset),
  and only when flown up to on purpose (heading at it within `hail_aim` 25 degrees, or slowed under `hail_slow` 0.5
  of top speed). Pirates keep their own rule but wait `pirate_pause` (20 s of flight) after another encounter.
  `tools/hail_check.gd`: the bot flies to Earth from three sides with the pause run out (0 hails each; 2 each with
  the old rule) and then flies up to a lane trader in open space (1 hail). Numbers Claude's.
- **Talking characters** (the user, 2026-12-23: character models "instead of just simple sillouhettes"; "do concept art
  of them without the glass and hunyuan them"; "The hologram should not resize"). The speaker over the encounter box is
  one glb drawn as a hologram by `BustView` (`scripts/ui/bust_view.gd`, `shaders/bust_holo.gdshader`), one loaded at a
  time. Made from their pictures so far: both Vael, the Karst and Nacre traders, the keeper (and the rigged Ossuren
  trader, below); the pirate, the other officers and Corith are still the hand-made busts.
  - **A new speaker**: 1. the head picture (`art/concept/characters/heads/`, front, left, back; props a generator can't
    do left out) cut into views by `tools/cut_head_sheet.py` (`cut_keeper_head.py` also paints out ring, lens, frame);
    2. shape by the local Hunyuan3D (`ai3d\parts.cmd <who>_seeds --shape-only`, seeds 7, 21, 42; 7 won all five),
    kept as generated; 3. a row in `tools/fit_gen_head.py` PARTS: head and body (the body from the full figure,
    `cast/<who>/whole`), sizes, clean cuts, cleaning options, `pins` where the shape sits off its drawing
    (`tools/part_overlay.py` shows it); 4. `gen_part(who, "head")` / `"body"` in `build_busts.py`, plus what is made by
    hand (Vael's glass, ribs and rings; the keeper's frame, ring and lens over his LEFT eye) and which points turn with
    the head (Karst: only the helm inside its collar); 5. `sh tools/speaker.sh <who>` does the rest; 6. HEAD_TOP, ZOOM,
    SINK (YAW_OF) in `bust_view.gd`; 7. put the picture and the hologram side by side and compare.
  - **Shading comes from the picture**: `tools/clean_views.py` keeps light and dark, `shade_bake` lays the views out as
    `<who>_shade.png` (1024, one grey channel; 0.9 is plain, 1 glows: eye lines, visors, furnace slots). Its `.import`
    must be lossless with mipmaps: lossy loads as three channels, 4x the memory.
  - **Colour**: one light a speaker (`TalkBox.light_of`), Karst a set dark red for figure, box and beam (`TalkBox.KARST`;
    the user: "more maroon"; brightened like the others it went salmon). What glows may have a second colour
    (`BustView.GLOW`: Karst ember orange, the keeper's lens teal), two uniforms in the same shader. Values Claude's.
  - Cost: ~17-18k triangles, 0.8-0.95 MB of glb and 0.35-0.5 of texture on disk, ~2.05 MB loaded (texture 1.33).
  - **Making the others move**: the Ossuren trader's rig (`tools/build_ossuren_rig.py`, `<who>_rig.glb`) is the pattern:
    parts on GameCommon's reference body with real fingers, short actions keyed in Blender that start and end on the
    rest pose, so BustView chains them (hail, nod, wave, shift, offer, react). The busts have idle, talk and react.
  - Checks: `tools/box_steady_check.gd` (every speaker: nothing moves, one model loaded; fails 0),
    `tools/bust_beats_clip.gd` (`--stills --std --only=`, or a film with `--voice=Vael`, `"Vael patrol"`, `Highliner`;
    `holo_talk_mix.js` adds the voice). Switches: `-- --old-busts` (no rigs), `build_busts.py -- --hand-heads` (rebuilds
    the hand-made ones). The hand-made glbs replaced are in `art/busts/retired/hand_v1/`. Raw shapes and seeds are on
    this PC only (`art/busts/gen/hy/`, `cast/*/whole/`), not in the project's history.
  - Claude's picks: sizes, cuts, tones, which seed, the keeper's yoke over the robe, Karst nearly square on.
- **Sound** (the user, 2026-12-23: voices "banjo kazooie style", then music and effects; the first samples approved:
  "The voices sound good", "The audio sounds good"). Two autoloads: `Sounds` (`scripts/sound.gd`, `Sound.me`) and
  `Voices` (`scripts/voice.gd`, `Voice.me`).
  - **Voices** (the user, 2026-12-23: "Each character needs a unique voice"): 7 synthesised syllables a voice, no
    samples, a voice for each of the eleven characters plus the free trader's plain one (the first set's file,
    unchanged). `Voice.VOICES` has each one's rhythm, tune and level; `tools/render_voices.py` (`CAST`) what each is
    made of. `Voice.key()` turns the box's words into a voice: "Karst patrol" is the officer's (`Karst_officer`),
    an envoy their house's trader, "Highliner" the keeper, "The" (Throne) and "Imperial" Corith (before, the keeper
    spoke as the free trader).
    - Ossuren: trader airy, long, almost sung behind the mask; officer deep and round with a drum under each word.
      Karst: trader a slow rumble in iron with steam let out after; officer flat, hammered, buzzing.
      Vael: trader a clear high tone that wells up; officer clipped, ringing on the visor.
      Nacre: trader swooping and purring; officer a hiss and close doubled voices in a shell.
      Pirate gravel down a hose, a gulp of air; keeper a slow dry creak; Corith brassy octaves, a hall behind.
    - **Names**: `Voice.traits(name)` moves pitch (5%), pace (8%) and a favourite syllable, always the same for a
      name (`SALT` picked so the present names differ; voice_check fails if a new name lands on another's). Officers
      have names of their own (`EncounterLines.NAMES` "<house> patrol"), and lane trader i keeps one name
      (`trader_name`).
    - **Moods** (`Voice.MOODS`, pitch and pace only): `mood` in a box's spec or in a choice (its reply): attacks and
      refusals hostile, standing for traders (`Main.mood_of`), envoys friendly, the robbed trader's plea pleading.
    - The encounter box calls `begin` / `shown(n)` (a letter counts when its rune appears) / `stop`, and rests
      `Voice.pause_after(c)` at commas and stops; `say()` is for lines that show whole (the plea card). `syllable`
      fires for mouths, muted or not. The narrator is silent, also when a choice's reply is theirs (`"by": "narrator"`).
    - **To change one**: edit `CAST` or `VOICES`, `render_voices.py render --only=<voice>`, `--import`, then
      `tools/voice_lines.gd` and `render_voices.py measure` (its header has the commands): pitch, rate, brightness,
      noise, attack, level, the distance between every two voices, and whether every line under every name and mood
      is nearest its own character (104 of 104; the closest two 1.47 apart, a character's own names 0.2-0.8). The
      distance scale is Claude's, not a listening test. Levels -21 dBA +-2 through a phone's speaker, as the first set.
    - Cost: 116 KB in the game (was 82), at most 1.1 MB in a browser once every voice has spoken (was 0.6); voices
      with no top end are kept at 11 or 16 kHz. The first set is in `assets/sounds/voices/retired_v1/` (.gdignore'd),
      its tool in `tools/retired/`.
  - **Music and effects** come from the sound agent's workshop (`C:\Projects\AudioWorkshop\sirocco`, LIST.md says
    what each is for, SOURCES.md the credits, all CC0). The balance is baked into the files: everything plays at 0 dB.
    Three buses under Master (Music, Effects, Voices), each with a level kept in `user://settings.cfg` [sound], plus
    one mute for all (the speaker key on the ship viewer, `MuteKey`, self-contained so it can move).
  - **Rules**: no sound before the first press, and the master is muted while the page is hidden or unfocused.
    Effects are loaded at start and handed to the browser as samples (no first-play stall), at most 10 at once.
    Music is streamed (`PLAYBACK_TYPE_STREAM`, never decoded whole into the page) and loaded when first wanted. It
    only fades (`Sound._change`, the workshop's notes): battle comes 1.667 s into its sting; after battle_end,
    flying returns from 5 s; flying resumes where it stopped; shops play by the port's faction (Ossuren's for the
    rest). The music dips 5 dB while someone speaks.
  - **Engine**: low and high loops crossfaded and pitched by speed (x0.75 for the Barge), plus the fold's charge,
    open, loop and drop. The loops import as plain 16-bit and get their first samples written again after the end
    (`Sound._seamless`): Godot's mixer reads past a loop's end and ticked at every join.
  - **No clipping**: the workshop left headroom in the files; one big explosion at a time (a second within 0.3 s
    plays small) and the music steps back 3 dB under it and a shield break. A -1 dB limiter on the master covers the
    desktop; web effects skip bus effects, so there the files and those rules do it.
  - **Hooks** read the game without editing other agents' files: signals from Piracy, TalkBox, TradeExchange and
    CardTow; each frame's Main state and bullets, the fold drive, and the console's keys, lever, fire dome and notice
    projector. Every button is a tap. One line in `Main._blast` calls `Sound.blast`.
  - **Memory** (web debug build, 2026-12-23): ~2.5-3 MB of Godot's own count (music 1.5-1.9 MB: flying, battle and
    the stings stay, a shop's tune is let go once faded; effects ~1 MB) plus the browser's decoded effect samples
    outside the game heap. A page address with `?snd=off|nomusic|nofx` leaves those parts out, and
    `window.__gmem` holds Godot's count and peak (debug builds only; release builds report 0).
  - **Derelicts**: sparks (every one, so a trap's even 1.5 s beat is heard), a creak and far-fire loop by the
    nearest wreck (60-420 m), `card_pick` when its card is taken, `trap_sprung` with the battle in from 0.6 s;
    hooked by the signals' names. The radar glass turning a page plays the key's tick, higher and softer.
  - `tools/voice_check.gd` (0 fails); `tools/sound_tour.gd` is about a minute of play with each sound printed, and
    can be recorded with `--write-movie` to hear the mix.
  - Picks and numbers are Claude's.
- **Other ships shrink with distance, never pop** (the user, 2026-12-22: "ships often pop in an out of existence,
  they should instead just shrink when they get too far away"). One curve, `scripts/far_size.gd` (`FarSize`), for
  every ship the player doesn't fly, by its distance from the player's ship (through a live gate mouth too,
  `Gates.seen`, like the outposts):
  - True size within `NEAR` (300), where fights, hails and fighters happen.
  - The model then shrinks by the same ratio per metre to 0.25 at `SPECK` (520), then to nothing 60 m further.
  - A speck grows in over the same stretch: a glow in its engine colour, a steady few pixels. It holds to
    `LIGHT_FULL` (640) and fades to nothing by `GONE` (820). Lane traffic's specks reach up to 3x further at fold
    speed (`FarSize.reach_for`, eased), so ships grow out of nothing ahead instead of bursting up.
  Ships are only made or removed out of sight:
  - Traffic makes ships 840-1100 away and removes them past 1250. A lane ambush that would land nearer is not moved
    there.
  - Wrecks are made past 620 and are hidden until sized.
  - A pirate leaving a fight (past 450, or 260 paid off) goes to `Traffic.depart`: it flies on, shrinking, and is
    freed past GONE, no longer shooting or shot.
  - A wreck taken aboard shrinks to nothing over 0.35 s (`Traffic.vanish`).
  - Fighters grow out of the bay over 0.35 s, shrink into it coming home, and on a fold or dock fly into it and
    shrink over 0.45 s (`Wing.stow`).
  - Lane ships (`Lanes._process`): up to `MAX_NEAR` (16) full models. Past the 16th nearest, the cap's cut eases,
    so the ones dropped are the farthest and shrink into their specks.
  - A lane ship in a system drawn shrunk is drawn in it, its shrink blended in from the edge of the system's reach
    (no jump at the edge).
  - A ship ending its route at a planet lands there, and one starting from a planet lifts off (below).
  - A lane ship sized through a gate mouth is drawn on render layer 19 (`PORTAL_ONLY`, left out of Main's camera),
    so only the portal shows it.
  Patrol and escort fights happen only within GONE (their flashes are seen). Measured by `tools/pop_check.gd` (lane
  at cruise with fighters out, a fold, a fight, pirates paid off, a fold with fighters out, a wreck): 0 ships going
  between nothing and more than 3 px in a frame. Numbers Claude's.
- **Other ships land and lift off** (the user, 2026-12-22: "a leaving the planet animation where the ships grow from
  tiny size, and a atmostphere entry one where they get small and land"). This replaced shrinking away in empty
  space beside the planet. It covers lane ships whose route ends or starts at a planet (`Lanes._entry`, `_entry_at`).
  - Within `ENTRY_RUN` (160) of the surface the ship is drawn curving down over the planet's face, up to `ENTRY_LAT`
    (1 rad) toward the pole the chase camera sees, onto the drawn surface (both shrinks). It is never inside the
    planet.
  - It is sized by `FlightScale.k` from open space (2) through orbit (1) to the ground (0), then gone.
  - Going down through a world with air, it has a short heat streak at the cloud layer: Fx's glow sprite and
    `comet_tail` plume on the model, made once per pooled model, no new shader.
  - Lifting off is the same curve backwards, growing from a speck.
  - Only near groups' ships are worked out, so the rest cost nothing. Specks follow the same curve.
  - `tools/entry_shots.gd` takes frames of one landing and one lift-off.
  - Numbers Claude's.
- **Ships go round solid things** (the user, 2026-12-22: "ships shouldint just fly straight through planets and
  stations etc"). `scripts/solids.gd` (`Solids`) lists what is solid as capsules on the plane:
  - planets and moons to their cloud tops;
  - suns at their biggest drawn size (`Main.star_big`);
  - stations and waystations;
  - the gates' tubes;
  - the black hole and the pulsar;
  - satellites, when they are near the plane.
  Sizes are read when the list is built, never copied.
  - **Lane routes are bent once** (`Lanes._bend_routes`, after the outposts, ~90 ms at start on the desktop). Every
    route keeps `LANE_PAD` (70) off everything except the planets it starts or ends at and the gate it runs into.
    Corners inside a keep-out are moved out, segments that cut one get a bend point beside it, and every bend is
    rounded to about `FILLET` (320 m), tighter where room is short. The bend before a gate mouth ends `MOUTH_RUN`
    (70) outside it, so ships enter the tube along its axis.
  - Groups fly `KEEP_RIGHT` (30) to the right of their route, so the two directions pass. A faster group closing
    on a slower one swings out `PASS_WIDE` (50) to overtake (`_overtake`, near groups only). Formations narrow onto
    the axis going into a gate.
  - **Free ships steer ahead** (`Solids.steer`, after Reynolds' obstacle avoidance): each aims past the edge of the
    nearest thing in its way a few seconds ahead, harder the nearer it is, and its own turn rate smooths the turn.
    This covers pirates (`Pirate.step` and `cruise`), fighters (`Wing._steer`), patrols off chasing
    (`Lanes._step_free`) and ships leaving a fight (`Traffic._step_going`).
  - `Main._push_out` stays as the hard floor. The player already slid along planets, suns and stations through it,
    unchanged. A long move in one frame (fold speed on a slow frame) is walked in pieces of `sweep_step` (4 m), each
    pushed out (`Main._sweep`), so the ship can't jump past a station or a tube wall. `tools/player_solid.gd` flies
    the player's ship (Drifter and Barge) straight at a sun, a planet's edge, a capital station, a tube's outside
    wall and a waystation, at cruise and folding: 0 frames inside at 60, 15 and 5 fps; without the sweep
    (`--no-sweep`) at 5 fps the fold jumped across both stations (4 frames).
  - Cost: `Solids.near` holds only what is within 1800 of the player. It is rebuilt every 20 frames; satellites
    are updated every frame.
  - `tools/solid_check.gd` counts every time a drawn ship goes inside something drawn solid (busy lanes at cruise
    and fold, a capital with patrols, a pirate chase round a planet, the player at a planet, a sun and a station
    at cruise and fold), plus a sweep of every lane group over 400 s.
    - Before: 307 sweep entries and 2 flying.
    - After: 0-2 sweep entries and 0 flying.
    - One Aurelline patrol loop has no room between a moon and the keep-outs.
  - Numbers Claude's.
- **Decision: Wheel gates are seamless portals** (the user, 2026-12-21: "The wheel ship needs to be a much longer
  tube", "They should act as shortcuts between systems", "Rather than docking its a tube you fly through", "It needs
  like a portal non euclidean feature"). `scripts/gates.gd` (`Main.gates`): the Wheel's model (`spacing_guild.glb`,
  71 m) at 7x (bore radius ~24.5: the carriers' widest, 17.5-21, pass with room) as linked pairs.
  **Decision: six highliners that move** (the user, 2026-12-23: "There should only ever be 6, and they should move
  around the map"; schedule rules and numbers Claude's, DESIGN.md "Moving highliners"). Three pairs (gates 2p and 2p+1,
  `Gates.ships[p]`), each parked `PARK_MIN`-`PARK_MAX` (12-20) days on its own clock, then both ends fly to new places as
  ships (the user: "Do the highliners teleport? They should actually move around"): `_leave` picks the stop and plans
  each tube's leg once (`_plan_leg`, `_route_round`: round `Solids.all` and the other tubes, smoothed, eased clear;
  `_along` and `_on_way` give place and heading by the day). **A departure is planned over frames** (2026-12-23,
  after a stutter of up to ~500 ms in the browser after being robbed, when the 5-day skip carried pairs past their
  days): a pair whose day comes is noted (`sh["due"]`, the day) and queued (`_queue`); `_plan_tick` works on one at a
  time for `PLAN_BUDGET` (1.5 ms) a frame (`_plan_begin`, `_pick_step`: the pick in steps, a stop placed or a way a
  step; then a leg a step) and sends it off as of its due day (`_plan_commit`; not while the box or chart holds), so
  it stays parked a few frames longer and then is where its day says. The steps are the same whatever the budget,
  so the stops match leaving at once: `highliner_check --log` gives the same 18 stops as before. `_leave` still
  plans at once (tools; it drops a queued plan of that pair). The ways are cheaper too: what they go round is read
  once a departure (`_route_solids`, shared by the pick's ways and both legs), every test skips solids whose box
  (grown by radius and room) can't reach, and the easing sweeps look solids up in a 400 m grid (`GRID_CELL`), giving
  the same points as testing all (checked on 40 ways): a cross-map way 30 -> 1.2 ms; `_way_clear` and `_off_lanes`
  skip by box as well. Measured (desktop, headless): one departure's worst frame 51 -> 2.3 ms, all three at once
  103 -> 3.6 ms (~35 frames of ~2 ms). Left: the chart's look-ahead (`_peek_next`) still picks at once when opened
  in a pair's last `NEXT_AHEAD` days (2-30 ms, was ~60). `_pose` sets everything each frame from the day (mouths
  dark `open`, hull lights `lit`/`chase`, engines `burn`, `look` the way the node faces; `_rig`/`_rig_step` draw lights
  and engines with Fx setups); the pair opens at `open_at`, when the later is turned in. `here(i)` means at a stop,
  `moving(i)` on its way (drawn, solid, met, not crossable; `nudge` eases the player and free ships aside; lane groups through `g.dodge` in `Lanes.member_at`).
  `_pick` takes stops whose journey is at most `TRAVEL_SHARE` of their life (`journey_days`) and matches ends the
  shorter way (`_match`). The fold-away (`_move`, `DRIFT`, `_in_the_way`) is gone. Its bow wave is the biggest in the game (the
  coordinator, after a clip where it was a thin line): `BOW_SIZE` (3) times a fold's V across (`Galaxy.wake_drive`'s
  `size`, `Wave.scale` multiplying each section's size share in UV2.x) (each part of the
  field bends by a share of its own width, so a wider wave bends as much further); the lens keeps the
  towed hand unbent like the hulls (`WakeLens._masks` from `CardTow.screen_cards`: a crest tore the cards). Where its
  crests pass the ship, `_swell` carries it outward (`ROCK_PUSH` 9 u/s) and rolls the model (`ROCK_ROLL` 0.14 rad),
  and the hand sways on its links after it. Same ribbon mesh, so no new draw cost. Ends are picked by `_pick` from every system and the core: long unvisited
  (`visited`), far apart (1800+), hubs (Sol, the core) favoured `HUB_CHANCE`; placed by `_fit` (each end just past its
  furthest planet, up to 50 degrees round, clear of other systems, of stations and waystations
  (`_clear_of_outposts`), 700 from every other tube including the way it runs out leaving (`_free_at`), off the lanes
  if it can). Deterministic from the run's seed (`main.rng`, read once per run) and the day: `hash([seed, p, stop])`.
  It never leaves with the player engaged (`_engaged`: paid or asked, in or lined up at a tube, the camera behind);
  it waits instead. Holds while the encounter box or chart is
  open. API for the chart and others: `here(i)`, `parked(i)`, `days_left(i)`, `stop_of(i)`,
  `still(i, stop)`, `schedule()` (one row a pair: phase, ends, names, days left, toll, next stop),
  `NEXT_AHEAD` (3: the chart shows the next stop in a pair's last 3 days). Mouth beacons are children of each tube,
  so they ride with it. The move through is pure in the plane (`offset(i)`, for the portal camera and ghost too); the far system is
  drawn through the mouth (`view_system()`). (Cross-layer pairs went with the layers.) Lane traffic no longer runs through tubes, so it
  does not depend on them. The chart: only tubes that are there, each link drawn to its partner, days left under each, the next stop faint and dashed near the end; the planner (`MapUI.plan`) takes 0-2
  tubes and skips tubes that will have gone; a planned
  tube that leaves drops the passage, the keeper says so (`tube_gone`) and the route is replanned
  (`Main._check_via`). Checks: `tools/highliner_check.gd` (`--log` 150 days, `--wait`, `--replan`, `--cross` a far pair both
  ways with frames compared across the plane and turning back halfway, `--chart` stills, `--event` leaving and arriving). Both tubes of a pair lie
  along the same line, so going through is a pure move (no turn; the sky matches). A plane halfway down each tube is
  the portal: a second camera in a SubViewport sits at the partner by the same move as the play camera, near distance
  set each frame to just short of the partner's plane (Godot 4 has no oblique near plane; Donitzo's Simple Portal
  System compromise), drawn on a drum (a disc plus a few units' depth away from the camera, so the play camera's
  near plane never cuts it) by `shaders/portal.gdshader` at SCREEN_UV. Ship and camera are moved across each on its own
  crossing (`cam_shift` while the trailing camera is still this side; a ghost copy draws the half of the ship past
  the plane), so there is no fade or pop. The portal camera's environment is linear with no glow (the play view
  tonemaps the disc once; doubled, it came out pale). Only the nearest mouth on screen within 700 is drawn through, at
  half the screen's size, every frame within 300 and every third further; others are a violet glow. Systems, planets
  and tubes are sized by distance through the live mouth too (`seen`), so the far side looks as it will. Near a gate
  the chase camera rides low enough to pass through the bore; a ship lined up with a mouth is drawn onto the axis; the
  hull bumps ships off (speed x0.6, no damage); 1 day passes going through (`gate_days`, was 2); the fold drive drops
  out short of one. **Tolls** (the user, 2026-12-22: "The high liners should charge a toll to pass through"; rules
  and numbers Claude's, DESIGN.md "Highliner tolls"): `Gates.toll(i)` per pair; the keeper hails the first time in a
  run (`_hail`, encounter box), later crossings pay by themselves at the plane (`_may_pass`), once a passage
  (`_paid`, forgotten `TOLL_CLEAR` from both tubes); turned away or too poor, the plane is shut (`is_shut`, the
  portal shader's red `shut` field) and the ship glances off (`_refuse`). Shown on the look-at label, the scanner and
  the chart's card; the chart's planner skips what you can't pay and weighs tolls against days and spice
  (`MapUI.DAY_GOLD`). `tools/toll_check.gd` flies every case, on the gate whose way in is clearest (a planet or station on it pushed
  the ship off the axis: the old flaky fails); `tools/toll_table.gd` prints tolls against savings.
  40% of pirate groups lurk by a parked mouth. Labelled on look with the
  system it leads to. The Wheel is out of the shipyard (`"retired"` in its `Data.HULLS` row, kept so hull numbers
  keep their places; `Data.for_sale`). Picture check: `tools/gate_shots.gd`. Numbers and places Claude's picks.
- **Decision: lane traffic, after Freelancer** (the user, 2026-12-21: "There needs to be traffic along trade routes,
  fleets, satellite starion outposts etc like Freelancer"). `scripts/lanes.gd` (`Main.lanes`), all generated from
  `Data` at start: routes (polylines bent round stars) from each capital to its system's other ports, capital to
  capital to the two nearest systems (the trade lanes) (no routes through gates since the highliners move), and a patrol loop round each capital; trade lanes join each capital to its two nearest. Groups move along them: lone
  traders, freighter convoys (three `monolith_cruiser` with two house escorts), house patrols of three in formation
  (~96 groups, ~260 ships). Far off (past 1300 from the camera) a group is ONE light; nearer, each ship is a light;
  the 12 nearest within 320 are full models with engine glows from a pool (house colours from DESIGN.md's houses).
  Lights: one MultiMesh per colour with the system points' billboard material (no new shader); every ship has a
  fixed slot, written in place, far groups refreshed a third at a time. Near traders hail you (the old trader card;
  Traffic's own traders are off, `MAX_TRADERS` 0). Patrols near the player go after pirate bands within 650 and
  shoot them down (in your fight their shots are yours); pirate bands now sit in ambush 170-260 off a lane's edge.
  Outposts: a station by each capital (dock there for the capital's market: `dock_market` stands in as
  `near_planet`), a waystation mid-lane, relays, beacons and survey probes round each system, blinking beacons by
  gate mouths. Models (`Lanes.OUTPOST_MODEL`): capital stations and waystations are the wheel stations (StationWheel,
  below; rims `Lanes.station_rim`), relays, beacons and survey probes from `assets/models/satellites/` (one material per
  model file, `_house_mat`, keyed `house|file`). Stations sit
  outside the patrol loop (planet radius + 230 + rim) and waystations beside their lane; `Lanes.push` (from
  `Main._push_out`) keeps ships outside a station's rim on the plane, and docking reaches 70 past it. Cost measured (`tools/lanes_shots.gd`):
  ~0.5 ms CPU a frame on the desktop (so ~2-2.5 ms on a phone), the lights one draw per colour, the 12 models ~12
  draws. Spice convoys (the spice-is-fuel brief): two spice freighters (orange engines) under three escorts of the
  spice world's house, two from each spice world, out along its spice route (spice world to its capital) and on by
  lanes and gates only; any convoy's escorts shoot pirates within 160. Pirate bands favour them (Traffic waits
  170-240 off a convoy's way 380 ahead, more often and one ship bigger where `system_danger` is high, then closes on
  it), and in-system danger is 0.4 x `system_danger`^2 (Sable 1.3), with ambushes off Sable's own ways too. AI ships
  burn no spice (no fuel simulation, the coordinator's brief). Cost unchanged (~0.5 ms; one more light colour).
  Why: the usual way to show crowds cheaply (simulate everything as data, draw far things as instanced
  points, full detail only near the camera, pooled). Kinds, counts, speeds and placement are Claude's picks.
- **Decision: patrols, escorts and stations fly for the four factions** (the user approved four factions as the
  card suits, 2026-12-23; the coordinator's brief; `Data.FACTIONS`, `Data.system_faction`). `Lanes.fleet_for(s)` is
  the one rule: a sworn system's warships are its faction's fleet, built from the faction's three houses' own designs
  (`Data.HOUSE_SHIPS`, hull textures kept) with the design of the house whose system the group is from in the lead,
  so all twelve house designs fly (patrols lead plus two wings, spice escorts all three, convoy escorts the lead and
  one other); engines, a banner light over each warship's spine (Fx glow sprite, made once per pooled model) and the
  far lights and scanner marks (the console screen reads the lead's colour) in the faction's `col`, the cards' `metal`
  (the user, 2026-12-23: "The blue should be deeper, and the pink more purple, the red more maroon", for everything
  of the factions). Karst's lights are `Lanes.FLEET_LIGHT` a deep dark red (0.7, 0.06, 0.08), no blue, its engine core
  the same red brightened (`_take`: lights darker than 0.75 get `c x 1.4`, not a white core, which washed red to pink):
  its card metal read rose and a crimson (0.86, 0.12, 0.3) hot pink beside the pirates, whose engines moved toward orange for it (`Data.PIRATE_ENGINE` 1.0, 0.26,
  0.04, was 1.0, 0.16, 0.08). Hulls are multiplied `HULL_TINT` (28%) toward their side's hue (`_tint_hull`: one
  copy of each design's materials per colour, textures kept, no new texture); banners are `BANNER_K` 0.45 of the
  widest (was 0.3). The four seats' station palettes (`build_stations.py` PALETTES, `--only palettes` repaints
  only the PNGs) carry the deep colour on panels, trim and special and the light metal on accents and glow, body
  kept (sand, or Karst's steel; no orange). Corith flies its
  own at home in pale silver (`THRONE_COL`). Sol and unclaimed space keep no warships: a patrol from there stands down
  as a plain trader (its `duty` stays patrol) and convoys hire plain gunships in traders' colours. Capital stations
  wear their faction's palette (the four seats' own palette files), Corith its own, others neutral (`_palette`).
  **Read live**: each group keeps its `home` and the side it set out for (`fac`); at each trip's end (`_turnout` ->
  `_redress`) a group whose home has changed hands takes its new side's ships and colours, only when none of its
  ships is drawn as a model then, so nothing swaps in view; lights re-slot once (`_reslot`). `Lanes.refresh_factions()`
  repaints the stations: the territory game calls it when a system changes hands. Checks: `tools/faction_sheet.gd`
  (one patrol of each side in a row, every group's side, all 13 designs in use, station palettes, a forced re-dress;
  fails 0), pop_check 0 pops, solid_check 0 entries flying and 1 in the 400 s sweep (was 0-2).
  **Patrols by your standing** (`run.patrol_mood(f)`, the reputation rules' owner's): "help" and "ignore" fly on
  (only helping patrols go after pirates near you); "stop" signals from `Lanes.CALL_REACH` (420, a toast), leaves
  its route and closes in at `PURSUE_SPEED` (62, over cruise: only a fold or fast engines get away) and inspects
  within `STOP_REACH` (220); outrun past GONE it is a refusal; held 40 s (orbit, a fight) it gives up. At most one
  inspection every `INSPECT_DAYS` (7) game days, 3 from the side's seat, 2 with contraband aboard (`inspection_gap`;
  the coordinator: rivals start Cold, so no nagging). "attack" meets you within `ATTACK_REACH` (320). Each group
  once (`g["stopped"]`), through `Traffic.may_stop()`: the hails' shared rule (`may_meet`: the 90 s / 3 day pause, 250 from any planet,
  6 s after leaving a port, `takeoff_clear`) but not the aim rule, since they come to you; envoys ask the same (the
  coordinator, 2026-12-23, after two inspections and an envoy 31 m over Earth on one flight; only pirates come sooner). No part spares you yet (there is no smuggler part). `Main.meet_patrol`: an inspection (open the
  hold: every joker taken, `rep_event(f, "contraband")` if any; refuse: `"refused_inspection"`) or an attack: the
  group's warships turn into `Pirate` nodes at once (`Lanes.turn_hostile`: same house models, hull tint and engine
  colour, `PATROL_HP` 45; the group hides, `g["away"]`, until you are GONE + 200 off), fight (`"fight_patrol"`) or
  fold away. Lines in `EncounterLines` (patrol_*). Check `tools/patrol_check.gd` (fails 0). Rules and numbers
  Claude's. **Skirmishes** (`scripts/skirmish.gd`, `Lanes.skirmish`; the coordinator's
  brief on the territory rules): in a contested system (`RunState.contested_by`, within its reach and `AROUND` (1000)
  past it, `Skirmish.around`) the holder's and the rival's warships fight within sight of the player, one at a time,
  15 s of flight after arriving and then every 60-120 s. Two or three a side (`Lanes.warship`: designs, tint, engines,
  45 hp; ordinary `Pirate` nodes, not lane groups), made 800 either side of a meeting point 380 ahead of the player
  (past GONE, so they fly in from specks), clear of planets by 260 and of suns; their own bolts (70% hit, 9 a hit);
  sized by FarSize like Traffic's ships. The player may join: Main's aim and bullets include them (`ships()`,
  `hit()`); at the end each side the player hit loses 1.5 a hit (at most 12) and the other gains 1 (at most 8), one
  logged line each. The side left flying gets `PUSH` 0.2 in that system's territory push (+0.15 if the player hit
  the loser); a fight left standing 75 s, or left behind by the player, breaks off with no winner; survivors
  `Traffic.depart`. Out of sight nothing is fought (the territory tick is the war). Check `tools/skirmish_check.gd`
  (fails 0; `--clip`): ~1500 frames a fight, static memory +4 MB while one runs (the house models). Numbers and the design mix Claude's picks.
- **The notice projector** (the user, 2026-12-23: "The only thing up top should be a little projector model, and it
  projects little hologram popup notifications, for any of the world notifications"): `scripts/ui/notice_projector.gd`
  (`NoticeProjector`, made by `FlightOverlay._pj()` in `hud.flight`). A small ceramic and bronze device hung from the
  top edge (`tools/build_projector.py`: `assets/models/projector.glb`, a 256 px atlas, `art/console/projector.blend`;
  about 55x27 px on any screen, under the notch on phones), drawn like the console (own world, console shader,
  redrawn only when its lens light changes). A notice lights the lens, a beam opens and a card unfolds downward
  (a785's `holo_screen.gdshader`, no new program; the beam drawn in slices so both edges fade alike). Rules (the
  coordinator's): one card at a time; urgent first, Shield down cuts in for 1.2 s; money and goods summed into one card
  that counts up; money losses show no card (the money panel flashes them); at most 3 waiting, the least important
  dropped, stale ones skipped; waits while a box is open, folds when flight is hidden. Every in-flight `Hud.toast` and
  FlightOverlay note goes there, in a few words beside its emblem or icon ("Vael took Sennet"), except a trader's
  spoken plea (the call line). An open card may cover the look-at label (the user: "It can just cover the planets names"). Held sideways the card is scaled so a
  unit is at least 0.5 px. Checks `tools/projector_check.gd` (burst, box, dock; `--clip` with `--fixed-fps 30`),
  stills `tools/projector_shots.gd`. Timings and words Claude's picks.
- **Decision: towed hands are one MultiMesh of camera-facing cards** (the user, relayed 2026-12-23: "The npc traders
  should be real traders, and should haul their hands behind them", "Your hand should be towed in a line behind
  you", "The cards following you should beangled slighly left right left etc"). `scripts/card_tow.gd` (`CardTow`,
  `Lanes.tow`). **The player's hand** (`run.hand`, up to 12) hangs in one line behind the stern, read from the chase
  camera as a column down the screen from the engines to the console, each nearer card over the lower part of the
  one before, like a column in solitaire (first card of the hand at the ship). The room is worked out on the screen
  (the band between the stern and `hud.console.top()` as a hand of `SIZE_OF` (3) would fill it: one card size and
  one spacing whatever the count, a touch larger toward you; a longer hand runs on down behind the desk, never shrunk
  or faded: the user, 2026-12-23, "The cards shouldn't shrink to show the whole hand its fine if they get hidden by
  the panel"; while the fuel bubble lights spice cards the spacing closes up so all are in view) and carried back into the world as link lengths; the cards hang on those
  links follow-the-leader, so turns swing the tail out like a train, a dodge whips it, a stop slackens it and a
  fold pulls it straight. Each card lies turned about the view axis left, right, left (`LAY`, ~9 degrees, plus a
  small fixed turn by its value) and shifted the same way so its corner peeks out; the turn belongs to the card
  (`_tilt`), easing to its new side when a card ahead leaves. A thin cable of light runs through all. **The cards turn** (the user, 2026-12-23: "The hauled cards need to rotate/ spin a little so we can see the backs too", then "The cards should always be slowly spinning, and then they should react to your turns or other things"): every card turns about its own long axis all the time, slowly and evenly (`SPIN_TURN` 7 s a turn, face and back alike), each place `SPIN_LAG` (0.6 rad) behind the one before so a wave runs down the line, each up to 7% faster or slower so they never fall into step; the back is the card back (`GoodsCard.back_tex`, the shader's `back_tex`, drawn where the quad is mirrored). What happens to the ship is weight on the cable (`_stir`): it pushes their spin, the last card most, and they ease back into the slow turn (`SPIN_EASE` 1.1/s). Turning spins them the way of the turn, harder the faster (the line already swings out on its links); speeding up quickens them, braking wobbles and slows them; a dash whips down the line card by card (`_kick`); folding spins them fast while the line is pulled straight, dropping out leaves them tumbling; a shield hit jolts down the line, a broken shield harder (Piracy's signals); a card joining, leaving or burned rocks its neighbours. Not answered (left out): passing close by planets, ships or a highliner's wave. The fuel bubble's lit cards and the opened hand turn them face on and still (`_calm`). Edge on, a card is a thin line lit in its suit's metal (the edge share rides in the custom data's z fraction). Traders' and pirates' lines turn `SPIN_TRADER` (1.25x) slower, stirred only by their own turns. Cost: the back picture (216x360 with mipmaps, ~0.4 MB of GPU memory, shared with the trade screen's), one texture read on back-facing pixels only, a few sums a card on the CPU; still one draw. `tools/tow_shots.gd --spin` films four short clips, straight, a hard turn, a dash and a fold (every 3rd frame at `--fixed-fps 30`). Numbers Claude's. Faded only at
  the lens, and while the encounter box or the swap view is open (it showed through their glass). The ship sits
  higher on screen for it (`Main.cam_below`, the camera's owner's). **Traders** tow their hands the same way, in a
  line a little below and behind the stern, card height `TRADER_CARD` (0.8) of the ship's length (FarSize sizes it
  with the model). Convoys and patrols tow nothing. **Loose cards** (`fly`): a trader's sold cards sink into the
  port's world when it is drawn near you (`sink`); wrecks and thefts use the same. One draw: a QuadMesh MultiMesh
  with custom data (rank, suit, scene, alpha) and `shaders/tow_card.gdshader` composing the card from the cards
  atlas, without names or prices, in GoodsCard's one look (house cards: ivory numeral, aged or court gold frame, the
  suit's wash fading to black in the middle, deep-coloured niche heads, plain white scene; keep the two in step). Why: the user's asks; one MultiMesh is the cheap way to draw many cards (one
  program, one draw); the shader is new because a card is built from several atlas regions per instance. Hooks for
  others: `card_at(screen_pt)` and `screen_cards` (the tapped hand), `hide_line`, `lit` (the fuel bubble dims all
  but these), `burn_into` / `card_arrived`, `line_of(key)` (where a line was drawn; Piracy's hits), `attached` and
  `drift` (ships towing out of the lanes, wrecks' loose cards); the line fades through a landing's roll. Stills
  `tools/tow_shots.gd` (`--clip`). Look and numbers Claude's.
- **Lane traders are the run's traders** (afd3's LaneTraders, `run.traders`): the first 48 plain trader groups
  (`g.lt`, `Lanes._mark_traders`) fly their trader's legs from its data: between ports `at` and `to`, (day - left) /
  (eta - left) of the way along their own leg (`_leg_route`: the straight way bent round solids like a lane, so
  they lift off and land like lane ships), hidden while in port; a new leg may hail again. Their hand is the tow's.
  The node carries `meta("trader", i)` when it hails (`Main.meet_trader`); other trader groups are plain lights that
  never hail. `Lanes._rt(g)` is a group's route (its leg or its lane): use it, not `routes[g.route]`.
- **Imperial patrols** (the user, 2026-12-23: "Sol should have its own territory as the emperor"; afd3's Data.EMPEROR):
  `Lanes.fleet_for` gives Sol and Corith (`Data.imperial_system`) Corith's design in `EMPEROR_ROW.col`; their
  stations are double wheels in Corith's dress. They keep the peace: they go after
  pirates near you whatever your standing, never a side's warship fighting you (`meta("kill")`), no skirmishes.
- **Piracy: every ship can be shot, and shields are all a ship has** (the user, relayed 2026-12-23: "You should be
  able to shoot other ships such as traders, if you kill them you can steal the cards, but shooting the cards
  destroys them as well (if you get their shields down)", "It should effect reputation (if detected eg in controlled
  space or seen by nearby ships) and yes pirates and patrols should attack this way was well, but the pirates
  shouldn't try to destroy your cargo just steal it", then "I think you should only have a shield gauge its just
  about protecting the cards, if you get hit without shields thats it"). `scripts/piracy.gd` (`Piracy`,
  `Lanes.piracy`); the rules side (standing, wanted, books, `shield_max`, `downed`) is afd3's RunState.
  **Your shield** is `run.shield`, the one gauge (no hull). It takes every hit, `SHOT_K` (0.55) of a shot's damage
  (a day-one band of three pirates takes a Drifter's 50 in 6.8-10.6 s on a still ship, measured), and refills after
  `RunState.SHIELD_WAIT` at `run.shield_regen()`. Its break (the coordinator: no full-screen wash, it drowned the
  controls just when the player must act): a short white-blue burst of the shield round the ship, "Shield down", then
  `GRACE` (1 s) in which nothing hits; red only at the screen's edges, between the top bar and the console's top
  (`_Eye.edge`, never over the desk or words), pulsing gently and fading as the shield refills, gone when it is full.
  Down, any hit on the ship or its towed hand is the last: `player_downed(by)` plays the hand leaving first
  (`DOWN_TIME` 2.6 s; since the fight rebuild it is played as one moment, below): card by card from the tail (`CardTow.cut_tail`)
  each flies to the nearest pirate (by "pirate") or burns; then `Main._wrecked(by)` calls `run.downed` (the pirates'
  book or the burn, the tow, the run's end if `RunState.END_ON_DOWN`) and the box. Enemy bullets carry `by`
  ("pirate", "patrol"). **The thieves can be hunted**: the new book is `Piracy.stolen`, the band flying on at
  `STOLEN_SPEED` (120) a game day toward `lawless_port` (a toast names it; `stolen_at()` where it is now) for
  `STOLEN_DAYS` (4); come within `STOLEN_MEET` (900) **while hunting them** (flying, nose within `HUNT_AIM`, 40 degrees, of where they are) and it
  is back 400 off, one skilled pirate towing your cards: kill it and they drift free. **After a tow, a calm** (the
  coordinator, 2026-12-23: a pirate waited by the port and robbed you again): the band that downed you is gone (it
  sets off on the robbery's day, so the tow's days carry it on, and it comes back only when hunted), and no band,
  bounty hunters or ambush comes for `Traffic.tow_days` (3) AND `tow_wait` (90 s) of flight (`after_tow`,
  `after_tow_calm`). `tools/rob_after_check.gd`: a band met the natural way downs you by a port, the tow, flying away
  (the thieves 400-680 m off stay away), hunting them (met), 100 s on (fails 0). Past the days it is sold there (`book_close`). **Skilled pirates dodge**
  (`_dodges`): a share of pirate ships (`SKILL_FROM` 15% on day 0 to `SKILL_TO` 60% by day 150; the stolen band
  always), when you are lined up within 200, now and then slip `DODGE_WIDE` (22) sideways over `DODGE_TIME` (0.35 s)
  on a smoothstep like the dash, always after a tell `DODGE_TELL` (0.35 s) before: an orange glow on the side it
  will go and an engine flare; 3 s before the next. Lane groups ease out of a moving highliner's way (`g.dodge` from
  `Gates.nudge`, eased back at 15/s, added in `Lanes.member_at`; a190's proposal).
  For the console's gauge: signals `shield_hit`, `shield_broke`, `shield_full`, `downed`, counters, `recharging()`.
  **Other ships**: a lane ship is peaceful until hit (aim never picks it). The first hit turns its group (`_engage`):
  warships into Main's hostile ships (meta "kill", "fac"), traders and freighters into fleeing victims here, each
  with a shield (a ring where hit, back after `NPC_REST`). Down, a hit on the ship kills it and a hit on a towed card
  burns that card (`run.traders.burn_card`). Main's hostile ships the same (`strike`: a shield as big as their hull
  was, then the next hit). A lone trader calls for help `CALL_DELAY` (3 s) after its shield falls (gold rings: the
  deed is seen) and once drops a card to be let go ("Take it. Let us go."). A killed trader's hand becomes a "wreck"
  book (`traders.lose`, `run.act(f, "kill", seen, s)`), drawn as glowing loose cards drifting by the wreck
  (`CardTow.drift`); fly through them to take them (`book_take`, as the hold allows); left `WRECK_LEAVE` behind or
  after `WRECK_LIFE` (60 s) they go to the nearest port (`book_close`). Pirate bands carry a small hand
  (`pirate_hand`) towed behind; killed, it drifts; escaped, it is sold at `lawless_port`.
  **Seen** (`seen_at`): inside a held system (a side's or the Emperor's), another ship drawn within `SEE_REACH`
  (420), or a trader's call. A seen deed turns that side's patrols within sight on you (`_answer`). An eye over
  the ship you are lined up on, only while firing there would be seen. Bounty hunters (two, "kill") every
  `HUNT_GAP` (90 s) of free flight while `run.bounty >= 1`. No pirate bands within 2500 of home in the first 5 days
  (`Traffic.SAFE_DAYS`, `SAFE_REACH`, the coordinator's call). Touch controls unchanged. Check `tools/piracy_check.gd`
  (a trader shot down, its plea and call, scooping; the shield, the grace, a band of three to downed; fails 0; `--clip` films the robbery from the first shot to the scoop and being downed).
  Numbers Claude's.
  **The fight on a phone** (the coordinator's brief, 2026-12-23, after the user called the first robbery film
  "complete nonsense ... just driving in a circle shooting"): `scripts/fight.gd` (`Fight`, `Lanes.piracy.fight`).
  After the usual targeting of chase-camera space shooters (a locked target ring, an off-screen arrow, a target
  picked in a cone ahead, aim help that leads and bends shots, a camera framing you and the target; no source
  documents Freelancer's or Everspace's own HUD):
  - **One target**: the hostile ship nearest the nose within 0.7 rad and 320 m, kept while it lives and is within
    480 m. A short tap on any ship drawn on screen picks it instead (`_input`, `ship_at`), a peaceful trader too, so
    you can choose to rob it. Firing on a marked lane trader hands the mark to the victim. The mark (`_Mark`, its
    own CanvasLayer): a ring round the ship as drawn (`screen_rect`: its box's corners projected), its shield as an
    arc right round the hull inside the ring (hits spark small on the shield where they land, not over the ship), an arrow at the edge of
    the play band when it is off screen. Markers' own ring is a03f647's (told to skip `fight.target`).
  - **Drawn large**: hostile ships and victims in a fight are scaled at least `K` (1.5) and enough to be `MIN_PX`
    (90) across on screen as measured each frame (`screen_rect`), at most `K_MAX` (8), eased (`fight_k`, `GROW` 4/s).
    A marked lane ship not yet shot is grown the same way through its meta `fight_k`, which `Lanes` multiplies into
    its size. rob_clip measures it every frame: 90 px in range, under 60 only in the 0.15 s it grows after the tap. Their towed cards keep their own size
    (the tow's `k`). Hit reach grows with the scale (`hit_reach`).
  - **Aim help** (`aim`, `bend`): your shots lead the target within 0.8 rad and 320 m and bend toward it at up to
    1.6 rad/s. An aimed shot passes over its target's own towed cards to the hull (`Piracy.hit(..., aimed)`): in a
    chase the cards stream back between you, and the shots burned the prize. Cards burn to shots fired with no mark.
  - **Raiders in turns** (`mark_for`, called by Main's `_step_pirates`): one makes a run at you (60% of its speed),
    and only it fires (`fires`: within `RUN_REACH` 170, nose within 0.7 rad, every `RUN_EVERY` 0.9 s); it breaks off
    to its side at 1.3 gaps or after 6 s, and the next sets off `HAND_ON` (1.5 s) before that or as the first nears,
    so there is no lull for the shield to refill in (it waits 3 s). The rest wait at stations 150 ahead, either side.
    `tools/band_check.gd` (a still Drifter in open space, nothing else about; bands of two and three from four
    sides): every run breaks the shield, ~10-12 s under fire (~16-18 s from the band showing at 300 m), longest lull
    2-3.4 s; fails 0. Before the hand-on, two of eight runs took 26-30 s (lulls of 4.7 s let it refill).
  - **No box opens during a fight** (the coordinator, 2026-12-23: a rule for the game): `Fight.in_fight()` (a
    hostile within 480, a victim, or being robbed) is read by `Traffic.in_fight`, which `Traffic._free` (every
    hail, inspection and pirate meeting) and Main's envoy offer (`_take_news`) wait on.
  - **Bands** (`Traffic._try_pirates`): two ships early, three from day 40 (`PIRATES_MAX` 3, spice convoys and
    pirate country included), and only in open space (`AMBUSH_OPEN`, 500 from any planet's or sun's surface).
  - **The robbery is a chase** (`Piracy._flee`): the trader runs nearly straight ahead of you at `CHASE_K` (0.72; you close to ~60-75 m) of
    your top speed, weaving `WEAVE` (0.3 rad), away from any planet or sun nearer than `OPEN_SPACE` (500). Its shield (`TRADER_SHIELD` 160, freighters 230) lasts ~4.7 s of
    your aimed fire on day one. When it breaks it pleads at once ("Take it. Let us go.", spoken in its side's voice
    through `Voice.say`) on a small hologram card in its house's colour that the ship projects above itself (the
    user, 2026-12-23: "They should project it above their head"): `Fight.say`, `_Plea`, the notice projector's look
    (`holo_screen.gdshader` mode 0) and a cone of light from the hull up through the target ring (mode 1, a785's
    `TalkBox.draw_cone`), in the encounter box's ornate frame (shape 2, a785's small-form settings: arch 8, notch
    8, glow 8 px, words 22 in; the cone meets the glass between the scoops). Centred over the ship, slid sideways only as far as the screen needs (50 units in from the
    sides), the cone leaning with it; near the top bar it goes as high as it may and the cone shortens to 14 units;
    only then beside the ship (the side away from its towed cards first), then below. It opens as a light at the hull,
    the cone rising, the card unfolding up from its lower edge (0.55 s), and folds back the same way; for
    `PLEA_SLOW` + 0.5 s, gone at once (voice stopped) when the ship dies or leaves; never touched; it may cover
    world labels (the user: "It can just cover the planets names, that's fine"); 34 units, 17 px at 360 wide. It drops a card, crawls for `PLEA_SLOW` (3 s), and no shot ends it for
    `PLEA_GRACE` (1 s); left alone `LET_GO` (5 s) it runs for good. Killed: fireball, flash and ring of fire, its
    cards hung in a ring `RING_R` (16) round the wreck (`_ring`), drawn in toward you as you near (`DRAW_IN`), then each flies in an arc to the tail of your line
    (`CardTow.fly`'s `arc`) with a small flash where it leaves and where it joins; loose
    cards are drawn `CardTow.LOOSE_H` (8 m) high.
  - **Patrols answer later**: a seen deed brings at most `ANSWER_MAX` (2) of that side's warships, `ANSWER_WAIT`
    (10 s) later, from out of sight ahead and to one side (`_answers_step`).
  - **Being robbed is one moment** (`player_downed`, `_downing`, `_Cine`): the game holds (Main's POPUP state,
    every shot cleared), the camera eases back to frame your ship and the thief (`_Cine`, process_priority 1000);
    ONE pirate comes to the middle distance ahead, large (1.3x its fight size), and throws a line of light onto your cable (`fight.beam`);
    the cards fly one by one but all in view (0.7-1.5 s) into a line behind it; it turns and flies off (from 1.7 s);
    the box at 2.6 s. Shot down by anyone else the hand burns card by card. Nothing of the line shows from then until that box
    has closed (`CardTow.gone_line`, set at the end of `_downing`, cleared in `Piracy._process`): the cards the
    rescue gives (`RunState.downed`) showed as a faint ghost of the hand under the ship as the box opened (the
    coordinator, 2026-12-23: "it must stay gone").
  - The camera (`frame()`, read by Main's `_follow_cam`; a785 told): up to 1.3x back with the target far, turned
    toward it at most 0.3 rad at 0.45 rad/s, eased in and out, never a swing.
  - Film: `tools/rob_clip.gd` (fake thumbs only: a thumb on the stick steers, a tap marks, fire is held; the ship's
    place and heading are set once, at the start behind a lane trader in open space; true speed; frames every 0.5 s in
    `half/` and every 2nd frame in `all/`; the trader is picked 1000+ from tubes and destinations; filming starts
    after 2 s with the camera settled and ends 1 s after the scoop; `ROB px` the per-frame size). `--downed`: being
    robbed (two raiders, your thumb steering gently, never firing; the shield set to 35% at the first hit so the film
    is short): attack, break, last hit, the line of light, the hand taken, the box. Clips of play are made only this way (the coordinator, 2026-12-23).
  Numbers Claude's.
- **Derelicts and distress signals** (the user, 2026-12-23: "We should add derelicts, sparking smoking ships in space
  with a random card to pick up", "Some pirates set them as traps", "And they show up on the map as distress signals"):
  `scripts/derelicts.gd` (`Derelicts`, `main.lanes.piracy.wrecks`). They replace Traffic's old wrecks (`MAX_WRECKS` 0;
  Main's board-or-leave box is unused). The run keeps `AT_ONCE` (5; was 4, then 8, then 6 (+17% in card_sim, over the +10% line; the sim cannot tell 5 from 6 in its noise, about 7 points; the coordinator's final for now: 5, traps 30%, these prizes, since a player won't take every one as the bot does, and money as a whole gets one balancing round once stations, derelicts and the desk have been played): the coordinator wants fewer wrecks with a real chance of something good over many with little, "the prize is the fun of it"; at most ~+10% to day-150 worth by afd3's card_sim, else 5) slots, each one derelict after another, rolled
  from the run's seed: a place in open space between two systems (`OPEN` 450 past every system's reach, `LANE_CLEAR`
  320 off the lanes, `APART` 900 from each other and so off each other's traps), a card, trap or not. Heard within
  `HEAR` (1900, about 11 days at a Drifter's cruise) of the ship; the first hearing in 45 s puts "Distress signal" on
  the projector. **A signal can usually be reached** (the coordinator, 2026-12-23, after a03f647 found most heard
  signals out of reach: heard from 3600, ~22 days, while one lasted 10-20 days): its life counts from when it is
  heard (`_on_heard`), the days to fly there at cruise x `REACH_K` (1.3) + `REACH_PAD` (3), times a roll of 0.85-1.35
  (the low end tight), within 10-`LIFE_CAP` (25). Unheard, a slot's derelict still falls silent on its rolled day (10-20
  days) and the next takes its place. Checked over 150 days of a random walk at cruise, three seeds, 6 slots: 12, 11 and 9
  heard (5 slots: fewer) (7 with 4 slots, 11-16 with 8), all reachable, lives 10-24 days, the nearest two 928 apart. `signals()` ({id, pos, left, life}, heard and live, never
  a trap flag) feeds the star chart (a03f647's beacons, a course is a point course); `nearby()` the radar. Built
  within `BUILD` (1050), sized by FarSize: a dead ship of the fleet or the houses' designs, `SIZE` 46 m, every
  material copied with its colour scorched and emission 0 (same programs), listing and tumbling, plates and cables
  adrift. **The look is `scripts/fx/wreck_fx.gd`** (`WreckFx`; the coordinator, 2026-12-23: "sparking smoking ships",
  unmistakable): smoke from two or three breaks, light not dark (dark smoke doesn't show on black space), warm by the
  fire and cooling to a grey-blue rim, a trail two to three hull lengths long, one MultiMesh drawn by the galaxy's
  billboard program (`wake.gdshader` mode 0, as the nebula puffs; `top_y` high so nothing fades near the camera);
  a flickering fire at each break; white-orange spark showers every 0.7-1.9 s thrown clear and falling off in arcs (a
  second MultiMesh), a flicker on the hull; a crackling arc between torn plates every 3.5-8 s (Fx streak plumes); a
  small flash inside; glowing torn edges and flickering windows on the hull; all only within `FX_NEAR` (420). Far
  off a smudge of smoke kept a few pixels across with blinks of orange. Not done: cut and burnt hulls in Blender
  (torn openings, missing pieces, scorch painted in): proposed, about half a day for three hulls and ~1.5-2.5 MB of
  download, no new program. A course set to a signal is cleared when it ends ("Signal lost"). One card turns beside it in
  a glow (a "drift" book drawn by CardTow's loose cards; a fresh card, not from the ports' stocks: afd3's yes); flown
  into it swings onto your line; a full hold leaves it there and shows "Hold full". Solid: the player is pushed off,
  free ships steer round it (appended to `Solids.near`).
  **Traps** (`TRAP_SHARE` 0.3, none near home before `Traffic.SAFE_DAYS`): a band of two (three after day 40) lies
  dark beyond the wreck as seen from where you came; taking the card or coming within `SPRING` (140) lights them and
  they attack at once, no hail and no box (a box never opens in a fight; an ambush doesn't talk). A trap burns as
  well at first glance, and from afar it is the same smudge and blinks (the coordinator, 2026-12-23: a player who
  looks two or three seconds can tell, one who rushes can't). Tells, always true, close up: one column of smoke, as
  big and bright as a real one's but too even, puffing exactly every `WreckFx.TRAP_PUFF` (0.3 s) with every puff
  alike; spark showers exactly every `TRAP_SPARKS` (1.5 s, the crackle's beat); no embers, windows, arcs, flashes
  or debris; a whole, clean hull (dimmed grey, no scorch); a faint red glint at each pirate's stern. The prize is rolled twice, the better kept. Card odds `RANK_W` (low common, J-A 2.7, 1.7, 1.0, 0.4: spices ~10%, the Ace ~0.5%). Cost: two wrecks near, ~+0.3-2 ms a frame at 390x844 on the desktop (measured with other runs loading the machine). Signals for sound: `spark`,
  `flash`, `taken`, `sprung`. `tools/derelict_shots.gd` (stills near, middling, far, a trap beside a real one;
  `--clip=take|trap`; `--time`). Look, rules and numbers Claude's.
- **Spice is fuel** (the user, 2026-12-21; DESIGN.md "Spice is fuel"): `RunState.fuel` / `fuel_max()` / `dry()` /
  `burn()` / `fill(p)` / `fill_cost(p)` / `tow_cost(d)`, `Data.burn`, `Data.SPICE`, `Data.spice_worlds()`,
  `Data.spice_markup(p)`, `Data.system_danger(s)`; Main burns it each flying frame (`_burn_fuel`) and offers the tow
  (`_offer_tow`, `nearest_port`). Only three planets (`"spice": true`) make it. Icon "fuel" (a glowing vial).
  **Three grades** (the user, 2026-12-22): `Data.SPICES` [1, 7, 8], Spice (Ochre), Rose (Ember), Azure (Cerule); a
  GOODS row's `grade`, `fuel` (tank units a crate) and `from`; `Data.spice_source(g)`, `spice_markup(p, g)` by
  `SPICE_CURVE`, `fuel_per(g)`, `is_spice(g)`. `RunState.fill` / `fill_cost` / `can_fill` / `fuel_grade(p)` share one
  walk (`_fill`): hold spice lowest grade first, then the grade cheapest per tank unit at that port. Numbers and sums
  in DESIGN.md "Three grades" (`tools/spice_sums.gd`). Pirates weigh every grade in the hold (`Traffic`, danger).
- **The economy and the galactic market** (the user, 2026-12-22: "there needs to be some kind of galactic market
  place panel, where you can see market place graphs of the economy"). How prices work (`RunState.price`): a good's
  base (`Data.GOODS`) x the port's lean (cheap 0.55, dear 1.75, spice by `spice_markup`) x the port's own factor
  (each day pulled 5% back toward 1 and nudged up to 4% at random, kept 0.4-2.5; each unit you buy there raises it
  2.5%, each you sell lowers it) x the good's galaxy-wide `mood` (since 2026-12-22: shared by every port, each day
  pulled 3% toward 1 and nudged up to 3.5%, kept 0.65-1.5, so goods trend over weeks; without it the mean over sixty
  ports was flat). Traffic and events do not touch prices. Runs are not saved (only the best score), so there is no
  old save to keep. **History** (`scripts/market_history.gd`, `RunState.history`): every port's price of every good
  once a day, recorded at the end of each market tick; a new run first runs the same tick `MarketHistory.PAST`
  (120) days before day 1, so the graphs open on a real past (~150 ms at start on the desktop; ~0.6 MB at most).
  **The panel** (`scripts/ui/market_panel.gd` `MarketPanel`, `scripts/ui/market_graph.gd` `MarketGraph`,
  `Hud.open_market(g)`): from the star chart's graph key (the user, 2026-12-22: "The market button should be on the
  map screen instead"; it was on the flight top bar, then a port tab, taken off 2026-12-23: "I thiught ainsaid the market
  button should be on the map screen"), only there. Over the chart it
  holds the game and leaves the chart as it was under it; a port row's course key there closes the market and shows
  the route on the chart (`MapUI.course_on_chart`, `Main.set_route(..., false)` keeps the chart open). Goods keys with a count badge for what you carry; an overview of every good ranked by
  its 14-day move with 30-day lines; a good's galaxy-wide mean as a large graph (30 d, 90 d, all), every port best
  first (dearest first when you carry it, a gold price above what you paid; to buy, only the ports that sell it), days away by the chart's planner, a tap
  adds a port's line (three at most, blue solid, orange dashed, aqua dotted: the dataviz skill's validated dark
  slots), its course key calls `MapUI.course_to`; touching the graph shows that day's prices. Today's point is the
  live price, so the graph ends at the shop's price. Prices are seen live everywhere (Claude's pick, the
  coordinator's default). The frame is a plain flat box (`MarketPanel._frame`) until the panel art is approved.
  Movers proposed, not built (far-reaching, the user's call): traffic trades moving prices, distance from a good's
  source, events (raids, shortages). Layout and numbers Claude's.
- **Decision: one panel kit for every panel** (the user, 2026-12-22, of `art/concept/ui/02_guild_panels.png`: "The ui
  concept is fine"; the coordinator's brief: build it as the one kit, retire the wood, corners plainer and heavier than
  the picture). `scripts/ui/kit.gd` (`Kit`): pale cracked ceramic frame with heavy plain bronze corner brackets,
  bronze lip, near-black glass with a thin amber line (`frame`); a glass well (`inset`); slots plain and lit
  (`slot`, `slot_on`); buttons bronze, main (teal glass), pressed, off, the open tab (`btn`...`tab_on`); round
  buttons; the approve seal, an octagon (`seal`, teal `seal_on`); bar back and a segmented amber fill (tiled);
  a divider. Our own art, drawn by `tools/bake_kit.gd` (signed-distance shapes painted in layers, lit from the top
  left; nothing cut from the concept) into ONE atlas `assets/ui/kit/kit.png` at 2 texels per UI unit
  (`Kit.DENSITY`), plus a 128-unit backdrop tile `back.png`. Both import as plain Images (`importer="image"`) and
  `Kit` makes one mipmapped ImageTexture with `set_size_override` to the size in units, so regions and patch margins
  are in UI units while the art samples at 2x; roots that use the kit set `TEXTURE_FILTER_LINEAR_WITH_MIPMAPS` (390-
  wide phones draw it at ~0.27 px a texel). `Kit.PIECES` (region, patch margins, content margins) is shared by
  the baker and the game: change it, rebake, `--import`. Texture memory ~3.9 MB (atlas 1024x640 + mips, back 256 px);
  the retired skin pictures are no longer loaded. `Skins.theme(skin)` builds every variation from it (Button,
  BuyButton = main, SellButton, Tab, Bay, BayPanel, SlotLit, Inset, RoundButton, Seal, PanelContainer, ProgressBar,
  HSeparator), so every panel on a Skins theme moved at once. **The local look stays** (the user's "reflect the local
  to some degree"; the coordinator: tell the kind of world at a glance): each skin has its own repaint of the
  same pieces, `kit_<skin>.png` and `back_<skin>.png` (`Kit.SKINS`, `Kit.atlas(skin)`, `Kit.box(..., skin)`), made by
  the baker's `_variant`: every pixel's brightness through the skin's ramp (`LOOKS`: glass, metal, ceramic), the amber
  lines turned to its edge colour, teal and the bar fill kept, shapes unchanged. Desert (the plain `kit.png`) warm
  sand, bronze and amber; glass icy blue-white with an ice-blue line and a deep blue backdrop; iron cold steel with
  hazard orange. `Skins.PAL` keeps `tint` / `metal` (now white: the colour is baked), `back` (the backdrop's light)
  and `glow` (the holograms' accent). A skin's atlas loads when first shown, ~3.5 MB of GPU memory each. Every glass area keeps 12-16 units clear inside (the content margins in `Kit.PIECES`). Also on the kit:
  the market panel (frame in the skin's ceramic, the graph in a well), the chart's keys (amber symbols), card (set
  course the main teal action) and legend (a well), the title's play disc (`round_main` scaled whole), the end
  card (restart the main action), the ship viewer, and the top bar's keys and hull bar (`Skins.theme("desert")` on
  it, an amber line under the strip). Each keeps its old look for `--ui-v1`. `tools/panel_shots.gd` takes stills of
  every panel (old with `--ui-v1`). **Not applied, waiting on the user**: the flight console's materials moved toward
  the kit (bronze shells and trim, amber foot strips, teal only on usable keys; tints and glows only, no geometry):
  `tools/console_kit_look.gd` makes the still, now beside proposed. The galactic market held sideways runs in two
  columns (`MarketPanel._layout`: keys and the graph left, the overview or port list right); its graph gives up
  height on short portrait screens. Amber on dark for text; teal (`buy_text`, the main-action glass, the seal) only for the chosen or
  confirming thing. The wood, glass and iron pictures and `tools/bake_ui.gd` are retired (`Skins.theme_v1`, not
  called; the port's valance is hidden). `-- --ui-v1` on any run builds the old theme, for before-and-after
  pictures. `tools/kit_sheet.gd` draws every piece stretched (`--skin=`). The trade screen: no wells (the cards float over the
  world), cards `BayPanel` slots (`SlotLit` while pending), deny a `RoundButton`, accept the `Seal` on the deal row.
  **The glass is see-through** (the user, 2026-12-22, drawing a horizon across the ports: "It should be semi
  transparent to show the planet beneath"): the baker gives the glass of `frame`, `inset` and the slots an alpha
  (`GLASS_FRAME` 0.62, `GLASS_INSET` 0.33 (was 0.5, so the planet shows more), `GLASS_SLOT` 0.7: names and
  prices on a slot read over the brightest world, Glacis); the lines painted on it, the ceramic, bronze, brackets, buttons and the seal
  stay solid. So every panel on the kit shows what is behind it (flight's end card, the chart's card, the encounter
  box too). The galactic market's dim is 0.3 (was 0.7). Look and numbers Claude's.
- **Decision: the port shows the world it is on** (same ask): the port's opaque backdrop tile is gone (`PortUI._bg`
  keeps taking the taps, drawn only with `--ui-v1`) and `scripts/port_view.gd` (`PortView`, a child of PortUI) sets
  the camera while docked: over the docked spot moved round to within `SUN_NEAR` (35 degrees) of the sun-facing
  point, looking along the horizon with the sun to one side. The pose is solved from the screen's shape and field of
  view (`PortView.solve`), not tuned per world: the planet's angular size is chosen so its edge drops `EDGE_DROP`
  (0.15 of the height; 0.2 held sideways) from the crest to the screen's sides, as the user drew, and the tilt so the
  crest sits just under the trade screen's deal row (`TradeExchange.split_y`, the row's foot, so the planet's name
  stands on the planet; 0.57 on other pages), so every
  planet size, moons, gas giants and stations come out alike. Eased in from wherever docking left the camera (the
  landing's end) over 1.6 s and, after undocking, out over 1.2 s into what the chase camera wants each frame while the
  lift-off plays; skipped while the title glides into the port. It runs after Main (`process_priority` 1000) and only
  writes the camera (and hides the docked ship, which stood over the page, until undocking, and the docked world's
  satellites and stations, `_clear_sky`: one drifted through the cargo on Earth): the hook agreed with the landing's
  owner, no change to main.gd. Undocking snaps the chase camera; when that comes after PortView ran in a frame, a
  `frame_pre_draw` hook puts the docked view back for that frame. `--ease` (with `--land`) logs the drawn camera's
  move and turn per frame through the landing and ease in, and the lift-off and ease out, flagging any frame over 3x
  its neighbours: none at Zahra and Glacis (2026-12-23; largest steps 2.3 m / 1.3 degrees in, 3.5 m / 4.6 degrees out
  while the lift-off climbs). Measured (390x844, desktop, vsync off): docked 3.4-3.7 ms a frame, GPU
  0.72-0.76 ms, against 3.1 ms / GPU 0.76 with the old opaque port (the 3D scene drew under it before too; no traffic
  runs while docked). `tools/port_view_shots.gd` (`--at=Zahra,Kesh --tab=2 --land --ease --bare --time --list`) takes the
  stills. Numbers Claude's.
- **Decision: the port screen is built over frames on the approach** (the coordinator, 2026-12-23, option 1 of three;
  method and numbers Claude's; the full record is in `PortUI`'s header over `build_step`). A shell (the tap-catching
  backdrop, body, frame and PortView) is always there; the pages come in pieces, each a few ms on the desktop
  (`PortUI.build_step(usec)`, `built()`, `free_pages()`), and TradeExchange, TradeDesk and HoloStage step themselves
  (`build_step` / `goods_step`, their owners' code). `PortUI._warm` starts them `WARM_SECS` (6 s) out from any port at
  the speed flown (at least `WARM_NEAR` 260 from its surface), at the title, on a dry tank or Piracy's `downed` (their
  boxes give the time), and while landing or docking at a station; `open()` finishes what is left at once. Freed only
  `FREE_FAR` (1200) from every port for `FREE_WAIT` (8 s), so a planet and its station never rebuild. Anything that
  reads the pages must check `built()` (or `_exchange != null`) while flying. Measured in flight at 390x844 on the
  desktop: the pages are +4.7 MB of Godot's count, +3.6 MB of textures and ~570 nodes while hidden, all given back
  when freed; the whole build ~50-60 ms over ~14 frames (most pieces under 4 ms; the goods' palette and models are
  read on a loader thread; left: one exchange phase ~20 ms in the tree, the desk's first upload ~11-27 ms); docking
  with nothing built ~90-155 ms. The retired stall's bays and holograms and the old
  yard's rows are no longer built (`scripts/ui/retired/port_ui_retired.gd.txt`). `-- --port-now` builds it at start.
- **Decision: goods cards are space tarot cards** (the user, 2026-12-22: "The item cards need to look more like
  space tarot cards"; approved 2026-12-23: "The cards looks great", so the style is locked: change it only on their
  word). `scripts/ui/goods_card.gd` (`GoodsCard`, a Control, 3:5) draws a card from ONE baked atlas,
  `assets/ui/cards/cards.png` (1024x1176, imported as an Image, mipmapped in code; ~4.5 MB GPU): the dark card, an
  engraved frame in white tinted by the world's metal (`metal`: gold desert, pale blue glass, steel iron), its
  blurred glow when lit, and one engraved scene per good in the arch window (sun and rising grains by spice grade,
  moon over waves, copper sun and veined mountain, threads to a star, cogs in an orbit, a prism's rays, the eye over
  an altar; a constellation for any other good). Text is drawn live (name with grade lozenges, price, a count badge
  top left, the deal's +n/-n in teal top right). States: NORMAL, PENDING (lit), DRAGGED (bigger, tilted), SHORT
  (dimmed). The good's hologram stands in the window where `GoodsCard.model_spot(g)` says: fitted by the model's
  own size (read from its glb) to at most half the window high and 0.8 of it across, foot near the floor, so tall
  models stand lower and the scene's crown (eye, sun, star) stays seen. Each scene keeps its emblem in the top
  third for that reason. Bake: `tools/bake_cards.gd` (needs a window), then `--import`; sheet: `tools/card_sheet.gd`
  (all nine, true phone size, states, metals; `art/cards/card_sheet_v2.png`). Hook-up into the trade screen is
  the trade screen's owner's (`TradeExchange._build_tile` / `_lit`). Art, scenes and numbers are Claude's picks. **As a playing deck** (the user, 2026-12-23: "the spice should be like, a fave card you know? A 2 is a low value common commodity, higher are rarer like gold or relics", then "The suit should instead be the faction, maybe lets make only 4 factions", the four approved): `deal(suit, rank)`; each rank is a good (`RANK_GOODS`, the same order as `Cards.RANK_GOOD`: 2 Water, 3 Labor, 4 Salt, 5 Ore, 6 Glass, 7 Silk, 8 Organics, 9 Xenon, 10 Relics, J Ochre, Q Amaranth, K Cerule, A Solferine; the joker is Contraband; "Get rid of grain", the user, 2026-12-23: Labor, a miner's silhouette, took the 3 and Grain's atlas slot, `Data.GOODS` row 10, at the 3's old price, Salt the 4 at the 4's, so values by rank are unchanged; Grain's model is in `art/goods/retired_deck_v1/`, its icon `assets/ui/goods/grain.png` unused, its scene in the baker unbaked), the suit a house (`GoodsCard.SUITS`: Ossuren, Vael, Karst, Nacre; THE one table of name, frame metal and jewel accent, with the emblems in `bake_cards.gd` `_emblem` by the same index), so a flush is one colour. Rank and emblem sit in the left 30% (what a fanned hand shows). Frames step up: plain 2-9, inner border and beads at 10, courts with a pointed canopy, pillars and a crown over the top edge (J spire, Q crescent, K five points, A halo), the Ace rays and fans. **The final deck** (the user, 2026-12-23, relayed: "The new space should replace relic as a face card", "Replace parts with salt", "Instead of medicine it should be organics, and instead of gold it should be xenon or some other more fun exoctic element"): Relics drops to the 10 (its frame and crown follow the rank), Carmine (Karst's spice) is the Ace, Parts, Medicine and Gold are retired. New scenes (`_organics`: a seed opening into roots and spirals under a ringed moon, cells like a star chart; `_xenon`: an atom as a solar system, discharge between two coils, lilac kept off Azure's teal; `_carmine`: a crowned black sun in a crimson corona over a rising storm of grains) took the atlas slots of Parts, Medicine and Gold (their scene functions stay in the baker, unbaked). New goods v3 models in those goods' palette cells (6, 12, 13): a sealed growth vessel (green liquid, pale pods and tendrils, a glowing polyp), a xenon tube in a dark cradle with copper coils (`vein_mat`: only branching filaments glow), blood-red near-black crystals hovering in an obsidian reliquary under a gold halo (their light baked on the posts, `LIGHTS`). The old parts, medicine and gold glbs and the palette as it was are in `art/goods/retired_deck_v1/` (the old glbs would show wrong colours against the new palette). Scenes, models and colours Claude's. Sheet `card_sheet.gd --final` (`art/cards/deck_final_v1.png`: the thirteen in Nacre, the four spices large in Karst, 10 to Ace in Vael, Carmine and Xenon in every house). Atlas 1024x1176. Sheet `tools/card_sheet.gd --deck` (`art/cards/deck_sheet_v2.png`). Mapping, looks and numbers Claude's. **Corner niches** (the user, 2026-12-23: "The suit needs to be in the top right and fit the tarot aesthetic", "the card design needs to integrate the number and suit seemlessly not just placed on top"): two tall niches are built into the frame's top corners (`NICHE_L` / `NICHE_R`; the frame's lines are erased inside them, `_erase`, the arch springs from their inner sides, the window's posts stand on their pointed feet, courts' crowns are tied to them by a beaded line). Left: the rank alone, an engraved numeral (Cinzel, OFL, `art/fonts/`, used only by the baker; `numeral_rect`) centred where the right roundel is, over the same pendant as the right. **One emblem per card** (the user, 2026-12-23: "Why do they have the suit twice"): the small bold emblem (`emblem_small_rect`) shows only on a card set `covered` (under another card, its right side hidden), fading in (`covered_k`, 0.18 s) on the left pendant on a bed of the dark card; the trade screen sets it on every card of an overlapped row but the last or raised one. Right: the engraved faction emblem (`emblem_rect`, in colour) in a roundel over a pendant. The scene never shows behind them (the dark card is drawn again over them). **House colours** (the user, 2026-12-23: "The blue should be deeper, and the pink more purple, the red more maroon"): Ossuren old gold, Vael sapphire with silver, Karst maroon on black steel with an ember accent, Nacre amethyst with pearl. Coloured foil with a lit edge: each `SUITS` row has `deep` (the wash over ground and plate, `tint` at its strength, the emblems' bodies) and `metal`, a lighter tone of the same hue for lines, numerals and name; glow only when pending or dragged. Parted by lightness too (metal brightness Ossuren 0.77, Nacre 0.76, Vael 0.48, Karst 0.4); checked in greyscale and simulated deutan/protan (`art/cards/suits_cvd_v2.png`): maroon goes dark olive against the lilac, sapphire stays saturated against pale lilac, and the emblems' shapes carry the rest. Sheet `card_sheet.gd --suits` (`art/cards/suits_sheet_v2.png`). Trade cards show the count in the left niche and the deal's +n in the right. Sheets `card_sheet.gd --tarot`, `--big`, `--flush`.
- UI is built in code in `scripts/ui/`. Use `set_anchors_and_offsets_preset`, not `set_anchors_preset`, on fresh
  controls (the latter keeps their zero size: the port list came out empty).
- **Decision: two type roles from one place** (the coordinator, 2026-12-23: the user asked "Is the new font in yet";
  Metamorphous is the coordinator's pick and Claude's until the user chooses; Guild Roman and Audiowide are the other
  candidates). `scripts/ui/fonts.gd` (`Fonts`): `Fonts.display()` for names, planet and house names, headings, button
  and option words, notices and the deal's value; `Fonts.text()` (Rajdhani) for sentences, prices, money, days and
  counts. No other script preloads a font file for drawing (the Guild runes and the baked title and card numerals
  aside). `Fonts.FACE` switches the display face for the whole game; `-- --display-face=guild_roman|audiowide|rajdhani`
  does it for one run. `Fonts.dsize(n)` is the display size whose cap height matches Rajdhani's at n, never taken under 34 units (Metamorphous
  0.86; still ~15% wider, so names that can run long shrink to fit). `Fonts.use_display(control, n)` for Labels; the
  Skins theme gives Buttons the display face and has a `Display` Label variation; RuneText takes `face` (the event
  box's name and house). Metamorphous's figures are old-style and it has no lining set, and its licence reserves its
  name, so the game carries a renamed copy, `assets/fonts/SiroccoDisplay-Regular.otf` (115 KB,
  `OFL-SiroccoDisplay.txt`), with 0-9 and `. , : % + /` and the times sign unmapped: a number in display text
  falls back whole to Rajdhani (the display face's fallback), never half and half. Guild Roman's and Audiowide's figures
  are lining and stay (`GuildRoman-Bold.otf` 43 KB, ours; `Audiowide-Regular.ttf` 70 KB, `OFL-Audiowide.txt`).
  Metamorphous is thin beside Rajdhani Bold and was lost on bright grounds at phone size (the coordinator, same day),
  so `Fonts.WEIGHT` emboldens it (a FontVariation, `variation_embolden` 0.6) and `Fonts.STEP` sets its sizes one
  step (8%) larger, through `dsize` and the card names. Claude's pick after thin, 0.6 and 1.0 side by side at 390x638:
  1.0 fills the letters' holes. `-- --display-weight=<w> --display-step=<k>` try others for one run.
  Made by `tools/font_strip_figures.js` (opentype.js; glyphs kept, only the character map and names changed). Roles and sizes Claude's.
- **Decision: the trade screens are a local bazaar with goods holograms** (the user, 2026-12-21: "The trading ui needs
  a lot of work", "you cant scroll the ships menu", picked a bazaar look that "needs to reflect the local to some
  degree", "shouldnt use that exact layout just the vibe" of `art/concept/ui/01_bazaar_skins.png`, then "little 3d
  models that are colored holograms", "the holograms should be full color"). `scripts/ui/port_ui.gd`: a header plate
  (planet, day, money, the hold as one bar coloured by good), one page per job, then tabs (shown shipyard, trade, ships: trade in the centre, the user's drawing; still tab 0 trade)
  and launch along the bottom (the user, 2026-12-23: "the different shop buttons should go on the bottom"; held
  sideways they stay at the foot of the right column). On the trade page the name row is hidden (the name stands on
  the planet) and money and hold preview the pending deal, red when short (`PortUI._refresh_header`). Market: a stall of bays (2 across, 4 held sideways), each with its good's buy (up) and sell (down) price and
  how many you hold; tap a bay to pick, then the dock's big sell/buy buttons trade one, faster while held (0.4 s,
  then quicker repeats). Shipyard: four upgrade rows, repair only when hurt. Ships: one hull at a time, solid and
  turning, stepped by arrows or a sideways drag on its view (one hull per drag), stats against yours (tick = your
  ship); hulls not `Data.for_sale` are hidden unless you fly one. Held sideways: page left, header/dock/tabs right,
  and the whole port scaled so a UI unit is at least 0.5 px (`Skins.zoom`; the 720x1280 base made it 0.3 px, 9 px
  text). Widgets are built once and updated in place (`refresh`; `rebuild` kept as its old name for callers).
  **Skins** (`scripts/ui/skins.gd`): a Theme per skin from baked pictures in `assets/ui/skins/<skin>/` (9-patch frame,
  bay, plain/buy/sell plates, tiling pattern, valance; `tools/bake_ui.gd`, then `--import`) and a small palette;
  three skins: desert (carved wood, gold, carpet, cloth awning), glass (silver, teal glass, caustics), iron (black
  steel, rivets, hazard orange). Which a market wears: `Skins.SYSTEM_SKIN` by system name (Vael, Nacre, Lirr, Rhime
  glass; Karst, Rusk, Sable iron; the rest desert: Claude's first mapping from the house colours, to redo when the
  houses get their own skins). The encounter card (`popup_ui.gd`) wears the last market's skin; paying shows a minus
  on a sell plate, fighting a red plate. Font: Rajdhani Bold (OFL, `assets/fonts/`), 34 units by default, nothing
  under 32 (17 px on a 390-wide phone); taps at least 96 units (52 px). **Goods holograms**: low-poly full-colour models
  (`tools/build_goods.py`, Blender: `assets/models/goods/<good>.glb` by lower-case good name, a crate for any good
  without one; colours painted into ONE shared palette texture, `goods_palette.png`; `.blend` in `art/goods/`),
  drawn by ONE shader, `shaders/hologram.gdshader` (the model's colours a little see-through, scanlines, flicker, a
  rising sweep, an edge glow; modes for the projector disc and beam in the skin's glow colour); optional per good, both in `HoloStage` by model name: `RIM` a warm rim light on the parts the glb marks in its colour attribute (`build_goods.py` RIM; the shader's `rim_k`, 0 off) and `SWING` a to-and-fro swing about the front instead of turning round (Labor's miner: a silhouette, read in profile, 35 degrees either way), all in ONE
  SubViewport over the stall (`scripts/ui/holo_stage.gd`, `HoloStage`; an orthographic camera, each hologram placed
  over its bay's spot every frame). The ships page uses a second HoloStage with the hull solid and lit. Why: the
  user's asks; one view and one shader program keep a phone to one extra pass and one compile. Alternatives: a
  viewport per good (what the old hull list did, seven passes), painted 2D icons (the brief before holograms).
  Layout, skins, art, numbers and the mapping are Claude's picks.
  **The market page is an exchange** (the user, 2026-12-22: "one side shows the items in your cargo hold and the other
  shows the shops items and you can drag back and forth and then approve the exchange"): `scripts/ui/trade_exchange.gd`
  (`TradeExchange`, `PortUI._exchange`). **Hold above, shop below** (the user, 2026-12-22: "Can we have the divide of
  cargo / shop be horizontal instead", then "your cargo is on top, and the planets items below, as they should be on
  top of the planet begind th ui"; `HOLD_TOP` swaps them). Since 2026-12-23 (the user): no wells round the halves
  ("the item cards shouldnt even have the containing box, the item cards should just be on top of the planet"), the
  cards float over sky and planet; tall 3:5 cards ("space tarot cards": each card a `GoodsCard`, below, the model
  standing at its `model_spot`; all card set-up is in `_build_tile` / `_lit`); the deal row on the line ("The accept and deny buttons should go
  here, and then the deal value in the middle"): deny, the value (+ green earns, - red costs), accept; the totals bar
  under the page is gone, its facts in the header's preview; the planet's name on the crest just under the row ("The
  planet name should also be at the top of the planet just below the dividing line"). Page, top to bottom: header,
  cargo (one row of cards, scrolling sideways past three with the next one peeking), deal row (`STRIP_H`; its
  line broken either side of the value, which is large), the amount row (`AMOUNT_KEY`), name (`NAME_H`), the shop (two
  rows of three, one larger row for three or fewer, a short row centred under the full one; `_share`, `_lay`), a
  gap, the tabs. A
  tap moves one across; an up or down pull carries it (down sells, up buys), a sideways pull scrolls (`DRAG_START` /
  `SCROLL_START`; the ScrollContainer's own drag is off, so one rule decides for touch and mouse); a drop counts
  anywhere past the line. While carried the whole card rides above the finger with its model in it (`_lift`, a second
  GoodsCard under the models, kept on the page), the one at home waits faded, the line glows and the cards of the half
  it would land in brighten. The good last moved gets its picture, - count + and all in the amount row under the deal
  row (its room kept while nothing is pending, so nothing jumps; it covers no card). Plus, a tap or drop and all stop
  where neither money nor space allows another, counting what the deal sells (`_fits`); a deal forced past that
  still shows short and accept refuses. Held sideways the halves stand side
  by side, hold left, the deal row upright between them, and the axes swap. The row layout before is retired in
  `scripts/ui/retired/trade_exchange_rows_v1.gd.txt`. `quote()` and `approve()` are `RunState.quote_deal` / `trade_deal` (the rules
  live in RunState, apart from the screen, in case trading becomes a card game), which walk sales then buys in its
  own order, so the sum shown is the trade and splitting changes nothing; accept checks the totals first, so it never
  half finishes. Opening the port (`open`) drops what is pending. The old stall (bays and the buy/sell dock) is
  retired: still built, never shown. `tools/trade_shots.gd`: stills (nothing pending, costs, earns, can't afford, mid
  drag, full hold) plus a fake-touch run (buy, sell, mixed, drag back, the amount keys, deny and accept, a drag ending
  on launch, the shelves, a full hold, scroll, short of money, split vs whole, each spice grade). The amount control,
  rules and look are Claude's picks.
  **The entrance** (the coordinator's brief, 2026-12-23, after the user's "when you land we need to have the shop ui
  animate in slickly with effects"): `TradeExchange.enter()` plays when the port opens on the trade page, over
  `ENTER_TIME` (1.2 s, the one number for its speed: every beat is a share of it). Beats: the ship glides in and its
  doors open (PortUI, 0-0.45, only while the HoldView scene is on); the deal line draws out from the middle with a
  glint on each tip (0.15-0.45); deny and accept lock in at its ends with an overshoot (0.42-0.58); the name fades
  up (0.4-0.6); the cargo cards slide out of the hold into their places (from 0.3, 0.04 apart); the shop's cards rise
  from the planet 60 ms apart (from 0.45), turning to face with an overshoot, rising face down and turning over (`GoodsCard.flip`, the card back; not on a quick tab return; no hologram while the back shows), the engraving lit as they come, dust in
  the world's colour, the model flickering in (`_holo_k`); the tabs rise last (PortUI, 0.8-1). A tap or drag during
  it ends it at once and counts as the press it is (`_input` calls `finish()` before the GUI picks the control).
  Launch on the trade page plays it backwards over `LEAVE_TIME` (0.6 s) and then undocks; coming back from another
  tab plays it in `ENTER_TAB` (0.25 s). The deal's payoff (`approve`): each traded card flies over the line
  (`CROSS_TIME` 0.45 s, a copy carrying its model; the card it lands on waits faded), sparks where it crosses, and
  the value on the line counts to nothing; with the HoldView scene on, the money on its strip counts from before to
  after (`paid`). Only movement, scale, fade and the baked glow sprite (`assets/fx/glow.png`, added, on one
  `_Fx` Control): no shader, no full-screen effect, no layout work (cards move from their `home`, set by `_lay`).
  `cue(what)` marks each beat for sound (doors, line, lock, name, card, berth, tabs, leave, cross, land).
  `tools/entrance_shots.gd`: stills frozen part way (default), `--time` (worst frame through entrance, deal, tab and
  leave at 60, 30 and uncapped: 2026-12-23 at 390x844 on the desktop, 60 fps one 34 ms frame at the start, else
  17 ms; 30 fps at most 35.5 ms; uncapped at most 7.5 ms entrance, 8.3 deal, 13.3 leave with the lift-off), `--clip`
  (frames of a landing, a deal and leaving; run with `--fixed-fps 30`). Beats and numbers Claude's.
  **The ship and hold over the cargo** (`HoldView` v2, the hold agent's) is OFF since the user, 2026-12-23:
  "Havjng your ship up here doesnt make sense after you land" (`PortUI.HOLD_SCENE` false: the plain header is back, the
  cards float above the line, no rail or clamps, HoldView is never made; the money on the header shows what you have
  while a deal is pending and counts to the new sum after accept). When it was on: on the trade page held upright, the header's frame and
  readout rows hide (its strip reads money, hold and tank; the fill key stays), `layout(area)` gets the header and
  the cargo half (everything above the deal line), the cargo cards hang in its `card_rect()` at its card height
  (`TradeExchange.set_bay`; past the row's width they scroll as before), and each frame
  `set_hangers(TradeExchange.hanger_xs())` puts a clamp over each card shown. Its doors open with the entrance
  (`set_open`), and the money on its strip counts after a deal.
  **Retired (the user, 2026-12-23, crossing out the ship and strip on the stills: "Havjng your ship up here doesn't
  make sense after you land")**: you have landed, so your ship can't hang in the sky over the port. Kept on disk,
  not to be shown: `scripts/ui/hold_view.gd` (v2 plus an unfinished polish pass: the ship lit as on the ships page
  with the scene's ambient skipped, a bay fitted into the flank with doors folding out, crates, a light cone, a
  bronze rail on two arms spanning the hand, a smaller idle engine glow, a slow drift), `tools/build_hold.py`,
  `assets/models/hold/hold.glb`, `art/hold/hold.blend`, `tools/hold_shots.gd`. `PortUI.HOLD_SCENE = false` turns
  it off (the port's owner's switch). v1 (a bay box over a hidden hull) was rejected before it.
  **Turned over: the planet on top, your hand near you** (the user, 2026-12-23: "The planet being on the bottom for
  trading seems backwards, when you click land, it should flip upside so the planet and its hand come down from the
  top, which feels more natural for a card game"; it replaced their "your cargo is on top, and the planets items
  below"). `TradeExchange.HOLD_TOP` false, `flip()` while upright: top to bottom the planet's name (`TOP_SAFE` 40
  down; the user: "Planet name goes up top"), its cards (taken ones come down toward the line), the deal row, your hand
  standing in its tray on the lip, PortUI's header as the tray's lower rim in ONE row (the sets key, money, the tank,
  the sort key; the hold's count is the lip's lamps, the day is off this page; your emblem and parts small on the lip's
  ends; `PortUI._header_under` moves it under the page on that page only), the tabs (88 units).
  **One card size** (the user: "we should try not to change the card sizes, they should all be the same size";
  `TradeExchange._fixed_card_h`): planet's cards, hand and cards going either way share one height, worked out from
  the page's size only (the largest at which the planet's six, two rows overlapping `ROW_OVERLAP` 7%, and a full hold
  of `HAND_MOST` 12 fit: one row at `MIN_STEP`, or two rows, the back one showing `BACK_SHOW` 0.32, where that
  buys a bigger card), so no deal, port or hold size changes it; fewer cards are centred, a wide hand overlaps more.
  Measured: 125 px tall at 390x638, 124 at 360x640, 168 at 390x844 (two rows past 9 cards). Cards being sold lie in
  front of the planet's lower row at that size. The swap view (`SwapView`) does the same upright: one width from the
  screen, the trader's cards and your hand one row each (76 px wide at 390x638, 82 at 390x844). Sideways unchanged. Cards
  going out rise toward the line (set names over them); pulls up sell, down buy; the tray comes up from under the
  screen in the entrance (`tray_from`), the planet's cards come down out of the planet face down and turn over.
  Sideways stays hand left, planet right (Claude's pick: top and bottom leaves too little height at 844x390).
  **The view rolls half round** (`PortView.FLIP`): over the last `ROLL_TIME` (1.4 s) of the landing's drop (it reads
  Main's `_land`, `_land_dir`, `_land_t`; the landing is this screen's owner's since 2026-12-23), carrying the camera
  all the way to the docked view, so the planet is overhead before the cards deal and nothing swings after (the
  coordinator's "Best if the roll itself brings it there"); the tow fades out over the drop (card_tow); finished by
  the ease in if a tap skipped it, rolled back over the ease out
  with the lift-off; the pose is solved for the mirrored crest and rolled, so the planet hangs from the top with its
  lower edge just over the deal row (`split_y` is the row's top); other pages `CREST_FLIP` 0.45. Stars and haze are
  upside down there. Stills `card_trade_shots.gd --hands=2,7,10 --tables=3,6`. Layout numbers Claude's.
  **The card trade screen** (2026-12-23; the goods exchange above is retired in
  `scripts/ui/retired/trade_exchange_goods_v2.gd.txt`): `TradeExchange` deals your hand (`RunState.hand`, 7-12 by
  hull, `capacity()`) and the planet's table (at most six, rows of three under the line). Held upright the hand is
  one overlapping row in a tray whose upper rim is PortUI's slim header (`set_rim(rect, row_end)`); the sets and
  sort keys stand in the rim's band under money, hold and tank, beside your side's emblem (`run.side`) and the
  fitted parts' roundels (lit while their step adds to the deal). Held sideways the hold is a narrow column: up to
  four rows, whichever gives the biggest card, keys at the tray's top. **Pending cards lie on the other side of the line at once** (the user, 2026-12-23,
  after seeing it live: "The cards should move to other side before you click check"; the check only makes it
  final): a tap or pull carries a card across, a tap or pull on a pending one sends it back, deny sends all back.
  Sold cards lie in a row of their own on the planet's side just over the planet's name, each set together; the
  sets' names and multipliers stand on the deal line under the value ("Run of 4 x3.2 + Pair x1.6"; sideways, a dark
  plate over each set, `_Marks._draw_sets`, the layer over the holograms); the planet's cards behind are dimmed with
  their models (`HoloStage.place`'s `dim`) (`_sold_order`, `_sold_rect`, at most `SOLD_SHARE` 0.4 of the side's height), the planet's cards
  shrinking and drawing back `SOLD_OVER` behind it; your hand closes the gap. Bought cards lie in your hand in their
  sorted place (`card_less`, `_buy_rect`), the planet's row keeping a faint dashed place (`_slot_rect`, `_Marks`).
  Each tile stays a child of its own side and its place is carried across (`_lay_cross`, `_home`), so its
  hologram goes with it. Pending: lit edge, a little toward the line, a 2.5 degree tilt (meta `tilt`). The hold
  count on the rim counts them in (red past the hold). Accept: a pulse runs out along the line (`SEAL_TIME`), the
  money counts, sold cards sink into the planet and bought ones settle where they lie. Stills
  `card_trade_shots.gd --pending`, `--clip` (5 s of fake thumbs, `--fixed-fps 30`). The value builds step by step on the
  line (each multiplier a chip flying in), the side a sale helps on the map shown as its emblem with a rising
  chevron (`quote().sway`, no number). Only the top card of an overlap carries its hologram (a card going out
  whose right neighbour stays in counts as on top). Goods names come from the data (`Cards.name_of`; the
  holograms from `Cards.good` of each rank, so retired goods never load). **Orders**: `DemandLetter`s by the
  planet's name open a `DemandCard` (also the chart's): who asks, the set's name ("Pair of Silk"), the set as
  small goods cards (blank faces with a mark or emblem where any card will do, the ones your hand holds lit in
  teal), "Any <faction> port" (Corith for the throne), days left, the prize, and a key that sets course to the
  nearest port that takes it (hidden when docked at one). **Trading in flight** (`SwapView`, `scripts/ui/swap_view.gd`): a lane trader's box (`Main.meet_lane_trader`) offers "Trade cards", which opens over the encounter box's place its cards (what it asks, `LaneTraders.offer`) above, your hand (what it bids, `bid`; none dimmed) below and the deal row between (deny, value, accept); two cards a meeting, lying across the line while pending as on the trade screen (`_rows`: its row is its cards and yours being sold, lit at its end; yours is your cards and its being bought, sorted; they ease there); accept buys then sells through `player_buy` / `player_sell`, then the trader's line. **The whole screen is the table** (the coordinator, 2026-12-23, after cards ~35 px wide under the ship: "Do it as the trade screen"): the game held, the world and desk dimmed, everything above the desk the table (the ship may be covered: `top_of` is 1, nothing lifts it): the trader's bust, name and emblem at the top, its cards large below in up to three rows (side by side while they fit, then overlapping), the deal row (deny, the value between two of the trade screen's `_Line`s, accept), your hand in a tray sized as the trade screen's (`TradeExchange` CARD_H_MAX, HAND_STEP, TRAY_PAD, MIN_STEP; the kit's frame at half weight and its well) with the slim ghosts of near sets. Held sideways: the trader left, the deal upright in the middle, the tray right (up to three rows). Scaled by `Skins.zoom` like the port (sideways the HUD's units are ~0.3 px). A tap goes to the card drawn on top under the finger (the GUI picks by tree order). Cards measured at least 86 px wide at 390x844 and 844x390, 75 at 360x640 (`swap_check`). The bot keeps the old choices (`SwapView.ON` false restores them). `tools/swap_check.gd` (fails 0 at 390x844, 360x640, 844x390). Polish (2026-12-23): the trader's bust, name and side's emblem over its cards; cards as large as the room allows, overlapping past three; cards that can't go in darkened (not faded), a price you can't pay red, a dash where it won't bid (`GoodsCard.price_text`); (the frame under the ship that came before is replaced by the table above). **The tank on the trade screen** is `SpiceBubble` (`scripts/ui/spice_bubble.gd`, `PortUI.bubble`, in the rim's readouts; a code-drawn stand-in for the desk's FuelBubble look): a spice card pulled from the hand onto it dissolves into it at once (`TradeExchange._dissolve`, `run.consume_spice`; not part of the pending deal, whose cards keep their places), and it swells with the would-be level while one is held. No fill key, no repair or hull rows (shields only: the ship viewer's marker and the ships page's row are the shield). **The hand in flight** (`HandView`, `scripts/ui/hand_view.gd`, `Hud.hand_view`; the user: "To see your hand you should tap on it following you"): a tap on the towed line (`CardTow.card_at`, not on the Leave plate, not while the fuel bubble's pick is open) sweeps the cards up from their places into a large overlapping row over the desk (two rows past 6 upright) in 0.3 s, the world dimmed and held (Main's POPUP state; the line fades by `hide_line`); a tap raises a card large, the sort and sets keys order or group them (sets named by `Cards.partition` at base values), a card pulled onto the desk's FuelBubble burns into the tank (`drank`, `preview`, `shake`: af50922's hooks); a tap outside sweeps them back. Prices shown are what you paid (else the base value); no selling. All touches are hit-tested in its own `_input`. One soft pulse runs down the line the first time you carry cards (settings hand/hinted). `tools/hand_view_check.gd` (fails 0 at 390x844, 360x640, 844x390; `--clip`). Layout and numbers Claude's. **Fines**: by the planet's name a key per fine due (`_refresh_fines`): this port's side's while you are wanted by it (`run.wanted_by[f]` 1+, its table shut to you), and a bounty (`run.bounty` 1+) at any port; a red seal with the side's emblem (a hunter's sight for a bounty) and the sum (`run.fine`), a tap lights it, a second pays (`run.pay_fine`), shaking when short. **Parts page** (`PartsPage`, tab 1): your slots
  **Strong sets one card short** (the coordinator, 2026-12-23: planner bots make two or three big hands a run without any rule change, so the player should see them coming): `NearSets` (`scripts/ui/near_sets.gd`) finds the hand's draws one card short of four of a kind (from three), a full house (from two pair), a run of five (from four; one faction across them: a straight flush), a flush of five (from four) and the four spices (from three), priced by `Cards.meld` at base values with the fitted parts; the best two by multiplier. The missing card shows as a ghost (`NearSets.Ghost`: the dark card inside a dashed edge, its rank or both ranks, the faction's emblem where it matters, the multiplier, all in the left half an overlapped row shows) beside its fellows: in the flight hand's sets view as a group of its own named in gold (the rows part between sets), quietly in the plain view after the last of its fellows (a tap on a ghost does nothing); in the trade tray and the swap view's tray only its slim part (the coordinator: the dark panels made the row murky): a dashed slot `GHOST_SHOW` (0.4) of a card wide before the next card, the rank and multiplier on a small dark plate, no card body (`Ghost.slim`). A planet's card or a trader's card that would complete one gets a small gold glint at its top-left corner (`NearSets.Glint`; the teal diamond stays the mark of any set). Checks `tools/near_sets_check.gd` (the finder, "NEAR fails 0") and `tools/near_sets_shots.gd` (stills and fake fingers in the tray, the flight hand and the swap view). Which draws, looks and numbers Claude's.
  (sell "+n" in green, two taps), then the port's offers (the price from `run.part_price`, red when short; dim with
  no free slot), or "won't sell you parts" when its faction dislikes you; rows grow to fill the page (128-176) and
  leave a gap where PortUI's leave key stands (on tabs 1 and 2 at the deny key's place upright, above the tabs
  sideways). Check: `tools/card_trade_shots.gd` (`--hands=7,12`, `--time`, `--build`, `--touch` a fake-finger
  run over every control, "TOUCH fails 0" at 390x844, 360x640 and 844x390 on 2026-12-23; frame time with 12 cards
  sideways mean 7.1 ms, worst 12 ms on the desktop). Layout, words and numbers Claude's.
  **Decision: a port sells one to six kinds** (the user, 2026-12-23: "each planet should only be able to sell 6
  different item types max", then "Some should have less than 6, 6 should just be the max, depends on the
  development and resources of the planet"). `Data.stock(p)` / `Data.sells(p, g)`, from two numbers in each port's
  row, `dev` (0-3, how built up) and `res` (0-3, what the world yields): it sells dev + res kinds (1 to
  `STOCK_MAX`), always its cheap goods, never its dear ones, raw goods (water, ore, glass) up to res and made goods
  (silk, parts, relics) up to dev, what its kind can't yield left out (`STOCK_LACKS`), the starting one turned by the
  port's number so neighbours differ; common Spice at its world, every seat and the first port of a seatless system,
  Rose and Azure only at their world and its seat. It buys anything: `RunState.buy` refuses only what isn't on its
  shelves; refuelling (`RunState.fill`), traders and wrecks are not bound. A good you sell to a port that doesn't stock
  it joins its shop while pending. The galactic market lists only selling ports when you buy (its galaxy means still
  average every port's price). `tools/stock_table.gd` prints every port's dev, res and goods, how many ports sell each
  good, the best runs (from the start and overall) and checks (2026-12-23, before one plane: every plain good on every layer,
  Rose and Azure at 2 ports each on the middle; best run 1.5x the fifth; fails 0). Numbers and rules Claude's; prices
  unchanged (low-development worlds paying more for made goods is not done: it would need the coordinator's yes).
  **Goods v3** (the user, 2026-12-22: "the commodity models need to be better too, we need 3 types of spice from teh 3
  spice planets as well, of different grades"; v2 read as storybook, and the coordinator's second pass asked for the
  game's "jodorosky and villenueve dune aesthetic, a more brutalist, otherworldly vibe", after the surveyor and lane
  satellites): cargo of a spacefaring world, sealed heavy vessels in ceramic and dark metal, gold sparingly. Water a
  ribbed pressure vessel round a clear band; Spice (common) coarse grains in a rough cast open hopper; Rose (finer) a
  sealed smooth ceramic capsule with a window band all round onto deep magenta powder; Azure (rarest) a glowing
  iridescent pinch (blue to teal and violet) pinned between three steel blades on a dark base, its blue light baked
  onto them (`LIGHTS`: point lights used only while baking that good); spice burnt orange like Ochre; ore a banded core sample in a magnetic cradle; silk on a machined spool;
  parts a gyro core in crossed rings; glass cut hexagonal prisms in a rack; relics a tall stone head on a plinth; the
  crate a sealed ceramic block. ~1 m, standing on the origin, front -Y in Blender, 180-1,420 triangles. Each part has
  its own Blender material; each good is unwrapped (smart project) into its own 256 px cell of ONE 1024 px
  `goods_palette.png` (~0.7 MB) and Cycles-baked there with a studio sky, so corners shade and metal catches light;
  the glbs carry no image. Editable scene with the parts' materials: `art/goods/goods_v3.blend`. `--look <dir>` renders
  six sides per good and the sheet (v3, v2, v1); `--only a,b` rebakes those cells only. `check()` flags pieces with
  any face wound against its neighbours (it caught flipped end caps in `extrude` and `torus`). v1 and v2 retired in
  `art/goods/retired_v1/`, `retired_v2/`, `tools/build_goods_v1.py`, `_v2.py`. Thin shapes went edge-on to a sliver
  while turning, so every good has depth from all sides. The beam material draws after the good (`render_priority`
  1): the shader writes depth, and a beam sorted first hid what stood inside it. Check: `tools/trade_shots.gd` at
  390x844 (`390x844_shop_end.png` shows Rose and Azure). The hologram shader keeps the models in full colour (the
  user's "the holograms should be full color"; it had tinted them grey-brown toward the skin's gold): nearly solid
  (alpha 0.95), lifted by the key light, a touch more saturated, the skin's glow only a thin rim and a faint sweep.
  **Decision: the four spices are glass shapes** (the user, 2026-12-23: "The 4 spices models should be marbles filled
  with cool particles and fluid vfx to represent each", then "I like the marbles, but actually lets have them each but
  a unique 3d shape"; named after their worlds the same day: J Ochre, Q Amaranth, K Cerule, A Solferine, so "Spice" is
  the four together). Shapes (the coordinator's proposals): Ochre an hourglass, Amaranth a closed bud of six twisted
  lobes, Cerule an upright ring whose oval tube turns half round once (edge-on it reads as a twisted bar for a moment
  as it turns), Solferine an eight-pointed star crystal (two crossed tetrahedra, chamfered edges). Each glb
  (`assets/models/goods/<good>.glb`, `build_goods.py` MARBLES / SHAPES, 104-1,400 triangles, 0 inside-out) is ONE mesh
  "Marble" floating free over the market's projector, its material `marble_<good>.tres` set as the glb's external
  material in its `.import`, so it looks right wherever the glb is loaded. All four share ONE program,
  `shaders/marble.gdshader` (`kind` 0-3, `centre`, `size` 0.42, four colours): the shape is repeated there as an
  inside test in its own unit space (change both together), the ray is bent by the mesh's normal and sampled 7 times
  through the unit ball, inside only (so it leaves and re-enters the ring's hole), one or two reads each of ONE 256 px
  tiling noise texture `marble_noise.png` (`tools/bake_marble.gd`); grains, lights and embers from hashed cells and
  points; the glass from the mesh's own normals (facets catch the light), a dark edge, a sky band, two highlights
  fixed to the view. Ochre: a storm swirling in the upper bulb pouring through the waist onto a heap with amber glints;
  Amaranth: magenta smoke folding upward with darker petals; Cerule: iridescent liquid (blue, teal, violet) running
  round the ring with a few broad slow filaments (hair-thin ones glittered at card size) and lights carried round;
  Solferine: near-black red round a black sun with a burning rim, light bleeding along the points, embers thrown out
  along them. Every rate is whole cycles an hour and every hashed grid wraps, so the hourly TIME wrap is clean.
  `still` >= 0 freezes one (the market pictures use 3 s). HoloStage leaves meshes named "Marble..." alone (no
  scanlines; agreed with its owner); `GoodsCard.model_spot` stands them bigger (`MARBLE_TALL` 0.56, so each scene's
  sun rises over them). Measured at 390x844 on the desktop, six spice cards against six plain goods: 5.3 against 5.0
  ms a frame, the models' view 0.39 against 0.34 ms GPU. Sheets: `card_sheet.gd --marbles` (`--clip` with
  `--fixed-fps 30` films the large row), `--perf [--marbles]`. Retired, kept: the balls (glbs, materials, shader,
  pictures) in `art/goods/retired_marbles_v1/`; the vessels before them (spice hopper, rose capsule, azure blades,
  carmine reliquary; builders kept in build_goods.py), their pictures and the palette as it was in
  `art/goods/retired_spice_v3/`. Looks, colours and numbers Claude's.
  **The card back and the logo** (the user, 2026-12-23: "I like the symbol of the left one but rhe bg of the middle one"):
  the mark is Gust (two streams of sand turning round a star, half-turn symmetric), the back Mirage's ground (dunes,
  wind lines, grains, a dune-barge crossing and its half-turn below) with Gust in the middle and the wind running
  into and off its arms. `tools/bake_backs.gd` (candidates in `art/cards/backs_v1/`, `CHOSEN` 4) writes
  `assets/ui/cards/back.png` (216x360, its own picture: the atlas has no free card slot); `GoodsCard.face_down`,
  `flip(down, secs)` (narrows to an edge, swaps faces there) and `showing_back()` (hide the hologram while true).
  The logo (`tools/bake_title.gd`): Gust carved in the cards' gold, `assets/ui/title/mark.png`, is the loading
  picture (on night), the web icon (`assets/ui/icon.png`, on a night tile) and small atop the faction screen. The
  title (Gust over SIROCCO set in Cinzel 820 and carved; the user: "The new looks good") is baked to `art/title_v2/title.png` and copied to `assets/ui/title/title.png`; v1 (`build_title.py`) is kept as `art/title_v2/retired_v1_title.png`.
  **The Emperor's emblem** (the user: "Sol should have its own territory as the emperor"; a holder, no cards): a
  rayed sun crown in white-gold, `tools/bake_throne.gd` -> `assets/ui/cards/throne.png` (`GoodsCard.throne_tex()`,
  `THRONE_BIG` engraved, `THRONE_SMALL` bold, the sizes of the faction emblems). Looks Claude's.
- **Modular ships** (the user, 2026-12-22): a separate system in `shipyard/` (part kit, joints, builder scene
  `res://shipyard/builder.tscn`), not wired into the game and kept out of the export (`shipyard/*` in the exclude
  filter). Everything is in DESIGN.md "Shipyard: modular ships". The parts are cut out of five fleet ships, the guns modelled
  (copies; the fleet models are untouched): rebuild them with `shipyard/tools/build_cut_parts.py` and then `--import`. Godot pulls textures out of a glb exported with materials,
  so the parts are exported with none (`export_materials="NONE"`; the UVs survive) and given the shared material in
  code.
- **The ship viewer** (the user, 2026-12-21: "a shipviewer mode where you can check your components"):
  `scripts/ui/ship_viewer.gd` (`ShipViewer`, `Hud.open_viewer()`), your hull full screen and lit in its own
  SubViewport, turned by a drag, zoomed by a pinch or the wheel. Glowing markers on the engines (the hull's nozzles
  in `Data.HULLS`), guns, hold, hull, fold drive and fighter bay (those from the model's bounds, nose -Z, so no
  per-hull data); engines, hold and hull always, guns, fold and bay only when `ShipModules.components(run)` lists
  them (the console agent's one list of fitted parts, which the console builds its controls from;
  `ShipViewer.fitted`). Markers on the far side hide until you turn the ship. Tap one: the camera eases to it and a skinned panel shows
  its level pips and number; docked it sells the next level (`RunState.upgrade`) and, on the hull, repair. It
  replaced the shipyard list: the port's wrench tab opens it (the list page code is still in `port_ui.gd`, unused).
  In flight it pauses the tree while open (it runs with `PROCESS_MODE_ALWAYS`). Opened in flight from a ship button
  on the top bar until the console gets its own key ("View", the console agent's). Claude's picks throughout.
- **The star chart** (the user, 2026-12-21: "The map UI needs to be redone and should show the galaxy and trade
  routes etc and your route if you select a place"): `scripts/ui/map_ui.gd` (`MapUI`), opened by the console's chart
  key. A holo table in the console screen's ink over the Milky Way itself: `assets/galaxy/map.png`, baked once by
  `tools/bake_map.gd` (`-s`, then `--import`; imported lossy) from the game's own stars (`Galaxy.build`) and haze,
  `MapUI.MAP_SIZE` across round `MAP_MID`, so systems sit on it exactly. On it: systems in their house colour with
  the house emblem (`_crest_on`, DESIGN.md's emblems as strokes; the throne and Sol ringed in gold), spice worlds
  with the vial, the lanes (`Lanes.routes`), gate pairs as linked portals, the destinations, danger as a red tint
  (`Data.system_danger`), traffic within 2600 of you, your ship and heading. Drag pans, pinch or wheel zooms
  (`SPAN_MAX` 9000 to `SPAN_MIN` 260 across); closing in fades to the system chart (orbits, planets, moons,
  stations). Tap picks a system, planet, station or destination (tap a picked system again to zoom to it); `plan()`
  finds the fewest days, straight or through one or two gate pairs (each costs `Gates.gate_days`), legs fold where
  the ship has the drive except the last 220 (cruise, dashed), and sums the spice (`Data.burn`) against the tank
  (a warning when short). Set course calls `Main.set_route(planet, goal, via)`: `Main.course` stays the planet
  (-1 for a place that is not one, then `course_goal`), `course_via` the gate passages; everything that steers or
  points uses `Main.course_point()` / `has_course()` (fold drive, markers, the console screen), which drops a
  passage once the ship is through. The console is hidden while the chart is open (it reads touches before any
  button). Routes are straight lines (the fold drops out short of any star in the way). **One plane** (the user, 2026-12-23: "Yes lets remove layers and put everything in"):
  every system, destination, lane, gate and station on one chart; no layer keys, chevrons or switch steps; `plan(goal)`
  takes the goal only (0-2 tubes). Claude's picks throughout.
  **Decision: the chart is the real galaxy seen from above** (the user, 2026-12-22: "rather than being a different
  screen, it should just zoom out and look down on the real galaxy"; and "the maps needs to be cleaned up with better
  ui graphics anda legend"). `scripts/ui/map_camera.gd` (`MapCamera`) flies `main.cam` from wherever it is (cruise,
  orbit, a gate, mid-fold) straight up to look down, north up, in `SWOOP_TIME` (1.2 s; height eased
  in log space, turned to face down over the first two thirds), and back to the exact pose on close. The one hook in
  Main is the top of `close_map` (`MapUI.swoop_back`, agreed with the planet/map agent). While open the camera's
  height matches the chart's scale (`MapCamera.height_for`), so drag and pinch keep their sums, and every mark is
  projected through the camera (`_to_screen(p)`, `_project`). The console slides off,
  the top readouts and look-at labels hide. The world holds still as before (state S.MAP: no flight, days, traffic
  or pirates), so the ship can't drift. The baked backdrop (`assets/galaxy/map.png`), grid and scanlines are
  retired, kept, not drawn. **Symbols**: one set (`MapUI._icon_on`) for chart, legend and card, each kind its own
  shape (house hexagon with its emblem, gold edge for the throne and Sol; star sparkle; spice flask; world ring;
  station diamond; gate portal; trade line; route arrow; danger broken ring; ships; you;
  black hole; pulsar; nebula; dying star; comet). Fewer marks pulled out: plain stars, sights and gates only from
  `SPAN_SIGHTS` (5200 across) in, comets and traffic from 2600. Names are placed by rank (pick, throne/Sol/core,
  houses, the rest) where they overlap no other name, symbol or button, else left out. Lanes 1.4 px and calm; the
  route is the brightest line. Zoomed into the system you are in, the real sun and planets show inside thin rings;
  another system's planets are drawn as dots (only the active system exists in 3D). **Keys**: two columns, home, locate and the legend down the left,
  close, the market and reputation (your side's emblem) down the right. **Legend**: opens a list of only the kinds on
  the chart now (portrait under its key, sideways beside the left column); a row hides or shows its kind
  (`hidden_kinds`), a faction's row opens its reputation page. Opens on the war, centred (`_open_view` = `_fit_all(true)`: every held
  province, Corith, Sol and the core; the farthest unclaimed systems are a pinch out; `SPAN_MAX` 14000 fits all).
  All twelve faction systems, Corith and Sol are named all the way out; unclaimed systems (the prizes) are a plain dim
  hexagon with their star as a dot, named from 6500 across in. `course_to(i)` sets a course the
  chart's way for other screens. Measured at 390x844 on the desktop (RTX 4080, vsync off): ~9-10 ms a frame in the
  game view and the same pulled all the way out. Checks: `map_look.gd` / `map_cases.gd` (scratch; taps, layer keys,
  legend, opening in open space, mid-fold, mid layer change, by a gate). Look and numbers Claude's.
  **Factions on the chart** (the user, 2026-12-23: four factions, "The factions should vye for territory over the map
  over time as well"): systems wear their holder's card emblem (`GoodsCard.emblem_small_rect`) in its `metal` colour
  (`GoodsCard.SUITS`, so map and cards change together); symbols at least 22 units across so the emblem reads pulled out, a seat 1.2x its sworn systems; Corith and Sol plain
  with the gold edge; the rest plain stars. Territory is provinces, as on an old chart
  (`_build_provinces`): a slightly irregular outline round each held system (fixed waves on its radius), clipped by
  each neighbour at the weighted bisector so two provinces touch along one frontier; Corith and Sol keep a little
  ground of their own. Worked out in world units only when a holding or its eased size changes. Each is washed in
  added light (its `deep` colour lifted a third toward `metal`, brighter at the system) and edged with a fine
  engraved double line in its `metal`, left out between provinces of one side and dashed round a contested system
  (`_draw_borders`). While the chart is open and pulled out the galaxy is eased a little down through the world
  environment's adjustments (saturation 0.85 so the core keeps its warmth, brightness 0.88, contrast 1 so space stays black; `_mute_galaxy`, back
  on closing). Holdings are read live from
  `main.run.territory` when the rules give it (system -> {"f", "rival", "gain"}), else the start
  (`Data.system_faction`); seats, Corith and Sol never change hands (`MapUI._holder`). A contested system's hexagon
  is split holder / rival with an arrow in the gainer's colour, top left clear of the spice flask, (`_contest_on`). `-- --territory-test` shifts a
  few systems to see it. Legend rows: the four factions (each opens its reputation page) and Neutral. The place card
  shows the port's faction and, once visited, its want as symbols (`_want_on`, dim while sated). Your side's best chances, at most `FRONTS` (3; `RunState.best_fronts(n)` if the rules rank
  them, else `front_open` systems by your pull) get an arrow in your colour pointing in (legend "Front"). The great houses' open orders (`run.demands`, up to
  three) are small sealed letters in the house's colour (`DemandLetter.draw_letter`) above and left of the seat that
  asks (Corith for the throne), clear of the flask and the name, glowing while your hand holds the set; a tap opens
  the `DemandCard`, whose key sets course to the port that takes it nearest the ship (legend "Order").
  Spice flasks follow `Data.spice_worlds()`. Look Claude's.
  **The Emperor's ground** (the user, 2026-12-23: "Sol should have its own territory as the emperor"; afd3's
  `Data.EMPEROR` 4, `EMPEROR_ROW`, `system_holder`): Sol (his seat, drawn as a seat) and Corith are his provinces,
  never contested (`MapUI._holder` returns 4 for them), in white-gold on near-black (`_faction_col` / `_faction_deep`
  for 4; lighter than any side in grey), his sun crown (`GoodsCard.throne_tex`, `THRONE_SMALL`) as their emblem; legend
  row "Emperor" (hides his ground, no page). Curtains, crossing note and horizon tint in flight read the same
  (`FlightOverlay._metal` / `_deep`). The throne's orders are at Sol (`_seat_system(-1)`, the order card says
  "Emperor" and "Sol", the letter's seal is his crown). The reputation race has his crown over a dashed line at the
  top, the goal the four columns climb toward. Look Claude's.
  **The note row in flight** (`FlightOverlay`: `push_toast`, `push_standing`, `_push`, `_run_notes`): EVERY passing note
  in flight goes through it (`Hud.toast` forwards there; the reputation panel's standing changes too), at most two
  lines (the coordinator, after four stood at once in a robbery). The call line on top: warnings (icon "warn":
  patrol, shield down, hunters, the thieves' port) at once and alone (the note line hides under one), and spoken
  lines (words of more than 14 letters with a space) for 2.4 s, dropped if not shown within 3 s. The note line: one
  compact line at a time (scaled down, never wider than the screen), each 2.6 s and a gap; gold or goods of one icon
  waiting are summed ("+40" and "+25" become "+65"); standing changes are symbols only (`ReputationPanel.make_note`),
  wait while a fight is on (`_fighting`: you fired on someone, a recent shield hit, the hand leaving, met pirates;
  over 4 s after) and are joined per side (first step to last; nothing shown if they cancel); RunState's
  "<Side>: <step>" news words are dropped. A crossing replaces a crossing, news waits and is dropped after 14 s. News is symbols, not sentences: the winner's emblem, an arrow (a
  shield when a push was thrown back), the system's name, the loser's emblem dimmed. From afd3's `run.war_events`
  (taken / broke / held / move): taken and broke only when your side wins or loses or within 3000 of the ship, held
  only when your side holds or attacks, move never; the rest is the chart's. The chart's dashed fronts come from
  `run.contested_by` (a real campaign), not the first stir of `rival`. Claude's picks.
  **The stolen hand** (acd1e's `Piracy.stolen`, `stolen_at()`): on the chart (`MapUI._draw_stolen`) a skull on a red disc
  with three cards fanned behind, a dashed red line to its lawless port, the days left under it; a tap (`_hunt`)
  sets a free course to it and `FlightOverlay.hunting` keeps the course on the band as it flies (until it is caught
  or gone or another course is set). In flight a red ring and an edge arrow (markers.gd); the radar mark is the
  glass's owner's (af50). Check: scratchpad notes_check.gd. Claude's look.
  **The chart draws in batches** (2026-12-23, a39bb measured 685 draws with it open, ~527 from its own canvas): every
  shape on the chart goes through `_c_circle`, `_c_arc`, `_c_line`, `_c_polyline`, `_c_colored_polygon`, `_c_rect`,
  `_c_primitive` (text and textures through `_c_string`, `_c_texture_rect_region`...); inside `_draw` they are gathered
  as triangles and drawn once a stage by `_flush` (`canvas_item_add_triangle_array`), text and textures after the
  stage's shapes. Never call `draw_*` on the chart directly; anything else drawing onto it calls `_flush()` first.
  Open chart 191 draws in all at 390x844 (flight 180), zoomed in 80. Claude's pick.
  **The flight overlay** (the user, 2026-12-23: "There should be a way to toggle on a trade route and territory
  overlay while you fly around"): `scripts/fx/flight_overlay.gd` (`FlightOverlay`, `Hud.overlay`). The console's
  View key (under the radar) and O step it: off, trade routes, territory, both; kept in `user://settings.cfg`. The
  top bar's ship button keeps the viewer. The key's symbol (two crossing routes over a dashed border, lit by mode) is
  carved in the console model (`ViewGlow` routes, `ViewBorderGlow` border, lit by `Console._overlay_glow`). Flat just under
  the plane: the lanes (`Lanes.routes` as bent, no patrol loops) as soft lines with dots running along them (one mesh,
  the texture scrolled), fading out with distance; spice routes orange, gate links violet; your course a gold line to
  the next point of it. **Territory stands up as curtains of light** (the coordinator, 2026-12-23: lines lying flat read
  as slivers at the horizon): on the chart's provinces (`MapUI._prov`, so the same places), each province's curtain
  `INSIDE` (5) within its edge, so two stand back to back on a frontier; the faction's metal, brightest at the foot,
  gone by 60-120 up (`H_MIN`, `H_MAX`), the top swaying, rays drifting along (a texture made in code, scrolled); left
  out between one side's provinces, broken and slowly flickering where contested; only within `REACH` (1500) of the
  ship, your own side's at `OWN_K` (0.35). No hard edges (the coordinator's review): the outline is smoothed and
  subdivided on a curve (`SUB`), every end fades out along the curtain over `END_FADE` (160), the foot runs down into
  the haze (`ROOT`) with a glow lying on the plane either side (`SKIRT`), and near the camera panes dissolve by a
  dithered distance fade (15-230), so flying through is a brief shimmer (brighter for a second on crossing). One
  indexed ArrayMesh built from packed arrays each frame from the near provinces (~550-900 quads). Inside a
  side's land the horizon is tinted its colour (one quad under the ship, clear near it). Fades out in orbit,
  landing, by a tube, docked, on the chart and in encounters. Crossing into a side's ground gives a passing note
  (emblem and name), overlay on or off (Claude's pick): one at a time, none again for the same frontier within 20 s.
  Measured (390x844 desktop, two curtains filling the view, a busy machine): frame 11.8-12.7 ms against
  10.8-11.6 off, GPU 0.4 ms either way, video memory unchanged. The flat lines are in d388a93. Look and numbers Claude's.
  **The reputation screen** (the user, 2026-12-23: "We need a reputation screen for the factions then probably"):
  `scripts/ui/reputation_panel.gd` (`ReputationPanel`, `Hud.open_rep(f)`), from the chart's reputation key or a
  faction's legend row, over the chart (dimmed, the chart faded to 12%). First view: the days left; the race, a
  column of hexagons per side (one per system held), the sole leader crowned, your side's base gold, emblem, count
  and a trend caret; then your standing with each side as five moon phases, new moon hostile to full moon sworn,
  your step ringed in gold. A side's page on its colour: engraved emblem, name (a gold star on yours), its line and
  trait, "Holds n" and what it started with, the moons large (touch one to see what that step gives), what your step
  gives and the next would, the last 3 moves, open demands (`RunState.demand_text`, days left, prize), a faint large
  emblem where the page has room, and a key that frames its territory on the chart (`MapUI.show_faction`). Sideways
  two columns. Reads `RunState.rep_view(f)` and `run.side` (made-up values without them); takes
  `run.step_changes` each frame and passes a note (emblem, caret, new moon) through the HUD's toasts. Look and
  symbols Claude's.
- **The flight console** (the user, 2026-12-20: "The controls need to be an interactive spaceship controls kinda like
  the gulp mobile controls"; 2026-12-21: "more futuristic", "a screen so characters can hail you", the stick flies and
  the lever folds, "modular for the components you have installed"). **Since 2026-12-23 it is the approved v4 desk**
  (the user approved the console, then "Yes lets remove layers and put everything in": no layer keys). One carved
  ceramic and bronze desk seen from above, built by `tools/build_console_v4.py` (Blender, ~6 min with the Cycles
  bake; its docstring lists every part) -> `assets/models/console_v4.glb` (its own camera `ConsoleEye`),
  `assets/console/console_v4_atlas.png` (1024, lossy 0.85, no mipmaps: the desk is drawn at about one texel a pixel
  and never moves), `art/console/console_v4.blend`. The shelf tops are mapped into the atlas as the camera sees them
  (`DESK_WIDE` 1.14 of the frame straight, squeezed only past that, and `grid_cut` cuts finer toward the ends).
  **The glb imports with `meshes/generate_lods=false`**: the console's view is small, so Godot drew its generated LOD
  meshes, whose merged vertices stretched the tops' UVs over the black under the stick's lip: sharp black patches by
  the stick (2026-12-23; Blender's renders and the atlas were clean). Keep LODs off for any baked, camera-mapped
  model. Left the stick (bronze base plate, collar, grip with finger
  grooves and two thumb buttons) in a shallow dish; middle the round radar glass in its collar, under it the chart key (`Chart`, wearing the
  game's logo, Gust: the user, 2026-12-23, "The map button icon should look lile the sirocco logo"; filled from the
  same sums as `tools/bake_backs.gd` `mark_polys(1)`, not redrawn) and overlay key (`View`), always lit. The collar's
  violet fold gauge is gone (the user, same day: "Yes take it off"; it repeated the lever's lamps): its builder lines
  are kept in `tools/retired/console_collar_gauge_v1.py.txt`; right fire (a red
  dome with a crosshair following its curve), the fold lever with five violet lamps, and the launch key, only on
  ships with a bay (`BlankKeySocket1` otherwise).
  **The glass is the dock key** (the user, 2026-12-23: "Your radar screen should just turn into the dock button on
  screen"): while you can dock (`Console._can_dock`, stations and planets, orbit included) the scanner closes into
  the dock symbol in teal over 0.25 s (`ConsoleScreen._draw_dock`, a sweep from the top), with a pulse and the collar
  catching teal (`Console._draw_collar`). Then the whole glass and collar docks on a tap and sinks a little. It is held
  `DOCK_HOLD` (0.5 s) past the edge of reach, taps in the first `DOCK_GRACE` (0.2 s) are ignored, a hail on the glass
  comes first, and the module buttons on it keep theirs.
  **Leave is a plate of the desk** (the user, same day: "The leave button then instead should pop up above the
  radar, and not just a disembodied button but like a digetic panel pops up out of rhe controls"; then, on a phone in
  orbit, circling the place: "The exit button should pop up right here, not block your ship. Also its not using rhe
  correct symbol"): a slot at the back of the helm shelf, left of the radar between it and the stick, with a bronze
  shutter (`PlateShutter`); the plate (`Plate`: round since the user's "The leave button panel should be circular as
  well": a ceramic disc, a rolled bronze rim round dark round glass as the radar's, bronze arms, carrying
  `FlightGlyphs.LEAVE` point for point, the user's pick: `PlateGlow` the curve and near chevron in amber,
  `PlateDimGlow` the far chevron at 0.55) is exported folded under the desk (`PlateLo`) and stands at `PlateHi`.
  It is up while `main.can_leave()`. It rises in 0.4 s with an overshoot and its face flickers on, and folds in
  0.3 s, face off first. Pressed, it gives and the ship leaves. Its touch area is the disc as drawn (`Console.on_plate`, the ellipse in `plate_rect()`); the glass
  takes no tap within `PLATE_GAP` (20 units, ~11 px on a 390 phone) of it. The picture above the strip (`_top`) spans
  the strip's whole width. Sideways it stands 1.82x and is drawn by a small picture of its own just left of the radar's piece (`ConsoleModel.SOLO`: its meshes on their own render layer, which the desk's cameras leave out sideways; the disc and a little of its stem only), so it no longer covers the helm. Measured (round): 66x61 px at 390x844, 61x56 at 360x640. It is kept general: another symbol is one more `<X>Glow` under `Plate`.
  **The ledger** (the user, 2026-12-23: "money and cargo space should go on a screen panel right here", then "a little
  too cramped, needs some margins"): the left panel (`Ledger`), the gauge panel's mirror running off the left edge, its
  inner side slanted; dark glass filling its face (markers `LedgerTL/TR/BR/BL`); `Ledger` (`scripts/ui/ledger.gd`, a
  child of Console) draws money and cards held as amber light on it (symbols in one column, numbers in the next, half
  a digit of margin), flashes a changed line, warns a full hold, redraws only on change. Money is exact to 99,999
  (the digits shrink to at most 0.72 for the widest), shortened past that (123k). Sideways it is drawn 2x in its own
  picture (`SOLO`) under the desk, digits ~13 px. **The ship key** (the user: "This should become the ship component
  button") is the right desk's old blank socket (`Ship`): always there, opens the ship viewer. **The launch key**
  (`ModLaunch`, bay hulls only) stands raised on the helm right of the stick; baked apart (with the blanks), so hulls
  without a bay show bare desk there. **The radar has no text** (the user: "Remove the text label on the radar
  screen"): the scanner and the land ring fill the glass. **Its screens** (the user: "Tapping the radar screen when no
  event is happening should toggle it between a radar, the time / days counter, and any other useful screens"): a tap
  on the glass in open flight with nothing else there (before, such a tap did nothing) turns `ConsoleScreen.page`:
  RADAR, DAYS (the day large over "/150", a ring filling like a clock: what the top strip showed), COURSE (the course
  world or else the nearest port in teal, days away, a bearing arrow on the rim), WAR (the four emblems, systems
  held, yours ringed). 0.2 s of static between, dots at the glass's foot. No turn while a box, hail or projection
  holds the glass, or as the land button; a fight shows the radar (`fight`, from `Traffic.in_fight`) and goes back
  after. Five quick taps starting on DAYS open the dev panel. `tools/radar_screens.gd` (stills, fake taps; FAILS 0). **The glass is a shallow dome** (the user, 2026-12-23: "The radar screen needs to be slightly bubbled"): the builder's Screen mesh bulges `DOME_H` (0.22, its crown standing proud of the bezel's lip) and its UVs pull toward the rim (`DOME_K` 0.2), so the picture swells in the middle and its rings close up near the rim; `ConsoleScreen.dome()` maps touches the same way (keep the two K equal); `_glass()` adds rim shading, a curved highlight band along the upper left and a soft reflection low on the right (the coordinator: "seen at a glance", still easy to read). The plate's SLOT moved 0.03 left for it (console_check's 4 px from the glass's glow at 360x640). Derelicts near you (`Derelicts.nearby`) are a dim breathing cross in a ring on the scanner, never told apart as traps. **The land and leave symbols move** (the user's ask): `FlightGlyphs.draw(..., t)` with `FlightGlyphs.loop(since, period)`; land: the chevrons come down onto the pad one after the other, brightening, the pad flashing as the near one lands (1.4 s loop, from the top when it first shows); leave: on the plate the near chevron and curve brighten, then the far one, then a rest (1.5 s; its two glows only, stepped at 0.05 of the loop, so the desk redraws ~8 times a loop and not at rest); both 2.2x quicker and brighter while pressed; never dark. `tools/symbol_shots.gd`. Numbers Claude's. **Projecting** (a785's hologram boxes): `Console.project(
  amount, colour)` takes the glass's picture off in 0.1 s and glows the dark glass in the colour, brightest at the
  middle; presses on the glass do nothing meanwhile; `glass_centre()`, `glass_radius()` give the glass on screen.
  **Symmetric panels and the shield band** (the user, 2026-12-23: "The panels feel unbalanced, make it more
  symmetrical like this and instead have the shield gauge wrap above the radar screen"). The right panel (`Tanks`) is
  the ledger panel mirrored (same outline, slant, rim, foot and struts, running off the right edge) and holds only the
  fuel globe (now 0.9 m radius, about 1.5x the first ball). **The shield** is a curved glass tube over the radar,
  concentric with its glass at 1.46 of its radius, between two bronze end caps on stands (model `Band`: markers
  `BandC`, `BandX`, `BandY` (the glass's own plane), `BandEnd0`/`1`). `ShieldBand` (`scripts/ui/shield_band.gd`,
  `shaders/shield_band.gdshader`, one quad, the desk never redraws for it) draws the glass and the energy: it fills
  from the top's middle out toward both caps (Claude's pick: the most seen place always holds what is left, and it
  stays symmetric), a plasma core, slow waves, faint hex, crawling arcs, a bright front edge; a hit flashes and leaves
  a pale ghost of what was lost; under 25% it stutters red-orange; broken, a burst then dark glass with a dying flicker
  and red at the caps; refilling, a pulse runs out; full, one bright ring. `tools/band_shots.gd` (stills of each; `--clip`). **Quiet at rest** (the user, 2026-12-23: "The shield gauge is too saturated / bright it draws the eye way too much, and its animated too slowly"): pale steel-blue in smoked glass, no white core, fine low-contrast arcs flicking at about 2.5x the old speed; events flare briefly in softer colours and fade about twice as fast. `tools/band_screen.gd` (the whole screen over a planet and over space; `--clip` rest then a hit). Fed by `Console._step_tanks` from
  `run.shield`. The old shield tube's code paths (`TankShieldLo`/`Hi`, `GaugeShieldGlow`, `GaugeCrackGlow`) find no
  nodes and do nothing. Sideways the leave plate hangs off the radar's piece on a drawn bronze arm
  (`ConsoleModel.plate_mount`). The plate stands at SLOT x -1.98 to clear the band.
  **Fuel is a bubble** (the user, same day: "The fuel gauge should be a little bubble filled with your spice
  melange fluid, and you should have to consume spice cards to fill it up"). The desk has a bronze claw with an empty
  socket (markers `Bubble`, `BubbleRim`). `FuelBubble` (`scripts/ui/fuel_bubble.gd`, a child of Console) draws the
  glass and fluid in 2D over it with one quad and `shaders/fuel_bubble.gdshader`, so the desk never redraws for it.
  - **Decision: the liquid is a volume worked out per pixel** (the user: "fuel gauge liquid needs to be a real volume
    in the guage not an overlay"; then "The fuel gauge should be larger than the containeing panel": a globe 0.82 m
    across, rising past its panel, in a heavy bronze collar with three claws). The shader traces each view ray
    through the ball and the liquid's flat, leaning plane (seen a little from above, so the surface is an ellipse),
    the level the spherical cap holding the tank's share (closed form: exact at empty and full). Through the surface:
    the top, brighter, slow ripples in its sheen, a bright line at the glass; through the front glass: the body,
    darker through the deep middle, lighter at the glass; above: the dark back wall. Swirls are the marble noise read
    at a coarse mip at two depths. Why: the user's ask, in the one quad and the one program it had (no new shader,
    no fluid simulation: the slosh stays the springs). It moves every frame because the bubble is its own canvas
    item; the desk's picture never redraws for it. Cost: within noise at 390x844. `SpiceBubble` could use the same
    shader (same uniforms) later. `tools/bubble_shots.gd` (full, half, low, a turn, the ledger).
  **The coin behind the money** (the user, 2026-12-23: "The money logo needs to be bigger on the screen and spinning,
  its okay if its 'behind' the text"): `Ledger._Coin` draws one of 32 pre-rendered frames of the coin model turning
  (`assets/ui/coin/coin_spin.png`, 1024x512, 128 px frames, ~2.7 MB GPU with mipmaps; `tools/bake_coin_spin.gd`, needs
  a window, then `--import`; rerun when the coin changes; lit by a bright warm sky and a ring of six lights so it is
  gold at every angle with a glint sweeping over), a turn in 4.5 s, its own canvas item redrawn ~7 times a second;
  money in spins it faster and brighter, money out one quick turn back. Upper left, behind the money. The cards line
  (the user: "The cargo icon should be the back of the card i guess and it should be staggered slightly down and to
  the right of the money label", then "The card should come up from off the bottom of the screen, then move the coin
  up and to the left a few pixels") is a card back (`GoodsCard.back_tex`, gold edged) rising from the glass's foot
  under the coin with a clear gap (`CARD_AT`, `CARD_WIDE`; the user: "it shouldn't touch the coin"; its picture starts `CARD_SKIP` down the back so the swirl shows), the count over its right part (`INDENT`); it bumps up
  when a card comes in, down when one goes, and shakes once when the hold fills. Figures cream (`FIGURES`) with a thin dark edge, brightest of
  all. Claude's pick over a live 3D view (another viewport pass every frame). `bubble_shots.gd` takes the coin face
  on, half and edge on behind 405 and 123456 (`--coin-clip`: 5 s of frames) and the band at 75, 50 and 25
  (`ShieldBand.force`).
  - The surface leans and bobs on a spring from turning, a dash and braking, a small random rumble while moving
    (the user: "The fluid should jostle as you fly about"), and swirls in a fold.
  - Under a fifth it gives a red pulse. Empty, it is dry glass with a stain.
  - Dry (`run.dry()`: no fold, afd3's rule) the fold lever's lamps go out (`ConsoleModel.fold_dead`; otherwise they
    keep a faint idle glow), and pulling it nudges the lever and shakes the bubble.
  - Cost: `console_check.gd --time` (shown against hidden, 300 frames each, 390x844, vsync off): within noise, frame
    ~9.4 ms both ways, GPU 1.9-2.2 ms either way (2026-12-23).
  - It is the refuelling control too. A tap opens the pick: spice cards in the towed line light (`CardTow.lit`), a tap
    on one burns it (`CardTow.card_at`, `run.burn_card`, `CardTow.burn_into`; on `card_arrived` a flash and its
    colour washes through), and a tap elsewhere closes the pick. Holding 0.6 s burns the lowest-ranked spice card.
    With no spice in hand it shakes. Nothing burns from a single tap.
  Sideways the panel stands 1.35x. Hull and fuel are off the collar.
  The plate and the gauges stand above the strip. They are drawn by a second small SubViewport (`ConsoleModel._top`,
  sharing the world, the desk camera's lens shifted up; from the centre seam to the right end, 36% of the strip high,
  56% sideways), updated only when the desk draws. They are not counted in `top()`. FlightPops
  (`scripts/ui/flight_pops.gd`) is retired: it is kept, and Console passes false for both.
  **Code**: `ConsoleModel` (`scripts/ui/console_model.gd`): a SubViewport with its own world through the glb's
  camera, MSAA off, at most `RENDER_PIXELS` (~800x450) pixels, scaled to the strip. **It draws a frame only when
  something on it moves or lights** (`show_state` compares what it would show with the last frame and asks for
  `UPDATE_ONCE`; gauge segments light in quarter steps, so fuel burning doesn't redraw it each frame; `draws` counts).
  Parts move by their pivots (stick leans, fire and keys sink along their normals, the lever slides `FoldLo` to
  `FoldHi`); every glowing part (names ending Glow or Sign, the gauge segments) has its own material copy.
  `point(name)` / `to_strip` project through the camera, so touches match parts exactly. The glass is not drawn in
  3D: `glass()` gives its triangles as drawn and `Console._draw` lays `ConsoleScreen`'s picture on them in 2D, so the
  scanner can move every frame without drawing the desk. `Console` (`scripts/ui/console.gd`): the strip is the
  screen's width at the camera's aspect upright (~24% of a 390x844 phone; the centre shelf tightened 2026-12-23 at the
  user's "too much dead space below the radar": glass 1.0 m and lower, the chart and overlay keys 0.62 m in one carved
  frame under it, the shelves' fronts shorter); held sideways 30% of the height on a phone
  (24% desktop) and **split** (`ConsoleModel.pieces`): the one view cut at the centre shelf's seams, helm to the left
  corner, rack to the right, the centre in the middle, the view open between (touches there pass through). All of it
  is one canvas item. Touches: pop-ups first; keys within `R_KEY` (0.45 m); the glass and its collar (`on_glass`,
  -1..1 across it, a tap on the collar counts at the rim); then left of the centre shelf the stick (home at the stick
  if within 0.8 m, full at `STICK_FULL` 0.6 m), right of it the lever's band (`R_LEVER` either side of its grip, rest
  to thrown) and otherwise fire. `point(name)` and `top()` keep working for older scripts ("Dock"/"Leave" are the
  chart/viewer keys). `ConsoleScreen` (`scripts/ui/console_screen.gd`): the round glass, 512 units drawn at 384 px,
  amber on near-black: scanner (700 m, heading up; blips, stations, gates with tolls, worlds, course arrow), the world
  to dock at or course and days over it, a speed arc on the left rim, overflow module buttons round along the bottom,
  hails (unused since the encounter box) with the caller's round portrait and reply plates. **Memory** (2026-12-23, a
  3x phone, 1170 px across): render target 800x450 colour + depth 2.75 MB, atlas 4.0 MB, glass 0.56 MB, 7.3 MB in
  all (the budget is ~8 MB; the old v2 console's MSAA target alone was ~9.4 MB). Check: `tools/console_check.gd`
  (stills in flight, steering, fold, carrier, hail, orbit; a fake-touch run of every control; DRAWS at rest; MEM;
  `--clip` frames of steering and folding; `--phone` for the sideways split). Look, layout and numbers Claude's,
  the console's look the user's approval. **Retired, kept, out of the export** (`exclude_filter`): v2
  (`assets/models/console.glb`, `console_atlas.png`, `tools/build_console.py`, `console_shots.gd`; v1 in
  `art/console/retired_v1/`) and v3 (`console_v3.glb`, `console_v3_atlas.png`); v4's look tools
  (`tools/console_v4_look.gd`, `console_v4_glass.gd`) stay as tools.
  **Modules** (`scripts/ship_modules.gd`, `ShipModules`): `components(run)` is the one list of what is fitted ("fold",
  "guns", "bay"; a hull row may say `"fold": false` / `"guns": false`); the ship viewer reads the same list. `LIST`
  maps component -> control (socket kind, part name in the glb: `ModFire`, `ModFold`, `ModLaunch`, icon, rank, hold);
  `fit` fills `SOCKETS` (`FireSocket`, `LeverSocket`, `KeySocket1`, each with a `Blank<socket>` cover) by rank and
  sends the rest to the glass; `hook(id, can, use, up)` wires a control. To add one: a row, a hook, and a part at a
  socket in `build_console_v4.py`.
- **Decision: station, satellites and city miniatures are one-mesh models coloured by a role palette** (the user,
  2026-12-21: "concept art / models for a space station, satellites, and building minituares to put on the planets to
  represent cities"). `tools/build_stations.py` (Blender, ~2 min for all, `--only a,b`, `--look <dir>` renders four
  sides and the top) -> `assets/models/stations/` (`station.glb` ~45 m across, `sat_comms`, `sat_beacon`,
  `sat_survey` 5-11 m) and `assets/models/cities/city_<house>.glb` (13, ~5 m across, standing on their origin, ground
  slab top at y 0); `.blend` files in `art/stations/`. Every part has a role (base, base2, accent, trim, dark, glow,
  window, ground, special) and its UVs sit in that role's swatch of a 4x4, 256 px palette, so **a house's look is
  just its palette**: `assets/models/stations/palettes/<house>.png` and `<house>_emit.png` (only glow and windows
  lit), 14 in all (neutral + 13 houses, colours from DESIGN.md "Houses"). The station and satellites are exported with
  the neutral palette; for a house variant, set that house's two PNGs as the material's albedo and emission
  textures (no extra meshes). Each city has its own shapes after its v1 house sheet and its own palette inside.
  0 inside-out parts (signed volume per closed part). Concepts: `art/concept/stations/`, houses in
  `art/concept/houses/` (v1) and `houses/v2/` (the user's brutalist redo of the house SHIPS, 2026-12-21; the cities may
  be redone to match). The station and satellites are placed as the lane outposts (see lane traffic); the cities are
  not placed yet. Why: one draw call and one material per model, colour in textures
  (the user's rule), 14 looks for the price of 28 small PNGs instead of 14 glbs per model. Shapes, sizes, palettes and
  the role scheme are Claude's picks.
  **Capital station v2** (the user, 2026-12-22: "the space stations also need to be smaller, and have better proper
  models redone"): `tools/build_capital_station.py` (Blender, ~1 min with the bake) -> `station.glb` (~5,800 triangles,
  44 m across, 22.1 m footprint radius, -16..27 m tall; the basin opens toward -Z). A harbour: a battered crescent
  wall with a recessed window gallery and ten hangar slots round a docking basin, a leaning monolith with a square
  void through it, two pylons at the horns, a floating hub on bridges. Colour in two layers: UV1 samples ONE texel of
  each role's swatch of the house palette (so `Lanes._house_mat` works unchanged), UV2 carries
  `station_detail.png` (1024 px greyscale: AO, plate seams, sand streaks, worn edges, baked from the model), multiplied
  in by the detail layer of `station_mat.tres`, set as the glb's external material in `station.glb.import`. Its
  (0,0) corner is white, so a model without UV2 that is given this material is not darkened. Cost: one more shader
  variant (StandardMaterial with a detail layer). Picture checks: `tools/look_station.py` (Blender, six sides and a
  close view), `tools/station_shots.gd` (in game, three houses). v1 (`station()` in build_stations.py, now built only
  as `--only station_v1`) is retired in `art/stations/retired_v1/`. Shape and numbers are Claude's picks.
  v2 is retired too (2026-12-23): `station.glb`, its material, detail and neutral maps are in `art/stations/retired_v2/`.
- **Decision: the wheel stations** (the user, 2026-12-23: "we need something that the players will instantly recognize
  as the station even when moving territory", then "Statuons good, but single and double wheel"). One family:
  a thick ring round a spindle, three spokes, the docking bay in the spindle's front with the holder's emblem lit over
  it. `tools/build_station_wheel.py` (Blender, ~1 min; its header has the parts) -> `assets/models/stations/wheel/`:
  shared parts, one dress per side (ossuren, vael, karst, nacre, corith, neutral: whole ring segments, the head and a
  crown, about a third of the look), 64 px palettes per side (the body itself shifts per side: Ossuren pale bone and
  sand, Vael blue-grey steel, Nacre violet-grey, neutral dark brown; the deep colour on about a third), and one
  512 px tiling plating map (`wheel_detail.png`, three courses of large uneven plates; a grid of near-square tiles read
  as brick). `scripts/station_wheel.gd` (`StationWheel.make(kind, side)`, `dress(side)` plays lights out, the new
  dress, lights on; `spin(delta)` turns the rings) builds one. Emblems: the cards' bold small faction emblems, the
  throne for Corith, none for neutral, on a dark disc ringed with the side's light (three quads per station).
  **In play** (`Lanes._outpost_model`, `_add_outpost`): the double for the four seats, Corith and Sol
  (`Lanes._great_station`), the single elsewhere, waystations a smaller single (`WAY_K` 0.75). Rims
  (`Lanes.station_rim`): single 15, double 20, waystation 11.25. Docking (`dock_market`), the push, Solids and the
  gates' clearance all read each outpost's `rim`. A capital's bay faces in toward its star (where ships come from).
  `refresh_factions` re-dresses live. Main's `sys_outer` and `_by_gate` still add `STATION_R` + 120 / + 300, which
  covers the double's extra 5. Checks: `tools/station_check.gd` (each dress's kind and side, docking 60 past the rim
  in and 90 out, the push, stills far, middle and at docking; `--change` frames a change of hands, with
  `--fixed-fps 30`): fails 0 (2026-12-23). solid_check 0 entries flying, 1 in the 400 s sweep (as before).
  Shapes, colours and numbers Claude's.
- **The title screen is a live scene** (the user, 2026-12-22: "the title screen needs to look better"):
  `scripts/ui/title_view.gd` (`TitleView`, it is `Hud.title`; Main calls its `step()` on the title and while docked,
  `main.title_view`). The camera sits 24 m over Zahra (14 on a wide screen) just on the day side of its terminator,
  looking down 31 degrees toward the galaxy's core: the galaxy's band across the top under the title, the ship below
  it, the planet a broad curve across the lower view with the curved shadow line and a lit rim of air. The planet's
  size is game logic, so the ship is drawn small instead (`ship_k` 0.2, placed a set distance down the view, turned
  so its side and engines show, glow at 1.4) and grows back on the glide; the home world's spheres are drawn with
  256 segments on the title (play's 64 put back after, `_fine_sphere`). The map stays 1024 px. A title-only `DirectionalLight3D` along the
  star's rays and the home world's night side (ground `night_fill`, clouds `night`) at a quarter; Zahra's satellites
  are hidden on the title (`_process` after Lanes); a slow drift. Play calls `start_run()`, then flies ship and camera
  round the planet from the title pose to the start's dock pose (1.8 s, smootherstep, the light and night eased
  back) and fades the port in: no cut. Lettering: `tools/build_title.py` (Blender's Python only, nothing rendered)
  bakes `assets/ui/title/title.png` from glyph outlines in the script (smooth chisel-cut faces meeting in a lit
  ridge, thinned and wide spaced; the name is a placeholder: give another word or draw letters there). Buttons styled in one
  place (`TitleView.style_button`). No saves, sound or settings controls exist, so the title has only play and the
  best score. Measured (`tools/title_shots.gd`, 390x844, same tree): first picture ~2.6 s before and after; texture
  memory +1.6 MB (the art). The old title is kept, unused, as `Hud._build_title_v1`. Framing and look Claude's picks.
- **Choosing a side** (the user, 2026-12-23, relayed: "I think you should just pick a faction at the beginning"; the screen approved, "best cards yet"): Play opens `scripts/ui/faction_pick.gd` (`FactionPick`, `TitleView.pick`) over the title scene: one large arcana card per faction (`assets/ui/cards/arcana.png`, 576x960, baked by `bake_cards.gd -- --arcana`, then `--import`; loaded as an Image only while the screen is open), the row going round so neither arrow is ever dead, a swipe or the arrows to turn it, the line under the card (`SAY`, its gift) on a soft shade, and the choose key (a tick with the emblem). Turning it moves the title to that side's seat (`TitleView.set_home`, `FactionPick.home_world`) with its house ship drifting by. The choice is kept in `user://side.cfg` (`last_side`). Choosing glides from that view down to the side's home (`RunState.home_port`, where the run starts docked; a tap skips the glide), and the end card's restart (`Main.restart`) comes back to this screen on the side last sworn. Stills `tools/faction_shots.gd`; flow `tools/faction_flow_check.gd` (every side: glide, docked at home, restart; fails 0). Look and words Claude's.
- **Retired, unused (2026-12-20)**: the flat flight controls. `scripts/ui/touch_controls.gd` (`TouchPad`) and
  `Hud._build_flat_controls` (stick, lever, fire, dock, leave and chart buttons) are kept, not called; FoldDrive
  still builds its flat spiral button, and `Console` hides it each frame (so `fold_drive.gd` needed no edit).
- Flight controls (`Console`) read touches in `_input` so several fingers work at once; menus use plain Buttons.
- The dev panel is on in editor Play runs and with `-- --dev`.
- **The coin** (the user, 2026-12-23: "The gold icon should have the sirocco logo on the coin, and we should make a
  model of the coin"): `tools/build_coin.py` (Blender) builds a thick worn gold coin, Gust struck in relief on the
  face from `bake_backs.gd mark_polys(1)`'s sums (sloped, rounded sides), a slightly dished field, a raised rim with
  rounded shoulders, an edge reeded right across (72 grooves, flat shaded), the mark's star in a ring of studs on the
  back. Gold throughout in vertex colours (the field deeper and dirtier, the mark and rim rubbed bright, dark only in
  the creases), times a 256 px wear colour and normal map baked by the script from a height field: struck gold, mostly
  smooth with a soft polish (roughness 0.32, normal 0.45), nine small nicks and fine straight scratches, no grain (the
  coordinator, 2026-12-23: the second pass "reads as leather up close"; `art/coin/coin_wear.png`, `coin_normal.png`,
  packed in the glb). Shown large and spinning behind the sum on the console's money screen (af509's): a polished metal
  only glints where its surroundings are bright, so that view needs a light or bright reflection near the camera.
  2.9k triangles, one material, no LODs or shadow meshes (`art/coin/coin.blend`, `assets/models/coin/coin.glb`, face toward Godot +Z; Godot's import has
  `vertex_color_use_as_albedo` on, so the vertex colours multiply the wear map). The same run renders the money icon
  from the front: `assets/ui/coin/coin.png` (256 px) and `coin_small.png` (64 px, from the .blend's `CoinSmall`: the
  mark struck bolder and coloured dark in a bright gold disc, so it reads as money first at 10-16 px).
  `Icon.draw_coin(ci, at, r, mod)` draws it on any canvas item at its radius, the small render under
  `Icon.COIN_SMALL_PX` (40) true screen px (canvas transform times the window's stretch), each size filtered down once
  and kept; `Icon.coin_mod(c)` stains it for a non-gold colour (a red "can't afford"). Every money icon uses it: Icon
  "coin" (and the trader's coin), card prices, the toll on the look-at label, the reputation panel. The old drawn coin
  is kept as Icon "coin_v1" (retired, unused). Look and numbers Claude's.
