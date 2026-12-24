# Sirocco notes: panel kit, fonts, coin

Files: `scripts/ui/kit.gd`, `scripts/ui/skins.gd`, `scripts/ui/fonts.gd`, `scripts/ui/icon.gd`.

## Building UI in code

- UI is built in code in `scripts/ui/`. Use `set_anchors_and_offsets_preset`, not `set_anchors_preset`, on fresh
  controls (the latter keeps their zero size: the port list came out empty).

## One panel kit for every panel

**Now (checked in the code 2026-12-24):** the top bar and hull bar it mentions are gone, and the trade page wears
the 3D desk.

**Decision: one panel kit for every panel** (the user, 2026-12-22, of `art/concept/ui/02_guild_panels.png`: "The ui
concept is fine"; the coordinator's brief: build it as the one kit, retire the wood, corners plainer and heavier than
the picture). `scripts/ui/kit.gd` (`Kit`): pale cracked ceramic frame with heavy plain bronze corner brackets,
bronze lip, near-black glass with a thin amber line (`frame`); a glass well (`inset`); slots plain and lit
(`slot`, `slot_on`); buttons bronze, main (teal glass), pressed, off, the open tab (`btn`...`tab_on`); round
buttons; the approve seal, an octagon (`seal`, teal `seal_on`); bar back and a segmented amber fill (tiled);
a divider. Our own art, drawn by `tools/bake_kit.gd` (signed-distance shapes painted in layers, lit from the top
left; nothing cut from the concept) into ONE atlas `assets/ui/kit/kit.png` at 2 texels per UI unit
(`Kit.DENSITY`), plus a 128-unit backdrop tile `back.png`. Both import as plain Images (`importer="image"`) and
`Kit` makes one mipmapped ImageTexture with `set_size_override` to the size in units, so regions and patch margins
are in UI units while the art samples at 2x; roots that use the kit set `TEXTURE_FILTER_LINEAR_WITH_MIPMAPS` (390-
wide phones draw it at ~0.27 px a texel). `Kit.PIECES` (region, patch margins, content margins) is shared by
the baker and the game: change it, rebake, `--import`. Texture memory ~3.9 MB (atlas 1024x640 + mips, back 256 px);
the retired skin pictures are no longer loaded. `Skins.theme(skin)` builds every variation from it (Button,
BuyButton = main, SellButton, Tab, Bay, BayPanel, SlotLit, Inset, RoundButton, Seal, PanelContainer, ProgressBar,
HSeparator), so every panel on a Skins theme moved at once. **The local look stays** (the user's "reflect the local
to some degree"; the coordinator: tell the kind of world at a glance): each skin has its own repaint of the
same pieces, `kit_<skin>.png` and `back_<skin>.png` (`Kit.SKINS`, `Kit.atlas(skin)`, `Kit.box(..., skin)`), made by
the baker's `_variant`: every pixel's brightness through the skin's ramp (`LOOKS`: glass, metal, ceramic), the amber
lines turned to its edge colour, teal and the bar fill kept, shapes unchanged. Desert (the plain `kit.png`) warm
sand, bronze and amber; glass icy blue-white with an ice-blue line and a deep blue backdrop; iron cold steel with
hazard orange. `Skins.PAL` keeps `tint` / `metal` (now white: the colour is baked), `back` (the backdrop's light)
and `glow` (the holograms' accent). A skin's atlas loads when first shown, ~3.5 MB of GPU memory each. Every glass
area keeps 12-16 units clear inside (the content margins in `Kit.PIECES`). Also on the kit:
the market panel (frame in the skin's ceramic, the graph in a well), the chart's keys (amber symbols), card (set
course the main teal action) and legend (a well), the title's play disc (`round_main` scaled whole), the end
card (restart the main action), the ship viewer, and the top bar's keys and hull bar (`Skins.theme("desert")` on
it, an amber line under the strip). Each keeps its old look for `--ui-v1`. `tools/panel_shots.gd` takes stills of
every panel (old with `--ui-v1`). **Not applied, waiting on the user**: the flight console's materials moved toward
the kit (bronze shells and trim, amber foot strips, teal only on usable keys; tints and glows only, no geometry):
`tools/console_kit_look.gd` makes the still, now beside proposed. The galactic market held sideways runs in two
columns (`MarketPanel._layout`: keys and the graph left, the overview or port list right); its graph gives up
height on short portrait screens. Amber on dark for text; teal (`buy_text`, the main-action glass, the seal) only for the chosen or
confirming thing. The wood, glass and iron pictures and `tools/bake_ui.gd` are retired (`Skins.theme_v1`, not
called; the port's valance is hidden). `-- --ui-v1` on any run builds the old theme, for before-and-after
pictures. `tools/kit_sheet.gd` draws every piece stretched (`--skin=`). The trade screen: no wells (the cards float over the
world), cards `BayPanel` slots (`SlotLit` while pending), deny a `RoundButton`, accept the `Seal` on the deal row.

**The glass is see-through** (the user, 2026-12-22, drawing a horizon across the ports: "It should be semi
transparent to show the planet beneath"): the baker gives the glass of `frame`, `inset` and the slots an alpha
(`GLASS_FRAME` 0.62, `GLASS_INSET` 0.33 (was 0.5, so the planet shows more), `GLASS_SLOT` 0.7: names and
prices on a slot read over the brightest world, Glacis); the lines painted on it, the ceramic, bronze, brackets, buttons and the seal
stay solid. So every panel on the kit shows what is behind it (flight's end card, the chart's card, the encounter
box too). The galactic market's dim is 0.3 (was 0.7). Look and numbers Claude's.

## Two type roles from one place

**Now (checked in the code 2026-12-24):** both faces are imported as MSDF: see `memory-and-web.md`.

**Decision: two type roles from one place** (the coordinator, 2026-12-23: the user asked "Is the new font in yet";
Metamorphous is the coordinator's pick and Claude's until the user chooses; Guild Roman and Audiowide are the other
candidates). `scripts/ui/fonts.gd` (`Fonts`): `Fonts.display()` for names, planet and house names, headings, button
and option words, notices and the deal's value; `Fonts.text()` (Rajdhani) for sentences, prices, money, days and
counts. No other script preloads a font file for drawing (the Guild runes and the baked title and card numerals
aside). `Fonts.FACE` switches the display face for the whole game; `-- --display-face=guild_roman|audiowide|rajdhani`
does it for one run. `Fonts.dsize(n)` is the display size whose cap height matches Rajdhani's at n, never taken under 34 units (Metamorphous
0.86; still ~15% wider, so names that can run long shrink to fit). `Fonts.use_display(control, n)` for Labels; the
Skins theme gives Buttons the display face and has a `Display` Label variation; RuneText takes `face` (the event
box's name and house). Metamorphous's figures are old-style and it has no lining set, and its licence reserves its
name, so the game carries a renamed copy, `assets/fonts/SiroccoDisplay-Regular.otf` (115 KB,
`OFL-SiroccoDisplay.txt`), with 0-9 and `. , : % + /` and the times sign unmapped: a number in display text
falls back whole to Rajdhani (the display face's fallback), never half and half. Guild Roman's and Audiowide's figures
are lining and stay (`GuildRoman-Bold.otf` 43 KB, ours; `Audiowide-Regular.ttf` 70 KB, `OFL-Audiowide.txt`).
Metamorphous is thin beside Rajdhani Bold and was lost on bright grounds at phone size (the coordinator, same day),
so `Fonts.WEIGHT` emboldens it (a FontVariation, `variation_embolden` 0.6) and `Fonts.STEP` sets its sizes one
step (8%) larger, through `dsize` and the card names. Claude's pick after thin, 0.6 and 1.0 side by side at 390x638:
1.0 fills the letters' holes. `-- --display-weight=<w> --display-step=<k>` try others for one run.
Made by `tools/font_strip_figures.js` (opentype.js; glyphs kept, only the character map and names changed). Roles and sizes Claude's.

## The coin

**The coin** (the user, 2026-12-23: "The gold icon should have the sirocco logo on the coin, and we should make a
model of the coin"): `tools/build_coin.py` (Blender) builds a thick worn gold coin, Gust struck in relief on the
face from `bake_backs.gd mark_polys(1)`'s sums (sloped, rounded sides), a slightly dished field, a raised rim with
rounded shoulders, an edge reeded right across (72 grooves, flat shaded), the mark's star in a ring of studs on the
back. Gold throughout in vertex colours (the field deeper and dirtier, the mark and rim rubbed bright, dark only in
the creases), times a 256 px wear colour and normal map baked by the script from a height field: struck gold, mostly
smooth with a soft polish (roughness 0.32, normal 0.45), nine small nicks and fine straight scratches, no grain (the
coordinator, 2026-12-23: the second pass "reads as leather up close"; `art/coin/coin_wear.png`, `coin_normal.png`,
packed in the glb). Shown large and spinning behind the sum on the console's money screen (af509's): a polished metal
only glints where its surroundings are bright, so that view needs a light or bright reflection near the camera.
2.9k triangles, one material, no LODs or shadow meshes (`art/coin/coin.blend`, `assets/models/coin/coin.glb`, face toward Godot +Z; Godot's import has
`vertex_color_use_as_albedo` on, so the vertex colours multiply the wear map). The same run renders the money icon
from the front: `assets/ui/coin/coin.png` (256 px) and `coin_small.png` (64 px, from the .blend's `CoinSmall`: the
mark struck bolder and coloured dark in a bright gold disc, so it reads as money first at 10-16 px).
`Icon.draw_coin(ci, at, r, mod)` draws it on any canvas item at its radius, the small render under
`Icon.COIN_SMALL_PX` (40) true screen px (canvas transform times the window's stretch), each size filtered down once
and kept; `Icon.coin_mod(c)` stains it for a non-gold colour (a red "can't afford"). Every money icon uses it: Icon
"coin" (and the trader's coin), card prices, the toll on the look-at label, the reputation panel. The old drawn coin
is kept as Icon "coin_v1" (retired, unused). Look and numbers Claude's.
