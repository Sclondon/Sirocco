extends SceneTree
## RETIRED (2026-12-23): the small and mid maps are now read from the full map's own mip levels at run time
## (Models.tier_tex); the copies it wrote are kept, unused, in assets/planets/small/ and mid/ (.gdignore'd).
## Writes the smaller planet maps from the full ones (1024x512): assets/planets/small/ (256x128) and mid/ (512x256),
## <key>_surface.png and _clouds.png, each with an .import like the full map's. Bodies draw the size that matches
## their disc on screen (Main._map_detail, Models.set_detail); the one or two you're near load the full map. Run
## after any planet bake:
##   "$G" --headless --path . -s tools/bake_small_maps.gd   then   --import
const SRC := "res://assets/planets/"
const SIZES := {"small": 256, "mid": 512} # width; height is half


func _init() -> void:
	var n := 0
	for dir: String in SIZES:
		n += _bake(SRC + dir + "/", int(SIZES[dir]))
	print("smaller maps: ", n)
	quit()


func _bake(DST: String, W: int) -> int:
	var H := W / 2
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DST))
	var n := 0
	for f in DirAccess.get_files_at(SRC):
		if not (f.ends_with("_surface.png") or f.ends_with("_clouds.png")):
			continue
		var img := Image.load_from_file(ProjectSettings.globalize_path(SRC + f))
		if img == null or img.is_empty():
			push_error("can't read " + f)
			continue
		img.resize(W, H, Image.INTERPOLATE_LANCZOS)
		img.save_png(ProjectSettings.globalize_path(DST + f))
		var imp := FileAccess.get_file_as_string(SRC + f + ".import")
		# the full map's settings (lossy or lossless, mipmaps, no 3D detection); Godot fills in the uid and paths
		var at := imp.find("[params]")
		var head := "[remap]\n\nimporter=\"texture\"\ntype=\"CompressedTexture2D\"\n\n[deps]\n\nsource_file=\"%s\"\n\n" % (DST + f)
		var fa := FileAccess.open(DST + f + ".import", FileAccess.WRITE)
		fa.store_string(head + (imp.substr(at) if at >= 0 else "[params]\n\ncompress/mode=1\ncompress/lossy_quality=0.8\nmipmaps/generate=true\ndetect_3d/compress_to=0\n"))
		fa.close()
		n += 1
	return n
