# Sirocco design (first playable)

## The user's direction (their words)

- "Trade Winds inspired gameplay but with the visuals and aesthetics of Dune and Treasure Planet. So basically, you
  'sail' between planets to trade and explore and upgrade your ship. ... I want it to be duney and cool and weird.
  The planets will be spheres you fly up to, and there needs to be encounters like pirates and stuff" (2026-12-19).
- After the first concept art (wooden galleons): "Way too much treasure planet influence they should be space ships
  not boats. Also build the game first we cane change visuals after" (2026-12-19).

So: ships are spaceships (no boat hulls, no sails); gameplay first with placeholder looks.

## Everything below is Claude's pick, not confirmed by the user

### Loop
- A run is 150 days. Days pass while flying (one day per 3 s of flight) and one day per dock. Score: net worth at
  the end (gold + cargo at base price). Best score kept on the device.
- Start at Zahra with 600 gold, a 20-unit hold, 100 hull, docked.
- Fly between 7 planets on a plane round a star at the centre (the star blocks the straight line across, so long
  hops go round it). Hops take roughly 15-50 s.

### Planets and goods
| Planet | Cheap (made there) | Dear (wanted) |
| --- | --- | --- |
| Zahra | Spice | Water, Parts |
| Kesh | Water, Glass | Spice, Silk |
| Tamar | Ore | Glass, Water |
| Ourika | Silk | Ore, Relics |
| Siwa | Parts, Ore | Spice |
| Hadra (far out) | Relics | Parts, Silk |
| Ennedi | Glass | Relics, Water |

Base prices: Water 24, Spice 140, Ore 45, Silk 95, Parts 75, Glass 60, Relics 240. Cheap is about 0.55x, dear about
1.75x. Each planet's price per good also has a factor that drifts back toward 1 and wanders a little each day; each
unit bought raises it 2.5%, each unit sold lowers it the same (so buying and selling in one port gains nothing).
The star chart marks what a visited planet sells cheap.

### Shipyard
Four upgrades, four levels each: hold (+15 units), hull (+40), engine (+9 speed from 40), guns (+6 damage, faster
fire). Costs rise from about 400-600 to about 3600-4800. Repair costs 2 gold per hull point.

### Encounters
Rolled every 14-26 s of flight (not near a planet, not while pirates are about); first one 6-14 s after launch.
- **Pirates** (most likely, more so the more cargo is carried): 1 ship, up to 3 later in the run, stronger by day.
  A card offers: pay them off (about 12% of net worth) or fight. They chase, lead their shots and fire when lined up;
  outrun them (past about 450 units) or shoot them down for gold.
- **Wreck**: appears ahead; fly into it for a few units of a random good and some gold.
- **Dust storm**: a big cloud ahead that drifts; inside it the ship is at half speed and the hull wears.
- **Trader**: offers goods at about half base price, or to buy all of one good you carry at about 1.5x base.
- Hull at zero is not the end: all cargo is lost, five days pass and the ship is towed to the nearest planet with
  30% hull.

### Controls and screens
Phone portrait first. Steering stick, throttle lever (stays put), hold-to-fire button, dock button when near a
planet, star chart. Keys are extra shortcuts. Symbols over words; numbers where they are needed.

### Placeholders to replace
Ship, pirate, planet, ring, wreck, storm and star looks (Godot primitives); the UI's drawn symbols and plain dark
panels (to be concepted when the look is set); the name Sirocco and the planet names.
