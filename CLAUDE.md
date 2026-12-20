# Sirocco: notes for future sessions

Read `README.md` (controls, commands, tests owed) and `DESIGN.md` (rules, numbers, the user's words). History of the
user's calls: `C:\Users\stewa\.claude\projects\C--Projects-FrontRangeInstituteGames\memory\sirocco.md`.

## State (2026-12-19)
First playable: flight, docking, market, shipyard, repair, four encounter kinds, map, end of run, dev panel, bot.
On the arcade as a secret test cart (code SIROCCO, no scores), github.com/Sclondon/Sirocco (branch `master`, Pages
from master /). Export: `"$G" --headless --path . --export-release "Web" build/index.html`, commit `build/` with the
source, then bump `?v=` on SIROCCO_URL in the site's games.tsx (`arcade-publish` skill). Godot 4.8's export templates
are in the Steam folder's `editor_data/export_templates/4.8.stable` (self-contained mode), not %APPDATA%.

## Whose calls
- The user's: Trade Winds-style trading between planets you fly up to; encounters like pirates; ships are spaceships,
  not boats; build the game first, visuals later; travel between solar systems, not one star; no rings on planets;
  no dust storms (2026-12-20).
- Claude's picks (not confirmed): four systems of 2-3 planets each, their places, themes and wind names; the name
  Sirocco and the planet names; 150 days at 4 s a day; the goods, prices and upgrade
  numbers; flight on a flat plane with a chase camera; the encounter set and odds; web/phone-first GL Compatibility
  (the user was asked web vs PC and did not answer).

## Conventions
- No physics engine in play: ships, shots and hits are moved and checked by distance in `main.gd`.
- Everything happens on the plane y = 0; `Ship.heading` is yaw, forward is `(-sin h, 0, -cos h)`.
- The map lives in `Data.SYSTEMS` (star places) and `Data.PLANETS` (each with `system`, `angle`, `orbit`); use
  `Data.planet_pos`, `Data.system_pos`, `Data.system_at`, never a star at the origin.
- Placeholder models are built in `scripts/models.gd` from primitives. When the look is set, replace them with
  Blender models (`blender-models` skill) and keep colour in textures (C:\Projects\CLAUDE.md).
- UI is built in code in `scripts/ui/`. Use `set_anchors_and_offsets_preset`, not `set_anchors_preset`, on fresh
  controls (the latter keeps their zero size: the port list came out empty).
- Flight controls (`TouchPad`) read touches in `_input` so several fingers work at once; menus use plain Buttons.
- The dev panel is on in editor Play runs and with `-- --dev`.
