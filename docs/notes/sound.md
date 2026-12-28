# Sirocco notes: music and effects

Files: `scripts/sound.gd`, `assets/sounds/`. Voices: `characters-and-voices.md`.

## Two autoloads

**Sound** (the user, 2026-12-23: voices "banjo kazooie style", then music and effects; the first samples approved:
"The voices sound good", "The audio sounds good"). Two autoloads: `Sounds` (`scripts/sound.gd`, `Sound.me`) and
`Voices` (`scripts/voice.gd`, `Voice.me`).

## Music, effects and their rules

  **Music and effects** come from the sound agent's workshop (`C:\Projects\AudioWorkshop\sirocco`, LIST.md says
  what each is for, SOURCES.md the credits, all CC0). The balance is baked into the files: everything plays at 0 dB.
  Three buses under Master (Music, Effects, Voices), each with a level kept in `user://settings.cfg` [sound], plus
  one mute for all (the speaker key on the ship viewer, `MuteKey`, self-contained so it can move).
- **Rules**: no sound before the first press, and the master is muted while the page is hidden or unfocused.
  Effects are loaded at start and handed to the browser as samples (no first-play stall), at most 10 at once.
  Music is streamed (`PLAYBACK_TYPE_STREAM`, never decoded whole into the page) and loaded when first wanted. It
  only fades (`Sound._change`, the workshop's notes): battle comes 1.667 s into its sting; after battle_end,
  flying returns from 5 s; flying resumes where it stopped; shops play by the port's faction (Ossuren's for the
  rest). The music dips 5 dB while someone speaks.
- **Engine**: low and high loops crossfaded and pitched by speed (x0.75 for the Barge), plus the fold's charge,
  open, loop and drop. The loops import as plain 16-bit and get their first samples written again after the end
  (`Sound._seamless`): Godot's mixer reads past a loop's end and ticked at every join.
- **No clipping**: the workshop left headroom in the files; one big explosion at a time (a second within 0.3 s
  plays small) and the music steps back 3 dB under it and a shield break. A -1 dB limiter on the master covers the
  desktop; web effects skip bus effects, so there the files and those rules do it.
- **Hooks** read the game without editing other agents' files: signals from Piracy, TalkBox, TradeExchange and
  CardTow; each frame's Main state and bullets, the fold drive, and the console's keys, lever, fire dome and notice
  projector. Every button is a tap. One line in `Main._blast` calls `Sound.blast`.
- **Memory** (web debug build, 2026-12-23): ~2.5-3 MB of Godot's own count (music 1.5-1.9 MB: flying, battle and
  the stings stay, a shop's tune is let go once faded; effects ~1 MB) plus the browser's decoded effect samples
  outside the game heap. A page address with `?snd=off|nomusic|nofx` leaves those parts out, and
  `window.__gmem` holds Godot's count and peak (debug builds only; release builds report 0).
- **Derelicts**: sparks (every one, so a trap's even 1.5 s beat is heard), a creak and far-fire loop by the
  nearest wreck (60-420 m), `card_pick` when its card is taken, `trap_sprung` with the battle in from 0.6 s;
  hooked by the signals' names. The radar glass turning a page plays the key's tick, higher and softer.
- **Refused on accept** (2026-12-28): it played 0.15 s after every sale that went through. The page's own handler pays first
  and `paid` cleared the wait, then the same press reached `_on_button`, which set it again. A press that has paid in the
  same frame no longer sets it. And a real refusal was silent (the desk's dark accept key takes no press): `DeskHook` plays it
  when a deal lies on the line and can't be made. Check: `tools/desk_change.gd --sounds`.
- `tools/voice_check.gd` (0 fails); `tools/sound_tour.gd` is about a minute of play with each sound printed, and
  can be recorded with `--write-movie` to hear the mix.
- Picks and numbers are Claude's.
