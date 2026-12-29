# Sirocco notes: the port: trade desk, shipyard, ships, world behind

How the port is put together now: `scripts/ui/port_ui.gd` (`PortUI`) holds the pages; `scripts/ui/trade_exchange.gd`
(`TradeExchange`) is the card trade page; `scripts/ui/trade_desk.gd` (`TradeDesk`) is the 3D desk under every page,
hooked in by `scripts/ui/desk_hook.gd` (`DeskHook`); `scripts/ui/yard_desk.gd` (`YardDesk`) is the shipyard and
ships pages; `scripts/port_view.gd` (`PortView`) holds the camera on the world. Sections named "History" at the end
are superseded. Card rules: `cards-and-goods.md`.

## The 3D trade desk

(The user, 2026-12-23: "The trade panel should be in the 3d model style of the controls. The buttons on the bottom
should be rounded like so, the trade button being in the center", then "The 3d spice gauge should go here".)
`tools/build_trade_desk.py` builds `assets/models/trade_desk.glb`, its atlas `assets/console/trade_desk_atlas.png`
and `assets/models/trade_desk.json` (outlines and places in metres). It is drawn by the console's one unshaded
shader through small orthographic views that redraw only on a change.

- **Keys**: trade in the middle, shipyard and ships either side; leave and accept at the ends of the deal line; sets
  and sort as round keys on the lip (ceramic caps on pages that don't use them, `key_bare`).
- **Money** (the user: "There should be a spinning coin here in the center under the deal value, and slightly under
  that should be your money"): the crest on the arch's rail holds the console's turning coin with the money under
  it, red while a pending deal costs more than you have.
- **The spice globe** is the console's `FuelBubble` over the trade key: a spice card dragged onto it dissolves into
  the tank; a tap opens burning.
- **Symbols** (**Now**, 2026-12-24, the user on the live build: "the buttons icons seem like you srent using the
  actual concept icons you made"; the coordinator's brief: use the picture's own artwork, don't redraw): the six
  medallions of the picture the user approved (`art/concept/desk_icons/desk_icons_v1_gemini.jpeg`, only on this PC)
  cut out whole, teal glyph, green disc and bronze frame with its four points, by `tools/cut_desk_medals.gd` into one
  atlas `assets/ui/desk_medals.png` (7 cells of 256 px: yard, trade, ships, accept, sets, sort and a blank disc
  and frame; lossy, mipmaps; ~2.4 MB of GPU memory). Drawn by `scripts/ui/desk_medal.gd` (`DeskMedal`). On the
  round keys (leave, accept, sets, sort) the medallion is the key's face, its frame on the key's bronze rim
  (`TradeDesk.medal_side`, `ROUND_RIM`, `DeskMedal.FRAME_K`); on the page keys as big as the key allows
  (`SYMBOL_K`: about 125 units, ~190 px on a 3x phone). Leave keeps its arrow (Icon "leave") on the blank one; the
  shipyard's ship key (`YardDesk._Arrow` with a symbol) is the blank one with its ship symbol. Lit, pressed and off by
  brightness only (`OFF_K` 0.62 off, 0.82 pressed). The earlier inlays drawn in code without disc and ring
  (`DeskGlyphs`, a190's, Claude's reading of the picture) are retired in `scripts/ui/retired/desk_glyphs.gd.txt` and
  `tools/retired/desk_glyph_sheet.gd.txt`. Stills: `tools/desk_medal_shots.gd` (MEDAL lines give the sizes).
- **The hook**: `DeskHook` takes the touches, lays the desk out only when something it lays from changes, and leaves
  the old tray, header and tabs built but see-through and deaf. `-- --no-desk` shows them. Layouts of no size or not
  finite are refused and laid again until a real one comes (held sideways, the port's first frames gave a tray of no
  width and the tray never came back).
- **Memory**: the views are 2x2 pictures while hidden; MSAA only for the draw, 2x where the pixel ratio is 1.75 or
  more, 4x at 1x.
- **Building**: in steps of a few ms (`build_step`, `built`), as the port is. `tools/_desk_steps.gd` times it,
  `tools/_crest_shots.gd` takes the crest's stills.

## The change of desk

(The user's yes, 2026-12-28, to the flight desk sinking away as the trade desk rises, about half a second in all; before, one was
swapped for the other in a single frame.) `scripts/ui/desk_swap.gd` (`DeskSwap`, `Hud.swap`). Numbers and method Claude's.

- **Docking** (planets and stations, every screen shape): `Hud.show_port` opens the port as before, then the flight desk sinks
  over the first 60% of `TIME` (0.5 s) and the trade desk rises over the last 76%, coming to rest. The page's own entrance runs
  from the start as it did, so the hand comes in as the desk arrives; the hand and fitted parts ride with the desk (`desk_drop`).
  The notice projector slides off the top. On the shipyard and ships pages the page fades in as the desk comes to rest.
- **Leaving** is the same backwards, inside the entrance's own 0.6 s, and `undock` comes at its end, so lift-off is no later than
  before. From the shipyard or ships page it takes 0.5 s where it was instant.
- **At a station** the port opens from `StationDock._process`, after the camera, the port and `DeskHook` have had their step: it puts the
  camera back and steps the hook itself, or one frame shows the view by the planet with the old frame. The desk stays its whole
  height down until its rise starts (`DeskSwap._place`): a station's page settles for a few frames and its deal keys peeked up.
  Web check, stepped a frame at a time by touch: `tools/rc_check/phone/route_desk.js` (`ONLY=film,taps,sounds,tow`, `O=v|h`, `ST=0|1`).
- **Presses** are swallowed while it runs (`DeskSwap._input`). Any other screen (`Hud._hide_all`) ends it with all in place.
- **Cost**: both desks are pictures already and are only moved. The sinking one is held still. The trade desk's nine small views
  are drawn over five frames while it is under the screen (`TradeDesk.spread`), and the port's skin goes on during the landing
  (`PortUI._warm`). The frame the port opens in: 26-48 ms before, 15-25 after (desktop, 390x844, vsync off; the PC was not idle).
  No new shader or material.
- **Laying out from the desk**: use `TradeDesk.home_xf()`, its place at rest, never its transform: it may be on its way.
- **Money**: the hidden desk kept the last visit's sum and counted up from it on opening; a new visit now shows the sum at once.
- Held sideways the foot used to come a second after the tray (it followed the old hidden tabs' entrance); it rises with the rest.
- `tools/desk_change.gd`: `--film`, `--time`, `--taps`, `--sounds`, `--station`, `--tab=1`.

## Shipyard and ships pages

`YardDesk` (the user's yes, 2026-12-23, through the coordinator: "so they match the 3D trade desk"; layout and look
Claude's). Behind `YardDesk.ON`; off gives the old `scripts/ui/parts_page.gd` and hull pages.

- **Shipyard**: your ship as a turning hologram over the open world, its part slots as roundels on the projector's
  ring; the parts this port sells lie in the tray as plates. A tap on one shows its line and price on the deal line
  and accept buys it; a tap on a fitted roundel, then accept, sells it. "No parts sold here" where a port sells
  none.
- **Ships**: one hull at a time (arrows or a swipe), its name on a cartouche, four gauges in the tray against yours
  (hold, shield, speed, guns), accept buys. Hulls not sold here are a dark outline with where they are sold.
- The ship reads as light in front of the world: 0.86 solid over a dark soft pool, colours pushed toward the world's
  glow (hologram shader `glow_mix`, `lit_k`, `scan_k`; their defaults leave the goods as they were). On the ships
  page every hull stands three-quarter on, fitted by its length as seen, so all are the same width on screen.
- Hull models load on a loader thread with their neighbours (a first load was ~30 ms).
- **Parts are the only upgrades** (the user, 2026-12-26, first of the ship viewer: "this screen should be fused with the
  ship parts upgrades", then "the only way to upgrade should be those parts"). The component levels are retired; what
  they gave comes as **ship parts** in the same slots as the trading parts (`Cards.PARTS` rows with "ship"; their
  numbers in DESIGN.md "Ship parts"). That reading, and every name, number and price, is Claude's.
  - **Rules**: `RunState.ship_bonus(stat)` is added in `shield_max`, `shield_regen`, `gun_damage`, `fire_interval`,
    `max_speed`, `hull_capacity` and `fuel_max`. `RunState.levels` still counts where it is not 0 (tools set it);
    `upgrade()` and `Data.UPGRADE_COSTS` stay, unused. Runs are not saved, so none carries levels over.
  - **On offer**: `ship_offers(p)` beside the trading parts (`offers`, unchanged), `all_offers` both: a shield or guns, and
    an engine, hold or tank, at every planet whatever your standing (as the levels were); one only at development 3. A
    start port sells the plain shield for the first 12 days.
  - **On the page**: pale blue symbols against the trading parts' gold; a picked one lights its place on the hull
    (`ShipViewer.anchors_of`), which turns to show it. A drag on the ship turns it. A drag along the slots moves a part
    (`RunState.move_part`; the order matters once the card-variety parts are in). A hold your cards fill can't be sold.
  - The ship key is gone. Check: `tools/yard_upgrade_check.gd`.
- Also brought back from the old pages: a side that won't sell you parts says so on the line ("Nacre won't sell you
  parts", `RunState.rep_open`), and a hull your cards would not fit in shows its hold in red instead of a price
  (accept stays dark, `can_change_hull`). Not on these pages by design: repair and the hull (gone 2026-12-23), fuel
  for gold (spice cards only), fighter restock (automatic on docking, `RunState.restock`), extra slots (set by the
  hull, `part_slots`).

## The banners

`scripts/ui/port_banner.gd` (`PortBanner`; the user, 2026-12-23: "The planet name should have banners on both sides,
one showing the rank ... the other showing the faction", then "The banners need a nice design and should extend down
from off screen"): two woven cloths hanging from past the top of the screen, what the port wants on one (a tap opens
its tip) and who holds the port on the other. Baked by `tools/bake_banners.gd` into `assets/ui/banners/`; one bent
mesh each, no shader. Stills `tools/banner_shots.gd`.

## Turned over: the planet on top, your hand near you

**Now (checked in the code 2026-12-24):** the header and tabs in it are replaced on screen by the 3D desk's foot.

**Turned over: the planet on top, your hand near you** (the user, 2026-12-23: "The planet being on the bottom for
trading seems backwards, when you click land, it should flip upside so the planet and its hand come down from the
top, which feels more natural for a card game"; it replaced their "your cargo is on top, and the planets items
below"). `TradeExchange.HOLD_TOP` false, `flip()` while upright: top to bottom the planet's name (`TOP_SAFE` 40
down; the user: "Planet name goes up top"), its cards (taken ones come down toward the line), the deal row, your hand
standing in its tray on the lip, PortUI's header as the tray's lower rim in ONE row (the sets key, money, the tank,
the sort key; the hold's count is the lip's lamps, the day is off this page; your emblem and parts small on the lip's
ends; `PortUI._header_under` moves it under the page on that page only), the tabs (88 units).

**One card size** (the user: "we should try not to change the card sizes, they should all be the same size";
`TradeExchange._fixed_card_h`): planet's cards, hand and cards going either way share one height, worked out from
the page's size only (the largest at which the planet's six, two rows overlapping `ROW_OVERLAP` 7%, and a full hold
of `HAND_MOST` 12 fit: one row at `MIN_STEP`, or two rows, the back one showing `BACK_SHOW` 0.32, where that
buys a bigger card), so no deal, port or hold size changes it; fewer cards are centred, a wide hand overlaps more.
Measured: 125 px tall at 390x638, 124 at 360x640, 168 at 390x844 (two rows past 9 cards). Cards being sold lie in
front of the planet's lower row at that size. The swap view (`SwapView`) does the same upright: one width from the
screen, the trader's cards and your hand one row each (76 px wide at 390x638, 82 at 390x844). Sideways unchanged. Cards
going out rise toward the line (set names over them); pulls up sell, down buy; the tray comes up from under the
screen in the entrance (`tray_from`), the planet's cards come down out of the planet face down and turn over.
Sideways stays hand left, planet right (Claude's pick: top and bottom leaves too little height at 844x390).

**The view rolls half round** (`PortView.FLIP`): over the last `ROLL_TIME` (1.4 s) of the landing's drop (it reads
Main's `_land`, `_land_dir`, `_land_t`; the landing is this screen's owner's since 2026-12-23), carrying the camera
all the way to the docked view, so the planet is overhead before the cards deal and nothing swings after (the
coordinator's "Best if the roll itself brings it there"); the tow fades out over the drop (card_tow); finished by
the ease in if a tap skipped it, rolled back over the ease out
with the lift-off; the pose is solved for the mirrored crest and rolled, so the planet hangs from the top with its
lower edge just over the deal row (`split_y` is the row's top); other pages `CREST_FLIP` 0.45. Stars and haze are
upside down there. Stills `card_trade_shots.gd --hands=2,7,10 --tables=3,6`. Layout numbers Claude's.

## The card trade screen

**Now (checked in the code 2026-12-24):** tray, header, tabs and the tank bubble are drawn by the 3D desk;
`SpiceBubble` shows only with the desk off and `PartsPage` only with `YardDesk` off. The want hangs on a banner.

**The card trade screen** (2026-12-23; the goods exchange above is retired in
`scripts/ui/retired/trade_exchange_goods_v2.gd.txt`): `TradeExchange` deals your hand (`RunState.hand`, 7-12 by
hull, `capacity()`) and the planet's table (at most six, rows of three under the line). Held upright the hand is
one overlapping row in a tray whose upper rim is PortUI's slim header (`set_rim(rect, row_end)`); the sets and
sort keys stand in the rim's band under money, hold and tank, beside your side's emblem (`run.side`) and the
fitted parts' roundels (lit while their step adds to the deal). Held sideways the hold is a narrow column: up to
four rows, whichever gives the biggest card, keys at the tray's top. **Pending cards lie on the other side of the
line at once** (the user, 2026-12-23,
after seeing it live: "The cards should move to other side before you click check"; the check only makes it
final): a tap or pull carries a card across, a tap or pull on a pending one sends it back, deny sends all back.
Sold cards lie in a row of their own on the planet's side just over the planet's name, each set together; the
sets' names and multipliers stand on the deal line under the value ("Run of 4 x3.2 + Pair x1.6"; sideways, a dark
plate over each set, `_Marks._draw_sets`, the layer over the holograms); the planet's cards behind are dimmed with
their models (`HoloStage.place`'s `dim`) (`_sold_order`, `_sold_rect`, at most `SOLD_SHARE` 0.4 of the side's height), the planet's cards
shrinking and drawing back `SOLD_OVER` behind it; your hand closes the gap. Bought cards lie in your hand in their
sorted place (`card_less`, `_buy_rect`), the planet's row keeping a faint dashed place (`_slot_rect`, `_Marks`).
Each tile stays a child of its own side and its place is carried across (`_lay_cross`, `_home`), so its
hologram goes with it. Pending: lit edge, a little toward the line, a 2.5 degree tilt (meta `tilt`). The hold
count on the rim counts them in (red past the hold). Accept: a pulse runs out along the line (`SEAL_TIME`), the
money counts, sold cards sink into the planet and bought ones settle where they lie. Stills
`card_trade_shots.gd --pending`, `--clip` (5 s of fake thumbs, `--fixed-fps 30`). The value builds step by step on the
line (each multiplier a chip flying in), the side a sale helps on the map shown as its emblem with a rising
chevron (`quote().sway`, no number). Only the top card of an overlap carries its hologram (a card going out
whose right neighbour stays in counts as on top). **No hologram over a card that covers it** (the user, 2026-12-24,
on an iPhone: "The planets cards models show through on top of the cards im selling"; the stage is at z 20, over
every card): each frame `_place_models` checks each model's box against every card drawn over its card (draw order
from z and tree order, `_draw_z`; sold cards over the table, overlapped hands, dragged and flying cards alike); a
covered model shrinks out in ~0.1 s and grows back when clear (`COVER_RATE`); a card over only its foot or edge
leaves it. The table's hint mark is left off where a card lies over it (`_covered_at`). Check
`tools/holo_cover_check.gd` (the user's case, a card held over the table, cards flying after the seal, a hand and table full of Ore; "COVER fails 0").
**Slots**: the stage starts with 3 holograms of each good (`COPIES`); a card keeps last frame's slot, uncovered cards
are served first, and when every copy of a good is in use one more is made on the spot (`HoloStage.add_copy`, one a
frame, ~2 ms on the desktop: an instance of the loaded model, its meshes shared, its few materials of the same
shader), kept while docked and let go on leaving (`_trim_models`). A model shrinking out under a card never takes a new
one. Before (the release check, 2026-12-24) a hand of two Ore under a table of five showed no model on one of them. Goods names come from the data (`Cards.name_of`; the
holograms from `Cards.good` of each rank, so retired goods never load). **Orders**: `DemandLetter`s by the
planet's name open a `DemandCard` (also the chart's): who asks, the set's name ("Pair of Silk"), the set as
small goods cards (blank faces with a mark or emblem where any card will do, the ones your hand holds lit in
teal), "Any <faction> port" (Corith for the throne), days left, the prize, and a key that sets course to the
nearest port that takes it (hidden when docked at one).

**Trading in flight** (`SwapView`, `scripts/ui/swap_view.gd`): a lane trader's box (`Main.meet_lane_trader`) offers
"Trade cards", which opens over the encounter box's place its cards (what it asks, `LaneTraders.offer`) above, your
hand (what it bids, `bid`; none dimmed) below and the deal row between (deny, value, accept); two cards a meeting,
lying across the line while pending as on the trade screen (`_rows`: its row is its cards and yours being sold, lit
at its end; yours is your cards and its being bought, sorted; they ease there); accept buys then sells through
`player_buy` / `player_sell`, then the trader's line.

**The whole screen is the table** (the coordinator, 2026-12-23, after cards ~35 px wide under the ship: "Do it as
the trade screen"): the game held, the world and desk dimmed, everything above the desk the table (the ship may be
covered: `top_of` is 1, nothing lifts it): the trader's bust, name and emblem at the top, its cards large below in
up to three rows (side by side while they fit, then overlapping), the deal row (deny, the value between two of the
trade screen's `_Line`s, accept), your hand in a tray sized as the trade screen's (`TradeExchange` CARD_H_MAX,
HAND_STEP, TRAY_PAD, MIN_STEP; the kit's frame at half weight and its well) with the slim ghosts of near sets. Held
sideways: the trader left, the deal upright in the middle, the tray right (up to three rows). Scaled by `Skins.zoom`
like the port (sideways the HUD's units are ~0.3 px). A tap goes to the card drawn on top under the finger (the GUI
picks by tree order). Cards measured at least 86 px wide at 390x844 and 844x390, 75 at 360x640 (`swap_check`). The
bot keeps the old choices (`SwapView.ON` false restores them). `tools/swap_check.gd` (fails 0 at 390x844, 360x640,
844x390). Polish (2026-12-23): the trader's bust, name and side's emblem over its cards; cards as large as the room
allows, overlapping past three; cards that can't go in darkened (not faded), a price you can't pay red, a dash where
it won't bid (`GoodsCard.price_text`); (the frame under the ship that came before is replaced by the table above).

**The tank on the trade screen** is `SpiceBubble` (`scripts/ui/spice_bubble.gd`, `PortUI.bubble`, in the rim's
readouts; a code-drawn stand-in for the desk's FuelBubble look): a spice card pulled from the hand onto it dissolves
into it at once (`TradeExchange._dissolve`, `run.consume_spice`; not part of the pending deal, whose cards keep
their places), and it swells with the would-be level while one is held. No fill key, no repair or hull rows (shields
only: the ship viewer's marker and the ships page's row are the shield).

**The hand in flight** (`HandView`, `scripts/ui/hand_view.gd`, `Hud.hand_view`; the user: "To see your hand you
should tap on it following you"): a tap on the towed line (`CardTow.card_at`, not on the Leave plate, not while the
fuel bubble's pick is open) sweeps the cards up from their places into a large overlapping row over the desk (two
rows past 6 upright) in 0.3 s, the world dimmed and held (Main's POPUP state; the line fades by `hide_line`); a tap
raises a card large, the sort and sets keys order or group them (sets named by `Cards.partition` at base values), a
card pulled onto the desk's FuelBubble burns into the tank (`drank`, `preview`, `shake`: af50922's hooks); a tap
outside sweeps them back. Prices shown are what you paid (else the base value); no selling. All touches are
hit-tested in its own `_input`. One soft pulse runs down the line the first time you carry cards (settings
hand/hinted). `tools/hand_view_check.gd` (fails 0 at 390x844, 360x640, 844x390; `--clip`). Layout and numbers
Claude's.

**Fines**: by the planet's name a key per fine due (`_refresh_fines`): this port's side's while you are wanted by it
(`run.wanted_by[f]` 1+, its table shut to you), and a bounty (`run.bounty` 1+) at any port; a red seal with the
side's emblem (a hunter's sight for a bounty) and the sum (`run.fine`), a tap lights it, a second pays
(`run.pay_fine`), shaking when short.

**Parts page** (`PartsPage`, tab 1): your slots
(sell "+n" in green, two taps), then the port's offers (the price from `run.part_price`, red when short; dim with
no free slot), or "won't sell you parts" when its faction dislikes you; rows grow to fill the page (128-176) and
leave a gap where PortUI's leave key stands (on tabs 1 and 2 at the deny key's place upright, above the tabs
sideways). Check: `tools/card_trade_shots.gd` (`--hands=7,12`, `--time`, `--build`, `--touch` a fake-finger
run over every control, "TOUCH fails 0" at 390x844, 360x640 and 844x390 on 2026-12-23; frame time with 12 cards
sideways mean 7.1 ms, worst 12 ms on the desktop). Layout, words and numbers Claude's.

## Selling into the planet's cards shows as you go

(The user, 2026-12-23: "When you sell it should combo with whats on the planet no?"; the rule itself is in
`cards-and-goods.md`.) A thin gold rim marks each of your cards that would join cards on the table; pressing one
lights the table cards it would join. In the deal each set (yours and the planet's) is lit as one group in teal,
violet or coral, or gold for a wanted set, its name plate in the same colour. A bought card leaves its group at
once; when the deal is sealed the joined table cards flash and join nothing more. The joins (`RunState.sell_joins`)
are worked out a few cards a frame, because each is a whole quote. `tools/_combo_shots.gd` checks it with fake
fingers upright, sideways and at a station.

## Strong sets one card short

**Strong sets one card short** (the coordinator, 2026-12-23: planner bots make two or three big hands a run without
any rule change, so the player should see them coming): `NearSets` (`scripts/ui/near_sets.gd`) finds the hand's
draws one card short of four of a kind (from three), a full house (from two pair), a run of five (from four; one
faction across them: a straight flush), a flush of five (from four) and the four spices (from three), priced by
`Cards.meld` at base values with the fitted parts; the best two by multiplier. The missing card shows as a ghost
(`NearSets.Ghost`: the dark card inside a dashed edge, its rank or both ranks, the faction's emblem where it
matters, the multiplier, all in the left half an overlapped row shows) beside its fellows: in the flight hand's sets
view as a group of its own named in gold (the rows part between sets), quietly in the plain view after the last of
its fellows (a tap on a ghost does nothing); in the trade tray and the swap view's tray only its slim part (the
coordinator: the dark panels made the row murky): a dashed slot `GHOST_SHOW` (0.4) of a card wide before the next
card, the rank and multiplier on a small dark plate, no card body (`Ghost.slim`). A planet's card or a trader's card
that would complete one gets a small gold glint at its top-left corner (`NearSets.Glint`; the teal diamond stays the
mark of any set). Checks `tools/near_sets_check.gd` (the finder, "NEAR fails 0") and `tools/near_sets_shots.gd`
(stills and fake fingers in the tray, the flight hand and the swap view). Which draws, looks and numbers Claude's.

## The entrance and the payoff

**Now (checked in the code 2026-12-24):** the beat with the ship and its doors is off with the hold scene.

**The entrance** (the coordinator's brief, 2026-12-23, after the user's "when you land we need to have the shop ui
animate in slickly with effects"): `TradeExchange.enter()` plays when the port opens on the trade page, over
`ENTER_TIME` (1.2 s, the one number for its speed: every beat is a share of it). Beats: the ship glides in and its
doors open (PortUI, 0-0.45, only while the HoldView scene is on); the deal line draws out from the middle with a
glint on each tip (0.15-0.45); deny and accept lock in at its ends with an overshoot (0.42-0.58); the name fades
up (0.4-0.6); the cargo cards slide out of the hold into their places (from 0.3, 0.04 apart); the shop's cards rise
from the planet 60 ms apart (from 0.45), turning to face with an overshoot, rising face down and turning over
(`GoodsCard.flip`, the card back; not on a quick tab return; no hologram while the back shows), the engraving lit as
they come, dust in
the world's colour, the model flickering in (`_holo_k`); the tabs rise last (PortUI, 0.8-1). A tap or drag during
it ends it at once and counts as the press it is (`_input` calls `finish()` before the GUI picks the control).
Launch on the trade page plays it backwards over `LEAVE_TIME` (0.6 s) and then undocks; coming back from another
tab plays it in `ENTER_TAB` (0.25 s). The deal's payoff (`approve`): each traded card flies over the line
(`CROSS_TIME` 0.45 s, a copy carrying its model; the card it lands on waits faded), sparks where it crosses, and
the value on the line counts to nothing; with the HoldView scene on, the money on its strip counts from before to
after (`paid`). Only movement, scale, fade and the baked glow sprite (`assets/fx/glow.png`, added, on one
`_Fx` Control): no shader, no full-screen effect, no layout work (cards move from their `home`, set by `_lay`).
`cue(what)` marks each beat for sound (doors, line, lock, name, card, berth, tabs, leave, cross, land).
`tools/entrance_shots.gd`: stills frozen part way (default), `--time` (worst frame through entrance, deal, tab and
leave at 60, 30 and uncapped: 2026-12-23 at 390x844 on the desktop, 60 fps one 34 ms frame at the start, else
17 ms; 30 fps at most 35.5 ms; uncapped at most 7.5 ms entrance, 8.3 deal, 13.3 leave with the lift-off), `--clip`
(frames of a landing, a deal and leaving; run with `--fixed-fps 30`). Beats and numbers Claude's.

## The port shows the world it is on

**Now (checked in the code 2026-12-24):** held upright the planet hangs from the top (`PortView.FLIP`), so its edge
stands over the deal row, not under it.

**Decision: the port shows the world it is on** (same ask): the port's opaque backdrop tile is gone (`PortUI._bg`
keeps taking the taps, drawn only with `--ui-v1`) and `scripts/port_view.gd` (`PortView`, a child of PortUI) sets
the camera while docked: over the docked spot moved round to within `SUN_NEAR` (35 degrees) of the sun-facing
point, looking along the horizon with the sun to one side. The pose is solved from the screen's shape and field of
view (`PortView.solve`), not tuned per world: the planet's angular size is chosen so its edge drops `EDGE_DROP`
(0.15 of the height; 0.2 held sideways) from the crest to the screen's sides, as the user drew, and the tilt so the
crest sits just under the trade screen's deal row (`TradeExchange.split_y`, the row's foot, so the planet's name
stands on the planet; 0.57 on other pages), so every
planet size, moons, gas giants and stations come out alike. Eased in from wherever docking left the camera (the
landing's end) over 1.6 s and, after undocking, out over 1.2 s into what the chase camera wants each frame while the
lift-off plays; skipped while the title glides into the port. It runs after Main (`process_priority` 1000) and only
writes the camera (and hides the docked ship, which stood over the page, until undocking, and the docked world's
satellites and stations, `_clear_sky`: one drifted through the cargo on Earth): the hook agreed with the landing's
owner, no change to main.gd. Undocking snaps the chase camera; when that comes after PortView ran in a frame, a
`frame_pre_draw` hook puts the docked view back for that frame. `--ease` (with `--land`) logs the drawn camera's
move and turn per frame through the landing and ease in, and the lift-off and ease out, flagging any frame over 3x
its neighbours: none at Zahra and Glacis (2026-12-23; largest steps 2.3 m / 1.3 degrees in, 3.5 m / 4.6 degrees out
while the lift-off climbs). Measured (390x844, desktop, vsync off): docked 3.4-3.7 ms a frame, GPU
0.72-0.76 ms, against 3.1 ms / GPU 0.76 with the old opaque port (the 3D scene drew under it before too; no traffic
runs while docked). `tools/port_view_shots.gd` (`--at=Zahra,Kesh --tab=2 --land --ease --bare --time --list`) takes the
stills. Numbers Claude's.

## The port screen is built over frames on the approach

**Decision: the port screen is built over frames on the approach** (the coordinator, 2026-12-23, option 1 of three;
method and numbers Claude's; the full record is in `PortUI`'s header over `build_step`). A shell (the tap-catching
backdrop, body, frame and PortView) is always there; the pages come in pieces, each a few ms on the desktop
(`PortUI.build_step(usec)`, `built()`, `free_pages()`), and TradeExchange, TradeDesk and HoloStage step themselves
(`build_step` / `goods_step`, their owners' code). `PortUI._warm` starts them `WARM_SECS` (6 s) out from any port at
the speed flown (at least `WARM_NEAR` 260 from its surface), at the title, on a dry tank or Piracy's `downed` (their
boxes give the time), and while landing or docking at a station; `open()` finishes what is left at once. Freed only
`FREE_FAR` (1200) from every port for `FREE_WAIT` (8 s), so a planet and its station never rebuild. Anything that
reads the pages must check `built()` (or `_exchange != null`) while flying. Measured in flight at 390x844 on the
desktop: the pages are +4.7 MB of Godot's count, +3.6 MB of textures and ~570 nodes while hidden, all given back
when freed; the whole build ~50-60 ms over ~14 frames (most pieces under 4 ms; the goods' palette and models are
read on a loader thread; left: one exchange phase ~20 ms in the tree, the desk's first upload ~11-27 ms); docking
with nothing built ~90-155 ms. The retired stall's bays and holograms and the old
yard's rows are no longer built (`scripts/ui/retired/port_ui_retired.gd.txt`). `-- --port-now` builds it at start.

## History: the hold over the cargo (off)

**The ship and hold over the cargo** (`HoldView` v2, the hold agent's) is OFF since the user, 2026-12-23:
"Havjng your ship up here doesnt make sense after you land" (`PortUI.HOLD_SCENE` false: the plain header is back, the
cards float above the line, no rail or clamps, HoldView is never made; the money on the header shows what you have
while a deal is pending and counts to the new sum after accept). When it was on: on the trade page held upright, the header's frame and
readout rows hide (its strip reads money, hold and tank; the fill key stays), `layout(area)` gets the header and
the cargo half (everything above the deal line), the cargo cards hang in its `card_rect()` at its card height
(`TradeExchange.set_bay`; past the row's width they scroll as before), and each frame
`set_hangers(TradeExchange.hanger_xs())` puts a clamp over each card shown. Its doors open with the entrance
(`set_open`), and the money on its strip counts after a deal.

**Retired (the user, 2026-12-23, crossing out the ship and strip on the stills: "Havjng your ship up here doesn't
make sense after you land")**: you have landed, so your ship can't hang in the sky over the port. Kept on disk,
not to be shown: `scripts/ui/hold_view.gd` (v2 plus an unfinished polish pass: the ship lit as on the ships page
with the scene's ambient skipped, a bay fitted into the flank with doors folding out, crates, a light cone, a
bronze rail on two arms spanning the hand, a smaller idle engine glow, a slow drift), `tools/build_hold.py`,
`assets/models/hold/hold.glb`, `art/hold/hold.blend`, `tools/hold_shots.gd`. `PortUI.HOLD_SCENE = false` turns
it off (the port's owner's switch). v1 (a bay box over a hidden hull) was rejected before it.

## History: the bazaar and the goods holograms

**Now (checked in the code 2026-12-24):** the stall of bays, the buy and sell dock, the four upgrade rows, repair
and the hull list are gone; the skins, the zoom rule and the holograms (`HoloStage`, `shaders/hologram.gdshader`)
are in use.

**Decision: the trade screens are a local bazaar with goods holograms** (the user, 2026-12-21: "The trading ui needs
a lot of work", "you cant scroll the ships menu", picked a bazaar look that "needs to reflect the local to some
degree", "shouldnt use that exact layout just the vibe" of `art/concept/ui/01_bazaar_skins.png`, then "little 3d
models that are colored holograms", "the holograms should be full color"). `scripts/ui/port_ui.gd`: a header plate
(planet, day, money, the hold as one bar coloured by good), one page per job, then tabs (shown shipyard, trade,
ships: trade in the centre, the user's drawing; still tab 0 trade)
and launch along the bottom (the user, 2026-12-23: "the different shop buttons should go on the bottom"; held
sideways they stay at the foot of the right column). On the trade page the name row is hidden (the name stands on
the planet) and money and hold preview the pending deal, red when short (`PortUI._refresh_header`). Market: a stall
of bays (2 across, 4 held sideways), each with its good's buy (up) and sell (down) price and
how many you hold; tap a bay to pick, then the dock's big sell/buy buttons trade one, faster while held (0.4 s,
then quicker repeats). Shipyard: four upgrade rows, repair only when hurt. Ships: one hull at a time, solid and
turning, stepped by arrows or a sideways drag on its view (one hull per drag), stats against yours (tick = your
ship); hulls not `Data.for_sale` are hidden unless you fly one. Held sideways: page left, header/dock/tabs right,
and the whole port scaled so a UI unit is at least 0.5 px (`Skins.zoom`; the 720x1280 base made it 0.3 px, 9 px
text). Widgets are built once and updated in place (`refresh`; `rebuild` kept as its old name for callers).

**Skins** (`scripts/ui/skins.gd`): a Theme per skin from baked pictures in `assets/ui/skins/<skin>/` (9-patch frame,
bay, plain/buy/sell plates, tiling pattern, valance; `tools/bake_ui.gd`, then `--import`) and a small palette;
three skins: desert (carved wood, gold, carpet, cloth awning), glass (silver, teal glass, caustics), iron (black
steel, rivets, hazard orange). Which a market wears: `Skins.SYSTEM_SKIN` by system name (Vael, Nacre, Astrel, Rhime
glass; Karst, Rusk, Sable, Lirr iron; the rest desert: Claude's first mapping from the house colours, to redo when the
houses get their own skins). The encounter card (`popup_ui.gd`) wears the last market's skin; paying shows a minus
on a sell plate, fighting a red plate. Font: Rajdhani Bold (OFL, `assets/fonts/`), 34 units by default, nothing
under 32 (17 px on a 390-wide phone); taps at least 96 units (52 px). **Goods holograms**: low-poly full-colour models
(`tools/build_goods.py`, Blender: `assets/models/goods/<good>.glb` by lower-case good name, a crate for any good
without one; colours painted into ONE shared palette texture, `goods_palette.png`; `.blend` in `art/goods/`),
drawn by ONE shader, `shaders/hologram.gdshader` (the model's colours a little see-through, scanlines, flicker, a
rising sweep, an edge glow; modes for the projector disc and beam in the skin's glow colour); optional per good,
both in `HoloStage` by model name: `RIM` a warm rim light on the parts the glb marks in its colour attribute
(`build_goods.py` RIM; the shader's `rim_k`, 0 off) and `SWING` a to-and-fro swing about the front instead of
turning round (Labor's miner: a silhouette, read in profile, 35 degrees either way), all in ONE
SubViewport over the stall (`scripts/ui/holo_stage.gd`, `HoloStage`; an orthographic camera, each hologram placed
over its bay's spot every frame). The ships page uses a second HoloStage with the hull solid and lit. Why: the
user's asks; one view and one shader program keep a phone to one extra pass and one compile. Alternatives: a
viewport per good (what the old hull list did, seven passes), painted 2D icons (the brief before holograms).
Layout, skins, art, numbers and the mapping are Claude's picks.

## History: the goods exchange

**Now (checked in the code 2026-12-24):** replaced by the card trade screen above, which kept the deal row and
"never half finishes". `_build_tile`, `_lift`, `AMOUNT_KEY` and `SCROLL_START` are only in `scripts/ui/retired/`.
The hold is no longer on top.

**The market page is an exchange** (the user, 2026-12-22: "one side shows the items in your cargo hold and the other
shows the shops items and you can drag back and forth and then approve the exchange"): `scripts/ui/trade_exchange.gd`
(`TradeExchange`, `PortUI._exchange`). **Hold above, shop below** (the user, 2026-12-22: "Can we have the divide of
cargo / shop be horizontal instead", then "your cargo is on top, and the planets items below, as they should be on
top of the planet begind th ui"; `HOLD_TOP` swaps them). Since 2026-12-23 (the user): no wells round the halves
("the item cards shouldnt even have the containing box, the item cards should just be on top of the planet"), the
cards float over sky and planet; tall 3:5 cards ("space tarot cards": each card a `GoodsCard`, below, the model
standing at its `model_spot`; all card set-up is in `_build_tile` / `_lit`); the deal row on the line ("The accept and deny buttons should go
here, and then the deal value in the middle"): deny, the value (+ green earns, - red costs), accept; the totals bar
under the page is gone, its facts in the header's preview; the planet's name on the crest just under the row ("The
planet name should also be at the top of the planet just below the dividing line"). Page, top to bottom: header,
cargo (one row of cards, scrolling sideways past three with the next one peeking), deal row (`STRIP_H`; its
line broken either side of the value, which is large), the amount row (`AMOUNT_KEY`), name (`NAME_H`), the shop (two
rows of three, one larger row for three or fewer, a short row centred under the full one; `_share`, `_lay`), a
gap, the tabs. A
tap moves one across; an up or down pull carries it (down sells, up buys), a sideways pull scrolls (`DRAG_START` /
`SCROLL_START`; the ScrollContainer's own drag is off, so one rule decides for touch and mouse); a drop counts
anywhere past the line. While carried the whole card rides above the finger with its model in it (`_lift`, a second
GoodsCard under the models, kept on the page), the one at home waits faded, the line glows and the cards of the half
it would land in brighten. The good last moved gets its picture, - count + and all in the amount row under the deal
row (its room kept while nothing is pending, so nothing jumps; it covers no card). Plus, a tap or drop and all stop
where neither money nor space allows another, counting what the deal sells (`_fits`); a deal forced past that
still shows short and accept refuses. Held sideways the halves stand side
by side, hold left, the deal row upright between them, and the axes swap. The row layout before is retired in
`scripts/ui/retired/trade_exchange_rows_v1.gd.txt`. `quote()` and `approve()` are `RunState.quote_deal` / `trade_deal` (the rules
live in RunState, apart from the screen, in case trading becomes a card game), which walk sales then buys in its
own order, so the sum shown is the trade and splitting changes nothing; accept checks the totals first, so it never
half finishes. Opening the port (`open`) drops what is pending. The old stall (bays and the buy/sell dock) is
retired: still built, never shown. `tools/trade_shots.gd`: stills (nothing pending, costs, earns, can't afford, mid
drag, full hold) plus a fake-touch run (buy, sell, mixed, drag back, the amount keys, deny and accept, a drag ending
on launch, the shelves, a full hold, scroll, short of money, split vs whole, each spice grade). The amount control,
rules and look are Claude's picks.
