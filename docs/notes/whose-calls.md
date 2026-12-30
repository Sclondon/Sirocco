# Sirocco notes: whose calls

What the user decided and what Claude picked, as first written down. The long story, in the user's own words, is in
the memory file `sirocco.md` (path in CLAUDE.md). Each topic file marks its own numbers and looks as well.

## The user's calls and Claude's picks

**Now (checked in the code 2026-12-24):** the layers, the goods market and picking only a side are history. Later
calls of the user's (2026-12-23): cargo as cards with poker sets, four factions as suits, one plane, picking a start
world and ship, shields only, stations as shops of their own, six moving highliners, the 3D trade desk. See
DESIGN.md "Card trading" onwards.

- The user's: Trade Winds-style trading between planets you fly up to; encounters like pirates; ships are spaceships,
  not boats; build the game first, visuals later; travel between solar systems, not one star; no rings on planets
  (replaced 2026-12-21: "we need more ringed planets and some ice giants like uranus and neptune"); no dust storms
  (2026-12-20); distant systems shrink and grow to true size as you approach, and a galaxy under the
  play plane for depth (2026-12-20; the curve, distances and galaxy look are Claude's picks); then, the same day,
  the galaxy closer and built like Spore's, the shrinking "more pronounced, they should just look like a star point
  from a distance", and names "only labeled when looking at them not a bunch of arrows everywhere". Also that day:
  a different engine glow per ship, better laser effects, and a "folding space" drive you switch on that leaves a
  trippy wake "like rhat scene in interstellar or star trek beyond" (its rules, name and looks are Claude's picks,
  in DESIGN.md).
- The user's (2026-12-21): twelve great-house systems, an imperial world and our Solar System with Earth; moons to
  visit and orbit, gas giants with extra scenery moons out of the plane; the galaxy is the Milky Way and the systems
  real stars. Which stars, names, places, moons and trades are Claude's picks (DESIGN.md "The map"). Moons are
  `Data.PLANETS` rows with `parent`; non-port worlds have `market: false` (`Data.is_market`, `Data.markets()`).
- Claude's picks (not confirmed): the old four systems (replaced 2026-12-21), the name
  Sirocco and the planet names; 150 days at 4 s a day; the goods, prices and upgrade
  numbers; flight on a flat plane with a chase camera; the encounter set and odds; web/phone-first GL Compatibility
  (the user was asked web vs PC and did not answer).
- The user's (2026-12-26): card variety "like balatro", and which of the five ways offered: special parts, treated cards,
  planets with rules ("Lets do A B and E"). Their names, numbers, looks and rules are Claude's picks.
- The user's (2026-12-29): Lirr and Astrel swap sides ("Lirrs seems to fit in more with the Karst group", "Swap em"). Claude's
  picks: the two trading places on the map, Cerule moving to Astrel, Lirr's ember and iron paint, and their markets' tint (DESIGN.md "One plane"). The
  coordinator's: Cerule must read as blue in the game, so it has its own daylight (`planets-and-stars.md`).
