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
	if "--deck" in OS.get_cmdline_user_args():
		_deck(layer, cards)
	else:
		_goods(layer, cards)
	var stage := HoloStage.new()
	layer.add_child(stage)
	stage.position = Vector2.ZERO
	stage.size = Vector2(root.size)
	for c: GoodsCard in cards:
		names.append(Data.GOODS[c.good].name if c.good >= 0 else "crate")
	stage.set_goods(names, Color(1.0, 0.75, 0.4))
	for i in cards.size():
		var c: GoodsCard = cards[i]
		var spot := c.model_spot(c.good)
		stage.place(i, c.position + spot[0], spot[1])


## --deck: playing cards, one of each good across the suits, then a joker; large and at true phone size.
func _deck(layer: CanvasLayer, cards: Array) -> void:
	# [suit, rank, good]
	var deck := [[GoodsCard.SUIT_SPICE, 2, 1], [GoodsCard.SUIT_SPICE, 10, 7], [GoodsCard.SUIT_SPICE, 12, 8],
			[GoodsCard.SUIT_ELEMENTS, 3, 0], [GoodsCard.SUIT_ELEMENTS, 8, 2], [GoodsCard.SUIT_ELEMENTS, 13, 5],
			[GoodsCard.SUIT_CRAFTS, 5, 3], [GoodsCard.SUIT_CRAFTS, 11, 4], [GoodsCard.SUIT_RELICS, 14, 6],
			[GoodsCard.SUIT_JOKER, 0, -1]]
	for row in 2:
		var sz := Vector2(160, 267) if row == 0 else SMALL
		for i in deck.size():
			var d: Array = deck[i]
			var at := Vector2(20 + i * 176, 20) if row == 0 else Vector2(20 + i * 124, 330)
			var c := _card(layer, maxi(d[2], 0), at, sz)
			c.good = d[2]
			c.count = 0
			c.suit = d[0]
			c.rank = d[1]
			if d[0] == GoodsCard.SUIT_JOKER:
				c.title = "Contraband"
				c.price = 300
			cards.append(c)
	# states on one card
	var x := 20.0
	for st in [GoodsCard.NORMAL, GoodsCard.PENDING, GoodsCard.DRAGGED, GoodsCard.SHORT]:
		var c := _card(layer, 7, Vector2(x, 540), SMALL)
		c.suit = GoodsCard.SUIT_SPICE
		c.rank = 9
		c.state = st
		c.moved = 1 if st == GoodsCard.PENDING else 0
		cards.append(c)
		x += 124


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
