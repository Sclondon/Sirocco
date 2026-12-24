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
## The local look (the user: a market "needs to reflect the local to some degree"): the same pieces repainted per
## kind of world by the baker, kit_<skin>.png and back_<skin>.png; the desert is the plain kit.png. Loaded when a
## skin is first shown (~3.5 MB of GPU memory each).
const SKINS := ["glass", "iron"]
const DENSITY := 2 # texels per UI unit in the pictures
const SIZE := Vector2i(512, 320) # the atlas in UI units

## name: [x, y, w, h] in UI units, then [patch left, top, right, bottom], then [content left, top, right, bottom]
const PIECES := {
	"frame": [[0, 0, 160, 160], [66, 66, 66, 66], [56, 54, 56, 54]],
	"seal": [[164, 0, 128, 128], [62, 62, 62, 62], [30, 30, 30, 30]],
	"seal_on": [[296, 0, 128, 128], [62, 62, 62, 62], [30, 30, 30, 30]],
	"round": [[0, 164, 96, 96], [46, 46, 46, 46], [16, 16, 16, 16]],
	"round_main": [[100, 164, 96, 96], [46, 46, 46, 46], [16, 16, 16, 16]],
	"inset": [[428, 0, 64, 64], [26, 26, 26, 26], [28, 26, 28, 26]],
	"slot": [[428, 68, 64, 64], [26, 26, 26, 26], [20, 16, 20, 16]],
	"slot_on": [[200, 164, 64, 64], [26, 26, 26, 26], [20, 16, 20, 16]],
	"btn": [[268, 164, 64, 56], [24, 22, 24, 22], [16, 10, 16, 10]],
	"btn_main": [[336, 164, 64, 56], [24, 22, 24, 22], [16, 10, 16, 10]],
	"btn_down": [[404, 164, 64, 56], [24, 22, 24, 22], [16, 12, 16, 8]],
	"btn_off": [[0, 264, 64, 56], [24, 22, 24, 22], [16, 10, 16, 10]],
	"tab_on": [[68, 264, 64, 56], [24, 22, 24, 22], [16, 10, 16, 10]],
	"bar_back": [[136, 264, 48, 24], [10, 10, 10, 10], [4, 4, 4, 4]],
	"bar_fill": [[188, 264, 48, 24], [10, 10, 10, 10], [0, 0, 0, 0]],
	"divider": [[240, 264, 96, 16], [30, 0, 30, 0], [0, 8, 0, 8]],
}

static var _atlas := {} # skin -> Texture2D
static var _back := {}


static func path_for(skin: String, back_tile := false) -> String:
	if skin in SKINS:
		return "res://assets/ui/kit/%s_%s.png" % ["back" if back_tile else "kit", skin]
	return BACK_PATH if back_tile else PATH


## The atlas, reporting its size in UI units so regions and patch margins are in units while it samples 2x texels.
static func atlas(skin := "desert") -> Texture2D:
	if not _atlas.has(skin):
		_atlas[skin] = _units(path_for(skin))
	return _atlas[skin]


## Lets go of every skin's atlas and backdrop but `keep`'s (PortUI.free_pages, far from ports: a skin seen once was
## held for the run, ~3.4 MB of GPU memory each). Asked again, they load again.
static func forget(keep: Array) -> void:
	for d: Dictionary in [_atlas, _back]:
		for k in d.keys():
			if not keep.has(k):
				d.erase(k)


## The page backdrop: a dark tile, 128 units square.
static func back(skin := "desert") -> Texture2D:
	if not _back.has(skin):
		_back[skin] = _units(path_for(skin, true))
	return _back[skin]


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


## A 9-patch of one piece, from the skin's atlas. tint modulates it (pressed, off).
static func box(piece: String, tint := Color.WHITE, tile_x := false, skin := "desert") -> StyleBoxTexture:
	var p: Array = PIECES[piece]
	var r: Array = p[0]
	var m: Array = p[1]
	var c: Array = p[2]
	var sb := StyleBoxTexture.new()
	sb.texture = atlas(skin)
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
