# Sirocco notes: towed hands, piracy, fights, derelicts

Files: `scripts/card_tow.gd`, `scripts/piracy.gd`, `scripts/fight.gd`, `scripts/pirate.gd`, `scripts/derelicts.gd`,
`scripts/fx/wreck_fx.gd`. The rules side (standing, wanted, shield numbers): `scripts/run_state.gd` and DESIGN.md
"Piracy". There is no hull and no repair: the shield is all.

## Towed hands

**Decision: towed hands are one MultiMesh of camera-facing cards** (the user, relayed 2026-12-23: "The npc traders
should be real traders, and should haul their hands behind them", "Your hand should be towed in a line behind
you", "The cards following you should beangled slighly left right left etc"). `scripts/card_tow.gd` (`CardTow`,
`Lanes.tow`). **The player's hand** (`run.hand`, up to 12) hangs in one line behind the stern, read from the chase
camera as a column down the screen from the engines to the console, each nearer card over the lower part of the
one before, like a column in solitaire (first card of the hand at the ship). The room is worked out on the screen
(the band between the stern and `hud.console.top()` as a hand of `SIZE_OF` (3) would fill it: one card size and
one spacing whatever the count, a touch larger toward you; a longer hand runs on down behind the desk, never shrunk
or faded: the user, 2026-12-23, "The cards shouldn't shrink to show the whole hand its fine if they get hidden by
the panel"; while the fuel bubble lights spice cards the spacing closes up so all are in view) and carried back into
the world as link lengths; the cards hang on those
links follow-the-leader, so turns swing the tail out like a train, a dodge whips it, a stop slackens it and a
fold pulls it straight. Each card lies turned about the view axis left, right, left (`LAY`, ~9 degrees, plus a
small fixed turn by its value) and shifted the same way so its corner peeks out; the turn belongs to the card
(`_tilt`), easing to its new side when a card ahead leaves. A thin cable of light runs through all.

**The cards turn** (the user, 2026-12-23: "The hauled cards need to rotate/ spin a little so we can see the backs
too", then "The cards should always be slowly spinning, and then they should react to your turns or other things"):
every card turns about its own long axis all the time, slowly and evenly (`SPIN_TURN` 7 s a turn, face and back
alike), each place `SPIN_LAG` (0.6 rad) behind the one before so a wave runs down the line, each up to 7% faster or
slower so they never fall into step; the back is the card back (`GoodsCard.back_tex`, the shader's `back_tex`, drawn
where the quad is mirrored). What happens to the ship is weight on the cable (`_stir`): it pushes their spin, the
last card most, and they ease back into the slow turn (`SPIN_EASE` 1.1/s). Turning spins them the way of the turn,
harder the faster (the line already swings out on its links); speeding up quickens them, braking wobbles and slows
them; a dash whips down the line card by card (`_kick`); folding spins them fast while the line is pulled straight,
dropping out leaves them tumbling; a shield hit jolts down the line, a broken shield harder (Piracy's signals); a
card joining, leaving or burned rocks its neighbours. Not answered (left out): passing close by planets, ships or a
highliner's wave. The fuel bubble's lit cards and the opened hand turn them face on and still (`_calm`). Edge on, a
card is a thin line lit in its suit's metal (the edge share rides in the custom data's z fraction). Traders' and
pirates' lines turn `SPIN_TRADER` (1.25x) slower, stirred only by their own turns. Cost: the back picture (216x360
with mipmaps, ~0.4 MB of GPU memory, shared with the trade screen's), one texture read on back-facing pixels only, a
few sums a card on the CPU; still one draw. `tools/tow_shots.gd --spin` films four short clips, straight, a hard
turn, a dash and a fold (every 3rd frame at `--fixed-fps 30`). Numbers Claude's. Faded only at
the lens, and while the encounter box or the swap view is open (it showed through their glass). The ship sits
higher on screen for it (`Main.cam_below`, the camera's owner's). **Traders** tow their hands the same way, in a
line a little below and behind the stern, card height `TRADER_CARD` (0.8) of the ship's length (FarSize sizes it
with the model). Convoys and patrols tow nothing. **Loose cards** (`fly`): a trader's sold cards sink into the
port's world when it is drawn near you (`sink`); wrecks and thefts use the same. One draw: a QuadMesh MultiMesh
with custom data (rank, suit, scene, alpha) and `shaders/tow_card.gdshader` composing the card from the cards
atlas, without names or prices, in GoodsCard's one look (house cards: ivory numeral, aged or court gold frame, the
suit's wash fading to black in the middle, deep-coloured niche heads, plain white scene; keep the two in step). Why:
the user's asks; one MultiMesh is the cheap way to draw many cards (one
program, one draw); the shader is new because a card is built from several atlas regions per instance. Hooks for
others: `card_at(screen_pt)` and `screen_cards` (the tapped hand), `hide_line`, `lit` (the fuel bubble dims all
but these), `burn_into` / `card_arrived`, `line_of(key)` (where a line was drawn; Piracy's hits), `attached` and
`drift` (ships towing out of the lanes, wrecks' loose cards); the line fades through a landing's roll. Stills
`tools/tow_shots.gd` (`--clip`). Look and numbers Claude's.

## Piracy: every ship can be shot, and shields are all a ship has

**Piracy: every ship can be shot, and shields are all a ship has** (the user, relayed 2026-12-23: "You should be
able to shoot other ships such as traders, if you kill them you can steal the cards, but shooting the cards
destroys them as well (if you get their shields down)", "It should effect reputation (if detected eg in controlled
space or seen by nearby ships) and yes pirates and patrols should attack this way was well, but the pirates
shouldn't try to destroy your cargo just steal it", then "I think you should only have a shield gauge its just
about protecting the cards, if you get hit without shields thats it"). `scripts/piracy.gd` (`Piracy`,
`Lanes.piracy`); the rules side (standing, wanted, books, `shield_max`, `downed`) is afd3's RunState.

**Your shield** is `run.shield`, the one gauge (no hull). It takes every hit, `SHOT_K` (0.55) of a shot's damage
(a day-one band of three pirates takes a Drifter's 50 in 6.8-10.6 s on a still ship, measured), and refills after
`RunState.SHIELD_WAIT` at `run.shield_regen()`. Its break (the coordinator: no full-screen wash, it drowned the
controls just when the player must act): a short white-blue burst of the shield round the ship, "Shield down", then
`GRACE` (1 s) in which nothing hits; red only at the screen's edges, from the top of the screen to the console's top
(`_Eye.edge`, never over the desk or words), pulsing gently and fading as the shield refills, gone when it is full.
Down, any hit on the ship or its towed hand is the last: `player_downed(by)` plays the hand leaving first
(`DOWN_TIME` 2.6 s; since the fight rebuild it is played as one moment, below): card by card from the tail (`CardTow.cut_tail`)
each flies to the nearest pirate (by "pirate") or burns; then `Main._wrecked(by)` calls `run.downed` (the pirates'
book or the burn, the tow, the run's end if `RunState.END_ON_DOWN`) and the box. Enemy bullets carry `by`
("pirate", "patrol"). **The thieves can be hunted**: the new book is `Piracy.stolen`, the band flying on at
`STOLEN_SPEED` (120) a game day toward `lawless_port` (a toast names it; `stolen_at()` where it is now) for
`STOLEN_DAYS` (4); come within `STOLEN_MEET` (900) **while hunting them** (flying, nose within `HUNT_AIM`, 40 degrees, of where they are) and it
is back 400 off, one skilled pirate towing your cards: kill it and they drift free. **After a tow, a calm** (the
coordinator, 2026-12-23: a pirate waited by the port and robbed you again): the band that downed you is gone (it
sets off on the robbery's day, so the tow's days carry it on, and it comes back only when hunted), and no band,
bounty hunters or ambush comes for `Traffic.tow_days` (3) AND `tow_wait` (90 s) of flight (`after_tow`,
`after_tow_calm`). `tools/rob_after_check.gd`: a band met the natural way downs you by a port, the tow, flying away
(the thieves 400-680 m off stay away), hunting them (met), 100 s on (fails 0). Past the days it is sold there
(`book_close`). **Skilled pirates dodge**
(`_dodges`): a share of pirate ships (`SKILL_FROM` 15% on day 0 to `SKILL_TO` 60% by day 150; the stolen band
always), when you are lined up within 200, now and then slip `DODGE_WIDE` (22) sideways over `DODGE_TIME` (0.35 s)
on a smoothstep like the dash, always after a tell `DODGE_TELL` (0.35 s) before: an orange glow on the side it
will go and an engine flare; 3 s before the next. Lane groups ease out of a moving highliner's way (`g.dodge` from
`Gates.nudge`, eased back at 15/s, added in `Lanes.member_at`; a190's proposal).
For the console's gauge: signals `shield_hit`, `shield_broke`, `shield_full`, `downed`, counters, `recharging()`.

**Other ships**: a lane ship is peaceful until hit (aim never picks it). The first hit turns its group (`_engage`):
warships into Main's hostile ships (meta "kill", "fac"), traders and freighters into fleeing victims here, each
with a shield (a ring where hit, back after `NPC_REST`). Down, a hit on the ship kills it and a hit on a towed card
burns that card (`run.traders.burn_card`). Main's hostile ships the same (`strike`: a shield as big as their hull
was, then the next hit). A lone trader calls for help `CALL_DELAY` (3 s) after its shield falls (gold rings: the
deed is seen) and once drops a card to be let go ("Take it. Let us go."). A killed trader's hand becomes a "wreck"
book (`traders.lose`, `run.act(f, "kill", seen, s)`), drawn as glowing loose cards drifting by the wreck
(`CardTow.drift`); fly through them to take them (`book_take`, as the hold allows); left `WRECK_LEAVE` behind or
after `WRECK_LIFE` (60 s) they go to the nearest port (`book_close`). Pirate bands carry a small hand
(`pirate_hand`) towed behind; killed, it drifts; escaped, it is sold at `lawless_port`.

**Seen** (`seen_at`): inside a held system (a side's or the Emperor's), another ship drawn within `SEE_REACH`
(420), or a trader's call. A seen deed turns that side's patrols within sight on you (`_answer`). An eye over
the ship you are lined up on, only while firing there would be seen. Bounty hunters (two, "kill") every
`HUNT_GAP` (90 s) of free flight while `run.bounty >= 1`. No pirate bands within 2500 of home in the first 5 days
(`Traffic.SAFE_DAYS`, `SAFE_REACH`, the coordinator's call). Touch controls unchanged. Check `tools/piracy_check.gd`
(a trader shot down, its plea and call, scooping; the shield, the grace, a band of three to downed; fails 0;
`--clip` films the robbery from the first shot to the scoop and being downed).
Numbers Claude's.

**The fight on a phone** (the coordinator's brief, 2026-12-23, after the user called the first robbery film
"complete nonsense ... just driving in a circle shooting"): `scripts/fight.gd` (`Fight`, `Lanes.piracy.fight`).
After the usual targeting of chase-camera space shooters (a locked target ring, an off-screen arrow, a target
picked in a cone ahead, aim help that leads and bends shots, a camera framing you and the target; no source
documents Freelancer's or Everspace's own HUD):

- **One target**: the hostile ship nearest the nose within 0.7 rad and 320 m, kept while it lives and is within
  480 m. A short tap on any ship drawn on screen picks it instead (`_input`, `ship_at`), a peaceful trader too, so
  you can choose to rob it. Firing on a marked lane trader hands the mark to the victim. The mark (`_Mark`, its
  own CanvasLayer): a ring round the ship as drawn (`screen_rect`: its box's corners projected), its shield as an
  arc right round the hull inside the ring (hits spark small on the shield where they land, not over the ship), an arrow at the edge of
  the play band when it is off screen. Markers' own ring is a03f647's (told to skip `fight.target`).
- **Drawn large**: hostile ships and victims in a fight are scaled at least `K` (1.5) and enough to be `MIN_PX`
  (90) across on screen as measured each frame (`screen_rect`), at most `K_MAX` (8), eased (`fight_k`, `GROW` 4/s).
  A marked lane ship not yet shot is grown the same way through its meta `fight_k`, which `Lanes` multiplies into
its size. rob_clip measures it every frame: 90 px in range, under 60 only in the 0.15 s it grows after the tap.
  Their towed cards keep their own size
  (the tow's `k`). Hit reach grows with the scale (`hit_reach`).
- **Aim help** (`aim`, `bend`): your shots lead the target within 0.8 rad and 320 m and bend toward it at up to
  1.6 rad/s. An aimed shot passes over its target's own towed cards to the hull (`Piracy.hit(..., aimed)`): in a
  chase the cards stream back between you, and the shots burned the prize. Cards burn to shots fired with no mark.
- **Raiders in turns** (`mark_for`, called by Main's `_step_pirates`): one makes a run at you (60% of its speed),
  and only it fires (`fires`: within `RUN_REACH` 170, nose within 0.7 rad, every `RUN_EVERY` 0.9 s); it breaks off
  to its side at 1.3 gaps or after 6 s, and the next sets off `HAND_ON` (1.5 s) before that or as the first nears,
  so there is no lull for the shield to refill in (it waits 3 s). The rest wait at stations 150 ahead, either side.
  `tools/band_check.gd` (a still Drifter in open space, nothing else about; bands of two and three from four
  sides): every run breaks the shield, ~10-12 s under fire (~16-18 s from the band showing at 300 m), longest lull
  2-3.4 s; fails 0. Before the hand-on, two of eight runs took 26-30 s (lulls of 4.7 s let it refill).
- **No box opens during a fight** (the coordinator, 2026-12-23: a rule for the game): `Fight.in_fight()` (a
  hostile within 480, a victim, or being robbed) is read by `Traffic.in_fight`, which `Traffic._free` (every
  hail, inspection and pirate meeting) and Main's envoy offer (`_take_news`) wait on.
- **Bands** (`Traffic._try_pirates`): two ships early, three from day 40 (`PIRATES_MAX` 3, spice convoys and
  pirate country included), and only in open space (`AMBUSH_OPEN`, 500 from any planet's or sun's surface).
- **The robbery is a chase** (`Piracy._flee`): the trader runs nearly straight ahead of you at `CHASE_K` (0.72; you close to ~60-75 m) of
your top speed, weaving `WEAVE` (0.3 rad), away from any planet or sun nearer than `OPEN_SPACE` (500). Its shield
  (`TRADER_SHIELD` 160, freighters 230) lasts ~4.7 s of
  your aimed fire on day one. When it breaks it pleads at once ("Take it. Let us go.", spoken in its side's voice
  through `Voice.say`) on a small hologram card in its house's colour that the ship projects above itself (the
  user, 2026-12-23: "They should project it above their head"): `Fight.say`, `_Plea`, the notice projector's look
  (`holo_screen.gdshader` mode 0) and a cone of light from the hull up through the target ring (mode 1, a785's
  `TalkBox.draw_cone`), in the encounter box's ornate frame (shape 2, a785's small-form settings: arch 8, notch
8, glow 8 px, words 22 in; the cone meets the glass between the scoops). Centred over the ship, slid sideways only
  as far as the screen needs (50 units in from the
  sides), the cone leaning with it; near the top of the screen it goes as high as it may and the cone shortens to 14 units;
  only then beside the ship (the side away from its towed cards first), then below. It opens as a light at the hull,
  the cone rising, the card unfolding up from its lower edge (0.55 s), and folds back the same way; for
  `PLEA_SLOW` + 0.5 s, gone at once (voice stopped) when the ship dies or leaves; never touched; it may cover
world labels (the user: "It can just cover the planets names, that's fine"); 34 units, 17 px at 360 wide. It drops a
  card, crawls for `PLEA_SLOW` (3 s), and no shot ends it for
  `PLEA_GRACE` (1 s); left alone `LET_GO` (5 s) it runs for good. Killed: fireball, flash and ring of fire, its
cards hung in a ring `RING_R` (16) round the wreck (`_ring`), drawn in toward you as you near (`DRAW_IN`), then each
  flies in an arc to the tail of your line
  (`CardTow.fly`'s `arc`) with a small flash where it leaves and where it joins; loose
  cards are drawn `CardTow.LOOSE_H` (8 m) high.
- **Patrols answer later**: a seen deed brings at most `ANSWER_MAX` (2) of that side's warships, `ANSWER_WAIT`
  (10 s) later, from out of sight ahead and to one side (`_answers_step`).
- **Being robbed is one moment** (`player_downed`, `_downing`, `_Cine`): the game holds (Main's POPUP state,
  every shot cleared), the camera eases back to frame your ship and the thief (`_Cine`, process_priority 1000);
  ONE pirate comes to the middle distance ahead, large (1.3x its fight size), and throws a line of light onto your cable (`fight.beam`);
  the cards fly one by one but all in view (0.7-1.5 s) into a line behind it; it turns and flies off (from 1.7 s);
  the box at 2.6 s. Shot down by anyone else the hand burns card by card. Nothing of the line shows from then until that box
  has closed (`CardTow.gone_line`, set at the end of `_downing`, cleared in `Piracy._process`): the cards the
  rescue gives (`RunState.downed`) showed as a faint ghost of the hand under the ship as the box opened (the
  coordinator, 2026-12-23: "it must stay gone").
- The camera (`frame()`, read by Main's `_follow_cam`; a785 told): up to 1.3x back with the target far, turned
  toward it at most 0.3 rad at 0.45 rad/s, eased in and out, never a swing.
- Film: `tools/rob_clip.gd` (fake thumbs only: a thumb on the stick steers, a tap marks, fire is held; the ship's
  place and heading are set once, at the start behind a lane trader in open space; true speed; frames every 0.5 s in
  `half/` and every 2nd frame in `all/`; the trader is picked 1000+ from tubes and destinations; filming starts
  after 2 s with the camera settled and ends 1 s after the scoop; `ROB px` the per-frame size). `--downed`: being
  robbed (two raiders, your thumb steering gently, never firing; the shield set to 35% at the first hit so the film
  is short): attack, break, last hit, the line of light, the hand taken, the box. Clips of play are made only this way (the coordinator, 2026-12-23).
Numbers Claude's.

## Derelicts and distress signals

**Derelicts and distress signals** (the user, 2026-12-23: "We should add derelicts, sparking smoking ships in space
with a random card to pick up", "Some pirates set them as traps", "And they show up on the map as distress signals"):
`scripts/derelicts.gd` (`Derelicts`, `main.lanes.piracy.wrecks`). They replace Traffic's old wrecks (`MAX_WRECKS` 0;
Main's board-or-leave box is unused). The run keeps `AT_ONCE` (5; was 4, then 8, then 6 (+17% in card_sim, over the
+10% line; the sim cannot tell 5 from 6 in its noise, about 7 points; the coordinator's final for now: 5, traps 30%,
these prizes, since a player won't take every one as the bot does, and money as a whole gets one balancing round
once stations, derelicts and the desk have been played): the coordinator wants fewer wrecks with a real chance of
something good over many with little, "the prize is the fun of it"; at most ~+10% to day-150 worth by afd3's
card_sim, else 5) slots, each one derelict after another, rolled
from the run's seed: a place in open space between two systems (`OPEN` 450 past every system's reach, `LANE_CLEAR`
320 off the lanes, `APART` 900 from each other and so off each other's traps), a card, trap or not. Heard within
`HEAR` (1900, about 11 days at a Drifter's cruise) of the ship; the first hearing in 45 s puts "Distress signal" on
the projector. **A signal can usually be reached** (the coordinator, 2026-12-23, after a03f647 found most heard
signals out of reach: heard from 3600, ~22 days, while one lasted 10-20 days): its life counts from when it is
heard (`_on_heard`), the days to fly there at cruise x `REACH_K` (1.3) + `REACH_PAD` (3), times a roll of 0.85-1.35
(the low end tight), within 10-`LIFE_CAP` (25). Unheard, a slot's derelict still falls silent on its rolled day (10-20
days) and the next takes its place. Checked over 150 days of a random walk at cruise, three seeds, 6 slots: 12, 11 and 9
heard (5 slots: fewer) (7 with 4 slots, 11-16 with 8), all reachable, lives 10-24 days, the nearest two 928 apart.
`signals()` ({id, pos, left, life}, heard and live, never
a trap flag) feeds the star chart (a03f647's beacons, a course is a point course); `nearby()` the radar. Built
within `BUILD` (1050), sized by FarSize: a dead ship of the fleet or the houses' designs, `SIZE` 46 m, every
material copied with its colour scorched and emission 0 (same programs), listing and tumbling, plates and cables
adrift. **The look is `scripts/fx/wreck_fx.gd`** (`WreckFx`; the coordinator, 2026-12-23: "sparking smoking ships",
unmistakable): smoke from two or three breaks, light not dark (dark smoke doesn't show on black space), warm by the
fire and cooling to a grey-blue rim, a trail two to three hull lengths long, one MultiMesh drawn by the galaxy's
billboard program (`wake.gdshader` mode 0, as the nebula puffs; `top_y` high so nothing fades near the camera);
a flickering fire at each break; white-orange spark showers every 0.7-1.9 s thrown clear and falling off in arcs (a
second MultiMesh), a flicker on the hull; a crackling arc between torn plates every 3.5-8 s (Fx streak plumes); a
small flash inside; glowing torn edges and flickering windows on the hull; all only within `FX_NEAR` (420). Far
off a smudge of smoke kept a few pixels across with blinks of orange. Not done: cut and burnt hulls in Blender
(torn openings, missing pieces, scorch painted in): proposed, about half a day for three hulls and ~1.5-2.5 MB of
download, no new program. A course set to a signal is cleared when it ends ("Signal lost"). One card turns beside it in
a glow (a "drift" book drawn by CardTow's loose cards; a fresh card, not from the ports' stocks: afd3's yes); flown
into it swings onto your line; a full hold leaves it there and shows "Hold full". Solid: the player is pushed off,
free ships steer round it (appended to `Solids.near`).

**Traps** (`TRAP_SHARE` 0.3, none near home before `Traffic.SAFE_DAYS`): a band of two (three after day 40) lies
dark beyond the wreck as seen from where you came; taking the card or coming within `SPRING` (140) lights them and
they attack at once, no hail and no box (a box never opens in a fight; an ambush doesn't talk). A trap burns as
well at first glance, and from afar it is the same smudge and blinks (the coordinator, 2026-12-23: a player who
looks two or three seconds can tell, one who rushes can't). Tells, always true, close up: one column of smoke, as
big and bright as a real one's but too even, puffing exactly every `WreckFx.TRAP_PUFF` (0.3 s) with every puff
alike; spark showers exactly every `TRAP_SPARKS` (1.5 s, the crackle's beat); no embers, windows, arcs, flashes
or debris; a whole, clean hull (dimmed grey, no scorch); a faint red glint at each pirate's stern. The prize is
rolled twice, the better kept. Card odds `RANK_W` (low common, J-A 2.7, 1.7, 1.0, 0.4: spices ~10%, the Ace ~0.5%).
Cost: two wrecks near, ~+0.3-2 ms a frame at 390x844 on the desktop (measured with other runs loading the machine).
Signals for sound: `spark`,
`flash`, `taken`, `sprung`. `tools/derelict_shots.gd` (stills near, middling, far, a trap beside a real one;
`--clip=take|trap`; `--time`). Look, rules and numbers Claude's.
