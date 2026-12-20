# Sirocco (placeholder name)

A space trading game after Trade Winds, with a desert-planet look to come. Fly a ship between four solar
systems (nine planets), buy cheap and sell dear, upgrade the ship, and deal with pirates, wrecks and passing
traders. A run lasts 150 days; the score is net worth (gold plus cargo at base price) at the end.

First playable, 2026-12-19. Looks are placeholders (Godot primitive shapes, drawn symbols); gameplay first, visuals
later, per the user. See `DESIGN.md` for the rules and numbers, `CLAUDE.md` for notes to future sessions.

Godot 4.7+ (runs on 4.8), GL Compatibility, portrait phone first (720x1280 base, stretches to landscape).

## Controls

| On screen | Keys | What |
| --- | --- | --- |
| Stick, bottom left | A/D or arrows | Steer left/right |
| Lever, bottom right | W/S or up/down | Throttle (stays where you leave it) |
| Crosshair button | Space (hold) | Fire (shots bend a little toward a pirate in front) |
| Dock button (top, shows the planet's name) | E / Enter | Dock when close to a planet |
| Orbit button, top right | M / Tab | Star chart: tap a system to zoom in, a planet to set course, the arrow to zoom out |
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
```

Dev panel: +1000 gold, repair, force each encounter (pirates, wreck, trader), next hull (paid for), +10 days, warp to course, end run;
sliders for the shrinking of distant systems (full-size distance, smallest-size distance, smallest size, point
distance, point size), for the planets and star shrinking inside a system (full-size distance, smallest-size
distance, smallest size) and the galaxy below (depth, brightness).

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

- Touch: real multi-touch in a window (steer + throttle + fire at once), and on a phone in a web build.
- Market maths: buy/sell symmetry (no profit from buying and selling in one port), drift over 150 days.
- Encounter balance: pirate strength by day, whether the base ship can win or must pay, losing all hull (towed,
  cargo lost); how many encounters a long leg between systems brings (about 2-3 at base speed).
- Solar systems (2026-12-20): a full run's pacing at 4 s a day with 40-90 s legs (enough trips in 150 days?);
  route profits between each pair of systems; the chart at 720x1170 and 1280x720 and tapping it on a phone; flying
  from one system to another by hand (the bot's star-avoiding only checked in a 2-minute run).
- Full run to day 150 by the bot: end card, best score saved.
- Attract script for a preview film (`tests/attract.gd`), when it goes toward the arcade.
- Winding/inside-out check of the fleet glbs in game; the hull prices against a full run's earnings (can a player reach Veil or Regent in 150 days?); fights in the big hulls (camera, hit distance).

## Files

- `main.tscn` / `scripts/main.gd`: the world, flight, combat, encounters, flow (title, port, map, end), bot.
- `scripts/data.gd`: goods, planets, upgrade costs. `scripts/run_state.gd`: one run's money, cargo, markets.
- `scripts/ship.gd`, `scripts/pirate.gd`: movement on the plane; pirate chase and fire.
- `scripts/models.gd`: the fleet ships (glb from `assets/models/ships/`), planets and stars (shared shaders in
  `shaders/`, maps baked by `tools/bake_planets.gd` into `assets/planets/` and `assets/stars/` from each planet's
  `look` in `data.gd`), placeholder wrecks from primitive meshes.
- `scripts/ui/`: `hud.gd` (all screens), `port_ui.gd`, `map_ui.gd`, `popup_ui.gd` (encounter and end cards),
  `markers.gd`, `touch_controls.gd` (stick, lever, fire), `icon.gd` (drawn symbols), `dev_panel.gd`.
- `art/concept/`: the first concept pictures (wooden galleons, rejected by the user: not used). `.gdignore`d.

- `scripts/galaxy.gd`: the galaxy of single stars under the plane (one MultiMesh).

Assets: none from outside. The galaxy's glow and haze textures in `assets/galaxy/` are baked by `tools/bake_galaxy.gd`
(run it with `-s`, then `--import`). `galaxy.png`, `galaxy_stars.png` and `tools/make_galaxy.gd` are retired, unused.
