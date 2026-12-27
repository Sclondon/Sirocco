class_name Cards
extends RefCounted
## Cargo as playing cards (the user, 2026-12-23: "i think it might be interesting to turn trading into a card game
## rather than pure money", then "Yes lets do poker hands but I'm not sure I like those suits, I feel like the spice
## should be like, a fave card you know? A 2 is a low value common commodity, higher are rarer like gold or relics or
## whatever", then "I dont need a separate game for the card game just implement it"). The rules only: what a card is,
## what it is worth, how cards sold together score. RunState holds the hand, the ports' tables and the deals. Every
## number is here (Claude's picks, tuned with tools/card_sim.gd).
##
## The RANK is the commodity, common to rare (RANK_GOOD: 2 Water ... 10 Relics, the four spices the face cards,
## Solferine the Ace). The SUIT is the faction whose worlds made the crate (the user, 2026-12-23: "The suit should instead be the
## faction, maybe lets make only 4 factions"; Data.FACTIONS, suit_of_port). So a flush is cargo from one faction's space,
## pairs and up the same good from several factions (unclaimed ports trade in all four), runs climb from common to
## rare. A card id is suit x 13 + (rank - 2); JOKER (52) is contraband. The galaxy holds several copies of each
## (COPIES), so an id is a kind of card, not one card.

const JOKER := 52
const SUITS := ["Ossuren", "Vael", "Karst", "Nacre"] # Data.FACTIONS order; names follow that table
const RANKS := ["2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K", "A"]
## The good each rank is (Data.GOODS index), 2 to A.
## The user, 2026-12-23: "The new space should replace relic as a face card" (the fourth spice, Solferine, from Karst's
## spice world, takes the Ace; Relics drop to 10) and "Replace parts with salt" (Parts the good retired, unused).
## 2 Water, 3 Labor, 4 Salt, 5 Ore, 6 Glass, 7 Silk, 8 Organics, 9 Xenon, 10 Relics, J Ochre, Q Amaranth, K Cerule, A Solferine (each named for its world)
## ("Instead of medicine it should be organics, and instead of gold it should be xenon", the user, same day).
const RANK_GOOD := [0, 10, 9, 2, 5, 3, 11, 12, 6, 1, 7, 8, 13]
## A card is a lot of its good: worth this many of its crates at the market price (Data.GOODS "base", set steep by
## rank: Water in the tens, Relics in the hundreds). Suits are equal.
const LOT := 2.5 # so a Drifter's 8 cards carry about what its 20 crates did
## Copies of each rank per suit, 2 to A, before RunState scales the pool to the ports' tables: rarer up the ranks.
const COPIES := [6, 6, 6, 6, 5, 5, 5, 4, 4, 5, 3, 2, 1] # the Ace (Solferine) the rarest; Ochre (J) 5 since spice cards are the only fuel (was 3)

## Set kinds: multiplier, and the want tag they answer.
# (raised about 15% on 2026-12-23 when tables were capped at 6 cards: fewer cards on a table make fewer sets)
const KINDS := {
	"single": [1.0, ""],
	"pair": [1.8, "sets"],
	"two_pair": [2.3, "sets"],
	"three": [2.8, "sets"],
	"run3": [2.3, "runs"],
	"run4": [3.2, "runs"],
	"flush3": [2.0, "flush"], # only with the Collector part
	"flush4": [2.8, "flush"],
	"full_house": [3.9, "sets"],
	"four": [4.8, "sets"],
	"run5": [4.3, "runs"],
	"flush5": [3.7, "flush"],
	"court": [6.0, "faces"], # Ochre, Amaranth, Cerule and Solferine together (the coordinator's idea: a grand hand)
}
static var TABLE_POW := 1.0 # a set with table cards pays 1 + (its multiplier - 1) x (your cards / all its cards) ^ this (0: in full)
static var KIND_K := 1.0 # every set's multiplier over 1 times this (card_sim --kind_k, for tuning)
const SUITED_K := 1.3 # a run all of one suit (a run of five in one suit is a straight flush: 3.6)
const KIND_NAME := {"single": "Single", "pair": "Pair", "two_pair": "Two pair", "three": "Three of a kind",
	"run3": "Run of 3", "run4": "Run of 4", "run5": "Run of 5", "flush3": "Flush of 3", "flush4": "Flush", "flush5": "Flush of 5", "court": "Four spices",
	"full_house": "Full house", "four": "Four of a kind"}
const WANT_K := 2.0 # a port's want: x this, once, then it is sated for SATED_DAYS
const SATED_DAYS := 3.0
const FACE_RANK := 11 # "faces": every card J or higher
const EXACT_UP_TO := 8 # more cards than this are grouped by a quicker search (greedy over likely sets)

## Ship parts (milestone 2; the coordinator's brief: parts and multipliers, the weak ones brought up, something for
## rich players to spend on). Bought at ports (RunState.offers), fitted in the hull's part slots
## (RunState.PART_SLOTS), sold back for half. "say" is the line the game shows; "tier" sets where it is offered (1
## anywhere with a market, 2 at developed ports, 3 at the most developed); a charter only in its faction's space.
## Effects: Cards.meld reads them from RunState.mods(), plus RunState.card_price (haggler) and burn_card (feeder).
## Names, effects and prices Claude's picks, tuned with tools/card_sim.gd.
const PARTS := {
	"feeder": {"name": "Spice Feeder", "say": "Spice cards burn for half again as much fuel", "price": 1200, "tier": 1},
	"wheel": {"name": "Ace Wheel", "say": "Aces also count as 1 in runs", "price": 1500, "tier": 1},
	"fence": {"name": "Fence", "say": "Single cards x1.25", "price": 4000, "tier": 2},
	"haggler": {"name": "Haggler", "say": "Cards cost 15% less", "price": 3000, "tier": 1},
	"collector": {"name": "Collector", "say": "Flushes from 3 cards", "price": 4000, "tier": 2},
	"charter_0": {"name": "Ossuren Charter", "say": "Ossuren sets and singles x1.3", "price": 4500, "tier": 2, "faction": 0},
	"charter_1": {"name": "Vael Charter", "say": "Vael sets and singles x1.3", "price": 4500, "tier": 2, "faction": 1},
	"charter_2": {"name": "Karst Charter", "say": "Karst sets and singles x1.3", "price": 4500, "tier": 2, "faction": 2},
	"charter_3": {"name": "Nacre Charter", "say": "Nacre sets and singles x1.3", "price": 4500, "tier": 2, "faction": 3},
	"berths": {"name": "Open Berths", "say": "+0.25 on every set for each empty berth", "price": 8000, "tier": 2},
	"broker": {"name": "Broker", "say": "+0.5 on every set", "price": 9000, "tier": 2},
	"mill": {"name": "Spice Mill", "say": "Sets of spices x1.5", "price": 12000, "tier": 3},
	"reliquary": {"name": "Reliquary", "say": "+0.5 on a set for each 10 in it", "price": 14000, "tier": 3},
	# the special parts (the user, 2026-12-26: "Lets do A B and E", A: "parts that grow or change how you play"); names and numbers Claude's
	"ledger": {"name": "Long Ledger", "say": "+0.1 on every set for each run you've sold", "price": 6000, "tier": 1, "new": true},
	"streak": {"name": "Clean Streak", "say": "+0.15 a sale in a row with no single card", "price": 5000, "tier": 1, "new": true},
	"furnace": {"name": "Hungry Furnace", "say": "+0.2 on every set for each spice you've burned", "price": 5000, "tier": 1, "new": true},
	"ballast": {"name": "Low Ballast", "say": "2 to 5 pay x3", "price": 4000, "tier": 1, "new": true},
	"trio": {"name": "Third Key", "say": "Sell exactly 3 cards: x1.4", "price": 7000, "tier": 2, "new": true},
	"hoard": {"name": "Cold Vault", "say": "+0.2 on sets for each card you keep", "price": 7000, "tier": 2, "new": true},
	"finisher": {"name": "Finisher", "say": "+0.5 on a set for each treated card in it", "price": 8000, "tier": 2, "new": true},
	"gap": {"name": "Gap Bridge", "say": "Runs may skip one rank", "price": 9000, "tier": 2, "new": true},
	"relay": {"name": "Relay", "say": "Copies the part to its right", "price": 12000, "tier": 2, "new": true},
	"shill": {"name": "Shill", "say": "Sets with the planet's cards pay in full", "price": 20000, "tier": 3, "new": true},
	"mirror": {"name": "Twin Mirror", "say": "Pairs pay as three of a kind", "price": 18000, "tier": 3},
	"patron": {"name": "Patron's Ear", "say": "Wants pay x3", "price": 25000, "tier": 3},
	# SHIP PARTS (the user, 2026-12-26: "the only way to upgrade should be those parts"): what the retired component
	# levels gave, as parts in the same slots. "ship": what each adds (RunState.ship_bonus), "at": the place on the ship it
	# lights (ShipViewer.anchors_of), "heavy": the strong one, sold only at developed ports. Offered in their own row
	# (RunState.ship_offers), never from the trading parts' pool. Names, effects and prices Claude's.
	"s_shield": {"name": "Shield Coil", "say": "Shield +40", "price": 500, "tier": 1, "at": "shield", "ship": {"shield": 40.0, "regen": 2.5}},
	"s_guns": {"name": "Long Guns", "say": "Guns +9, faster fire", "price": 600, "tier": 1, "at": "guns", "ship": {"guns": 9.0, "rate": 0.06}},
	"s_engine": {"name": "Tuned Engine", "say": "Speed +14", "price": 700, "tier": 1, "at": "engine", "ship": {"engine": 14.0}},
	"s_hold": {"name": "Deep Hold", "say": "Holds 2 more cards", "price": 900, "tier": 1, "at": "hold", "ship": {"hold": 2.0}},
	"s_tank": {"name": "Spare Tank", "say": "Fuel tank +10", "price": 400, "tier": 1, "at": "tank", "ship": {"tank": 10.0}},
	"s_shield2": {"name": "Heavy Coil", "say": "Shield +90", "price": 4000, "tier": 2, "at": "shield", "heavy": true, "ship": {"shield": 90.0, "regen": 5.5}},
	"s_guns2": {"name": "Heavy Guns", "say": "Guns +20, much faster fire", "price": 4000, "tier": 2, "at": "guns", "heavy": true, "ship": {"guns": 20.0, "rate": 0.13}},
	"s_engine2": {"name": "Racing Engine", "say": "Speed +27", "price": 4500, "tier": 2, "at": "engine", "heavy": true, "ship": {"engine": 27.0}},
}
const FENCE_K := 1.25
const BROKER_ADD := 0.5
const BERTH_ADD := 0.25 # (hands of 7 to 10: empty berths are scarce)
const HAGGLE_K := 0.85
const FEEDER_K := 1.5
const PATRON_K := 3.0
const TRIO_K := 1.4
const HOARD_ADD := 0.2
const FINISH_ADD := 0.5
const BALLAST_K := 3.0
const BALLAST_TO := 5 # the highest rank the ballast lifts
const GROW := {"ledger": [0.1, 2.0], "streak": [0.15, 1.5], "furnace": [0.2, 2.0]} # a growing part: what each step adds, and its most (RunState.grown)
const ADDS := ["ledger", "streak", "furnace", "hoard", "finisher", "broker", "berths", "reliquary"] # parts that add to a set (put left of those that multiply)
const COPIED := ["ledger", "streak", "furnace", "hoard", "finisher", "broker", "berths", "reliquary", "trio", "fence", "mill",
	"charter_0", "charter_1", "charter_2", "charter_3"] # parts a relay can copy: those with a step of their own in the sum

## Treated cards (the user, 2026-12-26: "Lets do A B and E", B: a lasting change to one card, seen on it: "Gilded pays
## extra, Wild counts as any faction, Volatile pays triple but may burn up when sold"). A treatment is kept IN the card's
## id: id = kind (0-52) + 64 x treatment, so a hand, a table, a back room, a tow, a trader's hand or a book of loose
## cards (all plain lists of ids) carries it with no change of theirs. Read an id only through the functions below, never
## with % 13 or / 13. Numbers Claude's.
const GILD := 1
const WILD := 2
const VOLT := 3
const TREATS := ["", "Gilded", "Wild", "Volatile"]
const TREAT_SAY := ["", "Pays x1.5", "Any house", "Pays x3, 1 in 4 burns"]
const TREAT_PAY := [1.0, 1.5, 1.0, 3.0] # its sale value x this
const TREAT_COST := [1.0, 1.25, 1.3, 1.8] # its price on a table x this
const TREAT_WORTH := [1.0, 1.5, 1.1, 2.25] # what it counts for in what you are worth (a volatile card's average)
const BURN_CHANCE := 0.25 # a volatile card burns when sold: it pays nothing and is gone

## Port rules (the user's E: "some ports twist the deal"): at most one a port, fixed for a run (RunState.port_rules).
## Each bars something and pays more for the rest. "say" is the line shown, "short" the mark on the chart. Claude's.
const RULES := {
	"no_pairs": {"say": "No pairs. Other sets x1.5", "short": "x1.5"},
	"one": {"say": "One card at x5, up to 2000", "short": "x5"},
	"own": {"say": "Its cards won't join. Your sets x1.4", "short": "x1.4"},
	"low": {"say": "2 to 6 pay x2.5, spices half", "short": "x2.5"},
	"five": {"say": "Only sets of five, at x2", "short": "x2"},
}
const RULE_K := {"no_pairs": 1.5, "one": 5.0, "own": 1.4, "low": 2.5, "five": 2.0}
const ONE_MOST := 2000.0 # the one-card rule never lifts a card past this (a dear spice would pay 7,000 and more); never under its own worth
const RULE_LOW_TO := 6
const RULE_LOW_FACES := 0.5


static func part_name(id: String) -> String:
	return String(PARTS[id]["name"]) if PARTS.has(id) else id


## The card without its treatment (0-51, JOKER).
static func plain(c: int) -> int:
	return c & 63


## Its treatment: 0 none, GILD, WILD, VOLT.
static func treat(c: int) -> int:
	return c >> 6 if c >= 64 else 0


static func treated(c: int, t: int) -> int:
	return (c & 63) + 64 * t if c & 63 < JOKER else c


static func suit(c: int) -> int:
	return -1 if c & 63 >= JOKER else (c & 63) / 13


static func rank(c: int) -> int:
	return 0 if c & 63 >= JOKER else (c & 63) % 13 + 2


static func is_joker(c: int) -> bool:
	return c & 63 == JOKER


## Does card c count as suit s? A wild card counts as any.
static func is_suit(c: int, s: int) -> bool:
	return suit(c) == s or treat(c) == WILD


## The one suit all these cards (no jokers) count as: 0-3, 4 when every one is wild (any suit), -1 none.
static func one_suit_of(cs: Array) -> int:
	var s := 4
	for c: int in cs:
		if c >> 6 != WILD:
			var k := (c & 63) / 13
			if s == 4:
				s = k
			elif s != k:
				return -1
	return s


static func make(s: int, r: int) -> int:
	return s * 13 + r - 2


static func label(c: int) -> String:
	return "Joker" if c & 63 >= JOKER else RANKS[(c & 63) % 13]


static func name_of(c: int) -> String:
	return "Contraband" if c & 63 >= JOKER else String(Data.GOODS[good(c)]["name"])


## The good (Data.GOODS) card c is: its rank's commodity. A joker wears no good (-1).
static func good(c: int) -> int:
	return -1 if c & 63 >= JOKER else int(RANK_GOOD[(c & 63) % 13])


static func rank_of_good(g: int) -> int:
	var i := RANK_GOOD.find(g)
	return -1 if i < 0 else i + 2


## A card's worth at the base price (before a port's lean).
static func base_value(c: int) -> float:
	return 0.0 if c & 63 >= JOKER else Data.good_base(good(c)) * LOT * float(TREAT_WORTH[treat(c)])


## Tank units a card burns for (RunState.burn_card): only the spices, the face cards J, Q, K (Data.fuel_per).
static func fuel_of(c: int) -> float:
	if c & 63 >= JOKER:
		return 0.0
	return Data.fuel_per(good(c))


## The suit of port p: its faction (Data.FACTIONS), or -1 at nobody's ports (the throne, Sol, unclaimed systems),
## which trade in all four.
static func suit_of_port(p: int) -> int:
	return Data.planet_faction(p)


## One port's want (the user's "Each port wants something, shown simply"): {kind, suit, rank}. kind: "suit" (a set
## all from one faction: never its own), "rank" (a set of that commodity), "runs", "sets", "faces". Fixed per port.
static func want(p: int) -> Dictionary:
	var row: Dictionary = Data.PLANETS[p] if p < Data.PLANETS.size() else {} # (a station: no dear goods)
	var dear: Array = row.get("dear", [])
	match (p * 7 + 3) % 5:
		0:
			return {"kind": "suit", "suit": (maxi(suit_of_port(p), 0) + 1 + p % 3) % 4, "rank": 0}
		1:
			if not dear.is_empty() and rank_of_good(int(dear[0])) > 0:
				return {"kind": "rank", "suit": -1, "rank": rank_of_good(int(dear[0]))}
			return {"kind": "sets", "suit": -1, "rank": 0}
		2:
			return {"kind": "runs", "suit": -1, "rank": 0}
		3:
			return {"kind": "sets", "suit": -1, "rank": 0}
	return {"kind": "faces", "suit": -1, "rank": 0}


static func want_text(w: Dictionary) -> String:
	match String(w.get("kind", "")):
		"suit":
			return "%s cargo" % SUITS[int(w.suit)]
		"rank":
			return String(Data.GOODS[RANK_GOOD[int(w.rank) - 2]]["name"])
		"runs":
			return "Runs"
		"sets":
			return "Pairs and more"
		"faces":
			return "Spices"
	return ""


# ------------------------------------------------------------------ scoring

## Cards sold together as one set: {kind, base, mult, gold, wanted, steps} or {} if they are not one.
## vals: each card's sale value here (same order); want_: the port's want, or {} when it is sated.
## steps: [label, op, amount] in order, for the deal line's count-up: "=" the set's own multiplier, "+" adds, "x"
## multiplies. A joker counts as the mean of the others.
## own_n: the first own_n cards are yours, the rest lie on the port's table (sell_with: they count for the kind and
## the want, and are not sold or paid for); -1 all yours. base is your cards' worth only.
## mods: RunState.mods() (and what quote adds: given, kept, rule). mods.line is the fitted parts with a step in the sum, in
## slot order: each does its step in its turn, so a part that adds is worth more left of one that multiplies.
## The result's vals: what each of your cards adds to base, in cs' order (they sum to base: the screen counts them in).
static func meld(cs: Array, vals: Array, want_: Dictionary, mods := {}, own_n := -1) -> Dictionary:
	var n := cs.size()
	if own_n < 0:
		own_n = n
	if n == 0 or n > 5 or own_n == 0:
		return {}
	var js := 0
	var nat: Array = []
	var sum := 0.0
	var all_sum := 0.0
	for k in n:
		if is_joker(cs[k]):
			if k < own_n:
				js += 1
			else:
				return {} # (a joker on a table joins nothing)
		else:
			var kv := float(vals[k]) * _card_k(cs[k], mods)
			nat.append(cs[k])
			all_sum += kv
			if k < own_n:
				sum += kv
	if nat.is_empty():
		return {}
	var base := roundi(sum + js * all_sum / nat.size())
	var the_suit := one_suit_of(nat)
	var one_suit := the_suit >= 0
	var faces := true
	var counts := {}
	var treats := 0
	var rule := String(mods.get("rule", ""))
	for c in nat:
		treats += 1 if c >= 64 else 0
		faces = faces and rank(c) >= FACE_RANK
		counts[rank(c)] = int(counts.get(rank(c), 0)) + 1
	var relics := int(counts.get(10, 0)) # (Relics are the 10s now)
	var cands: Array = []
	if n == 1:
		cands.append("single")
	var groups := counts.values()
	groups.sort()
	if counts.size() == 1 and n >= 2 and n <= 4:
		cands.append(["", "", "pair", "three", "four"][n])
	if counts.size() <= 2 and n == 4 and int(groups[-1]) <= 2:
		cands.append("two_pair")
	if counts.size() <= 2 and n == 5 and int(groups[-1]) <= 3:
		cands.append("full_house")
	if n >= 3 and counts.size() == nat.size():
		var rs: Array = counts.keys()
		rs.sort()
		var low_ace := mods.has("wheel") and counts.has(14)
		var span := n if mods.has("gap") else n - 1 # (the gap bridge: one rank may be missing)
		if int(rs[-1]) - int(rs[0]) <= span or (low_ace and int(rs[-2] if rs.size() > 1 else 1) - 1 <= span):
			cands.append("run%d" % n)
	if (n >= 4 or (n == 3 and mods.has("collector"))) and one_suit:
		cands.append("flush%d" % n)
	if n == 4 and counts.size() == 4 and counts.has(11) and counts.has(12) and counts.has(13) and counts.has(14):
		cands.append("court") # all four spices
	if rule == "no_pairs":
		cands.erase("pair")
		cands.erase("two_pair")
	elif rule == "five" and n < 5:
		cands = ["single"] if n == 1 else []
	if cands.is_empty():
		return {}
	var line: Array = mods.line if mods.has("line") else _line_of(mods)
	var best := {}
	for kind in cands:
		var row: Array = KINDS[kind]
		var m: float = 1.0 + (float(row[0]) - 1.0) * KIND_K
		var label_ := String(KIND_NAME[kind])
		if String(kind).begins_with("run") and one_suit:
			m *= SUITED_K
			label_ = "Straight flush" if n == 5 else "%s, one house" % label_
		var steps: Array = [[label_, "=", m]]
		if mods.has("haul") and (kind == "single" or kind == "pair"):
			steps.append(["Ossuren", "x", float(mods.haul)])
			m *= float(mods.haul)
		if kind == "pair" and mods.has("mirror"):
			m = 1.0 + (float(KINDS.three[0]) - 1.0) * KIND_K
			steps.append([part_name("mirror"), "=", m])
		for e: Array in line: # (the fitted parts, slot by slot: [the part shown, what it does, its amount])
			var add := 0.0
			var by := 1.0
			var set_: bool = String(kind) != "single"
			match String(e[1]):
				"broker", "berths", "hoard", "ledger", "streak", "furnace":
					add = float(e[2]) if set_ else 0.0
				"reliquary":
					add = float(e[2]) * relics if set_ else 0.0
				"finisher":
					add = float(e[2]) * treats if set_ else 0.0
				"fence":
					by = 1.0 if set_ else float(e[2])
				"mill":
					by = float(e[2]) if set_ and faces else 1.0
				"trio":
					by = float(e[2]) if int(mods.get("given", n)) == 3 else 1.0
				"charter_0", "charter_1", "charter_2", "charter_3":
					by = float(e[2]) if the_suit == 4 or the_suit == int(String(e[1]).substr(8)) else 1.0
			if add > 0.0:
				steps.append([part_name(e[0]), "+", add])
				m += add
			elif by != 1.0:
				steps.append([part_name(e[0]), "x", by])
				m *= by
		if kind != "single" and rule in ["no_pairs", "own", "five"]:
			steps.append([RULE_STEP, "x", float(RULE_K[rule])])
			m *= float(RULE_K[rule])
		elif rule == "one":
			var k1 := clampf(ONE_MOST / maxf(1.0, base * m), 1.0, float(RULE_K[rule]))
			steps.append([RULE_STEP, "x", k1])
			m *= k1
		var wanted := false
		if n >= 2:
			match String(want_.get("kind", "")):
				"suit":
					wanted = the_suit == 4 or the_suit == int(want_.suit)
				"rank":
					wanted = counts.has(int(want_.rank))
				"runs", "sets":
					wanted = String(row[1]) == want_.kind
				"faces":
					wanted = faces
		if wanted:
			var wk := float(mods.get("patron", WANT_K))
			steps.append(["Wanted here", "x", wk])
			m *= wk
		if own_n < n and TABLE_POW > 0.0 and not mods.has("shill"): # (cards off the table: the set's bonus is shared by all its cards, you are paid your cards' share)
			var share := pow(float(own_n) / n, TABLE_POW)
			var m2 := 1.0 + (m - 1.0) * share
			steps.append(["Your share", "x", m2 / m])
			m = m2
		var g := roundi(base * m)
		if best.is_empty() or g > int(best.gold):
			best = {"kind": kind, "base": base, "mult": m, "gold": g, "wanted": wanted, "steps": steps}
	if not best.is_empty():
		var each: Array = [] # (rounded so they sum to base)
		var run := 0.0
		var had := 0
		for k in own_n:
			run += all_sum / nat.size() if is_joker(cs[k]) else float(vals[k]) * _card_k(cs[k], mods)
			each.append(roundi(run) - had)
			had = roundi(run)
		if had != base:
			each[-1] = int(each[-1]) + base - had
		best.vals = each
	return best


const RULE_STEP := "The rule here" # the step's label for a port's rule


## What a card's value is multiplied by before any set: the ballast's low cards, the "low" rule's.
static func _card_k(c: int, mods: Dictionary) -> float:
	var k := 1.0
	var r := (c & 63) % 13 + 2
	if mods.has("ballast") and r <= BALLAST_TO:
		k *= BALLAST_K
	if String(mods.get("rule", "")) == "low":
		if r <= RULE_LOW_TO:
			k *= float(RULE_K.low)
		elif r >= FACE_RANK:
			k *= RULE_LOW_FACES
	return k


## The parts' steps for mods written by hand (no "line"): the order they had before slots counted.
static func _line_of(mods: Dictionary) -> Array:
	var out: Array = []
	for id in ["fence", "broker", "berths"]:
		if mods.has(id):
			out.append([id, id, float(mods[id])])
	if mods.has("reliquary"):
		out.append(["reliquary", "reliquary", 0.5])
	if mods.has("mill"):
		out.append(["mill", "mill", 1.5])
	for s in mods.get("charters", []):
		out.append(["charter_%d" % int(s), "charter_%d" % int(s), 1.3])
	return out


## The best way to sell these cards at once: {gold, melds: [{cards (indices into cs), table (indices into tcs), kind,
## base, mult, gold, wanted, steps}]}, every card in exactly one (a joker left alone sells for nothing and is in none).
## tcs / tvals: the cards free on the port's table and what each would sell for there. The sold cards make sets with
## them (the user, 2026-12-23: "When you sell it should combo with whats on the planet no?"; like the shared cards
## in Hold'em): a set has at least one of your cards and five at most, each table card joins one set at most, and
## only your cards are paid for (meld's own_n). Without tcs it is the old search over your cards alone.
static func partition(cs: Array, vals: Array, want_: Dictionary, mods := {}, tcs := [], tvals := []) -> Dictionary:
	if String(mods.get("rule", "")) == "one":
		return _one(cs, vals, mods)
	if not tcs.is_empty():
		return _joint(cs, vals, tcs, tvals, want_, mods)
	if cs.size() <= EXACT_UP_TO:
		return _exact(cs, vals, want_, mods)
	return _greedy(cs, vals, want_, mods)


## The "one card" rule: the card that pays most, at the rule's multiplier; the others make nothing (RunState.quote refuses
## a deal of more than one).
static func _one(cs: Array, vals: Array, mods: Dictionary) -> Dictionary:
	var out: Array = []
	var best := {}
	for k in cs.size():
		var r := meld([cs[k]], [vals[k]], {}, mods)
		if not r.is_empty() and (best.is_empty() or int(r.gold) > int(best.gold)):
			r.cards = [k]
			r.table = []
			best = r
	if best.is_empty():
		return {"gold": 0, "melds": []}
	out.append(best)
	return {"gold": int(best.gold), "melds": out}


static func _exact(cs: Array, vals: Array, want_: Dictionary, mods: Dictionary) -> Dictionary:
	var n := cs.size()
	if n == 0:
		return {"gold": 0, "melds": []}
	var full := (1 << n) - 1
	var mel := {}
	for m in range(1, full + 1):
		var bits := 0
		var x := m
		while x != 0:
			bits += 1
			x &= x - 1
		if bits > 5:
			continue
		var sub: Array = []
		var sv: Array = []
		for k in n:
			if m & (1 << k):
				sub.append(cs[k])
				sv.append(vals[k])
		var r := meld(sub, sv, want_, mods)
		if not r.is_empty():
			mel[m] = r
	var keys: Array = mel.keys()
	var best := PackedInt64Array()
	best.resize(full + 1)
	var pick := PackedInt64Array()
	pick.resize(full + 1)
	for m in range(1, full + 1):
		var low := m & -m
		var b: int = best[m & ~low]
		var bp := 0
		for mm: int in keys:
			if (mm & low) and (mm & m) == mm:
				var v: int = int(mel[mm].gold) + best[m & ~mm]
				if v > b:
					b = v
					bp = mm
		best[m] = b
		pick[m] = bp
	var out: Array = []
	var m := full
	while m != 0:
		var mm: int = pick[m]
		if mm == 0:
			m &= ~(m & -m)
			continue
		var r: Dictionary = mel[mm].duplicate()
		r.cards = []
		for k in n:
			if mm & (1 << k):
				r.cards.append(k)
		out.append(r)
		m &= ~mm
	return {"gold": best[full], "melds": out}


## partition with the table's cards (tcs): every set the pooled cards can make with at least one of yours (by rank,
## two pairs and full houses, runs, flushes, the four spices), each kept only if it pays more than its own cards sold
## alone; then the best packing of them (each of your cards in one set at most, each table card too), searched
## exactly over your cards and the table cards left (memoised). Your other cards sell alone.
static func _joint(cs: Array, vals: Array, tcs: Array, tvals: Array, want_: Dictionary, mods: Dictionary) -> Dictionary:
	var n := cs.size()
	var pool: Array = cs.duplicate()
	var pv: Array = vals.duplicate()
	var tmap: Array = [] # pool index - n -> index into tcs
	for k in tcs.size():
		if not is_joker(tcs[k]):
			pool.append(tcs[k])
			pv.append(tvals[k])
			tmap.append(k)
	var single: Array = []
	for k in n:
		var r := meld([cs[k]], [vals[k]], want_, mods)
		single.append(0 if r.is_empty() else int(r.gold))
	var cands := _joint_sets(pool, n, mods)
	var so := PackedInt64Array() # each kept set: own mask, table mask, gain over its cards sold alone
	var st := PackedInt64Array()
	var sg := PackedInt64Array()
	var sm: Array = []
	for idx: Array in cands:
		var own: Array = []
		var tab: Array = []
		var sub: Array = []
		var sv: Array = []
		var alone := 0
		var om := 0
		var tm := 0
		for k: int in idx:
			if k < n:
				own.append(k)
				sub.append(pool[k])
				sv.append(pv[k])
				alone += int(single[k])
				om |= 1 << k
		for k: int in idx:
			if k >= n:
				tab.append(int(tmap[k - n]))
				sub.append(pool[k])
				sv.append(pv[k])
				tm |= 1 << (k - n)
		var r := meld(sub, sv, want_, mods, own.size())
		if r.is_empty() or int(r.gold) <= alone:
			continue
		r.cards = own
		r.table = tab
		so.append(om)
		st.append(tm)
		sg.append(int(r.gold) - alone)
		sm.append(r)
	var by_low: Array = [] # per own card: the kept sets whose lowest own card it is
	for k in n:
		by_low.append(PackedInt32Array())
	var active := 0
	for i in so.size():
		var low := so[i] & -so[i]
		var b := 0
		while (1 << b) != low:
			b += 1
		by_low[b].append(i)
		active |= so[i]
	var memo := {}
	var pick := {}
	var all_t := (1 << (pool.size() - n)) - 1
	_pack(active, all_t, n, by_low, so, st, sg, memo, pick)
	var out: Array = []
	var total := 0
	var om := active
	var tm := all_t
	var in_set := 0
	while om != 0:
		var i := int(pick.get(om | (tm << n), -1))
		if i < 0:
			om &= ~(om & -om)
			continue
		var r: Dictionary = (sm[i] as Dictionary).duplicate()
		out.append(r)
		total += int(r.gold)
		in_set |= so[i]
		om &= ~so[i]
		tm &= ~st[i]
	for k in n:
		if not (in_set & (1 << k)) and not is_joker(cs[k]):
			var r := meld([cs[k]], [vals[k]], want_, mods)
			r.cards = [k]
			r.table = []
			out.append(r)
			total += int(r.gold)
	return {"gold": total, "melds": out}


static func _pack(om: int, tm: int, n: int, by_low: Array, so: PackedInt64Array, st: PackedInt64Array, sg: PackedInt64Array, memo: Dictionary, pick: Dictionary) -> int:
	if om == 0:
		return 0
	var key := om | (tm << n)
	if memo.has(key):
		return memo[key]
	var low := om & -om
	var b := 0
	while (1 << b) != low:
		b += 1
	var best := _pack(om & ~low, tm, n, by_low, so, st, sg, memo, pick) # (this card sold alone)
	var bp := -1
	for i: int in by_low[b]:
		var o := so[i]
		var t := st[i]
		if (o & om) == o and (t & tm) == t:
			var v := sg[i] + _pack(om & ~o, tm & ~t, n, by_low, so, st, sg, memo, pick)
			if v > best:
				best = v
				bp = i
	memo[key] = best
	if bp >= 0:
		pick[key] = bp
	return best


## Every group of pooled cards (pool indices; the first n are yours) that could be a set, with one of yours at least.
static func _joint_sets(pool: Array, n: int, mods: Dictionary) -> Array:
	var out: Array = []
	var seen := {}
	var by_rank := {}
	var by_suit := {}
	var jk: Array = []
	for k in pool.size():
		var c: int = pool[k]
		if is_joker(c):
			jk.append(k)
			continue
		if not by_rank.has(rank(c)):
			by_rank[rank(c)] = []
		by_rank[rank(c)].append(k)
		for s in 4:
			if is_suit(c, s):
				if not by_suit.has(s):
					by_suit[s] = []
				by_suit[s].append(k)
	var add := func(idx: Array) -> void:
		var m := 0
		var mine := false
		for k: int in idx:
			m |= 1 << k
			mine = mine or k < n
		if mine and idx.size() >= 2 and idx.size() <= 5 and not seen.has(m):
			seen[m] = true
			out.append(idx)
	var twos := {}
	var threes := {}
	for r in by_rank:
		var g: Array = by_rank[r]
		for sub: Array in _subsets(g, 1, 4):
			for j in range(0, mini(jk.size(), 4 - sub.size()) + 1):
				add.call(sub + jk.slice(0, j))
		twos[r] = _subsets(g, 2, 2)
		threes[r] = _subsets(g, 3, 3)
	var rs: Array = by_rank.keys()
	for a in rs:
		for b in rs:
			if a == b:
				continue
			if int(a) < int(b):
				for x: Array in twos[a]:
					for y: Array in twos[b]:
						add.call(x + y)
			for x: Array in threes[a]:
				for y: Array in twos[b]:
					add.call(x + y)
	var lines: Array = [] # rank sequences a run may use
	for L in range(3, 6):
		for lo in range(2, 16 - L):
			lines.append(range(lo, lo + L))
		if mods.has("gap"): # (one rank missing inside)
			for lo in range(2, 15 - L):
				for skip in range(1, L):
					lines.append(range(lo, lo + skip) + range(lo + skip + 1, lo + L + 1))
		if mods.has("wheel"):
			lines.append([14] + range(2, L + 1))
	lines.append([11, 12, 13, 14]) # (the four spices, also a run of four)
	for line: Array in lines:
		_runs_into(line, 0, [], jk.size(), by_rank, jk, add)
	var lo_f := 3 if mods.has("collector") else 4
	for s in by_suit:
		for sub: Array in _subsets(by_suit[s], lo_f, 5):
			add.call(sub)
	return out


static func _runs_into(line: Array, at: int, got: Array, jokers: int, by_rank: Dictionary, jk: Array, add: Callable) -> void:
	if at == line.size():
		add.call(got)
		return
	for k: int in by_rank.get(int(line[at]), []):
		_runs_into(line, at + 1, got + [k], jokers, by_rank, jk, add)
	if jokers > 0:
		_runs_into(line, at + 1, got + [jk[jk.size() - jokers]], jokers - 1, by_rank, jk, add)


static func _subsets(g: Array, lo: int, hi: int) -> Array:
	var out: Array = []
	var m := g.size()
	for bits in range(1, 1 << m):
		var c := 0
		var x := bits
		while x != 0:
			c += 1
			x &= x - 1
		if c < lo or c > hi:
			continue
		var sub: Array = []
		for k in m:
			if bits & (1 << k):
				sub.append(g[k])
		out.append(sub)
	return out


## Many cards (a big hold sold at once): take the best likely set, again and again, then the rest one by one.
## Likely sets: same-rank groups (and two pairs / full houses of the two best), runs (one card a rank, one suit or
## any), and each suit's best four and five. Not always the very best grouping, but close and fast.
static func _greedy(cs: Array, vals: Array, want_: Dictionary, mods: Dictionary) -> Dictionary:
	var left: Array = range(cs.size())
	var out: Array = []
	var total := 0
	while true:
		var best := {}
		var best_gain := 0.0
		for idx: Array in _likely(cs, vals, left):
			var sub: Array = []
			var sv: Array = []
			var single := 0.0
			for k in idx:
				sub.append(cs[k])
				sv.append(vals[k])
				single += float(vals[k])
			var r := meld(sub, sv, want_, mods)
			if r.is_empty():
				continue
			var gain := float(r.gold) - single
			if gain > best_gain:
				best_gain = gain
				best = r.duplicate()
				best.cards = idx
		if best.is_empty():
			break
		out.append(best)
		total += int(best.gold)
		for k in best.cards:
			left.erase(k)
	for k in left:
		if not is_joker(cs[k]):
			var r := meld([cs[k]], [vals[k]], want_, mods)
			r.cards = [k]
			out.append(r)
			total += int(r.gold)
	return {"gold": total, "melds": out}


static func _likely(cs: Array, vals: Array, left: Array) -> Array:
	var out: Array = []
	var by_rank := {}
	var by_suit := {}
	var jokers: Array = []
	for k in left:
		var c: int = cs[k]
		if is_joker(c):
			jokers.append(k)
			continue
		if not by_rank.has(rank(c)):
			by_rank[rank(c)] = []
		by_rank[rank(c)].append(k)
		for s in 4:
			if is_suit(c, s):
				if not by_suit.has(s):
					by_suit[s] = []
				by_suit[s].append(k)
	var dear := func(a: int, b: int) -> bool: return float(vals[a]) > float(vals[b])
	var groups: Array = []
	for r in by_rank:
		var g: Array = by_rank[r]
		g.sort_custom(dear)
		for n in range(2, mini(g.size(), 4) + 1):
			out.append(g.slice(0, n))
		if not jokers.is_empty() and g.size() < 4:
			out.append(g.slice(0, mini(g.size(), 3)) + [jokers[0]])
		if g.size() >= 2:
			groups.append(g)
	groups.sort_custom(func(a: Array, b: Array) -> bool: return a.size() > b.size())
	if groups.size() >= 2:
		out.append(groups[0].slice(0, 2) + groups[1].slice(0, 2))
		if groups[0].size() >= 3:
			out.append(groups[0].slice(0, 3) + groups[1].slice(0, 2))
	for s in by_suit:
		var g: Array = by_suit[s]
		g.sort_custom(dear)
		if g.size() >= 4:
			out.append(g.slice(0, 4))
		if g.size() >= 5:
			out.append(g.slice(0, 5))
	for one_suit in [-1, 0, 1, 2, 3]:
		for start in range(2, 13):
			for n in range(3, 6):
				var idx: Array = []
				var ok := true
				for r in range(start, start + n):
					var pickk := -1
					for k: int in by_rank.get(r, []):
						if one_suit >= 0 and not is_suit(cs[k], one_suit):
							continue
						if pickk < 0 or float(vals[k]) > float(vals[pickk]):
							pickk = k
					if pickk < 0:
						ok = false
						break
					idx.append(pickk)
				if ok:
					out.append(idx)
	return out


## Would card c make a set with the hand? "" or the kind it would make: "three", "run", "flush", "pair" (the gentle
## mark on a port's card).
static func completes(hand: Array, c: int) -> String:
	if is_joker(c):
		return "any" if not hand.is_empty() else ""
	var same_rank := 0
	var same_suit := 0
	var ranks := {}
	for h in hand:
		if is_joker(h):
			continue
		if rank(h) == rank(c):
			same_rank += 1
		if suit(h) == suit(c) or treat(h) == WILD or treat(c) == WILD:
			same_suit += 1
		ranks[rank(h)] = true
	if same_rank >= 2:
		return "three"
	var r := rank(c)
	for lo in range(r - 2, r + 1):
		if lo < 2 or lo + 2 > 14:
			continue
		var ok := true
		for x in range(lo, lo + 3):
			if x != r and not ranks.has(x):
				ok = false
		if ok:
			return "run"
	if same_suit >= 3:
		return "flush"
	if same_rank >= 1:
		return "pair"
	return ""
