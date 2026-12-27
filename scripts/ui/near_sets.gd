class_name NearSets
extends RefCounted
## Strong sets the hand is one card short of (the coordinator's brief, 2026-12-23: bots that plan for big hands make
## two or three a run, so the player should see them coming). Five draws:
##   three of a kind  -> four of a kind (that rank, any faction)
##   two pair         -> full house (either rank)
##   four of a run    -> run of five (the missing rank; one faction when the four share it: a straight flush)
##   four of a flush  -> flush of five (that faction, any rank)
##   three spices     -> all four (the missing spice)
## Each is priced by the rules' own sums (Cards.meld at base values, with the fitted parts), so the multiplier shown
## is the one the set would pay. The hand views draw the missing card as a ghost beside its fellows (Ghost); the
## planet's table and a trader's row give a card that would complete one a small glint (Glint). Jokers are left out.
## Which draws count and how they are shown are Claude's picks.

const MOST := 2


## Up to `most` draws, best multiplier first: {kind, mult, cards: [indices into hand], need: [{rank, suit}],
## show: {ranks: [..], suit}}. need: what completes it (rank 0 any rank, suit -1 any faction); show: what the ghost
## draws (ranks empty for a flush, suit -1 when the faction does not matter).
static func find(hand: Array, mods := {}, most := MOST) -> Array:
	var by_rank := {}
	var by_suit := {}
	for i in hand.size():
		var c: int = hand[i]
		if Cards.is_joker(c):
			continue
		var r := Cards.rank(c)
		if not by_rank.has(r):
			by_rank[r] = []
		by_rank[r].append(i)
		for s in 4:
			if Cards.is_suit(c, s):
				if not by_suit.has(s):
					by_suit[s] = []
				by_suit[s].append(i)
	var dear := func(a: int, b: int) -> bool: return Cards.base_value(int(hand[a])) > Cards.base_value(int(hand[b]))
	var out: Array = []
	# three of a kind to four
	for r: int in by_rank:
		var g: Array = by_rank[r]
		if g.size() == 3:
			_add(out, hand, g, [{"rank": r, "suit": -1}], {"ranks": [r], "suit": -1}, Cards.make(_other_suit(hand, g), r), mods)
	# two pair to a full house (not with a three already in hand: that is a full house or a four's draw)
	var pairs: Array = []
	var trips := false
	for r: int in by_rank:
		if (by_rank[r] as Array).size() == 2:
			pairs.append(r)
		elif (by_rank[r] as Array).size() >= 3:
			trips = true
	if pairs.size() >= 2 and not trips:
		pairs.sort_custom(func(a: int, b: int) -> bool: return a > b)
		var r1: int = pairs[0]
		var r2: int = pairs[1]
		var g: Array = (by_rank[r1] as Array) + (by_rank[r2] as Array)
		_add(out, hand, g, [{"rank": r1, "suit": -1}, {"rank": r2, "suit": -1}], {"ranks": [r1, r2], "suit": -1},
			Cards.make(_other_suit(hand, by_rank[r1]), r1), mods)
	# three spices to all four
	var spices: Array = []
	for r in range(Cards.FACE_RANK, 15):
		if by_rank.has(r):
			spices.append(r)
	if spices.size() == 3:
		var miss := 0
		var g: Array = []
		for r in range(Cards.FACE_RANK, 15):
			if not by_rank.has(r):
				miss = r
			else:
				var gr: Array = (by_rank[r] as Array).duplicate()
				gr.sort_custom(dear)
				g.append(gr[0])
		_add(out, hand, g, [{"rank": miss, "suit": -1}], {"ranks": [miss], "suit": -1}, Cards.make(0, miss), mods)
	# four of a run to five (an ace low too with the Ace Wheel); open both ends: one draw, either rank
	var runs := {} # the four cards' ranks as a key -> [ranks it needs]
	var full_run := false
	var lows: Array = range(2, 11)
	if mods.has("wheel"):
		lows.push_front(1)
	for lo: int in lows:
		var have: Array = []
		var miss := 0
		for x in range(lo, lo + 5):
			var rr := 14 if x == 1 else x
			if by_rank.has(rr):
				have.append(rr)
			else:
				miss = rr
		if have.size() == 5:
			full_run = true
		elif have.size() == 4:
			var key := str(have)
			if not runs.has(key):
				runs[key] = []
			runs[key].append(miss)
	if not full_run:
		for key: String in runs:
			var have: Array = str_to_var(key)
			var needs: Array = runs[key]
			# one faction across all four: a straight flush if the last card is of it too
			var suit_k := -1
			for s in 4:
				if have.all(func(rr: int) -> bool: return (by_rank[rr] as Array).any(func(i: int) -> bool: return Cards.is_suit(hand[i], s))):
					suit_k = s
					break
			var g: Array = []
			for rr: int in have:
				var pick: int = by_rank[rr][0]
				if suit_k >= 0:
					for i: int in by_rank[rr]:
						if Cards.is_suit(hand[i], suit_k):
							pick = i
				g.append(pick)
			var need: Array = []
			for m: int in needs:
				need.append({"rank": m, "suit": -1})
			_add(out, hand, g, need, {"ranks": needs, "suit": suit_k}, Cards.make(maxi(suit_k, 0), int(needs[0])), mods)
	# four of a flush to five
	for s: int in by_suit:
		var g: Array = by_suit[s]
		if g.size() == 4:
			var rs: Array = g.map(func(i: int) -> int: return Cards.rank(hand[i]))
			var lo := 2 # a stand-in that makes a flush and not a run
			for x in range(2, 15):
				var all: Array = rs + [x]
				all.sort()
				if not rs.has(x) and int(all[-1]) - int(all[0]) > 4:
					lo = x
					break
			_add(out, hand, g, [{"rank": 0, "suit": s}], {"ranks": [], "suit": s}, Cards.make(s, lo), mods)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if not is_equal_approx(float(a.mult), float(b.mult)):
			return float(a.mult) > float(b.mult)
		return int(a.gold) > int(b.gold))
	var kept: Array = []
	for d: Dictionary in out: # (one draw for one missing card: a run seen from two windows)
		if kept.size() >= most:
			break
		if not kept.any(func(e: Dictionary) -> bool: return str(e.need) == str(d.need)):
			kept.append(d)
	return kept


## Prices one draw with the rules' sums: the fellows plus a stand-in for the missing card.
static func _add(out: Array, hand: Array, g: Array, need: Array, show: Dictionary, stand_in: int, mods: Dictionary) -> void:
	var cs: Array = []
	var vals: Array = []
	for i: int in g:
		cs.append(hand[i])
		vals.append(Cards.base_value(int(hand[i])))
	cs.append(stand_in)
	vals.append(Cards.base_value(stand_in))
	var m := Cards.meld(cs, vals, {}, mods)
	if m.is_empty() or String(m.kind) in ["single", "pair", "two_pair", "three", "run3", "run4", "flush3", "flush4"]:
		return
	var cards: Array = g.duplicate()
	out.append({"kind": String(m.kind), "mult": float(m.mult), "gold": int(m.gold), "cards": cards, "need": need,
		"show": show, "name": String(m.steps[0][0]) if not (m.steps as Array).is_empty() else String(Cards.KIND_NAME.get(m.kind, m.kind))})


static func _other_suit(hand: Array, g: Array) -> int:
	for s in 4:
		if not g.any(func(i: int) -> bool: return Cards.is_suit(hand[i], s)):
			return s
	return 0


## Would card c complete one of these draws?
static func completes(draws: Array, c: int) -> bool:
	if Cards.is_joker(c):
		return false
	for d: Dictionary in draws:
		for n: Dictionary in d.need:
			if (int(n.rank) == 0 or Cards.rank(c) == int(n.rank)) and (int(n.suit) < 0 or Cards.is_suit(c, int(n.suit))):
				return true
	return false


static func mult_text(m: float) -> String:
	return "x" + str(snappedf(m, 0.1)).trim_suffix(".0")


## The missing card: the dark card faint inside a dashed edge, its rank (or ranks) and, where it matters, the
## faction's emblem in the left strip (what an overlapped row shows), the set's multiplier under them. `strong`:
## the sets view (brighter); else quiet. Size it as a card (3:5); it draws within its rect.
class Ghost extends Control:
	var FONT: Font = Fonts.text() # (the multiplier: figures)
	var draw_: Dictionary = {}:
		set(v):
			draw_ = v
			queue_redraw()
	var strong := false:
		set(v):
			strong = v
			queue_redraw()
	## Only the slim part (the trade tray; the coordinator: the dark panels made the row murky): a narrow dashed slot,
	## `shown` of the width, with the rank and the multiplier, no fill. The faction's emblem only for a flush (no rank).
	var slim := false
	var shown := 0.5 # the share of its width the row leaves showing (the multiplier is fitted into it)

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		if draw_.is_empty():
			return
		var tex := GoodsCard.atlas()
		var s := size
		var k := s / Vector2(GoodsCard.CARD)
		var a := 1.0 if strong else 0.72
		var pulse := 0.85 + 0.15 * sin(Time.get_ticks_msec() / 520.0)
		var sh: Dictionary = draw_.show
		var suit_k: int = sh.suit
		var metal: Color = GoodsCard.GOLD if suit_k < 0 else (GoodsCard.SUITS[suit_k].metal as Color)
		if tex != null and not slim: # (the dark card nearly solid: it lies in the row like a card, over the one before it)
			draw_texture_rect_region(tex, Rect2(Vector2.ZERO, s), GoodsCard.GROUND, Color(0.8, 0.8, 0.85, 0.94))
		var line := metal
		line.a = a * pulse
		var edge := Rect2(Vector2.ONE * 2.0, s - Vector2.ONE * 4.0)
		if slim:
			edge.size.x = s.x * clampf(shown, 0.2, 1.0) - 6.0
			line.a = minf(1.0, line.a * 1.3)
		_dashed(edge, line, maxf(2.0, s.x * 0.018))
		var ranks: Array = sh.ranks
		var lc := (metal * 1.1) if suit_k < 0 else GoodsCard.IVORY # (house cards' numerals are ivory)
		lc.a = a
		var y := GoodsCard.NUM_ON.position.y * k.y
		var nw := GoodsCard.NUM_ON.size * k
		var x := GoodsCard.NUM_ON.position.x * k.x
		if slim: # a small dark plate behind the rank and multiplier only, inside the slot (readable over the card under it)
			var ph := 8.0 + ranks.size() * nw.y * 1.02 + (GoodsCard.EMB_SMALL_ON.size.y * k.y * 1.6 + 4.0 if ranks.is_empty() and suit_k >= 0 else 0.0) + maxf(34.0, s.x * 0.2) * 1.2
			var pw := s.x * clampf(shown, 0.2, 1.0) - 12.0
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(0.02, 0.02, 0.04, 0.88)
			sb.set_corner_radius_all(int(maxf(4.0, pw * 0.12)))
			draw_style_box(sb, Rect2(Vector2(6.0, y - 6.0), Vector2(pw, ph)))
		if tex != null:
			for r: int in ranks:
				draw_texture_rect_region(tex, Rect2(Vector2(x, y), nw), GoodsCard.numeral_rect(r - 2), lc)
				y += nw.y * 1.02
			if suit_k >= 0 and (not slim or ranks.is_empty()):
				var ec := Color(1, 1, 1, a)
				var es := GoodsCard.EMB_SMALL_ON.size * k * (1.6 if ranks.is_empty() else 1.0)
				draw_texture_rect_region(tex, Rect2(Vector2(x + (nw.x - es.x) * 0.5, y + 2.0), es), GoodsCard.emblem_small_rect(suit_k), ec)
				y += es.y + 4.0
		# the multiplier, fitted to the strip's width (an overlapped row shows about the left half)
		var t := NearSets.mult_text(float(draw_.mult))
		var room := s.x * clampf(shown, 0.25, 1.0) - x * 1.2
		var fs := maxi(34, roundi(s.x * 0.2)) # (with the card: held sideways the hand view's units are small on screen)
		while fs > 22 and FONT.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > room:
			fs -= 2
		var tc := GoodsCard.TEAL
		tc.a = minf(1.0, a + 0.15)
		var ts := FONT.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		var at := Vector2(maxf(4.0, x + nw.x * 0.5 - ts.x * 0.5), y + fs * 0.95)
		draw_string_outline(FONT, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 6, Color(0, 0, 0, 0.8 * a))
		draw_string(FONT, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, tc)

	func _process(_d: float) -> void:
		if is_visible_in_tree():
			queue_redraw()

	func _dashed(r: Rect2, c: Color, wd: float) -> void:
		var dash := maxf(6.0, r.size.x * 0.08)
		var pts := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y), r.position]
		for e in 4:
			var p0: Vector2 = pts[e]
			var p1: Vector2 = pts[e + 1]
			var ln := p0.distance_to(p1)
			var d := 0.0
			while d < ln:
				draw_line(p0.lerp(p1, d / ln), p0.lerp(p1, minf(d + dash, ln) / ln), c, wd)
				d += dash * 1.8


## A small glint on a card that would complete a draw: a four-pointed star at the card's top-left corner that flares
## now and then, and a short sheen across the corner. A child of the card (it moves, fades and dims with it).
class Glint extends Control:
	var phase := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	func _process(_d: float) -> void:
		if is_visible_in_tree():
			queue_redraw()

	func _draw() -> void:
		var s := size
		var t := fmod(Time.get_ticks_msec() / 1000.0 + phase, 2.4) / 2.4
		var flare := clampf(1.0 - absf(t - 0.12) / 0.12, 0.0, 1.0) # a quick flare once a cycle
		var c := Vector2(maxf(s.x * 0.11, 8.0), maxf(s.y * 0.035, 4.0))
		var r := maxf(s.x * 0.09, 13.0) * (1.0 + 0.8 * flare) # (never smaller than 13 units: a trader's cards are small)
		var col := Color(1.0, 0.86, 0.5, 0.75 + 0.25 * flare) # (gold: apart from the teal mark of any set)
		draw_circle(c, r * 0.55, Color(1.0, 0.75, 0.3, 0.18 + 0.2 * flare))
		var q := r * 0.22
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r), c + Vector2(q, -q), c + Vector2(r, 0), c + Vector2(q, q),
			c + Vector2(0, r), c + Vector2(-q, q), c + Vector2(-r, 0), c + Vector2(-q, -q)]), col)
		draw_circle(c, r * 0.18, Color(1, 1, 1, col.a))
		if flare > 0.0: # the sheen: a thin bright line across the corner
			var a := Color(1.0, 0.95, 0.8, 0.35 * flare)
			draw_line(Vector2(0, s.y * 0.16), Vector2(s.x * 0.26, 0), a, maxf(2.0, s.x * 0.02))
