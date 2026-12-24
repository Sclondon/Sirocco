# Sirocco notes: encounters and the talk box

Files: `scripts/traffic.gd` (who meets you), `scripts/ui/talk_box.gd`, `scripts/encounter_lines.gd` (every word),
`scripts/ui/rune_text.gd`, `scripts/ui/bust_view.gd` (the speaker: `characters-and-voices.md`).

## The box is sized once

(The user, 2026-12-23: "The hologram should not resize".) `TalkBox` works out its size once, at opening, for the
largest it will be: the longest of its line and every reply, all its choices, and at least `STD_LINES` and
`STD_ROWS` (2 and 2). So a reply types where the line was, and the choices' room stays as empty glass; it only grows
for a next step of the same conversation. The speaker's size and place come from that standard box on each screen:
its room is `STAGE` (720x620 units at most, as wide as the screen), and it reaches up to the screen's top and `HANG`
(22 units) down over the box's rim, hands and arms only.

The box's width comes from the screen, never from its words: long names shrink, then wrap, never under 15 px. The
speaker draws with 2x MSAA on 2x and 3x screens, 4x at 1x. `tools/box_steady_check.gd` logs every rect each frame
(fails 0). Left: with three spoken lines and three choices only the top of the speaker's head shows.

## Encounters are ships in the world

**Now (checked in the code 2026-12-24):** traders are the lane traffic's real traders (`Main.meet_lane_trader`,
which offers the swap view); the made-up buy or sell offers in `Main.meet_trader` are unused. Wrecks are `Derelicts`
and open no box; `MAX_TRADERS` and `MAX_WRECKS` in Traffic are 0. Patrols, envoys and the keeper use the same box.

**Encounters are ships in the world** (the user, 2026-12-20: "you should have to run into the pirates, traders etc
going about their business"): `scripts/traffic.gd` (`Main.traffic`) makes pirate groups (patrolling lanes or
lurking), traders (planet-to-planet routes) and wrecks in a ring round the player, removes them far off, and calls
`Main.meet_pirates(group)` / `Main.meet_trader(node)` when the ship meets one; then the encounter box and fight run
(met pirates move into `Main.pirates`). **The encounter box** (the user, 2026-12-22: "the encounters shouldnt just
have a check or x button, we should have a character text box say something, or the game narrator describes the
event and your options"): `scripts/ui/talk_box.gd` (`TalkBox`, `Main.talk`, `Main._talk()`) above the console, a
hologram screen projected from the radar (2026-12-23, the user's drawing; its header has the order) by one straight
cone of light over the side panels (the user: "Why is the hologram trying to avoid the panel?"), the radar's picture
off while it projects (`Console.project`, the user's ask); the speaker
(BustView's model, or a drawn stand-in) behind the frame's arch, rising out of the box's top edge once the arch has
unfolded (and sinking before it folds), standing in the stage described above (it was at most 390x400 units); **the
ornate frame** (the user's pick of two, 2026-12-23, after "more
curved and Indian looking": `TalkBox.frame_shape` 2): an ogee arch with lobes and buds over the box, scooped
corners, a jali lattice in the arch, the choices as cartouches with buds past their tips (`KEY_PAD` px of room);
held sideways the box is wide and low, its choices side by side, so the speaker has room in the arch above it.
Name and house in its top row, or the
narrator's symbol; lines typing in as Guild runes that turn into English (`RuneText`, the GuildScript font copied
from GuildArchive), then the full-width choices unfolding in one by one, taking taps only once in; a reply line,
then flight. `tools/holo_talk_v2.gd` (stills, `--clip`). Every word is in
`scripts/encounter_lines.gd` (`EncounterLines`: variants per encounter, a voice per house by the system the trader
flies in, names). Pirates: pay / fight / fold away (new); traders: buy or sell / no; wrecks: board / leave (new: they
used to be taken on contact; a left wreck is never asked again); dry tank: tow / crawl on; wrecked: go on. The game
holds (`S.POPUP`); the box may cover the ship (`TalkBox.top_share` is 1, so `_talk_lift` lifts the camera only
for the swap view). The speaker mumbles as the runes type (`Voice.me.begin`, `shown` by runes arrived, `stop`;
the typing rests after commas and full stops, `Voice.pause_after`). `tools/encounter_check.gd` opens every
encounter, takes every choice and takes the phone stills. Words and layout Claude's.
No timer (`Main.next_encounter` is unused, kept for old tools).
`traffic.enabled = false` (tools) stops meetings and new ships. Numbers in DESIGN.md, Claude's picks.

**Hails are run into, not pop-ups** (the coordinator, 2026-12-23, after a release check met ~12 trader hails
in a row near Earth, from ships landing and lifting off; the user wants encounters to be something you run into):
`Traffic.may_hail(pos)` is the one rule for lane and Traffic traders: one shared pause after ANY encounter box
(`hail_days` 3 game days AND `hail_wait` 90 s of flight; `Traffic._process` notes every `S.POPUP`), never from a
ship landing or lifting off (`efwd` set), never within `hail_planet_clear` (250) of a planet's surface (landing,
or an orbit about to catch you), never the same ship twice (a group's `met`, a trader's `hailed`, never reset),
and only when flown up to on purpose (heading at it within `hail_aim` 25 degrees, or slowed under `hail_slow` 0.5
of top speed). Pirates keep their own rule but wait `pirate_pause` (20 s of flight) after another encounter.
`tools/hail_check.gd`: the bot flies to Earth from three sides with the pause run out (0 hails each; 2 each with
the old rule) and then flies up to a lane trader in open space (1 hail). Numbers Claude's.
