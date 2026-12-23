extends SceneTree
## The ship parts' engraved symbols (GoodsCard.symbol_rect, drawn by PartPlate) on their roundels at 40 and 110 px
## across, each part once, plus a few wide plates, in screen pixels.
##   "$G" --audio-driver Dummy --position 400,1500 --resolution 1800x900 --path . -s res://tools/symbol_sheet.gd -- --out=<png>

const PARTS := ["feeder", "wheel", "fence", "haggler", "collector", "berths", "broker", "mill", "reliquary", "mirror",
	"patron", "charter_0", "charter_1", "charter_2", "charter_3", ""]

var f := 0
var out := "user://symbol_sheet.png"


class Sheet extends Control:
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.07, 0.065, 0.08))
		for i in PARTS.size():
			PartPlate.draw_roundel(self, PARTS[i], Vector2(40 + i * 56, 40), 20.0)
			var big := Vector2(75 + (i % 8) * 125, 160 + (i / 8) * 125)
			PartPlate.draw_roundel(self, PARTS[i], big, 55.0)
		PartPlate.draw_roundel(self, "mill", Vector2(1150, 220), 55.0, 1.0, 1.0) # lit (adding to a sale)


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)


func _build() -> void:
	var layer := CanvasLayer.new()
	root.add_child(layer)
	layer.scale = Vector2.ONE / root.get_final_transform().x.x
	var sheet := Sheet.new()
	sheet.size = Vector2(1800, 900)
	layer.add_child(sheet)
	for i in 4:
		var plate := PartPlate.new()
		plate.position = Vector2(20 + (i % 2) * 560, 440 + (i / 2) * 150)
		plate.size = Vector2(540, 128)
		layer.add_child(plate)
		plate.set_part(["feeder", "charter_2", "mirror", ""][i], "desert", i == 2)


func _process(_d: float) -> bool:
	f += 1
	if f == 5:
		_build()
	if f == 25:
		root.get_texture().get_image().save_png(out)
		print("SHEET ", out)
		return true
	return false
