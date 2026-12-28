# Sirocco notes: checks and tools

Every tool in `tools/` has a header with what it does and its command. Run windowed ones on monitor 2, silent:
`--audio-driver Dummy --position 400,1500 --resolution 390x844`. Some older headers still give another place: don't
use it. A check prints its fails; watch the run and close it if the log stops or shows a SCRIPT ERROR.

## Checks that fail and are known
- `tools/trader_check.gd`, `tools/end_wins_check.gd` and `tools/dock_check.gd` fail the same on the live build before
  release 5: the tools are out of date, not the game (docking by real touch works).
- `tools/pop_check.gd` shows 2-4 small pops (ships going between nothing and more than 3 px in a frame) where it once
  gave 0. The cause was not found.
- `tools/faction_flow_check.gd` and `tools/faction_shots.gd` are written for the retired side picker (`FactionPick`).
  Use `tools/start_check.gd`, `tools/start_touch.gd` and `tools/start_shots.gd`.
- `tools/spice_bubble_check.gd` is for the port's old tank bubble, seen only with `-- --no-desk`.

## Which check for what
| Area | Checks (stills or films in brackets) |
| --- | --- |
| Whole game | `tests/smoke.gd` (bot, 2 minutes, PASSED or FAILED), (`tests/shots.gd`) |
| Flying | `tools/dash_check.gd`, `tools/player_solid.gd`, `tools/orbit_leave_check.gd`, `tools/fold_orbit_check.gd`, (`tools/cam_shots.gd`) |
| Wake | `tools/wake_probe.gd`, (`tools/wake_check.gd`, `tools/wake_turn_clip.gd`) |
| Ships | `tools/tube_fit.gd`, `tools/house_hull_check.gd`, `tools/ship_winding.py`, (`tools/rig_shots.gd`, `tools/raider_shots.gd`, `tools/fighter_shots.gd`) |
| Traffic | `tools/pop_check.gd`, `tools/solid_check.gd`, `tools/patrol_check.gd`, `tools/skirmish_check.gd`, `tools/hail_check.gd`, `tools/faction_sheet.gd`, (`tools/entry_shots.gd`) |
| Highliners, stations | `tools/highliner_check.gd`, `tools/toll_check.gd`, `tools/station_check.gd`, `tools/station_course_check.gd`, (`tools/wheel_shots.gd`, `tools/highliner_shots.gd`) |
| Fights, robbery | `tools/piracy_check.gd`, `tools/band_check.gd`, `tools/rob_after_check.gd`, (`tools/rob_clip.gd`, `tools/derelict_shots.gd`, `tools/tow_shots.gd`) |
| Encounter box, speakers | `tools/encounter_check.gd`, `tools/box_steady_check.gd`, `tools/voice_check.gd`, `tools/rig_clip_check.py`, (`tools/bust_beats_clip.gd`, `tools/holo_talk_v2.gd`) |
| Flight desk | `tools/console_check.gd`, `tools/glass_check.gd`, `tools/screen_states.gd`, `tools/radar_screens.gd`, `tools/projector_check.gd`, `tools/hand_view_check.gd`, (`tools/bubble_shots.gd`, `tools/band_shots.gd`) |
| Port and trade | `tools/desk_change.gd` (the desks changing places: `--taps`, `--sounds`, `--film`, `--time`), `tools/card_trade_shots.gd` with `--touch`, `tools/yard_upgrade_check.gd` (parts bought, sold and moved by touch, the viewer in flight), `tools/_combo_shots.gd`, `tools/near_sets_check.gd`, `tools/swap_check.gd`, `tools/dock_stale_check.gd`, (`tools/entrance_shots.gd`, `tools/port_view_shots.gd`, `tools/panel_shots.gd`) |
| Lore pages | `tools/planet_page_check.gd` (every world has a text and fits, opened, changed, closed and a course set by touch; stills) |
| Card rules, balance | `tools/combo_check.gd`, `tools/variety_check.gd` (special parts, treated cards, port rules; `tools/variety_shots.gd` their screens, `--pages` both port pages with six parts), `tools/parts_fight.gd` (bot fights by ship parts), `tools/whole_run_check.gd` (one run by touch: a side, a treated card, a part swapped, a rule on the chart, landing, lift-off, the menu), `tools/card_sim.gd`, `tools/territory_sim.gd`, `tools/start_check.gd`, `tools/stock_table.gd` |
| A release | `tools/rc_check/README.md`: memory, frame times and errors, new build against live |
| Speed on a phone | `tools/rc_check/phone/README.md`: a play route in Chrome with a slowed CPU, every freeze and its cause; script time by function |

Films of play are made with fake thumbs only, a few seconds each. Balance runs are noisy: ~5-7 points between seeds.

## Not checked
On a real iPhone: release 5, the wake's cost on its GPU, and how memory holds up. The first launch ever freezes about
5 s while the browser compiles the shaders (older builds too). Older owed tests: README.md "Tests owed".
