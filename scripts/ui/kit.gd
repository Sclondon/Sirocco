class_name Kit
## Sirocco's one panel kit (the user, 2026-12-22, of art/concept/ui/02_guild_panels.png: "The ui concept is fine"):
## pale cracked ceramic outside, worn dark bronze inside, near-black glass with a thin amber line for content;
## ornament only at the corners (plain heavy bronze brackets: the coordinator's steer, plainer than the picture).
## Every piece is drawn by tools/bake_kit.gd into ONE atlas, assets/ui/kit/kit.png, at 2 texels per UI unit
## (crisp on a 3x phone, mipmapped for a 390-wide one), and stretched as 9-patches by Skins' themes. Nothing is cut
## from the concept picture. The table below is shared by the baker and the game: change a piece here, rebake.
##   "$G" --headless --path . -s res://tools/bake_kit.gd   then   "$G" --headless --path . --import

const PATH := "res://assets/ui/kit/kit.png"
const BACK_PATH := "res://assets/ui/kit/back.png"
const DENSITY := 2 # texels per UI unit in the pictures
const SIZE := Vector2i(512, 320) # the atlas in UI units

## name: [x, y, w, h] in UI units, then [patch left, top, right, bottom], then [content left, top, right, bottom]
const PIECES := {
	"frame": [[0, 0, 160, 160], [66, 66, 66, 66], [44, 40, 44, 40]],
	"seal": [[164, 0, 128, 128], [62, 62, 62, 62], [30, 30, 30, 30]],
	"seal_on": [[296, 0, 128, 128], [62, 62, 62, 62], [30, 30, 30, 30]],
	"round": [[0, 164, 96, 96], [46, 46, 46, 46], [16, 16, 16, 16]],
	"round_main": [[100, 164, 96, 96], [46, 46, 46, 46], [16, 16, 16, 16]],
	"inset": [[428, 0, 64, 64], [26, 26, 26, 26], [16, 16, 16, 16]],
	"slot": [[428, 68, 64, 64], [26, 26, 26, 26], [14, 12, 14, 12]],
	"slot_on": [[200, 164, 64, 64], [26, 26, 26, 26], [14, 12, 14, 12]],
	"btn": [[268, 164, 64, 56], [24, 22, 24, 22], [16, 10, 16, 10]],
	"btn_main": [[336, 164, 64, 56], [24, 22, 24, 22], [16, 10, 16, 10]],
	"btn_down": [[404, 164, 64, 56], [24, 22, 24, 22], [16, 12, 16, 8]],
	"btn_off": [[0, 264, 64, 56], [24, 22, 24, 22], [16, 10, 16, 10]],
	"tab_on": [[68, 264, 64, 56], [24, 22, 24, 22], [16, 10, 16, 10]],
	"bar_back": [[136, 264, 48, 24], [10, 10, 10, 10], [4, 4, 4, 4]],
	"bar_fill": [[188, 264, 48, 24], [10, 10, 10, 10], [0, 0, 0, 0]],
	"divider": [[240, 264, 96, 16], [30, 0, 30, 0], [0, 8, 0, 8]],
}

static var _atlas: Texture2D
static var _back: Texture2D


## The atlas, reporting its size in UI units so regions and patch margins are in units while it samples 2x texels.
static func atlas() -> Texture2D:
	if _atlas == null:
		_atlas = _units(PATH)
	return _atlas


## The page backdrop: a dark tile, 128 units square.
static func back() -> Texture2D:
	if _back == null:
		_back = _units(BACK_PATH)
	return _back


static func _units(path: String) -> Texture2D:
	var res: Resource = load(path)
	var img: Image = res if res is Image else (res as Texture2D).get_image()
	img = img.duplicate()
	if img.is_compressed():
		img.decompress()
	if not img.has_mipmaps():
		img.generate_mipmaps()
	var t := ImageTexture.create_from_image(img)
	t.set_size_override(Vector2i(img.get_width() / DENSITY, img.get_height() / DENSITY))
	return t


## A 9-patch of one piece. tint modulates it (local light, pressed, off).
static func box(piece: String, tint := Color.WHITE, tile_x := false) -> StyleBoxTexture:
	var p: Array = PIECES[piece]
	var r: Array = p[0]
	var m: Array = p[1]
	var c: Array = p[2]
	var sb := StyleBoxTexture.new()
	sb.texture = atlas()
	sb.region_rect = Rect2(r[0], r[1], r[2], r[3])
	sb.texture_margin_left = m[0]
	sb.texture_margin_top = m[1]
	sb.texture_margin_right = m[2]
	sb.texture_margin_bottom = m[3]
	sb.content_margin_left = c[0]
	sb.content_margin_top = c[1]
	sb.content_margin_right = c[2]
	sb.content_margin_bottom = c[3]
	sb.modulate_color = tint
	if tile_x:
		sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT
	return sb
