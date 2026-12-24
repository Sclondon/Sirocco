# Sirocco notes: lane traffic, patrols, factions in flight, avoidance

Files: `scripts/lanes.gd`, `scripts/traffic.gd`, `scripts/lane_traders.gd`, `scripts/solids.gd`,
`scripts/far_size.gd`, `scripts/skirmish.gd`. Fights and robbery: `piracy-and-fights.md`.

## Lane traffic, after Freelancer

**Decision: lane traffic, after Freelancer** (the user, 2026-12-21: "There needs to be traffic along trade routes,
fleets, satellite starion outposts etc like Freelancer"). `scripts/lanes.gd` (`Main.lanes`), all generated from
`Data` at start: routes (polylines bent round stars) from each capital to its system's other ports, capital to
capital to the two nearest systems (the trade lanes) (no routes through gates since the highliners move), and a
patrol loop round each capital; trade lanes join each capital to its two nearest. Groups move along them: lone
traders, freighter convoys (three `monolith_cruiser` with two house escorts), house patrols of three in formation
(~96 groups, ~260 ships). Far off (past 1300 from the camera) a group is ONE light; nearer, each ship is a light;
the nearest 16 (`MAX_NEAR`, sized by `FarSize`) are full models with engine glows from a pool (the factions' colours, below).
Lights: one MultiMesh per colour with the system points' billboard material (no new shader); every ship has a
fixed slot, written in place, far groups refreshed a third at a time. Near traders hail you (`Traffic.may_hail`;
Traffic's own traders are off, `MAX_TRADERS` 0). Patrols near the player go after pirate bands within 650 and
shoot them down (in your fight their shots are yours); pirate bands now sit in ambush 170-260 off a lane's edge.
Outposts: a station by each capital (a port of its own: `dock_market` gives its port id), a waystation mid-lane,
relays, beacons and survey probes round each system, blinking beacons by
gate mouths. Models (`Lanes.OUTPOST_MODEL`): capital stations and waystations are the wheel stations (StationWheel,
below; rims `Lanes.station_rim`), relays, beacons and survey probes from `assets/models/satellites/` (one material per
model file, `_house_mat`, keyed `house|file`). Stations sit
outside the patrol loop (planet radius + 230 + rim) and waystations beside their lane; `Lanes.push` (from
`Main._push_out`) keeps ships outside a station's rim on the plane, and docking reaches 70 past it. Cost measured (`tools/lanes_shots.gd`):
~0.5 ms CPU a frame on the desktop (so ~2-2.5 ms on a phone), the lights one draw per colour, the 12 models ~12
draws. Spice convoys (the spice-is-fuel brief): two spice freighters (orange engines) under three escorts of the
spice world's house, two from each spice world, out along its spice route (spice world to its capital) and on by
lanes only; any convoy's escorts shoot pirates within 160. Pirate bands favour them (Traffic waits
170-240 off a convoy's way 380 ahead, more often and one ship bigger where `system_danger` is high, then closes on
it), and in-system danger is 0.4 x `system_danger`^2 (Sable 1.3), with ambushes off Sable's own ways too. AI ships
burn no spice (no fuel simulation, the coordinator's brief). Cost unchanged (~0.5 ms; one more light colour).
Why: the usual way to show crowds cheaply (simulate everything as data, draw far things as instanced
points, full detail only near the camera, pooled). Kinds, counts, speeds and placement are Claude's picks.

## Patrols, escorts and stations fly for the four factions

**Decision: patrols, escorts and stations fly for the four factions** (the user approved four factions as the
card suits, 2026-12-23; the coordinator's brief; `Data.FACTIONS`, `Data.system_faction`). `Lanes.fleet_for(s)` is
the one rule: a sworn system's warships are its faction's fleet, built from the faction's three houses' own designs
(`Data.HOUSE_SHIPS`, hull textures kept) with the design of the house whose system the group is from in the lead,
so all twelve house designs fly (patrols lead plus two wings, spice escorts all three, convoy escorts the lead and
one other); engines, a banner light over each warship's spine (Fx glow sprite, made once per pooled model) and the
far lights and scanner marks (the console screen reads the lead's colour) in the faction's `col`, the cards' `metal`
(the user, 2026-12-23: "The blue should be deeper, and the pink more purple, the red more maroon", for everything
of the factions). Karst's lights are `Lanes.FLEET_LIGHT` a deep dark red (0.7, 0.06, 0.08), no blue, its engine core
the same red brightened (`_take`: lights darker than 0.75 get `c x 1.4`, not a white core, which washed red to pink):
its card metal read rose and a crimson (0.86, 0.12, 0.3) hot pink beside the pirates, whose engines moved toward
orange for it (`Data.PIRATE_ENGINE` 1.0, 0.26,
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
coordinator, 2026-12-23, after two inspections and an envoy 31 m over Earth on one flight; only pirates come
sooner). No part spares you yet (there is no smuggler part). `Main.meet_patrol`: an inspection (open the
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

## Lane traders are the run's traders

**Lane traders are the run's traders** (afd3's LaneTraders, `run.traders`): the first 48 plain trader groups
(`g.lt`, `Lanes._mark_traders`) fly their trader's legs from its data: between ports `at` and `to`, (day - left) /
(eta - left) of the way along their own leg (`_leg_route`: the straight way bent round solids like a lane, so
they lift off and land like lane ships), hidden while in port; a new leg may hail again. Their hand is the tow's.
The node carries `meta("trader", i)` when it hails (`Main.meet_trader`); other trader groups are plain lights that
never hail. `Lanes._rt(g)` is a group's route (its leg or its lane): use it, not `routes[g.route]`.

## Imperial patrols

**Imperial patrols** (the user, 2026-12-23: "Sol should have its own territory as the emperor"; afd3's Data.EMPEROR):
`Lanes.fleet_for` gives Sol and Corith (`Data.imperial_system`) Corith's design in `EMPEROR_ROW.col`; their
stations are double wheels in Corith's dress. They keep the peace: they go after
pirates near you whatever your standing, never a side's warship fighting you (`meta("kill")`), no skirmishes.

## Other ships shrink with distance, never pop

**Now (checked in the code 2026-12-24):** `tools/pop_check.gd` finds 2-4 small pops a run since; cause not found
(`testing.md`).

**Other ships shrink with distance, never pop** (the user, 2026-12-22: "ships often pop in an out of existence,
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

## Other ships land and lift off

**Other ships land and lift off** (the user, 2026-12-22: "a leaving the planet animation where the ships grow from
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

## Ships go round solid things

**Ships go round solid things** (the user, 2026-12-22: "ships shouldint just fly straight through planets and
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
