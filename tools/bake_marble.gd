extends SceneTree
## Bakes the spice marbles' one tiling noise texture, assets/models/goods/marble_noise.png (256 px, RGBA, seamless):
## R soft clouds, G turbulence (its 0.5 contour is the thin filaments and arcs), B cells (the smoke's petals),
## A a second, larger cloud. Read by shaders/marble.gdshader; colour lives in each marble's material.
##   "$G" --headless --path . -s res://tools/bake_marble.gd   then   "$G" --headless --path . --import

const SIZE := 256
const OUT := "res://assets/models/goods/marble_noise.png"


func _initialize() -> void:
	var chans: Array[Image] = [
		_noise(11, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, FastNoiseLite.FRACTAL_FBM, 3.0, 4),
		_noise(23, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, FastNoiseLite.FRACTAL_FBM, 5.0, 3, 1.4),
		_cells(37, 6.0),
		_noise(51, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, FastNoiseLite.FRACTAL_FBM, 2.0, 3),
	]
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	for y in SIZE:
		for x in SIZE:
			img.set_pixel(x, y, Color(chans[0].get_pixel(x, y).r, chans[1].get_pixel(x, y).r,
					chans[2].get_pixel(x, y).r, chans[3].get_pixel(x, y).r))
	img.save_png(OUT)
	print("MARBLE noise -> ", OUT)
	quit()


## Seamless fractal noise, `per` features across the tile; `warp` bends it (G: curling lines).
func _noise(seed: int, kind: int, frac: int, per: float, octaves: int, warp := 0.0) -> Image:
	var n := FastNoiseLite.new()
	n.seed = seed
	n.noise_type = kind
	n.fractal_type = frac
	n.fractal_octaves = octaves
	n.frequency = per / SIZE
	if warp > 0.0:
		n.domain_warp_enabled = true
		n.domain_warp_amplitude = warp * 30.0
		n.domain_warp_frequency = per * 0.7 / SIZE
	return n.get_seamless_image(SIZE, SIZE, false, false, 0.15, true)


## Seamless cells: bright at each cell's middle, dark at its edges (1 - F1 distance).
func _cells(seed: int, per: float) -> Image:
	var n := FastNoiseLite.new()
	n.seed = seed
	n.noise_type = FastNoiseLite.TYPE_CELLULAR
	n.cellular_return_type = FastNoiseLite.RETURN_DISTANCE
	n.fractal_type = FastNoiseLite.FRACTAL_NONE
	n.frequency = per / SIZE
	return n.get_seamless_image(SIZE, SIZE, true, false, 0.15, true)
