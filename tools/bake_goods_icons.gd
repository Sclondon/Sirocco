extends SceneTree
## Bakes one small picture of each good from its model, for the market panel's keys and rows (so the panel shows the
## same objects as the trade screen): assets/ui/goods/<good>.png, ICON px square, transparent background.
## Each model (assets/models/goods/<lower-case name>.glb, crate.glb for any good without one; ~1 m, standing on its
## origin, front toward +Z, colour from the shared goods_palette.png with its light already baked in) is drawn
## unshaded through an orthographic camera tilted down like the trade screen's (~14 degrees), framed to its bounds.
## Needs a renderer, so not --headless:
##   "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 400x400 -s res://tools/bake_goods_icons.gd
## then "$G" --headless --path . --import
## -- --only=salt,grain bakes only those. Retired goods (a "retired" row: Parts) are never baked: their models share
## palette cells with newer goods now and would come out in the wrong colours; their old pictures stay as they are.

const ICON := 160
const OUT := "res://assets/ui/goods"
const TILT := -14.0 # degrees, as the trade screen's camera
const TURN := 20.0 # degrees round the upright axis, so the pictures have depth
const MARBLE_AT := 3.0 # seconds: the spice marbles are pictured at this moment of their loops


var only: Array = []


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = Array(a.substr(7).split(","))
	_run()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var vp := SubViewport.new()
	vp.size = Vector2i(ICON * 2, ICON * 2) # drawn at twice the size, then scaled down (smoother edges)
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_CLEAR_COLOR
	e.background_color = Color(0, 0, 0, 0)
	e.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.environment = e
	vp.add_child(env)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	vp.add_child(cam)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_texture = load("res://assets/models/goods/goods_palette.png")
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	for g in Data.GOODS.size():
		var key := String(Data.GOODS[g]["name"]).to_lower()
		if bool(Data.GOODS[g].get("retired", false)) or (not only.is_empty() and not only.has(key)):
			continue
		var path := "res://assets/models/goods/%s.glb" % key
		if not ResourceLoader.exists(path):
			path = "res://assets/models/goods/crate.glb"
		var scene := (load(path) as PackedScene).instantiate() as Node3D
		scene.rotation_degrees.y = TURN
		vp.add_child(scene)
		var box := AABB()
		var first := true
		for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
			if mi.name.begins_with("Marble"): # a spice marble keeps its own material, held at a good moment
				var mm := (mi.get_active_material(0) as ShaderMaterial).duplicate() as ShaderMaterial
				mm.set_shader_parameter("still", MARBLE_AT)
				mi.material_override = mm
				continue
			mi.material_override = mat
		await process_frame
		for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
			var b := mi.global_transform * mi.get_aabb()
			box = b if first else box.merge(b)
			first = false
		# frame the bounds: look at the middle from the front, tilted down
		var mid := box.get_center()
		var basis := Basis.from_euler(Vector3(deg_to_rad(TILT), 0, 0))
		cam.transform = Transform3D(basis, mid + basis.z * 10.0)
		# the size that holds every corner on screen, plus a margin
		var inv := cam.transform.affine_inverse()
		var ext := 0.0
		for k in 8:
			var c := inv * box.get_endpoint(k)
			ext = maxf(ext, maxf(absf(c.x), absf(c.y)))
		cam.size = ext * 2.0 * 1.1
		cam.near = 0.05
		cam.far = 40.0
		for i in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image()
		img.resize(ICON, ICON, Image.INTERPOLATE_LANCZOS)
		img.save_png("%s/%s.png" % [OUT, key])
		print("baked ", key, " from ", path.get_file())
		scene.queue_free()
		await process_frame
	quit()
