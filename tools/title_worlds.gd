extends SceneTree
## The title over chosen worlds: a still of each, small ones on one sheet, or a short clip of its ships.
## "$G" --path . --audio-driver Dummy --fixed-fps 30 --position 400,1500 --resolution 390x844 -s res://tools/title_worlds.gd -- --out=<dir>
##   --worlds=all | 0,11,37   which (Data.PLANETS indices; default the title's own draw)
##   --sheet                  195 px copies on one sheet, 12 across, in order
##   --wait=20                frames before each still
##   --film=5                 every 2nd frame of that many seconds of the first world, as film_000.png on

var out := "user://title_worlds"
var worlds: Array[int] = []
var sheet := false
var wait := 20
var film := 0.0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a == "--worlds=all":
			for i in Data.PLANETS.size():
				worlds.append(i)
		elif a.begins_with("--worlds="):
			for s in a.substr(9).split(","):
				worlds.append(int(s))
		elif a == "--sheet":
			sheet = true
		elif a.begins_with("--wait="):
			wait = int(a.substr(7))
		elif a.begins_with("--film="):
			film = float(a.substr(7))
	DirAccess.make_dir_recursive_absolute(out)
	_run()


func _image() -> Image:
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func _run() -> void:
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var t: TitleView = main.title_view
	var small: Array[Image] = []
	for i in worlds:
		t.world = i
		t.set_home(i)
		t.ships.begin()
		for k in wait:
			await process_frame
		if film > 0.0:
			for k in int(film * 30.0):
				await process_frame
				if k % 2 == 0:
					(await _image()).save_png("%s/film_%03d.png" % [out, k / 2])
			break
		var img := await _image()
		if sheet:
			img.resize(195, 195 * img.get_height() / img.get_width(), Image.INTERPOLATE_LANCZOS)
			small.append(img)
		else:
			img.save_png("%s/%s_%dx%d.png" % [out, String(Data.PLANETS[i]["name"]).to_lower(), root.size.x, root.size.y])
		print("WORLD ", i, " ", Data.PLANETS[i]["name"])
	if sheet and not small.is_empty():
		var w := small[0].get_width()
		var h := small[0].get_height()
		var all := Image.create(w * mini(12, small.size()), h * ceili(small.size() / 12.0), false, small[0].get_format())
		for k in small.size():
			all.blit_rect(small[k], Rect2i(0, 0, w, h), Vector2i(k % 12 * w, k / 12 * h))
		all.save_png("%s/sheet.png" % out)
	quit()
