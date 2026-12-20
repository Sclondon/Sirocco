# Sirocco: notes for future sessions

Read `README.md` (controls, commands, tests owed) and `DESIGN.md` (rules, numbers, the user's words). History of the
user's calls: `C:\Users\stewa\.claude\projects\C--Projects-FrontRangeInstituteGames\memory\sirocco.md`.

## State (2026-12-19)
First playable: flight, docking, market, shipyard, repair, four encounter kinds, map, end of run, dev panel, bot.
On the arcade (live build bff33e1, 2026-12-20, site PR #288) as a secret test cart (code SIROCCO, no scores), github.com/Sclondon/Sirocco (branch `master`, Pages
from master /). Export: `"$G" --headless --path . --export-release "Web" build/index.html`, commit `build/` with the
source, then bump `?v=` on SIROCCO_URL in the site's games.tsx (`arcade-publish` skill). Godot 4.8's export templates
are in the Steam folder's `editor_data/export_templates/4.8.stable` (self-contained mode), not %APPDATA%.

## Whose calls
- The user's: Trade Winds-style trading between planets you fly up to; encounters like pirates; ships are spaceships,
  not boats; build the game first, visuals later; travel between solar systems, not one star; no rings on planets;
  no dust storms (2026-12-20); distant systems shrink and grow to true size as you approach, and a galaxy under the
  play plane for depth (2026-12-20; the curve, distances and galaxy look are Claude's picks).
- Claude's picks (not confirmed): four systems of 2-3 planets each, their places, themes and wind names; the name
  Sirocco and the planet names; 150 days at 4 s a day; the goods, prices and upgrade
  numbers; flight on a flat plane with a chase camera; the encounter set and odds; web/phone-first GL Compatibility
  (the user was asked web vs PC and did not answer).

## Conventions
- No physics engine in play: ships, shots and hits are moved and checked by distance in `main.gd`.
- Everything happens on the plane y = 0; `Ship.heading` is yaw, forward is `(-sin h, 0, -cos h)`.
- The map lives in `Data.SYSTEMS` (star places) and `Data.PLANETS` (each with `system`, `angle`, `orbit`); use
  `Data.planet_pos`, `Data.system_pos`, `Data.system_at`, never a star at the origin.
- Distant systems are drawn shrunk about their star (the user, 2026-12-20): `Main._scale_systems` moves and scales
  the `planets` nodes, star nodes and light reach each frame. So `planets[i].position` is where a planet is DRAWN;
  game logic (docking, collisions, bot, course, towing) must use `Data.planet_pos(i)`. On-screen marks use the drawn
  place and `main.system_scale(s)`.
- The galaxy under the plane is two baked pictures in `assets/galaxy/` (made by `tools/make_galaxy.gd`, then
  `--import`; mipmaps on in their .import) on additive unlit quads; colour lives in the pictures, not a shader.
- Placeholder models are built in `scripts/models.gd` from primitives. When the look is set, replace them with
  Blender models (`blender-models` skill) and keep colour in textures (C:\Projects\CLAUDE.md).
- The player's ship is `assets/models/player_ship.glb`: **v1 again** (the generator mesh with the sheet projected on
  it, 6 m, 12k triangles, PNG colour + normal; built by `tools/build_player_ship.py`). The user, 2026-12-20, of v2:
  "looks way less like the concept art than the first", so v2 and its build script are retired in
  `art/ship/retired_v2/` (`build_player_ship_v2.py`, raw shape and `views_gen/` there too). What v2 was:
  6 m, ~760 triangles, hard-cut flat plates, 0.36 MB,
  from the user's design sheet (`art/concept/ship_sheet_user.png`, 2026-12-20; the user: "Try the generator again,
  then make it hard cuts"). Its script (Blender, no inputs) built it from plates: a lofted octagon
  hull whose stations were measured off the local Hunyuan3D-2mv shape, hex engine pods with hex intakes, deck scoops,
  spine, keel, side strakes and a faceted canopy, unioned (exact boolean) into one closed mesh, flat shaded; colour in
  one texture (a palette shade per flat plate, baked dark seams on every hard edge, panel lines, dark glass and slatted
  intakes), JPEG in the glb. Rebuilding from plates instead of cleaning the generator mesh was Claude's pick (the
  generator's surface stayed soft; remesh, planar decimate and plane snapping gave crumpled facets).
  Generator inputs: `tools/crop_ship_sheet.py` cuts the sheet into `art/ship/views/`, `tools/prep_ship_views.py` puts
  them on square canvases at one shared scale (`art/ship/views_gen/`, beam 0.40 x length) for the server's
  `recenter: false`; that raw result is `art/ship/retired_v2/ship_gen_raw.glb` (seed 7, gitignored, reference only);
  `art/ship/ship_gen_raw.glb` is v1's raw shape again. Pirates still use the primitive
  placeholder in `Models.ship`.
- **The fleet** (2026-12-20; the user: "please create versions of these other ship art I made"): nine models from
  the user's turnaround sheets `art/concept/user_ships/00-08` (one row of five equal-scale views: front, left, top,
  right, rear), in `assets/models/ships/<name>.glb`, NOT used by the game yet. One pipeline, a row per ship in
  `tools/fleet_ships.py` (sizes = largest dimension in m, triangle budgets, upright sheets: Claude's picks):
  `ai3d venv python tools/cut_fleet_sheet.py all` -> start the 2mv server -> `sh tools/gen_fleet.sh 7 <names>` ->
  stop the server -> `sh tools/build_fleet.sh <names>` (Blender, ~1 min each) -> `tools/look_fleet.py look|spin`.
  Each glb: 7-10k triangles, ~0.5-0.9 MB, colour + normal JPEG, nose -Z, centred. `.blend` and texture PNGs in
  `art/ship/fleet/<name>/`; raw generator shapes and `views_gen/` gitignored. 01 monolith and 06 Bene Gesserit are
  drawn nose-up: generated standing (front, left, right, rear as drawn; the middle view unused) and laid down;
  `front_up` picks which face ends on top (Claude's reading: monolith fin up, Bene Gesserit smooth face up).
- UI is built in code in `scripts/ui/`. Use `set_anchors_and_offsets_preset`, not `set_anchors_preset`, on fresh
  controls (the latter keeps their zero size: the port list came out empty).
- Flight controls (`TouchPad`) read touches in `_input` so several fingers work at once; menus use plain Buttons.
- The dev panel is on in editor Play runs and with `-- --dev`.
