extends SceneTree
## The money panel's turning coin (the user, 2026-12-23: "The money logo needs to be bigger on the screen and spinning"):
## FRAMES pictures of the coin model (assets/models/coin/coin.glb, a03f647's) turning once about its upright axis,
## SIZE px each, in one strip COLS across, transparent, lit by a key light near the camera and a soft fill, so the face
## and the reeded edge catch light at every angle. Ledger draws one frame at a time on the glass (no 3D at run time).
## Run again after the coin changes (needs a window: the renderer):
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 400x400 -s res://tools/bake_coin_spin.gd
## then "$G" --headless --path . --import.

const OUT := "res://assets/ui/coin/coin_spin.png"
const FRAMES := 32
const COLS := 8
const SIZE := 128


func _initialize() -> void:
	_run()


func _run() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(SIZE * 2, SIZE * 2) # (drawn at 2x, shrunk: smoother edges)
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0, 0, 0, 0)
	# a warm sky to reflect (the background stays clear): gold needs something bright to mirror, or its face goes brown
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	# bright everywhere a face can turn to (so it is gold at every angle), the key light's sun disc in it the glint
	# that sweeps over the face as it turns
	sm.sky_top_color = Color(1.0, 0.93, 0.8)
	sm.sky_horizon_color = Color(1.0, 0.84, 0.58)
	sm.ground_bottom_color = Color(0.55, 0.4, 0.24)
	sm.ground_horizon_color = Color(0.9, 0.7, 0.45)
	sm.energy_multiplier = 1.5
	sm.sun_angle_max = 25.0
	sm.sun_curve = 0.08
	sky.sky_material = sm
	env.environment.sky = sky
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.environment.ambient_light_energy = 0.8
	env.environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	vp.add_child(env)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 1.12
	cam.position = Vector3(0, 0, 3)
	vp.add_child(cam)
	cam.current = true
	var key := DirectionalLight3D.new()
	key.light_energy = 2.6
	key.look_at_from_position(Vector3(-0.5, 0.6, 3.0), Vector3.ZERO)
	vp.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.light_energy = 0.7
	fill.light_color = Color(1.0, 0.9, 0.75)
	fill.look_at_from_position(Vector3(0.9, -0.3, 2.0), Vector3.ZERO)
	vp.add_child(fill)
	# a ring of lights round the coin's turn: a face turned by an angle mirrors a light at twice that angle, so every
	# frame of the turn has one in its highlight (gold at every angle, the glint sweeping over as it turns)
	for k in 6:
		var yaw := deg_to_rad(-150.0 + 60.0 * k)
		var l := DirectionalLight3D.new()
		l.light_energy = 1.3
		l.light_color = Color(1.0, 0.92, 0.78)
		l.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
		l.look_at_from_position(Vector3(sin(yaw) * 3.0, 0.5 + 0.3 * (k % 2), cos(yaw) * 3.0), Vector3.ZERO)
		vp.add_child(l)
	var pivot := Node3D.new()
	vp.add_child(pivot)
	var coin: Node3D = (load("res://assets/models/coin/coin.glb") as PackedScene).instantiate()
	pivot.add_child(coin)
	var rows := ceili(float(FRAMES) / COLS)
	var sheet := Image.create(SIZE * COLS, SIZE * rows, false, Image.FORMAT_RGBA8)
	for f in FRAMES:
		pivot.rotation = Vector3(0, TAU * f / FRAMES, 0)
		for i in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image()
		img.convert(Image.FORMAT_RGBA8)
		img.resize(SIZE, SIZE, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(img, Rect2i(0, 0, SIZE, SIZE), Vector2i((f % COLS) * SIZE, (f / COLS) * SIZE))
	sheet.save_png(ProjectSettings.globalize_path(OUT))
	print("COIN SPIN saved %s (%dx%d, %d frames)" % [OUT, sheet.get_width(), sheet.get_height(), FRAMES])
	quit()
