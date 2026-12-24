class_name EncounterLines
## Every word the encounter box says (the user, 2026-12-22: "the encounters shouldnt just have a check or x button, we
## should have a character text box say something, or the game narrator describes the event and your options").
## One table: LINES[kind][voice] is a list of variants, picked at random so repeats differ. Voices: "pirate", each
## house by its system's name (traders of that house), "trader" (Sol, the core, anyone else) and "narrator" (nobody
## there). Traders speak for the faction holding their system (Data.FACTIONS: Ossuren, Vael, Karst, Nacre, since the
## user's "only 4 factions", 2026-12-23) or the throne (Corith); the sworn houses' own rows (Aurelline, Verdane, Sable,
## Rhime, Solenne, Rusk, Lirr, Astrel) are kept but no longer spoken. A missing voice falls back to "trader". Placeholders: {demand} {good} {q} {total} {port} {days} {got}.
## Choice labels and their reasons are in CHOICES and REASONS. Tone: plain, dry, a bit strange; at most three short
## sentences a box. Words and names are Claude's.

const LINES := {
	# ---- a rival's envoy offers a bribe to switch sides (Main.meet_envoy; the user, 2026-12-23: "Maybe they can try to
	# bribe you to switch sides mid game via event"). {gift} what they give, {side} the side you fly for now.
	"envoy_offer": {
		"Ossuren": ["The road is long and {side} won't walk it with you. Ride with us: {gift}, and kin for life.",
			"We remember who carries for us. Carry for Ossuren and {gift} is yours."],
		"Vael": ["Still water, clear terms: {gift}, and you fly under Vael from today.",
			"{side} will drown in its own wake. Come to Vael. {gift}."],
		"Karst": ["Karst pays for results. {gift}. Fly for us.", "{side} is losing. Switch. {gift}. Decide."],
		"Nacre": ["Darling, {side} can't afford you. We can: {gift}.", "Nacre collects the best. {gift}, if you'll wear our pearl."],
	},
	"envoy_taken": {
		"Ossuren": ["Welcome, kin.", "Ride on."], "Vael": ["Welcome to the water.", "Calm seas."],
		"Karst": ["Good. Report to Siwa.", "Done."], "Nacre": ["Lovely. Wear it well.", "A fine choice."],
	},
	"envoy_refused": {
		"Ossuren": ["The road remembers.", "Your loss."], "Vael": ["The current turns. We'll see.", "As you like."],
		"Karst": ["Noted.", "Mistake."], "Nacre": ["How dreary.", "Pity."],
	},
	"envoy_along": {
		"Ossuren": ["Sell one hand in our space. Quietly.", "One hand for us. Nobody needs to know."],
		"Vael": ["One set in Vael's space, and we never spoke.", "A single hand for us. Keep it quiet."],
		"Karst": ["One hand in our space. Then we're square.", "Sell a set for us. Then forget us."],
		"Nacre": ["Just one little set for Nacre. Our secret.", "Sell one hand our way, darling. Hush."],
	},
	# ---- a faction patrol (Main.meet_patrol, by run.patrol_mood): an inspection, or an attack
	"patrol_stop": {
		"Ossuren": ["Hold there, carrier. Open your hold to the road's wardens.", "Ossuren patrol. Cut your drive and show us what you carry."],
		"Vael": ["Vael patrol. Drift and open your hold. This won't take long.", "Still your engines. We look, then you go."],
		"Karst": ["Karst patrol. Stop. Open the hold.", "Inspection. Comply."],
		"Nacre": ["Darling, a little look in your hold. Indulge us.", "Nacre patrol. Open up, and we'll be quick."],
	},
	"patrol_clean": {
		"Ossuren": ["Clean. Ride on.", "Nothing. The road is yours."], "Vael": ["Clear water. Go.", "Nothing here. Calm seas."],
		"Karst": ["Clean. Move.", "Nothing. Go."], "Nacre": ["Spotless. How dull.", "Nothing at all. Off you go."],
	},
	"patrol_found": {
		"Ossuren": ["Contraband. We keep it, and we remember you.", "Smuggling on our road. It's ours now."],
		"Vael": ["That sinks here. We'll note your name.", "Contraband. Taken, and written down."],
		"Karst": ["Contraband. Seized. Logged.", "Confiscated. Don't do it again."],
		"Nacre": ["Naughty. We'll keep that.", "Contraband, darling. Ours now, and we'll talk about you."],
	},
	"patrol_refused": {
		"Ossuren": ["The road remembers who wouldn't open.", "Go, then. We won't forget."],
		"Vael": ["As you like. The current carries word.", "Noted. Fly on."],
		"Karst": ["Refusal logged.", "Noted. Leave."], "Nacre": ["How rude. We'll remember.", "Pity. Everyone will hear."],
	},
	"patrol_attack": {
		"Ossuren": ["You've no friends on this road. Weapons free.", "Ossuren patrol. You're done flying here."],
		"Vael": ["You're not welcome in Vael's water. Open fire.", "Vael patrol. Drown them."],
		"Karst": ["Target confirmed. Fire.", "Karst patrol. Engage."],
		"Nacre": ["We did warn you, darling. Fire.", "Nacre patrol. Make it pretty."],
	},
	"patrol_call": {
		"Ossuren": ["Ossuren patrol: hold for inspection"], "Vael": ["Vael patrol: drift and wait"],
		"Karst": ["Karst patrol: stop"], "Nacre": ["Nacre patrol: a moment, darling"],
	},
	"patrol_ran": {
		"Ossuren": ["Ossuren will remember that"], "Vael": ["Vael noted your run"],
		"Karst": ["Karst logged your run"], "Nacre": ["Nacre saw you run"],
	},
	"patrol_fold": {
		"Ossuren": ["Run, then. The road is long.", "The road will bring you back."],
		"Vael": ["Gone under. You'll surface.", "The current will find you."],
		"Karst": ["Target lost. Logged.", "Coward. Noted."],
		"Nacre": ["Leaving so soon, darling?", "How rude. We weren't finished."],
		"Corith": ["The Throne is patient.", "Noted. There is nowhere far enough."],
	},
	"patrol_fight": {"narrator":["Their guns come round.", "They break formation to attack."]},
	# ---- the start: a word from your side (Main.start_run)
	"oath": {
		"Ossuren": ["Kin carries kin. Fly far.", "The road is yours. Bring it home."],
		"Vael": ["Calm hands, clear water. Go.", "Vael flies with you."],
		"Karst": ["Work hard. Win.", "Karst expects results."],
		"Nacre": ["Make us proud, darling.", "Shine for Nacre."],
	},
	# ---- pirates meet you (Main.meet_pirates)
	"pirate_meet": {"pirate": [
		"Cut your engines. {demand} and you go on your way. We don't need the hull.",
		"You're heavy and slow. {demand} in coin, and nobody has to aim.",
		"Nice carrier. Shame to open it. {demand}.",
		"We've sat out here for days. Pay {demand} and make it worth it.",
		"Lane tax. {demand}. Don't ask who set it.",
	]},
	"pirate_paid": {"pirate": ["Pleasure. Fly straight.", "Counted. Go.", "See? Nobody got hurt.", "Come back richer."]},
	"pirate_fight": {"pirate": ["Your choice.", "Guns out, then.", "Shame about the paint.", "Wrong answer."]},
	"pirate_fold": {"pirate": ["Hey, wait—", "Coward's drive. Fine.", "We'll be here."]},

	# ---- a trader buys what you carry (Main.meet_trader)
	"trader_buys": {
		"trader": ["I'll take your {good}. {total} for all {q}.", "Buying {good}. {total} for the {q} you've got."],
		"Vael": ["Your {good} sits well in our tanks. {total} for all {q}. We don't haggle; it clouds the water.",
			"We will take the {q} {good} off you for {total}. Patience is cheaper than ports."],
		"Ossuren": ["Kin need {good}. {q} of yours for {total}, and a song about you on the road.",
			"We carry everything twice. {total} for your {q} {good}."],
		"Aurelline": ["Darling, that {good} is wasted on a hauler. {total} for the lot.",
			"{total} for your {q} {good}. Don't count it in front of me, it's vulgar."],
		"Karst": ["{q} {good}. {total}. Yes or no.", "Quota's short. Your {good} closes it. {total}."],
		"Verdane": ["We could grow something with your {good}. {total} for all {q}.", "The vaults are hungry. {q} {good} for {total}?"],
		"Sable": ["We'll take the {good}. {total}. Don't mention us.", "{q} {good}. {total}. This channel closes afterwards."],
		"Rhime": ["Cold out here. {good} helps. {total} for {q}.", "{total} for your {q} {good}. Talk fast, the hull's icing."],
		"Solenne": ["The light wants your {good}. {total} for all {q}.", "{q} {good} for {total}. Bless your engines."],
		"Rusk": ["{q} {good}? {total}, no questions. We used to be you. Sort of.", "I'll give {total} for the {good}. Honest money. Mostly."],
		"Lirr": ["Your {good}: {q} units, {total}. Exact.", "{total} for {q} {good}. We measured twice."],
		"Nacre": ["That {good} is still alive, a little. {total} for {q}.", "We'll grow something from your {good}. {total}."],
		"Astrel": ["By our charts you carry {q} {good}. {total}.", "{total} for your {good}. We timed the offer to the second."],
		"Corith": ["The Throne requires {good}. {total} for {q}. This is a courtesy.", "{q} {good} for {total}. You may thank the line."],
	},
	# ---- a trader sells a good cheap
	"trader_sells": {
		"trader": ["{q} {good}, cheap. {total}.", "Got too much {good}. {q} for {total}."],
		"Vael": ["{q} {good}, still sealed. {total}. Clean, as everything is.", "Spare {good}, {q} of them. {total}, and the water stays calm between us."],
		"Ossuren": ["Found {q} {good} in a wreck past the dunes. {total}. The dead don't mind.", "{q} {good}, a little sandy. {total}."],
		"Aurelline": ["A surplus of {good}, {q} crates. {total}, which is practically charity.", "{q} {good}, gilt seals and all. {total}."],
		"Karst": ["Overrun at the foundry. {q} {good}, {total}.", "{q} {good}. {total}. Loading takes ninety seconds."],
		"Verdane": ["Too much {good} this season. {q} for {total}. Take it before it sprouts.", "{q} {good}, packed in moss. {total}."],
		"Sable": ["{q} {good}. {total}. No manifest.", "You need {good}. We have {q}. {total}."],
		"Rhime": ["{q} {good}, frozen solid. {total}. Thaws in a week.", "Spare {good}. {q} for {total}. We're digging back down."],
		"Solenne": ["{q} {good}, sun-dried. {total}. It glows a little; that's normal.", "{total} for {q} {good}. Radiance is dear, but not this."],
		"Rusk": ["{q} {good}, fell off something. {total}.", "{total} for {q} {good}. Legal now. Got a stamp and everything."],
		"Lirr": ["{q} {good}, graded and cut. {total}.", "{q} {good} at {total}. The price is precise. Please don't round it."],
		"Nacre": ["{q} {good}, freshly grown. {total}. Don't open the lids.", "We grew too much {good}. {q} for {total}."],
		"Astrel": ["{q} {good}, catalogued. {total}.", "Spare {good}, {q} units. {total}. The stars say it's fair. Roughly."],
		"Corith": ["Imperial surplus. {q} {good}, {total}.", "{q} {good} at {total}, by leave of the Throne."],
	},
	# ---- the same two when the good is Labor (crews and contracts for hire, not crates; `line` picks these by {good})
	"trader_buys_labor": {
		"trader": ["I need hands. {total} for your {q} contracts.", "{q} crews on your books. {total} for the lot."],
		"Vael": ["Our pumps want tending. {total} for the {q} contracts you hold.", "{q} crews, signed over quietly. {total}."],
		"Ossuren": ["Kin are short of hands on the road. {total} for your {q} contracts.", "We'll take your {q} crews. {total}. They ride with us."],
		"Karst": ["{q} contracts. {total}. The pits start at dawn.", "Quota's short of hands. {total} for {q}."],
		"Nacre": ["Our gardens need careful hands. {total} for {q} contracts.", "{q} crews, darling. {total}. They'll be fed."],
	},
	"trader_sells_labor": {
		"trader": ["{q} contracts, signed. {total}.", "Crews for hire, {q} of them. {total}."],
		"Vael": ["{q} contracts, sealed and witnessed. {total}.", "Spare crews, {q}. {total}. They keep their word."],
		"Ossuren": ["{q} crews off a finished dig. {total}.", "{q} contracts, hands that know the road. {total}."],
		"Karst": ["{q} contracts from the foundry rolls. {total}.", "{q} crews. {total}. Shifts start when they land."],
		"Nacre": ["{q} contracts, freshly signed. {total}.", "Spare hands, {q} crews. {total}."],
	},
	# ---- a lane trader shows its real hand (Main.meet_lane_trader); {want} what it is collecting
	"lane_offer": {
		"trader": ["This is what I carry. I'm after {want}.", "Have a look. Anything with {want}, I pay well.",
			"Cards for cards, gold for cards. I'm collecting {want}."],
		"Ossuren": ["Kin, see what the road gave me. I'm after {want}.", "We carry far. I'm gathering {want}."],
		"Vael": ["Calmly now: my hand. I seek {want}.", "Look, then choose. What I need is {want}."],
		"Karst": ["Hand's open. I want {want}.", "Buy or sell. I collect {want}."],
		"Nacre": ["A small collection, darling. I adore {want}.", "Do look. I'm gathering {want}."],
	},
	"trader_deal": {
		"trader": ["Good trade.", "Pleasure."],
		"Vael": ["Done. Go quietly."], "Ossuren": ["The road remembers."], "Aurelline": ["Lovely. Mind the gold leaf."],
		"Karst": ["Logged."], "Verdane": ["Plant it somewhere, if you can."], "Sable": ["We were never here."],
		"Rhime": ["Keep warm."], "Solenne": ["Shine on."], "Rusk": ["Pleasure doing legal business."], "Lirr": ["Correct."],
		"Nacre": ["Feed it if it asks."], "Astrel": ["Logged, ship time."], "Corith": ["Order is served."],
	},
	"trader_no": {
		"trader": ["Fair enough.", "Another time."],
		"Vael": ["As you like. The tide comes back."], "Ossuren": ["Then the road is long. Go well."],
		"Aurelline": ["Pity. You'd have looked rich."], "Karst": ["Logged."], "Verdane": ["It keeps. So do we."],
		"Sable": ["Forget this frequency."], "Rhime": ["Suit yourself. We'll hold."], "Solenne": ["The sun rises anyway."],
		"Rusk": ["Your loss, friend."], "Lirr": ["Noted. To the third decimal."], "Nacre": ["It will be fine without you."],
		"Astrel": ["We'll note the time you said no."], "Corith": ["This will be remembered. Probably not."],
	},

	# ---- nobody there: the narrator
	"wreck": {"narrator": [
		"A hull turns slowly, lights out. Its hold is open to space.",
		"A drifting pod, scorched on one side, sealed on the other.",
		"A weak signal leads to a dead ship. The signal stops when you arrive.",
		"Half a freighter. The other half is nowhere you can see.",
	]},
	"wreck_take": {"narrator": ["You pull what's left aboard: {got}.", "Its hold gives up {got}.", "Under the frost: {got}."]},
	"wreck_leave": {"narrator": ["You leave it turning.", "Some things are better left where they are.", "It drifts on behind you."]},
	"dry": {"narrator": [
		"The spice tank is empty. The engines cough and go quiet.",
		"Dry. Reserve thrust only, and there isn't much of it.",
		"Dry. No spice in the hand to burn. Reserve thrust only.",
	]},
	"tow_yes": {"narrator": ["A tug answers. {days} days later you are at {port}.", "Towed in to {port}, slowly. {days} days."]},
	"tow_no": {"narrator": ["You crawl on, on reserve thrust.", "Slow, but moving."]},
	"wrecked": {"narrator": [
		"The shield is gone and the next shot finds you. The ship goes dark, and the cards with it.",
		"Alarms, then nothing. Dead in space, and the hand is gone.",
	]},
	# ---- the highliners' keeper (Gates: the first toll of a run, refusals); placeholder names, a dry official voice
	"toll_hail": {"keeper": [
		"Highliner to {dest}. Toll {toll}, taken as you cross. After this, crossings bill themselves.",
		"Passage to {dest}: {toll}. Pay, or turn away at no charge.",
		"This highliner runs to {dest}. Toll {toll}. Your account opens on payment.",
	]},
	"toll_paid": {"keeper": ["Noted. Keep to the axis.", "Account open. Proceed.", "Cleared. Mind the walls."]},
	"toll_away": {"keeper": ["Noted. The mouth is closed to you.", "No charge. The long way is open.", "Closed. Safe travels."]},
	"toll_short": {"keeper": ["Toll {toll}. Funds short. Closed.", "{toll} required. Closed.", "Short of {toll}. Closed."]},
	"tube_gone": {"keeper": ["Highliner departed. Route redrawn.", "That highliner has moved on. New route.", "Departed. Route redrawn."]},
	"wrecked_ok": {"narrator": ["A salvage tug finds you. {days} days later, {port}.",
		"Towed to {port} after {days} days, running again."]},
}

## Who is talking: a name per voice (one picked at random). Officers have their own ("<house> patrol"): a name is one
## person and always sounds the same (Voice.traits).
const NAMES := {
	"pirate": ["Vesk", "Old Marro", "Teeth", "Annick", "Dray", "Holloway"],
	"trader": ["Pell", "Ostrander", "Ima Kade", "Brannoch", "Sefa"],
	"Vael": ["Ione", "Merrow"], "Ossuren": ["Hadda", "Kith"], "Aurelline": ["Lady Cressa", "Danto"],
	"Karst": ["Foreman Ruhl", "K-11"], "Verdane": ["Moss", "Elder Tamsk"], "Sable": ["No name given", "The voice"],
	"Rhime": ["Drillmaster Oke", "Siv"], "Solenne": ["Sister Aure", "Halo"], "Rusk": ["Bo", "Rattle"],
	"Lirr": ["Facet", "Cutter Vey"], "Nacre": ["Shell", "Doctor Ume"], "Astrel": ["Navigator Ossa", "Orrin"],
	"Corith": ["Herald of the Throne", "Prefect Calde"],
	"keeper": ["Keeper Anse", "Tollmaster Wey", "Keeper Nine"],
	"Ossuren patrol": ["Warden Tull", "Oska"], "Vael patrol": ["Captain Sele", "Rill"],
	"Karst patrol": ["Sergeant Dorn", "K-40"], "Nacre patrol": ["Captain Ovie", "Lustre"],
}

## The choices' words, written as what you do.
const CHOICES := {
	"pay": "Pay {demand}", "fight": "Fight", "fold": "Fold away",
	"sell": "Sell {q} {good}", "keep": "Keep it", "buy": "Buy {q} {good}", "no": "No thanks",
	"board": "Board the wreck", "leave": "Leave it",
	"tow": "Tow to {port}", "crawl": "Crawl on", "go_on": "Go on",
	"toll_pay": "Pay {toll}", "turn_away": "Turn away",
	"lane_buy": "{card}", "lane_sell": "Sell {card}", "done": "Done", "swap": "Trade cards",
	"switch": "Join {f}", "refuse": "Refuse", "along": "One hand for them",
	"submit": "Open the hold", "refuse_inspection": "Refuse",
}
## Why a choice can't be taken (shown beside it, dimmed).
const REASONS := {
	"gold": "Not enough gold", "hold": "Hold full", "no_fold": "No fold drive", "dry": "Tank empty",
}


## One of kind's lines in voice v (else the traders' or the only voice there is), filled from vars.
static func line(kind: String, v: String, rng: RandomNumberGenerator, vars := {}) -> String:
	if String(vars.get("good", "")) == "Labor" and LINES.has(kind + "_labor"):
		kind += "_labor"
	var table: Dictionary = LINES.get(kind, {})
	var list: Array = table.get(v, table.get("trader", []))
	if list.is_empty() and table.size() > 0:
		list = table.values()[0]
	if list.is_empty():
		return ""
	return fill(String(list[rng.randi_range(0, list.size() - 1)]), vars)


static func name_for(v: String, rng: RandomNumberGenerator) -> String:
	var list: Array = NAMES.get(v, NAMES.get(v.trim_suffix(" patrol"), NAMES["trader"]))
	return String(list[rng.randi_range(0, list.size() - 1)])


## Lane trader i's own name: the same at every meeting (so they always sound the same).
static func trader_name(v: String, i: int) -> String:
	var list: Array = NAMES.get(v, NAMES["trader"])
	return String(list[posmod(i, list.size())])


static func choice(key: String, vars := {}) -> String:
	return fill(String(CHOICES.get(key, key)), vars)


static func fill(s: String, vars: Dictionary) -> String:
	for k in vars:
		s = s.replace("{%s}" % k, str(vars[k]))
	return s
