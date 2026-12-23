extends SceneTree
## Every piece of the panel kit (Kit) stretched to two sizes on the backdrop, one still, to check the pieces' regions,
## patch margins and look after a bake.
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 1600x900 -s res://tools/kit_sheet.gd -- --out=<dir> [--skin=desert|glass|iron]

func _initialize() -> void:
	var out := "user://kit_sheet"
	var skin := "desert"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--skin="):
			skin = a.substr(7)
	DirAccess.make_dir_recursive_absolute(out)
	var page := Control.new()
	page.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(page)
	var bg := TextureRect.new()
	bg.texture = Kit.back(skin)
	bg.stretch_mode = TextureRect.STRETCH_TILE
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.modulate = Skins.pal(skin)["back"]
	page.add_child(bg)
	var x := 10.0
	var y := 10.0
	var row_h := 0.0
	for name: String in Kit.PIECES:
		var r: Array = Kit.PIECES[name][0]
		var m: Array = Kit.PIECES[name][1]
		for k in [1.0, 2.2]:
			var w := maxf(r[2] * k, m[0] + m[2] + 2)
			var h := maxf(r[3] * (1.0 if name in ["seal", "seal_on", "round", "round_main"] else k * 0.7), m[1] + m[3] + 2)
			if x + w > 1590:
				x = 10
				y += row_h + 10
				row_h = 0
			var p := Panel.new()
			p.add_theme_stylebox_override("panel", Kit.box(name, Skins.pal(skin)["tint"] if name in ["frame", "seal", "seal_on", "divider"] else Color.WHITE, name == "bar_fill", skin))
			p.position = Vector2(x, y)
			p.size = Vector2(w, h)
			page.add_child(p)
			x += w + 10
			row_h = maxf(row_h, h)
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var path := "%s/kit_%s.png" % [out, skin]
	root.get_texture().get_image().save_png(path)
	print("SHOT ", path)
	quit()
