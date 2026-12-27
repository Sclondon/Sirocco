# Sirocco notes: title and the start of a run

Files: `scripts/ui/title_view.gd`, `scripts/ui/title_ships.gd`, `scripts/ui/start_pick.gd`, `web/shell.html` (the loading screen).

## Picking your side and ship (2026-12-26)

The user: "Rather than picking planet, it should just be faction". **This replaces their call of 2026-12-23** ("Instead of
choosing a starting faction, you choose a starting planet"). Reading and details Claude's:
- **side** (`StartPick`, page 0): `FactionPick`'s arcana row, which the user had approved ("best cards yet"), with today's trait
  line, the fan of cards the side tends to deal and the crest on the key. Arrows, a swipe or a tap on a neighbour turn it. No world
  is named. Behind it is the side's seat; the title moves there under a 0.22 s dark once the row is nearly still.
- **the cards' art** (2026-12-26, the user: "Do the faction cards use our new art for the factions?"; they did not, having been baked
  before the logos were approved): each card holds its side's approved logo, traced from `art/logos/logos_v1_sheet.jpeg` without the
  logo's own frame, in the card's colours; frame, plate, numeral, stars and gift symbol as before. To bake again:
  `tools/bake_logos.gd -- --scenes`, `tools/bake_cards.gd -- --arcana`, `--import`. The old picture is
  `assets/ui/cards/retired/arcana_v1.png` (not exported). The ship step's four leading house ships wear the logos too; the other eight
  houses have only their stroke emblems (`MapUI._crest_on`).
- **where it starts**: `RunState.home_port` (Zahra, Nefta, Siwa, Corvel), with the hand and gold that start had before
  (`START_ADJ`). A kept choice of another world (`user://start.cfg`) counts as its side's seat.
- **house ships**: the eight other start worlds are no longer a choice, so each side offers all three of its own house ships from the
  start, the seat's first (`Data.house_side`, `RunState.start_ok`). Winning in one still opens it to every side. Unlocks, the goal
  on locked ships, the collection and where ships are sold are unchanged. `Data.starts` (all twelve) stays for the sims and checks.
- **ship** and **deal** are as below.
- **Speed**: the screen was redrawn every frame, and each redraw read `unlocks.cfg` from disk some thirty times. It is now read once
  (`RunState._unlock_cfg`) and a page is drawn again only when something on it changes.
  Chrome, 390x638 2x, CPU slowed 4 times (`ROUTE=route_start.js`): ship step 8.4 to 43.7 fps (frame 117 to 20 ms), the Barge 7.5 to
  45.6, the collection 6.8 to 43.0. The PC was about 1.4 times slower in the first run (its title 29.6 against 43.4).
- Kept, unused: `retired/start_pick_worlds_v1.gd.txt`, the start worlds' portraits (not exported), `tools/bake_start_planets.gd`.

## Replaced: picking a start world

`StartPick` (`scripts/ui/start_pick.gd`; the user, 2026-12-23: "Instead of choosing a starting faction, you choose a
starting planet (ergo faction as well), which also determines your starting hand", "You should also be able to
choose your starting ship out of the 4 basic, and unlock the others as starters somehow", then "You should also be
able ro use your planers ship as an option, ans unlock it if you win with jt"). Play opened it over the title scene:

- **planet**: the four sides' emblems, the chosen start world large and turning with its two sisters beside it
  (`tools/bake_start_planets.gd`), the side's trait and the cards it tends to deal;
- **ship**: the world's own house ship first, the four basics, house ships won, Barge and Regent, then the
  collection (`tools/bake_start_ships.gd`); locked ones are dark shapes with their goal; held sideways the ship view stops 174 units above the
  bottom, so its dots and the line of what the ship is good at show under it (it was 120 and the line fell off the
  screen at 844x390, the release check, 2026-12-24); there a locked ship's padlock and goal stand under the bars,
  clear of the ship; upright they stay in the view's lower part and a locked ship is fitted and lifted into the part
  above them (`_frame_hull`; the Barge stood over its goal);
- **deal**: the hand comes out of the world and turns over in under 3 s (a tap skips) while the title glides down to
  the port.

The last world and hull are kept in `user://start.cfg`. Worlds, odds, starters and unlocks are `RunState`'s
(DESIGN.md "Starts"). Checks: `tools/start_check.gd`, `tools/start_touch.gd`; stills `tools/start_shots.gd`. Look,
words and numbers Claude's.

## The loading screen

The user, 2026-12-26: "The loading screen should be a moving star field while the sirocco logo spins in the center".
`web/shell.html` is the page around the game (export preset, `html/custom_html_shell`): Godot 4.8's own `godot.html` with
only its picture and bar changed, so errors and missing browser features still show their message. After an engine
update compare it with the new template's page.

- **Stars**: 90 small dots at three depths, each flying on its own line toward you, past the edges and round again.
  **Logo**: Gust alone, one flat turn in 9 s, thick ends leading so the thin ones trail. **Progress**: a thin gold line low
  down. No words. All of it Claude's picks, on the game's boot colour.
- **CSS only, and only `transform` and `opacity`**: the browser moves those itself, so the picture keeps going while the
  game's start holds the page up for seconds. No canvas loop, no timer, no WebGL. The logo is in the page (25 KB webp of
  `assets/ui/title/mark.png`, made smaller), so it shows with the page's first bytes.
- **It stays over the game until the title is drawn**: `Main._title_drawn` waits for three drawn frames and calls the
  page's `siroccoDrawn`, which fades it out in half a second. Godot's own boot splash is drawn underneath, never seen.
  If the call never comes, the page goes 20 s after the engine has started.
- **Cost** (desktop Chrome slowed 4 times, 40 Mbps, 390x638, three runs each): the title is drawn at 32.2 s against 31.5 s on
  Godot's page. 160 stars cost over a second. While the page was held up for 13 s the picture drew ~98 new frames a second.
- Godot's page says nothing when the engine's file fails to download; ours shows its message.

## A different world every time, with ships (2026-12-26)

The user: "And the main menu should be a random planet every time, with ships coming and going". The rest is Claude's picks.
- **World** (`TitleView.draw_world`): drawn each time the title shows, never the last one again (`user://title.cfg`), from
  all but `LEFT_OUT`: Mercury, Moon, Io, Europa, Ganymede, Callisto, Sennet, Pell, Sleet, Tolt, Gorse, Scree (maps too soft this
  close), Venus (blank from here), Aurel, Regalia, Crest, Bastion, Tamar (the galaxy's heart pales the sky behind the name).
- **View**: laid out over a 60 m world and scaled to each, so all are framed alike. It looks toward the galaxy's core, but turned
  until the star stands `star_off` to `star_off_max` degrees to one side: ahead, it glared behind the name; behind, half the
  worlds showed their night. Satellites and the world's station are left out; the best score has a dark outline for pale worlds.
- **Only that world is read and drawn** of its system (`only_world`, `Main._scale_systems`); its sisters come as play starts.
- **Ships** (`TitleShips`): two fleet hulls and a house ship a visit, read one at a time after the menu is up. They take turns
  leaving and arriving, 3 to 5 s apart, on a way laid out from the camera (in past the side under the name, bending over the
  planet); their size on screen goes evenly to nothing over its face. Freed when the title closes, held while the start pick is open.
  Your own ship no longer waits on the title: it is unseen until the glide.
- Look and cost: `tools/title_worlds.gd`, `tools/title_perf.gd`; in Chrome `ROUTE=route_title.js` (`tools/rc_check/phone`).
- Measured 2026-12-26 in Chrome (390x638 2x, CPU slowed 4 times), before and after: load 12.5 and 12.2 s, title 56 and 61 fps, frame
  15.4 and 14.3 ms, GPU memory 101 and 104 MB. No shader is new and all nine worlds tried drew from `tools/web_shaders.json`.
  Reading the ships costs a long frame each (130-190 ms there) in the first seconds of the menu.

## The title screen is a live scene

**Now (checked in the code 2026-12-24):** the title art is v2 (`tools/bake_title.gd`, the Gust mark over the name),
and play opens the start pick first. The world, the ships and the view's direction are the section above (2026-12-26).

**The title screen is a live scene** (the user, 2026-12-22: "the title screen needs to look better"):
`scripts/ui/title_view.gd` (`TitleView`, it is `Hud.title`; Main calls its `step()` on the title and while docked,
`main.title_view`). The camera sits 24 m over Zahra (14 on a wide screen) just on the day side of its terminator,
looking down 31 degrees toward the galaxy's core: the galaxy's band across the top under the title, the ship below
it, the planet a broad curve across the lower view with the curved shadow line and a lit rim of air. The planet's
size is game logic, so the ship is drawn small instead (`ship_k` 0.2, placed a set distance down the view, turned
so its side and engines show, glow at 1.4) and grows back on the glide; the home world's spheres are drawn with
256 segments on the title (play's 64 put back after, `_fine_sphere`). The map stays 1024 px. A title-only `DirectionalLight3D` along the
star's rays and the home world's night side (ground `night_fill`, clouds `night`) at a quarter; Zahra's satellites
are hidden on the title (`_process` after Lanes); a slow drift. Play calls `start_run()`, then flies ship and camera
round the planet from the title pose to the start's dock pose (1.8 s, smootherstep, the light and night eased
back) and fades the port in: no cut. Lettering: `tools/build_title.py` (Blender's Python only, nothing rendered)
bakes `assets/ui/title/title.png` from glyph outlines in the script (smooth chisel-cut faces meeting in a lit
ridge, thinned and wide spaced; the name is a placeholder: give another word or draw letters there). Buttons styled in one
place (`TitleView.style_button`). No saves, sound or settings controls exist, so the title has only play and the
best score. Measured (`tools/title_shots.gd`, 390x844, same tree): first picture ~2.6 s before and after; texture
memory +1.6 MB (the art). The old title is kept, unused, as `Hud._build_title_v1`. Framing and look Claude's picks.

## The first faction screen (its cards are back, above)

**Now (checked in the code 2026-12-24):** `FactionPick` was replaced by `StartPick` the same day. Its script stays
for its arcana picture and card cuts. `tools/faction_shots.gd` and `tools/faction_flow_check.gd` are written for it
and are out of date.

**Choosing a side** (the user, 2026-12-23, relayed: "I think you should just pick a faction at the beginning"; the
screen approved, "best cards yet"): Play opens `scripts/ui/faction_pick.gd` (`FactionPick`, `TitleView.pick`) over
the title scene: one large arcana card per faction (`assets/ui/cards/arcana.png`, 576x960, baked by `bake_cards.gd
-- --arcana`, then `--import`; loaded as an Image only while the screen is open), the row going round so neither
arrow is ever dead, a swipe or the arrows to turn it, the line under the card (`SAY`, its gift) on a soft shade, and
the choose key (a tick with the emblem). Turning it moves the title to that side's seat (`TitleView.set_home`,
`FactionPick.home_world`) with its house ship drifting by. The choice is kept in `user://side.cfg` (`last_side`).
Choosing glides from that view down to the side's home (`RunState.home_port`, where the run starts docked; a tap
skips the glide), and the end card's restart (`Main.restart`) comes back to this screen on the side last sworn.
Stills `tools/faction_shots.gd`; flow `tools/faction_flow_check.gd` (every side: glide, docked at home, restart;
fails 0). Look and words Claude's.
