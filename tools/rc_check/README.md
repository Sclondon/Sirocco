# Release check: memory, frame time and errors, new build against live

How the 2026-12-23 release check was measured, so it can be run the same way again. Nothing here ships: `tools/*` is
kept out of the export.

## Browser (the numbers that matter for phones)

1. Export the build to check into a scratch folder (a clean worktree at the commit, full `--import`, then
   `--export-release "Web" <dir>/index.html`, then `node tools/patch_web_gl.js <dir>/index.js`). For live, a
   worktree at the live commit has its `build/` already. `serve.js` refuses a build whose `index.js` is not patched
   (`node tools/patch_web_gl.js <dir>/index.js --check` says the same): unpatched, the JS heap grows ~15 MB a minute.
2. `node tools/rc_check/serve.js <newDir> <liveDir>` serves both on 127.0.0.1:8765, unchanged on disk. It adds
   `hook.js` to each `index.html` as it is served. Stop the server when done.
3. Open `http://127.0.0.1:8765/h?b=tip` (or `b=live`) in your own Chrome tab: a 390x844 frame.
   - `&w=` and `&h=` change the frame size.
   - `&dpr=3` makes the page report a 3x pixel ratio, so the engine renders as on a 3x phone.
4. In the page, `document.getElementById('g').contentWindow` gives you:
   - `__mem()`: GPU memory in use, made up of textures, renderbuffers and buffers, plus the peak GPU total, the wasm
     heap and the JS heap, all in MB;
   - `await __sample(ms)`: frame rate, frame times (average, 95th percentile and worst), draws, thousands of
     triangles per frame, and memory over that span;
   - `__texReport()`: textures alive now, grouped by size and format;
   - `__rec.log`: every console error or warning;
   - `__rec.firstBusy`: milliseconds to the first frame with 12 or more draws, which stands for the first picture.
5. Drive the game with pointer events dispatched on the frame's canvas in frame coordinates, and keys
   (F1 for the dev panel, M, E) as KeyboardEvents on the canvas.

GPU bytes are counted from the sizes WebGL is asked for (mips included, RGB counted as 4 bytes a pixel), so they
are an estimate of what the browser holds, comparable between builds rather than exact.

## Native (Godot's own monitors)

Copy `mem_probe.gd` into the build's `tools/rc_check/` if it isn't there, then run it windowed on monitor 2. Its
header has the command. It flies the bot for 180 s and prints the texture and video memory every 30 s, and the peak.

## 2026-12-23 baseline (615f3b3 against live 64b81db)

| Measure | 615f3b3 | Live 64b81db |
| --- | --- | --- |
| Browser peak GPU memory, at the title screen | 151 MB | 132 MB |
| Browser peak GPU memory, port to map | 231 MB | 219 MB |
| Browser peak GPU memory, near Earth | 275 MB | 231 MB |
| Native peak texture memory | 161 MB | 159 MB |
| Zoomed-out map | 55 fps | 5 to 27 fps |
| Fold | 63 fps | 108 fps |
| Orbit | 77 fps | 124 fps |
| Download (.pck) | 35.10 MB | 32.76 MB |

- On the new build, the JS heap rose to 262 MB.
- No texture reached WebGL compressed in either build.
- iPhones crashed on an earlier build that peaked at 124 to 136 MB.
