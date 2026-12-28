# Sirocco: notes for future sessions

A space trading game after Trade Winds, with the look of a desert-planet saga (placeholder name). You fly a carrier
between 25 solar systems of a real Milky Way map, buy and sell cargo as playing cards (sets pay like poker hands), back
one of four factions in a war for territory, and fight or rob other ships. A run is 150 days; the score is what you
are worth, more if your side takes the throne. Godot 4.8, GL Compatibility, web first, phone portrait first.

This file is the short version: read it, then only the topic file for the area you work on (index below).

## Where things are
- **State, what is live, what is open**: the memory files `sirocco-handover.md` (start there) and `sirocco.md` (the
  user's calls in their words, every release), both in
  `C:\Users\stewa\.claude\projects\C--Projects-FrontRangeInstituteGames\memory\`.
- **Work happens** on branch `cards`, in the worktree `C:\Projects\FrontRangeInstituteGames\Sirocco-wt-cards`. The
  checkout `Sirocco` beside it is older. The live game is `master` on github.com/Sclondon/Sirocco, Pages from `build/`;
  the arcade links it from the site's games.tsx with `?v=`.
- `README.md`: controls and commands. `DESIGN.md`: rules, numbers, the user's words (where two bullets disagree, the
  code is right).
- `docs/notes/`: how each part works and why, with the decisions (not loaded by itself, not exported).
- **Only on this PC**, not in the project's history: `art/concept/` and most of `art/busts/gen/` (~950 MB of raw
  generated shapes). Don't clear them. The older concept pictures named in the notes (ships, houses, panels) are in
  the `Sirocco` checkout's `art/concept/`.

## State (2026-12-24)
**Release 5**, the big update: seven rebuilt ships with moving parts, characters made from their pictures, eleven voices,
a wake that only bends space, selling combos with the planet's cards, an encounter box that never resizes, card look 2,
faction logos, shipyard and ships pages in the 3D desk's make. The live build and its way-back tag are in the handover
file. Release 5 lost the way to buy hold, shield, engine, gun and tank levels (the new shipyard page had no ship key);
fixed in release 5b, live 2026-12-24 (`docs/notes/ships.md`, "The ship viewer"). On the arcade since 2026-12-21, open to everyone, no scores, not featured (the user's call).

## Run, check, export
```sh
G="/c/Program Files (x86)/Steam/steamapps/common/Godot Engine/godot.windows.opt.tools.64.exe"
"$G" --path .                      # play (-- --dev the dev panel, -- --bot the bot plays)
"$G" --headless --path . --audio-driver Dummy --import     # after new files or class names
"$G" --headless --path . --audio-driver Dummy --fixed-fps 60 -s res://tests/smoke.gd </dev/null   # bot, 2 min
"$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x844 -s res://tools/<check>.gd
"$G" --headless --path . --export-release "Web" build/index.html
node tools/patch_web_gl.js build/index.js                  # ALWAYS after an export
```
- **Never ship an unpatched export**: without the patch the page's memory grows ~15 MB a minute and phones kill the tab.
  Export after a full import. Then commit `build/` and bump `?v=` (the `arcade-publish` skill; details in
  `docs/notes/memory-and-web.md`).
- Every tool's header says what it does and its command. Which check covers what, and the checks that are known to
  fail: `docs/notes/testing.md`. Phone sizes: 390x844, 360x640, 390x638 (a browser with its bars), 844x390.
- Switches for a run, after `--`: `--old-ships`, `--old-busts`, `--no-desk`, `--port-now`, `--ui-v1`,
  `--display-face=`, `--territory-test`.

## Rules that bite everywhere
**The world**
- No physics engine: ships, shots and hits are moved and checked by distance in `scripts/main.gd`. Everything is on
  the plane y = 0; `Ship.heading` is yaw, forward is `(-sin h, 0, -cos h)`. Over a planet (`ship.sphere`) forward is
  `ship.dir`, in 3D.
- **One plane, no layers** (they were removed 2026-12-23; tag `layers-v1`).
- `planets[i].position` is where a planet is DRAWN (systems shrink with distance). Game logic uses `Data.planet_pos(i)`,
  `Data.system_pos`, `Data.system_at`; never a star at the origin, never a place nudged by hand (real star positions).
- **Port ids run past the planets**: stations are ports of their own. Check `Data.is_station(p)` before indexing
  planets with a port or course id.
- One system at a time is a real place (`Main.active_system`); every other is a point of light.
- **No hull and no repair**: the shield is all a ship has. `run.hull` is an old name for it. There is no top panel
  (`hud.top_bar` is always null).
- **Parts are the only upgrades** (the user, 2026-12-26): no component levels; a ship part is a `Cards.PARTS` row with
  "ship", read through `RunState.ship_bonus`.
- Fuel is spice cards only; cruising burns none.
- **No box opens during a fight**, and hails, patrols and envoys all ask `Traffic.may_hail` / `may_meet` /
  `may_stop`: use those for any new meeting. Every word said is in `scripts/encounter_lines.gd`.
- Ships are made and removed only out of sight, and shrink with distance (`FarSize`): never pop.

**Phones and the web**
- Every new shader is a program the browser compiles (a freeze): record `tools/web_shaders.json` again after shader or material
  changes (`docs/notes/phone-speed.md`). Reuse Fx's materials, the galaxy's star shader and
  the shared planet shaders; colour lives in textures and data. No GPU particles (not in Compatibility).
- Anything timed by `TIME` runs a whole number of cycles an hour, or it jumps when Godot's clock wraps.
- Memory is tight (`docs/notes/memory-and-web.md` has the numbers): lossy textures in the `.import`,
  `meshes/create_shadow_meshes=false` on glbs, 2x MSAA on dense screens, views let go while hidden. No LODs on baked,
  camera-mapped models (the console).
- The port's pages are built over frames on the approach and freed far off: check `PortUI.built()` before reading them
  in flight.
- Many `.import` files changed at once is Godot regenerating them, not an edit. Never run Godot mid-merge.

**Looks and words**
- The cards' look is approved and locked: change it only on the user's word. Any copy of it (towed cards, ghosts,
  demand cards) keeps in step with `GoodsCard`.
- Fonts only from `scripts/ui/fonts.gd`; nothing under 32 units; taps at least 96 units. Symbols over words.
  `set_anchors_and_offsets_preset`, not `set_anchors_preset`, on fresh controls.
- Never call `draw_*` on the star chart directly: use its `_c_*` functions (it draws in batches).
- Names in the game are original: never a film or book name, as some model file names are.
- No rings by default, no dust storms, no wooden boats, no low-poly leaf trees, no Halloween (the user).
- Retire, don't delete; and add what you retire to the export's `exclude_filter`.
- Don't let a character drift from its concept: compare the two side by side before showing it. Picture heads without
  glass; the generator can't do it.

## Map of the code
`scripts/main.gd` (`Main`) owns the world, the flow (title, port, flight, chart, box, end), flight, orbit, landing, the
chase camera, bullets and the bot. `scripts/run_state.gd` (`RunState`) owns one run's rules: money, hand, tables, prices,
deals, fuel, upgrades, parts, demands, territory, reputation, piracy, unlocks; `scripts/cards.gd` the cards and sets,
`scripts/data.gd` (`Data`) every fixed table and the map's places, `scripts/market_history.gd` past prices,
`scripts/lane_traders.gd` the 48 traders. In space: `scripts/ship.gd`, `scripts/dash.gd`, `scripts/fold_drive.gd`,
`scripts/wing.gd` (fighters), `scripts/ship_rig.gd` (moving parts), `scripts/models.gd` (loads and builds looks),
`scripts/galaxy.gd` (stars, haze, the wake), `scripts/wonders.gd` (black hole, nebulae, comets), `scripts/gates.gd` (the
highliners), `scripts/lanes.gd` (traffic, patrols, stations placed), `scripts/traffic.gd` (pirates and who may meet you),
`scripts/piracy.gd` and `scripts/fight.gd` (shooting, shields, robbery), `scripts/derelicts.gd`, `scripts/skirmish.gd`,
`scripts/card_tow.gd` (cards towed behind ships), `scripts/solids.gd` (what to steer round), `scripts/far_size.gd` and
`scripts/flight_scale.gd` (drawn sizes), `scripts/station_wheel.gd` and `scripts/station_dock.gd`, `scripts/port_view.gd` (the
docked camera). Effects are in `scripts/fx/` (`fx.gd` shared materials, `wake_lens.gd` the wake's refraction,
`flight_overlay.gd` curtains, routes and notes). Sound: `scripts/sound.gd` and `scripts/voice.gd` (autoloads `Sounds`,
`Voices`). Screens are in `scripts/ui/`, built in code by `scripts/ui/hud.gd`: `title_view.gd` and `start_pick.gd`; the flight
desk `console.gd`, `console_model.gd`, `console_screen.gd`, `ledger.gd`, `shield_band.gd`, `fuel_bubble.gd`,
`notice_projector.gd`, `markers.gd`; the port `port_ui.gd`, `trade_exchange.gd` (cards), `trade_desk.gd` with
`desk_hook.gd` (the 3D desk), `desk_swap.gd` (the two desks changing places), `yard_desk.gd` (shipyard, ships); the box `talk_box.gd` with `bust_view.gd`; `map_ui.gd` (the
chart), `planet_page.gd` (a world's lore page, its words in `scripts/lore.gd`), `market_panel.gd`, `reputation_panel.gd`, `ship_viewer.gd`, `hand_view.gd`, `swap_view.gd`, `goods_card.gd`, `kit.gd`,
`skins.gd`, `fonts.gd`, `icon.gd`. Old code is in `retired/` folders and is not loaded.

## Which notes to read
| Working on | Read |
| --- | --- |
| Flying, camera, dash, orbit, landing | `docs/notes/flight-and-orbit.md` |
| Fold drive, wake refraction, engine glows, lasers | `docs/notes/fold-and-wake.md` |
| Map places, systems, galaxy, destinations, sky | `docs/notes/galaxy-and-map.md` |
| Planets, stars, clouds, prominences, map baking | `docs/notes/planets-and-stars.md` |
| Ships: models, moving parts, hulls, fighters, ship viewer | `docs/notes/ships.md` |
| Lane traffic, patrols, skirmishes, ships steering and sizes | `docs/notes/traffic.md` |
| Highliners, wheel stations, docking at them, satellites | `docs/notes/highliners-and-stations.md` |
| Towed hands, piracy, fights, robbery, derelicts | `docs/notes/piracy-and-fights.md` |
| Meetings, the encounter box | `docs/notes/encounters-and-talk-box.md` |
| Characters from pictures, busts, voices | `docs/notes/characters-and-voices.md` |
| Music and effects | `docs/notes/sound.md` |
| Flight desk, radar, gauges, notices | `docs/notes/console.md` |
| Port, 3D trade desk, trade page, shipyard, ships page | `docs/notes/trade-desk-and-port.md` |
| Cards, sets, goods, logos, spice, prices, market | `docs/notes/cards-and-goods.md` (rules: DESIGN.md) |
| Panel kit, skins, fonts, coin | `docs/notes/ui-kit-and-fonts.md` |
| Star chart, territory look, flight overlay, reputation | `docs/notes/star-chart.md` |
| Title, picking a start | `docs/notes/start-and-title.md` |
| Web export, memory, `.import` files | `docs/notes/memory-and-web.md` |
| Frame rate and freezes on phones, shaders made ahead | `docs/notes/phone-speed.md` |
| Which check to run, known failures | `docs/notes/testing.md` |
| Who decided what | `docs/notes/whose-calls.md` |

Reading the notes: "the coordinator" is the Claude session that ran the work, not the user. Short names such as afd3,
a785, a190 or acd1e are Claude agents of finished sessions: nobody owns those files now. **Now** at the top of a section
corrects what is below it. New know-how goes in the topic file; keep this file short.

## Whose calls, in short
- **The user's**: Trade Winds-style trading between planets you fly up to; spaceships, not boats; the real Milky Way as
  the map, twelve houses, an imperial world and Sol; one plane; carriers with fighters; the fold drive and its wake
  that bends space; people you run into, never pop-ups at random; cargo as poker cards with factions as suits; spice as
  fuel; shields only; six moving highliners with tolls; stations as shops of three cards; the instruments on the desk
  and nothing up top but the projector; the planet above your hand; the cards' look 2, the logos, the logo Gust.
- **Claude's picks unless a note says otherwise**: almost every number, the names (Sirocco, houses, planets, ships),
  balance, layouts, words, how things are built, and web and phone first (asked, not answered).
