extends SceneTree
## Retired 2026-12-26 with the start worlds (StartPick picks a side now); its pictures are kept, unused, not exported.
## Round portraits of the twelve start worlds (Data.starts) for the start screen's row (StartPick.PORTRAITS):
## each planet as the game draws it, lit three-quarters by its own star, on clear, 192 px.
##   "$G" --audio-driver Dummy --position 400,1500 --resolution 640x480 --path . -s res://tools/bake_start_planets.gd
## then --import.

const OUT := "res://assets/ui/start"
const PX := 192

var vp: SubViewport


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	for f in 4:
		for p in Data.starts(f):
			await _shot(p)
	print("PORTRAITS done")
	quit()


func _shot(p: int) -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(PX * 2, PX * 2)
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_CLEAR_COLOR
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.25, 0.25, 0.3)
	we.environment = e
	vp.add_child(we)
	var pl := Models.planet(p)
	var at := Data.planet_pos(p)
	pl.position = at
	vp.add_child(pl)
	Models.set_maps(pl, true)
	var sun := Data.system_pos(Data.planet_system(p))
	var light := OmniLight3D.new()
	light.position = sun
	light.omni_range = 1e6
	light.omni_attenuation = 0.0
	light.light_energy = 1.6
	light.light_cull_mask = 0xFFFFF
	vp.add_child(light)
	var r := Data.planet_radius(p)
	var to_sun := (sun - at).normalized()
	var side := to_sun.rotated(Vector3.UP, deg_to_rad(55.0)) # three-quarters lit
	var cam := Camera3D.new()
	cam.fov = 30.0
	cam.cull_mask = 0xFFFFF
	vp.add_child(cam)
	var dist := r * 1.12 / sin(deg_to_rad(cam.fov * 0.5))
	cam.position = at + (side + Vector3(0, 0.25, 0)).normalized() * dist
	cam.look_at(at, Vector3.UP)
	cam.far = dist * 4.0
	for i in 4:
		await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8)
	img.resize(PX, PX, Image.INTERPOLATE_LANCZOS)
	# a clean round edge
	for y in PX:
		for x in PX:
			var d := Vector2(x + 0.5 - PX * 0.5, y + 0.5 - PX * 0.5).length() / (PX * 0.5)
			var c := img.get_pixel(x, y)
			c.a *= clampf((1.0 - d) * PX * 0.5, 0.0, 1.0)
			img.set_pixel(x, y, c)
	img.save_png(ProjectSettings.globalize_path("%s/%s.png" % [OUT, Data.planet_key(p)]))
	print("PORTRAIT ", Data.planet_name(p))
	vp.queue_free()
