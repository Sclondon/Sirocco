# Sirocco (placeholder name)

A space trading game after Trade Winds, with a desert-planet look to come. Fly a small ship between seven planets
round a star, buy cheap and sell dear, upgrade the ship, and deal with pirates, wrecks, dust storms and passing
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
| Orbit button, top right | M / Tab | Star chart; tap a planet to set course |
| Port: scales / wrench tabs | | Market / shipyard |
| Port: chevrons down, minus, plus, chevrons up | | Sell all, sell one, buy one, buy as many as fit |
| Port: rocket | | Launch |

Labels over the view give each planet's name and days away; arrows at the edge point to planets off screen
(the course planet brighter), red marks are pirates, blue a wreck to salvage, orange a dust storm.

In the market a green price is cheap here (the planet makes it), red is dear (it wants it). Under a good you hold:
how many and the average you paid, green when selling here would be a profit.

## Run it

```sh
G="/c/Program Files (x86)/Steam/steamapps/common/Godot Engine/godot.windows.opt.tools.64.exe"
"$G" --path .                      # play
"$G" --path . -- --dev             # with the dev panel (also F1, or five quick taps on the day readout)
"$G" --path . -- --bot             # the bot flies, trades and fights by itself
```

Dev panel: +1000 gold, repair, force each encounter, +10 days, warp to course, end run.

## Tests

```sh
"$G" --headless --path . --import                                                          # after new class_names
"$G" --headless --path . --audio-driver Dummy --fixed-fps 60 -s res://tests/smoke.gd </dev/null   # bot plays 2 min
"$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x844 -s res://tests/shots.gd -- --out=<dir>
```

`shots.gd` saves title, port market, shipyard, flight, pirate card, fight, map, trader and end screens at the
window's size (also take 720x1170 and 1280x720).

### Tests owed (the design is still being shaped, so these wait for a stopping point)

- Touch: real multi-touch in a window (steer + throttle + fire at once), and on a phone in a web build.
- Web export preset and a browser check (none made yet; no `export_presets.cfg`).
- Market maths: buy/sell symmetry (no profit from buying and selling in one port), drift over 150 days.
- Encounter balance: pirate strength by day, whether the base ship can win or must pay, storm damage, losing all
  hull (towed, cargo lost).
- Full run to day 150 by the bot: end card, best score saved.
- Attract script for a preview film (`tests/attract.gd`), when it goes toward the arcade.
- Winding/inside-out check once real models replace the primitives.

## Files

- `main.tscn` / `scripts/main.gd`: the world, flight, combat, encounters, flow (title, port, map, end), bot.
- `scripts/data.gd`: goods, planets, upgrade costs. `scripts/run_state.gd`: one run's money, cargo, markets.
- `scripts/ship.gd`, `scripts/pirate.gd`: movement on the plane; pirate chase and fire.
- `scripts/models.gd`: placeholder looks from primitive meshes.
- `scripts/ui/`: `hud.gd` (all screens), `port_ui.gd`, `map_ui.gd`, `popup_ui.gd` (encounter and end cards),
  `markers.gd`, `touch_controls.gd` (stick, lever, fire), `icon.gd` (drawn symbols), `dev_panel.gd`.
- `art/concept/`: the first concept pictures (wooden galleons, rejected by the user: not used). `.gdignore`d.

Assets: none from outside; everything is drawn in code.
