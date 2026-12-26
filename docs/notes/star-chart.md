# Sirocco notes: star chart, territory, notes, reputation

Files: `scripts/ui/map_ui.gd`, `scripts/ui/map_camera.gd`, `scripts/fx/flight_overlay.gd`,
`scripts/ui/reputation_panel.gd`, `scripts/ui/market_panel.gd`. Territory and reputation rules: DESIGN.md.

## The star chart

**Now (checked in the code 2026-12-24):** the first paragraph is the chart as first built; its baked backdrop and
its holo table are gone (see "the chart is the real galaxy seen from above").

**The star chart** (the user, 2026-12-21: "The map UI needs to be redone and should show the galaxy and trade
routes etc and your route if you select a place"): `scripts/ui/map_ui.gd` (`MapUI`), opened by the console's chart
key. A holo table in the console screen's ink over the Milky Way itself: `assets/galaxy/map.png`, baked once by
`tools/bake_map.gd` (`-s`, then `--import`; imported lossy) from the game's own stars (`Galaxy.build`) and haze,
`MapUI.MAP_SIZE` across round `MAP_MID`, so systems sit on it exactly. On it: systems in their house colour with
the house emblem (`_crest_on`, DESIGN.md's emblems as strokes; the throne and Sol ringed in gold), spice worlds
with the vial, the lanes (`Lanes.routes`), gate pairs as linked portals, the destinations, danger as a red tint
(`Data.system_danger`), traffic within 2600 of you, your ship and heading. Drag pans, pinch or wheel zooms
(`SPAN_MAX` 9000 to `SPAN_MIN` 260 across); closing in fades to the system chart (orbits, planets, moons,
stations). Tap picks a system, planet, station or destination (tap a picked system again to zoom to it); `plan()`
finds the fewest days, straight or through one or two gate pairs (each costs `Gates.gate_days`), legs fold where
the ship has the drive except the last 220 (cruise, dashed), and sums the spice (`Data.burn`) against the tank
(a warning when short). Set course calls `Main.set_route(planet, goal, via)`: `Main.course` stays the planet
(-1 for a place that is not one, then `course_goal`), `course_via` the gate passages; everything that steers or
points uses `Main.course_point()` / `has_course()` (fold drive, markers, the console screen), which drops a
passage once the ship is through. The console is hidden while the chart is open (it reads touches before any
button). Routes are straight lines (the fold drops out short of any star in the way). **One plane** (the user,
2026-12-23: "Yes lets remove layers and put everything in"):
every system, destination, lane, gate and station on one chart; no layer keys, chevrons or switch steps; `plan(goal)`
takes the goal only (0-2 tubes). Claude's picks throughout.

**Decision: the chart is the real galaxy seen from above** (the user, 2026-12-22: "rather than being a different
screen, it should just zoom out and look down on the real galaxy"; and "the maps needs to be cleaned up with better
ui graphics anda legend"). `scripts/ui/map_camera.gd` (`MapCamera`) flies `main.cam` from wherever it is (cruise,
orbit, a gate, mid-fold) straight up to look down, north up, in `SWOOP_TIME` (1.2 s; height eased
in log space, turned to face down over the first two thirds), and back to the exact pose on close. The one hook in
Main is the top of `close_map` (`MapUI.swoop_back`, agreed with the planet/map agent). While open the camera's
height matches the chart's scale (`MapCamera.height_for`), so drag and pinch keep their sums, and every mark is
projected through the camera (`_to_screen(p)`, `_project`). The console slides off,
the top readouts and look-at labels hide. The world holds still as before (state S.MAP: no flight, days, traffic
or pirates), so the ship can't drift. The baked backdrop (`assets/galaxy/map.png`), grid and scanlines are
retired, kept, not drawn. **Symbols**: one set (`MapUI._icon_on`) for chart, legend and card, each kind its own
shape (house hexagon with its emblem, gold edge for the throne and Sol; star sparkle; spice flask; world ring;
station diamond; gate portal; trade line; route arrow; danger broken ring; ships; you;
black hole; pulsar; nebula; dying star; comet). Fewer marks pulled out: plain stars, sights and gates only from
`SPAN_SIGHTS` (5200 across) in, comets and traffic from 2600. Names are placed by rank (pick, throne/Sol/core,
houses, the rest) where they overlap no other name, symbol or button, else left out. Lanes 1.4 px and calm; the
route is the brightest line. Zoomed into the system you are in, the real sun and planets show inside thin rings;
another system's planets are drawn as dots (only the active system exists in 3D). **Keys**: two columns, home, locate and the legend down the left,
close, the market and reputation (your side's emblem) down the right. **Legend**: opens a list of only the kinds on
the chart now (portrait under its key, sideways beside the left column); a row hides or shows its kind
(`hidden_kinds`), a faction's row opens its reputation page. Opens on the war, centred (`_open_view` = `_fit_all(true)`: every held
province, Corith, Sol and the core; the farthest unclaimed systems are a pinch out; `SPAN_MAX` 14000 fits all).
All twelve faction systems, Corith and Sol are named all the way out; unclaimed systems (the prizes) are a plain dim
hexagon with their star as a dot, named from 6500 across in. `course_to(i)` sets a course the
chart's way for other screens. Measured at 390x844 on the desktop (RTX 4080, vsync off): ~9-10 ms a frame in the
game view and the same pulled all the way out. Checks were `map_look.gd` / `map_cases.gd` (scratch, not kept; taps, layer keys,
legend, opening in open space, mid-fold, mid layer change, by a gate). Look and numbers Claude's.

**Factions on the chart** (the user, 2026-12-23: four factions, "The factions should vye for territory over the map
over time as well"): systems wear their holder's card emblem (`GoodsCard.emblem_small_rect`) in its `metal` colour
(`GoodsCard.SUITS`, so map and cards change together); symbols at least 22 units across so the emblem reads pulled
out, a seat 1.2x its sworn systems; Corith and Sol plain
with the gold edge; the rest plain stars. Territory is provinces, as on an old chart
(`_build_provinces`): a slightly irregular outline round each held system (fixed waves on its radius), clipped by
each neighbour at the weighted bisector so two provinces touch along one frontier; Corith and Sol keep a little
ground of their own. Worked out in world units only when a holding or its eased size changes. Each is washed in
added light (its `deep` colour lifted a third toward `metal`, brighter at the system) and edged with a fine
engraved double line in its `metal`, left out between provinces of one side and dashed round a contested system
(`_draw_borders`). While the chart is open and pulled out the galaxy is eased a little down through the world
environment's adjustments (saturation 0.85 so the core keeps its warmth, brightness 0.88, contrast 1 so space stays black; `_mute_galaxy`, back
on closing). Holdings are read live from
`main.run.territory` when the rules give it (system -> {"f", "rival", "gain"}), else the start
(`Data.system_faction`); seats, Corith and Sol never change hands (`MapUI._holder`). A contested system's hexagon
is split holder / rival with an arrow in the gainer's colour, top left clear of the spice flask, (`_contest_on`). `-- --territory-test` shifts a
few systems to see it. Legend rows: the four factions (each opens its reputation page) and Neutral. The place card
shows the port's faction and, once visited, its want as symbols (`_want_on`, dim while sated). Your side's best
chances, at most `FRONTS` (3; `RunState.best_fronts(n)` if the rules rank
them, else `front_open` systems by your pull) get an arrow in your colour pointing in (legend "Front"). The great
houses' open orders (`run.demands`, up to
three) are small sealed letters in the house's colour (`DemandLetter.draw_letter`) above and left of the seat that
asks (Corith for the throne), clear of the flask and the name, glowing while your hand holds the set; a tap opens
the `DemandCard`, whose key sets course to the port that takes it nearest the ship (legend "Order").
Spice flasks follow `Data.spice_worlds()`. Look Claude's.

**The Emperor's ground** (the user, 2026-12-23: "Sol should have its own territory as the emperor"; afd3's
`Data.EMPEROR` 4, `EMPEROR_ROW`, `system_holder`): Sol (his seat, drawn as a seat) and Corith are his provinces,
never contested (`MapUI._holder` returns 4 for them), in white-gold on near-black (`_faction_col` / `_faction_deep`
for 4; lighter than any side in grey), his sun crown (`GoodsCard.throne_tex`, `THRONE_SMALL`) as their emblem; legend
row "Emperor" (hides his ground, no page). Curtains, crossing note and horizon tint in flight read the same
(`FlightOverlay._metal` / `_deep`). The throne's orders are at Sol (`_seat_system(-1)`, the order card says
"Emperor" and "Sol", the letter's seal is his crown). The reputation race has his crown over a dashed line at the
top, the goal the four columns climb toward. Look Claude's.

**The note row in flight** (`FlightOverlay`: `push_toast`, `push_standing`, `_push`, `_run_notes`): EVERY passing note
in flight goes through it (`Hud.toast` forwards there; the reputation panel's standing changes too), at most two
lines (the coordinator, after four stood at once in a robbery). The call line on top: warnings (icon "warn":
patrol, shield down, hunters, the thieves' port) at once and alone (the note line hides under one), and spoken
lines (words of more than 14 letters with a space) for 2.4 s, dropped if not shown within 3 s. The note line: one
compact line at a time (scaled down, never wider than the screen), each 2.6 s and a gap; gold or goods of one icon
waiting are summed ("+40" and "+25" become "+65"); standing changes are symbols only (`ReputationPanel.make_note`),
wait while a fight is on (`_fighting`: you fired on someone, a recent shield hit, the hand leaving, met pirates;
over 4 s after) and are joined per side (first step to last; nothing shown if they cancel); RunState's
"<Side>: <step>" news words are dropped. A crossing replaces a crossing, news waits and is dropped after 14 s. News
is symbols, not sentences: the winner's emblem, an arrow (a
shield when a push was thrown back), the system's name, the loser's emblem dimmed. From afd3's `run.war_events`
(taken / broke / held / move): taken and broke only when your side wins or loses or within 3000 of the ship, held
only when your side holds or attacks, move never; the rest is the chart's. The chart's dashed fronts come from
`run.contested_by` (a real campaign), not the first stir of `rival`. Claude's picks.

**The stolen hand** (acd1e's `Piracy.stolen`, `stolen_at()`): on the chart (`MapUI._draw_stolen`) a skull on a red disc
with three cards fanned behind, a dashed red line to its lawless port, the days left under it; a tap (`_hunt`)
sets a free course to it and `FlightOverlay.hunting` keeps the course on the band as it flies (until it is caught
or gone or another course is set). In flight a red ring and an edge arrow (markers.gd); the radar mark is the
glass's owner's (af50). Check: scratchpad notes_check.gd. Claude's look.

**The chart draws in batches** (2026-12-23, a39bb measured 685 draws with it open, ~527 from its own canvas): every
shape on the chart goes through `_c_circle`, `_c_arc`, `_c_line`, `_c_polyline`, `_c_colored_polygon`, `_c_rect`,
`_c_primitive` (text and textures through `_c_string`, `_c_texture_rect_region`...); inside `_draw` they are gathered
as triangles and drawn once a stage by `_flush` (`canvas_item_add_triangle_array`), text and textures after the
stage's shapes. Never call `draw_*` on the chart directly; anything else drawing onto it calls `_flush()` first.
Open chart 191 draws in all at 390x844 (flight 180), zoomed in 80. Claude's pick.

**The flight overlay** (the user, 2026-12-23: "There should be a way to toggle on a trade route and territory
overlay while you fly around"): `scripts/fx/flight_overlay.gd` (`FlightOverlay`, `Hud.overlay`). The console's
View key (under the radar) and O step it: off, trade routes, territory, both; kept in `user://settings.cfg`. The
console's Ship key opens the viewer. The key's symbol (two crossing routes over a dashed border, lit by mode) is
carved in the console model (`ViewGlow` routes, `ViewBorderGlow` border, lit by `Console._overlay_glow`). Flat just under
the plane: the lanes (`Lanes.routes` as bent, no patrol loops) as soft lines with dots running along them (one mesh,
the texture scrolled), fading out with distance; spice routes orange, gate links violet; your course a gold line to
the next point of it. **Territory stands up as curtains of light** (the coordinator, 2026-12-23: lines lying flat read
as slivers at the horizon): on the chart's provinces (`MapUI._prov`, so the same places), each province's curtain
`INSIDE` (5) within its edge, so two stand back to back on a frontier; the faction's metal, brightest at the foot,
gone by 60-120 up (`H_MIN`, `H_MAX`), the top swaying, rays drifting along (a texture made in code, scrolled); left
out between one side's provinces, broken and slowly flickering where contested; only within `REACH` (1500) of the
ship, your own side's at `OWN_K` (0.35). No hard edges (the coordinator's review): the outline is smoothed and
subdivided on a curve (`SUB`), every end fades out along the curtain over `END_FADE` (160), the foot runs down into
the haze (`ROOT`) with a glow lying on the plane either side (`SKIRT`), and near the camera panes dissolve by a
dithered distance fade (15-230), so flying through is a brief shimmer (brighter for a second on crossing). One
indexed ArrayMesh built from packed arrays each frame from the near provinces (~550-900 quads). Inside a
side's land the horizon is tinted its colour (one quad under the ship, clear near it). Fades out in orbit,
landing, by a tube, docked, on the chart and in encounters. Crossing into a side's ground gives a passing note
(emblem and name), overlay on or off (Claude's pick): one at a time, none again for the same frontier within 20 s.
Measured (390x844 desktop, two curtains filling the view, a busy machine): frame 11.8-12.7 ms against
10.8-11.6 off, GPU 0.4 ms either way, video memory unchanged. The flat lines are in d388a93. Look and numbers Claude's.

**The reputation screen** (the user, 2026-12-23: "We need a reputation screen for the factions then probably"):
`scripts/ui/reputation_panel.gd` (`ReputationPanel`, `Hud.open_rep(f)`), from the chart's reputation key or a
faction's legend row, over the chart (dimmed, the chart faded to 12%). First view: the days left; the race, a
column of hexagons per side (one per system held), the sole leader crowned, your side's base gold, emblem, count
and a trend caret; then your standing with each side as five moon phases, new moon hostile to full moon sworn,
your step ringed in gold. A side's page on its colour: engraved emblem, name (a gold star on yours), its line and
trait, "Holds n" and what it started with, the moons large (touch one to see what that step gives), what your step
gives and the next would, the last 3 moves, open demands (`RunState.demand_text`, days left, prize), a faint large
emblem where the page has room, and a key that frames its territory on the chart (`MapUI.show_faction`). Sideways
two columns. Reads `RunState.rep_view(f)` and `run.side` (made-up values without them); takes
`run.step_changes` each frame and passes a note (emblem, caret, new moon) through the HUD's toasts. Look and
symbols Claude's.

**The lore page** (the user, 2026-12-25: "make it so when you click on a planet it opens up its lore page", then "The
lore page should looke like the video we made"): `scripts/ui/planet_page.gd` (`PlanetPage`, `Hud.open_planet(i)`), from
a tap on a planet or moon on the chart (`MapUI._tap`; systems and stations keep the card alone). It is the Guild Archive
video's terminal (`FrontRangeInstituteGames/GuildArchive`) live: the world building up in a ticked ring, the heading and
log in Guild script turned into English by a cyan scan line, the system's worlds as the list on the left, the lines and
words through its CRT shader. The words are `scripts/lore.gd`, one entry a world, written by ChatGPT (the user, 2026-12-26: "The lore should be written by chat gpt"). Below
the log are the chart card's days, spice, toll and set-course key, so the tap still leads to a course. Built on opening,
freed on closing; the tree is paused and the chart behind drawn at alpha 0 (hiding it would give its camera back).
Not as the video: quicker, the script never turns back, no place callouts (none are named for these maps), no screen
bulge or bloom (they need a copy of the screen), half the glow's taps, and the log is hardly fringed so it reads at
phone size. **Decision: five more shader programs** (`shaders/archive/`: planet, clouds, air, globe, crt), against the
rule of reusing the game's, because the video's look is those shaders; they compile the first time a page opens.
Layout, timing and that trade Claude's. Its three faces (`Fonts.archive_*`) are used nowhere else.
Check and stills: `tools/planet_page_check.gd`.
