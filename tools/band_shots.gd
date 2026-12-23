extends SceneTree
## The shield band's life (ShieldBand): stills at 3x of full, half, low, a hit, broken (the burst and after),
## refilling and the full ring; with --clip frames every 3rd frame through hit, hit, low, break, refill to full.
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x844 -s res://tools/band_shots.gd -- --out=<dir> [--clip]

var out := "user://band_shots"
var main: Main
var c: Console
var clip := false
var _n := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a == "--clip":
			clip = true
	DirAccess.make_dir_recursive_absolute(out)
	DirAccess.make_dir_recursive_absolute(out + "/clip")
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _calm() -> void:
	if "offer" in main.run:
		main.run.set("offer", {})
	var tb = main._talk()
	if tb != null and tb.is_open():
		tb.choose(1, true)


# The band and the radar's top, three times larger.
func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var k := root.get_final_transform().get_scale().x
	var b := c.band
	var r := Rect2(b.get_global_transform_with_canvas().origin * k, b.size * k).grow(6.0 * k)
	r.size.y += c.glass_radius() * k
	r = r.intersection(Rect2(Vector2.ZERO, img.get_size()))
	var crop := img.get_region(Rect2i(r))
	crop.resize(int(r.size.x) * 3, int(r.size.y) * 3, Image.INTERPOLATE_NEAREST)
	crop.save_png("%s/%s.png" % [out, name])


# Holds the band at `level` for n frames, filming every 3rd with --clip.
func _hold(level: float, n: int) -> void:
	c.band.force = level
	for i in n:
		await process_frame
		if clip and _n % 3 == 0:
			await _shot("clip/%04d" % (_n / 3))
		_n += 1


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(20)
	main.start_run()
	main.traffic.enabled = false
	await _frames(5)
	main.undock()
	await _frames(150)
	c = main.hud.console
	main.ship.position = (Data.system_pos(0) + Data.system_pos(1)) * 0.5
	for i in 3:
		_calm()
		await _frames(20)
	if clip:
		await _hold(1.0, 40)
		await _hold(0.62, 60) # a hit
		await _hold(0.3, 60) # another
		await _hold(0.12, 80) # low
		await _hold(0.0, 100) # broken
		for i in 120: # refilling
			await _hold(i / 119.0, 1)
		await _hold(1.0, 60) # full: the ring
		print("CLIP %d frames" % (_n / 3))
	else:
		await _hold(1.0, 120)
		await _shot("full")
		await _hold(0.5, 150)
		await _shot("half")
		await _hold(0.62, 150)
		await _hold(0.35, 4)
		await _shot("hit")
		await _hold(0.35, 150)
		await _hold(0.14, 120)
		await _shot("low")
		await _hold(0.0, 6)
		await _shot("broken_burst")
		await _hold(0.0, 25)
		await _shot("broken_burst2")
		await _hold(0.0, 120)
		await _shot("broken")
		for i in 50:
			await _hold(i / 100.0, 1)
		await _shot("refilling")
		for i in 50:
			await _hold(0.5 + i / 98.0, 1)
		await _hold(1.0, 30)
		await _shot("full_ring")
	print("DONE")
	quit()
