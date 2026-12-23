extends SceneTree
## A picture of the goods cards (GoodsCard) over the home world on the title: all nine goods large, the same nine at
## true phone size (104 x 173 px, a 390-wide phone), and Water in each state and Spice in each metal. Holograms stand
## where `GoodsCard.model_spot` puts them.
##   "$G" --audio-driver Dummy --position 400,1500 --resolution 1800x900 --path . -s res://tools/card_sheet.gd -- --out=<png>

const GOODS := [1, 7, 8, 6, 0, 2, 3, 4, 5] # Spice, Rose, Azure, Relics, Water, Ore, Silk, Parts, Glass
const SMALL := Vector2(104, 173)
const BIG := Vector2(180, 300)

var main: Node
var f := 0
var out := "user://card_sheet.png"
var _last := 0
var _stage: HoloStage
var _gpu: Array = []
var _frame: Array = []


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	main = load("res://main.tscn").instantiate()
	root.add_child(main)


func _process(_d: float) -> bool:
	f += 1
	if f == 40:
		_build()
	var args := OS.get_cmdline_user_args()
	if "--clip" in args and f >= 100: # --marbles --clip: 6 s of frames (run with --fixed-fps 30) of the large row
		var img := root.get_texture().get_image()
		img = img.get_region(Rect2i(0, 0, 1300, 540))
		img.save_png("%s/f_%03d.png" % [out, f - 100])
		return f - 100 >= 179
	if "--perf" in args and f >= 100: # six spice cards at phone size: frame times (CPU and GPU, ms)
		var vp := _stage.vp.get_viewport_rid()
		RenderingServer.viewport_set_measure_render_time(vp, true)
		var now := Time.get_ticks_usec()
		if f > 160:
			_gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
			_frame.append((now - _last) / 1000.0)
		_last = now
		if f == 460:
			_frame.sort()
			_gpu.sort()
			print("PERF %s frame median %.2f ms (worst %.2f), the models' view on the GPU median %.2f ms (worst %.2f), frames %d" % [
				"marbles" if "--marbles" in args else "other goods", _frame[_frame.size() / 2], _frame[-1],
				_gpu[_gpu.size() / 2], _gpu[-1], _gpu.size()])
			root.get_texture().get_image().save_png(out)
			return true
		return false
	if f == 160:
		root.get_texture().get_image().save_png(out)
		print("SHEET ", out)
		return true
	return false


func _build() -> void:
	var t: Control = main.hud.title
	for c in t.get_children():
		if c is CanvasItem:
			c.visible = false
	var layer := CanvasLayer.new()
	layer.layer = 50
	# (sizes here are screen pixels: undo the project's stretch, so the small row is truly 104 px wide)
	var k: float = root.get_final_transform().x.x
	layer.scale = Vector2.ONE / k
	root.add_child(layer)
	var cards: Array = []
	var names: Array = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--look="):
			GoodsCard.look = int(a.substr(7))
	if "--looks" in OS.get_cmdline_user_args():
		_looks(layer, cards)
	elif "--tarot" in OS.get_cmdline_user_args():
		_tarot(layer, cards)
	elif "--big" in OS.get_cmdline_user_args():
		for i in 3:
			cards.append(_dealt(layer, [2, 1, 0][i], [7, 13, 14][i], Vector2(40 + i * 420, 70), Vector2(380, 633)))
	elif "--suits" in OS.get_cmdline_user_args():
		_suits(layer, cards)
	elif "--flush" in OS.get_cmdline_user_args():
		_flush(layer, cards)
	elif Array(OS.get_cmdline_user_args()).any(func(a: String) -> bool: return a.begins_with("--backs=")):
		var bk := 1
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--backs="):
				bk = int(a.substr(8))
		_backs(layer, cards, bk)
	elif "--perf" in OS.get_cmdline_user_args():
		_perf(layer, cards)
	elif "--marbles" in OS.get_cmdline_user_args():
		_marbles(layer, cards)
	elif "--final" in OS.get_cmdline_user_args():
		_final(layer, cards)
	elif "--deck" in OS.get_cmdline_user_args():
		_deck(layer, cards)
	else:
		_goods(layer, cards)
	var stage := HoloStage.new()
	_stage = stage
	layer.add_child(stage)
	stage.position = Vector2.ZERO
	stage.size = Vector2(root.size)
	for c: GoodsCard in cards:
		names.append(c.model_name())
	stage.set_goods(names, Color(1.0, 0.75, 0.4))
	for i in cards.size():
		var c: GoodsCard = cards[i]
		if c.has_meta("covered"): # under the next card of a hand: no model
			stage.place(i, Vector2.ZERO, 0.0)
			continue
		var spot := c.model_spot()
		stage.place(i, c.position + spot[0], spot[1])


## --deck: a full suit in order large and at true phone size, the Water of each house and the joker, and a hand of
## eight fanned so only each card's left edge shows (at phone size and large).
func _deck(layer: CanvasLayer, cards: Array) -> void:
	var big := Vector2(130, 217)
	for i in 13:
		cards.append(_dealt(layer, GoodsCard.SUIT_A, i + 2, Vector2(20 + i * 136, 28), big))
	for i in 13:
		cards.append(_dealt(layer, GoodsCard.SUIT_A, i + 2, Vector2(20 + i * 112, 272), SMALL))
	for s in 4:
		cards.append(_dealt(layer, s, 2, Vector2(20 + s * 136, 478), big))
	cards.append(_dealt(layer, GoodsCard.SUIT_JOKER, 0, Vector2(20 + 4 * 136, 478), big))
	var hand := [[1, 2], [2, 5], [0, 7], [3, 9], [1, 10], [2, 11], [3, 12], [0, 14]]
	for size_k in 2:
		var sz := SMALL if size_k == 0 else big
		var step := sz.x * 0.3
		var at := Vector2(740, 478) if size_k == 0 else Vector2(1020, 478)
		for i in hand.size():
			var c := _dealt(layer, hand[i][0], hand[i][1], at + Vector2(i * step, 0), sz)
			if i < hand.size() - 1:
				c.set_meta("covered", true)
				c.covered = true
			cards.append(c)


## --suits: the house colours: Karst 7, Vael King, Ossuren Ace large, a Queen of each house, the mixed hand of eight
## and a five-card flush of each house (fanned at phone size, covered cards showing their small emblem), and one card
## of each house whole at phone size, low over the planet.
func _suits(layer: CanvasLayer, cards: Array) -> void:
	var big := Vector2(228, 380)
	for i in 3:
		cards.append(_dealt(layer, [2, 1, 0][i], [7, 13, 14][i], Vector2(20 + i * 244, 20), big))
	for s in 4:
		cards.append(_dealt(layer, s, 12, Vector2(770 + s * 160, 20), Vector2(150, 250)))
	var step := SMALL.x * 0.3
	_fan(layer, cards, [[1, 2], [2, 5], [0, 7], [3, 9], [1, 10], [2, 11], [3, 12], [0, 14]], Vector2(1420, 290), step)
	for s in 4:
		var five := []
		for r in [3, 6, 8, 12, 14]:
			five.append([s, r])
		_fan(layer, cards, five, Vector2(20 + s * 250, 430), step)
	for s in 4:
		cards.append(_dealt(layer, s, 9, Vector2(20 + s * 116, 700), SMALL))
	for s in 4:
		cards.append(_dealt(layer, s, 11, Vector2(520 + s * 116, 700), SMALL))


## --flush: telling the houses apart at true phone size: a mixed hand of eight fanned (only each card's left 30%
## showing), then a five-card flush of each house fanned the same way, and one card of each whole.
func _flush(layer: CanvasLayer, cards: Array) -> void:
	var step := SMALL.x * 0.3
	var hand := [[1, 2], [2, 5], [0, 7], [3, 9], [1, 10], [2, 11], [3, 12], [0, 14]]
	_fan(layer, cards, hand, Vector2(20, 24), step)
	for s in 4:
		var five := []
		for r in [3, 6, 8, 12, 14]:
			five.append([s, r])
		_fan(layer, cards, five, Vector2(20 + (s % 2) * 300, 230 + (s / 2) * 200), step)
	for s in 4:
		cards.append(_dealt(layer, s, 9, Vector2(640 + s * 116, 230), SMALL))


## --tarot: the thirteen of one house at phone size, one card of each house and the joker larger, a mixed hand of
## eight fanned and a flush fanned (phone size).
func _tarot(layer: CanvasLayer, cards: Array) -> void:
	for i in 13:
		cards.append(_dealt(layer, GoodsCard.SUIT_A, i + 2, Vector2(20 + i * 112, 20), SMALL))
	var mid := Vector2(150, 250)
	for s in 5:
		cards.append(_dealt(layer, s, 0 if s == GoodsCard.SUIT_JOKER else 12, Vector2(20 + s * 166, 220), mid))
	var step := SMALL.x * 0.3
	_fan(layer, cards, [[1, 2], [2, 5], [0, 7], [3, 9], [1, 10], [2, 11], [3, 12], [0, 14]], Vector2(880, 220), step)
	_fan(layer, cards, [[3, 4], [3, 8], [3, 10], [3, 13], [3, 14]], Vector2(880, 420), step)


## --looks (with --look=0..3, GoodsCard.look; run at 1300x520): the six cards 2 5 7 10 J A over the four houses
## large and at true phone size, a mixed hand of seven fanned and a flush fanned (phone size).
func _looks(layer: CanvasLayer, cards: Array) -> void:
	var six := [[0, 2], [1, 5], [2, 7], [3, 10], [0, 11], [1, 14]]
	for i in 6:
		cards.append(_dealt(layer, six[i][0], six[i][1], Vector2(12 + i * 188, 10), BIG))
	for i in 6:
		cards.append(_dealt(layer, six[i][0], six[i][1], Vector2(12 + i * 110, 330), SMALL))
	var step := SMALL.x * 0.3
	_fan(layer, cards, [[1, 2], [2, 5], [0, 7], [3, 9], [1, 10], [2, 12], [0, 14]], Vector2(700, 330), step)
	_fan(layer, cards, [[2, 3], [2, 6], [2, 8], [2, 12], [2, 14]], Vector2(1010, 330), step)
	var l := Label.new()
	l.text = "look %d" % GoodsCard.look
	l.add_theme_font_size_override("font_size", 28)
	l.position = Vector2(1150, 20)
	layer.add_child(l)


func _fan(layer: CanvasLayer, cards: Array, hand: Array, at: Vector2, step: float) -> void:
	for i in hand.size():
		var c := _dealt(layer, hand[i][0], hand[i][1], at + Vector2(i * step, 0), SMALL)
		if i < hand.size() - 1:
			c.set_meta("covered", true)
			c.covered = true
		cards.append(c)


func _dealt(layer: CanvasLayer, s: int, r: int, at: Vector2, sz: Vector2) -> GoodsCard:
	var c := GoodsCard.new()
	layer.add_child(c)
	c.position = at
	c.size = sz
	c.deal(s, r)
	var g := -1
	for k in Data.GOODS.size():
		if Data.GOODS[k].name == c.kind:
			g = k
	# (the four new goods have no Data row yet: sheet prices only)
	var extra := {"Salt": 18, "Grain": 36, "Medicine": 120, "Gold": 190}
	c.price = int(Data.GOODS[g].base) if g >= 0 else int(extra.get(c.kind, 300))
	return c


func _goods(layer: CanvasLayer, cards: Array) -> void:
	for i in GOODS.size():
		cards.append(_card(layer, GOODS[i], Vector2(20 + i * 196, 20), BIG))
	for i in GOODS.size():
		cards.append(_card(layer, GOODS[i], Vector2(20 + i * 124, 350), SMALL))
	# states on Water, metals on Spice
	var x := 20.0
	for st in [GoodsCard.NORMAL, GoodsCard.PENDING, GoodsCard.DRAGGED, GoodsCard.SHORT]:
		var c := _card(layer, 0, Vector2(x, 560), SMALL)
		c.state = st
		if st == GoodsCard.PENDING:
			c.moved = 2
		cards.append(c)
		x += 124
	for m in [Color(0.8, 0.9, 1.0), Color(0.78, 0.8, 0.84)]:
		var c := _card(layer, 1, Vector2(x, 560), SMALL)
		c.metal = m
		cards.append(c)
		x += 124


func _card(layer: CanvasLayer, g: int, at: Vector2, sz: Vector2) -> GoodsCard:
	var c := GoodsCard.new()
	layer.add_child(c)
	c.position = at
	c.size = sz
	c.good = g
	c.price = int(Data.GOODS[g].base)
	if g == 1:
		c.count = 3
	if g == 7:
		c.moved = 2
		c.state = GoodsCard.PENDING
	return c


## --final: the final deck (2026-12-23): the thirteen of Nacre in order (Xenon's lilac on the purple), the four spices
## large in Karst (Carmine on the maroon), 10 to Ace of Vael, and Carmine and Xenon of every house at phone size.
func _final(layer: CanvasLayer, cards: Array) -> void:
	for i in 13:
		cards.append(_dealt(layer, GoodsCard.SUIT_D, i + 2, Vector2(20 + i * 136, 20), Vector2(130, 217)))
	for i in 4:
		cards.append(_dealt(layer, GoodsCard.SUIT_C, 11 + i, Vector2(20 + i * 244, 260), Vector2(228, 380)))
	for i in 5:
		cards.append(_dealt(layer, GoodsCard.SUIT_B, 10 + i, Vector2(1000 + i * 160, 260), Vector2(150, 250)))
	for s in 4:
		cards.append(_dealt(layer, s, 14, Vector2(1000 + s * 116, 530), SMALL))
		cards.append(_dealt(layer, s, 9, Vector2(1000 + s * 116, 712), SMALL))


## --backs=<k>: card back candidate k (tools/bake_backs.gd): the back large, at 104 and 40 px, a fanned hand of five
## backs, a face beside its back; the mark alone gold on night blue and black on white at 360, 128, 64 and 32 px; the
## mark with the title lettering.
func _backs(layer: CanvasLayer, cards: Array, k: int) -> void:
	var dir := "res://art/cards/backs_v1/"
	var back := _tex_mip(Image.load_from_file(ProjectSettings.globalize_path(dir + "back_%d.png" % k)))
	var mark := _tex_mip(Image.load_from_file(ProjectSettings.globalize_path(dir + "mark_%d.png" % (1 if k == 4 else k)))) # (4: Gust on Mirage's ground)
	var night := Color(0.035, 0.055, 0.14)
	var gold := Color(0.95, 0.77, 0.42)
	_rect(layer, Rect2(0, 0, 1800, 900), Color(0.06, 0.06, 0.08))
	_pic(layer, back, Rect2(20, 20, 300, 500))
	_pic(layer, back, Rect2(340, 20, 104, 173))
	_pic(layer, back, Rect2(460, 20, 40, 67))
	for i in 5: # a fanned hand of backs at phone size
		var t := _pic(layer, back, Rect2(400 + i * 34, 250, 104, 173))
		t.pivot_offset = Vector2(52, 260)
		t.rotation = deg_to_rad((i - 2) * 7.0)
	cards.append(_dealt(layer, 1, 12, Vector2(340, 560), Vector2(180, 300)))
	_pic(layer, back, Rect2(530, 560, 180, 300))
	# the mark alone: gold on night, black on white
	for j in 2:
		var x := 760 + j * 520
		_rect(layer, Rect2(x, 20, 500, 500), night if j == 0 else Color.WHITE)
		var ink := gold if j == 0 else Color.BLACK
		_pic(layer, mark, Rect2(x + 20, 30, 300, 300), ink)
		_pic(layer, mark, Rect2(x + 340, 30, 128, 128), ink)
		_pic(layer, mark, Rect2(x + 340, 180, 64, 64), ink)
		_pic(layer, mark, Rect2(x + 420, 180, 32, 32), ink)
		# the 32 px icon on a rounded tile, as a browser or app icon shows it
		_rect(layer, Rect2(x + 340, 270, 48, 48), gold.darkened(0.2) if j == 1 else Color(0.02, 0.03, 0.08))
		_pic(layer, mark, Rect2(x + 348, 278, 32, 32), night if j == 1 else gold)
		_pic(layer, mark, Rect2(x + 20, 350, 150, 150), ink)
		var title := _tex_mip(Image.load_from_file(ProjectSettings.globalize_path("res://assets/ui/title/title.png")))
		_pic(layer, title, Rect2(x + 180, 390, 310, 56), Color.WHITE if j == 0 else Color(0.1, 0.1, 0.12))
	# the mark over the lettering, as on the title screen
	_rect(layer, Rect2(760, 540, 1020, 340), night)
	_pic(layer, mark, Rect2(1170, 555, 200, 200), gold)
	_pic(layer, _tex_mip(Image.load_from_file(ProjectSettings.globalize_path("res://assets/ui/title/title.png"))),
			Rect2(950, 770, 640, 116))


func _tex_mip(img: Image) -> ImageTexture:
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _pic(layer: CanvasLayer, tex: Texture2D, r: Rect2, tint := Color.WHITE) -> TextureRect:
	var t := TextureRect.new()
	t.texture = tex
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_SCALE
	t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	t.position = r.position
	t.size = r.size
	t.modulate = tint
	layer.add_child(t)
	return t


func _rect(layer: CanvasLayer, r: Rect2, c: Color) -> void:
	var cr := ColorRect.new()
	cr.color = c
	cr.position = r.position
	cr.size = r.size
	layer.add_child(cr)


## --marbles: the four spices (J Ochre, Q Amaranth, K Cerule, A Solferine) large, each in another house, then each at
## true phone size in two houses. --clip films the large row (frames to the --out folder).
func _marbles(layer: CanvasLayer, cards: Array) -> void:
	for i in 4:
		cards.append(_dealt(layer, [0, 3, 1, 2][i], 11 + i, Vector2(20 + i * 320, 20), Vector2(300, 500)))
	for i in 4:
		for j in 2:
			cards.append(_dealt(layer, [[2, 1], [0, 2], [3, 0], [1, 3]][i][j], 11 + i,
					Vector2(1310 + (i % 2) * 240 + j * 116, 20 + (i / 2) * 190), SMALL))


## --perf (at 390x844): six cards at phone size in two rows of three, as a planet's table shows them; with --marbles
## spices (two of them twice), else six plain goods.
func _perf(layer: CanvasLayer, cards: Array) -> void:
	var marbles := "--marbles" in OS.get_cmdline_user_args()
	var ranks := [11, 12, 13, 14, 11, 12] if marbles else [2, 3, 4, 5, 6, 7]
	for i in 6:
		cards.append(_dealt(layer, i % 4, ranks[i], Vector2(20 + (i % 3) * 120, 430 + (i / 3) * 190), SMALL))
