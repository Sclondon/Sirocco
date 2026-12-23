class_name Fx
extends RefCounted
## Shared effect pieces: baked textures from assets/fx/ (tools/bake_fx.gd), and two material setups copied flag for
## flag from the galaxy's (scripts/galaxy.gd), so they reuse shader programs the game already compiles:
##   card(): additive, unshaded, no depth write (the galaxy haze's setup) for plumes, bolts and rings
##   sprite(): the same plus a billboard that keeps its scale (the far system points' setup) for glows and flashes
## Colour is in the textures or the material's albedo (from Data / the constants below), never in shader maths.
## Laser shots: a white-hot bolt in the side's colour, a muzzle flash, and on impact a flash, sparks and a ring of
## shimmer on the shield of whatever was hit.

const DIR := "res://assets/fx/"
const MINE_COL := Color(0.3, 0.95, 1.0) # the player's shots (cyan)
const THEIRS_COL := Color(1.0, 0.28, 0.12) # pirate shots (red)
const MINE_SHIELD := Color(0.45, 0.8, 1.0) # shimmer on the player's ship when hit
const THEIRS_SHIELD := Color(1.0, 0.55, 0.2) # shimmer on a pirate when hit

static var _tex := {}
static var _cross: ArrayMesh
static var _card: ArrayMesh
static var _quad: QuadMesh
static var _bolt_mats := {}


static func tex(name: String) -> Texture2D:
	if not _tex.has(name):
		_tex[name] = load(DIR + name + ".png")
	return _tex[name]


## Drops the cache's hold on a texture, so it leaves GPU memory once nothing draws with it (Wonders' big maps while far).
static func forget(name: String) -> void:
	_tex.erase(name)


static func _base(t: Texture2D, c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.albedo_texture = t
	m.albedo_color = c
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	m.disable_fog = true
	return m


## Flat additive material (two-sided meshes carry both windings, so no cull change and no new program).
static func card_mat(name: String, c := Color.WHITE) -> StandardMaterial3D:
	var m := _base(tex(name), c)
	m.disable_receive_shadows = true
	m.render_priority = 1
	return m


## Additive billboard that keeps its node's scale.
static func sprite_mat(name: String, c := Color.WHITE) -> StandardMaterial3D:
	var m := _base(tex(name), c)
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true
	m.render_priority = 2
	return m


## Two crossed planes from z = 0 to z = 1 (1 wide), both windings: a plume or bolt seen from any side.
## UV: u across, v along (0 at z = 0).
static func cross_mesh() -> ArrayMesh:
	if _cross == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for plane in 2:
			var side := Vector3(1, 0, 0) if plane == 0 else Vector3(0, 1, 0)
			var a := -side * 0.5
			var b := side * 0.5
			var q := [[a, Vector2(0, 0)], [b, Vector2(1, 0)], [b + Vector3(0, 0, 1), Vector2(1, 1)], [a + Vector3(0, 0, 1), Vector2(0, 1)]]
			for tri in [[0, 1, 2], [0, 2, 3], [0, 2, 1], [0, 3, 2]]:
				for k in tri:
					st.set_uv(q[k][1])
					st.add_vertex(q[k][0])
		_cross = st.commit()
	return _cross


## A square card in the XY plane facing +Z (and -Z), 1 across, both windings.
static func card_mesh() -> ArrayMesh:
	if _card == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var q := [[Vector3(-0.5, -0.5, 0), Vector2(0, 1)], [Vector3(0.5, -0.5, 0), Vector2(1, 1)],
			[Vector3(0.5, 0.5, 0), Vector2(1, 0)], [Vector3(-0.5, 0.5, 0), Vector2(0, 0)]]
		for tri in [[0, 1, 2], [0, 2, 3], [0, 2, 1], [0, 3, 2]]:
			for k in tri:
				st.set_uv(q[k][1])
				st.add_vertex(q[k][0])
		_card = st.commit()
	return _card


static func quad() -> QuadMesh:
	if _quad == null:
		_quad = QuadMesh.new()
		_quad.size = Vector2.ONE
	return _quad


static func _mi(mesh: Mesh, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static func sprite(name: String, c: Color, size: float) -> MeshInstance3D:
	var mi := _mi(quad(), sprite_mat(name, c))
	mi.scale = Vector3.ONE * size
	return mi


## A plume or bolt along +Z from the node's place: width across, length along.
static func plume(name: String, c: Color, width: float, length: float) -> MeshInstance3D:
	var mi := _mi(cross_mesh(), card_mat(name, c))
	mi.scale = Vector3(width, width, length)
	return mi


## A sprite at pos that grows from `from` to `to` times size and fades out over life seconds, then frees itself.
static func burst(parent: Node, pos: Vector3, name: String, c: Color, size: float, life: float, from := 0.4, to := 1.0) -> MeshInstance3D:
	var s := sprite(name, c, size * from)
	parent.add_child(s)
	s.global_position = pos
	s.rotation.z = randf() * TAU
	var m := s.material_override as StandardMaterial3D
	var tw := s.create_tween()
	tw.set_parallel(true)
	tw.tween_property(s, "scale", Vector3.ONE * size * to, life).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(m, "albedo_color", Color(0, 0, 0), life).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(s.queue_free)
	return s


# ---------------------------------------------------------------- lasers

## A laser bolt: a crossed-plane streak (white core in the side's colour, baked) trailing +Z behind its head glow.
## Point it with look_at(pos + velocity): -Z is the way it flies.
static func bolt(mine: bool) -> Node3D:
	var root := Node3D.new()
	var key := "m" if mine else "t"
	if not _bolt_mats.has(key):
		_bolt_mats[key] = card_mat("bolt_mine" if mine else "bolt_theirs", Color(1.6, 1.6, 1.6))
		_bolt_mats[key + "h"] = sprite_mat("glow", (MINE_COL if mine else THEIRS_COL) * 1.4)
	var body := _mi(cross_mesh(), _bolt_mats[key])
	body.scale = Vector3(2.4, 2.4, 0.5)
	root.add_child(body)
	# the tail grows out of the gun over its first moments, so it never trails back across the ship
	root.tree_entered.connect(func() -> void:
		body.create_tween().tween_property(body, "scale:z", 13.0, 0.08), CONNECT_ONE_SHOT)
	var head := _mi(quad(), _bolt_mats[key + "h"])
	head.scale = Vector3.ONE * 4.5
	root.add_child(head)
	return root


## The flash at a gun's mouth as it fires.
static func muzzle(parent: Node, pos: Vector3, mine: bool) -> void:
	var c := MINE_COL if mine else THEIRS_COL
	burst(parent, pos, "flash", c.lerp(Color.WHITE, 0.4) * 1.6, 7.0, 0.1, 0.5, 1.0)


## A shot striking: a hot flash, a few sparks thrown back the way it came, and a ring of shimmer on the shield
## (a card facing the shot, in the colour of whoever was hit).
static func impact(parent: Node, pos: Vector3, dir: Vector3, mine: bool, hit_size := 1.0) -> void:
	var c := MINE_COL if mine else THEIRS_COL
	burst(parent, pos, "flash", c.lerp(Color.WHITE, 0.5) * 2.0, 10.0 * hit_size, 0.25, 0.3, 1.0)
	burst(parent, pos, "glow", c * 1.5, 13.0 * hit_size, 0.35, 0.5, 1.2)
	var back := -dir.normalized()
	for i in 6:
		var s := sprite("glow", c.lerp(Color.WHITE, 0.6) * 2.0, 1.4)
		parent.add_child(s)
		s.global_position = pos
		var out := (back + Vector3(randf_range(-1, 1), randf_range(-0.6, 0.6), randf_range(-1, 1)) * 0.9).normalized()
		var m := s.material_override as StandardMaterial3D
		var tw := s.create_tween()
		tw.set_parallel(true)
		tw.tween_property(s, "global_position", pos + out * randf_range(4.0, 9.0) * hit_size, 0.32).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		tw.tween_property(s, "scale", Vector3.ONE * 0.2, 0.32)
		tw.tween_property(m, "albedo_color", Color(0, 0, 0), 0.32).set_ease(Tween.EASE_IN)
		tw.chain().tween_callback(s.queue_free)
	# shield shimmer: a ring card facing the shot, spreading and fading
	var shield := THEIRS_SHIELD if mine else MINE_SHIELD
	var ring := _mi(card_mesh(), card_mat("ring", shield * 1.3))
	parent.add_child(ring)
	ring.global_position = pos - back * 0.5
	if absf(back.dot(Vector3.UP)) < 0.98:
		ring.look_at(pos + back, Vector3.UP)
	ring.scale = Vector3.ONE * 2.0 * hit_size
	var rm := ring.material_override as StandardMaterial3D
	var rt := ring.create_tween()
	rt.set_parallel(true)
	rt.tween_property(ring, "scale", Vector3.ONE * 9.0 * hit_size, 0.4).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	rt.tween_property(rm, "albedo_color", Color(0, 0, 0), 0.4)
	rt.chain().tween_callback(ring.queue_free)
