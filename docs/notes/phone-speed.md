# Sirocco notes: speed on a phone

The user, 2026-12-26: "The performance is very choppy on mobile and it often freezes for seconds while things load it
seems". Measured as `tools/rc_check/phone/README.md` says: the desktop's Chrome with its CPU slowed 4 times, which stands in
for a phone and is not one. Nothing here changes how the game looks. Methods and numbers Claude's.

## What it was
- **Choppy: game script, not drawing.** With every `_process` off a frame took 3.6 ms; with them on 44-55 in flight and
  180 on the zoomed chart. WebGL calls were 1-5 ms of it.
- **Frozen for seconds: shaders.** Godot's Compatibility renderer makes 4-5 programs a material the moment it appears and one
  more for the lights really there, and waits for each. ~240 were made in ten minutes; 95 are ever drawn.
- **And bursts**: a run's 120 days of past prices (3 s), font glyphs drawn on first use (0.5 s at a lore page), six
  ship models read in one frame on lifting off, two bodies' full maps at once, the market panel's pictures.

## Decision: programs made on first draw, the known ones during the download
In `tools/patch_web_gl.js` (page glue only; the engine is stock). A program's compile waits for its first draw, and
`tools/web_shaders.json`, the sources a full play draws with, is compiled in the browser's threads while the .pck
downloads, on the canvas's own context. A program not in the list is made on first draw, one that fails is made
again the usual way, one Godot frees is kept for the next time. Best practice is to compile shaders behind the loading
screen; Godot has no such step for this renderer. Not taken: drawing every material once at the title (~70 programs by hand,
each for its lights), or leaving things undrawn until ready (they would pop in). Claude's pick.
**When a shader or a kind of material changes, record the list again** (the README above); a stale one only costs a freeze.

## Rules that keep it fast
- Fixed data is asked for hundreds of times a frame: keep it (`Data.planet_pos`, `system_reach`, `RunState.lean`).
- The ship's checks walk the bodies near it (`Main._nb`), never the whole map. `_push_out` runs ten times a frame in a fold on a
  slow phone: slow frames made it slower still.
- Far lane traffic is placed a third a frame (`Lanes._frame`), the third whose lights are drawn next.
- What stands still is a layer drawn once: the chart's washes and borders (`MapUI._step_layers`, moved and scaled with the view),
  the radar's glass and rings. Many shapes go in one array (`ShapeBatch`, `MapUI._b_*`).
- Reading a file is a long frame on the web (no threads): one a frame, some frames apart (`Lanes.READ_GAP`,
  `Main._detail_gap`, `Hud._on_map_shown`). Docked, up to 4 ship models near are read ahead.
- New text faces: bake the glyphs (`preload` in the font's `.import`), else each is worked out when first shown.
