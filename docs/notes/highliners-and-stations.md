# Sirocco notes: highliners, wheel stations, satellites

Files: `scripts/gates.gd`, `scripts/station_wheel.gd`, `scripts/station_dock.gd`. Tolls and the schedule's rules:
DESIGN.md.

## Highliners: seamless portals that move

**Decision: Wheel gates are seamless portals** (the user, 2026-12-21: "The wheel ship needs to be a much longer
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
`moving(i)` on its way (drawn, solid, met, not crossable; `nudge` eases the player and free ships aside; lane groups
through `g.dodge` in `Lanes.member_at`).
`_pick` takes stops whose journey is at most `TRAVEL_SHARE` of their life (`journey_days`) and matches ends the
shorter way (`_match`). The fold-away (`_move`, `DRIFT`, `_in_the_way`) is gone. Its bow wave is the biggest in the game (the
coordinator, after a clip where it was a thin line): `BOW_SIZE` (3) times a fold's V across (`Galaxy.wake_drive`'s
`size`, `Wave.scale` multiplying each section's size share in UV2.x) (each part of the
field bends by a share of its own width, so a wider wave bends as much further); the lens keeps the
towed hand unbent like the hulls (`WakeLens._masks` from `CardTow.screen_cards`: a crest tore the cards). Where its
crests pass the ship, `_swell` carries it outward (`ROCK_PUSH` 9 u/s) and rolls the model (`ROCK_ROLL` 0.14 rad),
and the hand sways on its links after it. Same ribbon mesh, so no new draw cost. Ends are picked by `_pick` from
every system and the core: long unvisited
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
does not depend on them. The chart: only tubes that are there, each link drawn to its partner, days left under each,
the next stop faint and dashed near the end; the planner (`MapUI.plan`) takes 0-2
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

## The model

**The highliner's model** (2026-12-26, the user: "Just do all of them"): `tools/build_highliner.py`, `bake_highliner.py` ->
`assets/models/ships/highliner.glb`; sources `art/ship/fleet/spacing_guild/v3/`; the ring of sheet 08 drawn out to 71 m. The build
stops if it breaks what this file's code measures: half length 35.64, a clear way of 3.56 (it has 3.67), the wall under the portal's
disc (3.95) at the middle, nothing past 6.6. Two 6 m lengths in turn, nine of them, an eighth of the ring each, mirrored: painted
once and set out by `pieces()`, so one 1024 map gives ~2.7 times the texels a metre of the old one.
No two stretches are alike: lengths turned end for end, rails likewise, some clasps left off, some bosses put on (`pieces()`; no
triangles or texture more). The end rims and the engine mouths have twice the facets, taken from faces nobody sees.
It moves by `ShipRig` (row `spacing_guild`, `fit_tube`, `_read_tube`), read from the gate's own row: four shutters a mouth slide out
of the wall as it closes (`open`), leaving a square hole in the middle; the wheels in its four wide gaps creep round and speed
up and light on its way; a disc of light comes on in the engines at whichever end trails. Shutters are only for looks: nothing
collides with them, and they are inside the wall whenever the mouth is open.
**Draws a tube** (the coordinator: phones; the row's `hide`): parked 2 near (hull, wheels), 1 past `TUBE_NEAR` (900, by
`g["seen"]`, so right through a mouth too); on its way 4 near, 2 far, 1 past `TUBE_SHUT` (1800). The shut shutters are one mesh; the eight
leaves are drawn only for the second they move. Far off, the gap's floor is painted as the wheel over it. A far tube at rest is not
posed. The old model was 1 draw. Triangles: 26,464 in
the file (the old 15,000), 25,248 drawn near and parked, 23,328 far. Download 1.55 MB (the old 1.42), its colour map at quality 0.7
(`sh tools/ship_import.sh highliner 1024 0.7`), the glow map a quarter of the old size.
`tools/highliner_shots.gd` takes the stills and prints COST lines. Shapes, moves and paint Claude's.

## The wheel stations

**Decision: the wheel stations** (the user, 2026-12-23: "we need something that the players will instantly recognize
as the station even when moving territory", then "Statuons good, but single and double wheel"). One family:
a thick ring round a spindle, three spokes, the docking bay in the spindle's front with the holder's emblem lit over
it. `tools/build_station_wheel.py` (Blender, ~1 min; its header has the parts) -> `assets/models/stations/wheel/`:
shared parts, one dress per side (ossuren, vael, karst, nacre, corith, neutral: whole ring segments, the head and a
crown, about a third of the look), 64 px palettes per side (the body itself shifts per side: Ossuren pale bone and
sand, Vael blue-grey steel, Nacre violet-grey, neutral dark brown; the deep colour on about a third), and one
512 px tiling plating map (`wheel_detail.png`, three courses of large uneven plates; a grid of near-square tiles read
as brick). `scripts/station_wheel.gd` (`StationWheel.make(kind, side)`, `dress(side)` plays lights out, the new
dress, lights on; `spin(delta)` turns the rings) builds one. Emblems: the holder's crest (`GoodsCard.crest_rect`;
the Emperor's for Corith, none for neutral) on a dark slab cut to its own outline over the bay; its small mip levels
hold the simple figure, so from far it fades to the bold shape. Stills `tools/wheel_shots.gd` `--emblems`.

**In play** (`Lanes._outpost_model`, `_add_outpost`): the double for the four seats, Corith and Sol
(`Lanes._great_station`), the single elsewhere, waystations a smaller single (`WAY_K` 0.75). Rims
(`Lanes.station_rim`): single 15, double 20, waystation 11.25. Docking (`dock_market`), the push, Solids and the
gates' clearance all read each outpost's `rim`. A capital's bay faces in toward its star (where ships come from).
`refresh_factions` re-dresses live. Main's `sys_outer` and `_by_gate` still add `STATION_R` + 120 / + 300, which
covers the double's extra 5. Checks: `tools/station_check.gd` (each dress's kind and side, docking 60 past the rim
in and 90 out, the push, stills far, middle and at docking; `--change` frames a change of hands, with
`--fixed-fps 30`): fails 0 (2026-12-23). solid_check 0 entries flying, 1 in the 400 s sweep (as before).
Shapes, colours and numbers Claude's.

## Docking at a station

`StationDock` (`scripts/station_dock.gd`; the user, 2026-12-23: "When you dock on a station why does it send you to
a planet", "The stations are their own shop, but max of 3"): the ship slows, lines up on the wheel's axis at the lit
docking head and slides in (`DOCK_TIME` 2.2 s, a tap skips). Docked, the camera hangs just outside the wheel, so the
turning ring crosses the top of the screen where a planet would hang. Leaving is the slide backwards.
`Main.dock_near` calls `begin`, `Main.undock` calls `leave`, and `PortView` stands aside while `active()`. A station
only trades (at most 3 cards): the desk's shipyard and ships keys stand dark and bare. Look and numbers Claude's.

## First stations, satellites and city miniatures

**Now (checked in the code 2026-12-24):** capital stations and waystations are the wheel stations above; the
satellites in play are `assets/models/satellites/` (`tools/build_satellites.py`); the station palettes are still
read. The cities are not placed.

**Decision: station, satellites and city miniatures are one-mesh models coloured by a role palette** (the user,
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
