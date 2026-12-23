extends SceneTree
## Bakes assets/stars/prominence.png, the strip that flows along a prominence's strands (shaders/prominence.gdshader):
## u along the strand (tiles seamlessly), v across it. R: brightness, fine threads of plasma, knots and gaps along
## them, soft to nothing at both edges. G: the hot core. Run: godot --headless --path . -s tools/bake_prominence.gd,
## then --import. Mipmaps on in its .import.

const W := 256
const H := 64
const OUT := "res://assets/stars/prominence.png"


func _initialize() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7071
	# threads: a place across, a slow wander (whole waves along the strip), a width, and brightness waves along it
	var threads: Array = []
	for i in 7:
		threads.append({"v": rng.randf_range(0.25, 0.75), "amp": rng.randf_range(0.02, 0.08), "k": rng.randi_range(1, 3),
			"ph": rng.randf() * TAU, "w": rng.randf_range(0.025, 0.06), "b": rng.randf_range(0.5, 1.0),
			"bk": rng.randi_range(2, 6), "bph": rng.randf() * TAU})
	# knots along the strip (bright blobs) and gaps (thin places)
	var knots: Array = []
	for i in 9:
		knots.append({"u": rng.randf(), "v": rng.randf_range(0.35, 0.65), "r": rng.randf_range(0.03, 0.08),
			"b": rng.randf_range(-0.6, 0.9)})
	var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
	for y in H:
		var v := (y + 0.5) / H
		var edge := smoothstep(0.0, 0.3, v) * smoothstep(1.0, 0.7, v)
		for x in W:
			var u := (x + 0.5) / W
			var s := 0.0
			for t: Dictionary in threads:
				var c: float = t["v"] + t["amp"] * sin(TAU * t["k"] * u + t["ph"])
				var dv := (v - c) / float(t["w"])
				var along := 0.55 + 0.45 * sin(TAU * t["bk"] * u + t["bph"])
				s += exp(-dv * dv) * float(t["b"]) * along
			for kn: Dictionary in knots:
				var du := absf(u - float(kn["u"]))
				du = minf(du, 1.0 - du) # (seamless along u)
				var dd := Vector2(du * 4.0, v - float(kn["v"])).length() / float(kn["r"])
				s += float(kn["b"]) * exp(-dd * dd)
			s = clampf(s * 0.55, 0.0, 1.0) * edge
			var core := exp(-pow((v - 0.5) / 0.14, 2.0)) * (0.6 + 0.4 * sin(TAU * 3.0 * u + 1.3))
			img.set_pixel(x, y, Color(s, clampf(core, 0.0, 1.0), 0.0, 1.0))
	img.save_png(ProjectSettings.globalize_path(OUT))
	print("baked ", OUT)
	quit()
