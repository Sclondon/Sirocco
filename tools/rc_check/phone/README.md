# Phone speed: how it is measured

Stands in for a phone, is not one: headless Chrome on the desktop at 390x638, 2x, touch, with the CPU slowed 4 times.
It shows script time, freezes, shader compiles, loads and memory. It does not show a phone GPU's fill rate.

```sh
sh tools/rc_check/phone/export.sh <clean worktree> <builds>/b_new    # and b_live from the live commit's source
node tools/rc_check/phone/srv.js 8791 <builds> &                     # stop it after
node tools/rc_check/phone/perf.js b_new <out>/new 4                  # the play route, ~3 min; one run at a time, nothing else running
node tools/rc_check/phone/ab.js b_live b_new 4                       # the two in turns: use this when the PC is busy
sh tools/rc_check/phone/prof.sh <worktree> <out>/p port orbit chart  # which script function, natively
```

**The list of shaders made ahead** (`tools/web_shaders.json`, used by `tools/patch_web_gl.js`): record it again when a
shader or a material's kind changes, else those shaders freeze the game once on first use:
`ROUTE=route_record.js node perf.js b_new <out>/rec 1`, then `node record_shaders.js <out>/rec.json tools/web_shaders.json` (`--add` keeps what the list holds).
`route_houses.js`: past every house twice, graphics memory as designs are seen. `route_hulls.js`: what each hull costs to fly.
`m` in the `shaders` line is what Godot asked for that was not in the list; `made` is how many of those were drawn.
