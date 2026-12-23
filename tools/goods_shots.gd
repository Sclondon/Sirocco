extends SceneTree
## The goods holograms in the real trade screen (the market tab of the first port), at the window's size.
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x844 -s res://tools/goods_shots.gd -- --out=<dir> [--tag=x]

var out := "user://goods_shots"
var tag := "market"


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		if a.begins_with("--tag="):
			tag = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	_run()


func _run() -> void:
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	for i in 20:
		await process_frame
	main.start_run()
	for i in 40:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var s := DisplayServer.window_get_size()
	img.save_png("%s/%dx%d_%s.png" % [out, s.x, s.y, tag])
	print("SHOT ", tag)
	main.queue_free()
	quit()
