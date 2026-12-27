# Sirocco notes: cards, goods, spice, prices

The rules and the tuned numbers are in DESIGN.md "Card trading" (where two bullets there disagree, the code is right). Code:
`scripts/cards.gd` (what a card is, sets, parts), `scripts/run_state.gd` (`RunState`: tables, prices, deals, fuel,
demands, territory, reputation, shield), `scripts/lane_traders.gd`. The bots that measure balance:
`tools/card_sim.gd`.

## Sold cards combo with the planet's cards

(The user, 2026-12-23: "When you sell it should combo with whats on the planet no?"; the details are Claude's.) Sold
cards form sets with the port's free table cards, like the shared cards in Hold'em. A set has at least one of your
cards and at most five cards; each table card joins one set at most; the best packing is found exactly
(`Cards.partition`). Only your cards are paid, at your share of the set's bonus: 1 + (multiplier - 1) x yours / all
(`Cards.TABLE_POW` 1). A table card that helped is used until the port lays a fresh table (`RunState.table_used`); a
card being bought joins nothing. Lane traders combo the same way and use nothing up. `tools/combo_check.gd` tests
the rules (fails 0). Measurements: DESIGN.md "Sets".

## Special parts, treated cards, ports with a rule, scoring card by card (2026-12-26)

The user: "We need go add more interactive variety to the card game aspect like balatro"; offered five ways (A special
parts, B treated cards, C one-use tools, D sets that level up, E planets with rules) they said "Lets do A B and E". C and
D were not picked: not built. Offered with any of them, and so built: a sale scores card by card. Every name, number,
symbol and rule below is Claude's. `tools/variety_check.gd` checks the rules, `tools/variety_shots.gd` the screens.

- **Special parts** (`Cards.PARTS`, the block marked "new"; amounts `RunState.part_amount`): the Long Ledger and Hungry
  Furnace grow (a run sold, a spice burned), the Clean Streak grows by sales without a single and falls to nothing at one
  (`RunState.grown`, steps and most in `Cards.GROW`; gone when the part is sold), Third Key (exactly three of yours in the
  deal), Cold Vault (cards kept), Finisher (treated cards in the set), Low Ballast (2 to 5 pay x3), Gap Bridge (a run may
  miss one rank), Shill (no sharing with the planet's cards), Relay (does what the part to its right does).
- **Slots count left to right.** `Cards.meld` walks `mods.line` in slot order, so a part that adds belongs left of one that
  multiplies. `RunState.fit_part` puts a new adding part there by itself; `RunState.move_part(from, to)` moves one (a drag along the shipyard's slots). A relay copies only parts with a step of their own (`Cards.COPIED`); beside any
  other part, ship parts included, or beside nothing, it does nothing. The trade page shows the fitted parts either side
  of the money, sideways in a row over the desk (`TradeExchange._Fitted`): with the 3D desk on, the lip they used to stand on is covered.
- **Decision: a treatment is part of the card's id** (Claude's pick). id = kind (0-52) + 64 x treatment. Why: every hand,
  table, back room, tow, trader's hand and book of loose cards is a plain list of ids, so all of them carry a treatment
  with no change. Card games usually give each card an object with its own fields, or pack fields into one number; objects
  would have meant changing every list and comparison in the game. The cost: never read an id with `% 13` or `/ 13`, only
  through `Cards.rank`, `suit`, `plain`, `treat`, `is_suit`. Runs are not saved, so no old save is affected.
- **Treated cards**: Gilded pays x1.5; Wild counts as any house (`Cards.is_suit`, `one_suit_of`); Volatile pays x3 but one
  in four burns when sold: it pays nothing and is destroyed, its set stands for the others. The quote shows the full sum;
  `RunState.last_deal` says what burned. Nothing can be bought with money a volatile card might not bring. They come from
  the deck as dealt (3% at planets, 15% at stations, `TREAT_PORT`, `TREAT_STATION`), and a met order treats the dearest
  plain card left in your hand (gilded; wild from Vael and Karst). They cost more to buy (`TREAT_COST`).
- **Looks** (Claude's; the user was shown the gilded one): a finish over the approved card (`GoodsCard.treat`), each with a
  shape of its own so none leans on colour: Gilded slanting bands of leaf, a burnished rim and a gold numeral; Wild a
  harlequin of lozenges in the four houses' colours and all four emblems where the one stood; Volatile the card cracked
  through with embers, its rim in teeth. No new material. The towed cards' shader (`tow_card.gdshader`) draws the same
  from the treatment in its instance data (rank + 16 x treatment): keep the two in step. An order card shows the finish of
  your card that fills a place. A set hint's ghost stands for a card you do not have, so it has none; a wild card in the
  hand counts toward every house's flush there.
- **Ports with a rule** (`Cards.RULES`, `RunState.port_rules`, fixed by the run's seed): one of the two ports in each
  unclaimed system, 11 of 53, so never a start, a seat, the Emperor's or the first port, and a plain port is always next
  door. Each bars something and pays more for the rest. "One card" takes one card until a fresh table, at x5 but
  never lifted past 2,000 (`Cards.ONE_MOST`; uncapped a Cerule paid 7,170) nor under its own worth. Lane traders
  ignore the rules. Shown (`RuleMark`) on the chart's card, at the head of the lore page, and by the name on the trade page,
  where it is said in words once on arrival and at a tap.
- **Scoring** (`TradeExchange._start_build`): each card jumps and adds its worth, each part its step, the multiplier climbs
  beside the number, then the total lands. Quicker each time at one port and for long sums; a touch skips it.
- **Measured with ship parts in** (2026-12-26, same 120 runs, day 20 / 40 / 85 / 150): 6,734 / 8,264 / 12,123 / 18,738;
  without the three additions 6,352 / 8,354 / 12,546 / 19,459. **The older day-20 figures (4,580 and before) were too low by
  the bot's own waste**: it bought all four hold levels (8,100 gold) though only the first added a card. The rules before
  with the one useful level (`--ship_slot=0 --fit=level`) give 6,361 / 8,101 / 11,925 / 19,082, with all four
  (`--fit=levels`) 4,603 / 5,216 / 9,315 / 15,387. So ship parts and the extra slot lift day 20 by 6%: slot alone 6,834, Deep
  Hold alone 6,765, neither 6,547. Nothing was repriced for it. The four seats' gold (`START_ADJ`) was tuned again
  without the waste (day 20, 100 runs each, in the Drifter / in the seat's house ship): Zahra 5,976 / 5,654 to 5,891 / 5,850,
  Nefta 5,327 / 4,734 to 5,672 / 5,387, Siwa 5,775 / 5,855 to 5,691 / 5,891, Corvel 5,161 / 5,138 to 5,514 / 5,497. The other
  eight start worlds, no longer offered, keep their old gold.
- **Measured before that** (`card_sim`, captain, 12 starts x 10 runs, day 20 / 40 / 85 / 150): without the three 4,580 / 5,605 /
  9,774 / 16,013; with them 4,569 / 5,667 / 9,594 / 17,175; with one part slot fewer 4,569 / 5,672 / 10,329 / 16,898
  (without the three 4,571 / 5,622 / 9,906 / 16,167). Alone: parts 13,102 at day 150, treated cards 17,167, rules 16,641;
  the spread between runs is about that wide. (Cold Vault was +0.1 a card then.) What a build adds to the same 60 hands
  (`variety_check.gd` POWER lines): Broker x1.13, the best five old parts x1.34, a grown Ledger with Streak and Third Key
  x1.5, five of the new together x1.84. The bot buys the dearest part and does not play toward one, so a player who does
  will do better than it.

## Goods cards are space tarot cards

**Now (checked in the code 2026-12-24):** the emblems, colours and frames were changed after this was written: see
the next section. The trade screen's tiles are built another way now (`_build_tile` is retired).

**Decision: goods cards are space tarot cards** (the user, 2026-12-22: "The item cards need to look more like
space tarot cards"; approved 2026-12-23: "The cards looks great", so the style is locked: change it only on their
word). `scripts/ui/goods_card.gd` (`GoodsCard`, a Control, 3:5) draws a card from ONE baked atlas,
`assets/ui/cards/cards.png` (1024x1176, imported as an Image, mipmapped in code; ~4.5 MB GPU): the dark card, an
engraved frame in white tinted by the world's metal (`metal`: gold desert, pale blue glass, steel iron), its
blurred glow when lit, and one engraved scene per good in the arch window (sun and rising grains by spice grade,
moon over waves, copper sun and veined mountain, threads to a star, cogs in an orbit, a prism's rays, the eye over
an altar; a constellation for any other good). Text is drawn live (name with grade lozenges, price, a count badge
top left, the deal's +n/-n in teal top right). States: NORMAL, PENDING (lit), DRAGGED (bigger, tilted), SHORT
(dimmed). The good's hologram stands in the window where `GoodsCard.model_spot(g)` says: fitted by the model's
own size (read from its glb) to at most half the window high and 0.8 of it across, foot near the floor, so tall
models stand lower and the scene's crown (eye, sun, star) stays seen. Each scene keeps its emblem in the top
third for that reason. Bake: `tools/bake_cards.gd` (needs a window), then `--import`; sheet: `tools/card_sheet.gd`
(all nine, true phone size, states, metals; `art/cards/card_sheet_v2.png`). Hook-up into the trade screen is
the trade screen's owner's (`TradeExchange._build_tile` / `_lit`). Art, scenes and numbers are Claude's picks.

**As a playing deck** (the user, 2026-12-23: "the spice should be like, a fave card you know? A 2 is a low value
common commodity, higher are rarer like gold or relics", then "The suit should instead be the faction, maybe lets
make only 4 factions", the four approved): `deal(suit, rank)`; each rank is a good (`RANK_GOODS`, the same order as
`Cards.RANK_GOOD`: 2 Water, 3 Labor, 4 Salt, 5 Ore, 6 Glass, 7 Silk, 8 Organics, 9 Xenon, 10 Relics, J Ochre, Q
Amaranth, K Cerule, A Solferine; the joker is Contraband; "Get rid of grain", the user, 2026-12-23: Labor, a miner's
silhouette, took the 3 and Grain's atlas slot, `Data.GOODS` row 10, at the 3's old price, Salt the 4 at the 4's, so
values by rank are unchanged; Grain's model is in `art/goods/retired_deck_v1/`, its icon `assets/ui/goods/grain.png`
unused, its scene in the baker unbaked), the suit a house (`GoodsCard.SUITS`: Ossuren, Vael, Karst, Nacre; THE one
table of name, frame metal and jewel accent, with the emblems in `bake_cards.gd` `_emblem` by the same index), so a
flush is one colour. Rank and emblem sit in the left 30% (what a fanned hand shows). Frames step up: plain 2-9,
inner border and beads at 10, courts with a pointed canopy, pillars and a crown over the top edge (J spire, Q
crescent, K five points, A halo), the Ace rays and fans.

**The final deck** (the user, 2026-12-23, relayed: "The new space should replace relic as a face card", "Replace
parts with salt", "Instead of medicine it should be organics, and instead of gold it should be xenon or some other
more fun exoctic element"): Relics drops to the 10 (its frame and crown follow the rank), Carmine (Karst's spice) is
the Ace, Parts, Medicine and Gold are retired. New scenes (`_organics`: a seed opening into roots and spirals under
a ringed moon, cells like a star chart; `_xenon`: an atom as a solar system, discharge between two coils, lilac kept
off Azure's teal; `_carmine`: a crowned black sun in a crimson corona over a rising storm of grains) took the atlas
slots of Parts, Medicine and Gold (their scene functions stay in the baker, unbaked). New goods v3 models in those
goods' palette cells (6, 12, 13): a sealed growth vessel (green liquid, pale pods and tendrils, a glowing polyp), a
xenon tube in a dark cradle with copper coils (`vein_mat`: only branching filaments glow), blood-red near-black
crystals hovering in an obsidian reliquary under a gold halo (their light baked on the posts, `LIGHTS`). The old
parts, medicine and gold glbs and the palette as it was are in `art/goods/retired_deck_v1/` (the old glbs would show
wrong colours against the new palette). Scenes, models and colours Claude's. Sheet `card_sheet.gd --final`
(`art/cards/deck_final_v1.png`: the thirteen in Nacre, the four spices large in Karst, 10 to Ace in Vael, Carmine
and Xenon in every house). Atlas 1024x1176. Sheet `tools/card_sheet.gd --deck` (`art/cards/deck_sheet_v2.png`).
Mapping, looks and numbers Claude's.

**Corner niches** (the user, 2026-12-23: "The suit needs to be in the top right and fit the tarot aesthetic", "the
card design needs to integrate the number and suit seemlessly not just placed on top"): two tall niches are built
into the frame's top corners (`NICHE_L` / `NICHE_R`; the frame's lines are erased inside them, `_erase`, the arch
springs from their inner sides, the window's posts stand on their pointed feet, courts' crowns are tied to them by a
beaded line). Left: the rank alone, an engraved numeral (Cinzel, OFL, `art/fonts/`, used only by the baker;
`numeral_rect`) centred where the right roundel is, over the same pendant as the right.

**One emblem per card** (the user, 2026-12-23: "Why do they have the suit twice"): the small bold emblem
(`emblem_small_rect`) shows only on a card set `covered` (under another card, its right side hidden), fading in
(`covered_k`, 0.18 s) on the left pendant on a bed of the dark card; the trade screen sets it on every card of an
overlapped row but the last or raised one. Right: the engraved faction emblem (`emblem_rect`, in colour) in a
roundel over a pendant. The scene never shows behind them (the dark card is drawn again over them).

**House colours** (the user, 2026-12-23: "The blue should be deeper, and the pink more purple, the red more
maroon"): Ossuren old gold, Vael sapphire with silver, Karst maroon on black steel with an ember accent, Nacre
amethyst with pearl. Coloured foil with a lit edge: each `SUITS` row has `deep` (the wash over ground and plate,
`tint` at its strength, the emblems' bodies) and `metal`, a lighter tone of the same hue for lines, numerals and
name; glow only when pending or dragged. Parted by lightness too (metal brightness Ossuren 0.77, Nacre 0.76, Vael
0.48, Karst 0.4); checked in greyscale and simulated deutan/protan (`art/cards/suits_cvd_v2.png`): maroon goes dark
olive against the lilac, sapphire stays saturated against pale lilac, and the emblems' shapes carry the rest. Sheet
`card_sheet.gd --suits` (`art/cards/suits_sheet_v2.png`). Trade cards show the count in the left niche and the
deal's +n in the right. Sheets `card_sheet.gd --tarot`, `--big`, `--flush`.

## Card look 2, faction logos and crests

- **Look 2** is the cards' one look (the user's pick, 2026-12-23): ivory numerals and names, frames in aged gold
  (court cards brighter), the house's colour fading to near black in the middle and deep in the corner niches. Towed
  cards (`shaders/tow_card.gdshader`), the sets list, ghosts and demand cards follow it: keep them in step.
- **Logos**: traced by `tools/bake_logos.gd` from the sheet the user approved (`art/logos/logos_v1_sheet.jpeg`) into
  `assets/ui/logos/logos.png`. Two forms: the **crest** (the whole tile, from 48 px up: `GoodsCard.crest_rect`) and
  the **figure** (without its frame, for smaller: `GoodsCard.figure_rect`); `GoodsCard.draw_logo` draws either,
  `LOGO_EMPEROR` is the Emperor's. The figures are also written into the cards atlas's emblem slots and
  `assets/ui/cards/throne.png`, so older small marks follow. Vael's figure is drawn by `tools/logo_art.gd`.
- Banners, the reputation screen's big marks and the stations' crest slabs use the crests. The emblems and banners
  before are in `art/cards/retired_emblems_v1/`. `tools/bake_throne.gd` is retired.

## The four spices, the card back and the logo, the Emperor's emblem

**Now (checked in the code 2026-12-24):** the Emperor's emblem is his logo figure, written by `tools/bake_logos.gd`.

**Decision: the four spices are glass shapes** (the user, 2026-12-23: "The 4 spices models should be marbles filled
with cool particles and fluid vfx to represent each", then "I like the marbles, but actually lets have them each but
a unique 3d shape"; named after their worlds the same day: J Ochre, Q Amaranth, K Cerule, A Solferine, so "Spice" is
the four together). Shapes (the coordinator's proposals): Ochre an hourglass, Amaranth a closed bud of six twisted
lobes, Cerule an upright ring whose oval tube turns half round once (edge-on it reads as a twisted bar for a moment
as it turns), Solferine an eight-pointed star crystal (two crossed tetrahedra, chamfered edges). Each glb
(`assets/models/goods/<good>.glb`, `build_goods.py` MARBLES / SHAPES, 104-1,400 triangles, 0 inside-out) is ONE mesh
"Marble" floating free over the market's projector, its material `marble_<good>.tres` set as the glb's external
material in its `.import`, so it looks right wherever the glb is loaded. All four share ONE program,
`shaders/marble.gdshader` (`kind` 0-3, `centre`, `size` 0.42, four colours): the shape is repeated there as an
inside test in its own unit space (change both together), the ray is bent by the mesh's normal and sampled 7 times
through the unit ball, inside only (so it leaves and re-enters the ring's hole), one or two reads each of ONE 256 px
tiling noise texture `marble_noise.png` (`tools/bake_marble.gd`); grains, lights and embers from hashed cells and
points; the glass from the mesh's own normals (facets catch the light), a dark edge, a sky band, two highlights
fixed to the view. Ochre: a storm swirling in the upper bulb pouring through the waist onto a heap with amber glints;
Amaranth: magenta smoke folding upward with darker petals; Cerule: iridescent liquid (blue, teal, violet) running
round the ring with a few broad slow filaments (hair-thin ones glittered at card size) and lights carried round;
Solferine: near-black red round a black sun with a burning rim, light bleeding along the points, embers thrown out
along them. Every rate is whole cycles an hour and every hashed grid wraps, so the hourly TIME wrap is clean.
`still` >= 0 freezes one (the market pictures use 3 s). HoloStage leaves meshes named "Marble..." alone (no
scanlines; agreed with its owner); `GoodsCard.model_spot` stands them bigger (`MARBLE_TALL` 0.56, so each scene's
sun rises over them). Measured at 390x844 on the desktop, six spice cards against six plain goods: 5.3 against 5.0
ms a frame, the models' view 0.39 against 0.34 ms GPU. Sheets: `card_sheet.gd --marbles` (`--clip` with
`--fixed-fps 30` films the large row), `--perf [--marbles]`. Retired, kept: the balls (glbs, materials, shader,
pictures) in `art/goods/retired_marbles_v1/`; the vessels before them (spice hopper, rose capsule, azure blades,
carmine reliquary; builders kept in build_goods.py), their pictures and the palette as it was in
`art/goods/retired_spice_v3/`. Looks, colours and numbers Claude's.

**The card back and the logo** (the user, 2026-12-23: "I like the symbol of the left one but rhe bg of the middle one"):
the mark is Gust (two streams of sand turning round a star, half-turn symmetric), the back Mirage's ground (dunes,
wind lines, grains, a dune-barge crossing and its half-turn below) with Gust in the middle and the wind running
into and off its arms. `tools/bake_backs.gd` (candidates in `art/cards/backs_v1/`, `CHOSEN` 4) writes
`assets/ui/cards/back.png` (216x360, its own picture: the atlas has no free card slot); `GoodsCard.face_down`,
`flip(down, secs)` (narrows to an edge, swaps faces there) and `showing_back()` (hide the hologram while true).
The logo (`tools/bake_title.gd`): Gust carved in the cards' gold, `assets/ui/title/mark.png`, is the loading
picture (on night), the web icon (`assets/ui/icon.png`, on a night tile) and small atop the faction screen. The
title (Gust over SIROCCO set in Cinzel 820 and carved; the user: "The new looks good") is baked to
`art/title_v2/title.png` and copied to `assets/ui/title/title.png`; v1 (`build_title.py`) is kept as
`art/title_v2/retired_v1_title.png`.

**The Emperor's emblem** (the user: "Sol should have its own territory as the emperor"; a holder, no cards): a
rayed sun crown in white-gold, `tools/bake_throne.gd` -> `assets/ui/cards/throne.png` (`GoodsCard.throne_tex()`,
`THRONE_BIG` engraved, `THRONE_SMALL` bold, the sizes of the faction emblems). Looks Claude's.

## Goods models v3

**Now (checked in the code 2026-12-24):** the spice vessels and parts described here are retired; the spices are the
glass shapes above.

**Goods v3** (the user, 2026-12-22: "the commodity models need to be better too, we need 3 types of spice from teh 3
spice planets as well, of different grades"; v2 read as storybook, and the coordinator's second pass asked for the
game's "jodorosky and villenueve dune aesthetic, a more brutalist, otherworldly vibe", after the surveyor and lane
satellites): cargo of a spacefaring world, sealed heavy vessels in ceramic and dark metal, gold sparingly. Water a
ribbed pressure vessel round a clear band; Spice (common) coarse grains in a rough cast open hopper; Rose (finer) a
sealed smooth ceramic capsule with a window band all round onto deep magenta powder; Azure (rarest) a glowing
iridescent pinch (blue to teal and violet) pinned between three steel blades on a dark base, its blue light baked
onto them (`LIGHTS`: point lights used only while baking that good); spice burnt orange like Ochre; ore a banded
core sample in a magnetic cradle; silk on a machined spool;
parts a gyro core in crossed rings; glass cut hexagonal prisms in a rack; relics a tall stone head on a plinth; the
crate a sealed ceramic block. ~1 m, standing on the origin, front -Y in Blender, 180-1,420 triangles. Each part has
its own Blender material; each good is unwrapped (smart project) into its own 256 px cell of ONE 1024 px
`goods_palette.png` (~0.7 MB) and Cycles-baked there with a studio sky, so corners shade and metal catches light;
the glbs carry no image. Editable scene with the parts' materials: `art/goods/goods_v3.blend`. `--look <dir>` renders
six sides per good and the sheet (v3, v2, v1); `--only a,b` rebakes those cells only. `check()` flags pieces with
any face wound against its neighbours (it caught flipped end caps in `extrude` and `torus`). v1 and v2 retired in
`art/goods/retired_v1/`, `retired_v2/`, `tools/build_goods_v1.py`, `_v2.py`. Thin shapes went edge-on to a sliver
while turning, so every good has depth from all sides. The beam material draws after the good (`render_priority`
1): the shader writes depth, and a beam sorted first hid what stood inside it. Check: `tools/trade_shots.gd` at
390x844 (`390x844_shop_end.png` shows Rose and Azure). The hologram shader keeps the models in full colour (the
user's "the holograms should be full color"; it had tinted them grey-brown toward the skin's gold): nearly solid
(alpha 0.95), lifted by the key light, a touch more saturated, the skin's glow only a thin rim and a faint sweep.

## A port sells one to six kinds

**Now (checked in the code 2026-12-24):** `Data.stock` still says which goods a world deals in (the lists are
`Data.RAW` and `Data.MADE`; parts are gone); what lies on the counter is a table of at most 6 cards
(`RunState.TABLE_MAX`), 3 at a station.

**Decision: a port sells one to six kinds** (the user, 2026-12-23: "each planet should only be able to sell 6
different item types max", then "Some should have less than 6, 6 should just be the max, depends on the
development and resources of the planet"). `Data.stock(p)` / `Data.sells(p, g)`, from two numbers in each port's
row, `dev` (0-3, how built up) and `res` (0-3, what the world yields): it sells dev + res kinds (1 to
`STOCK_MAX`), always its cheap goods, never its dear ones, raw goods (water, ore, glass) up to res and made goods
(silk, parts, relics) up to dev, what its kind can't yield left out (`STOCK_LACKS`), the starting one turned by the
port's number so neighbours differ; common Spice at its world, every seat and the first port of a seatless system,
Rose and Azure only at their world and its seat. It buys anything: `RunState.buy` refuses only what isn't on its
shelves; refuelling (`RunState.fill`), traders and wrecks are not bound. A good you sell to a port that doesn't stock
it joins its shop while pending. The galactic market lists only selling ports when you buy (its galaxy means still
average every port's price). `tools/stock_table.gd` prints every port's dev, res and goods, how many ports sell each
good, the best runs (from the start and overall) and checks (2026-12-23, before one plane: every plain good on every layer,
Rose and Azure at 2 ports each on the middle; best run 1.5x the fifth; fails 0). Numbers and rules Claude's; prices
unchanged (low-development worlds paying more for made goods is not done: it would need the coordinator's yes).

## Spice is fuel

**Now (checked in the code 2026-12-24):** gold buys no fuel: `fill`, `fill_cost` and `can_fill` are retired to 0 or
false. The tank fills only by burning a spice card (`RunState.consume_spice`), and only folding (and, a little, each
fighter out) burns it: `Data.BURN_CRUISE` is 0.

**Spice is fuel** (the user, 2026-12-21; DESIGN.md "Spice is fuel"): `RunState.fuel` / `fuel_max()` / `dry()` /
`burn()` / `fill(p)` / `fill_cost(p)` / `tow_cost(d)`, `Data.burn`, `Data.SPICE`, `Data.spice_worlds()`,
`Data.spice_markup(p)`, `Data.system_danger(s)`; Main burns it each flying frame (`_burn_fuel`) and offers the tow
(`_offer_tow`, `nearest_port`). Only four planets (`"spice": true`) make it (three until 2026-12-23). Icon "fuel" (a glowing vial).

**Grades** (the user, 2026-12-22; four since 2026-12-23): `Data.SPICES` [1, 7, 8, 13], Ochre, Amaranth (was Rose,
from Ember), Cerule (was Azure), Solferine; a
GOODS row's `grade`, `fuel` (tank units a crate) and `from`; `Data.spice_source(g)`, `spice_markup(p, g)` by
`SPICE_CURVE`, `fuel_per(g)`, `is_spice(g)`. `RunState.fill` / `fill_cost` / `can_fill` / `fuel_grade(p)` share one
walk (`_fill`): hold spice lowest grade first, then the grade cheapest per tank unit at that port. Numbers and sums
in DESIGN.md "Three grades" (`tools/spice_sums.gd`). Pirates weigh every grade in the hold (`Traffic`, danger).

## Prices and the galactic market

**Now (checked in the code 2026-12-24):** a card is 2.5 crates at the port's price with half the lean (`Cards.LOT`,
`RunState.LEAN_POW`), and each card bought or sold moves its good there by 6% (`CARD_STEP`).

**The economy and the galactic market** (the user, 2026-12-22: "there needs to be some kind of galactic market
place panel, where you can see market place graphs of the economy"). How prices work (`RunState.price`): a good's
base (`Data.GOODS`) x the port's lean (cheap 0.55, dear 1.75, spice by `spice_markup`) x the port's own factor
(each day pulled 5% back toward 1 and nudged up to 4% at random, kept 0.4-2.5; each card you buy there raises it 6%,
each you sell lowers it; it was 2.5% a crate) x the good's galaxy-wide `mood` (since 2026-12-22: shared by every
port, each day
pulled 3% toward 1 and nudged up to 3.5%, kept 0.65-1.5, so goods trend over weeks; without it the mean over sixty
ports was flat). Traffic and events do not touch prices. Runs are not saved (only the best score), so there is no
old save to keep. **History** (`scripts/market_history.gd`, `RunState.history`): every port's price of every good
once a day, recorded at the end of each market tick; a new run first runs the same tick `MarketHistory.PAST`
(120) days before day 1, so the graphs open on a real past (~150 ms at start on the desktop; ~0.6 MB at most).

**The panel** (`scripts/ui/market_panel.gd` `MarketPanel`, `scripts/ui/market_graph.gd` `MarketGraph`,
`Hud.open_market(g)`): from the star chart's graph key (the user, 2026-12-22: "The market button should be on the
map screen instead"; it was on the flight top bar, then a port tab, taken off 2026-12-23: "I thiught ainsaid the market
button should be on the map screen"), only there. Over the chart it
holds the game and leaves the chart as it was under it; a port row's course key there closes the market and shows
the route on the chart (`MapUI.course_on_chart`, `Main.set_route(..., false)` keeps the chart open). Goods keys with
a count badge for what you carry; an overview of every good ranked by
its 14-day move with 30-day lines; a good's galaxy-wide mean as a large graph (30 d, 90 d, all), every port best
first (dearest first when you carry it, a gold price above what you paid; to buy, only the ports that sell it), days
away by the chart's planner, a tap
adds a port's line (three at most, blue solid, orange dashed, aqua dotted: the dataviz skill's validated dark
slots), its course key calls `MapUI.course_to`; touching the graph shows that day's prices. Today's point is the
live price, so the graph ends at the shop's price. Prices are seen live everywhere (Claude's pick, the
coordinator's default). The frame is a plain flat box (`MarketPanel._frame`) until the panel art is approved.
Movers proposed, not built (far-reaching, the user's call): traffic trades moving prices, distance from a good's
source, events (raids, shortages). Layout and numbers Claude's.
