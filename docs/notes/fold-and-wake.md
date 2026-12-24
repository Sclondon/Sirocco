# Sirocco notes: fold drive, wake, engine glows, lasers

Files: `scripts/fold_drive.gd`, `scripts/galaxy.gd` (the wake's trail and ribbon), `scripts/fx/wake_lens.gd`,
`scripts/fx/wake_lens.gdshader`, `scripts/fx/lens_composite.gdshader` and `scripts/fx/wake_field.gdshaderinc` (the
refraction), `scripts/fx/fx.gd`, `scripts/fx/engine_glow.gd`.

The wake in one line: since 2026-12-23 it is **only bent space** at every speed (a screen distortion), with no
painted lines, dust or colour. The text below keeps how it got there.

## Ship effects: baked sprites on the galaxy's materials

**Now (checked in the code 2026-12-24):** the wake is the lens described below; the galaxy's shader only pushes its
stars and haze aside.

**Decision: ship effects are baked sprites on the galaxy's material setups, plus one wake shader** (2026-12-20,
Claude's pick for the user's ask). Engine glows (`scripts/fx/engine_glow.gd`), laser bolts, flashes, sparks and
shield rings (`scripts/fx/fx.gd`) are textured quads and crossed-plane meshes with StandardMaterial3D set up flag
for flag like the galaxy haze (flat, additive) and the far system points (billboard, additive), so they reuse
shader programs the game already compiles; two-sided meshes carry both windings instead of turning culling off
(another program). Colour is in `assets/fx/` textures (baked by `tools/bake_fx.gd`; the bolts are baked in each
side's colour) and in data (each hull's `engine` row in `Data.HULLS`, `Data.PIRATE_ENGINE`, Fx's laser colours).
The fold drive's wake is the one new shader (`scripts/fx/wake.gdshader`), since 2026-12-20 the galaxy's own star
and haze shader (see the fold drive below). Usual practice for cheap web/phone VFX: few
programs, colour in textures, no GPU particles (not in Compatibility). Alternatives: CPUParticles3D for sparks
(a particle billboard is another program), a shader per effect (the cost the user wants avoided). Engine nozzle
places were read off each model's rear view (`tools/engine_probe.gd`); re-read them if a ship model is rebuilt.

## The fold drive and its wake

**The fold drive** (`scripts/fold_drive.gd`, the user's ask): Main calls `fold.step()` before the ship moves; it
sets `ship.boost` (top speed times `speed_mult`) and `ship.glow_extra`. Days during a fold run at
`fold.day_rate()` (by distance, so the calendar is the same as cruising), meetings wait while `fold.busy()`, and
`_clear_space` stops it. The bot never folds. Its button is built by the drive into `hud.flight`.

**Its wake is the galaxy soup** (the user, 2026-12-20: "a wake like the boats in gulp", "left in like the galaxy
soup medium"): `Galaxy.stir()` (called by the drive each flying frame) keeps up to 64 places the ship passed and
hands them to the galaxy's star and haze materials, both `scripts/fx/wake.gdshader` (`mode` switches them, a
uniform, so one program). Stars are pushed out of the trough and by spreading rings; haze slides aside. Only stars
inside the trail's box run the loop. Why: Gulp's wake is a GPU wave simulation in SubViewports
(more programs and passes than a phone build wants); a point trail in the medium's own shader is the cheap form.
The old tunnel and ribbon textures are retired, unused (the streak is in use again: the dash's plume). A wake ribbon
(`Galaxy._build_ribbons`, drawn only by the lens, below)
comes off the ship along the trail so the play camera sees it (the user: "should be coming off the ship").

**Since the user's "glitchy zig zags" (2026-12-22) it is built from fixed cross-sections** (`Galaxy._lay_ribbon`):
one every `RIBBON_STEP` along the stern's path, filled between frames along the arc flown (Hermite from the
headings), each square to the ship's heading then. A section never moves after it is laid; it only widens
(its `back` grows with age x the speed it was laid at) and fades. On the inside of a turn a side stops at
`RIBBON_INNER` (0.85) of the turn's radius, eased along the strip (a plain min) and soft-min'd into the half-width
over `RIBBON_ROUND` x the wake's size share; the side is squeezed, not cut: every line across keeps its share of
it, so both arms and their crests stay whole and bunch on the inside (the user, 2026-12-23: "The wake disappears
when you turn"; before, a soft min chained along the strip crept below zero and pulled the small wake's inner side
past the middle, and the cut side faded, so in any cruise turn one arm went and the other was faint). Before, the
strip was rebuilt each frame from the 26-unit trail with its width by distance behind the ship, so in a turn the V
swung with the ship, and its inner side (half-width ~238 against a ~260 turn radius) folded back over itself.
`tools/wake_probe.gd` counted hundreds of folded edges in every turn at 60, 30 and 20 fps; now there are 0.
Columns across each section sit at the shader's lines (`RIBBON_COLS`: edges, crests at 0.74, middle), so fanned
quads can't kink the crests at their diagonals. It is one indexed ArrayMesh with a single winding, seen from above
(the camera always is, and the wake settles on orbit). `COLOR.r` fades the edge where a side
really ends. Cost ~0.5 ms a frame on the
desktop. `tools/wake_check.gd` takes the phone stills and a clip at ~24 fps with hitches (`--at=x,z` another start,
e.g. `777,-777` over haze; `--time` frame times cruising against folding; `--twinkle` the stars with the ship still
and from the chart). Look and numbers are Claude's.

**Decision: the wake bends space, it gives no light** (the user, 2026-12-22: "the wake needs to look more like a
distortion in space time rather than white stuff"; the bright foam is retired in
`scripts/fx/retired/wake_foam_v1.gdshader.txt`). The ribbon is a bow wave's field, `scripts/fx/wake_field.gdshaderinc`:
each arm a broad swell that carries the picture aside, with a packet of three or four clear ripples on it, strongest on
the crest and dying away inward, wandering a little as water does. **It is a true bow wave** (the user, drawing on a
still: "Why doesn't it reach up to the ship?"): `Galaxy._build_ribbon` starts with a live front carried with the
ship, from a rounded point (`RIBBON_TIP`, the half-width there) a little ahead of the nose back to the stern, then
the laid sections as before (their `back` counts from the point). `_bow_reach()` sets how far ahead from the
hull's own size (`Main.ship_half`, read each frame), so the crests clear the widest part of any hull; the
half-width is `sqrt(tip^2 + g^2)`, the same sum in the shader. The front's strength is eased (`Wave.front_w`): it forms
at the bow within a third of a second at a fold's start. **At a fold's end the wave rolls on and settles** (the
user, 2026-12-22: "rather than stopping when you do the wave caused should continue and then settle"): a wake is a
`Galaxy.Wave` (its laid sections and its head); when the strength falls from folding (0.5+) to under 0.35, however
the fold ended, `_let_go` hands the ship's whole wave over as a free one, in the same place, shape and strength, and
the ship starts a new quiet one. The free head runs on the way the ship was heading at release, from the fold speed,
slowing by e every `tau` (it goes about `FREE_REACH`, 300, and passes ahead of the braking ship by ~200), still
laying sections behind it; its strength settles to nothing over `FREE_SETTLE` (3.5 s) on a smoothstep (no step at
either end), and its point broadens (90 more behind the point by the end), so the crest lowers and widens and the
shader's swells follow it. Both numbers grow up to 1.5x after a 20 s fold. Folding again starts a new wave; at most
two free ones, a third fades the oldest. `calm()` (entering an orbit, docking, a new run) no longer
cuts: every wave fades over 0.4 s (`gain`). Free waves keep settling where nothing stirs (`Galaxy._process`:
docked, in orbit, mid-switch) and hold still while the game holds (encounter box, chart). All waves go into the one
mesh, so the lens stays on until the last has settled. An arriving wave rolls on into the planet ahead and bends it
until the orbit catches the ship. Measured (390x844 desktop, over haze): GPU 2.0 ms settling against 1.6 folding,
CPU unchanged; `tools/wake_check.gd --clip --case=straight|turn|refold|arrive` films each and prints WAVE lines.
**The wake is only bent space, at every speed**
(the user, 2026-12-23, of the small wake: "the wake just looks red and blue rather than refractive"; before that,
"the wake needs to look more like a distortion in space time rather than white stuff"). The ribbon used to draw dust and
a blue and a warm line on each crest, and the small wake had only those, no lens. Now nothing of the wake is drawn but
the lens, and it is on whenever there is a wake. `WakeLens` (`scripts/fx/wake_lens.gd`, built by `Galaxy.build`,
`galaxy.lens`) draws the ribbon's mesh with `wake_lens.gdshader` into a SubViewport at a third of the UI's size, its
own World3D, from a camera copying the play camera: rg = the screen shift there (0.5 + shift / `range` / 2), b = the
light (0.5 + light / 4), blended by the wake's cover, the ship's own wake last (a let-go wave used to hide the small one
under it). Then `lens_composite.gdshader`, on a ColorRect in a CanvasLayer at layer 0 (under the HUD's 1), reads the
finished 3D picture (`hint_screen_texture`) shifted by it, so stars, haze, planets, suns and nebulae all bend.

- *Every part of the field bends by a share of its own width* (`wake_wave`: `bend` and its slope `press`), so the small
  wake bends as plainly as a fold's. `power` 0.95: past about 0.8 the spread sides show a star twice, as a real lens
  does. Ripples under a few pixels of the slope picture fade out (far off they drew as hairline cracks).
- *Light*, all from the same field, no colour of its own and no red/blue split: what is behind is up to about a third
  brighter where squeezed and darker where spread (`light`, `dark`), and over black there is a breath of neutral pale
  (`glow`). Tried and dropped: one broad ridge an arm (read as a beam of light), strong slanting relief (dark smudges).
- *Masks* (no shift on them, none read from them): the ship, pirates, fighters (ellipses), towed cards, the pulsar's beams
  and the ship's exhaust (strips; bent, a fold's fire bowed out into wings). All sizes in the shader are UI units, so it
  looks the same at any pixel ratio (they were screen pixels: too big on a 390-wide desktop window).
- *Cheap enough to be always on*: the rect covers only the wake's box on the screen, not what the console's desk hides
  (`_box`, `_foot`: at cruise about 645x450 of 782x1280, under a third), and a `BackBufferCopy` with a rect copies only
  that much of the screen (**engine trap**: Compatibility takes that rect in the picture's own pixels, ignoring the
  stretch and transform); five texture reads a pixel against 16 before; no wake, or none in view: no copy, no slope
  picture. While only the small wake is drawn the slope picture holds a smaller range (`RANGE_SMALL`), so its 8 bits
  are finer. It is stored raw on the desktop and in WebGL (no wake = 128), so the read-back that guessed at sRGB is gone:
  it could guess wrong and tore the wake along hard edges.
Cost (2026-12-23), the whole wake against none. Browser (Chromium, 390x638 at 2x, frame rate unlocked, so mostly
CPU): cruising 0.6-1.1 ms a frame (the old lines 1.0), within the noise. Desktop GPU at 549x900: main pass 0.57-0.62
ms cruising (0.49-0.80 before) plus 0.35 for the slope picture (0 before); folding as before. Memory: +0.4 MB for the
slope picture (a third of the UI's size, 258x422); the screen copy (~5 MB at 2x) was already made by the warm-up
frames. Not measured on an iPhone.

**The small wake** (the user, 2026-12-23: "You should always leave a small wake"): the same ribbon at any speed,
from nothing at rest. The strength is speed / 320. At cruise (0.125) it is `SMALL_W` (0.085) of the fold's size
(about four ship widths across at the foot of the screen),
with `SMALL_AMP` (0.65) of its strength (`_small_alpha`), bending `SMALL_BEND` (1.8) times harder than that says.
Each section carries its size share and its bend share in
UV2 (`_shape`, `_bend_share`), so the fold's wave swells out of it and sinks back into it as one ribbon.
It swells in hard turns (`TURN_W`) and on a dash (`DASH_W`, read from `main.dash._t`), up to `SMALL_TOP`.
In every turn both arms stay (squeezed on the inside, above). `tools/wake_turn_clip.gd` films cruise, gentle turns,
full lock both ways, a slalom, a dash in a turn and a fold with a turn at 390x844.
`tools/wake_check.gd --clip --fps=N` (with Godot's `--fixed-fps N`) films 6 s at true speed
(straight, turning, dropping out) with the slope picture every 30 frames; `--hull=Barge` another hull.
Why: the usual way to do screen-space distortion (a distortion buffer of offsets, one composite pass); one 2D
screen copy under the UI catches the transparent galaxy, which a 3D screen read (taken before transparents) would
not. Alternatives: bending in each shader (v1: only what that shader draws bends), a 3D screen read. Look and
numbers Claude's.

**The galaxy's stars twinkle** (the user, 2026-12-22: "the ambient stars that make up the milky way should sublty
twinkle"): in the star shader's vertex step, each star breathes about 7% (plus 4% at twice the rate) on its own
clock and speed from a hash of its place (240-840 cycles an hour, whole numbers, so the hourly TIME wrap is clean);
one in about 25 also sparkles (+55%, brief) every 30-90 s. Big stars and puffs, stars within ~200 of the camera
and stars past 5,000-10,000 (the chart's top view, many to a pixel) change least or not at all. Upper field and deep
layer alike (same material setup); the systems' points and the painted sky are unchanged. Numbers Claude's.
The galaxy's generated depths go through `Galaxy.squash` (bulk within ~150 of the plane; the user: "still too low").
