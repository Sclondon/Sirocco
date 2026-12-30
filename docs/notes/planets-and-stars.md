# Sirocco notes: planets, stars, clouds, maps

Built by `scripts/models.gd`; looks are the `look` rows in `scripts/data.gd`; shaders `shaders/planet.gdshader`,
`shaders/clouds.gdshader`, `shaders/atmosphere.gdshader`, `shaders/star.gdshader`, `shaders/prominence.gdshader`.

## Baked maps and shared shaders

**Decision: planets and stars are baked maps + three shared shaders** (four since the cloud layer, below) (2026-12-20; the user asked for planets with
"different atmospheres, oceans, etc.", better stars, and in-system resizing; the approach follows their rule that
colour lives in textures and only live effects in shaders). Each planet's look is its `look` in `Data.PLANETS`
(kind, colour ramp, sea share and liquid, caps, craters, clouds, air colour/strength/thickness, chart colour);
`tools/bake_planets.gd` turns it into `assets/planets/<name>_surface.png` (1024x512 equirect, alpha = 1 - 0.9 x
liquid: never 0, because lossy WebP throws away the colour under fully transparent pixels and the land came out as
blocks) and `_clouds.png` (1024x512 density; `--only=clouds` rebakes just those), sampled from 3D noise on the
sphere (no seam, no pinched poles), plus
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

## Bodies and outposts shrink inside a system; planets clear of stars; the star's catch

**Bodies shrink inside a system too** (the user, 2026-12-20: "the resizing aspect for within a solar system for the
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
Ochre from three sides with hands off: never caught, nose 110-170 degrees off the star. Ships stop at the drawn
surface (`_star_stop` halves for where it meets the
growing sphere); the fold drive drops out short of `star_big` x radius, the bot steers round it. Above ~2.3 the
biggest sun (Simoom) would reach Siwa. The old 0.55 cap (`star_max`) is gone. Corona and glow scale with the star.
`Main.planet_scale(i)` / `star_scale(s)` give the drawn size (markers use them). Numbers Claude's, on the dev panel
("planets ..." and "sun ..." sliders).

## Prominences and flares

**Decision: prominences and flares are one shared ribbon mesh moved by one shader** (the user, 2026-12-22: "stars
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

## Clouds are a floating layer

**Decision: clouds are a floating layer** (the user, 2026-12-20: "the atmosphere needs to be a physical floating
layer kinda like the storms on our earth in the travel planner project", i.e. Atlas). Each planet with clouds gets
two thin shells hugging its surface, the deck at `Models.CLOUD_LOW` (0.025 of the radius) and thinner tops at
`CLOUD_HIGH` (0.04) (the user: "the cloud layers are also too high"; they were 0.11 and 0.145), children of the
turning Body, drawn by ONE shared `shaders/clouds.gdshader` (blend, no depth write,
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

## World maps v2

**Decision: world maps v2, baked from a planet model, not noise** (the user, 2026-12-21: "Too many of the planets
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

## Known: the hourly TIME rollover

**Known, not fixed: the hourly TIME rollover.** `clouds.gdshader` and the planet's cloud shadows drift by Godot's
`TIME`, which wraps every 3600 s (`rendering/limits/time/time_rollover_secs`), so cloud cover and storms jump once
an hour. Left as is (the coordinator's call, 2026-12-22). The fix would be a drift uniform fed from script.

## Ennedi's map

Ennedi's surface map is the one exception to lossy WebP planet maps: its thin teal glass edges against orange rock
are a colour change, and lossy WebP keeps colour at half resolution, so they came out in 2x2 blocks. It was
lossless (0.77 MB in the pck); since 2026-12-23 it is Basis Universal (UASTC, RDO 3: 0.46 MB, edges kept, 0.7 MB of
GPU memory instead of 2.8). If Nefta or Siwa coasts look blocky up close, do the same.

## Planet maps by drawn size

**Decision: planet maps by drawn size** (the coordinator, 2026-12-23: "a small version for the far bodies of the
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

**A planet's own daylight** (2026-12-29, the coordinator's call for Cerule alone; how, and the colour, Claude's): the
orange star at Astrel (Lirr's until the two traded places) turned Cerule's blue map murky green. A look may now hold "sun", a daylight colour
(`Data.planet_sun`): the clouds and glint use it, and `Main._own_sun` puts a second light at the star, seen by that
planet's body only (`OWN_SUN_LAYER`), with just the colour the star's light lacks. The map, the shaders and the rest of
the system are as they were. Not taken: painting the map bluer, which would show wrong on the lore page's plain light.
