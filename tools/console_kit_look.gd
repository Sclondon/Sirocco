extends SceneTree
## A proposal still, not shipped: the flight console as it is beside the same model with its materials moved toward
## the panel kit (bronze shells and trim, ceramic inlays, amber strips; teal kept for usable keys). Only the paints'
## tint and glow change (ConsoleModel.paints()), no geometry. Writes <out>/console_kit_look.png (now | proposed).
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x844 -s res://tools/console_kit_look.gd -- --out=<dir>

const KIT_TINT := {"shell": Color(2.3, 1.7, 1.08), "trim": Color(2.1, 1.5, 0.9), "sand": Color(1.35, 1.25, 1.05),
	"plate": Color(0.85, 0.8, 0.75), "chrome": Color(1.25, 1.0, 0.7)}
const KIT_GLOW := {"teal": Color(0.55, 0.3, 0.07)} # the strips along the feet: amber, like the kit's lines

var out := "user://console_kit_look"


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _grab() -> Image:
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func _run() -> void:
	var main: Main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(40)
	main.start_run()
	main.traffic.enabled = false
	await _frames(150)
	main.undock()
	await _frames(120)
	var now := await _grab()
	var p := ConsoleModel.paints()
	for named: String in KIT_TINT:
		(p[named] as ShaderMaterial).set_shader_parameter(&"tint", KIT_TINT[named])
	for named: String in KIT_GLOW:
		(p[named] as ShaderMaterial).set_shader_parameter(&"glow", KIT_GLOW[named])
	await _frames(5)
	var kit := await _grab()
	# the bottom 40% of each, side by side
	var w := now.get_width()
	var h := int(now.get_height() * 0.4)
	var y := now.get_height() - h
	var sheet := Image.create(w * 2 + 8, h, false, now.get_format())
	sheet.fill(Color.BLACK)
	sheet.blit_rect(now, Rect2i(0, y, w, h), Vector2i(0, 0))
	sheet.blit_rect(kit, Rect2i(0, y, w, h), Vector2i(w + 8, 0))
	var path := out + "/console_kit_look.png"
	sheet.save_png(path)
	print("SHOT ", path)
	quit()
