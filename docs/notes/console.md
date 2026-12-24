# Sirocco notes: flight console, radar, gauges, notices

Files: `scripts/ui/console.gd` (touches and keys), `scripts/ui/console_model.gd` (the 3D desk),
`scripts/ui/console_screen.gd` (the radar glass), `scripts/ui/ledger.gd`, `scripts/ui/shield_band.gd`,
`scripts/ui/fuel_bubble.gd`, `scripts/ui/flight_glyphs.gd`, `scripts/ship_modules.gd`. There is no top panel in
flight any more, only the notice projector.

## The flight console

**The flight console** (the user, 2026-12-20: "The controls need to be an interactive spaceship controls kinda like
the gulp mobile controls"; 2026-12-21: "more futuristic", "a screen so characters can hail you", the stick flies and
the lever folds, "modular for the components you have installed"). **Since 2026-12-23 it is the approved v4 desk**
(the user approved the console, then "Yes lets remove layers and put everything in": no layer keys). One carved
ceramic and bronze desk seen from above, built by `tools/build_console_v4.py` (Blender, ~6 min with the Cycles
bake; its docstring lists every part) -> `assets/models/console_v4.glb` (its own camera `ConsoleEye`),
`assets/console/console_v4_atlas.png` (1024, lossy 0.85, no mipmaps: the desk is drawn at about one texel a pixel
and never moves), `art/console/console_v4.blend`. The shelf tops are mapped into the atlas as the camera sees them
(`DESK_WIDE` 1.14 of the frame straight, squeezed only past that, and `grid_cut` cuts finer toward the ends).

**The glb imports with `meshes/generate_lods=false`**: the console's view is small, so Godot drew its generated LOD
meshes, whose merged vertices stretched the tops' UVs over the black under the stick's lip: sharp black patches by
the stick (2026-12-23; Blender's renders and the atlas were clean). Keep LODs off for any baked, camera-mapped
model. Left the stick (bronze base plate, collar, grip with finger
grooves and two thumb buttons) in a shallow dish; middle the round radar glass in its collar, under it the chart key (`Chart`, wearing the
game's logo, Gust: the user, 2026-12-23, "The map button icon should look lile the sirocco logo"; filled from the
same sums as `tools/bake_backs.gd` `mark_polys(1)`, not redrawn) and overlay key (`View`), always lit. The collar's
violet fold gauge is gone (the user, same day: "Yes take it off"; it repeated the lever's lamps): its builder lines
are kept in `tools/retired/console_collar_gauge_v1.py.txt`; right fire (a red
dome with a crosshair following its curve), the fold lever with five violet lamps, and the launch key, only on
ships with a bay (`BlankKeySocket1` otherwise).

**The glass is the dock key** (the user, 2026-12-23: "Your radar screen should just turn into the dock button on
screen"): while you can dock (`Console._can_dock`, stations and planets, orbit included) the scanner closes into
the dock symbol in teal over 0.25 s (`ConsoleScreen._draw_dock`, a sweep from the top), with a pulse and the collar
catching teal (`Console._draw_collar`). Then the whole glass and collar docks on a tap and sinks a little. It is held
`DOCK_HOLD` (0.5 s) past the edge of reach, taps in the first `DOCK_GRACE` (0.2 s) are ignored, a hail on the glass
comes first, and the module buttons on it keep theirs.
**The land ring follows the glass's own rim** (the user, 2026-12-24, on an iPhone: "The land button has a misshapen
glowing ring"). It was an ellipse built round the vertex nearest the glass's UV centre, which since the dome is the
dome's top: seen from above that sits off the rim's centre, so the ring (drawn at 1.09-1.35x) ran over the bezel's
lower lip and the shield tube. Now `ConsoleModel.glass()` also returns `rim` (the glass mesh's outermost vertices as
drawn, in order) and `rim_c`, and `_draw_collar` draws along that rim, moved in by half the line's width, so its outer
edge is the rim at every size and aspect; the soft wide ring and the pulse (now running inward and fading) stay inside
too. `_glass` `c`/`u`/`v` (touches, pop-ups) are unchanged. Stills: `tools/land_ring_shots.gd` (dim, bright, pulse,
pressed; full and 3x close).

**Leave is a plate of the desk** (the user, same day: "The leave button then instead should pop up above the
radar, and not just a disembodied button but like a digetic panel pops up out of rhe controls"; then, on a phone in
orbit, circling the place: "The exit button should pop up right here, not block your ship. Also its not using rhe
correct symbol"): a slot at the back of the helm shelf, left of the radar between it and the stick, with a bronze
shutter (`PlateShutter`); the plate (`Plate`: round since the user's "The leave button panel should be circular as
well": a ceramic disc, a rolled bronze rim round dark round glass as the radar's, bronze arms, carrying
`FlightGlyphs.LEAVE` point for point, the user's pick: `PlateGlow` the curve and near chevron in amber,
`PlateDimGlow` the far chevron at 0.55) is exported folded under the desk (`PlateLo`) and stands at `PlateHi`.
It is up while `main.can_leave()`. It rises in 0.4 s with an overshoot and its face flickers on, and folds in
0.3 s, face off first. Pressed, it gives and the ship leaves. Its touch area is the disc as drawn
(`Console.on_plate`, the ellipse in `plate_rect()`); the glass
takes no tap within `PLATE_GAP` (20 units, ~11 px on a 390 phone) of it. The picture above the strip (`_top`) spans
the strip's whole width. Sideways it stands 1.82x and is drawn by a small picture of its own just left of the
radar's piece (`ConsoleModel.SOLO`: its meshes on their own render layer, which the desk's cameras leave out
sideways; the disc and a little of its stem only), so it no longer covers the helm. Measured (round): 66x61 px at
390x844, 61x56 at 360x640. It is kept general: another symbol is one more `<X>Glow` under `Plate`.

**The ledger** (the user, 2026-12-23: "money and cargo space should go on a screen panel right here", then "a little
too cramped, needs some margins"): the left panel (`Ledger`), the gauge panel's mirror running off the left edge, its
inner side slanted; dark glass filling its face (markers `LedgerTL/TR/BR/BL`); `Ledger` (`scripts/ui/ledger.gd`, a
child of Console) draws money and cards held as amber light on it (symbols in one column, numbers in the next, half
a digit of margin), flashes a changed line, warns a full hold, redraws only on change. Money is exact to 99,999
(the digits shrink to at most 0.72 for the widest), shortened past that (123k). Sideways it is drawn 2x in its own
picture (`SOLO`) under the desk, digits ~13 px. **The ship key** (the user: "This should become the ship component
button") is the right desk's old blank socket (`Ship`): always there, opens the ship viewer. **The launch key**
(`ModLaunch`, bay hulls only) stands raised on the helm right of the stick; baked apart (with the blanks), so hulls
without a bay show bare desk there. **The radar has no text** (the user: "Remove the text label on the radar
screen"): the scanner and the land ring fill the glass. **Its screens** (the user: "Tapping the radar screen when no
event is happening should toggle it between a radar, the time / days counter, and any other useful screens"): a tap
on the glass in open flight with nothing else there (before, such a tap did nothing) turns `ConsoleScreen.page`:
RADAR, DAYS (the day large over "/150", a ring filling like a clock: what the top strip showed), COURSE (the course
world or else the nearest port in teal, days away, a bearing arrow on the rim), WAR (the four emblems, systems
held, yours ringed). 0.2 s of static between, dots at the glass's foot. No turn while a box, hail or projection
holds the glass, or as the land button; a fight shows the radar (`fight`, from `Traffic.in_fight`) and goes back
after. Five quick taps starting on DAYS open the dev panel. `tools/radar_screens.gd` (stills, fake taps; FAILS 0).

**The glass is a shallow dome** (the user, 2026-12-23: "The radar screen needs to be slightly bubbled"): the
builder's Screen mesh bulges `DOME_H` (0.22, its crown standing proud of the bezel's lip) and its UVs pull toward
the rim (`DOME_K` 0.2), so the picture swells in the middle and its rings close up near the rim;
`ConsoleScreen.dome()` maps touches the same way (keep the two K equal); `_glass()` adds rim shading, a curved
highlight band along the upper left and a soft reflection low on the right (the coordinator: "seen at a glance",
still easy to read). The plate's SLOT moved 0.03 left for it (console_check's 4 px from the glass's glow at
360x640). Derelicts near you (`Derelicts.nearby`) are a dim breathing cross in a ring on the scanner, never told
apart as traps.

**The land and leave symbols move** (the user's ask): `FlightGlyphs.draw(..., t)` with `FlightGlyphs.loop(since,
period)`; land: the chevrons come down onto the pad one after the other, brightening, the pad flashing as the near
one lands (1.4 s loop, from the top when it first shows); leave: on the plate the near chevron and curve brighten,
then the far one, then a rest (1.5 s; its two glows only, stepped at 0.05 of the loop, so the desk redraws ~8 times
a loop and not at rest); both 2.2x quicker and brighter while pressed; never dark. `tools/symbol_shots.gd`. Numbers
Claude's.

**Projecting** (a785's hologram boxes): `Console.project(
amount, colour)` takes the glass's picture off in 0.1 s and glows the dark glass in the colour, brightest at the
middle; presses on the glass do nothing meanwhile; `glass_centre()`, `glass_radius()` give the glass on screen.

**Symmetric panels and the shield band** (the user, 2026-12-23: "The panels feel unbalanced, make it more
symmetrical like this and instead have the shield gauge wrap above the radar screen"). The right panel (`Tanks`) is
the ledger panel mirrored (same outline, slant, rim, foot and struts, running off the right edge) and holds only the
fuel globe (now 0.9 m radius, about 1.5x the first ball). **The shield** is a curved glass tube over the radar,
concentric with its glass at 1.46 of its radius, between two bronze end caps on stands (model `Band`: markers
`BandC`, `BandX`, `BandY` (the glass's own plane), `BandEnd0`/`1`). `ShieldBand` (`scripts/ui/shield_band.gd`,
`shaders/shield_band.gdshader`, one quad, the desk never redraws for it) draws the glass and the energy: it fills
from the top's middle out toward both caps (Claude's pick: the most seen place always holds what is left, and it
stays symmetric), a plasma core, slow waves, faint hex, crawling arcs, a bright front edge; a hit flashes and leaves
a pale ghost of what was lost; under 25% it stutters red-orange; broken, a burst then dark glass with a dying flicker
and red at the caps; refilling, a pulse runs out; full, one bright ring. `tools/band_shots.gd` (stills of each;
`--clip`).

**Quiet at rest** (the user, 2026-12-23: "The shield gauge is too saturated / bright it draws the eye way too much,
and its animated too slowly"): pale steel-blue in smoked glass, no white core, fine low-contrast arcs flicking at
about 2.5x the old speed; events flare briefly in softer colours and fade about twice as fast.
**Now, low** (the coordinator, 2026-12-24, after the first low came out a pale see-through pinkish brown with a dull
brown badge, the least visible state): below a quarter the lit patch is a solid hot red-orange (`HOT` 1.0/0.3/0.05)
with a pale-gold core, opaque (no glass mixed in, the rim's grey kept off it), beating 1.75 times a second between
bright and 1.35x brighter, never dull. The badge is lit the same colour at full strength, beating with it (the script
sends one `beat` to both; the old dimming sine and stutter are gone). This is the one state meant to draw the eye; the
everyday look stays quiet. Pictures: `tools/shield_gauge_shots.gd --low` (dimmest and brightest of the beat, over the
orbit's planet and over space; run at 550x900 for a sharp view of the 390x638 layout).

**Now: between the two** (the user, 2026-12-24, of the live build: "The shield gauge is a little too dull doesn't
really read as a shield gauge"; on a phone it read as a matte grey-blue pipe). Brighter than quiet, well under the
loud version (the shader's header has both ends' numbers): a blue core fading to dark glass at the tube's edges, a
crisp specular line along its upper side, a quick fine stream running out from the top inside, ticks across every
tenth so the level reads as a gauge (faint on the empty glass too), the empty part plain dark glass, a brighter
front edge, low a stronger red-orange. **A shield badge** on the left end cap (`ShieldBand._Badge`, drawn in 2D, no
new shader): bronze ring, dark glass, the ship viewer's shield (Icon "hull"), lit blue by the level, red-orange when
low, flashing on a hit or break, dark when empty. Not on the top middle: a low shield's patch grows from there and
the badge hid it. Stills and a clip: `tools/shield_gauge_shots.gd` (full, half, low, hit, empty; `--clip` hits
draining it and the recharge, with `--fixed-fps 30`). Claude's picks; still being shaped.
`tools/band_screen.gd` (the whole screen over a planet and over space; `--clip` rest then a hit). Fed by
`Console._step_tanks` from
`run.shield`. The old shield tube's code paths (`TankShieldLo`/`Hi`, `GaugeShieldGlow`, `GaugeCrackGlow`) find no
nodes and do nothing. Sideways the leave plate hangs off the radar's piece on a drawn bronze arm
(`ConsoleModel.plate_mount`). The plate stands at SLOT x -1.98 to clear the band.

**Fuel is a bubble** (the user, same day: "The fuel gauge should be a little bubble filled with your spice
melange fluid, and you should have to consume spice cards to fill it up"). The desk has a bronze claw with an empty
socket (markers `Bubble`, `BubbleRim`). `FuelBubble` (`scripts/ui/fuel_bubble.gd`, a child of Console) draws the
glass and fluid in 2D over it with one quad and `shaders/fuel_bubble.gdshader`, so the desk never redraws for it.

- **Decision: the liquid is a volume worked out per pixel** (the user: "fuel gauge liquid needs to be a real volume
in the guage not an overlay"; then "The fuel gauge should be larger than the containeing panel": a globe (0.9 m in
  radius now), rising past its panel, in a heavy bronze collar with three claws). The shader traces each view ray
  through the ball and the liquid's flat, leaning plane (seen a little from above, so the surface is an ellipse),
  the level the spherical cap holding the tank's share (closed form: exact at empty and full). Through the surface:
  the top, brighter, slow ripples in its sheen, a bright line at the glass; through the front glass: the body,
  darker through the deep middle, lighter at the glass; above: the dark back wall. Swirls are the marble noise read
  at a coarse mip at two depths. Why: the user's ask, in the one quad and the one program it had (no new shader,
  no fluid simulation: the slosh stays the springs). It moves every frame because the bubble is its own canvas
  item; the desk's picture never redraws for it. Cost: within noise at 390x844. `SpiceBubble` could use the same
  shader (same uniforms) later. `tools/bubble_shots.gd` (full, half, low, a turn, the ledger).

**The coin behind the money** (the user, 2026-12-23: "The money logo needs to be bigger on the screen and spinning,
its okay if its 'behind' the text"): `Ledger._Coin` draws one of 32 pre-rendered frames of the coin model turning
(`assets/ui/coin/coin_spin.png`, 1024x512, 128 px frames, ~2.7 MB GPU with mipmaps; `tools/bake_coin_spin.gd`, needs
a window, then `--import`; rerun when the coin changes; lit by a bright warm sky and a ring of six lights so it is
gold at every angle with a glint sweeping over), a turn in 4.5 s, its own canvas item redrawn ~7 times a second;
money in spins it faster and brighter, money out one quick turn back. Upper left, behind the money. The cards line
(the user: "The cargo icon should be the back of the card i guess and it should be staggered slightly down and to
the right of the money label", then "The card should come up from off the bottom of the screen, then move the coin
up and to the left a few pixels") is a card back (`GoodsCard.back_tex`, gold edged) rising from the glass's foot
under the coin with a clear gap (`CARD_AT`, `CARD_WIDE`; the user: "it shouldn't touch the coin"; its picture starts
`CARD_SKIP` down the back so the swirl shows), the count over its right part (`INDENT`); it bumps up
when a card comes in, down when one goes, and shakes once when the hold fills. Figures cream (`FIGURES`) with a thin dark edge, brightest of
all. Claude's pick over a live 3D view (another viewport pass every frame). `bubble_shots.gd` takes the coin face
on, half and edge on behind 405 and 123456 (`--coin-clip`: 5 s of frames) and the band at 75, 50 and 25
(`ShieldBand.force`).

- The surface leans and bobs on a spring from turning, a dash and braking, a small random rumble while moving
  (the user: "The fluid should jostle as you fly about"), and swirls in a fold.
- Under a fifth it gives a red pulse. Empty, it is dry glass with a stain.
- Dry (`run.dry()`: no fold, afd3's rule) the fold lever's lamps go out (`ConsoleModel.fold_dead`; otherwise they
  keep a faint idle glow), and pulling it nudges the lever and shakes the bubble.
- Cost: `console_check.gd --time` (shown against hidden, 300 frames each, 390x844, vsync off): within noise, frame
  ~9.4 ms both ways, GPU 1.9-2.2 ms either way (2026-12-23).
- It is the refuelling control too. A tap opens the pick: spice cards in the towed line light (`CardTow.lit`), a tap
  on one burns it (`CardTow.card_at`, `run.burn_card`, `CardTow.burn_into`; on `card_arrived` a flash and its
  colour washes through), and a tap elsewhere closes the pick. Holding 0.6 s burns the lowest-ranked spice card.
  With no spice in hand it shakes. Nothing burns from a single tap.
Sideways the panel stands 1.35x. Hull and fuel are off the collar.
The plate and the gauges stand above the strip. They are drawn by a second small SubViewport (`ConsoleModel._top`,
sharing the world, the desk camera's lens shifted up; from the centre seam to the right end, 36% of the strip high,
56% sideways), updated only when the desk draws. They are not counted in `top()`. FlightPops
(`scripts/ui/flight_pops.gd`) is retired: it is kept, and Console passes false for both.

**Code**: `ConsoleModel` (`scripts/ui/console_model.gd`): a SubViewport with its own world through the glb's
camera, MSAA off, at most `RENDER_PIXELS` (~800x450) pixels, scaled to the strip. **It draws a frame only when
something on it moves or lights** (`show_state` compares what it would show with the last frame and asks for
`UPDATE_ONCE`; gauge segments light in quarter steps, so fuel burning doesn't redraw it each frame; `draws` counts).
Parts move by their pivots (stick leans, fire and keys sink along their normals, the lever slides `FoldLo` to
`FoldHi`); every glowing part (names ending Glow or Sign, the gauge segments) has its own material copy.
`point(name)` / `to_strip` project through the camera, so touches match parts exactly. The glass is not drawn in
3D: `glass()` gives its triangles as drawn and `Console._draw` lays `ConsoleScreen`'s picture on them in 2D, so the
scanner can move every frame without drawing the desk. `Console` (`scripts/ui/console.gd`): the strip is the
screen's width at the camera's aspect upright (~24% of a 390x844 phone; the centre shelf tightened 2026-12-23 at the
user's "too much dead space below the radar": glass 1.0 m and lower, the chart and overlay keys 0.62 m in one carved
frame under it, the shelves' fronts shorter); held sideways 30% of the height on a phone
(24% desktop) and **split** (`ConsoleModel.pieces`): the one view cut at the centre shelf's seams, helm to the left
corner, rack to the right, the centre in the middle, the view open between (touches there pass through). All of it
is one canvas item. Touches: pop-ups first; keys within `R_KEY` (0.45 m); the glass and its collar (`on_glass`,
-1..1 across it, a tap on the collar counts at the rim); then left of the centre shelf the stick (home at the stick
if within 0.8 m, full at `STICK_FULL` 0.6 m), right of it the lever's band (`R_LEVER` either side of its grip, rest
to thrown) and otherwise fire. `point(name)` and `top()` keep working for older scripts ("Dock"/"Leave" are the
chart/viewer keys). `ConsoleScreen` (`scripts/ui/console_screen.gd`): the round glass, 512 units drawn at 384 px,
amber on near-black: scanner (700 m, heading up; blips, stations, gates with tolls, worlds, course arrow), the world
to dock at or course and days over it, a speed arc on the left rim, overflow module buttons round along the bottom,
hails (unused since the encounter box) with the caller's round portrait and reply plates. **Memory** (2026-12-23, a
3x phone, 1170 px across): render target 800x450 colour + depth 2.75 MB, atlas 4.0 MB, glass 0.56 MB, 7.3 MB in
all (the budget is ~8 MB; the old v2 console's MSAA target alone was ~9.4 MB). Check: `tools/console_check.gd`
(stills in flight, steering, fold, carrier, hail, orbit; a fake-touch run of every control; DRAWS at rest; MEM;
`--clip` frames of steering and folding; `--phone` for the sideways split). Look, layout and numbers Claude's,
the console's look the user's approval. **Retired, kept, out of the export** (`exclude_filter`): v2
(`assets/models/console.glb`, `console_atlas.png`, `tools/build_console.py`, `console_shots.gd`; v1 in
`art/console/retired_v1/`) and v3 (`console_v3.glb`, `console_v3_atlas.png`); v4's look tools
(`tools/console_v4_look.gd`, `console_v4_glass.gd`) stay as tools.

**Modules** (`scripts/ship_modules.gd`, `ShipModules`): `components(run)` is the one list of what is fitted ("fold",
"guns", "bay"; a hull row may say `"fold": false` / `"guns": false`); the ship viewer reads the same list. `LIST`
maps component -> control (socket kind, part name in the glb: `ModFire`, `ModFold`, `ModLaunch`, icon, rank, hold);
`fit` fills `SOCKETS` (`FireSocket`, `LeverSocket`, `KeySocket1`, each with a `Blank<socket>` cover) by rank and
sends the rest to the glass; `hook(id, can, use, up)` wires a control. To add one: a row, a hook, and a part at a
socket in `build_console_v4.py`.

## If the radar glass goes black

Seen once in a release run, never reproduced. The guards: the console reads the encounter box itself every frame, so
the picture is off only while the box is on screen with its beam out (8deda58); the speed arc, rings and sweep draw
first and the land key last, each in its own call, so an error in the marks or a page stops only that call
(1f0855b). Checks: `tools/glass_check.gd` (box sequences), `tools/screen_states.gd` (every page under odd states).

## The notice projector

**The notice projector** (the user, 2026-12-23: "The only thing up top should be a little projector model, and it
projects little hologram popup notifications, for any of the world notifications"): `scripts/ui/notice_projector.gd`
(`NoticeProjector`, made by `FlightOverlay._pj()` in `hud.flight`). A small ceramic and bronze device hung from the
top edge (`tools/build_projector.py`: `assets/models/projector.glb`, a 256 px atlas, `art/console/projector.blend`;
about 55x27 px on any screen, under the notch on phones), drawn like the console (own world, console shader,
redrawn only when its lens light changes). A notice lights the lens, a beam opens and a card unfolds downward
(a785's `holo_screen.gdshader`, no new program; the beam drawn in slices so both edges fade alike). Rules (the
coordinator's): one card at a time; urgent first, Shield down cuts in for 1.2 s; money and goods summed into one card
that counts up; money losses show no card (the money panel flashes them); at most 3 waiting, the least important
dropped, stale ones skipped; waits while a box is open, folds when flight is hidden. Every in-flight `Hud.toast` and
FlightOverlay note goes there, in a few words beside its emblem or icon ("Vael took Sennet"), except a trader's
spoken plea (the call line). An open card may cover the look-at label (the user: "It can just cover the planets
names"). Held sideways the card is scaled so a
unit is at least 0.5 px. Checks `tools/projector_check.gd` (burst, box, dock; `--clip` with `--fixed-fps 30`),
stills `tools/projector_shots.gd`. Timings and words Claude's picks.

## Touches and the dev panel

It also opens with F1, or five quick taps on the radar glass starting on its DAYS page.

- Flight controls (`Console`) read touches in `_input` so several fingers work at once; menus use plain Buttons.
- The dev panel is on in editor Play runs and with `-- --dev`.

## The old flat controls

**Retired, unused (2026-12-20)**: the flat flight controls. `scripts/ui/touch_controls.gd` (`TouchPad`) and
`Hud._build_flat_controls` (stick, lever, fire, dock, leave and chart buttons) are kept, not called; FoldDrive
still builds its flat spiral button, and `Console` hides it each frame (so `fold_drive.gd` needed no edit).
