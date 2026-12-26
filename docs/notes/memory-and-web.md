# Sirocco notes: web export, memory, phones

The release check's method and its page hook: `tools/rc_check/README.md`.

## Export and the patch

On the arcade, open to everyone since 2026-12-21 (the user's call, site PR #311; no scores, not
early access, not featured), github.com/Sclondon/Sirocco (branch `master`, Pages
from master /). Export: `"$G" --headless --path . --export-release "Web" build/index.html`, **then always
`node tools/patch_web_gl.js build/index.js`** (without it the page's JS heap grows ~15 MB a minute and phones kill
the tab: Emscripten's GL id tables all grow with one shared counter; since 2026-12-23 it also makes the game heap
grow at most 8 MB past what is asked for, not 20% of its size: 265 -> 229 MB in flight, each grow at load ~1 ms in
Chrome, none in flight, timings in `window.__grows`; the tool's header has the story, its master copy
is GameCommon's `web/patch_web_gl.js` (without the heap step until it has shipped here); `tools/rc_check/serve.js`
refuses a build missing either patch; since 2026-12-26 it also makes shader programs only when drawn and the known ones during
the download, and writes `index.shaders.json` beside `index.js`, which must ship with it: `docs/notes/phone-speed.md`), commit `build/` with the
source, then bump `?v=` on SIROCCO_URL in the site's games.tsx (`arcade-publish` skill). Godot 4.8's export templates
are in the Steam folder's `editor_data/export_templates/4.8.stable` (self-contained mode), not %APPDATA%.

## What reaches the web build

`export_presets.cfg` exports all resources less its `exclude_filter`: `*.md`, `tools/*`, `tests/*`, `shipyard/*`,
the retired consoles, old ships, the hold scene and the old Ossuren bust. `docs/` and `art/` each hold a
`.gdignore`. When something is retired, add it to the filter; when a retired file is used again, take it out
(`assets/fx/streak.png` was left out while the dash used it, so every dash logged an error on the web).

Export only after a full `--import`, or the page gets Godot's own icon and loading picture (`index.icon.png` in
`build/` is 75,491 bytes when right, 5,687 when wrong). `html/head_include` in the export settings caps the pixel
ratio at 2, so a 3x phone renders a 2x canvas: measure at 2x.

## .import files

**.import files** (2026-12-23): every `--import` or editor run rewrites all of them with LF line endings;
`.gitattributes` keeps them LF so that no longer shows hundreds as changed. A `.import` with a new uid,
`mipmaps/generate=false`, `compress/mode=0` and no `size_limit` is Godot's default regeneration, not anyone's edit:
it happens when Godot imports while the file is missing or half-written (a run during a merge or checkout), and
for textures extracted from a glb (`generator_parameters` md5) when the glb reimports (the cities). Never run Godot
in a tree mid-merge or mid-checkout; after one, `git diff --ignore-cr-at-eol -- '*.import'` and restore what is only
regeneration (`git checkout -- <file>`, then `--import`).

## Memory: the measured numbers

GPU memory now / its peak / the game's heap, in MB, in Chrome at 390x638 and 2x (what a phone gets):

| | Release 4 | Release 4b (after the memory pass) |
| --- | --- | --- |
| Title | 93 / 95 / 234 | 92 / 93 / 226 |
| Docked | 131 / 166 | 111 / 134 |
| After the third landing | 156 / 176 / 270 | 122 / 134 / 226 |
| Turned sideways, peak | 176 | 141 |

Release 5 against 4b on one route: +3 to +10 MB, highest point 141 against 133 (the Regent landing at Earth); heap
228 against 226; frame times level; download 56.9 MB against 53.3. iPhones crashed on an early build that peaked at
124 to 136 MB, so every MB of peak counts. Not measured on a real iPhone.

What the pass did: fonts as MSDF, the title's art held only on the title, other skins' kit art dropped, the goods
view sized to the screen (all below), the trade desk's one draw at 2x MSAA on dense screens (docked peak 141 -> 131
in the debug build), and the speaker's the same (its buffers were ~6 MB while a box is open). The rebuilt ships
measured add 0.1-0.3 MB each in traffic and 0.3-0.9 when flown. Before that: the market panel built when the chart
opens and freed after (~9 MB), the dev panel when first asked for (~3 MB), the port pages on the approach.

When Chrome's window is covered it runs one frame a second: measure with playwright-core and headless Chrome
(`scareathon/trailer` has it).

## Fonts are MSDF, and the memory pass after release 4

**Decision: fonts are MSDF** (2026-12-23, the memory pass after release 4; Claude's pick under the coordinator's
"bring the peak back without anything looking worse"). Rajdhani and the display face import with
`multichannel_signed_distance_field=true`: one glyph set per face (48 px fields, ~1 MB each) draws every size on
every screen. Before, Godot kept a glyph atlas per size and per oversampled size (the canvas is scaled to the
screen, so a 3x phone rasterises every size 1.6x larger), on the GPU and as images in the heap: 61 sizes after one
landing, 12.5 MB of glyph images at 1x, ~20 MB of GPU memory at 2x, and it grew with every new size and every turn
of the phone. Same canvas program (MSDF is a flag in it); the embolden on the display face still applies; the panel
stills and their smallest text (390x844) look the same. Best practice for UI text drawn at many scales. Not for
variable fonts with overlapping contours (GOTCHAS). A new face: set the same in its `.import`.
Same pass: the title's name art is loaded only while the title shows (`TitleView`, 5.2 MB held all run before),
`Skins.forget` / `Kit.forget` drop other skins' kit art when the port pages are freed, and `HoloStage` renders at a
whole fraction of its UI units nearest the pixels (a stretched SubViewportContainer is sized in UI units, 720
across: at 1x the goods view was 752x1024 for ~406x553 pixels). Web debug build, 390x638, title, dock, chart,
flight to Earth, Zahra and home, every port page, turned sideways and back while docked: GPU after the landings
~99-117 -> ~84-94 MB, the highest 112-123 -> 103, the game heap 253 -> 238 MB, Godot's own count 207 -> 184 MB.

## Held sideways (the pass after release 5)

Sideways at 844x390, 2x, the UI is 2770 units across 1688 pixels (0.61 px a unit; upright ~1), so anything sized in
UI units costs 1.6 to 2.7 times the pixels it shows. What was held at the docking peak sideways and not upright,
measured by texture size and SubViewport (route: start, Earth, Zahra, Kesh, home; tab 1 and 2 at each port):

| Item | Sideways before | After |
| --- | --- | --- |
| Exchange's goods view (`HoloStage`), 1046x762 px shown | 1718x1252, 16.4 MB | 1361x991, 10.3 MB (`SUPER` 1.3) |
| Shipyard / ships view (`YardDesk`), ~995x414 px shown, 2x MSAA | 1225x509, 14.6 MB | 997x423, 9.7 MB |
| Gate portal picture (`Gates`) kept while docked | up to 1385x640, 6.8 MB | 2x2 while docked and no mouth live |
| Start picker view, resized behind the port by a turn | 896x896 + MSAA, 6.1 MB | 2x2 until opened |
| Wake slope picture (`WakeLens`) kept while docked | 914x422, 2.9 MB | 16x16 while docked and no wake |
| Screen-sized buffers (colour, depth, copies) | +9 MB over upright | the same: the canvas is 1.32x the pixels |

Debug web build, headless Chrome, GPU now / peak in MB, before -> after:

| Point | Sideways 844x390 | Upright 390x638 |
| --- | --- | --- |
| First docking (home) | 127 / 136 -> 116 / 125 | 107 / 117 -> 104 / 114 |
| 4th landing (home again) | 154 / 162 -> 132 / 143 | 124 / 134 -> 122 / 132 |
| Shipyard | 145 / 153 -> 131 / 139 | 122 / 132 -> 120 / 130 |
| Ships page | 146 / 154 -> 132 / 140 | 122 / 132 -> 120 / 130 |
| Turned upright while docked | 136 / 154 -> 124 / 137 | |
| Turned while flying | 112 / 114 -> 105 / 105 | |
| Highest anywhere | 163 -> 143 | 135 -> 135 |

Landing frame times unchanged (the worst frame of a landing varies 30-960 ms run to run, both builds alike). The
hologram's scanlines are in the view's pixels (`FRAGCOORD`), so sideways they are now a little coarser on screen,
nearer upright's; at 1:1 the yard and goods pictures before and after look the same, at 3x the goods' edges are a
touch harder. `HoloStage.SUPER` 1.0 would save 4 MB more sideways with visibly jagged edges; YardDesk back at 0.75
of a unit would cost 5 MB. Left: what the gap still is, the screen-sized buffers (the canvas is larger sideways).

## Mesh buffers

**Mesh buffers** (2026-12-23, the coordinator's "what's in the 57 MB"): every planet, cloud shell, air shell,
scenery moon and star disc draws one shared sphere of radius 1 per detail (`Models.unit_sphere(segments, rings)`),
scaled per instance; each had its own SphereMesh, and all 230 bodies are built at start (~16 MB of GPU buffers).
Children of a Body are in its units (1 = the radius); the air shader's `inner` / `outer` are in the shell's units.
Never change a shared sphere's segments (the title gives its world a finer shared one per instance). Every glb
imports with `meshes/create_shadow_meshes=false`: nothing in the game casts shadows (no light has them on), and
the copies were ~2 MB; set it in a new glb's `.import`. Near Earth at 390x844 the buffer monitor went 45 -> 27 MB:
~6 MB is the engine's own, ~5 MB the galaxy's star instances (79,430 x 64 bytes), ~6 MB every mesh in the tree.
The rest was the 2D renderer: Compatibility keeps canvas instance buffers of `item_buffer_size` x 128 bytes (2 MB
at the default 16384) and adds one for each canvas pass that runs over, kept for good; with this many viewports
and layers the web build held 17 (34 MB). `rendering/gl_compatibility/item_buffer_size` is 2048 (256 KB each):
desktop buffers 27 -> 16 MB, the panel stills unchanged. Planet maps nothing draws (giants' cloud maps, Scald) are
retired in `assets/planets/retired_v1/unused/`.
