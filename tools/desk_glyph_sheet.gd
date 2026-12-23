extends SceneTree
## The desk's inlay symbols (DeskGlyphs) at 80, 40 and 20 px in the key's teal on its dark glass, plus the leave
## symbol beside them, into <out>/desk_glyphs.png.
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 640x300 -s res://tools/desk_glyph_sheet.gd -- --out=<dir>

var out := "user://desk_glyphs"
var vp: SubViewport


class Sheet extends Control:
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.06, 0.05, 0.04))
		var x := 12.0
		for k: String in DeskGlyphs.KINDS + ["leave"]:
			var y := 12.0
			for s: float in [80.0, 40.0, 20.0]:
				draw_circle(Vector2(x + 40, y + s * 0.5 + 4), s * 0.62, TradeDesk.KEY_LIT.lightened(0.04), true, -1.0, true)
				var r := Rect2(Vector2(x + 40 - s * 0.5, y + 4), Vector2(s, s))
				if k == "leave":
					continue
				DeskGlyphs.draw(self, k, r, TradeDesk.TEAL)
				y += s + 30
			x += 104.0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	vp = SubViewport.new()
	vp.size = Vector2i(740, 300)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var s := Sheet.new()
	s.size = Vector2(740, 300)
	vp.add_child(s)
	var lv := Icon.make("leave", 80.0, TradeDesk.TEAL)
	s.add_child(lv)
	lv.position = Vector2(12 + 6 * 104, 16)
	lv.size = Vector2(80, 80)
	_shot.call_deferred()


func _shot() -> void:
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png(out + "/desk_glyphs.png")
	print("DESK GLYPHS ", out)
	quit()
