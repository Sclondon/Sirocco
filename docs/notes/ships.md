# Sirocco notes: ships

Rows: `Data.HULLS` and `Data.HOUSE_SHIPS` in `scripts/data.gd` (model keys are the old file names: `dune_ship` is
the Drifter). Loading: `scripts/models.gd`. Moving parts: `scripts/ship_rig.gd`.

| Key in `Data` | Ship | File in `assets/models/ships/` | Scripts |
| --- | --- | --- | --- |
| `dune_ship` | Drifter | drifter | `tools/build_drifter.py`, `tools/bake_drifter.py`, `tools/drifter_far.py` |
| `twin_hull_gunship` | Lancer | lancer | `tools/build_lancer.py`, `tools/bake_lancer.py` |
| `flying_wing_dropship` | Mantle | mantle | `tools/build_mantle.py`, `tools/bake_mantle.py` |
| `bene_gesserit` | Veil | veil | `tools/build_veil.py`, `tools/bake_veil.py` |
| `monolith_cruiser` | Barge | barge | `tools/build_barge.py`, `tools/bake_barge.py` |
| `imperial` | Regent | regent | `tools/build_regent.py`, `tools/bake_regent.py` |
| `harkonnen` | the pirates' ship | raider | `tools/build_raider.py`, `tools/bake_raider.py` |

All seven were rebuilt with moving parts on 2026-12-23.
The house ships Nacre, Verdane and Aurelline: their own section below. `-- --old-ships` on a run flies the old models (kept on
disk, out of the export).

## Ships rebuilt with moving parts

**Ships rebuilt with moving parts** (the user, 2026-12-23: "Can you make the ship models way better, with moving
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
and 16 short rays, a hub and disc, its own parts) in a slot cut through the hull. It barely turns at rest; in a fold
  the rays reach out, it spins up,
  the prow's rails part and the gaps between the bays light. Eight bay doors, four legs. The fighters come out of
  and go home to the bays (`"bays"` in its Data row, read by `Wing._bay(k)`; other hulls keep the belly). 9 m long as before, 4.63 wide (was 5.28),
  5.15 tall with the sun (was 4.44). GPU +0.3 MB in traffic, +0.9 when it is yours. Its paint is
near black and cool on purpose (sRGB 0.10, 0.11, 0.16; the coordinator): the game's warm light turned a mid grey
  into dusty brown. Numbers and paint Claude's picks.
- **Barge** (`barge`, sheet 01; 11,520 triangles, 17 parts; before `monolith_cruiser.glb`; still standing, fin up):
  `tools/build_barge.py`, `bake_barge.py`; sources `art/ship/fleet/monolith_cruiser/v2/`. The sheet's middle view is an oblique
  one, so only the other four are matched. The side slabs and the cargo pods part and the fin rises in a fold with light
  behind them; the fin is the rudder, the keel gun looks where it turns, the grey door under the prow lets the fighters
out (`"bays"`), four legs. 14 m tall, 5.27 long, 3.14 wide (was 5.1, 3.2). GPU +0.3 MB in traffic, +0.8 when it is
  yours. Moves and paint Claude's picks.
- **Corith** (`corith`, key `house:corith`, sheet `art/concept/houses/v3/13_corith.png`; 10,342 triangles, 10 parts; before
  `houses/corith.glb`): `tools/build_corith.py`, `bake_corith.py`; sources `art/ship/houses/corith/v2/`. The ring is five times the
  same 72 degrees, so only those are built and painted, and each stone gets five times the texture (`ship_bake.py`'s `copies`,
  `planes` and `prep` hooks, for any ship made of copies). Nobody can fly it, so its parts are seen only while a patrol of the
  Emperor's fights you (`fight`, as the pirates'): the towers' tops rise off lit necks bow first, twin guns run out of the bow towers'
  doors, the wheel in the gallery spins up, the ring under the wall comes down. 14 m across as before, 4.4 tall (was 3.4), its two
  engines in the stern towers' feet. `ShipRig.arm` now keeps a patrol's side tint. No fold, dash or landing moves: nothing it does.
  Painted cooler than the sheet, or the warm light turns the stone to sand. `raider_shots.gd --model=house:corith` films it.
- **The highliner** (`highliner`, key `spacing_guild`, sheet 08; 26,464 triangles, 13 parts, one file, no `_far`; before
  `spacing_guild.glb`): `highliners-and-stations.md`, "The model".
- **The fighters** (`assets/models/fighters/fighters.glb`, sheet `art/concept/fighters/01_carrier_fighters.png`; interceptor 2,428
  triangles, bomber 2,980, drone 2,788, scout 3,154; were 3,500-4,500): `tools/build_fighters_v2.py`, `bake_fighters.py`; sources
  `art/ship/fighters/v2/`. One mesh each and no moving parts (a few dozen pixels long in play), all four in one file with one set of maps
  (colour 512, normal 256, glow 128), engines where `Data.FIGHTER_KINDS` has them. `tools/fighter_shots.gd` shows them close.
- **The house ships Vael, Rhime and Lirr** (2026-12-26; the user, told the house ships were still the old models: "Just do all
  of them"; moves, parts, paint and numbers Claude's picks). Each v2 house sheet is one painting, not a turnaround. So the camera it was painted
  from was worked out once from the hull's corners (kept beside the .blend, `sheet_camera.txt`), and every edge was read back
  through it onto the hull. `tools/build_<name>.py -- --look <dir>` renders `p_sheet.png` from that camera, to lay beside
  the sheet. Files: rows `house:<name>` in `ShipRig.HULLS`, models in `assets/models/ships/`, sources in
  `art/ship/houses/<name>/v2/`. Box, size and engine places as the models they replace (14 and 15 m; the old ones in
  `assets/models/houses/` are retired, out of the export). Download each, both files and maps: 883, 880 and 857 KB (the old one 456, 688, 635; the Drifter 794, the Lancer 959). Shots leave from their guns (`muzzles`). `lean_far` (`tools/bake_vael.py`) leaves every hidden face off the one-mesh versions.
  - **Painted cooler than the sheets**: the game's warm light turned Vael's own cream to sand. In Blender they look blue; judge
    them in `tools/house_hull_check.gd`.
  - **Vael** (`tools/build_vael.py`, `bake_vael.py`; 8,410 triangles, 14 parts): thick ceramic shells over a dark core with teal
    lights. A fold lifts its two wing cases like a beetle's and parts the nose, the chin and the two halves of the tail; the whole tail is
    its rudder and flicks in a dash; two guns slide out of the gap; it stands on three pebbles from the belly, the chin
    lowered. The belly hangs as deep as painted, 0.6 m (model) under the old model's box; the
    game's sums keep the old box (`box` in its rig row, `Models.hull_box`; the coordinator: shots are judged on the ship's plane). The core
    stands close under the shells and a line of light runs along every gap, so it reads from the chase camera.
  - **Rhime** (`tools/build_rhime.py`, `bake_rhime.py`; 5,526 triangles, 18 parts): an icebreaker of frosted slabs with icicles. The four bow
    slabs break apart on blue light in a fold; the side decks bank it; the bridge is a turret that looks where it turns, its two
    prongs the guns; four legs.
  - **Lirr** (`tools/build_lirr.py`, `bake_lirr.py`; 7,312 triangles, 26 parts): **now** (2026-12-29, Lirr on Karst's side) dark iron near
    Karst's with ember red-orange crystals and iron ribs, the maps only, same model and `_far`; the violet paint is kept in
    `art/ship/houses/lirr/v2/retired_violet/`. Colours Claude's. As first painted: black stone with four crystals strapped along its back (opaque: their
    facets are painted, their glow pure violet: a white one burnt out in a fold). In a fold they rise from their cradles one after another and blaze, and the copper ribs lift like
    gills; ribs and stern flaps steer; the domes tip up off a lance each to fire; four legs.
- `tools/tube_fit.gd` flies hulls through a highliner tube at rest and spread as in a fold and measures their reach (fails 0:
  Mantle 8.8, Regent 7.3, Barge 18.2 of the bore's 24.5).

### House Karst, Sable and Astrel (rebuilt 2026-12-26)

Asked for by the user ("Just do all of them", of the ships not yet as good as the starters). A row `"house:<model>"` in
`ShipRig.HULLS` is all a house ship needs: it then flies `assets/models/ships/<model>.glb` (yours, the viewers) and
`<model>_far.glb` (traffic, wrecks, the title), and the old model in `assets/models/houses/` is retired (kept, out of the
export; `-- --old-ships` flies it). The house sheets are one painted view, so the painting's camera was worked out first
(a fit on its corners, `CAM` in each build script), places read back through it, and the model laid over the painting:
`--look <dir>`, then `tools/sheet_look.py <sheet> <dir>`. Sources `art/ship/houses/<name>/v2/`; normal maps 256
(`NS=256 sh tools/ship_import.sh <name>`). `ship_bake` options new here: `far_small` leaves bits under that size off the far
version. Moves, numbers and paint Claude's picks. In game: `tools/rig_shots.gd --hull=Karst --clip=fold --near`.

- **Karst** (`karst`, sheet v2/04; 6,854 triangles, 22 parts): in a fold the prow opens like a press, upper slabs up and
  lower ones down off a lit furnace, and the two stacks rise glowing; the armoured collars lift on their hinges with
  power; the belly fins steer; the great gun runs out between the slabs to fire; four legs. 15 m long as before, 3.1 wide
  (was 3.6: the generator had fattened it), 4.05 tall (was 4.16).
- **Sable** (`sable`, sheet v2/06; 3,832 triangles, 20 parts): the standing tower comes apart in a fold, four pillars off a
  turning violet heart, all slots lit (the strips fore and aft glow at rest as well); in a turn they slip past each other; the crown breathes; blades run out of the
  bow corners to fire; it lands on splayed feet. 14 m tall as before, 3.0 wide (was 3.3). The slots fore and aft are the lit
  ones (the painting shows one lit, one dark).
- **Astrel, retired 2026-12-29** (the ship in play is `astrel2`: "Nacre and Astrel since 2026-12-29") (`astrel`, sheet v3/12; 8,258 triangles, 16 parts): rings, clamps, blocks and the even fill light kept in idea
  from `build_house_scripted.py`; tilts and sizes now fitted to the painting (true circles: up to 90 px of 2688 off, since
  the painting's are not). In a fold the joints let go, the inner rings draw in and all three tumble round the ball, which
  opens in eight along its seams; the cage leans in a turn while the ball looks ahead; a lens runs out of the bow port to
  fire; two feet. Its rings use the move `whirl`, a spin that comes home when its channel rests, and the channel `apart`,
  which keeps the inner rings drawn in until every whirl is home, so no joint arm passes through a ring. The ball shines
  more than the stone (`gloss` in `ship_bake`: a second material on the same maps, not in the far version).
  12.6 wide, 12.4 long, 10.7 tall (was 12.5, 11.1, 13.0).
- **The box the game plays with** (`"box"` in the row, read by `Models.hull_box` and `hull_fit`): all the flyable house ships but Rhime and Lirr
  (whose new models measure the same) keep their first models' (the coordinator, 2026-12-26: how the ships play must not change), so hits, beam, height over the ground and the
  scale as your hull are as before, whatever the new outline. `"muzzles"` puts the shots at the new guns.

### Ossuren, Rusk and Solenne rebuilt (2026-12-26)

**House ships Ossuren, Rusk, Solenne** (the user, 2026-12-26, asked whether every ship was as good as the starters, then "Just do
all of them"). Rows `"house:<name>"` in `ShipRig.HULLS`, files in `assets/models/ships/`, sources `art/ship/houses/<name>/v2/`;
`tools/build_<name>.py`, `bake_<name>.py`, then `house_far.py` (the one-mesh version without the faces its parts hide) and
`ship_import.sh`. Their sheets are single painted views, not turnarounds, so shape is built in metres with
`tools/ship_sweep.py` (chamfered bodies swept through cross-sections, bars, legs; its own `face_normals`, taken over in the bake too)
and judged from a camera set at the sheet's viewpoint (`--look`, `tools/house_compare.py`). What a sheet does not show is
Claude's. Size, nozzles and hit box as before (hull half extents within 1%). Moves, paint and numbers Claude's picks. The old
glbs stay in `assets/models/houses/`, out of the export; `-- --old-ships` flies them.

- **Ossuren** (`ossuren`, sheet `houses/v3/02`; 9,130 triangles, 26 parts): built along the arm (t from the middle to the horn's
  tip, w across, h up). The ribs, in seven groups, breathe at rest; in a fold they lift like an opening cage over a gold light, the
  horns run out along the arm and close in, the back plates lift. The horns steer and kick in a dash; guns run out under the back
  plates; three legs. Both arms are alike and the ribs stand in the middle (the sheet's are off to one side).
- **Rusk** (`rusk`, sheet `houses/v3/09`; 11,472 triangles, 31 parts: the ball tanks and hoops are round): front drum and hatch from the sheet's far copy, the rest from the
  near one. The eight ball tanks turn their vents to steer and drift out in a fold, when the front drum's shells part on
  the fire; the furnace brightens with power; the hatch slides open for a rotary gun; four long legs. The old model had
  a smooth torpedo nose the sheet never showed.
- **Solenne** (`solenne`, sheet `houses/v2/08`; 8,570 triangles, 27 parts): fourteen petals as drawn (the old one had twelve), each its
  own part on the ring. They dip and lift to steer, ripple in a dash, and close up from the nose in a fold while the split
  tower parts on its light; a lance runs out between the first two; it lands on the tower's foot, four prongs spread.
- **Second pass on the paint** (the coordinator, the same day: the first read as soft noise): `tools/house_paint.py` paints plates each its
  own shade, thin joints with a lit lip, edges rubbed bright, dark crevices and streaks along the hull, from baked edge and
  crevice pictures (`edges` in `ship_bake.py`). Compare in the ship viewer beside the Drifter and Lancer, and in play. Still
  painted paler and cooler than the sheets (the warm light browns them).
- **One mesh, many places**: parts that repeat (Rusk's tanks, mouths and legs; Solenne's petals, two painted, twelve standing; Ossuren's
  ribs) are one mesh turned by its node (`ship_sweep.again`, the `copy_of` property): painted once, so sharper, and stored once.
  Such parts' turned boxes reach past them, so these three keep their first models' box in the row (`"box"`, above), which
  `Main.refit_ship` reads through `Models.hull_box`: no mesh points are read back from the graphics card, a stall in browsers.
- **Weight** (imported, both files and their maps): 650 / 629 / 624 KB, the Drifter's is 658. `house_far.py --keep=0.65` thins the
  one-mesh version. `SHIP_CACHE=<folder>` skips the baking when only paint changed.
- **Shots leave the guns**: optional `"muzzles"` in a `ShipRig` row (model metres, the guns run out); without it, the bow's corners.
- `tube_fit.gd --hulls=Ossuren,Rusk,Solenne` passes at rest and spread (at most 8.8 of the bore's 24.5), so nothing folds in there.

## Nacre, Verdane and Aurelline rebuilt

**The house ships Nacre, Verdane and Aurelline** (the user, 2026-12-26, of the ships not yet rebuilt: "Just do all of them";
branch `ships-nacre`): to the standard of the seven above and with the same tools, two files a ship in `assets/models/ships/`, rows
`house:<model>` in `ShipRig.HULLS`. The old `assets/models/houses/<name>.glb` stay on disk, out of the export; `-- --old-ships`
flies them. Same size (15 m, fitted to 7 as your hull). Shapes, moves, paint and numbers Claude's picks.
- **Their sheets are one painted scene each, not turnarounds**: `tools/scene_look.py` stands a camera where the painter stood
  (`VIEWS`) and adds the sides, `tools/scene_compare.py` lays them beside the sheet. What the painting hides (the far
  side, the belly, the stern of Nacre) is made up to suit. `tools/ship_tiles.py`: courses of tiles and plates for the painters.
- **Nacre, retired 2026-12-29** (the ship in play is `nacre2`: "Nacre and Astrel since 2026-12-29") (`nacre`, v2 sheet 11; 9,494 triangles, 24 parts; second pass the same day after the coordinator's look: "brown
  brick", "boxy"): `tools/build_nacre.py`, `bake_nacre.py`; sources `art/ship/houses/nacre/v2/`. The shell is one log spiral worked
  out in code (`R`, `X`, `over`, `outer`, `section`): the outer turn is the hull, round in section, its plates swelling between ribs
  that lag over the back (`SWEEP`); the next three stand on each flank inside one another, seen from behind too. In a fold they
  stand out like a telescope, winding as they go, off grooves that are lit at rest; the gills down the prow ripple with it and lean
  into a turn, the prow's slabs part on a pink throat that lights when it fires, the split tail rolls it, three legs. A turn wound
  far against the next opens a hole at the spiral's step: keep the `fold` turns small. Paint: large uneven plates with growth lines
  (`slabs`, `shell`), cream with drifts of rose, lilac, teal and mint. **What keeps it pearl in the game's warm light is a faint
  cool glow of its own** in the glow map (as Astrel and Corith had); without it the unlit back goes brown. The one-mesh version
  keeps 44% of its triangles (`far_ratio`).
- **Verdane** (`verdane`, v4 sheet 05; 7,046 triangles, 19 parts): `tools/build_verdane.py`, `bake_verdane.py`; sources
  `art/ship/houses/verdane/v2/`. Everything lies on one hull curve at an angle round from the top (`skin`). The garden is paint, on the
  glass and on low banks of leaves along the kerb: nothing is see-through, so no new material. In a fold the red husks beside
  the garden lift off, one pair after the other, over green light; two belly doors for the fighters (`"bays"` in its Data
  row), four engines on gimbals, stern wedges that roll it, two light guns out of the belt, three legs. Its engines stand wider than
  the old model's: the nozzles in `Data.HOUSE_SHIPS` moved 0.26 m out and 0.07 m up or down to stay in the mouths.
- **Aurelline** (`aurelline`, v4 sheet 03; 5,620 triangles, 21 parts): `tools/build_aurelline.py`, `bake_aurelline.py`; sources
  `art/ship/houses/aurelline/v2/`. A bird: the wings beat slowly at cruise, flex in a turn and sweep back in a fold while the
  shoulders slide apart on a lit core; flaps in the gold edge, red plates under the engines that trim, two guns out of the red works
  under the beak, three legs. The ivory has a breath of the same cool light; the gold is painted as
  metal (`metal`: a bright band, dark joints, rubbed edges). The wing's root runs a metre into the hull so that the sweep opens no gap. Six engines, as in
  `Data` and on the sheet's far ship; the near one has eight.
- Imported size, both files and maps (the Drifter 675 KB): Nacre 740, Verdane 711, Aurelline 658 KB (the old one-file models
  533, 487, 482). `NS=256 ES=128 RDO=4 sh tools/ship_import.sh nacre`, `NS=256` for the other two; `far_cull` and `far_ratio` in the
  bake lighten the one-mesh version. Shots leave their guns by the row's `"muzzles"`; the row's `"box"` is the first model's, so
  hits, beam and fit are as they were.

### Release 5k (2026-12-29)
- The new Nacre and Astrel play with their own, slimmer boxes, not the old wide ones (the coordinator's call): harder to hit, and they pass closer.
- Past every house twice, the same evening under the same load: 163 MB of graphics memory at the peak in 5i, 167 in 5j, 160 in 5k. The number moves
  by ~15 MB with how busy the PC is (planet maps come and go later), so measure old and new side by side, never against an old log.
- Home patrols circle and never reach a route's end: they take a new side's ships at the end of a lap (`Lanes.step`).
- The `create_frustum_points` error a landing clip prints is the engine's light culler; every hull prints it, the Drifter too.

### What the rebuilt ships cost on a phone (release 5i against 5h, 2026-12-26)
- **Traffic ships' materials are held for the session (`Models._hull_mats`), and that is fine.** Flown past every house twice: 146 MB
  of graphics memory at the peak in both builds, level at the end, no growth on the second lap. `Lanes` never let a seen design go
  before either (`_held`, `_pool`, `_tints`). The highliner's maps are what is dearer: 4-5 MB more on the recording tour (182 against
  177 MB docked sideways, 194 against 187 at its peak).
- Your own hull: every rebuilt one draws in the Drifter's time; a house ship is about 1 ms a frame (CPU slowed 4 times) over its old still
  model, ~0.3 ms of it `ShipRig`. 24 traffic ships in view and a highliner near: level, or within 1 ms.
- Measured with `tools/rc_check/phone/route_houses.js` and `route_hulls.js`.
- A hull of many parts measures smaller, turned, than one mesh (each part's box is tight): fit it by its box square to its own axes
  (`StartPick._frame_hull`; Karst ran off both edges of the start screen).

## The ships in play are the fleet

**Now (checked in the code 2026-12-24):** the start world and hull are picked on the title (`StartPick`), the
traders are the lane traffic's ships, and the seven hulls wear the rebuilt models above.

**The ships in play are the fleet** (2026-12-20; the user: "The 9 are much better looking, lets add them, the player
ship should be the top left", then "Actually we dont need the ornithopter though"). The player's first ship was
`dune_ship` (00, top left of the sheet grid); every hull is a row of `Data.HULLS` (name, model, size, base stats,
price); pirates fly `harkonnen` (`Data.PIRATE_MODEL`); passing traders one of `Data.TRADER_MODELS` at random. All
loaded by `Models.fleet(name)`; `Main.refit_ship()` swaps the model after a hull is bought. The chase camera and the
player's hit distance grow with the hull's size (`Main.ship_size()`). The ornithopter's glb is out of the game, in
`art/ship/fleet/ornithopter_scout/`. The extracted ship textures import as Lossy (WebP 0.8): lossless made the pck
28 MB, lossy 7.7 MB. Re-set that in a new texture's `.import` when a ship is added. Names shown in the game are
original (Drifter, Mantle...): never a film or book name such as the sheet file names use.

## The ships you fly are carriers

**The ships you fly are carriers** (the user, 2026-12-21: "The ship(s) we fly should be large carriers, keep the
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

## House designs as your hull

**House designs as your hull** (the user, 2026-12-23: "You should also be able ro use your planers ship as an option,
ans unlock it if you win with jt"; the rows are afd3's, `"class": "house"`, `"model": "house:<model>"`):
`Models.hull_ship(h)` loads the house glb and scales its own children by `Models.hull_fit(h)` (the row's `size` over
the model's largest dimension, measured once), so Main's box, muzzles, bay, orbit floor, console clearance, the
tow's start, the shield ring and the gates' ghost read it like any hull; `Models.hull_engine(h)` is every caller's
engine row for the player's hull (the house's nozzles from `Data.HOUSE_SHIPS`, fitted, in `Models.PLAYER_ENGINE`
pale cyan-white). Your ship is never tinted and has no banner light, so a side's patrol (tinted, banner, the side's
engines) is told from you at a glance. In play their maps stay at the traffic's 512; in the viewer `Models.full_maps` reads
the 1024 colour maps copied to `assets/models/houses/full/` (a39bb's yes, 2026-12-23: ~5.6 MB GPU for the one hull
shown, freed with it; ~2.7 MB more download for all 13; colour only, normal and glow maps stay capped).
`tools/house_hull_check.gd` (fit, drawn size, nozzles on the stern, stills
beside a patrol of the same house and in the viewer; fails 0). Fit, colour and check Claude's.

## House ships

**Where a rebuilt house ship meets the rest of the game** (2026-12-26, all merged on `ships-all`): a one-mesh ship has no material of
its own, only the shared `.tres` put on it, so whatever swaps its material must put that back (`Derelicts._undarken` did not: a
trap's ships would have woken bare). Their maps are painted dark and lifted by the glow map, so a wreck, its glow out, is
drawn `Derelicts.REBUILT` (1.9) paler or it is black on black. The shader list needed nothing new for them.

**Now (2026-12-26):** all thirteen are rebuilt with moving parts (above); what follows is
how their first models were made.

**House ships** (bb634a2): one model per approved v2 house sheet, flown by that house's patrols and escorts; glbs in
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

## Nacre and Astrel since 2026-12-29

The user picked from round two below: "A and c", Nacre A (from the Bloom) and Astrel C (from the Dividers). Built as shown, but
Nacre's stern, which was a bottle neck, is an engine block that flows from the hull (the coordinator). Moves, paint, sizes: Claude's.
- **Nacre** (`nacre2`, 7,592 triangles, 14 parts; one-mesh 5,661; 15 m long, 4.2 wide, 3.8 tall): `tools/build_nacre2.py`. In a fold the
  four plates part on their arms, hood up, cheeks out, keel down, over two bands of light; the great gun runs out of the lit throat to
  fire and the plates give; it lands on its keel plates and two legs.
- **Astrel** (`astrel2`, 5,932 triangles, 13 parts; one-mesh 4,015; 15 m long, 5.7 wide, 3.3 tall): `tools/build_astrel2.py`. The blade
  hulls swing wide on their bearings in a fold, off the lit bay, and lean together into a turn; guns run out of the tips; four legs.
- **How** (`tools/ship_finish.py`): the detailed ship of `ship_hull_kit.py` and a light one stand on the same hull curves; paint, glow and
  relief are baked from the first into the second's maps (halves that mirror share their place). Then `NS=256 sh tools/ship_import.sh
  nacre2`. `SHIP_CACHE=<dir>` keeps the bakes and `SHIP_REPAINT=1` with it repaints in 20 s: `look()` is judged in the game, whose warm
  light turned the midnight brown and the pearl pink (both are painted cooler than the design). Two traps: Blender's bake draws the whole
  scene once per detailed object, so they are joined first; the part of the glow map that lifts the paint is left off engine
  mouths, or their rims flare with the throttle.
- **Checks**: `tools/ship_clip.py -- nacre2` (parts running into each other at both ends of every move; its table copies the rig's,
  change both), `tools/ship_winding.py`, `tools/house_lineup.gd` (houses side by side in game light; `--side=Vael` in that side's tint).
- **Their box is their own** (no `"box"` in the rig rows): the first models' boxes, kept until now so that play did not change, were 8.3 x 7 m and
  12.5 x 13 m round ships 4 to 6 m wide, and shots would have stopped in empty space. So both are smaller targets than before, like
  Vael and Karst. Claude's pick.
- **For films**: `art/ship/houses/<house>/v3/<name>_film.blend` (on this PC only; 3.6 and 4.4 million faces; `-- film_only` makes it
  again): the detailed ship, procedural paint, every part under an empty at the game's pivot and name (`Hood`, `Cheek_R`, `Blade_R`...).
- The ships before (`assets/models/ships/nacre.*`, `nacre_*`, `astrel.*`, `astrel_*`) stay on disk, out of the export; their start
  screen pictures are in `art/ship/houses/<house>/v2/retired_start/`.

## New Nacre and Astrel ships: how they were picked (2026-12-29)

The user, 2026-12-29: "Can we redo nacre and astrels and make totally new designs". The same day they moved Astrel to
Vael's side (Lirr to Karst's), so Astrel is deep blue, bronze and parchment. Three rough shapes
a house, plain colours, no texture, no moving parts, not in the game. The ships in play are unchanged.
**Round two** (the user, the same day, of the shapes below: "They aren't spaceshipy enough", then "Dont totally drop the
shape inspiration it just shouldnt be so literal"; the coordinator's reading: first thought "spaceship", second thought the
seed). The same six seeds as armed capital ships about 16 m long. The four not picked are retired, files kept.
- Nacre: A, four unequal armour plates parting round a lit throat with the main gun; B, a frigate with grown outrigger
  booms; C, a nursery carrier, ribs closing over a lit hold in a four-boom frame. Astrel: A, two hulls joined by a wrung,
  lit waist over a straight keel; B, a dark glass in the fore deck between two armoured shoulders; C, a split bow, two
  unequal blade hulls opening from one stern.
- `tools/build_house_round2.py` (a function a design) on `tools/ship_hull_kit.py`: hulls lofted from a table of stations,
  their plates, seams, trenches, bays, shut gun covers and grown layers cut into the skin as relief; open wells at bow and
  stern for engines and guns. Pictures `<house>_designs_round2.png` and `v3_new_ships_in_their_factions_round2.png`. The six
  `<name>_round2.blend` (0.8 to 1.3 million faces, 20 to 40 MB each) are on this PC only until one is picked; `save` rebuilds them.
- Learned: dark or bronze squares in rows read as windows, so gun covers keep the hull's colour, in a groove; choose from
  block outlines first (curved tapering twin hulls look like claws, round-ended ones like a bone).

Round one, retired (files kept):
- Nacre: A the Bloom, B the Antler, C the Egg Case. Astrel: A the Hourglass, B the Mirror, C the Dividers. All Claude's ideas.
- `tools/build_house_sketches.py` (one function a design; its header has the command) on `tools/ship_sketch.py` (lofts,
  lathes, distance-field skins, plain materials, the sheet's camera and light). Files `art/ship/houses/<house>/v3/`: a
  .blend each (thinned to about 160,000 triangles; the pictures use the full mesh) and `<house>_designs.png`;
  `art/ship/houses/v3_new_ships_in_their_factions.png` sets them beside the other two ships of their side.
- Tried and dropped: a jellyfish bell for Nacre (its scalloped edges read as shells), a sundial blade on a dished deck for
  Astrel (read as a sailing boat), three claws on the Mirror (one always stood in front of the pool).

## Fighters

**Fighters** (`scripts/wing.gd`, `Main.wing`): hulls with a `bay` in `Data.HULLS` (Mantle 2, the Verdane house ship
2, Regent 4, Barge 6; Claude's picks) launch them from the console's Launch key (a delta-fighter symbol, on the helm
right of the stick; L on keys). They drop out under the carrier one by one, take places either side, go for pirates
within 280 of the
carrier, and fly home and dock when recalled or 2 s after the fight ends; a fold, dock or tow puts them straight
back aboard. Pirates shoot a fighter that is nearer them than the carrier; one shot down is lost (`RunState.wing`)
and replaced on docking at `Data.FIGHTER.cost` each (`RunState.restock`, a gold toast). One steering rule for
every mode (velocity turned toward a wanted one at a set rate), Main's ordinary bullets, at most six: cheap on
phones. Models: `assets/models/fighters/fighters.glb`, a mesh a kind (interceptor, bomber, drone, scout; real size,
nose -Z), loaded by `Models.fighter(kind)`; each kind's size and engine row in `Data.FIGHTER_KINDS`, each carrier's
mix by hull name in `Data.WINGS` (`Data.wing_kind(h, slot)`). Stats (speed, hp, guns) are still shared in
`Data.FIGHTER`. No bay upgrade yet (it would need a port tab).

## The ship viewer

**Now (2026-12-26):** the viewer sells nothing (the user: "the only way to upgrade should be those parts"). It opens in
flight from the console's Ship key and shows your ship, lit, with its fitted parts in a row under it; a tap on one gives
its name and what it does, and turns the ship to its place. Levels, markers and the docked way in are gone
(`trade-desk-and-port.md` "Shipyard and ships pages"); the old viewer is `scripts/ui/retired/ship_viewer_v1.gd.txt`.
What follows, to the next heading, describes that old one.

**Now (checked in the code 2026-12-24):** the shipyard tab is `YardDesk` (`trade-desk-and-port.md`), not this
viewer. Hull and repair are gone: the markers are engines, hold, shield and tank always, guns, fold and bay when
fitted. Only the viewer sells component levels (`RunState.upgrade`), and only while docked. Release 5 lost its
docked key (it was on the old parts page, which `YardDesk.ON` hides), so levels could not be bought; fixed 2026-12-24
in release 5b, live: the shipyard page's ship key, top right of the hologram (`YardDesk._view_b`, named
"Viewer"), opens it. While it is open the desk (`DeskHook._input`) and the shipyard's slots ignore taps, or its buy and
close keys, which lie over the desk, went to the desk; with the desk on, the port's hidden header takes no taps
(`PortUI`, sideways it lay over the key). Closing refreshes the port; the ships page's gauges follow the levels.
Check: `tools/yard_upgrade_check.gd` (dock, the desk's shipyard key, the ship key, the engine marker, buy, close; by
fake touches; fails 0 at 390x638, 360x640, 844x390).

**The ship viewer** (the user, 2026-12-21: "a shipviewer mode where you can check your components"):
`scripts/ui/ship_viewer.gd` (`ShipViewer`, `Hud.open_viewer()`), your hull full screen and lit in its own
SubViewport, turned by a drag, zoomed by a pinch or the wheel. Glowing markers on the engines (the hull's nozzles
in `Data.HULLS`), guns, hold, hull, fold drive and fighter bay (those from the model's bounds, nose -Z, so no
per-hull data); engines, hold and hull always, guns, fold and bay only when `ShipModules.components(run)` lists
them (the console agent's one list of fitted parts, which the console builds its controls from;
`ShipViewer.fitted`). Markers on the far side hide until you turn the ship. Tap one: the camera eases to it and a skinned panel shows
its level pips and number; docked it sells the next level (`RunState.upgrade`) and, on the hull, repair. It
replaced the shipyard list: the port's wrench tab opens it (the list page code is still in `port_ui.gd`, unused).
In flight it pauses the tree while open (it runs with `PROCESS_MODE_ALWAYS`). Opened in flight from the console's
Ship key (`Hud.open_viewer`). Claude's picks throughout.

## Modular ships (the separate builder)

**Modular ships** (the user, 2026-12-22): a separate system in `shipyard/` (part kit, joints, builder scene
`res://shipyard/builder.tscn`), not wired into the game and kept out of the export (`shipyard/*` in the exclude
filter). Everything is in DESIGN.md "Shipyard: modular ships". The parts are cut out of five fleet ships, the guns modelled
(copies; the fleet models are untouched): rebuild them with `shipyard/tools/build_cut_parts.py` and then `--import`.
Godot pulls textures out of a glb exported with materials,
so the parts are exported with none (`export_materials="NONE"`; the UVs survive) and given the shared material in
code.

## History: how the fleet's first models were made

**Now (checked in the code 2026-12-24):** retired for the seven rebuilt ships. The highliner (08, `spacing_guild`)
wore its model from here until 2026-12-26.

**The fleet** (2026-12-20; the user: "please create versions of these other ship art I made"): nine models from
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

## History: the first player ship

The old player ship (v1: the generator mesh with the sheet projected on it, 6 m, built by
`tools/build_player_ship.py`) is retired in `art/ship/retired_v1_live/` (glb, textures, imports). v2 (hard-cut
plates, `build_player_ship_v2.py`) is in `art/ship/retired_v2/`; the user, of v2: "looks way less like the concept
art than the first". Generator inputs for those: `tools/crop_ship_sheet.py`, `tools/prep_ship_views.py`,
`art/ship/views*/`; `art/ship/ship_gen_raw.glb` is v1's raw shape (gitignored).

## One shield, one guns, one engine; fights by ship parts (2026-12-26)

**One of each at a time** (Claude's call; `RunState.ONE_EACH`, `rival_part`, `swap_price`): the heavy part takes the light
one's slot, slots full or not, and the light one's half price comes off what you pay. A light part is not on offer beside its
heavy one. The shipyard shows it without words: the old part small with two passing arrows on the plate, and lifted out over
its slot. Why: with all four shield and gun parts together three raiders on day 120 took 6% of the shield in 3 s.

`tools/parts_fight.gd`: the bot in a Drifter against raiders as strong as Traffic makes them that day, 8 fights a row. It flies
straight at them and never dodges, so read the rows against each other. Lowest shield (median) and seconds:

| | no parts | light shield and guns | heavy shield and guns |
| --- | --- | --- | --- |
| day 10, one raider | 94%, 2 s | 100%, 2 s | 100%, 1 s |
| day 50, two | 77%, 7 s | 91%, 3 s | 97%, 2 s |
| day 120, three | 3%, 14 s, 1 of 8 lost | 82%, 7 s | 88%, 6 s |
