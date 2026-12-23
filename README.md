# Sirocco (placeholder name)

A space trading game after Trade Winds, with a desert-planet look to come. Fly a ship between fourteen
solar systems of the Milky Way (twelve great houses, the imperial throne and our own Sol; 46 planets and moons, 28 with ports), buy cheap and sell dear, upgrade the ship, and deal with pirates, wrecks and passing
traders. A run lasts 150 days; the score is net worth (gold plus cargo at base price) at the end.

First playable, 2026-12-19. Looks are placeholders (Godot primitive shapes, drawn symbols); gameplay first, visuals
later, per the user. See `DESIGN.md` for the rules and numbers, `CLAUDE.md` for notes to future sessions.

Godot 4.7+ (runs on 4.8), GL Compatibility, portrait phone first (720x1280 base, stretches to landscape).

## Controls

The flight controls are a 3D cockpit console along the bottom of the screen; its parts move when touched, and
several fingers work at once (steer, fire and the fold lever together). A mouse works as a finger. The right
housing's controls come from what the ship has fitted (`scripts/ship_modules.gd`): no fighter bay, no launch key (a
blank cover instead); what doesn't fit there becomes a button on the screen.

| On screen | Keys | What |
| --- | --- | --- |
| Stick (left housing; a touch anywhere on it) | W thrust, A/D or arrows turn | The ship moves only while it is pushed: how far is the thrust, which way the turn (pushed up flies on, sideways turns, pulled back comes about); let go and it coasts to a stop |
| | R / C (PgUp / PgDn) | Over a planet: climb and dive; climb past the top of the orbit to leave |
| Screen (middle housing) | | Scanner (blips by kind, stations, gates, your course as an arrow on the rim; your heading is up), course and days to go (or the world you can dock at), hull, fuel and speed; hails from traders and pirates (tap a reply in the lower half) |
| Big crosshair button (right housing; a touch anywhere else on it) | Space (hold) | Fire (shots bend a little toward a pirate in front) |
| Fold lever (right housing, its channel; lamps fill as it charges) | F | Flip it up: the fold drive charges and engages (a much faster travel mode, anywhere; drops out at the course planet or just short of a planet or star ahead); bring it back down: drop out. A tap throws it either way |
| Dock key (middle, under the screen; lit when you can dock, the world's name on the screen) | E / Enter | Dock when close to a planet |
| Leave key (middle, beside dock, lit in orbit) | | Leave a planet's orbit, back to open space |
| Launch key (right housing, top left; a fighter symbol, lit when it can be used; only with a fighter bay) | L | A carrier with a fighter bay (Mantle 3, Regent 4, Barge 6) puts its fighters out; again calls them home. They escort, go for pirates near you, and come home when the fight is over. A port replaces lost ones on docking |
| Chart key (left housing, top left) | M / Tab | Star chart: tap a system to zoom in, a planet to set course, the arrow to zoom out |
| Ship key (left housing, top right) | | Ship viewer |
| Port: scales / wrench / ship tabs | | Market / upgrades and repair / hulls (buy a different ship; a check marks yours) |
| Port: chevrons down, minus, plus, chevrons up | | Sell all, sell one, buy one, buy as many as fit |
| Port: rocket | | Launch |

Point the ship at a planet of the system you are in, the course planet or another system (a glowing point from
afar) and its name and days away show over it. A gold ring marks the course target, with an arrow at the screen
edge when it is off screen; red rings are pirates, a blue ring (and edge arrow) a wreck to salvage.

In the market a green price is cheap here (the planet makes it), red is dear (it wants it). Under a good you hold:
how many and the average you paid, green when selling here would be a profit.

## Run it

```sh
G="/c/Program Files (x86)/Steam/steamapps/common/Godot Engine/godot.windows.opt.tools.64.exe"
"$G" --path .                      # play
"$G" --path . -- --dev             # with the dev panel (also F1, or five quick taps on the day readout)
"$G" --path . -- --bot             # the bot flies, trades and fights by itself
# web build: export, then ALWAYS patch (unpatched, the page's JS heap grows ~15 MB a minute; see the tool's header)
"$G" --headless --path . --export-release "Web" build/index.html
node tools/patch_web_gl.js build/index.js
```

Dev panel: +1000 gold, repair, force each encounter (pirates, wreck, trader), next hull (paid for), +10 days, warp to course, end run;
sliders for the shrinking of distant systems (full-size distance, smallest-size distance, smallest size, point
distance, point size), for the planets and star shrinking inside a system (full-size distance, smallest-size
distance, smallest size) the galaxy below (depth, brightness)
and the fold drive (speed, charge time, wake strength).

## Tests

```sh
"$G" --headless --path . --import                                                          # after new class_names
"$G" --headless --path . --audio-driver Dummy --fixed-fps 60 -s res://tests/smoke.gd </dev/null   # bot plays 2 min
"$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x844 -s res://tests/shots.gd -- --out=<dir>
```

`shots.gd` saves title, port market, shipyard, flight, pirate card, fight, chart (all systems and one system),
trader and end screens at the
window's size (also take 720x1170 and 1280x720).

### Tests owed (the design is still being shaped, so these wait for a stopping point)

- The flight console v2 (2026-12-21: futuristic look, screen, modules, stick-only thrust, fold lever): checked with
  fake touches at 390x844 and 844x390 for a basic ship and a fully kitted carrier with a made-up extra module
  (`tools/console_shots.gd --kit=basic|carrier --extra`): stick thrust and coast, lever pull engages and push drops
  out, launch, hails answered on the screen; smoke test passed. Owed: the screen's legibility on a real phone (it is
  about 135x100 pt at 390 wide), the screen viewport's cost on a phone (a third viewport, 512x389, redrawn every
  frame), the web build. Also owed from v1: real fingers on a phone in a web build (hit areas, the stick's reach), its cost
  on a phone (a second 3D viewport the width of the screen, ~5k triangles, MSAA 2x), 720x1170 and tablet shapes,
  whether markers' edge arrows at the bottom are hidden behind it.
- Touch: real multi-touch in a window (steer + throttle + fire at once), and on a phone in a web build.
- Market maths: buy/sell symmetry (no profit from buying and selling in one port), drift over 150 days.
- Encounter balance: pirate strength by day, whether the base ship can win or must pay, losing all hull (towed,
  cargo lost); how many encounters a long leg between systems brings (about 2-3 at base speed).
- Solar systems (2026-12-20): a full run's pacing at 4 s a day with 40-90 s legs (enough trips in 150 days?);
  route profits between each pair of systems; the chart at 720x1170 and 1280x720 and tapping it on a phone; flying
  from one system to another by hand (the bot's star-avoiding only checked in a 2-minute run).
- Full run to day 150 by the bot: end card, best score saved.
- Attract script for a preview film (`tests/attract.gd`), when it goes toward the arcade.
- Fold drive and effects (2026-12-20): engine glows checked from behind on every model (`tools/engine_probe.gd`) and
  in flight for Drifter, Lancer and Wheel; the fold, a laser fight and the wake checked in stills at 390x844 and
  1280x720 (`tools/fx_shots.gd`). Owed: frame rate on a phone during a fold and a busy fight (sprites and tweens per
  shot), the web build in a browser (the wake shader compiling under WebGL), the fold button by touch, the bot never
  folds (so the smoke test does not cover it), a full run's pacing with the fold.
- Winding/inside-out check of the fleet glbs in game; the hull prices against a full run's earnings (can a player reach Veil or Regent in 150 days?); fights in the big hulls (camera, hit distance).

## Files

- `main.tscn` / `scripts/main.gd`: the world, flight, combat, encounters, flow (title, port, map, end), bot.
- `scripts/data.gd`: goods, planets, upgrade costs. `scripts/run_state.gd`: one run's money, cargo, markets.
- `scripts/ship.gd`, `scripts/pirate.gd`: movement on the plane; pirate chase and fire.
- `scripts/models.gd`: the fleet ships (glb from `assets/models/ships/`), planets and stars (shared shaders in
  `shaders/`, maps baked by `tools/bake_planets.gd` into `assets/planets/` and `assets/stars/` from each planet's
  `look` in `data.gd`), placeholder wrecks from primitive meshes.
- `scripts/ui/`: `hud.gd` (all screens), `port_ui.gd`, `map_ui.gd`, `popup_ui.gd` (encounter and end cards),
  `markers.gd`, `console.gd` + `console_model.gd` (the 3D flight console, model from `tools/build_console.py`), `control_state.gd`; `touch_controls.gd` (the old flat stick, lever and fire: retired, unused), `icon.gd` (drawn symbols), `dev_panel.gd`.
- `art/concept/`: the first concept pictures (wooden galleons, rejected by the user: not used). `.gdignore`d.

- `scripts/galaxy.gd`: the galaxy of single stars under the plane (one MultiMesh).
- `scripts/traffic.gd`: pirates, traders and wrecks going about their business round the player; meetings start
  the encounter cards. `tools/traffic_shots.gd` pictures them; `tools/wake_shots.gd` the fold's wake.
- `scripts/fold_drive.gd`: the fold drive (its rules, button; it stirs the galaxy for the wake). `scripts/fx/`: `fx.gd` (shared effect materials,
  meshes, laser bolts, flashes), `engine_glow.gd` (a hull's engine glow from its data row), `wake.gdshader` (the
  galaxy's star and haze shader, which draws the wake).

Assets: none from outside. The galaxy's glow and haze textures in `assets/galaxy/` are baked by `tools/bake_galaxy.gd`
(run it with `-s`, then `--import`). `galaxy.png`, `galaxy_stars.png` and `tools/make_galaxy.gd` are retired, unused.
The effect textures in `assets/fx/` are baked by `tools/bake_fx.gd` the same way. `tools/engine_probe.gd` looks at
each model from behind over a half-metre grid (to place nozzles), `tools/fx_shots.gd` takes stills of the engines, a
fight and a fold (`--gif` saves frames of the fold, `--hull=N` flies another hull).
