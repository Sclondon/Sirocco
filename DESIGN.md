# Sirocco design (first playable)

## The user's direction (their words)

- "Trade Winds inspired gameplay but with the visuals and aesthetics of Dune and Treasure Planet. So basically, you
  'sail' between planets to trade and explore and upgrade your ship. ... I want it to be duney and cool and weird.
  The planets will be spheres you fly up to, and there needs to be encounters like pirates and stuff" (2026-12-19).
- After the first concept art (wooden galleons): "Way too much treasure planet influence they should be space ships
  not boats. Also build the game first we cane change visuals after" (2026-12-19).

- "rather than a star and planets- we should be traveling between solar systems, and the planets shouldnt have
  rings" (2026-12-20).
- "remove the dust storms" (2026-12-20, after asking what the random clouds in space were).

- "Can we do an effect where distant systems shrink in size and only grow to true size once you approach. Also
  under the plane you move on, there should be a galaxy to give the play area some depth" (2026-12-20).

- "The 9 are much better looking, lets add them, the player ship should be the top left" (2026-12-20, of the
  fleet models made from their ship sheets), then "Actually we dont need the ornithopter though" (same day).

- "The ships engines need different glows, the lasers need better effects, the ship should have a "folding space"
  drive to travel far distances that you have to activate and should leave a trippie "wake" through the interstellar
  medium like rhat scene in interstellar or star trek beyond" (2026-12-20).

So: ships are spaceships (no boat hulls, no sails); gameplay first with placeholder looks; the map is several solar
systems you travel between; no rings on planets; no dust storms.

## Everything below is Claude's pick, not confirmed by the user

### Loop
- A run is 150 days. Days pass while flying (one day per 4 s of flight) and one day per dock. Score: net worth at
  the end (gold + cargo at base price). Best score kept on the device.
- Start at Zahra with 600 gold, a 20-unit hold, 100 hull, docked.

### The map: four solar systems
Four systems spread over the flight plane (still flat), each a star with 2-3 planets close round it (orbits 280-430
units; a system reaches 560 units from its star). No rings on any planet: dock by flying close and pressing dock.
At base speed (40) a hop inside a system takes 10-14 s (3-4 days); a leg to a neighbouring system 37-65 s (10-16
days); the far diagonals 65-90 s. Engines (up to 76 speed) nearly halve that. Encounters come four times slower
inside a system, so they mostly happen on the long legs.

| System (place) | Leans to | Planet | Cheap (made there) | Dear (wanted) |
| --- | --- | --- | --- | --- |
| Khamsin (home, south-west) | spice, glass | Zahra | Spice | Water, Parts |
| | | Ennedi | Glass | Silk, Water |
| Haboob (south-east) | water, silk | Kesh | Water | Spice, Ore |
| | | Ourika | Silk | Relics, Spice |
| | | Nefta | Water, Silk | Ore, Relics |
| Simoom (north-west) | ore, parts | Siwa | Parts, Ore | Spice |
| | | Tamar | Ore | Glass, Water |
| Harmattan (far, north-east) | relics | Hadra | Relics | Parts, Silk |
| | | Dakhla | Relics | Glass, Parts |

No planet wants what another planet of its own system makes, so the money is in the trips between systems.
Systems are named after desert winds.

Base prices: Water 24, Spice 140, Ore 45, Silk 95, Parts 75, Glass 60, Relics 240. Cheap is about 0.55x, dear about
1.75x. Each planet's price per good also has a factor that drifts back toward 1 and wanders a little each day; each
unit bought raises it 2.5%, each unit sold lowers it the same (so buying and selling in one port gains nothing).
The star chart opens on all four systems (stars, planets as dots, days away, the goods visited planets sell cheap);
tap a system to zoom in on its planets, tap a planet to set course.

### Distant systems shrink; a galaxy below (the user's ask, numbers Claude's)
Each system is drawn shrunk about its star by the ship's distance from that star: true size within 650 units
(a system reaches 560, so docking and everything near a planet is always at true size), 0.04 of true size at 1400
and beyond, eased (smoothstep) in between. Star, halo, planets, their spacing and the light's reach all scale.
Beyond 1500 a system is only a glowing point in its star's colour (the user: "they should just look like a star
point from a distance"); the point fades in from 1000. Names show only on what the ship is pointed at (within 12
degrees of its heading); the course target keeps a ring and one edge arrow.
Only the drawing shrinks: docking, collisions, the bot, the course and the chart use the true places. Labels and
rings follow what is drawn. The title view measures from the camera's spot over the plane.
Under the plane: a spiral galaxy built like Spore's (the user, 2026-12-20: "too far down, and also needs to be
constructed like the spore galaxy", then "still too low, and needs to be bigger"): 80,000 single stars in a disc
11,000 in radius, its core under the middle of the map, no star more than 90 off the disc's mid-plane, which lies 220
below the flight plane (was 2400, then 650). A yellow-white bulge, five spiral arms of blue-white
stars, warmer and denser toward the core, coloured haze along the arms. Depth and brightness are on the dev panel.

### Shipyard
Four upgrades, four levels each: hold (+15 units), hull (+40), engine (+9 speed from 40), guns (+6 damage, faster
fire). Costs rise from about 400-600 to about 3600-4800. Repair costs 2 gold per hull point.

### Hulls (the fleet in play: which ship is the player's is the user's call, the rest Claude's)
The player starts in the user's top-left ship (Drifter). A third shipyard tab lists every hull as a small turning
model, its four stats as bars (with the upgrades you own) and its price. Upgrades stack on the hull's base values
and carry over to a new hull; the hull you leave is taken back at half its price (so the button shows the price less
that); cargo comes with you, and a hull whose hold is too small for it shows its hold in red and cannot be bought;
damage carries over as a share. Net worth counts the hull you fly at its trade-in value, so buying one does not
sink the score. In-game names are original (no film or book names).

| Hull | Model | Hold | Hull | Speed | Guns | Price |
| --- | --- | --- | --- | --- | --- | --- |
| Drifter (start) | 00 dune_ship | 20 | 100 | 40 | 10 | - |
| Mantle | 03 flying wing | 40 | 120 | 38 | 10 | 2500 |
| Lancer | 04 twin hull | 26 | 160 | 44 | 18 | 3500 |
| Barge | 01 monolith | 75 | 200 | 30 | 8 | 6000 |
| Wheel | 08 ring | 90 | 150 | 32 | 10 | 8500 |
| Veil | 06 | 22 | 180 | 58 | 14 | 9000 |
| Regent | 07 | 55 | 200 | 50 | 16 | 13000 |

Mantle is the first step up in hold; Lancer the fighter; Barge and Wheel the big slow haulers; Veil the fast one
with a small hold (it took the scout's place when the ornithopter was dropped); Regent good at everything and dear.
Pirates fly 05 (the dark ribbed one), never for sale; passing traders one of 03, 04 or 07 at random, pulling up
ahead to one side and flying on after the deal. The chase camera sits further back for bigger hulls, and bigger
hulls are a little easier to hit.

### Encounters
Rolled every 16-28 s of flight in open space (the timer runs at a quarter inside a system; not near a planet, not
while pirates are about); first one 6-14 s after launch. Odds: pirates 36 (+ up to 40 more with cargo), wreck 26,
trader 22.
- **Pirates** (most likely, more so the more cargo is carried): 1 ship, up to 3 later in the run, stronger by day.
  A card offers: pay them off (about 12% of net worth) or fight. They chase, lead their shots and fire when lined up;
  outrun them (past about 450 units) or shoot them down for gold.
- **Wreck**: appears ahead; fly into it for a few units of a random good and some gold.
- **Trader**: offers goods at about half base price, or to buy all of one good you carry at about 1.5x base.
- Hull at zero is not the end: all cargo is lost, five days pass and the ship is towed to the nearest planet with
  30% hull.

### Fold drive: the skein drive (the user's ask; every rule, number and the name are Claude's picks)
A drive for the long legs, switched on with its own button (a spiral, above the fire button) or F. The name is
original (no book terms) and only used in these notes; the game shows just the symbol.
- **Where:** only in open space: not inside a system's reach (560 from its star), not near a planet, not with
  pirates about (pirates paid off and leaving don't count). The button is dim when it can't be used; pressed anyway,
  it shakes and a symbol says why (a skull for pirates, the chart symbol inside a system). Pirates you chose to fight
  are faster than the starting ship, so they block the drive until they are shot down.
- **How:** a 1.2 s charge (the engines build and a glow gathers at the nose; with a course set roughly ahead, the
  ship turns to it), then a jump to 8 times the ship's top speed. A leg between systems takes about 4-7 s.
- **Stops:** by itself on reaching the edge of a system it is heading into (so near the course target), at the map's
  edge, or when the button is pressed again.
- **Days:** pass by distance, as if the ship had cruised the same way at full speed. It saves the player's time, not
  the calendar, so the 150-day economy is unchanged. No fuel or other cost.
- **Encounters:** nothing can stop it mid-fold. Encounters that fall due while folding wait, and at most one meets
  the ship where it drops out (so a fold leg is no safer than flying it).
- **Wake:** subtle, after the user's "The worm hole effect is wayyy too much" (2026-12-20): a thin set of light
  streaks rushing by, two faint coloured ribbons spiralling past, and a barely-there ring of colour streaks at the
  screen's edges (the first version was a bright full-screen tunnel pinching to a point ahead). A light camera kick
  and a small view stretch. After a drop-out the wake stays where it was and fades. Speed, charge time and wake
  strength are on the dev panel (strength 1 is the subtle look; about 5 is the first one).

### Ship effects (the user's ask; looks Claude's picks)
Every hull has its own engine glow, set in its row of `Data.HULLS` and placed on that model's nozzles: Drifter four
wide amber flares, Mantle two green jets, Lancer four violet pulses, Barge a deep orange flare from its rear slot,
Wheel a violet ring of light round its ring of nozzles, Veil one tight blue jet, Regent four white-gold jets; pirates
four harsh red jets. The glow grows with the throttle and stretches out in a fold. Lasers: the player's are cyan,
the pirates' red; each bolt has a white-hot core, a flash at the gun, and on a hit a flash, sparks and a ring of
shimmer on the shield of whatever was hit.

### Controls and screens
Phone portrait first. Steering stick, throttle lever (stays put), hold-to-fire button, fold drive button, dock button
when near a planet, star chart. Keys are extra shortcuts. Symbols over words; numbers where they are needed.

### Placeholders to replace
Planet, wreck and star looks (Godot primitives; the ships are the user's fleet models now); the UI's drawn symbols and plain dark
panels (to be concepted when the look is set); the name Sirocco and the system and planet names.
