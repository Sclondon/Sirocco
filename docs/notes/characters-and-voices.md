# Sirocco notes: speakers and their voices

Speakers: `scripts/ui/bust_view.gd`, models in `assets/models/busts/`. Voices: `scripts/voice.gd`,
`tools/render_voices.py`. The general method for making a character from a picture is the `generated-characters`
skill.

## Talking characters

**Talking characters** (the user, 2026-12-23: character models "instead of just simple sillouhettes"; "do concept art
of them without the glass and hunyuan them"; "The hologram should not resize"). The speaker over the encounter box is
one glb drawn as a hologram by `BustView` (`scripts/ui/bust_view.gd`, `shaders/bust_holo.gdshader`), one loaded at a
time. Made from their pictures so far: both Vael, the Karst and Nacre traders, the keeper (and the rigged Ossuren
trader, below); the pirate, the other officers and Corith are still the hand-made busts.

- **A new speaker**: 1. the head picture (`art/concept/characters/heads/`, front, left, back; props a generator can't
  do left out) cut into views by `tools/cut_head_sheet.py` (`cut_keeper_head.py` also paints out ring, lens, frame);
  2. shape by the local Hunyuan3D (`ai3d\parts.cmd <who>_seeds --shape-only`, seeds 7, 21, 42; 7 won all five),
  kept as generated; 3. a row in `tools/fit_gen_head.py` PARTS: head and body (the body from the full figure,
  `cast/<who>/whole`), sizes, clean cuts, cleaning options, `pins` where the shape sits off its drawing
  (`tools/part_overlay.py` shows it); 4. `gen_part(who, "head")` / `"body"` in `build_busts.py`, plus what is made by
  hand (Vael's glass, ribs and rings; the keeper's frame, ring and lens over his LEFT eye) and which points turn with
  the head (Karst: only the helm inside its collar); 5. `sh tools/speaker.sh <who>` does the rest; 6. HEAD_TOP, ZOOM,
  SINK (YAW_OF) in `bust_view.gd`; 7. put the picture and the hologram side by side and compare.
- **Shading comes from the picture**: `tools/clean_views.py` keeps light and dark, `shade_bake` lays the views out as
  `<who>_shade.png` (1024, one grey channel; 0.9 is plain, 1 glows: eye lines, visors, furnace slots). Its `.import`
  must be lossless with mipmaps: lossy loads as three channels, 4x the memory.
- **Colour**: one light a speaker (`TalkBox.light_of`), Karst a set dark red for figure, box and beam (`TalkBox.KARST`;
  the user: "more maroon"; brightened like the others it went salmon). What glows may have a second colour
  (`BustView.GLOW`: Karst ember orange, the keeper's lens teal), two uniforms in the same shader. Values Claude's.
- Cost: ~17-18k triangles, 0.8-0.95 MB of glb and 0.35-0.5 of texture on disk, ~2.05 MB loaded (texture 1.33).
- **Making the others move**: the Ossuren trader's rig (`tools/build_ossuren_rig.py`, `<who>_rig.glb`) is the pattern:
  parts on GameCommon's reference body with real fingers, short actions keyed in Blender that start and end on the
  rest pose, so BustView chains them (hail, nod, wave, shift, offer, react). The busts have idle, talk and react.
- Checks: `tools/box_steady_check.gd` (every speaker: nothing moves, one model loaded; fails 0),
  `tools/bust_beats_clip.gd` (`--stills --std --only=`, or a film with `--voice=Vael`, `"Vael patrol"`, `Highliner`;
  `holo_talk_mix.js` adds the voice). Switches: `-- --old-busts` (no rigs), `build_busts.py -- --hand-heads` (rebuilds
  the hand-made ones). The hand-made glbs replaced are in `art/busts/retired/hand_v1/`. Raw shapes and seeds are on
  this PC only (`art/busts/gen/hy/`, `cast/*/whole/`), not in the project's history.
- Claude's picks: sizes, cuts, tones, which seed, the keeper's yoke over the robe, Karst nearly square on.

## The pipeline in one line, and what bites

Concept head **without glass** -> Hunyuan3D shape -> `tools/clean_views.py` -> `tools/fit_gen_head.py` ->
`tools/build_busts.py`. `sh tools/speaker.sh <who>` runs the last three and the import.

- Glass, a clear helm or a lens confuses the generator (it gives a solid lump or a hood): picture the head without
  it ("do concept art of them without the glass and hunyuan them", the user) and add it by hand in
  `tools/build_busts.py`.
- Put the hologram and the concept side by side before showing it to anyone. The user, of Vael heads that drifted:
  "The vael heada dontnlook like the concept at all comparw them".
- The raw shapes and seeds (`art/busts/gen/`, ~950 MB) are on this PC only and mostly untracked; the placed parts
  (`gen_head.glb`, `gen_body.glb`) and cleaned views of the finished speakers are in the project's history.
- `-- --old-busts` on a run draws the Ossuren trader's old bust instead of the rig; that bust is left out of the
  export.
- Left to do: rig the other ten to move like the Ossuren trader. Still hand-made: the pirate, the Ossuren, Karst and
  Nacre officers, Corith.

## Voices

**Voices** (the user, 2026-12-23: "Each character needs a unique voice"): 7 synthesised syllables a voice, no
samples, a voice for each of the eleven characters plus the free trader's plain one (the first set's file,
unchanged). `Voice.VOICES` has each one's rhythm, tune and level; `tools/render_voices.py` (`CAST`) what each is
made of. `Voice.key()` turns the box's words into a voice: "Karst patrol" is the officer's (`Karst_officer`),
an envoy their house's trader, "Highliner" the keeper, "The" (Throne) and "Imperial" Corith (before, the keeper
spoke as the free trader).

- Ossuren: trader airy, long, almost sung behind the mask; officer deep and round with a drum under each word.
  Karst: trader a slow rumble in iron with steam let out after; officer flat, hammered, buzzing.
  Vael: trader a clear high tone that wells up; officer clipped, ringing on the visor.
  Nacre: trader swooping and purring; officer a hiss and close doubled voices in a shell.
  Pirate gravel down a hose, a gulp of air; keeper a slow dry creak; Corith brassy octaves, a hall behind.
- **Names**: `Voice.traits(name)` moves pitch (5%), pace (8%) and a favourite syllable, always the same for a
  name (`SALT` picked so the present names differ; voice_check fails if a new name lands on another's). Officers
  have names of their own (`EncounterLines.NAMES` "<house> patrol"), and lane trader i keeps one name
  (`trader_name`).
- **Moods** (`Voice.MOODS`, pitch and pace only): `mood` in a box's spec or in a choice (its reply): attacks and
  refusals hostile, standing for traders (`Main.mood_of`), envoys friendly, the robbed trader's plea pleading.
- The encounter box calls `begin` / `shown(n)` (a letter counts when its rune appears) / `stop`, and rests
  `Voice.pause_after(c)` at commas and stops; `say()` is for lines that show whole (the plea card). `syllable`
  fires for mouths, muted or not. The narrator is silent, also when a choice's reply is theirs (`"by": "narrator"`).
- **To change one**: edit `CAST` or `VOICES`, `render_voices.py render --only=<voice>`, `--import`, then
  `tools/voice_lines.gd` and `render_voices.py measure` (its header has the commands): pitch, rate, brightness,
  noise, attack, level, the distance between every two voices, and whether every line under every name and mood
  is nearest its own character (104 of 104; the closest two 1.47 apart, a character's own names 0.2-0.8). The
  distance scale is Claude's, not a listening test. Levels -21 dBA +-2 through a phone's speaker, as the first set.
- Cost: 116 KB in the game (was 82), at most 1.1 MB in a browser once every voice has spoken (was 0.6); voices
  with no top end are kept at 11 or 16 kHz. The first set is in `assets/sounds/voices/retired_v1/` (.gdignore'd),
  its tool in `tools/retired/`.
