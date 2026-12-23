extends SceneTree
## The port's tank bubble at fills from half to full, over many slosh times: counts the frames whose fluid would not
## draw (its outline would not triangulate, so the bubble showed as an empty dark circle with the tank full).
## "$G" --headless --path . --audio-driver Dummy -s res://tools/spice_bubble_check.gd

func _initialize() -> void:
	var b := SpiceBubble.new()
	var c := Vector2(38, 38)
	var r := 76.0 * 0.42 * 0.9
	var fails := 0
	var tried := 0
	var by_fill := {}
	for f in [0.5, 0.9, 0.97, 0.99, 0.995, 0.999, 0.9995, 0.9999, 0.99999, 0.999999, 1.0]:
		var bad := 0
		for k in 600:
			var t := k * 0.0173
			tried += 1
			if SpiceBubble.cleaned(b.fluid_pts(c, r, f, t)).is_empty():
				bad += 1
		by_fill[f] = bad
		fails += bad
	print("BUBBLE fills that would not draw (of 600 times each): ", by_fill)
	print("BUBBLE fails %d of %d" % [fails, tried])
	b.free()
	quit()
