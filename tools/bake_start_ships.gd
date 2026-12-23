extends SceneTree
## Small pictures of the twelve house ships (Data.house_hulls) for the start screen's collection tile
## (StartPick.SHIP_PICS): each hull three-quarters from above, lit, on clear, 160 px. Not won, the tile draws them dark.
##   "$G" --audio-driver Dummy --position 400,1500 --resolution 640x480 --path . -s res://tools/bake_start_ships.gd
## then --import.

const OUT := "res://assets/ui/start"
const PX := 160


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	for h in Data.house_hulls():
		await _shot(h)
	print("SHIPS done")
	quit()


func _shot(h: int) -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(PX * 2, PX * 2)
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_CLEAR_COLOR
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.7, 0.68, 0.65)
	e.ambient_light_energy = 0.75
	we.environment = e
	vp.add_child(we)
	for l in [[Vector3(-45, 35, 0), 1.5, Color(1.0, 0.92, 0.82)], [Vector3(-15, 210, 0), 0.8, Color(0.7, 0.8, 1.0)]]:
		var d := DirectionalLight3D.new()
		d.rotation_degrees = l[0]
		d.light_energy = l[1]
		d.light_color = l[2]
		vp.add_child(d)
	var pivot := Node3D.new()
	vp.add_child(pivot)
	var m := Models.hull_ship(h)
	pivot.add_child(m)
	pivot.rotation.y = 0.75
	var box := StartPick._bounds(m)
	m.global_position -= box.get_center()
	var cam := Camera3D.new()
	cam.fov = 30.0
	vp.add_child(cam)
	var r := box.size.length() * 0.5
	cam.position = Vector3(0, r * 0.9, r / tan(deg_to_rad(15.0)) * 0.85)
	cam.look_at(Vector3.ZERO, Vector3.UP)
	for i in 4:
		await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8)
	img.resize(PX, PX, Image.INTERPOLATE_LANCZOS)
	img.save_png(ProjectSettings.globalize_path("%s/ship_%s.png" % [OUT, String(Data.HULLS[h].name).to_lower()]))
	print("SHIP ", Data.HULLS[h].name)
	vp.queue_free()
