class_name TradeExchange
extends VBoxContainer
## The market page as a card game (the user, 2026-12-23: "i think it might be interesting to turn trading into a card
## game rather than pure money", then "Yes lets do poker hands", "I dont need a separate game for the card game just
## implement it"). Cargo is a hand of playing cards (Cards: the rank is the good, the suit the faction); a port lays
## out a table of cards to buy and pays more for cards sold together as a set (RunState.quote / approve hold the rules).
##
## Layout, top to bottom (the user's): your hand in its cargo tray, the deal row on the line (deny or leave, the deal's
## value, accept), the planet's cards standing on the planet (PortView puts its crest under the row: `split_y`), the
## planet's name under them (the user: "the planet name should go under its cards"), the port's tabs at the bottom. No
## launch key there (the user: "remove the bottom right leave button, thats what the x and check are for"): with
## nothing in the deal the deny key wears the leave symbol and leaves. Every card is one crate: no counts.
##   The cargo tray (the user: "Your cargo hand should have a container element not just floating in space"): one
##   slim object in the panel kit that is your hold, PortUI's header its upper rim (`set_rim`), a see-through dark
##   inside, a bronze front lip just over the cards' feet with a lamp per place in the hold (lit when filled, teal for
##   what the deal brings in). Its inside edge lights while a planet's card is pulled toward it. It slides down first in
##   the entrance. It takes the port's local look (Kit.box by skin). A finer finish for a better ship would go in
##   `_Tray` (not built).
##   Your hand: up to the hold's size, overlapping in the tray with each card's rank always showing (GoodsCard.covered
##   adds the small emblem under the rank on overlapped cards). A tap raises a card; a pull down sells it with any
##   others raised (they lift out over the lip toward the line, lit); a tap on one going takes it back. The sort key
##   switches between by rank and by faction.
##   Cards you're selling that make a set light up together, the set's name small under them.
##   The planet's cards: a tap or a pull up takes one (it rises toward the line); its price on its foot. Cards that
##   would complete something in your hand carry a gentle mark; touching one shows which of your cards it joins.
##   What the planet wants stands by its name as a symbol, spent-looking while it is sated.
##   The deal's value builds when cards are added: the base, then each multiplier dropping in one by one, the final
##   number landing bigger, green when you earn, red when it costs; the next touch skips it.
##   The sets key by the name opens the list of sets and what they pay (shown once by itself on the first port).
##   Burning a J, Q or K for fuel: PortUI's fuel readout calls burn_mode(); pick a card, confirm.
## Held sideways the halves stand side by side (hand left, the planet's cards right, the deal row upright between).
## The goods version before this is retired in scripts/ui/retired/trade_exchange_goods_v2.gd.txt. Layout, symbols,
## timings and the drag rules are Claude's picks.

signal changed # anything in the deal or the hand changed (PortUI refreshes its header)
signal paid(before: int, after: int) # a deal went through: the money before and after (PortUI counts it)
## Places for sound: "tray", "line", "lock", "name", "card" (each table card), "berth" (each hand card), "tabs",
## "leave", "cross" (a traded card over the line), "land", "base", "mult" (a multiplier dropping in), "total", "burn".
signal cue(what: String)
signal part_lit(id: String) # a fitted part's step dropped into the deal's value (PortUI lights its plate on the rim)

## The planet over the table, your hand near you (the user, 2026-12-23: "The planet being on the bottom for trading
## seems backwards, when you click land, it should flip upside so the planet and its hand come down from the top, which
## feels more natural for a card game"; it replaced "your cargo is on top, and the planets items below"). Held upright:
## the planet's name (the user: "Planet name goes up top"), its cards, the deal row, your hand in its tray, PortUI's
## header as the tray's lower rim (one row: the sets key, money and tank, the sort key), the tabs. Every card on it is
## one size (_fixed_card_h), whatever a deal or a port does.
## Sideways the hand stays left. true puts the hand back on top.
const HOLD_TOP := false
const DRAG_START := 16.0 # UI units before a press becomes a pull
const CARD_W := 0.6 # cards are 3:5
const CARD_H_MAX := 360.0
const MIN_STEP := 0.3 # overlapped cards keep at least this share of their width showing
const RAISE := 0.16 # a raised card stands this share of its height up (over the rim)
const DROP := 0.18 # a card being sold lifts out over the lip this share toward the line
const TAKE := 0.1 # a table card being bought rises this share toward the line
const LABEL_H := 26.0 # room under the cards going out for a set's name
const SOLD_SHARE := 0.4 # the row of cards being sold, over the line on the planet's side: at most this share of its height
const SOLD_OVER := 0.35 # ...and the planet's cards draw back behind it by this share of its height
const SEAL_TIME := 0.45 # s: the pulse along the line when the deal is sealed
const KEY_BAND := 20.0 # room over the hand (raised cards rise past it, over the rim)
const LIP_KEY := 96.0 # the sort and sets keys at the lip's ends
const LIP_H := 30.0 # the tray's front lip
const TRAY_PAD := 26.0 # the tray's sides (clear of the frame's posts)
const HAND_MAX := 0.4 # the tray never takes more than this share of the page's free height (the planet's cards keep the rest)
const HAND_MAX_FLIP := 0.37 # (planet on top: the hand near the thumbs; the planet's six cards keep ~100 px wide)
const ROW_OVERLAP := 0.07 # (planet on top) the planet's second row may cover this share of the first's foot
const BOT_BAND := LIP_KEY + 10.0 # (planet on top) the sets and sort keys' band under the lip, over the rim
const TOP_SAFE := 40.0 # (planet on top) clear over the planet's cards: a phone's status bar or notch
const GHOST_SHOW := 0.4 # a ghost in the tray is a slot this share of a card wide before the next card (NearSets.Ghost.slim)
const HAND_STEP := 0.36 # the tray is sized so a full hold's cards stand this share of a card apart
const GAP := 10.0
const HAND_MOST := 12 # (planet on top) the card size is worked out so a hold this full fits (the biggest hold)
const HAND_TOP := 0.1 # ...room over the hand for a raised card, a share of its height
const HAND_PAD := 8.0
const BACK_SHOW := 0.32 # ...a hand in two rows: the back row shows this share of its cards' height (rank and suit)
const KEY_ROW := 80.0 # (planet on top) the sets and sort keys at the ends of the rim's one row (~44 points on a phone)
const STRIP_H := 112.0
# with the 3D desk (desk_on, upright with the planet on top): the line in open space over the planet's edge, the desk's
# crest (coin and money) hanging under it into the empty top of the tray (the coordinator's budget, 2026-12-23)
const DESK_ROW := 96.0 # the line's row: value, leave and accept
const CREST_ROOM := 84.0 # under it, the desk's arch and crest
const DESK_TOP_SAFE := 4.0 # (the name up near the top; the banners frame it)
const DESK_NAME_H := 70.0 # (the name's own height: the want mark beside it is kept as short)
const DESK_OVERLAP := 0.02 # the planet's rows barely overlap: the upper row's prices show (you buy by price)
const STRIP_W := 130.0
const NAME_H := 72.0
const KEY := 96.0
const KEY_LOCK := 0.5 # s: the deny/leave key ignores taps this long after a clear or a deal (no launching by accident)
const ENTER_TIME := 1.2
const LEAVE_TIME := 0.6
const ENTER_TAB := 0.25
const RISE := 90.0
const CROSS_TIME := 0.45
const SEG_TIME := 0.2 # s per beat of the value building (the base, each multiplier)
const LAND_TIME := 0.32
const COPIES := 3 # holograms per good in the one stage
const TEAL := Color(0.45, 0.97, 0.87)
const WANT_GOLD := Color(1.0, 0.8, 0.35)
const PART_COL := Color(0.95, 0.62, 0.3) # a fitted part's step (bronze), its plate on the rim lights with it
# Selling into the planet's cards (the user, 2026-12-23: "When you sell it should combo with whats on the planet no?";
# RunState.quote's meld `table`, sell_joins, table_used): a hand card that would join table cards wears a thin rim of
# JOIN_RIM (suit-neutral gold, steady: the quiet sign); pressed, the table cards it would join light with it; in the
# deal each set, your cards and the planet's, is lit as one group in its own colour (GROUP_COLS, the want's gold for a
# wanted set), its name in that colour; on the seal the joined table cards flash and settle back (JOIN_FLASH s), used.
# Colours, sizes and timings Claude's picks.
const JOIN_RIM := Color(1.0, 0.86, 0.52)
const GROUP_COLS := [Color(0.45, 0.97, 0.87), Color(0.76, 0.62, 1.0), Color(1.0, 0.6, 0.5)]
const JOIN_FLASH := 0.9

static var _sets_shown := false # the sets list opens by itself once ever (kept in user://settings.cfg [help] sets)
const SETS_WAIT := 1.2 # s after the entrance before the list opens by itself (the cards and banners in first)

var port: PortUI
var stacked := true
var desk_on := false: # the 3D desk is on (DeskHook): the line over it, the crest under it
	set(v):
		if v != desk_on:
			desk_on = v
			if built():
				_place_parts()
				_fit()
var _crest_gap: Control
var take: Array[int] = [] # indices into the port's table
var give: Array[int] = [] # indices into the hand
var raised := {} # hand index -> true
var sort_by_suit := false

var _q := {}
var _order: Array[int] = [] # hand indices in the order shown
var _hand_sig: Array = []
var _table_sig: Array = []
var _hcards: Array[GoodsCard] = [] # tile k shows hand index _order[k]
var _tcards: Array[GoodsCard] = [] # tile i shows table index i
var _ghosts: Array = [] # NearSets.Ghost in the tray, one a draw shown (the row's strong sets one card short)
var _draws: Array = [] # NearSets.find on the row as it lies (the hand kept plus the cards being bought)
var _card_h := 200.0 # (planet on top) the one card height (_fixed_card_h)
var _two_rows := false # ...a wide hand may run in two rows
var _key_y := 0.0 # (hold units) the sets and sort keys' top at home (the entrance moves them with the tray)
var _top_gap: Control
var _hand_ch := 100.0
var _table_ch := 100.0
var _hscroll := 0.0 # the hand scrolled sideways (when even two rows would make the cards smaller than HAND_MIN)
var _hscroll_max := 0.0
var _scrolling := false
var _scroll_from := 0.0
var _overlap := false # the hand's cards overlap (only the last shows its model)
var _feet := 0.0 # the hand's cards' feet (hold units): the lip stands here
var desk_drop := 0.0: # how far under its place the 3D desk stands now (screen units, DeskSwap): the hand and the fitted parts ride with it
	set(v):
		if v != desk_drop:
			desk_drop = v
			if _fitted != null:
				_fitted.queue_redraw()
var feet_lift := 0.0 # hold units the hand stands higher upright (DeskHook: its feet on the 3D desk's lip)
var drop_globe: Control # where a spice card is dropped to burn it, if not PortUI's bubble (DeskHook: the desk's globe)
var _globe_aim := false # a spice card that the tank can take is held: the desk's globe glows as the target
var _globe_t := 0.0
var _tray_y := 0.0 # the tray's home top (hold units; the entrance moves it from there)
var _tray_at := -1e9
var _row_end := -1.0 # (set_rim) the foot of the rim's readouts, canvas y; < 0: none
var _keys_mid := 0.0 # (hold units) the middle of the sets and sort keys' line, when _keys_up (in the rim or at the tray's top)
var _keys_up := false
var _top_band := KEY_BAND # hold units over the cards: KEY_BAND, or room for the keys in the rim's band
var _rim := Rect2() # PortUI's header (canvas), the tray's upper rim; empty: the tray holds only the hand

var _split: BoxContainer
var _hold: Control
var _tray: _Tray
var _lip: _Lip
var _shop: VBoxContainer
var _name_row: HBoxContainer
var _table: Control
var _strip: VBoxContainer
var _strip_row: BoxContainer
var _lines: Array = []
var _mid: HBoxContainer
var _sway_m: _SwayMark # who the sale helps (quote().sway): its emblem and a rising chevron, no number
var _place_l: Label
var _want: _WantMark
var _want_cards: Array[int] = [] # hand indices that would earn the port's want sold together here (they glow)
var _want_tip: Control # the want in plain words, in the ornate hologram frame, under the name (a tap opens it)
var _ban_want: PortBanner # the two cloth banners hanging either side of the planet's cards (a190's PortBanner): the
var _ban_side: PortBanner # port's want (a tap opens the tip) and who holds the port; children of the PortUI, under the cards
var _ban_k := 0.0 # their unroll, from the entrance
var _flank_l: HBoxContainer # (the name row's two sides, equal, so the name stands centred on the screen)
var _flank_r: HBoxContainer
var _sets_b: Button
var _sort_b: Button
var _sort_mark: _SortMark
var _sets_panel: Control
var _burn_panel: Control
var _burn_l: Label
var _stage: HoloStage
var _slots := {} # model name -> [stage slot indices]
var _pay_icon: Icon
var _pay_l: Label
var _chips: Control
var _clear_b: Button
var _clear_face := "cross"
var _key_lock := 0 # msec: the deny/leave key waits till then
var _ok_b: Button
var _ok_icon: Icon
var _glows: _Glows
var _marks: _Marks
var _holder: Control
var _fx: _Fx
var _fly: Array = []
var _pay_count: Array = []
var _bld := {}
var _seg := SEG_TIME # s a beat of the scoring now (_start_build)
var _builds := 0 # scorings at this port: each is quicker
var _fitted: _Fitted # the fitted parts beside the money, with the 3D desk on
var _mult_l: Label # the running multiplier (_show_mult)
var _rule: RuleMark # the port's rule, by its name (Cards.RULES); a tap says it in words
var _rule_told := -1 # the port whose rule was said on arrival
var _rule_until := 0 # msec: the words stay this long then
var _tip_rule := false # the tip shows the rule, not the want
var _melds_were := {}
var _prize_was := -1
var _lit_parts := {} # fitted part id -> msec it last added to the deal's value (its roundel on the rim lights)
var _letters: HBoxContainer # the great houses' demands this port takes, as sealed letters by its name
var _fines: HBoxContainer # what you owe here: a key per fine (this port's side's, and a bounty anywhere)
var _demand_card: DemandCard # the demand whose prize is already counted in

var _down_kind := ""
var _down_k := -1
var _down_at := Vector2.ZERO
var _finger := Vector2.ZERO
var _pulling := false
var _group: Array[int] = []
var _touch_hint := -1
var _tglows: _Glows # (the table's halo layer, under the planet's cards)
var _joinable := {} # hand index -> the table indices it would join if sold now (RunState.sell_joins); the quiet rim
var _sell_hint := -1 # the hand card under the finger: its joins light up
var _join_key: Array = [] # (what _joinable was worked out for)
var _join_todo: Array = [] # hand indices still to work out (_step_joins)
var _join_next := {}
var _join_flash := {} # table index -> colour: the joined table cards flashing after a deal
var _flash_t := -1.0 # 0..1 through JOIN_FLASH, -1 off
var _cov := {} # card instance id -> its model shown 0..1 (covered by a card over it: shrinks out, _place_models)
var _cov_at := 0
var _slot_of := {} # card instance id -> its stage slot last frame
var _placed := {} # stage slot -> the card its model stands on this frame (tools/holo_cover_check.gd)
const COVER_RATE := 9.0 # per s: a covered model is gone in ~0.11 s, back as quickly
# Pending cards lie on the other side of the line at once (the user, 2026-12-23: "The cards should move to other side
# before you click check"): places as {r: Rect2, z, tilt, covered, whole}, r in the units of the side they lie on
var _sold_rect := {} # hand index -> its place in the sold row, in _table's units
var _buy_rect := {} # table index -> its sorted place in the hand, in _hold's units
var _slot_rect := {} # table index -> its own place on the planet's side (a taken one's stays, faint), _table's units
var _seal_t := -1.0
var _here_at := -100000 # (msec) when a card bought at this port was dealt or the seal tried with one: they light and say why
const HERE_SHOW := 1800 # how long the reason stays (msec)
var _burning := false
var _burn_pick := -1

var _u := 1.0
var _u_rate := 0.0
var _u_then := Callable()
var _cued := {}


var _phase := 0 # the next build phase (_PHASES); built when it reaches the end
var _ready_owed := false # (entered the tree before it was built: _ready's part runs at the end of the build)
const _PHASES := 8


## Cheap: the pieces are built by build_step (PortUI steps it over frames on the approach), or all at once when it
## is shown first.
func _init() -> void:
	add_theme_constant_override("separation", 10)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func built() -> bool:
	return _phase >= _PHASES


## Builds phases until usec (microseconds) is spent: at least one, none started once the time is gone. True when built.
func build_step(usec: int) -> bool:
	var t0 := Time.get_ticks_usec()
	while _phase < _PHASES:
		_build_phase(_phase)
		_phase += 1
		if Time.get_ticks_usec() - t0 >= usec:
			break
	return built()


func _build_phase(i: int) -> void:
	match i:
		0:
			_build_base()
			_build_hold()
		1:
			_build_shop()
		2:
			_build_strip()
			_hold.add_child(_marks) # (over the cards; it reaches down over the table too)
		3, 4, 5: # (the three parts enter the tree one a phase: in the tree each entering costs its theme and notifications)
			_split.add_child(_parts_order()[i - 3])
			if i == 5:
				_place_parts() # (in order already: only the settings)
		6:
			_stage = HoloStage.new()
			_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		7:
			_build_stage_rest()


func _build_base() -> void:
	_split = BoxContainer.new()
	_split.vertical = true
	_split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_split.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_split.add_theme_constant_override("separation", 0)
	add_child(_split)


## The goods' slots and the stage's holder; the last phase: then what _ready owes, and the first fit.
func _build_stage_rest() -> void:
	var names: Array = []
	for n: String in _model_names():
		_slots[n.to_lower()] = []
		for k in COPIES:
			(_slots[n.to_lower()] as Array).append(names.size())
			names.append(n)
	_stage.begin_goods(names, Color(1.0, 0.75, 0.35)) # (built over frames: PortUI steps goods_step before the exchange shows)
	_holder = Control.new()
	_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_holder.z_index = 20 # (the models stand over every card, pulled ones included)
	_holder.add_child(_stage)
	_fx = _Fx.new()
	_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_holder.add_child(_fx)
	resized.connect(_fit)
	if _ready_owed:
		_ready_owed = false
		_ready_built()
	if is_inside_tree():
		_fit()


## The goods with a hologram: every good a card can be (Cards.good of each rank, from the data), and the crate for the
## rest (GoodsCard.model_name falls back to it).
## Lets go of the extra holograms made while docked (HoloStage.add_copy), back to COPIES of each good.
func _trim_models() -> void:
	if _stage == null:
		return
	var n := _model_names().size() * COPIES
	_stage.trim(n)
	for nm: String in _slots:
		_slots[nm] = (_slots[nm] as Array).filter(func(i: int) -> bool: return i < n)
	_slot_of.clear()


static func _model_names() -> Array:
	var names: Array = []
	for r in Cards.RANKS.size():
		var nm := String(Data.GOODS[Cards.good(r)]["name"]).to_lower()
		if not names.has(nm) and ResourceLoader.exists("res://assets/models/goods/%s.glb" % nm):
			names.append(nm)
	names.append("crate")
	return names


func _ready() -> void:
	if built():
		_ready_built()
	else:
		_ready_owed = true
		if is_visible_in_tree():
			build_step(1 << 40) # (put on a shown page unbuilt: all at once)


func _ready_built() -> void:
	get_parent().add_child.call_deferred(_holder)
	get_parent().add_child.call_deferred(_sets_panel)
	get_parent().add_child.call_deferred(_demand_card)
	if port != null:
		_ban_want = PortBanner.new(0)
		_ban_want.name = "WantBanner"
		_ban_want.tapped.connect(func() -> void: _show_want_tip(not _want_tip.visible))
		_ban_side = PortBanner.new(1)
		_ban_side.name = "SideBanner"
		for b: PortBanner in [_ban_want, _ban_side]:
			b.visible = false
			port.add_child.call_deferred(b)
			port.move_child.call_deferred(b, 1) # (over the backdrop, under the pages and so the cards)
	add_child.call_deferred(_want_tip) # (top level: over the screen's own parts)


func _label(fs: int, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", fs)
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _ign(c: Control) -> Control:
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


## The hand's half: the tray behind the cards (tiles made as needed), the glow under them, the lip and marks over them,
## the sort key, and the burn confirm.
func _build_hold() -> void:
	_hold = Control.new()
	_hold.name = "Hold"
	_hold.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hold.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_hold.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hold.resized.connect(_lay_hand)
	_tray = _Tray.new()
	_tray.ex = self
	_tray.z_index = -1 # (under PortUI's header, which is its upper rim)
	_hold.add_child(_ign(_tray))
	_glows = _Glows.new()
	_glows.ex = self
	_glows.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hold.add_child(_ign(_glows))
	_lip = _Lip.new()
	_lip.ex = self
	_lip.z_index = 14 # (over the front row's feet: the cards are 1 up, left to right)
	_hold.add_child(_ign(_lip))
	_sort_b = Button.new()
	_sort_b.name = "Sort"
	_sort_b.theme_type_variation = "RoundButton"
	_sort_b.focus_mode = Control.FOCUS_NONE
	_sort_b.custom_minimum_size = Vector2(LIP_KEY, LIP_KEY)
	_sort_b.size = Vector2(LIP_KEY, LIP_KEY)
	_sort_b.tooltip_text = "Sort"
	_sort_mark = _SortMark.new()
	_sort_mark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sort_b.add_child(_ign(_sort_mark))
	_sort_b.pressed.connect(func() -> void:
		sort_by_suit = not sort_by_suit
		_sort_mark.by_suit = sort_by_suit
		_sort_mark.queue_redraw()
		_sort_hand()
		refresh())
	_sort_b.z_index = 1
	_hold.add_child(_sort_b)
	_burn_panel = PanelContainer.new()
	_burn_panel.name = "Burn"
	_burn_panel.visible = false
	_burn_panel.z_index = 30
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	_burn_panel.add_child(row)
	row.add_child(Icon.make("fuel", 56))
	_burn_l = _label(48)
	row.add_child(_burn_l)
	var no := Icon.button("cross", Vector2(KEY, KEY))
	no.theme_type_variation = "RoundButton"
	no.pressed.connect(func() -> void: burn_mode(false))
	var yes := Button.new()
	yes.name = "BurnOk"
	yes.theme_type_variation = "Seal"
	yes.focus_mode = Control.FOCUS_NONE
	yes.custom_minimum_size = Vector2(KEY + 10, KEY + 10)
	var yc := CenterContainer.new()
	yc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	yc.add_child(Icon.make("fire", 52))
	yes.add_child(_ign(yc))
	yes.pressed.connect(_burn_confirm)
	row.add_child(no)
	row.add_child(yes)
	_hold.add_child(_burn_panel)


func _build_shop() -> void:
	_shop = VBoxContainer.new()
	_shop.name = "Shop"
	_shop.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_shop.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_shop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shop.add_theme_constant_override("separation", 4)
	_top_gap = Control.new() # (planet on top: clear of a phone's status bar, over the name)
	_top_gap.custom_minimum_size = Vector2(0, TOP_SAFE - 4.0) # (_place_parts: less with the desk)
	_top_gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_gap.visible = false
	_shop.add_child(_top_gap)
	_table = Control.new()
	_table.name = "Table"
	_table.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_table.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_table.resized.connect(_lay_table)
	_shop.add_child(_table)
	_tglows = _Glows.new() # (first child: under the planet's cards, which _sync adds after it)
	_tglows.ex = self
	_tglows.table = true
	_tglows.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_table.add_child(_ign(_tglows))
	# the planet's name under its cards (the user, 2026-12-23: "the planet name should go under its cards"), what it
	# wants as a symbol before it, the sets key after it
	_name_row = HBoxContainer.new()
	_name_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_name_row.add_theme_constant_override("separation", 12)
	_name_row.custom_minimum_size = Vector2(0, NAME_H)
	_name_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shop.add_child(_name_row)
	_want = _WantMark.new()
	_want.name = "Want"
	_want.custom_minimum_size = Vector2(70, 92)
	_want.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_want.mouse_filter = Control.MOUSE_FILTER_STOP
	_want.gui_input.connect(func(e: InputEvent) -> void:
		if (e is InputEventMouseButton or e is InputEventScreenTouch) and e.is_pressed():
			_tip_rule = false
			_show_want_tip(not _want_tip.visible)
			get_viewport().set_input_as_handled())
	_flank_l = HBoxContainer.new()
	_flank_r = HBoxContainer.new()
	for fl: HBoxContainer in [_flank_l, _flank_r]:
		fl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fl.add_theme_constant_override("separation", 6)
	_flank_l.alignment = BoxContainer.ALIGNMENT_END
	_flank_r.alignment = BoxContainer.ALIGNMENT_BEGIN
	_name_row.add_child(_flank_l)
	_flank_l.add_child(_want)
	_place_l = _label(54, HORIZONTAL_ALIGNMENT_CENTER)
	_place_l.name = "Place"
	Fonts.use_display(_place_l, 54)
	_place_l.add_theme_constant_override("outline_size", 14)
	_place_l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.55))
	_place_l.add_theme_constant_override("shadow_outline_size", 22)
	_place_l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.35))
	_name_row.add_child(_place_l)
	_name_row.add_child(_flank_r)
	_letters = HBoxContainer.new()
	_letters.add_theme_constant_override("separation", 0)
	_letters.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rule = RuleMark.new()
	_rule.name = "Rule"
	_rule.visible = false
	_rule.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_rule.mouse_filter = Control.MOUSE_FILTER_STOP
	_rule.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventScreenTouch and e.is_pressed(): # (touches only: a tap also makes a mouse press, which would put it away again)
			_tip_rule = not (_want_tip.visible and _tip_rule)
			_show_want_tip(_tip_rule)
			_rule_until = 0
			get_viewport().set_input_as_handled())
	_flank_r.add_child(_rule)
	_flank_r.add_child(_letters)
	_fines = HBoxContainer.new()
	_fines.add_theme_constant_override("separation", 6)
	_fines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flank_r.add_child(_fines)
	_want_tip = _build_want_tip()
	_demand_card = DemandCard.new()
	_demand_card.course = func(p: int) -> void: # (the chart's planner, gates and all: MapUI.course_to)
		if port != null and port.main != null and port.main.hud != null and port.main.hud.map != null:
			port.main.hud.map.course_to(p)
	_sets_b = Button.new()
	_sets_b.name = "Sets"
	_sets_b.theme_type_variation = "RoundButton"
	_sets_b.focus_mode = Control.FOCUS_NONE
	_sets_b.custom_minimum_size = Vector2(KEY * 0.8, KEY * 0.8)
	_sets_b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_sets_b.tooltip_text = "Sets"
	var sm := _SetsMark.new()
	sm.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sets_b.add_child(_ign(sm))
	_sets_b.pressed.connect(func() -> void: show_sets(true))
	_sets_b.custom_minimum_size = Vector2(LIP_KEY, LIP_KEY)
	_sets_b.size = Vector2(LIP_KEY, LIP_KEY)
	_sets_b.z_index = 1
	_hold.add_child(_sets_b) # (at the lip's left end; the name row keeps only the want and the name)
	_marks = _Marks.new()
	_marks.ex = self
	_marks.z_index = 21 # (over the holograms at 20: the sets' plates and the locks must read)
	_marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sets_panel = _build_sets()


## The deal row on the dividing line (the user: "The accept and deny buttons should go here, and then the deal value in
## the middle (+ and green if you make money, - and red if its costing you)"): deny (or leave, with nothing in the deal),
## the value in a break in the line (and the multipliers dropping in beside it while it builds), accept.
func _build_strip() -> void:
	_strip = VBoxContainer.new()
	_strip.name = "Strip"
	_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strip_row = BoxContainer.new()
	_strip_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strip_row.add_theme_constant_override("separation", 10)
	_strip_row.custom_minimum_size = Vector2(0, STRIP_H)
	_strip.add_child(_strip_row)
	_crest_gap = Control.new() # (the desk's crest under the line)
	_crest_gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crest_gap.visible = false
	_strip.add_child(_crest_gap)
	_clear_b = Icon.button("back", Vector2(KEY, KEY))
	_clear_b.name = "Clear"
	_clear_face = "back"
	_clear_b.theme_type_variation = "RoundButton"
	_clear_b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_clear_b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_clear_b.pressed.connect(_on_deny)
	_strip_row.add_child(_clear_b)
	for k in 2:
		var line := _Line.new()
		line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.size_flags_vertical = Control.SIZE_EXPAND_FILL
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_lines.append(line)
		_strip_row.add_child(line)
		if k == 0:
			_mid = HBoxContainer.new()
			_mid.alignment = BoxContainer.ALIGNMENT_CENTER
			_mid.add_theme_constant_override("separation", 6)
			_mid.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			_mid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			_strip_row.add_child(_ign(_mid))
			_pay_icon = Icon.make("coin", 52)
			_pay_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			_mid.add_child(_pay_icon)
			_pay_l = _label(78)
			_pay_l.name = "Value"
			Fonts.use_display(_pay_l, 78)
			_pay_l.add_theme_constant_override("outline_size", 14)
			_pay_l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
			_mid.add_child(_pay_l)
			_sway_m = _SwayMark.new()
			_sway_m.custom_minimum_size = Vector2(52, 64)
			_sway_m.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			_sway_m.visible = false
			_mid.add_child(_ign(_sway_m))
			# the multipliers drop in over the number and fly into it (they never crowd the keys)
			_chips = Control.new()
			_chips.top_level = true
			_chips.z_index = 25
			_strip.add_child(_ign(_chips))
			_fitted = _Fitted.new()
			_fitted.ex = self
			_fitted.top_level = true
			_fitted.z_index = 22 # (over the desk's picture)
			_strip.add_child(_ign(_fitted))
	_ok_b = Button.new()
	_ok_b.name = "Approve"
	_ok_b.theme_type_variation = "Seal"
	_ok_b.focus_mode = Control.FOCUS_NONE
	_ok_b.custom_minimum_size = Vector2(KEY + 10, KEY + 10)
	_ok_b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_ok_b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_ok_icon = Icon.make("check", 52)
	var c := CenterContainer.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.add_child(_ok_icon)
	_ok_b.add_child(_ign(c))
	_ok_b.pressed.connect(approve)
	_ok_b.gui_input.connect(func(e: InputEvent) -> void:
		if _ok_b.disabled and e is InputEventMouseButton and e.pressed and String(_q.get("why", "")) == "here":
			_here_at = Time.get_ticks_msec())
	_strip_row.add_child(_ok_b)


## The list of sets and what they pay: one small card, a row a set (a few card faces drawn small, its name and
## multiplier), then the two bonuses (a run all of one faction, the port's want). A tap anywhere closes it.
func _build_sets() -> Control:
	var dim := ColorRect.new()
	dim.name = "SetsList"
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.visible = false
	dim.z_index = 40
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.gui_input.connect(func(e: InputEvent) -> void:
		if (e is InputEventMouseButton or e is InputEventScreenTouch) and e.is_pressed():
			show_sets(false))
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.add_child(_ign(cc))
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cc.add_child(panel)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 2)
	panel.add_child(_ign(list))
	# a clear close key at the top right (a tap anywhere else closes it too)
	var top := HBoxContainer.new()
	top.alignment = BoxContainer.ALIGNMENT_END
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var x := Icon.button("cross", Vector2(96, 96))
	x.name = "Close"
	x.pressed.connect(func() -> void: show_sets(false))
	top.add_child(x)
	list.add_child(top)
	var rows := [["pair", [7, 7]], ["two_pair", [5, 5, 9, 9]], ["three", [8, 8, 8]], ["run3", [4, 5, 6]],
		["flush4", [2, 6, 9, 12]], ["run4", [4, 5, 6, 7]], ["flush5", [2, 5, 7, 9, 12]], ["full_house", [3, 3, 3, 8, 8]],
		["run5", [5, 6, 7, 8, 9]], ["four", [10, 10, 10, 10]], ["court", [11, 12, 13, 14]]]
	rows = rows.filter(func(r: Array) -> bool: return Cards.KINDS.has(r[0]))
	rows.sort_custom(func(a: Array, b: Array) -> bool: return float(Cards.KINDS[a[0]][0]) < float(Cards.KINDS[b[0]][0]))
	for r: Array in rows:
		var kind: String = r[0]
		list.add_child(_sets_row(String(Cards.KIND_NAME[kind]), r[1], "flush" in kind, "x" + _num(float(Cards.KINDS[kind][0]))))
	list.add_child(_ign(HSeparator.new()))
	list.add_child(_sets_row("", [4, 5, 6], true, "x" + _num(Cards.SUITED_K)))
	var wr := _sets_row("", [], false, "x" + _num(Cards.WANT_K))
	var wm := _WantMark.new()
	wm.custom_minimum_size = Vector2(48, 48)
	wm.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	wm.w = {"kind": "sets"}
	wr.add_child(_ign(wm))
	wr.move_child(wm, 0)
	list.add_child(wr)
	return dim


static func _num(f: float) -> String:
	return str(snappedf(f, 0.1)).trim_suffix(".0")


func _sets_row(name_: String, ranks: Array, one_suit: bool, mult: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not ranks.is_empty():
		var faces := _MiniHand.new()
		faces.ranks = ranks
		faces.one_suit = one_suit
		faces.custom_minimum_size = Vector2(150, 50)
		row.add_child(_ign(faces))
	var l := _label(32)
	Fonts.use_display(l, 32)
	l.text = name_
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	var m := _label(36, HORIZONTAL_ALIGNMENT_RIGHT)
	m.text = mult
	m.custom_minimum_size = Vector2(80, 0)
	m.add_theme_color_override("font_color", TEAL)
	row.add_child(m)
	return row


## The run's end (Main._close_boxes): shut the open letter, the sets list and the burn pick.
func close_boxes() -> void:
	if _demand_card != null:
		_demand_card.hide()
	if _sets_panel != null:
		show_sets(false)
	if _burn_panel != null:
		_burn_panel.visible = false
	_end_finger()


func show_sets(on: bool) -> void:
	if on and port != null:
		_sets_panel.theme = Skins.theme(port.skin if port.skin != "" else "desert")
	_sets_panel.visible = on
	if on and not _sets_seen():
		_sets_shown = true
		var cfg := ConfigFile.new()
		cfg.load("user://settings.cfg")
		cfg.set_value("help", "sets", true)
		cfg.save("user://settings.cfg")


## Has the list of sets been shown (by itself or by its key) on this device?
static func _sets_seen() -> bool:
	if _sets_shown:
		return true
	var cfg := ConfigFile.new()
	if cfg.load("user://settings.cfg") == OK and bool(cfg.get_value("help", "sets", false)):
		_sets_shown = true
	return _sets_shown


# ---------------------------------------------------------------- layout

func _fit() -> void:
	var want := size.y >= size.x * 0.75
	if want != stacked:
		stacked = want
		_place_parts()
	if stacked:
		_share()


## Stacked: the tray takes the height its cards need, cards sized so the hold's places (RunState.capacity, 7 to 12)
## fit in one row at HAND_STEP of a card apart; the planet's cards get the rest.
func _share() -> void:
	if flip():
		_card_h = _fixed_card_h()
		var hroom := size.y - _strip_h()
		var hneed := _hand_need()
		_hold.size_flags_stretch_ratio = hneed
		_shop.size_flags_stretch_ratio = maxf(1.0, hroom - hneed)
		_place_name()
		return
	var room := size.y - STRIP_H - get_theme_constant("separation") * 2.0
	var places := maxi(_order.size(), _run().capacity() if port != null and port.main != null and port.main.run != null else 8)
	var inner := size.x - TRAY_PAD * 2.0
	var cw := minf(CARD_H_MAX * CARD_W, inner / (1.0 + (maxi(places, 1) - 1) * HAND_STEP))
	var need := minf(_top_band + cw / CARD_W * (1.0 + DROP) + LABEL_H, room * HAND_MAX)
	if flip():
		need = minf(BOT_BAND + LIP_H * 0.6 + cw / CARD_W * (1.0 + DROP) + LABEL_H, room * HAND_MAX_FLIP)
	_hold.size_flags_stretch_ratio = need
	_shop.size_flags_stretch_ratio = room - need


## (planet on top) The one card height on this screen, in UI units: the planet's cards, the hand, cards going either
## way (the user, 2026-12-23: "we should try not to change the card sizes, they should all be the same size"). Worked
## out from the page's size alone, so nothing a deal or a port does changes it: the largest at which the planet's six
## (two rows of three, overlapping ROW_OVERLAP) and a full hold of HAND_MOST fit, the hand in one row at MIN_STEP
## or, where that buys a bigger card, in two rows (the back one showing BACK_SHOW of its height).
func _fixed_card_h() -> float:
	var dk := desk_on
	var room := size.y - _strip_h() - ((DESK_TOP_SAFE + DESK_NAME_H) if dk else (TOP_SAFE + NAME_H)) - 4.0 - GAP \
			- (HAND_PAD + LIP_H * 0.6 + 4.0)
	var tab := 2.0 - _row_overlap()
	var hand := 1.0 + HAND_TOP
	var w_tab := (size.x - GAP * 4.0) / 3.0 / CARD_W
	var inner := size.x - TRAY_PAD * 2.0
	var w1 := inner / (1.0 + (HAND_MOST - 1) * MIN_STEP) / CARD_W
	var w2 := inner / (1.0 + (ceili(HAND_MOST / 2.0) - 1) * MIN_STEP) / CARD_W
	var c1 := minf(minf(room / (tab + hand), w_tab), minf(w1, CARD_H_MAX))
	var c2 := minf(minf(room / (tab + hand + BACK_SHOW), w_tab), minf(w2, CARD_H_MAX))
	_two_rows = c2 > c1
	return maxf(40.0, maxf(c1, c2))


## The strip's height along the page: the line's row, and with the desk the crest's room under it.
func _strip_h() -> float:
	return DESK_ROW + CREST_ROOM if desk_on and flip() else STRIP_H


## How much the planet's second row covers of the first's foot (a share of a card).
func _row_overlap() -> float:
	return DESK_OVERLAP if desk_on and flip() else ROW_OVERLAP


## (planet on top) The hand's half: room over the cards to raise one, the cards (two rows' worth when they may run in
## two), the lip under their feet.
func _hand_need() -> float:
	return HAND_PAD + _card_h * (1.0 + HAND_TOP + (BACK_SHOW if _two_rows else 0.0)) + LIP_H * 0.6 + 4.0


## The planet's name over its cards with the planet on top (the user, 2026-12-23: "Planet name goes up top"), clear of
## a phone's status bar; under them otherwise.
func _place_name() -> void:
	var top := flip() or (desk_on and not stacked) # (with the desk sideways too: at the foot it was cut off)
	_top_gap.visible = top
	_shop.move_child(_name_row, 1 if top else _shop.get_child_count() - 1)


## Held upright with the planet on top (HOLD_TOP false): the hand at the foot, its cards going out rising to the line.
func flip() -> bool:
	return stacked and not HOLD_TOP


## The hand comes first (top, or left held sideways).
func _hand_first() -> bool:
	return HOLD_TOP or not stacked


## The split's three parts in their order (hand first, or the planet first).
func _parts_order() -> Array:
	return [_hold, _strip, _shop] if _hand_first() else [_shop, _strip, _hold]


func _place_parts() -> void:
	var want := _parts_order()
	if _split.get_children() != want: # (moved only when the order changes: each move leaves and enters the tree)
		for c in want:
			if c.get_parent() != null:
				c.get_parent().remove_child(c)
		for c in want:
			_split.add_child(c)
	_split.vertical = stacked
	_strip_row.vertical = not stacked
	var dk := desk_on and flip()
	_strip_row.custom_minimum_size = Vector2(0, DESK_ROW if dk else STRIP_H) if stacked else Vector2(STRIP_W, 0)
	_crest_gap.visible = dk
	_strip_row.size_flags_vertical = Control.SIZE_EXPAND_FILL if desk_on and not stacked else Control.SIZE_FILL
	_crest_gap.custom_minimum_size = Vector2(0, CREST_ROOM)
	_ok_b.custom_minimum_size = Vector2(KEY, KEY) if dk else Vector2(KEY + 10, KEY + 10) # (the desk draws the keys)
	_top_gap.custom_minimum_size = Vector2(0, (DESK_TOP_SAFE if desk_on else TOP_SAFE) - 4.0)
	_name_row.custom_minimum_size = Vector2(0, DESK_NAME_H if dk else NAME_H)
	_want.custom_minimum_size = Vector2(70, DESK_NAME_H if dk else 92.0)
	_strip.alignment = BoxContainer.ALIGNMENT_BEGIN if stacked else BoxContainer.ALIGNMENT_CENTER
	for ln in _lines:
		(ln as _Line).across = stacked
		(ln as Control).queue_redraw()
	_hold.size_flags_stretch_ratio = 1.0
	_shop.size_flags_stretch_ratio = 1.0
	_place_name()


## The hand in its tray: one row held upright, overlapping when it must, each card keeping at least MIN_STEP of its
## width showing (the user: "Definitely cut it to 12 or ever lower": a hold is 7 to 12 cards). Held sideways the hold
## is a tall narrow column: as many rows (up to 4) as give the biggest card, each row's cards going out dropping into
## the gap under it. Under the cards the lip, then room for the cards going out.
func _lay_hand() -> void:
	if _relaid():
		return
	var w := _hold.size.x
	var h := _hold.size.y
	if w < 10.0 or h < 10.0:
		return
	var inner := w - TRAY_PAD * 2.0
	# the row: the hand's cards that stay and the planet's cards being bought, in their sorted places; the cards being
	# sold lie over the line on the planet's side (_lay_table, _lay_cross)
	var run := _run()
	var tb: Array = run.table(port.planet) if port != null and port.planet >= 0 else []
	var row: Array = [] # [card, 0 hand tile k | 1 table index j, k or j]
	for k in _order.size():
		if not give.has(_order[k]):
			row.append([run.hand[_order[k]], 0, k])
	for j: int in take:
		if j < tb.size() and j < _tcards.size():
			row.append([int(tb[j]), 1, j])
	var by_suit := sort_by_suit
	row.sort_custom(func(a: Array, b: Array) -> bool:
		if card_less(int(a[0]), int(b[0]), by_suit):
			return true
		if card_less(int(b[0]), int(a[0]), by_suit):
			return false
		if int(a[1]) != int(b[1]):
			return int(a[1]) < int(b[1])
		return int(a[2]) < int(b[2]))
	# strong sets the row is one card short of: the missing card's ghost after the last of its fellows (NearSets)
	_draws = NearSets.find(row.map(func(e: Array) -> int: return int(e[0])), run.mods())
	if not _draws.is_empty():
		var at := {} # row position -> ghosts after it
		for d in _draws.size():
			var last := -1
			for q: int in _draws[d].cards:
				last = maxi(last, q)
			at[last] = (at.get(last, []) as Array) + [d]
		var with: Array = []
		for q in row.size():
			with.append(row[q])
			for d: int in at.get(q, []):
				with.append([-1, 2, d])
		row = with
	var n := row.size()
	# the sets and sort keys in the rim's band under its readouts (the coordinator: "the band under money, hold and
	# fuel is empty"), the cards just under them; held sideways at the tray's top; else under the lip's ends
	var in_rim := _rim.has_area() and _row_end > 0.0 and not flip()
	var keys_top := not stacked and not in_rim
	var key_y := 0.0
	_top_band = KEY_BAND
	if in_rim:
		key_y = (_hold.get_global_transform_with_canvas().affine_inverse() * Vector2(0, _row_end)).y + 4.0
		_top_band = maxf(KEY_BAND, key_y + LIP_KEY + 4.0)
	elif keys_top:
		key_y = TRAY_PAD * 0.5
		_top_band = key_y + LIP_KEY + KEY_BAND
	var key_h := LIP_KEY
	if flip(): # the keys at the ends of the rim's one row (PortUI's header under the hand: its readouts between them)
		key_h = KEY_ROW
		key_y = h + 4.0
		if _rim.has_area():
			key_y = (_hold.get_global_transform_with_canvas().affine_inverse() * _rim.get_center()).y - key_h * 0.5
		_top_band = HAND_PAD
	_keys_up = in_rim or keys_top or flip()
	_keys_mid = key_y + key_h * 0.5
	var room := h - LABEL_H - _top_band
	if flip():
		room = h - _top_band - LIP_H * 0.6 - 4.0
	var rows := 1
	var fit := _row_fit(n, minf(room / (1.0 + DROP), CARD_H_MAX), inner)
	if flip(): # one card size for the screen (_fixed_card_h): a wide hand overlaps more, or runs in two rows
		var cw0 := _card_h * CARD_W
		var st := cw0 + GAP
		if n > 1:
			st = minf(cw0 + GAP, (inner - cw0) / (n - 1))
			if st < MIN_STEP * cw0 and _two_rows:
				rows = 2
				st = minf(cw0 + GAP, (inner - cw0) / maxf(1.0, ceili(n / 2.0) - 1))
		fit = [cw0, st]
	if not stacked:
		for r in range(2, 5):
			var f2 := _row_fit(ceili(float(n) / r), minf(room / (r * (1.0 + DROP)), CARD_H_MAX), inner)
			if float(f2[0]) > float(fit[0]) * 1.02:
				fit = f2
				rows = r
	var per := maxi(1, ceili(float(n) / rows))
	var cw: float = fit[0]
	var step: float = fit[1]
	# a ghost keeps GHOST_SHOW of its width clear of the next card (its rank and multiplier stand there)
	var g_extra := 0.0
	if not _draws.is_empty() and rows == 1 and n > 1 and step < GHOST_SHOW * cw:
		g_extra = GHOST_SHOW * cw - step
		var span := cw + (n - 1) * step + _draws.size() * g_extra
		if span > inner:
			step = maxf(MIN_STEP * cw, (inner - cw - _draws.size() * g_extra) / (n - 1))
			g_extra = maxf(0.0, minf(g_extra, (inner - cw - (n - 1) * step) / _draws.size()))
	var ch := cw / CARD_W
	_hscroll_max = 0.0
	_hscroll = 0.0
	_hand_ch = ch
	_overlap = per > 1 and step < cw * 0.9
	var pitch := ch * (1.0 + DROP) # (a row and the gap its cards going out drop into)
	var y_top := _top_band + room - rows * pitch # (anchored to the foot, the lip just under the last row)
	_feet = y_top + (rows - 1) * pitch + ch
	if flip(): # the feet just over the lip at the hold's foot; a back row stands up behind the front one
		pitch = BACK_SHOW * ch
		_feet = h - LIP_H * 0.6 - 4.0 - feet_lift
		y_top = _feet - ch - (rows - 1) * pitch
	var shown := _joins_shown()
	for k in _hcards.size():
		_hcards[k].visible = k < _order.size()
		_hcards[k].set_meta("order", k)
	_buy_rect.clear()
	var shift := 0.0 # the ghosts' room so far in this row
	for gh: Control in _ghosts:
		gh.visible = false
	for q in n:
		var e: Array = row[q]
		var rw := q / per
		var kk := q % per
		var cnt := mini(per, n - rw * per)
		if kk == 0:
			shift = 0.0
		var x0 := TRAY_PAD + (inner - (cw + (cnt - 1) * step + (_draws.size() * g_extra if rows == 1 else 0.0))) * 0.5
		var y := y_top + rw * pitch
		if int(e[1]) == 2:
			_lay_ghost(int(e[2]), Rect2(Vector2(x0 + kk * step + shift, y), Vector2(cw, ch)), 1 + mini(q, 12),
				maxf(GHOST_SHOW, minf(1.0, (step + g_extra) / cw)) if kk < cnt - 1 else GHOST_SHOW)
			shift += g_extra
			continue
		var bought := int(e[1]) == 1
		var i: int = -1 if bought else _order[int(e[2])]
		if bought: # (pending: a little up toward the line, a small tilt)
			y -= RAISE * ch * 0.4
		elif raised.has(i):
			y -= RAISE * ch * (0.5 if flip() else 1.0)
		elif shown.has(i):
			y -= RAISE * ch * (0.25 if flip() else 0.5)
		var last := kk == cnt - 1
		var place := {"r": Rect2(Vector2(x0 + kk * step + shift, y), Vector2(cw, ch)), "z": 1 + mini(q, 12),
			"tilt": deg_to_rad(-2.5 if q % 2 == 0 else 2.5) if bought else 0.0,
			"covered": (bought or not raised.has(i)) and _overlap and not last, "whole": not _overlap or last}
		if bought:
			_buy_rect[int(e[2])] = place
		else:
			_home(_hcards[int(e[2])], int(e[2]), place)
	_tray_y = 0.0
	_tray.size = Vector2(w, _feet + LIP_H * 0.6)
	if flip(): # from over the cards' heads down to the rim's foot (Tray.fit reaches it)
		_tray_y = y_top - 14.0
		_tray.size = Vector2(w, h - _tray_y)
	_tray.position = Vector2(0, _tray_y + (_tray.position.y - _tray_at if _tray_at > -1e8 else 0.0))
	_tray_at = _tray_y
	_tray.fit()
	_tray.queue_redraw()
	_lip.position = Vector2(0, _feet - LIP_H * 0.4)
	_lip.size = Vector2(w, LIP_H)
	if flip(): # (under the feet, the prices clear)
		_lip.position.y = _feet - 2.0
		_lip.size.y = LIP_H * 0.6 + 2.0
	_lip.queue_redraw()
	var ky := key_y if in_rim or keys_top or flip() else _feet + LIP_H * 0.45 # (in the rim's band or the tray's top, else under the lip)
	_key_y = ky
	for b: Button in [_sets_b, _sort_b]:
		b.custom_minimum_size = Vector2(key_h, key_h)
		b.size = Vector2(key_h, key_h)
	_sets_b.position = Vector2(TRAY_PAD * 0.5, ky)
	_sort_b.position = Vector2(w - TRAY_PAD * 0.5 - key_h, ky)
	_burn_panel.reset_size()
	_burn_panel.position = Vector2((w - _burn_panel.size.x) * 0.5, maxf(0.0, y_top - _burn_panel.size.y - 8.0))
	_lay_cross()
	_glints()


## A draw's ghost in the tray, quiet (the plain view): at r in the hold's units, z among the cards.
func _lay_ghost(d: int, r: Rect2, z: int, shown: float) -> void:
	while _ghosts.size() <= d:
		var gh := NearSets.Ghost.new()
		_hold.add_child(gh)
		_ghosts.append(gh)
	var gh: NearSets.Ghost = _ghosts[d]
	gh.draw_ = _draws[d]
	gh.strong = false
	gh.slim = true
	gh.shown = shown
	gh.visible = true
	gh.position = r.position
	gh.size = r.size
	gh.z_index = z


## The planet's cards that would complete a draw get a small glint (NearSets.Glint, a child of the card).
func _glints() -> void:
	var tb: Array = _run().table(port.planet) if port != null and port.planet >= 0 else []
	for j in _tcards.size():
		var t := _tcards[j]
		var on := j < tb.size() and not take.has(j) and not _burning and NearSets.completes(_draws, int(tb[j]))
		var gl: Control = t.get_node_or_null("Glint")
		if on and gl == null:
			gl = NearSets.Glint.new()
			gl.name = "Glint"
			gl.phase = j * 0.37
			t.add_child(gl)
		if gl != null:
			gl.visible = on


## [card width, step] for count cards in a row of width inner, cards at most ch high.
static func _row_fit(count: int, ch: float, inner: float) -> Array:
	var cw := ch * CARD_W
	var step := cw + GAP
	if count > 1:
		step = minf(cw + GAP, (inner - cw) / (count - 1))
		if step < MIN_STEP * cw:
			cw = inner / (1.0 + (count - 1) * MIN_STEP)
			step = MIN_STEP * cw
	return [cw, step]


## The planet's cards: rows of three, each row centred, hanging from the planet (or from the top held sideways); a
## taken card lies in your hand while pending and its place here stays, faint (_Marks). The cards being sold lie in a
## row of their own in front of them, just over the line, their sets together; the planet's cards draw back for it.
func _lay_table() -> void:
	if _relaid():
		return
	var w := _table.size.x
	var h := _table.size.y
	if w < 10.0 or h < 10.0:
		return
	var n := _table_sig.size()
	var per := mini(maxi(n, 1), 3) # (rows of three: a planet lays out at most six, the user's rule)
	var rows := maxi(1, ceili(float(n) / per))
	var top := 0.0 # (planet on top: the status bar's room and the name stand over the table)
	var sold := _sold_order()
	_sold_rect.clear()
	var band := 0.0
	if not sold.is_empty():
		var fit := _row_fit(sold.size(), minf(CARD_H_MAX, (h - top) * SOLD_SHARE), w - GAP * 2.0)
		if flip(): # the one card size: the row lies in front of the planet's lower cards, over the line's side
			var cw1 := _card_h * CARD_W
			fit = [cw1, minf(cw1 + GAP, (w - GAP * 2.0 - cw1) / maxf(1.0, sold.size() - 1))]
		var cws: float = fit[0]
		var st: float = fit[1]
		var chs := cws / CARD_W
		band = 0.0 if flip() else chs * (1.0 - SOLD_OVER)
		var over := sold.size() > 1 and st < cws * 0.9
		var sx := (w - (cws + st * (sold.size() - 1))) * 0.5
		for k in sold.size():
			var last := k == sold.size() - 1
			_sold_rect[sold[k]] = {"r": Rect2(Vector2(sx + k * st, h - chs), Vector2(cws, chs)), "z": 2 + mini(k, 12),
				"tilt": deg_to_rad(2.5 if k % 2 == 0 else -2.5), "covered": over and not last, "whole": not over or last}
	var avail := h - top - band
	var ch := minf((avail - GAP * (rows - 1)) / (rows + TAKE), CARD_H_MAX)
	var pitch_k := 1.0 # a row's pitch, a share of (ch + GAP)
	if flip() and rows > 1: # a little overlap between the rows buys a bigger card
		ch = minf(avail / (rows + TAKE - ROW_OVERLAP * (rows - 1)), CARD_H_MAX)
		pitch_k = (1.0 - ROW_OVERLAP) * ch / (ch + GAP)
	if flip(): # the one card size (_fixed_card_h), the block centred between the name and the line
		ch = _card_h
		pitch_k = (1.0 - _row_overlap()) * ch / (ch + GAP)
		top = maxf(0.0, (h - (ch + (rows - 1) * (1.0 - _row_overlap()) * ch)) * 0.5)
	var cw := ch * CARD_W
	if per * cw + (per - 1) * GAP > w and not flip():
		cw = (w - (per - 1) * GAP) / per
		ch = cw / CARD_W
		pitch_k = 1.0
	_table_ch = ch
	_slot_rect.clear()
	for i in _tcards.size():
		var t := _tcards[i]
		t.visible = i < n
		if i >= n:
			continue
		var r := i / per
		var in_row := mini(per, n - r * per)
		var x0 := (w - (in_row * (cw + GAP) - GAP)) * 0.5
		var y := TAKE * ch + r * (ch + GAP)
		if flip(): # (hanging from the planet)
			y = top + r * (ch + GAP) * pitch_k
		_slot_rect[i] = Rect2(Vector2(x0 + (i % per) * (cw + GAP), y), Vector2(cw, ch))
		t.set_meta("order", i)
		if not take.has(i):
			_home(t, i, {"r": _slot_rect[i], "z": 0})
	_lay_cross()


## The cards being sold in the order they lie over the line: each set together (the quote's sets), then the rest as
## the hand shows them.
func _sold_order() -> Array:
	var out: Array = []
	if not _q.is_empty():
		for m: Dictionary in _q.get("melds", []):
			if String(m.kind) == "single":
				continue
			var cs: Array = (m.cards as Array).duplicate()
			cs.sort_custom(func(a: int, b: int) -> bool: return _order.find(a) < _order.find(b))
			for i: int in cs:
				if give.has(i) and not out.has(i):
					out.append(i)
	for i in _order:
		if give.has(i) and not out.has(i):
			out.append(i)
	return out


## Sets a tile's place: p {r, z, tilt, covered, whole}, r carried into the tile's parent's units by xf.
func _home(t: GoodsCard, idx: int, p: Dictionary, xf := Transform2D.IDENTITY) -> void:
	var r: Rect2 = p.r
	t.size = xf.basis_xform(r.size)
	t.pivot_offset = t.size * 0.5
	t.set_meta("home", xf * r.position)
	t.set_meta("tilt", float(p.get("tilt", 0.0)))
	t.set_meta("whole", bool(p.get("whole", true)))
	t.covered = bool(p.get("covered", false))
	t.self_modulate.a = 1.0
	var kind := "table" if t.get_parent() == _table else "hand"
	if not _group.has(idx) or _down_kind != kind:
		t.z_index = int(p.get("z", 1))
	if not t.has_meta("placed"):
		t.position = t.get_meta("home")
		t.set_meta("placed", true)


## The cards that cross the line while pending: sold hand cards into their row on the planet's side, bought table cards
## into their places in the hand (each tile stays a child of its own side; its place is carried across).
func _lay_cross() -> void:
	if _hold == null or _table == null or not _hold.is_inside_tree():
		return
	var hx := _hold.get_global_transform()
	var tx := _table.get_global_transform()
	var t2h := hx.affine_inverse() * tx
	var h2t := tx.affine_inverse() * hx
	for k in _order.size():
		var i := _order[k]
		if give.has(i) and _sold_rect.has(i):
			_home(_hcards[k], k, _sold_rect[i], t2h)
	for j: int in take:
		if j < _tcards.size() and _buy_rect.has(j):
			_home(_tcards[j], j, _buy_rect[j], h2t)


## The hand's order: by rank, then house (by house first when sorting by suit); the joker last.
static func card_less(ca: int, cb: int, by_suit: bool) -> bool:
	var ra := 15 if Cards.is_joker(ca) else Cards.rank(ca)
	var rb := 15 if Cards.is_joker(cb) else Cards.rank(cb)
	var sa := 4 if Cards.is_joker(ca) else Cards.suit(ca)
	var sb := 4 if Cards.is_joker(cb) else Cards.suit(cb)
	if by_suit and sa != sb:
		return sa < sb
	if ra != rb:
		return ra < rb
	return sa < sb


## Where the line between the hand and the planet's cards is on screen (canvas pixels), for PortView's horizon.
func split_y() -> float:
	if not is_visible_in_tree() or not stacked:
		return -1.0
	if flip() and desk_on:
		return _strip_row.get_global_rect().get_center().y # (the planet's edge down to the line itself)
	if flip():
		return _strip.get_global_rect().position.y # (the planet's lower edge just over the deal row)
	return _strip.get_global_rect().end.y


## PortUI's header (canvas rect) as the tray's upper rim, or an empty rect (held sideways, or another page).
## row_end: the foot of the rim's line of readouts (money, hold, tank), canvas y; the sets and sort keys stand in the
## band under it.
func set_rim(r: Rect2, row_end := -1.0) -> void:
	if r.is_equal_approx(_rim) and is_equal_approx(row_end, _row_end):
		return
	_rim = r
	_row_end = row_end
	_tray.fit()
	_lay_hand()


## How far the tray has come in the entrance (0 off the screen, 1 in place), for PortUI's header.
func tray_k() -> float:
	return _out(phase(0.0, 0.28))


## Where the tray starts in the entrance, UI units off its place: up from under the screen with the planet on top.
func tray_from() -> float:
	return 900.0 if flip() else -900.0


## The deny/leave key's place on screen (canvas), so PortUI can stand its leave key there on the other pages.
func leave_key_rect() -> Rect2:
	return _clear_b.get_global_rect()


## (The ship-and-hold scene's hooks, unused while PortUI.HOLD_SCENE is off.)
func hold_area() -> Control:
	return _hold


func set_bay(_r: Rect2) -> void:
	pass


func hanger_xs() -> PackedFloat32Array:
	return PackedFloat32Array()


# ---------------------------------------------------------------- the deal

func _run() -> RunState:
	return port.main.run


func any() -> bool:
	return not (take.is_empty() and give.is_empty())


## The deal as it stands (RunState.quote), or {} when nothing is in it.
func deal_quote() -> Dictionary:
	return _q if any() else {}


## Cards of each good (Data.GOODS) in the hold if the deal goes through (PortUI's hold bar).
func cargo_after() -> Array:
	var run := _run()
	var out: Array = []
	out.resize(Data.GOODS.size())
	out.fill(0)
	for i in run.hand.size():
		if not give.has(i) and not Cards.is_joker(run.hand[i]):
			out[Cards.good(run.hand[i])] += 1
	for i in take:
		var c: int = run.table(port.planet)[i]
		if not Cards.is_joker(c):
			out[Cards.good(c)] += 1
	return out


func approve() -> bool:
	if port == null or port.planet < 0 or _q.is_empty() or not bool(_q.get("ok", false)):
		return false
	var run := _run()
	var gold0 := run.gold
	var sold: Array = []
	for i in give:
		var k := _order.find(i)
		if k >= 0:
			sold.append([run.hand[i], _canvas(_hcards[k]), i])
	var ts := take.duplicate()
	ts.sort()
	ts.reverse() # (RunState appends bought cards in this order)
	var bought: Array = []
	for i: int in ts:
		bought.append([run.table(port.planet)[i], _canvas(_tcards[i])])
	var base := run.hand.size() - give.size()
	var joined := {} # table index (after the bought ones leave) -> its set's colour: they flash as the deal seals
	for g: Dictionary in _groups():
		for j: int in g.table:
			var nj := j
			for b: int in take:
				if b < j:
					nj -= 1
			joined[nj] = g.col
	if not run.approve(port.planet, take, give):
		return false
	_finish_build()
	take.clear()
	give.clear()
	raised.clear()
	_key_lock = Time.get_ticks_msec() + int(KEY_LOCK * 1000.0)
	_sync(true)
	refresh()
	for t: GoodsCard in _hcards + _tcards: # (the cards already lie where they end: no easing back from the deal's places)
		if t.has_meta("home"):
			t.position = t.get_meta("home")
			t.rotation = 0.0
	_join_flash = joined
	_flash_t = 0.0 if not joined.is_empty() else -1.0
	for j: int in joined: # (a punch that eases back with the rest: _process)
		if j < _tcards.size():
			_tcards[j].scale = Vector2.ONE * 1.12
	_seal_t = 0.0
	var burnt: Array = run.last_deal.get("burnt", [])
	for s in sold:
		if burnt.has(s[2]): # (a volatile card burned: it never reaches the planet, and pays nothing)
			_fx.burst(_fx_canvas((s[1] as Rect2).get_center()), Color(1.0, 0.45, 0.15), 44, 620.0)
			_cue("burn")
		else:
			_launch_flyer(s[0], s[1], -1)
	if int(run.last_deal.get("lost", 0)) > 0:
		_seg = SEG_TIME
		_drop_chip("-%d" % int(run.last_deal.lost), Color(1.0, 0.42, 0.3), true)
	var made := int(run.last_deal.get("treated", -1)) # (a met order treated a card of yours: it lights and settles)
	if made >= 0 and _order.has(made):
		var tk := _hcards[_order.find(made)]
		tk.scale = Vector2.ONE * 1.3
		_fx.burst(_fx_canvas(_canvas(tk).get_center()), WANT_GOLD, 30, 420.0)
	for j in bought.size():
		_launch_flyer(bought[j][0], bought[j][1], base + j)
	paid.emit(gold0, run.gold)
	_pay_count = [gold0 - run.gold, 0.0]
	_melds_were = {}
	_prize_was = -1
	changed.emit()
	return true


## The deny key: with a deal pending it clears it; with nothing pending it wears the leave symbol and leaves the planet
## (the user: "remove the bottom right leave button, thats what the x and check are for"). Ignored for KEY_LOCK after a
## clear or a deal, so a quick second tap doesn't launch.
func _on_deny() -> void:
	if Time.get_ticks_msec() < _key_lock or _u_rate < 0.0:
		return
	if any() or _burning:
		clear()
		_key_lock = Time.get_ticks_msec() + int(KEY_LOCK * 1000.0)
	elif port != null:
		port.launch()


func clear() -> void:
	if not built():
		return
	take.clear()
	give.clear()
	raised.clear()
	_burning = false
	_burn_pick = -1
	if _burn_panel != null:
		_burn_panel.visible = false
	_end_finger()
	_finish_build()
	_melds_were = {}
	_prize_was = -1
	if port != null and port.planet >= 0 and port.main != null:
		_requote(false)
	changed.emit()


func deal_cards(idx: Array) -> void:
	for i: int in idx:
		if port != null and port.planet >= 0 and not _run().can_sell_here(port.planet, i):
			_here_at = Time.get_ticks_msec()
		if not give.has(i):
			give.append(i)
		raised.erase(i)
	_requote(true)


func undeal(i: int) -> void:
	give.erase(i)
	_requote(true)


func toggle_raise(i: int) -> void:
	if raised.has(i):
		raised.erase(i)
	else:
		raised[i] = true
	_lay_hand()


func toggle_take(i: int) -> void:
	if take.has(i):
		take.erase(i)
	else:
		take.append(i)
	_requote(true)


func _requote(build: bool) -> void:
	var run := _run()
	var old := int(_q.get("net", 0)) if not _q.is_empty() and any() else 0
	if not _bld.is_empty():
		old = int(_bld.final)
	_q = run.quote(port.planet, take, give)
	var now := {}
	for m: Dictionary in _q.melds:
		now[_meld_key(m)] = m
	if build and any():
		_start_build(old, now)
	else:
		_finish_build()
	_melds_were = now
	_prize_was = int(_q.get("demand", -1)) if any() else -1
	changed.emit()
	refresh()


static func _meld_key(m: Dictionary) -> String:
	var cs: Array = (m.cards as Array).duplicate()
	cs.sort()
	return "%s:%s" % [m.kind, str(cs)]


# ---------------------------------------------------------------- the value building
# The moment the game is about: when cards are added, the deal's number counts in the new sets' base, then each
# multiplier drops in beside it one by one (the set's, then the port's want), quick, and the final number lands bigger,
# green when you earn, red when it costs. The next touch skips to the end.

## Scored one by one (the user, 2026-12-26, of Balatro's feel: "The cards would score one at a time, each part would jump
## as it kicks in, and the multiplier would climb before the money lands" was offered and taken): each card of yours in a
## new set jumps and adds its worth, then each step of the multiplier, the running multiplier beside the number. Quicker
## each time at one port (_seg), a touch skips to the end, and the last number is always the quote's.
## Segments [value after it, chip text, chip colour, part id ("" or the fitted part that adds it), big, hand index of the
## card scored (-1 none), the multiplier so far (0 none)]: the new sets' cards, then each step of their multipliers in order (the set's own, a part's, the port's want), then a demand's
## prize last and biggest. Cards.meld's steps: "=" sets the multiplier, "x" multiplies it, "+" adds to it.
func _start_build(old: int, now: Dictionary) -> void:
	var fresh: Array = []
	for k: String in now:
		if not _melds_were.has(k):
			fresh.append(now[k])
	var net := int(_q.net)
	var prize := int(_q.get("prize", 0)) if int(_q.get("demand", -1)) != _prize_was else 0
	var segs: Array = []
	var v := net - prize
	for m: Dictionary in fresh:
		v -= int(m.gold)
	if fresh.is_empty() and prize == 0:
		segs.append([net, "", Color.WHITE, "", false, -1, 0.0])
	else:
		var run_v := v
		for m: Dictionary in fresh:
			for k in m.cards.size():
				run_v += int(m.vals[k])
				segs.append([run_v, "+%d" % int(m.vals[k]), Color(1.0, 0.95, 0.85), "", false, int(m.cards[k]), 0.0])
			var mult := 1.0
			for st: Array in m.steps:
				var op := String(st[1])
				var amt := float(st[2])
				var before := roundi(int(m.base) * mult)
				var pid := _part_id(String(st[0]))
				var col := TEAL if pid == "" else PART_COL
				var chip := "x" + _num(amt)
				if op == "=":
					mult = amt
				elif op == "x":
					mult *= amt
					if pid == "":
						col = WANT_GOLD
				else:
					mult += amt
					chip = "+" + _num(amt)
				run_v += roundi(int(m.base) * mult) - before
				if chip != "x1":
					segs.append([run_v, chip, col, pid, false, -1, mult])
		if prize > 0:
			segs.append([run_v + prize, "+" + str(prize), WANT_GOLD, "", true, -1, 0.0])
		segs[-1][0] = net # (the sum is the quote's, whatever the rounding)
	_prize_was = int(_q.get("demand", -1))
	for c in _chips.get_children():
		c.queue_free()
	_mult_l = null
	_seg = SEG_TIME / minf(1.0 + 0.3 * _builds, 2.2) / maxf(1.0, segs.size() / 7.0)
	_builds += 1
	_bld = {"segs": segs, "k": -1, "t": 0.0, "final": net, "from": old}


## The running multiplier beside the deal's value, growing with each step; it goes with the chips.
func _show_mult(m: float) -> void:
	if m <= 0.0:
		if _mult_l != null and is_instance_valid(_mult_l):
			_mult_l.visible = false
		return
	if _mult_l == null or not is_instance_valid(_mult_l):
		_mult_l = _label(50)
		_mult_l.name = "Mult"
		_mult_l.add_theme_constant_override("outline_size", 12)
		_mult_l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
		_chips.add_child(_mult_l)
	_mult_l.visible = true
	_mult_l.text = "x" + _num(snappedf(m, 0.01))
	_mult_l.add_theme_color_override("font_color", TEAL.lerp(WANT_GOLD, clampf((m - 2.0) / 6.0, 0.0, 1.0)))
	_mult_l.reset_size()
	var px := _chips.get_global_transform().affine_inverse()
	var vr := _pay_l.get_global_rect()
	_mult_l.position = px * Vector2(vr.position.x, vr.get_center().y) - Vector2(_mult_l.size.x + 22.0, _mult_l.size.y * 0.5)
	_mult_l.pivot_offset = _mult_l.size * 0.5
	_mult_l.scale = Vector2.ONE * 1.35
	create_tween().tween_property(_mult_l, "scale", Vector2.ONE, _seg * 0.8).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Card i of the hand scores: it jumps and its worth flies off it into the number.
func _score_card(i: int, t: String, col: Color) -> void:
	var k := _order.find(i)
	if k < 0 or k >= _hcards.size():
		return
	var card := _hcards[k]
	card.pivot_offset = card.size * 0.5
	card.scale = Vector2.ONE * 1.2 # (it eases back with the rest: _process)
	var l := _label(42)
	l.text = t
	l.add_theme_color_override("font_color", col)
	l.add_theme_constant_override("outline_size", 12)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.75))
	_chips.add_child(l)
	l.reset_size()
	var px := _chips.get_global_transform().affine_inverse()
	l.position = px * _canvas(card).get_center() - l.size * 0.5
	l.pivot_offset = l.size * 0.5
	l.scale = Vector2.ONE * 1.5
	var into := px * _pay_l.get_global_rect().get_center() - l.size * 0.5
	var tw := create_tween()
	tw.tween_property(l, "scale", Vector2.ONE, _seg * 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "position", into, _seg * 0.8).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(l, "modulate:a", 0.0, _seg * 0.8).set_ease(Tween.EASE_IN)
	tw.tween_callback(l.queue_free)


## The fitted part a meld step names (Cards.part_name), or "".
static func _part_id(label: String) -> String:
	for id: String in Cards.PARTS:
		if String(Cards.PARTS[id].name) == label:
			return id
	return ""


func _finish_build() -> void:
	if _bld.is_empty():
		return
	var final := int(_bld.final)
	_bld = {}
	_show_value(final, 1.0)
	for c in _chips.get_children():
		c.queue_free()


func _step_build(delta: float) -> void:
	if _bld.is_empty():
		return
	var segs: Array = _bld.segs
	_bld.t = float(_bld.t) + delta
	var n := segs.size()
	var at := clampf(float(_bld.t) / _seg, 0.0, float(n))
	var want_k := mini(int(at), n - 1)
	var k := int(_bld.k)
	while k < want_k:
		k += 1
		var s: Array = segs[k]
		_show_mult(float(s[6]))
		if int(s[5]) >= 0:
			_score_card(int(s[5]), String(s[1]), s[2])
			_cue("base")
		elif String(s[1]) != "":
			_drop_chip(String(s[1]), s[2], bool(s[4]))
			_cue("prize" if bool(s[4]) else "mult")
			if String(s[3]) != "":
				_lit_parts[String(s[3])] = Time.get_ticks_msec()
				part_lit.emit(String(s[3]))
		elif k == 0:
			_cue("base")
	_bld.k = k
	var from := int(_bld.from) if k == 0 else int(segs[k - 1][0])
	var e := clampf(at - k, 0.0, 1.0)
	var v := roundi(lerpf(float(from), float(segs[k][0]), 1.0 - pow(1.0 - minf(e * 1.6, 1.0), 3.0)))
	var punch := 1.0 + 0.12 * maxf(0.0, 1.0 - e * 2.5)
	if float(_bld.t) >= _seg * n:
		var l := clampf((float(_bld.t) - _seg * n) / LAND_TIME, 0.0, 1.0)
		if not _bld.has("landed"):
			_bld.landed = true
			_cue("total")
			var pal := Skins.pal(port.skin)
			var final := int(_bld.final)
			var col: Color = pal["cheap"] if final > 0 else (pal["dear"] if final < 0 else Color.WHITE)
			_fx.burst(_fx_canvas(_pay_l.get_global_rect().get_center()), col.lerp(Color.WHITE, 0.3), 22, 420.0)
		v = int(_bld.final)
		punch = lerpf(1.55, 1.0, _back(l))
	_show_value(v, punch)
	if float(_bld.t) >= _seg * n + LAND_TIME:
		_bld = {}
		_show_value(v, 1.0)
		var fade := create_tween()
		for c in _chips.get_children():
			fade.parallel().tween_property(c, "modulate:a", 0.0, 0.35).set_delay(0.6)
		fade.tween_callback(func() -> void:
			if _bld.is_empty():
				for c in _chips.get_children():
					c.queue_free())


## A multiplier (or a part's step, or a demand's prize) drops in over the deal's value, big, settles, then flies into the
## number and is gone.
func _drop_chip(t: String, col: Color, big := false) -> void:
	var l := _label(64 if big else 46)
	l.text = t
	l.add_theme_color_override("font_color", col)
	l.add_theme_constant_override("outline_size", 10)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	_chips.add_child(l)
	l.reset_size()
	var px := _chips.get_global_transform().affine_inverse()
	var vr := _pay_l.get_global_rect()
	var into := px * vr.get_center() - l.size * 0.5
	var at := into + Vector2(0, -(vr.size.y * 0.5 + l.size.y * 0.5 + 14.0) / _chips.get_global_transform().get_scale().y)
	l.position = at + Vector2(0, -30)
	l.pivot_offset = l.size * 0.5
	l.modulate.a = 0.0
	l.scale = Vector2.ONE * 1.8
	var tw := create_tween()
	tw.tween_property(l, "modulate:a", 1.0, 0.05)
	tw.parallel().tween_property(l, "scale", Vector2.ONE, _seg * 0.55).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(l, "position", at, _seg * 0.55).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "position", into, _seg * 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN).set_delay(0.05 if not big else 0.25)
	tw.parallel().tween_property(l, "scale", Vector2.ONE * 0.4, _seg * 0.4).set_delay(0.05 if not big else 0.25)
	tw.parallel().tween_property(l, "modulate:a", 0.0, _seg * 0.4).set_delay(0.05 if not big else 0.25)
	tw.tween_callback(l.queue_free)


## The deal's value on the line: + and green when it earns, - and red when it costs.
func _show_value(v: int, punch: float) -> void:
	var pal := Skins.pal(port.skin) if port != null and port.skin != "" else Skins.pal("desert")
	_pay_l.text = ("+%d" % v) if v > 0 else (("-%d" % -v) if v < 0 else ("0" if any() else ""))
	_pay_l.modulate = pal["cheap"] if v > 0 else (pal["dear"] if v < 0 else pal["text"])
	_pay_icon.visible = any() and not desk_on
	var sw: Dictionary = _q.get("sway", {}) if any() else {}
	var sf := int(sw.get("f", -1))
	_sway_m.visible = sf >= 0 and sf < 4
	if _sway_m.f != sf:
		_sway_m.f = sf
		_sway_m.queue_redraw()
	_pay_l.pivot_offset = _pay_l.size * 0.5
	_pay_l.scale = Vector2.ONE * punch


# ---------------------------------------------------------------- burning a spice card for fuel

## PortUI's fuel readout: the cards that can be burnt light up, the rest dim; a tap on one asks to confirm.
func burn_mode(on: bool) -> void:
	if on and not can_burn():
		on = false
	_burning = on
	_burn_pick = -1
	_burn_panel.visible = false
	if on:
		raised.clear()
		give.clear()
		take.clear()
		_finish_build()
		_q = _run().quote(port.planet, take, give)
	refresh()
	changed.emit()


func can_burn() -> bool:
	return port != null and port.planet >= 0 and not _run().burnable().is_empty() and _run().fuel_gap() >= 0.01


func _burn_ask(i: int) -> void:
	_burn_pick = i
	var add := minf(Cards.fuel_of(_run().hand[i]), _run().fuel_gap())
	_burn_l.text = "+%d" % ceili(add)
	_burn_panel.theme = Skins.theme(port.skin)
	_burn_panel.visible = true
	_lay_hand()
	refresh()


func _burn_confirm() -> void:
	if _burn_pick < 0:
		return
	var k := _order.find(_burn_pick)
	var at := _canvas(_hcards[k]).get_center() if k >= 0 else Vector2.ZERO
	var card: int = _run().hand[_burn_pick] if _burn_pick < _run().hand.size() else -1
	var add := _run().burn_card(_burn_pick)
	if add > 0.0 and drop_globe != null and drop_globe.has_method("drank") and card >= 0:
		drop_globe.call("drank", card)
	elif add <= 0.0 and drop_globe != null and drop_globe.has_method("shake"):
		drop_globe.call("shake")
	if add > 0.0:
		_cue("burn")
		_fx.burst(_fx_canvas(at), Data.good_color(Data.SPICE), 26, 380.0)
	_burning = false
	_burn_pick = -1
	_burn_panel.visible = false
	_sync(true)
	refresh()
	changed.emit()


## Whether a drop at `at` (canvas) lands on the tank's bubble (PortUI's rim), with a little slack round it.
func _on_bubble(at: Vector2) -> bool:
	var b: Control = drop_globe if drop_globe != null else (port.bubble if port != null else null)
	if b == null or not b.is_visible_in_tree():
		return false
	var r := b.get_global_rect()
	return r.grow(r.size.x * 0.35).has_point(at)


## A spice card dropped on the bubble dissolves into it at once (not part of the pending deal: the coordinator's
## brief, 2026-12-23). The pending deal keeps its cards, their places shifted past the one gone.
func _dissolve(i: int) -> void:
	var k := _order.find(i)
	var at := _canvas(_hcards[k]).get_center() if k >= 0 else Vector2.ZERO
	var card: int = _run().hand[i] if i >= 0 and i < _run().hand.size() else -1
	var add := _run().consume_spice(i)
	if add <= 0.0:
		if drop_globe != null and drop_globe.has_method("shake"):
			drop_globe.call("shake") # (full, or no spice: it shakes; the card stays in the hand)
		refresh()
		return
	if drop_globe != null and drop_globe.has_method("drank") and card >= 0:
		drop_globe.call("drank", card)
	var g2: Array[int] = []
	for x in give:
		if x != i:
			g2.append(x - 1 if x > i else x)
	give = g2
	var r2 := {}
	for x: int in raised:
		if x != i:
			r2[x - 1 if x > i else x] = true
	raised = r2
	_cue("burn")
	_fx.burst(_fx_canvas(at), Data.good_color(Data.SPICE), 26, 380.0)
	port.bubble.gulp()
	_hand_sig = _run().hand.duplicate() # (so _sync keeps the deal)
	_sync(true)
	_q = _run().quote(port.planet, take, give)
	refresh()
	changed.emit()


# ---------------------------------------------------------------- showing it

## Keeps the tiles in step with the hand and the table (both change only by a deal, a burn or a restock: then what was
## picked is dropped).
## The hand or the table changed since the screen last read them (a spice card burned, a card robbed, lost or
## scooped between visits; the release smoke run hit an out-of-bounds index docking after one): _order and the tiles
## are stale. Reads them afresh (_sync lays both out itself) and returns true, so the caller lays nothing out from
## the stale order. Not while no port is open.
func _relaid() -> bool:
	if port == null or port.planet < 0 or port.main == null or port.main.run == null:
		return false
	var run := _run()
	if run.hand == _hand_sig and run.table(port.planet) == _table_sig:
		return false
	_sync()
	return true


func _sync(force := false) -> void:
	var run := _run()
	var hs: Array = run.hand.duplicate()
	var tb: Array = run.table(port.planet).duplicate()
	if force or hs != _hand_sig or tb != _table_sig:
		if hs != _hand_sig or tb != _table_sig:
			take.clear()
			give.clear()
			raised.clear()
			_q = run.quote(port.planet, take, give)
		_hand_sig = hs
		_table_sig = tb
		while _hcards.size() < hs.size():
			_hcards.append(_new_tile("hand", _hcards.size(), _hold))
		while _tcards.size() < tb.size():
			_tcards.append(_new_tile("table", _tcards.size(), _table))
		_sort_hand()
		if stacked:
			_share()
		_lay_table()
	if _marks.get_parent() == _hold:
		_hold.move_child(_marks, -1)
	_hold.move_child(_lip, -1)
	_hold.move_child(_sort_b, -1)
	_hold.move_child(_sets_b, -1)
	_hold.move_child(_burn_panel, -1)


func _new_tile(kind: String, k: int, parent: Control) -> GoodsCard:
	var t := GoodsCard.new()
	t.name = "%s%d" % ["H" if kind == "hand" else "T", k]
	t.mouse_filter = Control.MOUSE_FILTER_STOP
	t.visible = false
	t.gui_input.connect(_tile_input.bind(kind, k, t))
	parent.add_child(t)
	return t


func _sort_hand() -> void:
	var run := _run()
	_order.clear()
	for i in run.hand.size():
		_order.append(i)
	var hand: Array[int] = run.hand
	var by_suit := sort_by_suit
	_order.sort_custom(func(a: int, b: int) -> bool:
		if card_less(hand[a], hand[b], by_suit):
			return true
		if card_less(hand[b], hand[a], by_suit):
			return false
		return a < b)
	_lay_hand()


static func _face(t: GoodsCard, c: int) -> void:
	t.treat = Cards.treat(c)
	if Cards.is_joker(c):
		t.deal(GoodsCard.SUIT_JOKER, 0)
	else:
		t.deal(Cards.suit(c), Cards.rank(c))
		t.kind = Cards.name_of(c) # (the good from the data, Cards.RANK_GOOD, whatever GoodsCard's own table says)
	t.good = maxi(0, Cards.good(c))


func refresh() -> void:
	if not built() or port == null or port.main == null or port.planet < 0:
		return
	_sync()
	var run := _run()
	var p := port.planet
	var pal := Skins.pal(port.skin)
	if _q.is_empty():
		_q = run.quote(p, take, give)
	for k in _order.size():
		var i := _order[k]
		var t := _hcards[k]
		var c: int = run.hand[i]
		_face(t, c)
		t.price = run.sell_value(p, i) # (with Ossuren's hauling bonus)
		var paid_: int = int((run.hand_from[i] as Array)[2]) if i < run.hand_from.size() else 0
		t.price_color = Color(1, 0.96, 0.9) if paid_ <= 0 else (pal["cheap"] if t.price > paid_ else (pal["dear"] if t.price < paid_ else Color(1, 0.96, 0.9)))
		if _burning:
			t.state = GoodsCard.PENDING if Cards.fuel_of(c) > 0.0 and (_burn_pick < 0 or _burn_pick == i) else GoodsCard.SHORT
		elif give.has(i):
			t.state = GoodsCard.SHORT if not run.can_sell_here(p, i) else GoodsCard.PENDING
		else:
			t.state = GoodsCard.NORMAL
	var tb := run.table(p)
	var hints := run.hints(p)
	for i in tb.size():
		var t := _tcards[i]
		_face(t, tb[i])
		t.price = run.card_price(p, tb[i])
		t.price_color = Color(1, 0.96, 0.9)
		t.state = GoodsCard.PENDING if take.has(i) else (GoodsCard.SHORT if _burning else GoodsCard.NORMAL)
		var back := not give.is_empty() and not take.has(i) # (behind the sold row: dimmed a little, model too)
		t.self_modulate = Color(0.62, 0.62, 0.66) if back else Color.WHITE
		t.set_meta("dim", 0.55 if back else 1.0)
		t.set_meta("hint", String(hints[i]) if i < hints.size() else "")
	_joins_again()
	_place_l.text = port.place_name()
	_refresh_letters(run, p)
	_refresh_fines(run, p)
	_want.w = Cards.want(p)
	_want.spent = not run.want_ready(p)
	_want.days = maxi(0, ceili(float(run.sated_until[p]) - run.day)) if _want.spent else 0
	_want.mult = float(run.mods().get("patron", Cards.WANT_K))
	_want.tooltip_text = Cards.want_text(_want.w)
	_want_cards = _want_cards_of(run, p)
	_want.lit = not _want_cards.is_empty()
	_want.queue_redraw()
	if _ban_want != null:
		_ban_want.set_want(_want.w, _want.spent, _want.days, _want.lit, _want.mult)
		# who holds the port: a station by its system, a waystation nobody, Sol and Corith the Emperor
		var s := Data.planet_system(p)
		_ban_side.set_side(-1 if s < 0 else Data.system_holder(s))
	_rule.rule = run.rule_at(p)
	_rule.visible = _rule.rule != ""
	_rule.spent = not run.rule_ready(p)
	if _want_tip.visible:
		_show_want_tip(true)
	_lay_hand()
	_lay_table()
	if _bld.is_empty() and _pay_count.is_empty():
		_show_value(int(_q.get("net", 0)) if any() else 0, 1.0)
	var why := String(_q.get("why", "empty"))
	_ok_b.disabled = not bool(_q.get("ok", false))
	if why == "gold":
		_ok_icon.set_kind("coin", pal["dear"])
	elif why == "space":
		_ok_icon.set_kind("crate", pal["dear"])
	elif why == "here" or why == "one":
		_ok_icon.set_kind("warn", pal["dear"])
	elif _ok_b.disabled:
		_ok_icon.set_kind("check", pal["dim"])
	else:
		_ok_icon.set_kind("check", pal["buy_text"])
	_set_deny_face("cross" if any() or _burning else "back")
	_tray.queue_redraw()
	_fitted.queue_redraw()
	_lip.queue_redraw()
	_glows.queue_redraw()
	_tglows.queue_redraw()
	_marks.queue_redraw()


## The deny key's face: the X while something is in the deal, the back arrow when nothing is; a quick flip between.
func _set_deny_face(k: String) -> void:
	if k == _clear_face:
		return
	_clear_face = k
	var ic := _clear_b.get_meta("icon") as Icon
	_clear_b.tooltip_text = "Leave" if k == "back" else ""
	if not is_visible_in_tree() or _u < 1.0:
		ic.set_kind(k, Icon.AMBER)
		return
	_clear_b.pivot_offset = _clear_b.size * 0.5
	var tw := create_tween()
	tw.tween_property(_clear_b, "scale:x", 0.05, 0.07)
	tw.tween_callback(func() -> void: ic.set_kind(k, Icon.AMBER))
	tw.tween_property(_clear_b, "scale:x", 1.0, 0.09).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## The demands this port takes (RunState.takes), one sealed letter each in the poster's colour, glowing when your
## hand already holds the set; a tap opens it (DemandCard).
func _refresh_letters(run: RunState, p: int) -> void:
	var want: Array = []
	for i in run.demands.size():
		var d: Dictionary = run.demands[i]
		if RunState.takes(int(d.faction), p):
			want.append(i)
	while _letters.get_child_count() > want.size():
		var c := _letters.get_child(_letters.get_child_count() - 1)
		_letters.remove_child(c)
		c.queue_free()
	while _letters.get_child_count() < want.size():
		var l := DemandLetter.new()
		l.custom_minimum_size = Vector2(84, 96)
		l.opened.connect(func(i: int) -> void: _demand_card.open(_run(), i, port.skin, port.planet))
		_letters.add_child(l)
	for k in want.size():
		var l := _letters.get_child(k) as DemandLetter
		var d: Dictionary = run.demands[want[k]]
		l.index = want[k]
		l.faction = int(d.faction)
		l.near = run.toward(d) >= 1.0
		l.queue_redraw()


## Fines due here (the wanted rules, RunState.fine / pay_fine): this port's side's while you are wanted by it (its
## table is shut to you till paid), and a bounty, payable at any port. A key each by the planet's name: the side's
## emblem on a red seal and the sum; a tap lights it, a second pays. Hidden when nothing is owed.
func _refresh_fines(run: RunState, p: int) -> void:
	var owed: Array = []
	var f := Data.planet_faction(p)
	if f >= 0 and float(run.wanted_by[f]) >= 1.0 and run.fine(f) > 0:
		owed.append(f)
	if run.bounty >= 1.0 and run.fine(-1) > 0:
		owed.append(-1)
	while _fines.get_child_count() > owed.size():
		var c := _fines.get_child(_fines.get_child_count() - 1)
		_fines.remove_child(c)
		c.queue_free()
	while _fines.get_child_count() < owed.size():
		var k := _FineKey.new()
		k.custom_minimum_size = Vector2(196, 96)
		k.focus_mode = Control.FOCUS_NONE
		k.flat = true
		k.pressed.connect(_fine_pressed.bind(k))
		_fines.add_child(k)
	for i in owed.size():
		var k := _fines.get_child(i) as _FineKey
		if k.f != int(owed[i]):
			k.armed = false
		k.f = int(owed[i])
		k.amount = run.fine(k.f)
		k.short = run.gold < k.amount
		k.queue_redraw()


func _fine_pressed(k: _FineKey) -> void:
	var run := _run()
	if port == null or run == null:
		return
	if k.short:
		k.shake()
		return
	if not k.armed:
		k.armed = true
		k.queue_redraw()
		return
	if run.pay_fine(k.f, port.planet):
		_q = {}
		_cue("fine")
		port.refresh()
		refresh()
	else:
		k.armed = false
		k.shake()


func set_glow(c: Color) -> void:
	_stage.set_glow(c)


func _joins_shown() -> Array:
	if _touch_hint < 0 or port == null:
		return []
	var run := _run()
	var tb := run.table(port.planet)
	if _touch_hint >= tb.size():
		return []
	return joins(run.hand, tb[_touch_hint])


## Your cards that would sell into the planet's (the quiet rim): worked out again when the hand, the table, the deal
## or the used cards change, a few cards a frame (_step_joins: RunState.sell_joins is a whole quote, ~0.3 ms a card on
## the desktop, so a 12-card hand at once would be a hitch on a phone at each tap).
func _joins_again() -> void:
	var run := _run()
	if not run.has_method("table_used"): # (the rules for selling into the table: RunState.sell_joins, table_used)
		return
	var key := [run.hand, run.table(port.planet), give, take, run.table_used(port.planet), _burning]
	if key == _join_key:
		return
	_join_key = key.duplicate(true)
	for i: int in _joinable.keys(): # (what is now in the deal, or gone, drops at once; the rest is redone)
		if give.has(i) or i >= run.hand.size():
			_joinable.erase(i)
	_join_todo.clear()
	if not _burning:
		for i in run.hand.size():
			if not give.has(i):
				_join_todo.append(i)
	if _join_todo.is_empty():
		_joinable.clear()
	_join_next = {}


func _step_joins() -> void:
	if _join_todo.is_empty() or port == null or port.planet < 0:
		return
	var run := _run()
	var until := Time.get_ticks_usec() + 700
	while not _join_todo.is_empty():
		var i: int = _join_todo.pop_front()
		if i < run.hand.size() and not give.has(i):
			var js: Array = run.sell_joins(port.planet, i, give, take)
			if not js.is_empty():
				_join_next[i] = js
		if Time.get_ticks_usec() >= until:
			break
	if _join_todo.is_empty():
		_joinable = _join_next
		_join_next = {}


## The sets in the deal as groups to light: [{hand (indices), table (indices), col}], each its own colour (the want's
## gold for a wanted set, else GROUP_COLS in turn).
func _groups() -> Array:
	var out: Array = []
	if _q.is_empty() or not any():
		return out
	var n := 0
	for m: Dictionary in _q.get("melds", []):
		if String(m.kind) == "single":
			continue
		var col: Color = WANT_GOLD
		if not bool(m.wanted):
			col = GROUP_COLS[n % GROUP_COLS.size()]
			n += 1
		out.append({"hand": m.cards, "table": m.get("table", []), "col": col, "m": m})
	return out


## The table cards the card under the finger would join, if it's one of yours not yet in the deal.
func _sell_hint_joins() -> Array:
	if _sell_hint < 0 or give.has(_sell_hint):
		return []
	return _joinable.get(_sell_hint, [])


## The cards of `hand` (indices) that card c would make a set with (Cards.completes says which kind).
static func joins(hand: Array, c: int) -> Array:
	var kind := Cards.completes(hand, c)
	var out: Array = []
	if kind == "" or Cards.is_joker(c):
		return out
	match kind:
		"three", "pair":
			for i in hand.size():
				if not Cards.is_joker(hand[i]) and Cards.rank(hand[i]) == Cards.rank(c):
					out.append(i)
		"flush":
			for i in hand.size():
				if not Cards.is_joker(hand[i]) and (Cards.is_suit(hand[i], Cards.suit(c)) or Cards.treat(c) == Cards.WILD):
					out.append(i)
		"run":
			var r := Cards.rank(c)
			var have := {}
			for i in hand.size():
				if not Cards.is_joker(hand[i]):
					have[Cards.rank(hand[i])] = i
			for lo in range(r - 2, r + 1):
				if lo < 2 or lo + 2 > 14:
					continue
				var ok := true
				for x in range(lo, lo + 3):
					if x != r and not have.has(x):
						ok = false
				if ok:
					for x in range(lo, lo + 3):
						if x != r:
							out.append(have[x])
					break
	return out


# ---------------------------------------------------------------- the finger

func _tile_input(e: InputEvent, kind: String, k: int, tile: Control) -> void:
	var local: Vector2 = e.position if "position" in e else Vector2.ZERO
	var at: Vector2 = tile.get_global_transform() * local
	if e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_down_kind = kind
			_down_k = k
			_down_at = at
			_finger = at
			_pulling = false
			_group.clear()
			if kind == "table" and not _burning:
				_touch_hint = k if String(tile.get_meta("hint", "")) != "" else -1
				_lay_hand()
			_sell_hint = _order[k] if kind == "hand" and not _burning and k < _order.size() else -1
			tile.accept_event()
		elif _down_kind == kind and _down_k == k:
			_release(at)
			tile.accept_event()
	elif e is InputEventMouseMotion and _down_kind == kind and _down_k == k:
		_move(at)
		tile.accept_event()


func _move(at: Vector2) -> void:
	_finger = at
	if _burning or _down_k < 0:
		return
	var d: Vector2 = (at - _down_at) / _ui_px()
	if _scrolling:
		_hscroll = clampf(_scroll_from - d.x, 0.0, _hscroll_max)
		_lay_hand()
		return
	if not _pulling and d.length() > DRAG_START and _down_kind == "hand" and _hscroll_max > 0.0 \
			and absf(d.x) > absf(d.y) * 1.3:
		_scrolling = true # (a sideways pull on an overflowing hand scrolls it)
		_scroll_from = _hscroll
		return
	if not _pulling and d.length() > DRAG_START:
		_pulling = true
		_group = [_down_k]
		if _down_kind == "hand" and port.bubble != null and _down_k < _order.size(): # a spice card held: the bubble swells
			port.bubble.preview = _run().spice_fill(_order[_down_k]) / maxf(1.0, _run().fuel_max())
			if drop_globe != null and "preview" in drop_globe: # (the desk's globe: swells, and glows as the target)
				drop_globe.set("preview", port.bubble.preview)
				_globe_aim = port.bubble.preview > 0.0
		if _down_kind == "hand":
			var i := _order[_down_k]
			if not give.has(i):
				for r: int in raised:
					var rk := _order.find(r)
					if rk >= 0 and rk != _down_k and not give.has(r):
						_group.append(rk)
		for g in _group:
			(_hcards[g] if _down_kind == "hand" else _tcards[g]).z_index = 16


func _release(at: Vector2) -> void:
	var kind := _down_kind
	var k := _down_k
	var d: Vector2 = (at - _down_at) / _ui_px()
	var pulled := _pulling
	var scrolled := _scrolling
	_end_finger()
	if k < 0 or scrolled:
		return
	if kind == "hand":
		if k >= _order.size():
			return
		var i := _order[k]
		if pulled and _on_bubble(at):
			_dissolve(i)
			return
		if _burning:
			if Cards.fuel_of(_run().hand[i]) > 0.0:
				_burn_ask(i)
			else:
				burn_mode(false)
			return
		var ch := _hand_ch
		var toward := (-d.y if flip() else d.y) + (d.x if not stacked else 0.0)
		if not pulled: # a tap carries it over the line at once, and back (the user: "The cards should move to other side before you click check")
			if give.has(i):
				undeal(i)
			else:
				deal_cards([i])
		elif give.has(i):
			if toward < -ch * 0.2:
				undeal(i)
		elif toward > ch * 0.3 or _past_line(at, true):
			var idx: Array = [i]
			for r: int in raised:
				if r != i:
					idx.append(r)
			deal_cards(idx)
	else:
		if _burning:
			burn_mode(false)
			return
		if k >= _table_sig.size():
			return
		var ch := _table_ch
		var toward := (d.y if flip() else -d.y) - (d.x if not stacked else 0.0)
		if not pulled:
			toggle_take(k)
		elif take.has(k):
			if toward < -ch * 0.2:
				toggle_take(k)
		elif toward > ch * 0.3 or _past_line(at, false):
			toggle_take(k)
	refresh()


func _end_finger() -> void:
	if port != null and port.bubble != null:
		port.bubble.preview = 0.0
	if drop_globe != null and "preview" in drop_globe:
		drop_globe.set("preview", 0.0)
	_globe_aim = false
	_scrolling = false
	_group.clear()
	_pulling = false
	_down_kind = ""
	_down_k = -1
	if _touch_hint >= 0:
		_touch_hint = -1
	_sell_hint = -1
	if _hold != null and port != null and port.planet >= 0:
		_lay_hand()
		_lay_table()


## Whether a finger at `at` (canvas) is past the line toward the other half.
func _past_line(at: Vector2, from_hand: bool) -> bool:
	var r := _strip_row.get_global_rect() if desk_on else _strip.get_global_rect()
	if stacked:
		return at.y > r.get_center().y if from_hand == _hand_first() else at.y < r.get_center().y
	return at.x > r.get_center().x if from_hand == _hand_first() else at.x < r.get_center().x


## Where a press is, in the canvas (the same space as get_global_rect here).
func _press_at(e: InputEvent) -> Vector2:
	var at := Vector2.ZERO
	if e is InputEventMouseButton:
		at = (e as InputEventMouseButton).position
	elif e is InputEventScreenTouch:
		at = (e as InputEventScreenTouch).position
	return get_viewport().get_canvas_transform().affine_inverse() * at


## The hand cards that would earn the port's want if sold together here now (none while it is sated), for the glow.
func _want_cards_of(run: RunState, p: int) -> Array[int]:
	var out: Array[int] = []
	if not run.want_ready(p):
		return out
	var idx: Array = []
	var cs: Array = []
	var vals: Array = []
	for i in run.hand.size():
		if run.can_sell_here(p, i):
			idx.append(i)
			cs.append(run.hand[i])
			vals.append(run.sell_value(p, i))
	if cs.is_empty():
		return out
	var md := run.mods()
	md.rule = run.rule_at(p)
	var part := Cards.partition(cs, vals, Cards.want(p), md)
	for m: Dictionary in part.get("melds", []):
		if bool(m.get("wanted", false)) and String(m.get("kind", "")) != "single":
			for q: int in m.cards:
				out.append(int(idx[q]))
	return out


## What a port wants, in plain words (the user, 2026-12-23: they couldn't tell what the number by the name meant):
## "Sell a set of Relics here for double, once", or while sated "Wants again in 3 days". Shared with the chart.
static func want_line(w: Dictionary, mult := Cards.WANT_K, days := 0) -> String:
	if days > 0:
		return "Wants again in %d day%s" % [days, "" if days == 1 else "s"]
	var what := ""
	match String(w.get("kind", "")):
		"suit":
			what = "a set of %s cards" % Cards.SUITS[int(w.suit)]
		"rank":
			what = "a set of %s" % String(Data.GOODS[Cards.RANK_GOOD[int(w.rank) - 2]]["name"])
		"runs":
			what = "a run"
		"sets":
			what = "a pair or more"
		"faces":
			what = "spices together"
		_:
			return ""
	var pay := "double" if is_equal_approx(mult, 2.0) else "x" + _num(mult)
	return "Sell %s here for %s, once" % [what, pay]


## The want's line in the ornate hologram frame (holo_screen.gdshader, the event box's small form), under the name.
func _build_want_tip() -> Control:
	var tip := Control.new()
	tip.name = "WantTip"
	tip.visible = false
	tip.z_index = 40
	tip.top_level = true # (the screen is a VBoxContainer: kept out of its layout, placed by hand)
	tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var glass := ColorRect.new()
	glass.name = "Glass"
	glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = TalkBox.SHADER
	m.set_shader_parameter("mode", 0.0)
	m.set_shader_parameter("shape", 2.0)
	m.set_shader_parameter("arch_w", 0.18)
	m.set_shader_parameter("glass", 0.78)
	m.set_shader_parameter("col", WANT_GOLD)
	glass.material = m
	tip.add_child(glass)
	var l := _label(38, HORIZONTAL_ALIGNMENT_CENTER)
	l.name = "Line"
	l.add_theme_color_override("font_color", Color(1.0, 0.94, 0.8))
	tip.add_child(l)
	return tip


func _show_want_tip(on: bool) -> void:
	_want_tip.visible = on and port != null and port.planet >= 0
	if not _want_tip.visible:
		_tip_rule = false
		return
	var run := _run()
	var p := port.planet
	var l: Label = _want_tip.get_node("Line")
	l.text = String(Cards.RULES[run.rule_at(p)].say) if _tip_rule and run.rule_at(p) != "" else want_line(Cards.want(p), float(run.mods().get("patron", Cards.WANT_K)), _want.days)
	l.reset_size()
	var pad := 8.0 # (px of halo, as the notice cards)
	var arch := 12.0
	var notch := 12.8
	var sz := l.size + Vector2(44.0 + notch * 2.0, 36.0)
	# (through the transforms: get_global_rect mixes a scaled place with an unscaled size)
	var foot := _name_row.get_global_transform() * Vector2(0.0, _name_row.size.y)
	var top := get_global_transform().affine_inverse() * foot + Vector2(0.0, arch + 10.0)
	_want_tip.size = sz
	_want_tip.scale = get_global_transform().get_scale()
	_want_tip.global_position = get_global_transform() * Vector2((size.x - sz.x) * 0.5, top.y)
	l.position = Vector2((sz.x - l.size.x) * 0.5, arch * 0.5 + (sz.y - l.size.y) * 0.5)
	var z := (_want_tip.get_global_transform_with_canvas()).get_scale().x
	var g: ColorRect = _want_tip.get_node("Glass")
	g.position = Vector2(-pad, -pad - arch) / z
	g.size = sz + Vector2(pad * 2.0, pad * 2.0 + arch) / z
	var m := g.material as ShaderMaterial
	m.set_shader_parameter("px", g.size * z)
	m.set_shader_parameter("pad", pad)
	m.set_shader_parameter("arch", arch * z)
	m.set_shader_parameter("notch", notch * z)
	m.set_shader_parameter("open", 1.0)


func _ui_px() -> float:
	return get_global_transform().get_scale().x


func _input(e: InputEvent) -> void:
	if not built() or not is_visible_in_tree():
		return
	var press := (e is InputEventMouseButton or e is InputEventScreenTouch) and e.is_pressed()
	if press and (_u_rate != 0.0 or not _fly.is_empty()):
		if _u_rate < 0.0:
			get_viewport().set_input_as_handled()
			return
		finish()
	if press and not _bld.is_empty():
		_finish_build() # (the next touch skips the building number, and counts as the press it is)
	if press and _want_tip.visible and not _want.get_global_rect().has_point(_press_at(e)) \
			and not (_rule.visible and _tip_rule and _rule.get_global_rect().has_point(_press_at(e))) \
			and not (_ban_want != null and _ban_want.visible and _ban_want.get_global_rect().has_point(_press_at(e))):
		_want_tip.visible = false # (gone at the next tap; the tap counts as usual)
	if _down_kind != "" and e is InputEventMouseMotion:
		_move((e as InputEventMouseMotion).position)
	elif _down_kind != "" and e is InputEventMouseButton and not e.pressed and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		_release((e as InputEventMouseButton).position)


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and not built() and is_visible_in_tree():
		build_step(1 << 40) # (shown before it was built: all at once)
	if what == NOTIFICATION_VISIBILITY_CHANGED and built():
		if not is_visible_in_tree():
			_down_kind = ""
			_down_k = -1
			_pulling = false
			_group.clear()
		if _holder != null:
			_holder.visible = is_visible_in_tree()
		if _ban_want != null and not is_visible_in_tree():
			_ban_want.visible = false
			_ban_side.visible = false


func _process(delta: float) -> void:
	if not built() or not is_visible_in_tree() or _stage == null or port == null or port.planet < 0:
		return
	_step_entrance(delta)
	_step_flyers(delta)
	_place_banners()
	if drop_globe != null:
		_globe_t = move_toward(_globe_t, 1.0 if _globe_aim else 0.0, delta * 6.0)
		var gk := _globe_t * (0.3 + 0.12 * sin(Time.get_ticks_msec() * 0.008))
		drop_globe.modulate = Color(1.0 + gk, 1.0 + gk * 0.85, 1.0 + gk * 0.6)
	_step_build(delta)
	_step_joins()
	if not _pay_count.is_empty():
		_pay_count[1] = float(_pay_count[1]) + delta / (CROSS_TIME + 0.25)
		var t := clampf(_pay_count[1], 0.0, 1.0)
		var v := roundi(float(_pay_count[0]) * (1.0 - t) * (1.0 - t))
		if any() or t >= 1.0:
			_pay_count.clear()
			refresh()
		else:
			var pal := Skins.pal(port.skin)
			_pay_l.text = ("-%d" % v) if v > 0 else (("+%d" % -v) if v < 0 else "0")
			_pay_l.modulate = pal["dear"] if _pay_count[0] > 0 else pal["cheap"]
			_pay_l.modulate.a = 1.0 - t * t
			_pay_icon.visible = not desk_on
	if _seal_t >= 0.0: # the seal: a pulse runs out along the line from the value
		_seal_t += delta / SEAL_TIME
		if _seal_t >= 1.0:
			_seal_t = -1.0
		else:
			var gc: Color = (Skins.pal(port.skin)["glow"] as Color).lerp(Color.WHITE, 0.5)
			for ln in _lines:
				var e: Array = (ln as _Line)._ends()
				var mid_first: bool = ln == _lines[0]
				var a: Vector2 = e[1] if mid_first else e[0]
				var b: Vector2 = e[0] if mid_first else e[1]
				for k in 3:
					var u := clampf(_seal_t * 1.2 - k * 0.08, 0.0, 1.0)
					_fx.glint((ln as Control).get_global_transform() * a.lerp(b, u), gc)
	var ease_k := 1.0 - exp(-delta * 18.0)
	var d := (_finger - _down_at) / _ui_px() if _pulling else Vector2.ZERO
	for side in 2:
		var tiles: Array[GoodsCard] = _hcards if side == 0 else _tcards
		for k in tiles.size():
			var t := tiles[k]
			if not t.visible or not t.has_meta("home") or _u < 1.0 or _flying_to(t):
				continue
			var home: Vector2 = t.get_meta("home")
			if _pulling and _group.has(k) and ((side == 0) == (_down_kind == "hand")):
				t.position = home + Vector2(d.x * 0.6, d.y)
				t.rotation = lerpf(t.rotation, deg_to_rad(-4.0), ease_k)
				t.scale = t.scale.lerp(Vector2.ONE * 1.06, ease_k)
			else:
				t.position = t.position.lerp(home, ease_k)
				t.rotation = lerpf(t.rotation, float(t.get_meta("tilt", 0.0)), ease_k)
				t.scale = t.scale.lerp(Vector2.ONE, ease_k)
	_place_models()
	if _flash_t >= 0.0:
		_flash_t += delta / JOIN_FLASH
		if _flash_t >= 1.0:
			_flash_t = -1.0
			_join_flash = {}
		_tglows.queue_redraw()
	if not _bld.is_empty() or _touch_hint >= 0 or not _q.get("melds", []).is_empty() or not _want_cards.is_empty() \
			or _sell_hint >= 0:
		_glows.queue_redraw()
		_tglows.queue_redraw()
	if not _want_cards.is_empty():
		_want.queue_redraw()
	_marks.queue_redraw()
	if _u_rate != 0.0:
		_fitted.queue_redraw()
	if (_pulling and _down_kind == "table") or not _lit_parts.is_empty():
		_tray.queue_redraw()
		_lip.queue_redraw()
		_fitted.queue_redraw()
		for id: String in _lit_parts.keys():
			if Time.get_ticks_msec() - int(_lit_parts[id]) > 1000:
				_lit_parts.erase(id)


func _flying_to(t: Control) -> bool:
	for f in _fly:
		if f["to"] == t:
			return true
	return false


## Holograms stand only in cards seen whole: every table card, the hand cards not overlapped, a pulled
## card and cards in flight. Each takes a free stage slot of its good (COPIES each).
## Is canvas point at under a card drawn over card c (any card, a flying one too)?
func _covered_at(c: GoodsCard, at: Vector2) -> bool:
	var cz := _draw_z(c)
	for o: GoodsCard in _hcards + _tcards:
		if o != c and o.visible and o.is_visible_in_tree() and o.modulate.a >= 0.3:
			var oz := _draw_z(o)
			if (oz > cz or (oz == cz and o.is_greater_than(c))) and _canvas_box(o, Rect2(Vector2.ZERO, o.size)).has_point(at):
				return true
	return false


## A canvas item's z as drawn: its own z plus its parents' while relative (equal z: later in the tree is drawn later).
static func _draw_z(c: CanvasItem) -> int:
	var z := 0
	var n: Node = c
	while n is CanvasItem:
		z += (n as CanvasItem).z_index
		if not (n as CanvasItem).z_as_relative:
			break
		n = n.get_parent()
	return z


## Rect r in control c's own units as a box on the canvas (turned cards: the box round them).
static func _canvas_box(c: Control, r: Rect2) -> Rect2:
	var xf := c.get_global_transform()
	var b := Rect2(xf * r.position, Vector2.ZERO)
	for p: Vector2 in [Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]:
		b = b.expand(xf * p)
	return b


func _place_models() -> void:
	var inv := _stage.get_global_transform().affine_inverse()
	var used := {}
	_placed.clear()
	var want: Array = []
	for i in _table_sig.size():
		if i < _tcards.size() and _tcards[i].visible and bool(_tcards[i].get_meta("whole", true)):
			want.append(_tcards[i])
	var n := _order.size()
	for k in n: # (every hand card seen whole: all of them when they don't overlap, else the last and raised ones)
		if bool(_hcards[k].get_meta("whole", true)):
			want.append(_hcards[k])
	if _pulling and _down_kind == "hand" and not _group.is_empty(): # (a pulled set overlaps too: its top card only)
		var top: int = _group.max()
		if top != n - 1 and not want.has(_hcards[top]):
			want.append(_hcards[top])
	for f in _fly:
		want.append(f["card"])
	var cards: Array = [] # every card drawn, with its draw order and canvas box (what may cover a model)
	for t: GoodsCard in _hcards + _tcards:
		if t.visible and t.is_visible_in_tree() and t.modulate.a >= 0.3:
			cards.append([t, _draw_z(t), _canvas_box(t, Rect2(Vector2.ZERO, t.size))])
	for f in _fly:
		var fc: GoodsCard = f["card"]
		if fc.is_visible_in_tree() and fc.modulate.a >= 0.3:
			cards.append([fc, _draw_z(fc), _canvas_box(fc, Rect2(Vector2.ZERO, fc.size))])
	var now := Time.get_ticks_msec()
	var dt := clampf((now - _cov_at) / 1000.0, 0.0, 0.1)
	_cov_at = now
	var seen := {}
	var due: Array = [] # [card, shown 0..1, covered, model centre, size, transform]
	for c: GoodsCard in want:
		if c.modulate.a < 0.05 or not c.is_visible_in_tree():
			continue
		var xf := c.get_global_transform()
		var spot: Array = c.model_spot()
		# shown only while no card drawn over this one lies over the model itself (a card over its foot or edge is fine);
		# covered, it shrinks out quickly and grows back when clear (the user, 2026-12-24: "The planets cards models show
		# through on top of the cards im selling")
		var s: float = spot[1]
		var mc: Vector2 = spot[0]
		var mr := _canvas_box(c, Rect2(mc - Vector2(s * 0.42, s * 0.52), Vector2(s * 0.84, s * 0.9)))
		var cz := _draw_z(c)
		var hid := false
		for e: Array in cards:
			var o: GoodsCard = e[0]
			if o == c:
				continue
			var oz: int = e[1]
			if (oz > cz or (oz == cz and o.is_greater_than(c))) and (e[2] as Rect2).intersects(mr):
				hid = true
				break
		var id := c.get_instance_id()
		seen[id] = true
		var k: float = _cov.get(id, 0.0 if hid else 1.0)
		k = move_toward(k, 0.0 if hid else 1.0, dt * COVER_RATE)
		_cov[id] = k
		if k > 0.0:
			due.append([c, k, hid, mc, s, xf])
	# slots: a card keeps last frame's slot (no jump in its turn), uncovered cards come first, and a good whose copies
	# are all in use gets another (HoloStage.add_copy, kept till you leave: _trim_models); a covered model shrinking
	# out only takes a slot that is left over (the release check, 2026-12-24: one of two Ore in the hand had none)
	due.sort_custom(func(a: Array, b: Array) -> bool: return (not a[2] and b[2]) or (a[2] == b[2] and float(a[1]) > float(b[1])))
	var slot_of := {}
	var grew := false
	for e: Array in due:
		var c: GoodsCard = e[0]
		var was: int = _slot_of.get(c.get_instance_id(), -1)
		if was >= 0 and not used.has(was) and (_slots.get(c.model_name(), _slots["crate"]) as Array).has(was):
			used[was] = true
			slot_of[c.get_instance_id()] = was
	for e: Array in due:
		var c: GoodsCard = e[0]
		if slot_of.has(c.get_instance_id()):
			continue
		var nm := c.model_name() if _slots.has(c.model_name()) else "crate"
		var pool: Array = _slots[nm]
		var slot := -1
		for ps: int in pool:
			if not used.has(ps):
				slot = ps
				break
		if slot < 0 and not bool(e[2]) and not grew: # (one a frame: a copy is ~2 ms on the desktop)
			slot = _stage.add_copy(nm)
			grew = true
			if slot >= 0:
				pool.append(slot)
		if slot < 0:
			continue
		used[slot] = true
		slot_of[c.get_instance_id()] = slot
	_slot_of = slot_of
	for e: Array in due:
		var c: GoodsCard = e[0]
		if not slot_of.has(c.get_instance_id()):
			continue
		var slot: int = slot_of[c.get_instance_id()]
		var k: float = e[1]
		var xf: Transform2D = e[5]
		var mc: Vector2 = e[3]
		_placed[slot] = c
		var kk := k * k * (3.0 - 2.0 * k)
		_stage.place(slot, inv * (xf * mc), float(e[4]) * xf.get_scale().y / _stage.get_global_transform().get_scale().y * _holo_k(c) * kk, float(c.get_meta("dim", 1.0)))
	for id: int in _cov.keys():
		if not seen.has(id):
			_cov.erase(id)
	for nm: String in _slots:
		for s: int in _slots[nm]:
			if not used.has(s):
				_stage.place(s, Vector2.ZERO, 0.0)


# ---------------------------------------------------------------- the entrance and the deal's payoff
# Beats, as shares of ENTER_TIME: the tray slides down from the top with PortUI's header as its rim (0-0.28), the line
# draws out from the middle with a glint (0.15-0.45), deny and accept lock in (0.42-0.58), the name (0.4-0.6), the hand
# dealt into the tray one card after another (from 0.3), the planet's cards rising from it (from 0.45), the tabs
# (PortUI, 0.8-1).

func enter(len := ENTER_TIME) -> void:
	_builds = 0
	_rule_told = -1
	_u = 0.0
	_u_rate = 1.0 / maxf(len, 0.01)
	# the planet's cards rise face down and turn over (GoodsCard.flip, the card back); not on a quick tab return
	for c in _tcards:
		c.remove_meta("turned")
		if len >= ENTER_TIME * 0.5:
			c.face_down = true
		elif c.face_down:
			c.face_down = false
	_u_then = Callable()
	_cued.clear()
	if _sets_panel != null and _sets_panel.visible:
		show_sets(false) # (left open at the last port, it showed over this one before its entrance)
	_anim()
	if not _sets_seen() and len >= ENTER_TIME:
		# (the list of sets opens by itself once ever, a little after the entrance, so the cards and the banners are in
		# first; the coordinator, 2026-12-23: it covered the screen before the entrance had played)
		_u_then = func() -> void:
			get_tree().create_timer(SETS_WAIT).timeout.connect(func() -> void:
				if is_visible_in_tree() and _u_rate == 0.0 and _u >= 1.0 and not _sets_seen():
					show_sets(true))


func leave(then: Callable, len := LEAVE_TIME) -> void:
	_u_rate = -1.0 / maxf(len, 0.01)
	_u_then = func() -> void:
		_trim_models()
		then.call()
	_cued.clear()
	_cue("leave")
	show_sets(false)


func finish() -> void:
	if _u_rate > 0.0:
		_u = 1.0
		_u_rate = 0.0
		_anim()
		if _u_then.is_valid():
			var t := _u_then
			_u_then = Callable()
			t.call()
	for f in _fly:
		(f["card"] as Control).queue_free()
		if f["to"] != null:
			(f["to"] as Control).modulate.a = 1.0
	_fly.clear()


func entering() -> bool:
	return _u_rate != 0.0


## The banners hang from past the screen's top to just over the deal row, in the room between the screen's sides
## and the planet's cards (at most 80 units at 390 wide); with too little room the small want flag stands in.
func _place_banners() -> void:
	if _ban_want == null or not _ban_want.is_inside_tree():
		return
	var scr: Vector2 = get_viewport().get_visible_rect().size
	var x0 := INF
	var x1 := -INF
	for c: GoodsCard in _tcards:
		if c.visible and c.has_meta("home"):
			var pt: Control = c.get_parent()
			var home: Vector2 = c.get_meta("home")
			var a := pt.get_global_transform() * home
			var b := pt.get_global_transform() * (home + c.size)
			x0 = minf(x0, a.x)
			x1 = maxf(x1, b.x)
	var gap := 4.0
	var bw := 80.0 * scr.x / 390.0 if x0 == INF else minf(minf(x0, scr.x - x1) - gap * 2.0, 80.0 * minf(scr.x, scr.y) / 390.0)
	var foot := _strip.get_global_rect().position.y - 4.0
	var room := bw >= 34.0 and foot > 120.0
	_want.modulate.a = 0.0 if room else 1.0 # (keeps its place in the name row, so the name stays centred)
	_want.mouse_filter = Control.MOUSE_FILTER_IGNORE if room else Control.MOUSE_FILTER_STOP
	var inv: Transform2D = port.get_global_transform().affine_inverse()
	for i in 2:
		var b: PortBanner = _ban_want if i == 0 else _ban_side
		b.visible = room and is_visible_in_tree()
		if not b.visible:
			continue
		var left := gap if i == 0 else scr.x - gap - bw
		var tl: Vector2 = inv * Vector2(left, 0.0)
		var br: Vector2 = inv * Vector2(left + bw, foot)
		b.position = tl
		b.size = br - tl
		b.unroll(_ban_k)


func phase(a: float, b: float) -> float:
	return clampf((_u - a) / maxf(b - a, 0.001), 0.0, 1.0)


func _cue(what: String, once := "") -> void:
	if what in ["base", "mult", "prize", "total", "burn"]:
		cue.emit(what)
		return
	var key := once if once != "" else what
	if _cued.has(key):
		return
	_cued[key] = true
	cue.emit(what)


static func _out(e: float) -> float:
	return 1.0 - pow(1.0 - e, 3.0)


static func _back(e: float) -> float:
	var c := 1.9
	return 1.0 + (c + 1.0) * pow(e - 1.0, 3.0) + c * pow(e - 1.0, 2.0)


func _card_beat(table: bool, card: Control) -> Vector2:
	var k := int(card.get_meta("order", 0))
	if table:
		return Vector2(0.45 + 0.05 * k, 0.45 + 0.05 * k + 0.28)
	var a := 0.3 + 0.025 * mini(k, 16)
	return Vector2(a, a + 0.25)


func _holo_k(card: Control) -> float:
	if _u >= 1.0:
		return 1.0
	if card is GoodsCard and (card as GoodsCard).showing_back():
		return 0.0 # (no model over the card back)
	var b := _card_beat(card.get_parent() == _table, card)
	var e := phase(b.x, b.y)
	if e <= 0.0:
		return 0.0
	if e < 0.6:
		return 0.0 if int(Time.get_ticks_msec() / 45) % 3 == 0 else e / 0.6
	return 1.0


## A port's rule is said in words once as you arrive (RULE_SAY s), then only its plaque stays.
const RULE_SAY := 3.5

func _step_rule() -> void:
	if port == null or port.planet < 0 or _rule == null or not _rule.visible or _u < 1.0 or not is_visible_in_tree():
		return
	if _rule_told != port.planet:
		_rule_told = port.planet
		_rule_until = Time.get_ticks_msec() + int(RULE_SAY * 1000.0)
		_tip_rule = true
		_show_want_tip(true)
	elif _rule_until > 0 and Time.get_ticks_msec() > _rule_until:
		_rule_until = 0
		if _tip_rule:
			_show_want_tip(false)


func _step_entrance(delta: float) -> void:
	_step_rule()
	if _u_rate == 0.0:
		return
	_u = clampf(_u + _u_rate * minf(delta, DeskSwap.STEP_MAX), 0.0, 1.0) # (the long frame a port opens in is not skipped over)
	var done := (_u_rate > 0.0 and _u >= 1.0) or (_u_rate < 0.0 and _u <= 0.0)
	_anim()
	if done:
		_u_rate = 0.0
		if _u_then.is_valid():
			var t := _u_then
			_u_then = Callable()
			t.call()


func _anim() -> void:
	var dust: Color = Skins.pal(port.skin)["glow"] if port != null and port.skin != "" else Color(1.0, 0.8, 0.5)
	if port != null and port.planet >= 0:
		var look := Data.planet_look(port.planet)
		dust = (look.get("dot", look.get("chart", dust)) as Color).lerp(Color.WHITE, 0.3)
	# the tray first, down from the top (PortUI moves its header, the rim, by the same tray_k)
	var tk := tray_k()
	var drop := tray_from() * (1.0 - tk) # (PortUI moves its header, the rim, by the same)
	_tray.position.y = _tray_y + drop
	_tray_at = _tray_y
	_lip.position.y = (_feet - 2.0 if flip() else _feet - LIP_H * 0.4) + drop
	if flip(): # (the keys stand in the rim's row: they come up with it)
		_sets_b.position.y = _key_y + drop
		_sort_b.position.y = _key_y + drop
	_tray.modulate.a = minf(1.0, tk * 2.0)
	_lip.modulate.a = _tray.modulate.a
	if tk > 0.0 and _u_rate > 0.0:
		_cue("tray")
	var lr := phase(0.15, 0.45)
	for ln in _lines:
		(ln as _Line).reveal = lr
		(ln as _Line).from_end = ln == _lines[0]
		(ln as Control).queue_redraw()
	if lr > 0.0 and _u_rate > 0.0:
		_cue("line")
	_mid.modulate.a = lr
	var kk := phase(0.42, 0.58)
	for b in [_clear_b, _ok_b]:
		var bc := b as Control
		bc.pivot_offset = bc.size * 0.5
		bc.scale = Vector2.ONE * maxf(0.001, _back(kk))
		bc.modulate.a = minf(1.0, kk * 3.0)
	if kk > 0.0 and _u_rate > 0.0:
		_cue("lock")
	var nk := phase(0.4, 0.6)
	_name_row.modulate.a = nk
	_ban_k = phase(0.3, 0.75) # (the banners unroll as the name comes in)
	_sort_b.modulate.a = nk
	_sets_b.modulate.a = nk
	if nk > 0.0 and _u_rate > 0.0:
		_cue("name")
	for side in 2:
		var tiles: Array[GoodsCard] = _hcards if side == 0 else _tcards
		for c in tiles:
			if not c.visible or not c.has_meta("home"):
				continue
			var home: Vector2 = c.get_meta("home")
			var b := _card_beat(side == 1, c)
			var e := phase(b.x, b.y)
			c.pivot_offset = c.size * 0.5
			if _u >= 1.0:
				c.position = home
				c.scale = Vector2.ONE
				c.rotation = 0.0
				c.modulate.a = 1.0
				if side == 1:
					c.self_modulate = Color.WHITE
					if c.face_down and not c.has_meta("turned"):
						c.face_down = false
				continue
			if side == 1:
				c.position = home + Vector2(0, (1.0 - _out(e)) * (-RISE if flip() else RISE)) # (out of the planet)
				c.scale = Vector2(1.0, 0.85 + 0.15 * _back(e))
				if c.face_down and e > 0.3 and _u_rate > 0.0 and not c.has_meta("turned"):
					c.set_meta("turned", true)
					c.flip(false, clampf(0.3 / maxf(_u_rate, 0.01), 0.15, 0.4)) # (turned over as it rises: the back, then its face)
				c.modulate.a = clampf(e * 3.0, 0.0, 1.0)
				var lit := 1.0 + 0.9 * sin(PI * clampf(e * 1.2, 0.0, 1.0))
				c.self_modulate = Color(lit, lit, lit * 0.95)
				var key := "card%d" % int(c.get_meta("order", 0))
				if e > 0.0 and _u_rate > 0.0 and not _cued.has(key):
					_cue("card", key)
					_fx.burst(_fx_at(c, Vector2(0.5, 1.0)), dust, 12, 260.0)
			else: # dealt into the tray from the left, one after another, a small settle
				c.position = home + Vector2(-(1.0 - _out(e)) * 120.0, -(1.0 - _out(e)) * 50.0 + desk_drop / maxf(_hold.get_global_transform().get_scale().y, 0.001))
				c.scale = Vector2.ONE * (0.8 + 0.2 * _back(e))
				c.rotation = (1.0 - _out(e)) * -0.25
				c.modulate.a = clampf(e * 2.5, 0.0, 1.0)
				if e > 0.0 and _u_rate > 0.0:
					_cue("berth", "berth%d" % int(c.get_meta("order", 0)))
	if lr > 0.0 and lr < 1.0:
		for ln in _lines:
			_fx.glint((ln as _Line).tip_global(), dust.lerp(Color.WHITE, 0.6))


func _fx_at(c: Control, f: Vector2) -> Vector2:
	return _fx.get_global_transform().affine_inverse() * (c.get_global_transform() * (c.size * f))


func _fx_canvas(at: Vector2) -> Vector2:
	return _fx.get_global_transform().affine_inverse() * at


func _canvas(c: Control) -> Rect2:
	var t := c.get_global_transform()
	return Rect2(t * Vector2.ZERO, t.basis_xform(c.size))


## A traded card flies over the line: a sold one down into the planet, a bought one up into the tray (its place waits
## faded; it lands with a small settle). `to_hand` is the hand index it lands as, -1 for a sold card.
func _launch_flyer(c: int, from: Rect2, to_hand: int) -> void:
	var f := GoodsCard.new()
	f.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_face(f, c)
	f.price = 0
	f.state = GoodsCard.PENDING
	_holder.add_child(f)
	_holder.move_child(f, _stage.get_index())
	var hinv := _holder.get_global_transform().affine_inverse()
	f.position = hinv * from.position
	f.size = hinv.basis_xform(from.size)
	var to: Control = null
	if to_hand >= 0:
		var k := _order.find(to_hand)
		if k >= 0:
			to = _hcards[k]
			to.modulate.a = 0.0
	_fly.append({"card": f, "from": from, "to": to, "t": 0.0, "crossed": false})


func _step_flyers(delta: float) -> void:
	if _fly.is_empty():
		return
	var hinv := _holder.get_global_transform().affine_inverse()
	var glow: Color = Skins.pal(port.skin)["glow"]
	var sink := _table.get_global_rect()
	for f in _fly.duplicate():
		f["t"] = float(f["t"]) + delta / CROSS_TIME
		var t := clampf(f["t"], 0.0, 1.0)
		var from: Rect2 = f["from"]
		var to: Rect2
		if f["to"] != null:
			var tc := f["to"] as GoodsCard
			var home: Vector2 = tc.get_meta("home", tc.position)
			var gx := (tc.get_parent() as Control).get_global_transform()
			to = Rect2(gx * home, gx.basis_xform(tc.size))
		else:
			var s := from.size * 0.3
			to = Rect2(Vector2(sink.get_center().x, sink.position.y + sink.size.y * 0.3 if flip() else sink.end.y) - s * 0.5, s)
		var e := t * t * (3.0 - 2.0 * t)
		var pos := from.position.lerp(to.position, e) + Vector2(-sin(PI * t) * 30.0 * _ui_px(), 0)
		var sz := from.size.lerp(to.size, e) * (1.0 + 0.12 * sin(PI * t))
		var card := f["card"] as GoodsCard
		card.position = hinv * pos
		card.size = hinv.basis_xform(sz)
		card.rotation = sin(PI * t) * -0.12
		if f["to"] == null:
			card.modulate.a = 1.0 - maxf(0.0, t - 0.6) / 0.4
		if t >= 0.5 and not f["crossed"]:
			f["crossed"] = true
			_cue("cross", "cross%d" % _fly.find(f))
			_fx.burst(hinv * (pos + sz * 0.5), glow.lerp(Color.WHITE, 0.4), 16, 340.0)
		if t >= 1.0:
			_cue("land", "land%d" % _fly.find(f))
			if f["to"] != null:
				var tc := f["to"] as Control
				tc.modulate.a = 1.0
				tc.scale = Vector2(1.06, 0.94) # (the small settle as it drops in; it eases back)
			card.queue_free()
			_fly.erase(f)
	if _fly.is_empty():
		_cued.clear()


# ---------------------------------------------------------------- drawn parts

class _Line extends Control:
	var col := Color(1.0, 0.85, 0.6, 0.75)
	var across := true
	var reveal := 1.0
	var from_end := false

	func _ends() -> Array:
		var a := Vector2(0, size.y * 0.5) if across else Vector2(size.x * 0.5, 0)
		var b := Vector2(size.x, size.y * 0.5) if across else Vector2(size.x * 0.5, size.y)
		return [b, a] if from_end else [a, b]

	func tip_global() -> Vector2:
		var e := _ends()
		return get_global_transform() * (e[0] as Vector2).lerp(e[1], reveal)

	func _draw() -> void:
		if reveal <= 0.0:
			return
		var e := _ends()
		draw_line(e[0], (e[0] as Vector2).lerp(e[1], reveal), col, 3.0, true)


## The cargo tray behind the hand: the kit's ceramic frame drawn at half its weight (slim rim, thin sides) round PortUI's
## header and the hand, the header's rows its upper rim, a see-through dark inside where the hand stands. Its inside
## edge lights while a planet's card is pulled toward it. The local look is the skin's repaint of the kit.
## (A finer finish for a better ship would be drawn here; not built.)
class _Tray extends Control:
	var ex: TradeExchange
	const K := 0.5 # the kit's pieces drawn at this weight (Panels scaled, so the art keeps its 2x texels)
	var _tex: Texture2D = preload("res://assets/fx/glow.png")
	var _frame: Panel
	var _well: Panel
	var _skin := ""

	func _ready() -> void:
		_frame = Panel.new()
		_well = Panel.new()
		for p: Panel in [_frame, _well]:
			p.mouse_filter = Control.MOUSE_FILTER_IGNORE
			p.scale = Vector2(K, K)
			p.show_behind_parent = true
			add_child(p)

	## Lays the frame round the header (the rim) and the hand, the glass well under the rim.
	func fit() -> void:
		if ex == null or ex.port == null or _frame == null:
			return
		var skin := ex.port.skin if ex.port.skin != "" else "desert"
		if skin != _skin:
			_skin = skin
			_frame.add_theme_stylebox_override("panel", Kit.box("frame", Color.WHITE, false, skin))
			_well.add_theme_stylebox_override("panel", Kit.box("inset", Color.WHITE, false, skin))
		var inv := get_global_transform().affine_inverse()
		if ex.flip(): # the rim (the header) under the cards: the frame from over their heads to the rim's foot
			inv = (ex._hold.get_global_transform() * Transform2D(0.0, Vector2(0, ex._tray_y))).affine_inverse() # (at home)
			var foot := ((inv * ex._rim.end).y + 6.0) if ex._rim.has_area() else size.y
			_frame.position = Vector2.ZERO
			_frame.size = Vector2(size.x, foot) / K
			var rim_top := ((inv * ex._rim.position).y - 4.0) if ex._rim.has_area() else foot - 10.0
			var wr := Rect2(TRAY_PAD * 0.5, 10.0, size.x - TRAY_PAD, rim_top - 10.0)
			_well.visible = wr.size.y > 20.0
			_well.position = wr.position
			_well.size = wr.size / K
			return
		var top := 0.0
		if ex._rim.has_area():
			top = (inv * ex._rim.position).y - 6.0
		_frame.position = Vector2(0, top)
		_frame.size = Vector2(size.x, size.y - top) / K
		var head := ((inv * ex._rim.end).y + 4.0) if ex._rim.has_area() else top + 10.0
		var well := Rect2(TRAY_PAD * 0.5, head, size.x - TRAY_PAD, size.y - head - 2.0)
		_well.visible = well.size.y > 20.0
		_well.position = well.position
		_well.size = well.size / K

	func _draw() -> void:
		if ex == null or _well == null:
			return
		# the fitted parts, small on the keys' line inside the sort key (else the rim's lower edge at the right), lit
		# while they add to the deal's value; your side's emblem inside the sets key (RunState.side)
		if ex.port != null and ex.port.main != null and ex.port.main.run != null and not ex.flip(): # (planet on top: on the lip, _Lip)
			var run: RunState = ex.port.main.run
			var parts: Array = run.parts
			var now := Time.get_ticks_msec()
			var on_line := ex._keys_up
			var y := (ex._keys_mid - ex._tray_y if on_line else _well.position.y + 2.0)
			var x0 := size.x - TRAY_PAD * 0.5 - LIP_KEY - 40.0 if on_line else size.x - 52.0
			for k in parts.size():
				var id := String(parts[k])
				var lit := 0.0
				if ex._lit_parts.has(id):
					lit = clampf(1.0 - float(now - int(ex._lit_parts[id])) / 900.0, 0.0, 1.0)
				var hop := sin(minf((1.0 - lit) * 4.0, 1.0) * PI) if lit > 0.0 else 0.0 # (it jumps as it kicks in)
				PartPlate.draw_roundel(self, id, Vector2(x0 - (parts.size() - 1 - k) * 64.0, y - 16.0 * hop), 27.0 * (1.0 + 0.3 * hop), 1.0, lit)
			var sd := int(run.get("side")) if run.get("side") != null else -1
			if on_line and sd >= 0 and sd < 4 and GoodsCard.atlas() != null:
				var e := 52.0
				var at := Vector2(TRAY_PAD * 0.5 + LIP_KEY + 14.0, y - e * 0.5)
				draw_circle(at + Vector2(e, e) * 0.5, e * 0.62, Color(0.03, 0.03, 0.05, 0.85))
				draw_arc(at + Vector2(e, e) * 0.5, e * 0.62, 0.0, TAU, 40, GoodsCard.SUITS[sd].metal, 2.5, true)
				draw_texture_rect_region(GoodsCard.atlas(), Rect2(at, Vector2(e, e)), GoodsCard.emblem_small_rect(sd))
		# lit on its inside edge while a card of the planet's is pulled toward it
		if not (ex._pulling and ex._down_kind == "table"):
			return
		var c := TEAL
		c.a = 0.55 + 0.25 * sin(Time.get_ticks_msec() / 120.0)
		var w := Rect2(_well.position, _well.size * K)
		var gy := w.position.y - 20.0 if ex.flip() else w.position.y + w.size.y - 30.0 # (the edge toward the line)
		draw_texture_rect(_tex, Rect2(Vector2(w.position.x, gy), Vector2(w.size.x, 50.0)), false, c)


## The tray's front lip over the cards' feet: a bronze bar (the kit's button bronze at half weight) with a lamp per place
## in the hold, lit when filled, teal for what the deal brings in, dark for free places.
class _Lip extends Control:
	var ex: TradeExchange
	var _bar: Panel
	var _skin := ""

	func _ready() -> void:
		_bar = Panel.new()
		_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_bar.scale = Vector2(0.5, 0.5)
		_bar.show_behind_parent = true
		add_child(_bar)

	func _draw() -> void:
		if ex == null or ex.port == null or ex.port.main == null or ex.port.planet < 0:
			return
		var skin := ex.port.skin if ex.port.skin != "" else "desert"
		if skin != _skin:
			_skin = skin
			_bar.add_theme_stylebox_override("panel", Kit.box("btn", Color.WHITE, false, skin))
		_bar.size = size * 2.0
		var run := ex._run()
		var cap := run.capacity()
		var keep := run.hand.size() - ex.give.size()
		var coming := ex.take.size()
		var span := size.x - 60.0
		var step := minf(30.0, span / maxf(1.0, cap))
		var x0 := (size.x - step * (cap - 1)) * 0.5
		var y := size.y * 0.5
		var rr := clampf(step * 0.28, 3.0, 7.0)
		for k in cap:
			var at := Vector2(x0 + k * step, y)
			var col := Color(0.08, 0.07, 0.06)
			if k < keep:
				col = Color(1.0, 0.78, 0.38)
			elif k < keep + coming:
				col = TEAL
			draw_circle(at, rr + 1.5, Color(0, 0, 0, 0.6), true, -1.0, true)
			draw_circle(at, rr, col, true, -1.0, true)
		if keep + coming > cap: # over: the lamps past the end in red
			for k in keep + coming - cap:
				draw_circle(Vector2(x0 + (cap + k) * step, y), rr, Color(1.0, 0.35, 0.3), true, -1.0, true)
		if not ex.flip():
			return
		# (planet on top) small on the lip's ends: your side's emblem at the left, the fitted parts at the right, lit
		# while they add to the deal's value
		var sd := int(run.get("side")) if run.get("side") != null else -1
		if sd >= 0 and sd < 4 and GoodsCard.atlas() != null:
			var e := size.y * 1.3
			var c := Vector2(TRAY_PAD + e * 0.5 + 4.0, y)
			draw_circle(c, e * 0.62, Color(0.03, 0.03, 0.05, 0.9))
			draw_arc(c, e * 0.62, 0.0, TAU, 32, GoodsCard.SUITS[sd].metal, 2.0, true)
			draw_texture_rect_region(GoodsCard.atlas(), Rect2(c - Vector2(e, e) * 0.5, Vector2(e, e)), GoodsCard.emblem_small_rect(sd))
		var now := Time.get_ticks_msec()
		var pr := size.y * 0.62
		for k in run.parts.size():
			var id := String(run.parts[k])
			var lit := 0.0
			if ex._lit_parts.has(id):
				lit = clampf(1.0 - float(now - int(ex._lit_parts[id])) / 900.0, 0.0, 1.0)
			var hop := sin(minf((1.0 - lit) * 4.0, 1.0) * PI) if lit > 0.0 else 0.0 # (it jumps as it kicks in)
			PartPlate.draw_roundel(self, id, Vector2(size.x - TRAY_PAD - pr - 4.0 - (run.parts.size() - 1 - k) * (pr * 2.0 + 6.0), y - 14.0 * hop), pr * (1.0 + 0.6 * hop), 1.0, lit)


## With the 3D desk on (it covers the lip): the fitted parts either side of the money, in slot order left to right, each
## jumping and lit as its step drops into the deal's value.
class _Fitted extends Control:
	const R := 36.0 # UI units
	const STEP := 84.0
	const FROM := 150.0 # the money's half width, kept clear
	var ex: TradeExchange

	func _draw() -> void:
		if ex == null or not ex.desk_on or ex.port == null or ex.port.main == null or ex.port.main.run == null:
			return
		var parts: Array = ex._run().parts
		if parts.is_empty():
			return
		var u := ex._ui_px()
		var inv := get_global_transform().affine_inverse()
		var gap := ex._crest_gap.get_global_rect()
		var c := Vector2(gap.get_center().x, gap.end.y + 4.0 * u)
		var left := ceili(parts.size() / 2.0)
		if not ex.stacked: # (sideways: in one row in the open space over the desk)
			c = get_viewport().get_visible_rect().size * Vector2(0.81, 0.68)
		c.y += ex.desk_drop
		var now := Time.get_ticks_msec()
		var k0 := inv.get_scale().x * u
		for k in parts.size():
			var x := (k - (parts.size() - 1) * 0.5) * STEP if not ex.stacked else (-(FROM + (left - 1 - k) * STEP) if k < left else FROM + (k - left) * STEP)
			var id := String(parts[k])
			var lit := 0.0
			if ex._lit_parts.has(id):
				lit = clampf(1.0 - float(now - int(ex._lit_parts[id])) / 900.0, 0.0, 1.0)
			var hop := sin(minf((1.0 - lit) * 4.0, 1.0) * PI) if lit > 0.0 else 0.0
			PartPlate.draw_roundel(self, id, inv * (c + Vector2(x, -22.0 * hop) * u), R * (1.0 + 0.35 * hop) * k0, ex.phase(0.6, 1.0), lit)


## Under the hand: a soft glow behind each set being sold (the cards of a set light up together; gold when the port
## wants it), and behind the cards a touched table card would join.
class _Glows extends Control:
	var ex: TradeExchange
	var table := false # (the table's layer: lights the planet's cards; else the hand's)
	var _tex: Texture2D = preload("res://assets/fx/glow.png")

	func _ready() -> void:
		var m := CanvasItemMaterial.new()
		m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		material = m

	func _draw() -> void:
		if ex == null:
			return
		var inv := get_global_transform().affine_inverse()
		var pulse := 0.8 + 0.2 * sin(Time.get_ticks_msec() / 260.0)
		if table: # the planet's cards: those joined into a set of yours, the ones the held card would join, the flash
			for g: Dictionary in ex._groups():
				var col: Color = g.col
				col.a = 0.6 * pulse
				for j: int in g.table:
					_glow_tile(ex._tcards[j] if j < ex._tcards.size() else null, inv, col)
			var hc := TEAL
			hc.a = 0.7
			for j: int in ex._sell_hint_joins():
				_glow_tile(ex._tcards[j] if j < ex._tcards.size() else null, inv, hc)
			if ex._flash_t >= 0.0:
				var f := 1.0 - ex._flash_t
				for j: int in ex._join_flash:
					var col: Color = (ex._join_flash[j] as Color).lerp(Color.WHITE, 0.4 * f)
					col.a = 1.2 * f * f
					_glow_tile(ex._tcards[j] if j < ex._tcards.size() else null, inv, col, 1.0 + 0.4 * f)
			return
		for g: Dictionary in ex._groups():
			var col: Color = g.col
			col.a = 0.6 * pulse
			for i: int in g.hand:
				_glow_card(ex._order.find(i), inv, col)
		if ex._sell_hint >= 0 and not ex._sell_hint_joins().is_empty():
			var hc := TEAL
			hc.a = 0.7
			_glow_card(ex._order.find(ex._sell_hint), inv, hc)
		# the cards in your hand that would earn the port's want, gold and breathing, until they are in the deal
		var wc := WANT_GOLD
		wc.a = 0.45 * pulse
		for i: int in ex._want_cards:
			if not ex.give.has(i):
				_glow_card(ex._order.find(i), inv, wc)
		if ex._touch_hint >= 0:
			var c := TEAL
			c.a = 0.75
			for i: int in ex._joins_shown():
				_glow_card(ex._order.find(i), inv, c)

	func _glow_card(k: int, inv: Transform2D, col: Color) -> void:
		if k < 0 or k >= ex._hcards.size():
			return
		_glow_tile(ex._hcards[k], inv, col)

	func _glow_tile(t: Control, inv: Transform2D, col: Color, grow := 1.0) -> void:
		if t == null or not t.visible:
			return
		var g := t.get_global_transform()
		var r := Rect2(inv * (g * Vector2.ZERO), inv.basis_xform(g.basis_xform(t.size)))
		var gx := r.size.x * 0.35 * grow
		var gy := r.size.y * 0.2 * grow
		draw_texture_rect(_tex, r.grow_individual(gx, gy, gx, gy), false, col)


## Over the cards: each set's name small under its cards, and the gentle mark on the planet's cards that would complete
## something in your hand.
class _Marks extends Control:
	var ex: TradeExchange
	var FONT: Font = Fonts.text()

	func _draw() -> void:
		if ex == null or ex.port == null:
			return
		var inv := get_global_transform().affine_inverse()
		_draw_rims(inv)
		_draw_sets(inv)
		_draw_here(inv)
		var tx := inv * ex._table.get_global_transform()
		for j: int in ex.take: # a taken card's place on the planet's side stays, faint, while it lies in your hand
			if ex._slot_rect.has(j):
				var r0: Rect2 = ex._slot_rect[j]
				var r := Rect2(tx * r0.position, tx.basis_xform(r0.size))
				draw_rect(r, Color(1.0, 0.9, 0.7, 0.06))
				_dashed(r, Color(1.0, 0.9, 0.7, 0.35), maxf(2.0, r.size.x * 0.015))
		var pulse := 0.65 + 0.35 * sin(Time.get_ticks_msec() / 400.0)
		for i in ex._table_sig.size():
			if i >= ex._tcards.size():
				break
			var t := ex._tcards[i]
			if not t.visible or ex.take.has(i) or String(t.get_meta("hint", "")) == "" or t.modulate.a < 0.5:
				continue
			var r := _rect(t, inv)
			var c := r.position + Vector2(r.size.x * 0.5, -r.size.x * 0.05)
			if ex.flip(): # (at its foot, toward your hand)
				c.y = r.end.y + r.size.x * 0.05
			if ex._covered_at(t, get_global_transform() * c): # (under a card drawn over it, a sold one: no mark on top)
				continue
			var s := r.size.x * 0.06 * (1.0 if ex._touch_hint != i else 1.4)
			var col := TEAL
			col.a = pulse
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -s * 1.6), c + Vector2(s * 0.4, -s * 0.4), c + Vector2(s * 1.6, 0),
				c + Vector2(s * 0.4, s * 0.4), c + Vector2(0, s * 1.6), c + Vector2(-s * 0.4, s * 0.4), c + Vector2(-s * 1.6, 0),
				c + Vector2(-s * 0.4, -s * 0.4)]), col)

	## Rims on the cards that sell into the planet's: thin and steady gold on yours that would (the quiet sign), in its
	## group's colour on each card of a set in the deal (yours and the planet's), teal on the held card and what it
	## would join, bright on the joined table cards as the deal is sealed. Only the part of a card showing is rimmed.
	func _draw_rims(inv: Transform2D) -> void:
		var lw := maxf(2.0, ex._hand_ch * 0.012)
		var hint := ex._sell_hint_joins()
		for i: int in ex._joinable:
			if i == ex._sell_hint and not hint.is_empty():
				continue
			var k := ex._order.find(i)
			if k >= 0 and k < ex._hcards.size():
				_rim(ex._hcards[k], inv, Color(JOIN_RIM, 0.95), lw)
		for g: Dictionary in ex._groups():
			var c: Color = g.col
			for i: int in g.hand:
				var k := ex._order.find(i)
				if k >= 0 and k < ex._hcards.size():
					_rim(ex._hcards[k], inv, c, lw * 1.5)
			for j: int in g.table:
				if j < ex._tcards.size():
					_rim(ex._tcards[j], inv, c, lw * 1.5)
		if not hint.is_empty():
			var k := ex._order.find(ex._sell_hint)
			if k >= 0 and k < ex._hcards.size():
				_rim(ex._hcards[k], inv, TEAL, lw * 1.5)
			for j: int in hint:
				if j < ex._tcards.size():
					_rim(ex._tcards[j], inv, TEAL, lw * 1.5)
		if ex._flash_t >= 0.0:
			var f := 1.0 - ex._flash_t
			for j: int in ex._join_flash:
				if j < ex._tcards.size():
					var c: Color = (ex._join_flash[j] as Color).lerp(Color.WHITE, 0.5 * f)
					c.a = f
					_rim(ex._tcards[j], inv, c, lw * (1.0 + 1.5 * f))

	## A rim round tile t, less what any card drawn over it hides (the next in an overlapped row, the sold row).
	func _rim(t: GoodsCard, inv: Transform2D, col: Color, lw: float) -> void:
		if not t.visible or t.modulate.a < 0.3:
			return
		var r := _rect(t, inv)
		var over: Array[Rect2] = []
		var tab := t.get_parent() == ex._table
		for o: GoodsCard in (ex._tcards if tab else ex._hcards):
			if o != t and o.visible and o.modulate.a >= 0.3 and (o.z_index > t.z_index or (o.z_index == t.z_index and o.get_index() > t.get_index())):
				over.append(_rect(o, inv))
		if tab: # (the cards being sold lie over the planet's)
			for i: int in ex.give:
				var k := ex._order.find(i)
				if k >= 0 and k < ex._hcards.size() and ex._hcards[k].visible:
					over.append(_rect(ex._hcards[k], inv))
		r = r.grow(lw) # (just outside the card's own gold frame)
		var edges := [[r.position, Vector2(r.end.x, r.position.y)], [Vector2(r.end.x, r.position.y), r.end],
			[Vector2(r.position.x, r.end.y), r.end], [r.position, Vector2(r.position.x, r.end.y)]]
		for pass_ in 2: # a soft glow, then the line; each edge less what lies over it
			var w := lw * (3.0 if pass_ == 0 else 1.0)
			var k := Color(col, col.a * (0.3 if pass_ == 0 else 1.0))
			for e: Array in edges:
				for s: Array in _open(e[0], e[1], over):
					draw_line(s[0], s[1], k, w)

	## The pieces of the axis-aligned segment a-b not under any of the rects.
	func _open(a: Vector2, b: Vector2, over: Array[Rect2]) -> Array:
		var hz := absf(a.y - b.y) < 0.01
		var lo := a.x if hz else a.y
		var hi := b.x if hz else b.y
		var cuts: Array = []
		for o in over:
			if hz and o.position.y <= a.y and o.end.y >= a.y:
				cuts.append([o.position.x, o.end.x])
			elif not hz and o.position.x <= a.x and o.end.x >= a.x:
				cuts.append([o.position.y, o.end.y])
		cuts.sort_custom(func(p: Array, q: Array) -> bool: return p[0] < q[0])
		var out: Array = []
		var at := lo
		for c: Array in cuts:
			if c[0] > at:
				out.append([at, minf(c[0], hi)])
			at = maxf(at, c[1])
			if at >= hi:
				break
		if at < hi:
			out.append([at, hi])
		return out.filter(func(s: Array) -> bool: return s[1] - s[0] > 1.0).map(func(s: Array) -> Array:
			return [Vector2(s[0], a.y), Vector2(s[1], a.y)] if hz else [Vector2(a.x, s[0]), Vector2(a.x, s[1])])

	## Cards bought at this port (RunState.can_sell_here): a small lock under the rank, always; just after one is
	## dealt (or the seal tried with one) the locks swell and glow red and "Bought here" stands over them.
	func _draw_here(inv: Transform2D) -> void:
		var run := ex._run()
		var p: int = ex.port.planet
		var age := Time.get_ticks_msec() - ex._here_at
		var lit := clampf(1.0 - float(age) / float(TradeExchange.HERE_SHOW), 0.0, 1.0)
		var shown: Array[Rect2] = []
		for k in ex._hcards.size():
			var t := ex._hcards[k]
			var i := ex._order[k] if k < ex._order.size() else -1
			if i < 0 or i >= run.hand.size() or not t.visible or t.modulate.a < 0.3 or run.can_sell_here(p, i):
				continue
			var r := _rect(t, inv)
			var w := r.size.x * (0.13 + 0.05 * lit)
			var c := r.position + Vector2(r.size.x * 0.165, r.size.y * 0.43)
			var col := Color(1.0, 0.8, 0.5).lerp(Color(1.0, 0.3, 0.25), lit)
			_lock(c, w, col, lit)
			if ex.give.has(i):
				shown.append(r)
		if lit <= 0.0 or shown.is_empty():
			return
		var u := shown[0]
		for r in shown:
			u = u.merge(r)
		var text := "Bought here"
		var fs := Fonts.dsize(34)
		var df := Fonts.display()
		var sz := df.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		var at := Vector2(u.get_center().x - sz.x * 0.5, u.position.y - df.get_descent(fs) - 8.0)
		var x0 := (inv * Vector2.ZERO).x
		var x1 := (inv * Vector2(get_viewport_rect().size.x, 0.0)).x
		at.x = clampf(at.x, x0 + 8.0, maxf(x0 + 8.0, x1 - sz.x - 8.0))
		var a := minf(1.0, lit * 3.0)
		draw_string_outline(df, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 8, Color(0, 0, 0, 0.8 * a))
		draw_string(df, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1.0, 0.45, 0.38, a))

	## The sets being sold, by name and multiplier: upright on the deal line under the value ("Run of 4 x2.8 + Pair
	## x1.6"; the coordinator: over the planet's cards the holograms hid them); sideways, where the line is a narrow
	## column, on a small dark plate across the top of each set, drawn over the models (this layer is above them).
	func _draw_sets(inv: Transform2D) -> void:
		if ex._q.is_empty():
			return
		var parts: Array = [] # [text, colour, meld]
		for g: Dictionary in ex._groups(): # (each in its group's colour, as its cards are lit)
			var m: Dictionary = g.m
			var mult := ("x%.1f" % float(m.mult)).trim_suffix(".0")
			parts.append([String(Cards.KIND_NAME.get(m.kind, m.kind)) + " " + mult, g.col, m])
		if parts.is_empty():
			return
		var outline := Color(0, 0, 0, 0.8)
		var df := Fonts.display() # (set names; their multipliers' figures fall back to the text face)
		if ex.stacked and not ex.desk_on: # (with the desk: over each set, as sideways: the crest is under the value)
			var fs := Fonts.dsize(32)
			var sep := "  +  "
			var widths: Array = []
			var total := 0.0
			var x0 := (inv * Vector2.ZERO).x
			var x1 := (inv * Vector2(get_viewport_rect().size.x, 0.0)).x
			while true:
				widths.clear()
				total = 0.0
				for p: Array in parts:
					var wpx := df.get_string_size(String(p[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
					widths.append(wpx)
					total += wpx
				total += df.get_string_size(sep, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x * (parts.size() - 1)
				if total <= x1 - x0 - 16.0 or fs <= 24:
					break
				fs -= 2
			var vr := ex._mid.get_global_rect()
			var at := Vector2(inv * Vector2(vr.get_center().x, 0)).x - total * 0.5
			at = clampf(at, x0 + 8.0, maxf(x0 + 8.0, x1 - total - 8.0))
			var y := (inv * Vector2(0, vr.end.y)).y + df.get_ascent(fs) - 4.0
			for k in parts.size():
				var p: Array = parts[k]
				if k > 0:
					draw_string_outline(df, Vector2(at, y), sep, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 8, outline)
					draw_string(df, Vector2(at, y), sep, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 0.9, 0.7, 0.8))
					at += df.get_string_size(sep, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
				draw_string_outline(df, Vector2(at, y), String(p[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 8, outline)
				draw_string(df, Vector2(at, y), String(p[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, p[1])
				at += float(widths[k])
			return
		var plates: Array = [] # [plate, text, colour]
		var fs := Fonts.dsize(28)
		for p: Array in parts: # sideways: a plate over each set
			var m: Dictionary = p[2]
			var lo := INF
			var hi := -INF
			var head := INF
			for i: int in m.cards:
				var k := ex._order.find(i)
				if k < 0:
					continue
				var r := _rect(ex._hcards[k], inv)
				lo = minf(lo, r.position.x)
				hi = maxf(hi, r.end.x)
				head = minf(head, r.position.y)
			if lo == INF:
				continue
			var sz := df.get_string_size(String(p[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
			plates.append([Rect2(Vector2((lo + hi) * 0.5 - sz.x * 0.5 - 10.0, head - sz.y * 0.5 - 4.0), Vector2(sz.x + 20.0, sz.y + 4.0)), p[0], p[1]])
		# side by side, never over each other (a set of one card of yours and the planet's is narrower than its name):
		# pushed apart left to right and kept on screen; if they still don't fit, every other one a row up
		plates.sort_custom(func(a: Array, b: Array) -> bool: return (a[0] as Rect2).position.x < (b[0] as Rect2).position.x)
		var x0 := (inv * Vector2.ZERO).x + 6.0
		var x1 := (inv * Vector2(get_viewport_rect().size.x, 0.0)).x - 6.0
		for k in plates.size():
			var r: Rect2 = plates[k][0]
			if k > 0:
				r.position.x = maxf(r.position.x, (plates[k - 1][0] as Rect2).end.x + 6.0)
			plates[k][0] = r
		if not plates.is_empty():
			var over_r := (plates[-1][0] as Rect2).end.x - x1
			var room_l := (plates[0][0] as Rect2).position.x - x0
			var sh := minf(maxf(over_r, 0.0), maxf(room_l, 0.0))
			for q: Array in plates:
				(q as Array)[0] = Rect2((q[0] as Rect2).position - Vector2(sh, 0.0), (q[0] as Rect2).size)
			if over_r - sh > 0.0:
				for k in plates.size():
					var r: Rect2 = plates[k][0]
					if k % 2 == 1:
						r.position.y -= r.size.y + 4.0
					r.position.x = clampf(r.position.x, x0, maxf(x0, x1 - r.size.x))
					plates[k][0] = r
		for q: Array in plates:
			var plate: Rect2 = q[0]
			draw_rect(plate, Color(0.03, 0.025, 0.03, 0.85))
			draw_rect(plate, Color(q[2], 0.7), false, 2.0)
			draw_string(df, Vector2(plate.position.x + 10.0, plate.position.y + 2.0 + df.get_ascent(fs)), String(q[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, q[2])

	func _dashed(r: Rect2, c: Color, lw: float) -> void:
		var pts := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y), r.position]
		for k in 4:
			var a: Vector2 = pts[k]
			var b: Vector2 = pts[k + 1]
			var n := maxi(2, int(a.distance_to(b) / (lw * 6.0)))
			for q in n:
				if q % 2 == 0:
					draw_line(a.lerp(b, float(q) / n), a.lerp(b, float(q + 1) / n), c, lw)

	func _lock(c: Vector2, w: float, col: Color, lit: float) -> void:
		if lit > 0.0:
			var g := Color(1.0, 0.3, 0.2, 0.35 * lit)
			draw_circle(c, w * 0.95, g)
		draw_circle(c, w * 0.62, Color(0, 0, 0, 0.6))
		var bw := w * 0.62
		var bh := w * 0.46
		var body := Rect2(c + Vector2(-bw * 0.5, -bh * 0.15), Vector2(bw, bh))
		draw_arc(c + Vector2(0, -bh * 0.15), bw * 0.3, PI, TAU, 12, col, maxf(2.0, w * 0.09), true)
		draw_rect(body, col)
		draw_circle(body.get_center(), bw * 0.09, Color(0, 0, 0, 0.8))

	func _rect(t: Control, inv: Transform2D) -> Rect2:
		var g := t.get_global_transform()
		return Rect2(inv * (g * Vector2.ZERO), inv.basis_xform(g.basis_xform(t.size)))


## What a port wants, as a symbol (Cards.want): a faction's emblem, a rank, a run (steps), a set (two cards alike), the
## spices (a crown). Spent-looking (dim, grey, struck through) while it is sated.
## Who a sale helps on the map (RunState quote().sway, the user's influence): the faction's small emblem with a
## chevron rising over it in its colour. A symbol only (the coordinator: no number).
class _FineKey extends Button:
	var f := -1 # the side owed, -1 a bounty
	var amount := 0
	var short := false
	var armed := false
	var _shake := 0.0
	var FONT: Font = Fonts.text()

	func shake() -> void:
		_shake = 0.35
		set_process(true)

	func _process(delta: float) -> void:
		_shake = maxf(0.0, _shake - delta)
		queue_redraw()
		if _shake <= 0.0:
			set_process(false)

	func _draw() -> void:
		var s := size
		var dx := sin(_shake * 60.0) * 6.0 * (_shake / 0.35)
		var r := minf(s.y * 0.42, 40.0)
		var c := Vector2(r + 8.0 + dx, s.y * 0.5)
		# a red wax seal: the side's emblem pressed in (a bounty: a hunter's sight)
		var red := Color(0.62, 0.1, 0.09) if not armed else Color(0.85, 0.16, 0.12)
		draw_circle(c, r + 3.0, Color(0, 0, 0, 0.55), true, -1.0, true)
		draw_circle(c, r, red, true, -1.0, true)
		draw_arc(c, r * 0.84, 0.0, TAU, 40, red.lightened(0.25), 3.0, true)
		if f >= 0 and GoodsCard.atlas() != null:
			var e := r * 1.2
			draw_texture_rect_region(GoodsCard.atlas(), Rect2(c - Vector2(e, e) * 0.5, Vector2(e, e)), GoodsCard.emblem_small_rect(f), Color(1.0, 0.85, 0.75))
		else:
			var ink := Color(1.0, 0.85, 0.75)
			draw_arc(c, r * 0.42, 0.0, TAU, 32, ink, 5.0, true)
			for k in 4:
				var d := Vector2.RIGHT.rotated(k * PI * 0.5)
				draw_line(c + d * r * 0.25, c + d * r * 0.68, ink, 5.0, true)
		# the sum, or a tick when lit to pay
		var x := c.x + r + 10.0
		var col := Color(1.0, 0.45, 0.35) if short else Color(1.0, 0.86, 0.5)
		if armed:
			var t := Vector2(x + 18.0, s.y * 0.5)
			var pts := PackedVector2Array([t + Vector2(-16, 0), t + Vector2(-4, 13), t + Vector2(20, -15)])
			draw_polyline(pts, Color(0, 0, 0, 0.6), 12.0, true)
			draw_polyline(pts, Color(0.45, 1.0, 0.85), 7.0, true)
		else:
			draw_circle(Vector2(x + 12.0, s.y * 0.5), 11.0, Color(0.95, 0.72, 0.3), true, -1.0, true)
			draw_string_outline(FONT, Vector2(x + 28.0, s.y * 0.5 + 13.0), str(amount), HORIZONTAL_ALIGNMENT_LEFT, -1, 38, 10, Color(0, 0, 0, 0.6))
			draw_string(FONT, Vector2(x + 28.0, s.y * 0.5 + 13.0), str(amount), HORIZONTAL_ALIGNMENT_LEFT, -1, 38, col)


class _SwayMark extends Control:
	var f := -1

	func _draw() -> void:
		if f < 0 or GoodsCard.atlas() == null:
			return
		var s := size
		var col: Color = GoodsCard.SUITS[f].metal
		var e := minf(s.x, s.y - 18.0)
		draw_texture_rect_region(GoodsCard.atlas(), Rect2(Vector2((s.x - e) * 0.5, s.y - e), Vector2(e, e)), GoodsCard.emblem_small_rect(f))
		var c := Vector2(s.x * 0.5, 9.0)
		var pts := PackedVector2Array([c + Vector2(-12, 7), c + Vector2(0, -5), c + Vector2(12, 7)])
		draw_polyline(pts, Color(0, 0, 0, 0.7), 8.0, true)
		draw_polyline(pts, col, 4.0, true)


class _WantMark extends Control:
	var w := {}
	var spent := false
	var days := 0 # (sated) days until it wants again
	var mult := 2.0
	var lit := false # cards in your hand would earn it: it glows with them
	var FONT: Font = Fonts.text()

	func _draw() -> void:
		var s := size
		var col := Color(1.0, 0.9, 0.62) if not spent else Color(0.55, 0.52, 0.5, 0.6)
		# a banner hanging from a bronze rod, notched at the foot: what this port wants
		# dark with a gold edge, or the asked faction's own colours when it wants a faction's cards
		var cloth := Color(0.07, 0.06, 0.09)
		var edge := Color(0.95, 0.72, 0.36)
		if String(w.get("kind", "")) == "suit":
			var row: Dictionary = GoodsCard.SUITS[int(w.suit)]
			cloth = (row.deep as Color).darkened(0.25)
			edge = row.metal
		if spent:
			cloth = Color(0.14, 0.13, 0.14)
			edge = Color(0.4, 0.38, 0.36)
		var bw := s.x * 0.86
		var x0 := (s.x - bw) * 0.5
		var pts := PackedVector2Array([Vector2(x0, 6), Vector2(x0 + bw, 6), Vector2(x0 + bw, s.y - 2),
			Vector2(s.x * 0.5, s.y - 18), Vector2(x0, s.y - 2)])
		draw_colored_polygon(pts, cloth)
		var loop := pts.duplicate()
		loop.append(pts[0])
		draw_polyline(loop, edge, 2.5, true)
		draw_line(Vector2(0, 5), Vector2(s.x, 5), edge, 5.0, true)
		var c := Vector2(s.x * 0.5, (s.y - 12) * 0.5 + 3)
		var r := bw * 0.5
		var tex := GoodsCard.atlas()
		match String(w.get("kind", "")):
			"suit":
				if tex != null:
					var e := r * 1.3
					var tint := Color.WHITE if not spent else Color(0.5, 0.5, 0.5, 0.6)
					draw_texture_rect_region(tex, Rect2(c - Vector2(e, e) * 0.5, Vector2(e, e)), GoodsCard.emblem_rect(int(w.suit)), tint)
			"rank":
				var t: String = Cards.RANKS[int(w.rank) - 2] if int(w.rank) >= 2 else ""
				var fs := int(r * 1.15)
				var tw := FONT.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
				draw_string(FONT, c + Vector2(-tw * 0.5, fs * 0.36), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
			"runs":
				for k in 3:
					var bh := r * (0.45 + 0.3 * k)
					draw_rect(Rect2(c + Vector2(-r * 0.6 + k * r * 0.42, r * 0.55 - bh), Vector2(r * 0.3, bh)), col)
			"sets":
				for k in 2:
					var o := Vector2(-r * 0.22 + k * r * 0.36, -r * 0.08 + k * r * 0.16)
					var rr := Rect2(c + o - Vector2(r * 0.3, r * 0.48), Vector2(r * 0.6, r * 0.96))
					draw_rect(rr, Color(0.03, 0.03, 0.07), true)
					draw_rect(rr, col, false, 2.0)
			"faces":
				if tex != null:
					var e := Vector2(r * 1.4, r * 1.4 * 56.0 / 80.0)
					draw_texture_rect_region(tex, Rect2(c - e * 0.5, e), GoodsCard.crown_rect(2), col)
		if spent:
			draw_line(c + Vector2(-r * 0.7, r * 0.7), c + Vector2(r * 0.7, -r * 0.7), Color(0.75, 0.3, 0.25, 0.8), 3.0, true)
		if lit and not spent: # (breathing gold round it while your hand could earn it)
			var a := 0.45 + 0.3 * sin(Time.get_ticks_msec() / 260.0)
			var g := loop.duplicate()
			draw_polyline(g, Color(WANT_GOLD, a), 6.0, true)
		# what it pays (or, sated, the days until it wants again) under the banner's point
		var tag := ("%dd" % days) if spent and days > 0 else ("x" + TradeExchange._num(mult))
		var fs2 := 26
		var tw2 := FONT.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2).x
		draw_string_outline(FONT, Vector2((s.x - tw2) * 0.5, s.y + fs2 * 0.85), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2, 6, Color(0, 0, 0, 0.7))
		draw_string(FONT, Vector2((s.x - tw2) * 0.5, s.y + fs2 * 0.85), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2, col)


## The sort key: ascending steps (by rank) and the four emblems (by faction), the one in use lit.
class _SortMark extends Control:
	var by_suit := false

	func _draw() -> void:
		var h := minf(size.y, size.x) * 0.52
		var c := size * 0.5
		var on := Color(1.0, 0.86, 0.55)
		if not by_suit: # by rank: three rising steps
			for k in 3:
				var bh := h * (0.4 + 0.3 * k)
				draw_rect(Rect2(c + Vector2(-h * 0.5 + k * h * 0.36, h * 0.5 - bh), Vector2(h * 0.26, bh)), on)
			return
		var tex := GoodsCard.atlas() # by faction: the four emblems
		if tex != null:
			var e := h * 0.62
			for k in 4:
				var p := c + Vector2((k % 2) * e - e, (k / 2) * e - e)
				draw_texture_rect_region(tex, Rect2(p, Vector2(e, e)), GoodsCard.emblem_rect(k), Color.WHITE)


## The sets key's symbol: three small cards fanned.
class _SetsMark extends Control:
	func _draw() -> void:
		var c := size * 0.5
		var h := size.y * 0.5
		var col := Color(1.0, 0.86, 0.55)
		for k in 3:
			var x := (k - 1) * h * 0.32
			var rr := Rect2(c + Vector2(x - h * 0.3, -h * 0.5 + absf(k - 1) * h * 0.08), Vector2(h * 0.6, h))
			draw_rect(rr, Color(0.03, 0.03, 0.07), true)
			draw_rect(rr, col, false, 2.0)


## A few card faces drawn small for the sets list (rank on a dark card; one colour when the set is one faction's).
class _MiniHand extends Control:
	var ranks: Array = []
	var one_suit := false
	var FONT: Font = Fonts.text()

	func _draw() -> void:
		var n := ranks.size()
		if n == 0:
			return
		var h := size.y * 0.92
		var w := h * 0.62
		var step := minf(w * 0.8, (size.x - w) / maxf(1.0, n - 1))
		for k in n:
			var r := int(ranks[k])
			var suit_: int = 1 if one_suit else [0, 2, 1, 3, 0][k % 5]
			var deep: Color = GoodsCard.SUITS[suit_].deep # (as the cards: the house's ground, gold edge, ivory rank)
			var rr := Rect2(Vector2(k * step, (size.y - h) * 0.5), Vector2(w, h))
			draw_rect(rr, Color(0.03, 0.035, 0.08).lerp(deep, 0.55), true)
			draw_rect(rr, GoodsCard.AGED_GOLD, false, 1.5)
			var fs := int(h * 0.5)
			draw_string(FONT, rr.position + Vector2(w * 0.12, fs * 0.95), Cards.RANKS[r - 2], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, GoodsCard.IVORY)


## Sparks and glints: the glow sprite (assets/fx/glow.png), added, moved and faded on the CPU.
class _Fx extends Control:
	var _tex: Texture2D = preload("res://assets/fx/glow.png")
	var _p: Array = []
	var _glints: Array = []

	func _ready() -> void:
		var m := CanvasItemMaterial.new()
		m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		material = m

	func burst(at: Vector2, col: Color, n: int, speed: float) -> void:
		for i in n:
			var a := randf_range(PI * 1.05, PI * 1.95)
			var v := Vector2(cos(a), sin(a)) * speed * randf_range(0.35, 1.0)
			var life := randf_range(0.35, 0.7)
			_p.append([at, v, life, life, col, randf_range(14.0, 30.0)])
		if _p.size() > 160:
			_p = _p.slice(_p.size() - 160)

	func glint(at: Vector2, col: Color) -> void:
		_glints.append([get_global_transform().affine_inverse() * at, col])

	func _process(delta: float) -> void:
		if _p.is_empty() and _glints.is_empty():
			if visible:
				queue_redraw()
			return
		for q in _p:
			q[0] += q[1] * delta
			q[1] = (q[1] as Vector2) * (1.0 - 2.5 * delta) + Vector2(0, 220.0 * delta)
			q[2] -= delta
		_p = _p.filter(func(q: Array) -> bool: return q[2] > 0.0)
		queue_redraw()

	func _draw() -> void:
		for q in _p:
			var k: float = q[2] / q[3]
			var c: Color = q[4]
			c.a = k
			var r: float = q[5] * (0.5 + 0.5 * k)
			draw_texture_rect(_tex, Rect2(q[0] - Vector2(r, r), Vector2(r, r) * 2.0), false, c)
		for g in _glints:
			var c: Color = g[1]
			draw_texture_rect(_tex, Rect2(g[0] - Vector2(34, 34), Vector2(68, 68)), false, c)
			draw_texture_rect(_tex, Rect2(g[0] - Vector2(70, 8), Vector2(140, 16)), false, c * Color(1, 1, 1, 0.7))
		_glints.clear()
