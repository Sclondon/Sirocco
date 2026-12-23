# The goods models shown as holograms in the market (v3). The user, 2026-12-22: "the commodity models need to be
# better too, we need 3 types of spice from teh 3 spice planets as well, of different grades"; v2 read as storybook,
# and the game's look is the user's "jodorosky and villenueve dune aesthetic, a more brutalist, otherworldly vibe"
# (the surveyor and the lane satellites are the approved example). So every good is cargo of a spacefaring world:
# sealed heavy vessels in ceramic and dark metal, plain strange forms, small precise detail, gold used sparingly.
#   water  a sculpted pressure vessel, ribbed dark metal round a clear band of water
#   spice  (Ochre, the common grade) coarse orange grains heaped in a rough cast open hopper
#   rose   (Ember, the finer grade) a sealed smooth ceramic capsule, a window front and back onto magenta powder
#   azure  (Cerule, the rarest) one tiny glowing iridescent pinch held between three black blades on a black base
#   ore    a cut core sample, banded with metal, lying in a magnetic cradle
#   silk   a bolt wound on a dark machined spool
#   parts  a gyro core: a glowing heart in two crossed rings on a heavy base
#   glass  pale crystal shards held in a dark metal clamp
#   relics a monumental elongated stone head on a block plinth
#   crate  (any good without a model) a sealed ceramic cargo block
#   salt   rough pale slabs stacked on an iron pallet, strapped, a cluster of salt cubes on top
#   grain  an open ribbed ceramic vat on three legs, heaped with golden grain
#   organics a sealed ceramic growth vessel, green liquid behind its glass, pale pods and coiled tendrils, a polyp rising
#   xenon  a clear tube of the gas, lilac discharge inside, copper coils at the ends, in a heavy dark cradle
#   carmine (Karst, the Ace of spices) blood-red, near-black crystals hovering in a dark reliquary under a gold halo
#   (retired 2026-12-23, kept: parts a gyro core; medicine three ampoules of tonic; gold ingots on a plinth)
# One family: about 1 m, standing on the origin, front toward -Y in Blender (+Z in Godot: the market camera's side),
# readable from every side as it turns, 500-3,000 triangles.
# Colour: each part has its own Blender material (colour, metal, roughness, a little noise, painted pictures for the
# face and the strata); each good is unwrapped (smart project) into its own 256 px cell of ONE shared 1024 px picture,
# assets/models/goods/goods_palette.png, and its parts are BAKED into it with soft light from a studio sky (corners
# shade, metal catches a highlight, glows glow). The game's hologram shader reads that picture by its path; each glb
# carries one material and no image. The editable scene with every good and the parts' materials is
# art/goods/goods_v3.blend. v1 and v2 are retired in art/goods/retired_v1/ and retired_v2/ (build_goods_v1.py, _v2.py).
#   "C:/Program Files/Blender Foundation/Blender 4.3/blender.exe" -b --factory-startup -P tools/build_goods.py
#   ... -- --look <dir>   also renders each from six sides and close, and the sheet (new, v2, v1)
#   ... -- --only spice,rose   build and bake only these (the others' cells in the picture are kept)
# Shapes, colours and sizes are Claude's picks.
import bpy, bmesh, math, os, random, sys
import numpy as np
from mathutils import Matrix, Vector, noise

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "models", "goods")
ART = os.path.join(ROOT, "art", "goods")
PALETTE = os.path.join(OUT, "goods_palette.png")
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
LOOK = ARGS[ARGS.index("--look") + 1] if "--look" in ARGS else None
ORDER = ["water", "ochre", "amaranth", "cerule", "ore", "silk", "organics", "glass", "relics", "crate",
         "salt", "grain", "xenon", "solferine", "labor"]  # (the deck, 2026-12-23: organics, xenon and carmine took the cells of the
# retired parts, medicine and gold, kept with the palette as it was in art/goods/retired_deck_v1/; their builders stay below)
ONLY = ARGS[ARGS.index("--only") + 1].split(",") if "--only" in ARGS else ORDER
SAMPLES = int(ARGS[ARGS.index("--samples") + 1]) if "--samples" in ARGS else 96
TEX = 1024
CELLS = 4  # 4 x 4 cells of 256 px; good k sits in cell k


# ---------------------------------------------------------------- materials (Blender only: baked into the picture)
def node_mat(name, base, metal=0.0, rough=0.5, emit=None, emit_k=0.0, noise_k=0.0, noise_scale=12.0, image=None,
             proj=None, bands=None, coat=0.0):
    """A Principled material. noise_k: soft colour variation. image: a painted picture projected flat from the front
    (proj = (centre x, centre z, half width, half height)). bands: (axis, colours, scale) strata along an axis."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Metallic"].default_value = metal
    b.inputs["Roughness"].default_value = rough
    b.inputs["Coat Weight"].default_value = coat
    col_out = None
    if image is not None:
        tc = nt.nodes.new("ShaderNodeTexCoord")
        mp = nt.nodes.new("ShaderNodeMapping")
        cx, cz, hw, hh = proj
        # object x, z -> image u, v: u = (x - cx) / (2 hw) + 0.5, v = (z - cz) / (2 hh) + 0.5
        sep = nt.nodes.new("ShaderNodeSeparateXYZ")
        nt.links.new(tc.outputs["Object"], sep.inputs[0])
        comb = nt.nodes.new("ShaderNodeCombineXYZ")
        for src, dst, c, h in ((0, 0, cx, hw), (2, 1, cz, hh)):
            ma = nt.nodes.new("ShaderNodeMath")
            ma.operation = "MULTIPLY_ADD"
            nt.links.new(sep.outputs[src], ma.inputs[0])
            ma.inputs[1].default_value = 1.0 / (2 * h)
            ma.inputs[2].default_value = 0.5 - c / (2 * h)
            nt.links.new(ma.outputs[0], comb.inputs[dst])
        ti = nt.nodes.new("ShaderNodeTexImage")
        ti.image = image
        ti.extension = "EXTEND"
        nt.links.new(comb.outputs[0], ti.inputs["Vector"])
        col_out = ti.outputs["Color"]
    elif bands is not None:
        axis, cols, scale = bands[:3]
        wob = bands[3] if len(bands) > 3 else 1.0  # how far the noise bends the bands (in bands)
        tc = nt.nodes.new("ShaderNodeTexCoord")
        sep = nt.nodes.new("ShaderNodeSeparateXYZ")
        nt.links.new(tc.outputs["Object"], sep.inputs[0])
        nz = nt.nodes.new("ShaderNodeTexNoise")
        nz.inputs["Scale"].default_value = 3.0
        nzk = nt.nodes.new("ShaderNodeMath")
        nzk.operation = "MULTIPLY"
        nt.links.new(nz.outputs["Fac"], nzk.inputs[0])
        nzk.inputs[1].default_value = wob
        add = nt.nodes.new("ShaderNodeMath")
        add.operation = "MULTIPLY_ADD"
        nt.links.new(sep.outputs["XYZ".index(axis)], add.inputs[0])
        add.inputs[1].default_value = scale
        nt.links.new(nzk.outputs[0], add.inputs[2])
        fr = nt.nodes.new("ShaderNodeMath")
        fr.operation = "FRACT"
        nt.links.new(add.outputs[0], fr.inputs[0])
        ramp = nt.nodes.new("ShaderNodeValToRGB")
        ramp.color_ramp.interpolation = "CONSTANT"
        els = ramp.color_ramp.elements
        els[0].color = (*cols[0], 1)
        els[1].position = 0.999
        els[1].color = (*cols[0], 1)
        for k, c in enumerate(cols[1:], 1):
            e = els.new(k / len(cols))
            e.color = (*c, 1)
        nt.links.new(fr.outputs[0], ramp.inputs[0])
        col_out = ramp.outputs[0]
    else:
        if noise_k > 0:
            nz = nt.nodes.new("ShaderNodeTexNoise")
            nz.inputs["Scale"].default_value = noise_scale
            nz.inputs["Detail"].default_value = 6.0
            mix = nt.nodes.new("ShaderNodeMix")
            mix.data_type = "RGBA"
            mix.blend_type = "MULTIPLY"
            mix.inputs["Factor"].default_value = 1.0
            mix.inputs["A"].default_value = (*base, 1)
            ramp = nt.nodes.new("ShaderNodeValToRGB")
            ramp.color_ramp.elements[0].color = (1 - noise_k, 1 - noise_k, 1 - noise_k, 1)
            ramp.color_ramp.elements[1].color = (1 + noise_k * 0.3, 1 + noise_k * 0.3, 1 + noise_k * 0.3, 1)
            nt.links.new(nz.outputs["Fac"], ramp.inputs[0])
            nt.links.new(ramp.outputs[0], mix.inputs["B"])
            col_out = mix.outputs["Result"]
        else:
            b.inputs["Base Color"].default_value = (*base, 1)
    if col_out is not None:
        nt.links.new(col_out, b.inputs["Base Color"])
    if emit is not None:
        b.inputs["Emission Color"].default_value = (*emit, 1)
        b.inputs["Emission Strength"].default_value = emit_k
    return m


def grain_mat(name, cols, scale=34.0):
    """Coarse grains: a Voronoi of cells, each a colour picked from cols, darker at the cell edges."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Roughness"].default_value = 0.85
    vo = nt.nodes.new("ShaderNodeTexVoronoi")
    vo.inputs["Scale"].default_value = scale
    vo2 = nt.nodes.new("ShaderNodeTexVoronoi")
    vo2.feature = "DISTANCE_TO_EDGE"
    vo2.inputs["Scale"].default_value = scale
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.interpolation = "CONSTANT"
    els = ramp.color_ramp.elements
    els[0].color = (*cols[0], 1)
    els[1].position = 0.999
    els[1].color = (*cols[0], 1)
    for k, c in enumerate(cols[1:], 1):
        e = els.new(k / len(cols))
        e.color = (*c, 1)
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(vo.outputs["Color"], sep.inputs[0])
    nt.links.new(sep.outputs[0], ramp.inputs[0])
    edge = nt.nodes.new("ShaderNodeMapRange")
    edge.inputs["From Min"].default_value = 0.0
    edge.inputs["From Max"].default_value = 0.12
    edge.inputs["To Min"].default_value = 0.35
    edge.inputs["To Max"].default_value = 1.0
    nt.links.new(vo2.outputs["Distance"], edge.inputs["Value"])
    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.blend_type = "MULTIPLY"
    mix.inputs["Factor"].default_value = 1.0
    nt.links.new(ramp.outputs[0], mix.inputs["A"])
    nt.links.new(edge.outputs[0], mix.inputs["B"])
    nt.links.new(mix.outputs["Result"], b.inputs["Base Color"])
    return m


def irid_mat(name, strength=4.0):
    """Iridescent glow: the hue turns with the surface's facing and a little noise."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    nz = nt.nodes.new("ShaderNodeTexNoise")
    nz.inputs["Scale"].default_value = 8.0
    dot = nt.nodes.new("ShaderNodeVectorMath")
    dot.operation = "DOT_PRODUCT"
    dot.inputs[1].default_value = (0.4, -0.7, 0.6)
    nt.links.new(geo.outputs["Normal"], dot.inputs[0])
    add = nt.nodes.new("ShaderNodeMath")
    add.operation = "MULTIPLY_ADD"
    nt.links.new(dot.outputs["Value"], add.inputs[0])
    add.inputs[1].default_value = 0.6
    nt.links.new(nz.outputs["Fac"], add.inputs[2])
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    els = ramp.color_ramp.elements
    els[0].color = (0.02, 0.12, 1.0, 1)
    els[1].color = (0.3, 0.03, 0.95, 1)
    e = els.new(0.35)
    e.color = (0.0, 0.62, 0.75, 1)
    e = els.new(0.7)
    e.color = (0.05, 0.3, 1.0, 1)
    nt.links.new(add.outputs[0], ramp.inputs[0])
    nt.links.new(ramp.outputs[0], b.inputs["Base Color"])
    nt.links.new(ramp.outputs[0], b.inputs["Emission Color"])
    b.inputs["Emission Strength"].default_value = strength
    return m


def face_image():
    """The relic's face, painted: deep-set long eyes, a ridge of brow, a long closed mouth, a seam down the brow, a
    few cracks, a thin gold line under the eyes. Pale stone; u across, v up."""
    S = 256
    yy, xx = np.mgrid[0:S, 0:S].astype(np.float32)
    x = (xx + 0.5) / S * 2 - 1
    y = 1 - (yy + 0.5) / S * 2
    rng = np.random.default_rng(2)
    g = rng.random((S, S)).astype(np.float32)
    col = np.ones((S, S, 3), np.float32) * np.array([0.66, 0.62, 0.55], np.float32)
    col *= (0.94 + 0.06 * g)[..., None]
    for sx in (-1, 1):
        ex, ey = (x - sx * 0.34) / 0.25, (y - 0.12) / 0.045
        e = ex * ex + ey * ey
        col = np.where((e < 1.0)[..., None], np.array([0.03, 0.025, 0.025]), col)
        sh = (e >= 1.0) & (e < 3.2) & (y > 0.12)
        col = np.where(sh[..., None], col * 0.62, col)
        gl = (np.abs(y - 0.03) < 0.012) & (np.abs(x - sx * 0.34) < 0.2)
        col = np.where(gl[..., None], np.array([0.85, 0.62, 0.25]), col)
    brow = (np.abs(y - 0.24) < 0.03) & (np.abs(x) < 0.7)
    col = np.where(brow[..., None], col * 1.12, col)
    nose = (np.abs(x) < 0.05) & (y < 0.1) & (y > -0.38)
    col = np.where(nose[..., None], col * 1.08, col)
    nose_sh = (np.abs(x - 0.07) < 0.025) & (y < 0.05) & (y > -0.38)
    col = np.where(nose_sh[..., None], col * 0.7, col)
    mouth = (np.abs(y + 0.55) < 0.014) & (np.abs(x) < 0.26)
    col = np.where(mouth[..., None], np.array([0.06, 0.05, 0.05]), col)
    seam = (np.abs(x) < 0.008) & (y > 0.3)
    col = np.where(seam[..., None], col * 0.5, col)
    crk = (np.abs(x - 0.5 + 0.3 * y + 0.04 * np.sin(y * 25)) < 0.008) & (y < 0.0) & (y > -0.8)
    col = np.where(crk[..., None], col * 0.45, col)
    im = bpy.data.images.new("relic_face", S, S, alpha=False)
    rgba = np.ones((S, S, 4), np.float32)
    rgba[..., :3] = col[::-1]  # byte image in sRGB: pixels are sRGB values
    im.pixels.foreach_set(rgba.ravel())
    im.pack()
    return im


MATS = {}


def make_mats():
    MATS.clear()
    MATS["ceramic"] = node_mat("ceramic", (0.66, 0.6, 0.5), rough=0.45, noise_k=0.05, coat=0.2)
    MATS["ceramic_d"] = node_mat("ceramic_d", (0.4, 0.36, 0.3), rough=0.55, noise_k=0.06)
    MATS["iron"] = node_mat("iron", (0.3, 0.3, 0.31), metal=0.85, rough=0.32, noise_k=0.1, noise_scale=30)
    MATS["steel"] = node_mat("steel", (0.62, 0.63, 0.65), metal=1.0, rough=0.22)
    MATS["gold"] = node_mat("gold", (0.92, 0.7, 0.32), metal=1.0, rough=0.22)
    MATS["cast"] = node_mat("cast", (0.34, 0.32, 0.3), metal=0.4, rough=0.75, noise_k=0.25, noise_scale=18)
    MATS["obsidian"] = node_mat("obsidian", (0.1, 0.1, 0.11), rough=0.12, coat=0.6)
    MATS["grain_o"] = grain_mat("grain_o", [(0.6, 0.1, 0.01), (0.45, 0.06, 0.005), (0.75, 0.17, 0.02), (0.32, 0.04, 0.004),
                                            (0.68, 0.13, 0.012)])  # linear: a burnt orange like Ochre
    MATS["powder_m"] = node_mat("powder_m", (0.55, 0.004, 0.22), rough=0.25, emit=(0.5, 0.003, 0.2), emit_k=0.35,
                                noise_k=0.1, noise_scale=40)
    MATS["irid"] = irid_mat("irid", 0.3)
    MATS["strata"] = node_mat("strata", (0.5, 0.5, 0.5), rough=0.4, metal=0.3,
                              bands=("X", [(0.7, 0.62, 0.52), (0.82, 0.48, 0.24), (0.55, 0.52, 0.5), (0.86, 0.86, 0.88),
                                           (0.62, 0.36, 0.22), (0.78, 0.72, 0.6)], 3.2))
    MATS["water"] = node_mat("water", (0.25, 0.6, 1.0), rough=0.05, emit=(0.2, 0.5, 0.9), emit_k=0.5, coat=1.0)
    MATS["water_top"] = node_mat("water_top", (0.75, 0.9, 1.0), rough=0.05, emit=(0.6, 0.85, 1.0), emit_k=0.4)
    MATS["silk"] = node_mat("silk", (0.82, 0.18, 0.52), rough=0.3, bands=("X", [(0.82, 0.2, 0.52), (0.9, 0.32, 0.62),
                                                                                  (0.74, 0.15, 0.47), (0.86, 0.26, 0.57)], 60.0, 0.12))
    MATS["glow_a"] = node_mat("glow_a", (1.0, 0.6, 0.2), emit=(1.0, 0.55, 0.15), emit_k=6.0)
    MATS["glow_t"] = node_mat("glow_t", (0.4, 1.0, 0.95), emit=(0.35, 1.0, 0.9), emit_k=5.0)
    MATS["crystal"] = node_mat("crystal", (0.62, 0.92, 0.9), rough=0.08, emit=(0.3, 0.8, 0.78), emit_k=0.8, coat=1.0)
    MATS["stone"] = node_mat("stone", (0.6, 0.56, 0.5), rough=0.8, noise_k=0.12, noise_scale=9)
    MATS["face"] = node_mat("face", (0.6, 0.56, 0.5), rough=0.8, image=face_image(), proj=(0.0, 0.92, 0.27, 0.5))
    MATS["salt"] = node_mat("salt", (0.86, 0.78, 0.78), rough=0.75, noise_k=0.12, noise_scale=16)
    MATS["salt_c"] = node_mat("salt_c", (0.95, 0.8, 0.84), rough=0.15, coat=0.8, emit=(0.6, 0.45, 0.5), emit_k=0.15)
    MATS["grain_g"] = grain_mat("grain_g", [(0.62, 0.42, 0.1), (0.5, 0.32, 0.06), (0.74, 0.54, 0.16), (0.42, 0.27, 0.05),
                                            (0.68, 0.48, 0.12)], scale=48.0)
    MATS["tonic"] = node_mat("tonic", (0.2, 0.9, 0.5), rough=0.05, emit=(0.15, 0.95, 0.45), emit_k=1.4, coat=1.0)
    deck_mats()


# ---------------------------------------------------------------- geometry
_mi = {}  # material key -> slot of the good being built


def new_bm():
    return bmesh.new()


def tag(faces, key):
    if key not in _mi:
        _mi[key] = len(_mi)
    for f in faces:
        f.material_index = _mi[key]


def signed_volume(faces):
    v = 0.0
    for f in faces:
        vs = [x.co for x in f.verts]
        for i in range(1, len(vs) - 1):
            v += vs[0].dot(vs[i].cross(vs[i + 1])) / 6.0
    return v


def outward(bm, faces):
    if signed_volume(faces) < 0:
        bmesh.ops.reverse_faces(bm, faces=faces)


def revolve(bm, prof, seg, mat=Matrix.Identity(4), phase=0.0, closed=False, jitter=0.0, seed=0):
    """A solid of revolution about local Z: prof [(r, z, material)], the material for the band from this point to
    the next. jitter: a rough, cast wobble of the radius."""
    rnd = random.Random(seed)
    rings = []
    for r, z, _ in prof:
        if r < 1e-7:
            rings.append([bm.verts.new(mat @ Vector((0, 0, z)))])
        else:
            ring = []
            for i in range(seg):
                a = phase + 2 * math.pi * i / seg
                rr = r * (1 + jitter * (noise.noise(Vector((math.cos(a) * 2.3, math.sin(a) * 2.3, z * 5 + seed))) +
                                        0.4 * (rnd.random() - 0.5)))
                ring.append(bm.verts.new(mat @ Vector((rr * math.cos(a), rr * math.sin(a), z))))
            rings.append(ring)
    faces = []
    n = len(prof) if closed else len(prof) - 1
    for j in range(n):
        a, b = rings[j], rings[(j + 1) % len(prof)]
        fs = []
        for i in range(seg):
            i2 = (i + 1) % seg
            if len(a) == 1 and len(b) == 1:
                continue
            if len(a) == 1:
                fs.append(bm.faces.new((a[0], b[i2], b[i])))
            elif len(b) == 1:
                fs.append(bm.faces.new((a[i], a[i2], b[0])))
            else:
                fs.append(bm.faces.new((a[i], a[i2], b[i2], b[i])))
        tag(fs, prof[j][2])
        faces += fs
    outward(bm, faces)
    return faces


def aim(p0, d):
    d = Vector(d).normalized()
    return Matrix.Translation(Vector(p0)) @ d.to_track_quat("Z", "Y").to_matrix().to_4x4()


def rod(bm, p0, p1, r0, r1, seg, key):
    p0, p1 = Vector(p0), Vector(p1)
    return revolve(bm, [(0, 0, key), (r0, 0, key), (r1, (p1 - p0).length, key), (0, (p1 - p0).length, key)], seg,
                   aim(p0, p1 - p0))


def torus(bm, R, r, seg, cs, key, mat=Matrix.Identity(4), arc=1.0, squash=1.0, phase=0.0):
    full = arc >= 0.999
    n = seg if full else seg + 1
    rings = []
    for i in range(n):
        a = phase + 2 * math.pi * arc * i / seg
        c = Vector((math.cos(a), math.sin(a), 0))
        rings.append([bm.verts.new(mat @ (c * (R + r * math.cos(2 * math.pi * k / cs + math.pi / cs)) +
                                          Vector((0, 0, r * squash * math.sin(2 * math.pi * k / cs + math.pi / cs)))))
                      for k in range(cs)])
    fs = []
    for i in range(n if full else n - 1):
        A, B = rings[i], rings[(i + 1) % n]
        for k in range(cs):
            k2 = (k + 1) % cs
            fs.append(bm.faces.new((A[k], A[k2], B[k2], B[k])))
    if not full:
        fs.append(bm.faces.new(list(reversed(rings[0]))))
        fs.append(bm.faces.new(rings[-1]))
    tag(fs, key)
    outward(bm, fs)
    return fs


def box(bm, centre, size, key, mat=Matrix.Identity(4), taper=1.0):
    """A closed box (taper < 1 narrows its top)."""
    cx, cy, cz = centre
    sx, sy, sz = (s / 2 for s in size)
    vs = []
    for z, k in ((-sz, 1.0), (sz, taper)):
        for x, y in ((-sx, -sy), (sx, -sy), (sx, sy), (-sx, sy)):
            vs.append(bm.verts.new(mat @ Vector((cx + x * k, cy + y * k, cz + z))))
    idx = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
    fs = [bm.faces.new([vs[i] for i in q]) for q in idx]
    tag(fs, key)
    outward(bm, fs)
    return fs


def extrude(bm, poly, y0, y1, key, mat=Matrix.Identity(4)):
    """A closed prism from a polygon in local (x, z), along local Y from y0 to y1."""
    a = [bm.verts.new(mat @ Vector((x, y0, z))) for x, z in poly]
    b = [bm.verts.new(mat @ Vector((x, y1, z))) for x, z in poly]
    caps = [bm.faces.new(list(reversed(a))), bm.faces.new(b)]
    n = len(poly)
    sides = [bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i])) for i in range(n)]
    res = bmesh.ops.triangulate(bm, faces=caps, quad_method="BEAUTY", ngon_method="EAR_CLIP")
    fs = list(res["faces"]) + sides
    tag(fs, key)
    outward(bm, fs)
    return fs


def heightfield(bm, x0, x1, y0, y1, nx, ny, base, height, key, seed, rough=0.04):
    """A closed lumpy slab: a top surface of heights over a rectangle, sides down to `base`."""
    rnd = random.Random(seed)
    top, bot = [], []
    for j in range(ny + 1):
        rt, rb = [], []
        for i in range(nx + 1):
            x = x0 + (x1 - x0) * i / nx
            y = y0 + (y1 - y0) * j / ny
            h = height(x, y) + rough * (noise.noise(Vector((x * 9, y * 9, seed))) + 0.6 * (rnd.random() - 0.5))
            rt.append(bm.verts.new((x, y, h)))
            rb.append(bm.verts.new((x, y, base)))
        top.append(rt)
        bot.append(rb)
    fs = []
    for j in range(ny):
        for i in range(nx):
            fs.append(bm.faces.new((top[j][i], top[j][i + 1], top[j + 1][i + 1], top[j + 1][i])))
            fs.append(bm.faces.new((bot[j][i], bot[j + 1][i], bot[j + 1][i + 1], bot[j][i + 1])))
    ring_t = [top[0][i] for i in range(nx + 1)] + [top[j][nx] for j in range(1, ny + 1)] + \
             [top[ny][i] for i in range(nx - 1, -1, -1)] + [top[j][0] for j in range(ny - 1, 0, -1)]
    ring_b = [bot[0][i] for i in range(nx + 1)] + [bot[j][nx] for j in range(1, ny + 1)] + \
             [bot[ny][i] for i in range(nx - 1, -1, -1)] + [bot[j][0] for j in range(ny - 1, 0, -1)]
    for k in range(len(ring_t)):
        k2 = (k + 1) % len(ring_t)
        fs.append(bm.faces.new((ring_b[k], ring_b[k2], ring_t[k2], ring_t[k])))
    tag(fs, key)
    outward(bm, fs)
    return fs


# ---------------------------------------------------------------- the goods
def spice():
    """The common grade: coarse orange grains heaped in a rough cast open hopper on short feet, lifting lugs at the
    ends, a small amber tally lamp."""
    bm = new_bm()
    sq = Matrix.Diagonal((1.0, 0.64, 1.0, 1.0))
    q = math.pi / 4
    k = 1 / math.cos(q)  # a seg-4 turn: radius to the corner, so the flat sides sit at r
    revolve(bm, [(0, 0.1, "cast"), (0.34 * k, 0.1, "cast"), (0.46 * k, 0.36, "cast"), (0.49 * k, 0.38, "cast"),
                 (0.49 * k, 0.42, "cast"), (0.43 * k, 0.42, "cast"), (0.32 * k, 0.17, "cast"), (0, 0.17, "cast")],
            4, sq, phase=q, jitter=0.015, seed=3)
    for x in (-0.3, 0.3):
        for y in (-0.15, 0.15):
            box(bm, (x, y, 0.05), (0.12, 0.1, 0.1), "iron")
    for sx in (-1, 1):  # lugs
        box(bm, (sx * 0.53, 0, 0.34), (0.09, 0.22, 0.08), "iron")
        torus(bm, 0.06, 0.018, 10, 4, "steel", Matrix.Translation((sx * 0.58, 0, 0.38)) @
              Matrix.Rotation(math.pi / 2, 4, "Y"))
    box(bm, (0.2, -0.315 * 0.98, 0.27), (0.14, 0.02, 0.05), "iron")
    box(bm, (0.2, -0.325 * 0.98, 0.27), (0.04, 0.01, 0.02), "glow_a")

    def h(x, y):
        rx, ry = x / 0.41, y / 0.255
        d = min(1.0, rx * rx + ry * ry)
        return 0.4 + 0.22 * (1 - d) ** 1.3

    heightfield(bm, -0.41, 0.41, -0.255, 0.255, 18, 12, 0.37, h, "grain_o", 4, rough=0.025)
    return bm


def rose():
    """The finer grade: a sealed smooth ceramic capsule with dark metal collars, a valve, and a window band all round onto
    the fine deep magenta powder."""
    bm = new_bm()
    prof = [(0, 0.0, "iron"), (0.27, 0.0, "iron"), (0.28, 0.04, "iron"), (0.25, 0.1, "iron"), (0.25, 0.14, "ceramic")]
    for k in range(1, 10):
        t = k / 9
        prof.append((0.25 * (1 - 0.06 * t), 0.14 + 0.64 * t, "ceramic"))
    for k in range(1, 7):
        a = math.pi / 2 * k / 6
        prof.append((0.235 * math.cos(a), 0.78 + 0.2 * math.sin(a), "ceramic"))
    prof[-1] = (0, 0.98, "ceramic")
    revolve(bm, prof, 28)
    for z in (0.2, 0.74):  # dark collars
        revolve(bm, [(0, z - 0.03, "iron"), (0.262, z - 0.03, "iron"), (0.262, z + 0.03, "iron"), (0, z + 0.03, "iron")], 28)
    revolve(bm, [(0, 0.95, "iron"), (0.06, 0.95, "iron"), (0.06, 1.04, "steel"), (0.035, 1.06, "steel"),
                 (0, 1.06, "steel")], 10)
    # the window: a band of glass onto the deep magenta powder all the way round, in four panes between dark mullions
    # and frame rings, so it shows from every side as the vessel turns
    revolve(bm, [(0, 0.28, "powder_m"), (0.252, 0.28, "powder_m"), (0.25, 0.66, "powder_m"), (0, 0.66, "powder_m")], 28)
    for z in (0.28, 0.66):
        revolve(bm, [(0, z - 0.018, "iron"), (0.264, z - 0.018, "iron"), (0.264, z + 0.018, "iron"), (0, z + 0.018, "iron")], 28)
    for j in range(4):
        a = j * math.pi / 2 + math.pi / 4
        box(bm, (0, 0, 0.47), (0.03, 0.03, 0.4), "iron", Matrix.Rotation(a, 4, "Z") @ Matrix.Translation((0.252, 0, 0)))
    return bm


def azure():
    """The rarest: a glowing iridescent pinch (blue running to teal and violet) held by fine pins between three steel
    blades on a dark stepped base, one thin gold line. Its blue light is baked onto the blades (LIGHTS)."""
    bm = new_bm()
    q = math.pi / 4
    k = 1 / math.cos(q)
    revolve(bm, [(0, 0.0, "obsidian"), (0.3 * k, 0.0, "obsidian"), (0.3 * k, 0.08, "obsidian"), (0.24 * k, 0.1, "obsidian"),
                 (0.24 * k, 0.11, "gold"), (0.23 * k, 0.12, "obsidian"), (0.18 * k, 0.22, "obsidian"), (0, 0.22, "obsidian")],
            4, phase=q)
    zc = 0.6
    for j in range(3):
        a = math.pi / 2 + j * 2 * math.pi / 3
        rot = Matrix.Rotation(a, 4, "Z")
        # a tall thin blade, leaning in a little at the top, standing clear of the pinch
        poly = [(0.15, 0.2), (0.26, 0.2), (0.24, zc), (0.12, 1.02), (0.19, zc)]
        extrude(bm, poly, -0.022, 0.022, "steel", rot)
        # a fine pin from the blade to the pinch
        p0 = rot @ Vector((0.195, 0, zc))
        rod(bm, p0, Vector((0, 0, zc)) + (p0 - Vector((0, 0, zc))) * 0.55, 0.008, 0.005, 5, "gold")
    revolve(bm, [(0, zc - 0.15, "irid"), (0.1, zc - 0.125, "irid"), (0.16, zc - 0.05, "irid"), (0.15, zc + 0.04, "irid"),
                 (0.1, zc + 0.11, "irid"), (0, zc + 0.15, "irid")], 18, jitter=0.1, seed=8)
    return bm


# baked-in light from glowing parts: good -> [(place, colour, watts, radius)]
LIGHTS = {"azure": [((0.2 * math.cos(math.pi / 2 + (j + 0.5) * 2 * math.pi / 3), 0.2 * math.sin(math.pi / 2 + (j + 0.5) * 2 * math.pi / 3),
                     0.6 + dz), (0.15, 0.45, 1.0), 2.0, 0.02) for j in range(3) for dz in (-0.12, 0.12)]}  # between the blades, above and below the pinch, so they light the
# blades' broad faces (inside the pinch they would be shadowed by it)


def ore():
    """A cut core sample, banded with metal, lying in a magnetic cradle: a heavy base, two saddles with coil blocks,
    teal field lamps."""
    bm = new_bm()
    box(bm, (0, 0, 0.07), (0.9, 0.42, 0.14), "iron", taper=0.94)
    box(bm, (0, 0, 0.16), (0.7, 0.3, 0.05), "steel")
    R, L, zc = 0.19, 1.0, 0.42
    revolve(bm, [(0, -L / 2, "strata"), (R * 0.96, -L / 2, "strata"), (R, -L / 2 + 0.02, "strata"),
                 (R, L / 2 - 0.02, "strata"), (R * 0.96, L / 2, "strata"), (0, L / 2, "strata")], 20,
            Matrix.Translation((0, 0, zc)) @ Matrix.Rotation(math.pi / 2, 4, "Y"))
    for x in (-0.26, 0.26):  # saddles: a half ring under the core and its coil block
        m = Matrix.Translation((x, 0, zc)) @ Matrix.Rotation(math.pi / 2, 4, "Y")
        torus(bm, R + 0.04, 0.035, 14, 6, "iron", m @ Matrix.Rotation(math.pi / 2, 4, "Z"), arc=0.5, squash=1.3,
              phase=math.pi)
        box(bm, (x, 0, 0.2), (0.1, 0.32, 0.08), "iron")
        box(bm, (x, -0.165, 0.2), (0.05, 0.012, 0.03), "glow_t")
        box(bm, (x, 0.165, 0.2), (0.05, 0.012, 0.03), "glow_t")
    for x in (-0.44, 0.44):  # steel sleeve rings at the cut ends
        revolve(bm, [(0, -0.018, "steel"), (R + 0.012, -0.018, "steel"), (R + 0.012, 0.018, "steel"), (0, 0.018, "steel")],
                20, Matrix.Translation((x, 0, zc)) @ Matrix.Rotation(math.pi / 2, 4, "Y"))
    return bm


def water():
    """A sculpted pressure vessel: a ceramic dome and foot, a clear band of water, dark metal ribs over it, a valve."""
    bm = new_bm()
    revolve(bm, [(0, 0.0, "iron"), (0.3, 0.0, "iron"), (0.32, 0.05, "iron"), (0.26, 0.1, "ceramic"),
                 (0.34, 0.2, "ceramic"), (0.36, 0.26, "ceramic"), (0, 0.26, "ceramic")], 28)
    revolve(bm, [(0, 0.25, "water"), (0.345, 0.25, "water"), (0.355, 0.5, "water"), (0.345, 0.62, "water_top"),
                 (0.33, 0.72, "water_top"), (0, 0.72, "water_top")], 28)
    prof = [(0, 0.7, "ceramic"), (0.34, 0.7, "ceramic")]
    for k in range(1, 7):
        a = math.pi / 2 * k / 6
        prof.append((0.34 * math.cos(a) ** 0.8, 0.7 + 0.24 * math.sin(a), "ceramic"))
    prof[-1] = (0, 0.94, "ceramic")
    revolve(bm, prof, 28)
    for j in range(6):  # ribs over the clear band
        a = j * math.pi / 3 + math.pi / 6
        c, s = math.cos(a), math.sin(a)
        box(bm, (0, 0, 0.48), (0.05, 0.05, 0.52), "iron", Matrix.Translation((0.365 * c, 0.365 * s, 0)) @
            Matrix.Rotation(a, 4, "Z"))
    revolve(bm, [(0, 0.26, "iron"), (0.375, 0.26, "iron"), (0.375, 0.3, "iron"), (0, 0.3, "iron")], 28)
    revolve(bm, [(0, 0.68, "iron"), (0.37, 0.68, "iron"), (0.37, 0.72, "iron"), (0, 0.72, "iron")], 28)
    revolve(bm, [(0, 0.92, "iron"), (0.07, 0.92, "iron"), (0.07, 1.02, "steel"), (0.03, 1.04, "steel"), (0, 1.04, "steel")], 10)
    torus(bm, 0.09, 0.015, 14, 5, "steel", Matrix.Translation((0, 0, 1.0)))
    box(bm, (0.0, -0.36, 0.16), (0.07, 0.03, 0.03), "glow_t")
    return bm


def silk():
    """A bolt of silk wound on a dark machined spool: big flanged discs, a shaft, a cradle base."""
    bm = new_bm()
    zc, R = 0.44, 0.27
    m = Matrix.Translation((0, 0, zc)) @ Matrix.Rotation(math.pi / 2, 4, "Y")
    revolve(bm, [(0, -0.3, "silk"), (R, -0.3, "silk"), (R + 0.01, -0.15, "silk"), (R + 0.01, 0.15, "silk"),
                 (R, 0.3, "silk"), (0, 0.3, "silk")], 28, m)
    for sx in (-1, 1):
        mm = Matrix.Translation((sx * 0.33, 0, zc)) @ Matrix.Rotation(math.pi / 2, 4, "Y")
        revolve(bm, [(0, -0.03, "iron"), (0.42, -0.03, "iron"), (0.43, -0.015, "steel"), (0.43, 0.015, "steel"),
                     (0.42, 0.03, "iron"), (0.08, 0.04, "iron"), (0.06, 0.09, "steel"), (0, 0.09, "steel")]
                if sx > 0 else
                [(0, 0.03, "iron"), (0.42, 0.03, "iron"), (0.43, 0.015, "steel"), (0.43, -0.015, "steel"),
                 (0.42, -0.03, "iron"), (0.08, -0.04, "iron"), (0.06, -0.09, "steel"), (0, -0.09, "steel")], 32, mm)
    box(bm, (0, 0, 0.02), (0.82, 0.36, 0.04), "iron")
    for sx in (-1, 1):
        box(bm, (sx * 0.33, 0, 0.04), (0.08, 0.3, 0.04), "iron")
    return bm


def parts():
    """A gyro core: a glowing heart held in two crossed rings on a heavy base, coil blocks round the rings."""
    bm = new_bm()
    q = math.pi / 4
    k = 1 / math.cos(q)
    revolve(bm, [(0, 0.0, "iron"), (0.32 * k, 0.0, "iron"), (0.32 * k, 0.08, "iron"), (0.24 * k, 0.14, "iron"),
                 (0, 0.14, "iron")], 4, phase=q)
    revolve(bm, [(0, 0.12, "steel"), (0.1, 0.12, "steel"), (0.06, 0.2, "steel"), (0, 0.2, "steel")], 12)
    zc = 0.56
    for j, rot in enumerate((Matrix.Rotation(math.pi / 2, 4, "X"),
                             Matrix.Rotation(math.pi / 2, 4, "X") @ Matrix.Rotation(math.pi / 2, 4, "Y"))):
        m = Matrix.Translation((0, 0, zc)) @ rot
        torus(bm, 0.34, 0.035, 36, 6, "iron", m)
        for c in range(8):
            a = 2 * math.pi * c / 8 + (math.pi / 8 if j else 0)
            box(bm, (0, 0, 0), (0.1, 0.1, 0.085), "steel", m @ Matrix.Rotation(a, 4, "Z") @
                Matrix.Translation((0.34, 0, 0)))
    rod(bm, (0, 0, 0.18), (0, 0, zc - 0.34), 0.03, 0.03, 8, "steel")
    revolve(bm, [(0, zc - 0.12, "glow_a"), (0.08, zc - 0.1, "glow_a"), (0.12, zc, "glow_a"), (0.08, zc + 0.1, "glow_a"),
                 (0, zc + 0.12, "glow_a")], 14)
    for a in range(3):
        aa = a * 2 * math.pi / 3
        d = Vector((math.cos(aa), math.sin(aa), 0.3)).normalized()
        rod(bm, Vector((0, 0, zc)) + d * 0.1, Vector((0, 0, zc)) + d * 0.3, 0.012, 0.012, 5, "steel")
    return bm


def glass():
    """Cut glass: three tall hexagonal prisms of pale glass, their tops cut on a slant, standing in a dark metal rack
    with a clamp band round them."""
    bm = new_bm()
    box(bm, (0, 0, 0.06), (0.62, 0.4, 0.12), "iron", taper=0.92)
    box(bm, (0, 0, 0.135), (0.5, 0.3, 0.03), "steel")
    for (x, y, h, r, cut) in ((-0.15, 0.02, 0.78, 0.085, 0.12), (0.0, -0.03, 1.0, 0.095, 0.16),
                              (0.15, 0.03, 0.66, 0.08, 0.1)):
        prof = [(0, 0.15, "crystal"), (r, 0.15, "crystal"), (r, 0.15 + h, "crystal"), (0, 0.15 + h + 0.001, "crystal")]
        fs = revolve(bm, prof, 6, Matrix.Translation((x, y, 0)), phase=0.0)
        # the slanted cut: lean the top ring down toward +x
        top = {v for f in fs for v in f.verts if v.co.z > 0.15 + h - 1e-4}
        for v in top:
            v.co.z -= cut * (v.co.x - x) / r * 0.5 + cut * 0.5
        for z in (0.2, 0.28):  # metal sockets
            revolve(bm, [(0, z - 0.02, "iron"), (r + 0.018, z - 0.02, "iron"), (r + 0.018, z + 0.02, "iron"),
                         (0, z + 0.02, "iron")], 6, Matrix.Translation((x, y, 0)))
    box(bm, (0, 0, 0.5), (0.48, 0.26, 0.05), "iron")  # clamp band
    for sx in (-1, 1):
        box(bm, (sx * 0.27, 0, 0.32), (0.04, 0.06, 0.4), "iron")
        box(bm, (sx * 0.27, -0.035, 0.5), (0.03, 0.012, 0.03), "glow_t")
    return bm


def relics():
    """A monumental elongated stone head on a block plinth: a tall skull, long deep-set eyes, a seam down the brow."""
    bm = new_bm()
    q = math.pi / 4
    k = 1 / math.cos(q)
    revolve(bm, [(0, 0.0, "stone"), (0.24 * k, 0.0, "stone"), (0.24 * k, 0.16, "stone"), (0.2 * k, 0.18, "stone"),
                 (0, 0.18, "stone")], 4, phase=q)
    revolve(bm, [(0, 0.17, "stone"), (0.1, 0.17, "stone"), (0.09, 0.4, "stone"), (0, 0.42, "stone")], 12)
    W, D, H, cz = 0.21, 0.24, 0.5, 0.8
    segs, rows = 24, 18
    rows_v = []
    for j in range(rows + 1):
        th = -math.pi / 2 + math.pi * j / rows
        zz = cz + H * math.sin(th) * (1.25 if th > 0 else 1.0)
        if j in (0, rows):
            rows_v.append([bm.verts.new((0, 0.03 if j else 0, zz))])
            continue
        jaw = 0.7 + 0.3 * (math.sin(th) + 1) / 2 if th < 0 else 1.0
        back = 1.0 + 0.25 * max(0.0, math.sin(th))  # the skull runs long to the back
        row = []
        for i in range(segs):
            ph = 2 * math.pi * i / segs
            y = D * jaw * math.cos(th) * math.sin(ph)
            if y > 0:
                y *= back
            row.append(bm.verts.new((W * jaw * math.cos(th) * math.cos(ph), y + 0.03 * max(0.0, math.sin(th)), zz)))
        rows_v.append(row)
    fs_face, fs_head = [], []
    for j in range(rows):
        a, b = rows_v[j], rows_v[j + 1]
        for i in range(segs):
            i2 = (i + 1) % segs
            if len(a) == 1:
                f = bm.faces.new((a[0], b[i2], b[i]))
            elif len(b) == 1:
                f = bm.faces.new((a[i], a[i2], b[0]))
            else:
                f = bm.faces.new((a[i], a[i2], b[i2], b[i]))
            (fs_face if f.calc_center_median().y < -0.05 else fs_head).append(f)
    tag(fs_face, "face")
    tag(fs_head, "stone")
    outward(bm, fs_face + fs_head)
    return bm


def crate():
    """A sealed ceramic cargo block: chamfered, dark corner posts and a band, a recessed seal plate, a small lamp."""
    bm = new_bm()
    q = math.pi / 4
    k = 1 / math.cos(q)
    revolve(bm, [(0, 0.0, "iron"), (0.28 * k, 0.0, "iron"), (0.3 * k, 0.04, "ceramic"), (0.3 * k, 0.76, "ceramic"),
                 (0.26 * k, 0.82, "ceramic"), (0, 0.82, "ceramic")], 4, phase=q)
    revolve(bm, [(0, 0.36, "iron"), (0.31 * k, 0.36, "iron"), (0.31 * k, 0.46, "iron"), (0, 0.46, "iron")], 4, phase=q)
    for sx in (-1, 1):
        for sy in (-1, 1):
            box(bm, (sx * 0.29, sy * 0.29, 0.4), (0.06, 0.06, 0.78), "iron")
    box(bm, (0, -0.305, 0.62), (0.26, 0.02, 0.16), "steel")
    box(bm, (0, -0.315, 0.62), (0.2, 0.01, 0.02), "iron")
    box(bm, (0.16, -0.316, 0.41), (0.06, 0.01, 0.03), "glow_a")
    revolve(bm, [(0, 0.81, "iron"), (0.09, 0.81, "iron"), (0.09, 0.85, "steel"), (0, 0.85, "steel")], 12)
    return bm


def salt():
    """Rough pale salt slabs stacked on an iron pallet, two iron straps round them, a cluster of salt cubes on top."""
    bm = new_bm()
    box(bm, (0, 0, 0.04), (0.78, 0.48, 0.08), "iron", taper=0.96)
    for sx in (-1, 1):  # the pallet's runners
        box(bm, (sx * 0.3, 0, 0.1), (0.08, 0.46, 0.04), "iron")
    z = 0.12
    for k, (w, d, h, a) in enumerate(((0.72, 0.42, 0.19, 0.0), (0.66, 0.4, 0.18, 0.05), (0.58, 0.36, 0.17, -0.04))):
        box(bm, (0, 0, z + h / 2), (w, d, h), "salt", Matrix.Rotation(a, 4, "Z"), taper=0.97)
        z += h
    for x in (-0.2, 0.2):  # straps: a band round the stack, over its top and under the pallet
        box(bm, (x, 0, z / 2 + 0.03), (0.045, 0.45, z + 0.02), "iron")
        box(bm, (x, -0.226, z * 0.55), (0.06, 0.012, 0.05), "steel")  # buckle
    rnd = random.Random(5)
    for (cx, cy, s, a) in ((-0.08, 0.02, 0.13, 0.3), (0.07, -0.04, 0.1, -0.4), (0.0, 0.08, 0.08, 0.8), (0.14, 0.07, 0.06, 0.2)):
        tilt = Matrix.Rotation(rnd.uniform(-0.3, 0.3), 4, "X") @ Matrix.Rotation(rnd.uniform(-0.3, 0.3), 4, "Y")
        box(bm, (0, 0, 0), (s, s, s), "salt_c", Matrix.Translation((cx, cy, z + s * 0.42)) @ Matrix.Rotation(a, 4, "Z") @ tilt)
    box(bm, (0.24, -0.215, 0.06), (0.06, 0.012, 0.025), "glow_a")
    return bm


def grain():
    """An open ribbed ceramic vat on three short legs, heaped with golden grain, two dark bands, a tally lamp."""
    bm = new_bm()
    R = 0.34
    revolve(bm, [(0, 0.1, "ceramic"), (R * 0.82, 0.1, "ceramic"), (R, 0.2, "ceramic"), (R * 1.04, 0.5, "ceramic"),
                 (R * 1.1, 0.54, "ceramic"), (R * 1.1, 0.57, "ceramic"), (R * 1.0, 0.57, "ceramic"),
                 (R * 0.95, 0.5, "ceramic"), (0, 0.5, "ceramic")], 28)
    for zb in (0.22, 0.42):
        rr = R * (1.0 + 0.04 * (zb - 0.2) / 0.3) + 0.014
        revolve(bm, [(0, zb - 0.025, "iron"), (rr, zb - 0.025, "iron"), (rr, zb + 0.025, "iron"), (0, zb + 0.025, "iron")], 28)
    for j in range(12):  # ribs between the bands
        a = j * math.pi / 6
        box(bm, (0, 0, 0.32), (0.03, 0.03, 0.16), "ceramic_d",
            Matrix.Translation((R * 1.02 * math.cos(a), R * 1.02 * math.sin(a), 0)) @ Matrix.Rotation(a, 4, "Z"))
    for j in range(3):  # legs
        a = math.pi / 2 + j * 2 * math.pi / 3
        box(bm, (0.24 * math.cos(a), 0.24 * math.sin(a), 0.06), (0.1, 0.1, 0.12), "iron")
    prof = [(0, 0.48, "grain_g"), (R * 0.98, 0.48, "grain_g")]
    for k in range(1, 9):
        t = k / 8
        prof.append((R * 0.98 * (1 - t), 0.5 + 0.2 * (1 - (1 - t) ** 2) ** 0.8, "grain_g"))
    prof[-1] = (0, 0.72, "grain_g")
    revolve(bm, prof, 28, jitter=0.03, seed=11)
    box(bm, (0.0, -R * 1.05, 0.15), (0.07, 0.02, 0.03), "glow_a")
    return bm


def medicine():
    """Three tall ampoules of glowing green tonic, steel caps, standing in a dark iron rack: a base, end posts, a band."""
    bm = new_bm()
    box(bm, (0, 0, 0.05), (0.66, 0.28, 0.1), "iron", taper=0.94)
    box(bm, (0, 0, 0.115), (0.56, 0.2, 0.03), "steel")
    for sx in (-1, 1):
        box(bm, (sx * 0.31, 0, 0.36), (0.05, 0.16, 0.52), "iron")
        box(bm, (sx * 0.31, -0.085, 0.5), (0.03, 0.012, 0.08), "glow_t")
    box(bm, (0, 0, 0.42), (0.6, 0.15, 0.04), "iron")  # the band the ampoules stand through
    for x, h in ((-0.17, 0.66), (0.0, 0.78), (0.17, 0.6)):
        r = 0.075
        prof = [(0, 0.13, "tonic")]
        for k in range(1, 5):
            a = math.pi / 2 * k / 4
            prof.append((r * math.sin(a), 0.13 + r * (1 - math.cos(a)), "tonic"))
        prof += [(r, 0.13 + h * 0.7, "tonic"), (r * 0.45, 0.13 + h * 0.8, "tonic"), (r * 0.42, 0.13 + h * 0.88, "steel"),
                 (r * 0.62, 0.13 + h * 0.9, "steel"), (r * 0.62, 0.13 + h, "steel"), (0, 0.13 + h, "steel")]
        revolve(bm, prof, 16, Matrix.Translation((x, 0, 0)))
        revolve(bm, [(0, 0.2, "steel"), (r + 0.012, 0.2, "steel"), (r + 0.012, 0.23, "steel"), (0, 0.23, "steel")], 16,
                Matrix.Translation((x, 0, 0)))
    return bm


def gold():
    """Gold ingots cross-stacked in a small pyramid on a dark stepped plinth with one gold line."""
    bm = new_bm()
    q = math.pi / 4
    k = 1 / math.cos(q)
    revolve(bm, [(0, 0.0, "obsidian"), (0.36 * k, 0.0, "obsidian"), (0.36 * k, 0.07, "obsidian"), (0.32 * k, 0.09, "obsidian"),
                 (0.32 * k, 0.1, "gold"), (0.31 * k, 0.11, "obsidian"), (0.29 * k, 0.16, "obsidian"), (0, 0.16, "obsidian")],
            4, phase=q)
    L, W, H = 0.3, 0.13, 0.085
    z = 0.16 + H / 2
    for n, along_x in ((3, True), (3, False), (2, True), (1, False)):
        for i in range(n):
            off = (i - (n - 1) / 2) * (W + 0.025)
            if along_x:
                box(bm, (0, off, z), (L, W, H), "gold", taper=0.8)
            else:
                box(bm, (off, 0, z), (W, L, H), "gold", taper=0.8)
        z += H
    return bm


GOODS = {"water": water, "spice": spice, "rose": rose, "azure": azure, "ore": ore, "silk": silk, "parts": parts,
         "glass": glass, "relics": relics, "crate": crate, "salt": salt, "grain": grain, "medicine": medicine,
         "gold": gold}


# ---------------------------------------------------------------- the deck's final three (2026-12-23)
# The user: "Replace parts with salt", then "Instead of medicine it should be organics, and instead of gold it should be
# xenon or some other more fun exoctic element", and the new spice Carmine as the Ace. They take the cells of the
# goods they replace (parts 6, medicine 12, gold 13); those models and the palette as it was are kept in
# art/goods/retired_deck_v1/.
def vein_mat(name, base, glow, scale=7.0, width=0.05, emit_k=5.0, rough=0.08):
    """Glass lit from inside by thin branching filaments: a Voronoi's cell edges, bent by noise, glow; the rest is the
    pale tinted glass. (Xenon's discharge.)"""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value = (*base, 1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Coat Weight"].default_value = 1.0
    tc = nt.nodes.new("ShaderNodeTexCoord")
    nz = nt.nodes.new("ShaderNodeTexNoise")
    nz.inputs["Scale"].default_value = 2.5
    nz.inputs["Detail"].default_value = 4.0
    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type = "VECTOR"
    mix.inputs["Factor"].default_value = 0.35
    nt.links.new(tc.outputs["Object"], mix.inputs[4])
    nt.links.new(nz.outputs["Color"], mix.inputs[5])
    vo = nt.nodes.new("ShaderNodeTexVoronoi")
    vo.feature = "DISTANCE_TO_EDGE"
    vo.inputs["Scale"].default_value = scale
    nt.links.new(mix.outputs[1], vo.inputs["Vector"])
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    els = ramp.color_ramp.elements
    els[0].position = 0.0
    els[0].color = (1, 1, 1, 1)
    els[1].position = width
    els[1].color = (0, 0, 0, 1)
    nt.links.new(vo.outputs["Distance"], ramp.inputs[0])
    em = nt.nodes.new("ShaderNodeMix")
    em.data_type = "RGBA"
    em.inputs["A"].default_value = (base[0] * 0.18, base[1] * 0.18, base[2] * 0.18, 1)  # (only the filaments glow)
    em.inputs["B"].default_value = (*glow, 1)
    nt.links.new(ramp.outputs[0], em.inputs["Factor"])
    nt.links.new(em.outputs["Result"], b.inputs["Emission Color"])
    b.inputs["Emission Strength"].default_value = emit_k
    return m


def deck_mats():
    MATS["bio"] = node_mat("bio", (0.12, 0.62, 0.22), rough=0.05, emit=(0.1, 0.7, 0.2), emit_k=0.9, coat=1.0,
                           noise_k=0.25, noise_scale=8)
    MATS["polyp"] = node_mat("polyp", (0.9, 0.93, 0.8), rough=0.35, emit=(0.75, 1.0, 0.7), emit_k=1.1, noise_k=0.12,
                             noise_scale=22)
    MATS["xe_glass"] = vein_mat("xe_glass", (0.42, 0.3, 0.72), (0.85, 0.7, 1.0), scale=5.0, width=0.045, emit_k=2.6)
    MATS["xe_end"] = node_mat("xe_end", (0.75, 0.6, 1.0), emit=(0.7, 0.5, 1.0), emit_k=6.0)
    MATS["copper"] = node_mat("copper", (0.8, 0.42, 0.24), metal=1.0, rough=0.3, noise_k=0.08, noise_scale=40)
    MATS["carmine"] = node_mat("carmine", (0.09, 0.0, 0.01), rough=0.05, coat=1.0, emit=(0.6, 0.0, 0.04), emit_k=0.7)
    MATS["rock_d"] = node_mat("rock_d", (0.075, 0.068, 0.064), rough=0.85, noise_k=0.2, noise_scale=14)
    MATS["shade"] = node_mat("shade", (0.012, 0.012, 0.014), rough=0.95)  # Labor's worker: a silhouette
    MATS["carmine_core"] = node_mat("carmine_core", (0.9, 0.1, 0.12), emit=(1.0, 0.08, 0.1), emit_k=9.0)


def _curve_rod(bm, pts, r0, r1, key, seg=6):
    """A tapering rod along a polyline (each piece its own closed rod, joined end to end)."""
    n = len(pts) - 1
    for i in range(n):
        rod(bm, pts[i], pts[i + 1], r0 + (r1 - r0) * i / n, r0 + (r1 - r0) * (i + 1) / n, seg, key)


def organics():
    """Living matter from strange worlds: a sealed growth vessel. A heavy ceramic foot and crown with dark collars round
    a column of green growth liquid (between three iron mullions); pale glowing pods pressed against the inside of the
    glass show through it; pale tendrils coil round the column; out of the crown rises a pale glowing polyp, its short
    tendrils curling."""
    bm = new_bm()
    revolve(bm, [(0, 0.0, "iron"), (0.27, 0.0, "iron"), (0.28, 0.04, "iron"), (0.26, 0.07, "ceramic"), (0.27, 0.16, "ceramic"),
                 (0.24, 0.19, "ceramic"), (0, 0.19, "ceramic")], 28)
    R = 0.2
    revolve(bm, [(0, 0.18, "bio"), (R, 0.18, "bio"), (R, 0.66, "bio"), (0, 0.66, "bio")], 28)
    for z in (0.19, 0.42, 0.65):
        revolve(bm, [(0, z - 0.016, "iron"), (R + 0.016, z - 0.016, "iron"), (R + 0.016, z + 0.016, "iron"), (0, z + 0.016, "iron")], 28)
    for j in range(3):
        a = j * 2 * math.pi / 3 + math.pi / 6
        box(bm, (0, 0, 0.42), (0.028, 0.028, 0.48), "iron", Matrix.Rotation(a, 4, "Z") @ Matrix.Translation((R + 0.006, 0, 0)))
    rnd = random.Random(21)
    for k in range(7):  # pods against the glass, half showing
        a = rnd.uniform(0, 2 * math.pi)
        z = rnd.uniform(0.25, 0.6)
        r = rnd.uniform(0.03, 0.05)
        c = Vector((math.cos(a) * (R - r * 0.35), math.sin(a) * (R - r * 0.35), z))
        revolve(bm, [(0, -r, "polyp"), (r * 0.7, -r * 0.7, "polyp"), (r, 0, "polyp"), (r * 0.7, r * 0.75, "polyp"),
                     (0, r * 1.1, "polyp")], 10, Matrix.Translation(c))
    for k in range(2):  # tendrils coiling round the column, pressed to the glass
        pts = []
        for i in range(25):
            t = i / 24
            a = k * math.pi + t * 3.2 * math.pi
            pts.append((math.cos(a) * (R + 0.006), math.sin(a) * (R + 0.006), 0.22 + t * 0.4))
        _curve_rod(bm, pts, 0.013, 0.007, "polyp", 6)
    # the crown: a ceramic collar open at the top
    revolve(bm, [(0, 0.66, "ceramic"), (0.23, 0.66, "ceramic"), (0.25, 0.7, "ceramic"), (0.2, 0.76, "ceramic"),
                 (0.13, 0.76, "ceramic"), (0.12, 0.7, "ceramic"), (0, 0.7, "ceramic")], 28)
    revolve(bm, [(0, 0.69, "bio"), (0.125, 0.69, "bio"), (0.125, 0.735, "bio"), (0, 0.735, "bio")], 20)
    # the polyp: a pale glowing bulb on a short stalk
    revolve(bm, [(0, 0.72, "polyp"), (0.05, 0.72, "polyp"), (0.045, 0.8, "polyp"), (0.075, 0.86, "polyp"), (0.08, 0.92, "polyp"),
                 (0.06, 0.97, "polyp"), (0.03, 0.995, "polyp"), (0, 1.0, "polyp")], 16, jitter=0.06, seed=4)
    for j in range(6):
        a0 = j * math.pi / 3 + 0.3
        pts = []
        for i in range(9):
            t = i / 8
            a = a0 + t * 1.4
            rr = 0.06 + t * 0.11
            pts.append((math.cos(a) * rr, math.sin(a) * rr, 0.9 + math.sin(t * math.pi) * 0.07 - t * 0.06))
        _curve_rod(bm, pts, 0.012, 0.004, "polyp", 5)
    return bm


def xenon():
    """A noble gas that glows violet when charged: a clear tube of it, lilac discharge branching inside, coils of copper
    at both ends, held in a heavy dark cradle on a stepped base."""
    bm = new_bm()
    box(bm, (0, 0, 0.05), (0.86, 0.36, 0.1), "obsidian", taper=0.94)
    box(bm, (0, 0, 0.115), (0.74, 0.28, 0.03), "iron")
    box(bm, (0, -0.181, 0.06), (0.6, 0.006, 0.012), "gold")
    L, Rt, zc = 0.72, 0.12, 0.42
    along = Matrix.Translation((0, 0, zc)) @ Matrix.Rotation(math.pi / 2, 4, "Y")
    revolve(bm, [(0, -L / 2 + 0.06, "xe_glass"), (Rt * 0.9, -L / 2 + 0.06, "xe_glass"), (Rt, -L / 2 + 0.1, "xe_glass"),
                 (Rt, L / 2 - 0.1, "xe_glass"), (Rt * 0.9, L / 2 - 0.06, "xe_glass"), (0, L / 2 - 0.06, "xe_glass")], 24, along)
    for sx in (-1, 1):
        # the end caps: dark metal with a glowing electrode face, a copper coil wound round
        x0 = sx * (L / 2 - 0.08)
        m = Matrix.Translation((x0, 0, zc)) @ Matrix.Rotation(math.pi / 2, 4, "Y")
        revolve(bm, [(0, -0.07, "iron"), (Rt + 0.03, -0.07, "iron"), (Rt + 0.04, -0.04, "iron"), (Rt + 0.04, 0.07, "iron"),
                     (Rt + 0.02, 0.09, "iron"), (0, 0.09, "iron")], 24, m)
        revolve(bm, [(0, 0, "xe_end"), (Rt * 0.55, 0, "xe_end"), (Rt * 0.55, 0.012, "xe_end"), (0, 0.012, "xe_end")], 16,
                Matrix.Translation((sx * (L / 2 + 0.012), 0, zc)) @ Matrix.Rotation(math.pi / 2, 4, "Y"))
        for k in range(4):
            torus(bm, Rt + 0.05, 0.011, 24, 5, "copper",
                  Matrix.Translation((x0 - sx * 0.02 + sx * k * 0.026, 0, zc)) @ Matrix.Rotation(math.pi / 2, 4, "Y"))
        # the cradle's tower under each end
        box(bm, (x0, 0, 0.22), (0.12, 0.26, 0.2), "obsidian", taper=0.85)
        box(bm, (x0, -0.12, 0.2), (0.05, 0.012, 0.03), "xe_end")
    # a saddle under the middle
    torus(bm, Rt + 0.03, 0.02, 14, 6, "iron", Matrix.Translation((0, 0, zc)) @ Matrix.Rotation(math.pi / 2, 4, "Y") @
          Matrix.Rotation(math.pi / 2, 4, "Z"), arc=0.5, phase=math.pi)
    box(bm, (0, 0, 0.2), (0.06, 0.18, 0.12), "iron")
    return bm


def carmine():
    """The Ace of spices, Karst's: a few blood-red, almost black crystals hovering in a severe dark reliquary, their
    hearts glowing. A stepped obsidian base, four tall dark posts with a thin gold line, a heavy lintel, a gold halo
    over it; the crystals' red light is baked onto the posts (LIGHTS)."""
    bm = new_bm()
    q = math.pi / 4
    k = 1 / math.cos(q)
    revolve(bm, [(0, 0.0, "obsidian"), (0.3 * k, 0.0, "obsidian"), (0.3 * k, 0.06, "obsidian"), (0.26 * k, 0.08, "obsidian"),
                 (0.26 * k, 0.09, "gold"), (0.25 * k, 0.1, "obsidian"), (0.21 * k, 0.16, "obsidian"), (0, 0.16, "obsidian")],
            4, phase=q)
    for sx in (-1, 1):
        for sy in (-1, 1):
            box(bm, (sx * 0.19, sy * 0.19, 0.48), (0.036, 0.036, 0.64), "obsidian", taper=0.8)
            box(bm, (sx * 0.19, sy * 0.19, 0.48), (0.042, 0.042, 0.012), "gold")
    revolve(bm, [(0, 0.79, "obsidian"), (0.23 * k, 0.79, "obsidian"), (0.23 * k, 0.84, "obsidian"), (0.18 * k, 0.87, "obsidian"),
                 (0, 0.87, "obsidian")], 4, phase=q)
    torus(bm, 0.13, 0.009, 32, 5, "gold", Matrix.Translation((0, 0, 0.97)) @ Matrix.Rotation(math.pi / 2, 4, "X"))
    for j in range(12):  # the halo's short rays
        a = j * math.pi / 6
        d = Vector((math.cos(a), 0, math.sin(a)))
        p0 = Vector((0, 0, 0.97)) + d * 0.145
        rod(bm, p0, p0 + d * (0.05 if j % 2 == 0 else 0.03), 0.006, 0.002, 4, "gold")
    # the crystals: long bipyramids, tilted, hovering at three heights
    for (x, y, z, h, r, tx, ty) in ((0.0, 0.0, 0.47, 0.25, 0.085, 0.1, -0.05), (-0.085, 0.05, 0.27, 0.12, 0.045, -0.4, 0.3),
                                     (0.09, -0.04, 0.64, 0.11, 0.04, 0.5, 0.2)):
        m = Matrix.Translation((x, y, z)) @ Matrix.Rotation(tx, 4, "X") @ Matrix.Rotation(ty, 4, "Y")
        revolve(bm, [(0, -h, "carmine"), (r, -h * 0.1, "carmine"), (r * 0.9, h * 0.15, "carmine"), (0, h, "carmine")], 6, m,
                phase=0.3)
    revolve(bm, [(0, 0.44, "carmine_core"), (0.012, 0.47, "carmine_core"), (0, 0.5, "carmine_core")], 6)
    return bm


def _ball(bm, c, r, key, seg=10, sx=1.0, sy=1.0, sz=1.0):
    """A small sphere (scaled per axis) for joints, head and hands."""
    prof = [(r * math.sin(math.pi * i / 6), -r * math.cos(math.pi * i / 6), key) for i in range(7)]
    prof[0] = (0, -r, key)
    prof[-1] = (0, r, key)
    return revolve(bm, prof, seg, Matrix.Translation(c) @ Matrix.Diagonal((sx, sy, sz, 1.0)), phase=0.31)  # (off the rods' rings)


def labor():
    """Labor (2026-12-23, the user: "something called 'labor' and the model should be the silhouette of someone mining"):
    a worker mid-swing at a rock face, the pick drawn back over the head, wide heavy stance, leaning in; one dark solid
    shape (no face, no detail), so the hologram's rim light outlines it. The rock face stands at the worker's front
    (+X), a vein of light in it where the pick bites and a few glowing chips in the air. On a low rubble plinth."""
    bm = new_bm()
    S = "shade"
    # the plinth: a low slab of dark rubble
    box(bm, (0.02, 0, 0.025), (0.82, 0.42, 0.05), "obsidian", taper=0.96)
    rnd = random.Random(7)
    for k in range(9):
        x, y = rnd.uniform(-0.36, 0.2), rnd.uniform(-0.17, 0.17)
        s = rnd.uniform(0.025, 0.05)
        box(bm, (0, 0, 0), (s, s * 0.9, s * 0.7), "rock_d", Matrix.Translation((x, y, 0.05 + s * 0.35)) @ Matrix.Rotation(rnd.uniform(0, 3), 4, "Z"),
            taper=0.7)
    # the rock face: a jagged tall block at the front, leaning back a little
    rock = Matrix.Translation((0.36, 0, 0)) @ Matrix.Rotation(-0.08, 4, "Y")
    box(bm, (0.0, 0.0, 0.43), (0.14, 0.4, 0.86), "rock_d", rock, taper=0.75)
    for (x, y, z, w, d, h, a) in ((-0.03, -0.12, 0.62, 0.12, 0.16, 0.3, 0.3), (0.02, 0.13, 0.3, 0.13, 0.18, 0.38, -0.4),
                                  (-0.02, 0.05, 0.86, 0.1, 0.2, 0.16, 0.7), (-0.05, -0.1, 0.16, 0.12, 0.2, 0.26, 0.1)):
        box(bm, (0, 0, 0), (w, d, h), "rock_d", rock @ Matrix.Translation((x, y, z)) @ Matrix.Rotation(a * 0.3, 4, "X"), taper=0.7)
    # the vein of light down the face where the pick bites
    vein = [(-0.075, 0.03, 0.72), (-0.08, -0.02, 0.58), (-0.08, 0.04, 0.47), (-0.085, -0.03, 0.36), (-0.08, 0.02, 0.24)]
    _curve_rod(bm, [tuple(rock @ Vector(p)) for p in vein], 0.012, 0.006, "glow_a", 5)
    # chips flying back from the strike
    for (x, y, z, s) in ((0.24, -0.04, 0.5, 0.018), (0.2, 0.05, 0.56, 0.014), (0.17, -0.07, 0.45, 0.012),
                         (0.22, 0.08, 0.42, 0.01), (0.14, 0.0, 0.6, 0.01)):
        box(bm, (0, 0, 0), (s, s, s), "glow_a", Matrix.Translation((x, y, z)) @ Matrix.Rotation(x * 40, 4, "Z") @ Matrix.Rotation(z * 30, 4, "X"))
    # the worker, facing +X: a wide stance, back leg long, front knee bent, the trunk leaning into the swing
    W = 0.055  # half the hips' width
    hip = Vector((-0.07, 0.0, 0.4))
    for sy, foot, knee in ((1, (-0.27, 0.0, 0.06), (-0.18, 0.0, 0.22)), (-1, (0.1, 0.0, 0.06), (0.06, 0.0, 0.24))):
        f = Vector(foot) + Vector((0, sy * 0.06, 0))
        kn = Vector(knee) + Vector((0, sy * 0.06, 0))
        h = hip + Vector((0, sy * W, 0))
        rod(bm, h, kn, 0.056, 0.044, 10, S)
        rod(bm, kn, f, 0.044, 0.032, 10, S)
        _ball(bm, kn, 0.044, S)
        box(bm, (f.x + 0.035, f.y, 0.075), (0.14, 0.075, 0.06), S, taper=0.85)  # the boot, toe forward
    # pelvis to chest: a heavy trunk leaning forward
    neck = Vector((0.03, 0.0, 0.65))
    revolve(bm, [(0, -0.04, S), (0.085, -0.03, S), (0.09, 0.05, S), (0.1, 0.14, S), (0.115, 0.21, S), (0.075, 0.27, S),
                 (0, 0.28, S)], 14, aim(hip, neck - hip) @ Matrix.Diagonal((0.9, 1.3, 1.0, 1.0)))
    _ball(bm, neck + Vector((0.045, 0, 0.06)), 0.062, S, sx=0.95, sz=1.1)  # the head, forward of the arms, toward the work
    # arms raised, both hands on the haft over and behind the head
    grip = Vector((-0.12, 0.0, 0.97))
    for sy in (1, -1):
        sh = neck + Vector((-0.03, sy * 0.12, -0.045))
        el = Vector((-0.05, sy * 0.11, 0.8))  # (behind the head, so the head stands clear)
        _ball(bm, sh, 0.05, S)
        rod(bm, sh, el, 0.042, 0.034, 10, S)
        _ball(bm, el, 0.034, S)
        rod(bm, el, grip + Vector((0, sy * 0.025, 0)), 0.034, 0.028, 10, S)
    _ball(bm, grip, 0.032, S, sy=1.6)
    # the pick: a long plain haft from the grip back and a little up, against the sky; the curved head crosswise at its end
    end = Vector((-0.5, 0.0, 0.93))
    rod(bm, grip + (grip - end).normalized() * 0.03, end, 0.018, 0.02, 8, S)
    d = (end - grip).normalized()
    n = Vector((d.z, 0, -d.x))  # square to the haft, in the swing's plane (points up and toward the back)
    pts = []  # one bar tip to tip, thick at the haft, curving back at both points
    for i in range(11):
        t = i / 5 - 1
        ln = 0.17 if t > 0 else 0.15
        pts.append((end + n * (ln * t) + d * (-0.05 * t * t), 0.03 - 0.024 * abs(t)))
    for i in range(10):
        p0, p1 = Vector(pts[i][0]), Vector(pts[i + 1][0])  # (each turned its own way, so no two rings share a point)
        L = (p1 - p0).length
        revolve(bm, [(0, 0, S), (pts[i][1], 0, S), (pts[i + 1][1], L, S), (0, L, S)], 6, aim(p0, p1 - p0), phase=0.37 * i)
    return bm


RIM = {"labor": ["shade"]}  # goods whose parts get the hologram's rim light (the worker, not the rock)
LIGHTS["labor"] = [((0.27, 0.0, 0.5), (1.0, 0.6, 0.2), 1.5, 0.04)]
GOODS["labor"] = labor


LIGHTS["carmine"] = [((0.0, 0.0, 0.47), (1.0, 0.06, 0.08), 3.0, 0.03), ((0.0, 0.0, 0.3), (1.0, 0.06, 0.08), 1.2, 0.03),
                     ((0.0, 0.0, 0.64), (1.0, 0.06, 0.08), 1.2, 0.03)]
LIGHTS["xenon"] = [((x, 0.0, 0.42), (0.7, 0.5, 1.0), 2.5, 0.05) for x in (-0.15, 0.15)]
LIGHTS["organics"] = [((0.0, 0.0, 0.95), (0.7, 1.0, 0.6), 1.5, 0.04)]
GOODS.update({"organics": organics, "xenon": xenon, "carmine": carmine})


# ---------------------------------------------------------------- the spice glass shapes (2026-12-23)
# The user: "The 4 spices models should be marbles filled with cool particles and fluid vfx to represent each"; the four
# named after their worlds: Ochre (J), Amaranth (Q), Cerule (K), Solferine (A); then "I like the marbles, but actually
# lets have them each but a unique 3d shape". Each glb is ONE glass mesh, "Marble", drawn by shaders/marble.gdshader
# through its own material (assets/models/goods/marble_<good>.tres, set as the glb's external material), floating free
# over the market's projector (no stand). The shader repeats these shapes' sums as its inside test, so change both:
#   ochre      an hourglass, smooth and stemless (a surface of revolution, waist 0.085)
#   amaranth   a closed bud of six soft lobes twisting as they rise to a point
#   cerule     a ring standing upright, its flat oval tube turned half round once along the loop (a Moebius twist)
#   solferine  an eight-pointed star crystal: two crossed tetrahedra, a point straight up, flat facets
# Shapes live in a unit space (y up, as in Godot), MARBLE_S model units to one, centred MARBLE_C over the floor. The
# ball version (marble_ring, marble_ball below, retired) is kept in art/goods/retired_marbles_v1/.
MARBLES = ["ochre", "amaranth", "cerule", "solferine"]
MARBLE_C = 0.5   # the shape's middle over the floor (Blender z)
MARBLE_R = 0.42  # (the retired ball's radius)
MARBLE_S = 0.42  # model units to one shape unit (the shader's `size`)
RING_R, RING_A, RING_B = 0.62, 0.3, 0.14


def _gb(x, y, z):
    """Godot-style unit space (y up, +z toward the market's camera) to Blender (z up, front -Y)."""
    return Vector((x * MARBLE_S, -z * MARBLE_S, y * MARBLE_S + MARBLE_C))


def hourglass_r(y):
    ay = abs(y)
    t = min(max(ay / 0.5, 0.0), 1.0)
    return min(math.sqrt(max(1.0 - ay * ay, 0.0)) * 0.98, 0.085 + 0.56 * t * t * (3 - 2 * t))


def bud_r(y, th):
    t = min(max((y + 1.0) * 0.5, 0.0), 1.0)
    r = 0.64 * math.sin(math.pi * t ** 0.72) * (1.0 - 0.32 * t)
    return r * (1.0 + 0.22 * math.cos(6.0 * (th + 1.1 * y)))


def _revolved(rad, nu, ys):
    """A closed surface round the upright axis: rings at heights ys (first and last are poles), radius rad(y, angle)."""
    bm = bmesh.new()
    bot = bm.verts.new(_gb(0, ys[0], 0))
    top = bm.verts.new(_gb(0, ys[-1], 0))
    rings = []
    for y in ys[1:-1]:
        ring = []
        for i in range(nu):
            th = 2 * math.pi * i / nu
            r = rad(y, th)
            ring.append(bm.verts.new(_gb(r * math.cos(th), y, r * math.sin(th))))
        rings.append(ring)
    for i in range(nu):
        j = (i + 1) % nu
        bm.faces.new((bot, rings[0][j], rings[0][i]))
        bm.faces.new((top, rings[-1][i], rings[-1][j]))
        for k in range(len(rings) - 1):
            bm.faces.new((rings[k][i], rings[k][j], rings[k + 1][j], rings[k + 1][i]))
    return bm


def shape_ochre():
    # rings closer together at the ends, where the profile turns fastest, and a few more round the waist
    ys = [math.sin(math.pi / 2 * (k / 16.0 - 1.0)) for k in range(33)]
    ys = sorted(set([round(y, 5) for y in ys] + [-0.12, -0.06, 0.06, 0.12]))
    return _revolved(lambda y, th: hourglass_r(y), 20, ys)


def shape_amaranth():
    ys = [-1.0 + 2.0 * k / 24.0 for k in range(25)]
    return _revolved(bud_r, 30, ys)


def shape_cerule(nu=48, nv=12):
    bm = bmesh.new()
    rings = []
    for i in range(nu):
        ph = 2 * math.pi * i / nu
        c, s = math.cos(ph * 0.5), math.sin(ph * 0.5)
        ring = []
        for j in range(nv):
            ps = 2 * math.pi * j / nv
            u0, v0 = RING_A * math.cos(ps), RING_B * math.sin(ps)
            u, v = c * u0 - s * v0, s * u0 + c * v0  # the tube's oval turned by half the angle round the loop
            ring.append(bm.verts.new(_gb((RING_R + u) * math.cos(ph), (RING_R + u) * math.sin(ph), v)))
        rings.append(ring)
    for i in range(nu):
        a = rings[i]
        last = i == nu - 1
        b = rings[0] if last else rings[i + 1]
        sh = nv // 2 if last else 0  # after a full loop the oval has turned half round: join it to the opposite side
        for j in range(nv):
            j2 = (j + 1) % nv
            bm.faces.new((a[j], a[j2], b[(j2 + sh) % nv], b[(j + sh) % nv]))
    return bm


def shape_solferine():
    # cube corners at the unit radius, a body diagonal turned upright (the shader's to_cube, transposed)
    rot = Matrix(((0.78868, -0.57735, -0.21132), (0.57735, 0.57735, 0.57735), (-0.21132, -0.57735, 0.78868)))
    bm = bmesh.new()
    for parity in (1, -1):
        vs = []
        for c in ((1, 1, 1), (1, -1, -1), (-1, 1, -1), (-1, -1, 1)):
            g = rot @ (Vector(c) * parity / math.sqrt(3.0))
            vs.append(bm.verts.new(_gb(g.x, g.y, g.z)))
        hull = bmesh.ops.convex_hull(bm, input=vs)["geom"]
        # a narrow chamfer on every edge, so the cut edges catch the light
        edges = list({e for f in hull if isinstance(f, bmesh.types.BMFace) for e in f.edges})
        bmesh.ops.bevel(bm, geom=edges, offset=0.008, segments=2, profile=0.5, affect="EDGES")
    return bm


SHAPES = {"ochre": shape_ochre, "amaranth": shape_amaranth, "cerule": shape_cerule, "solferine": shape_solferine}


def marble_shape(name):
    bm = SHAPES[name]()
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new("Marble")
    bm.to_mesh(me)
    bm.free()
    ob = link(bpy.data.objects.new("Marble", me))
    flat = name == "solferine"
    for p in me.polygons:
        p.use_smooth = not flat
    m = bpy.data.materials.get("marble_" + name) or bpy.data.materials.new("marble_" + name)
    me.materials.append(m)
    return ob


def marble_ring():
    """(Retired with the balls.) A slim iron ring with a gold line, cradling the ball."""
    bm = new_bm()
    rr = 0.2
    z = MARBLE_C - math.sqrt(MARBLE_R ** 2 - rr ** 2) - 0.018
    torus(bm, rr, 0.022, 40, 8, "iron", Matrix.Translation((0, 0, z)), squash=0.7)
    torus(bm, rr - 0.012, 0.005, 40, 5, "gold", Matrix.Translation((0, 0, z + 0.014)))
    return bm


def marble_ball(name):
    """(Retired.) The glass ball: a UV sphere."""
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=48, v_segments=24, radius=MARBLE_R)
    bmesh.ops.translate(bm, verts=bm.verts, vec=(0, 0, MARBLE_C))
    me = bpy.data.meshes.new("Marble")
    bm.to_mesh(me)
    bm.free()
    ob = link(bpy.data.objects.new("Marble", me))
    for p in me.polygons:
        p.use_smooth = True
    m = bpy.data.materials.get("marble_" + name) or bpy.data.materials.new("marble_" + name)
    me.materials.append(m)
    return ob


# ---------------------------------------------------------------- build, unwrap, bake, export
def link(ob, coll=None):
    (coll or bpy.context.scene.collection).objects.link(ob)
    return ob


def _same_way(e):
    """True when the edge's two faces run along it the same way (one of them is flipped)."""
    if len(e.link_faces) != 2:
        return False
    a, b = e.verts
    dirs = []
    for f in e.link_faces:
        vs = list(f.verts)
        i = vs.index(a)
        dirs.append(vs[(i + 1) % len(vs)] is b)
    return dirs[0] == dirs[1]


def check(ob):
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    seen, bad, opened, pieces = set(), 0, 0, 0
    for f in bm.faces:
        if f.index in seen:
            continue
        stack, isl = [f], []
        seen.add(f.index)
        while stack:
            g = stack.pop()
            isl.append(g)
            for e in g.edges:
                for h in e.link_faces:
                    if h.index not in seen:
                        seen.add(h.index)
                        stack.append(h)
        pieces += 1
        if any(not e.is_manifold for g in isl for e in g.edges):
            opened += 1
            if "--open" in ARGS:
                c = sum((v.co for g in isl for v in g.verts), Vector()) / sum(len(g.verts) for g in isl)
                print("OPEN at %.2f %.2f %.2f faces %d" % (c.x, c.y, c.z, len(isl)))
                for e in {e for g in isl for e in g.edges if not e.is_manifold}:
                    print("  edge", tuple(round(x, 3) for x in e.verts[0].co), tuple(round(x, 3) for x in e.verts[1].co), len(e.link_faces))
            continue
        if signed_volume(isl) < 0:
            bad += 1
        elif any(_same_way(e) for g in isl for e in g.edges):
            bad += 1  # some faces of the piece wound against their neighbours
    tris = sum(len(p.vertices) - 2 for p in ob.data.polygons)
    bm.free()
    d = ob.dimensions
    print("GOOD %s pieces %d inside-out %d open %d tris %d size %.2f x %.2f x %.2f" %
          (ob.name, pieces, bad, opened, tris, d.x, d.y, d.z))
    return bad


def set_cell_uvs(ob, name):
    """Smart project fills 0..1: squeeze it into the good's cell with a small border."""
    k = ORDER.index(name)
    cx, cy = k % CELLS, k // CELLS
    s = 1.0 / CELLS
    pad = 4.0 / TEX
    for l in ob.data.uv_layers.active.data:
        u, v = l.uv
        l.uv = (cx * s + pad + u * (s - 2 * pad), 1.0 - (cy + 1) * s + pad + v * (s - 2 * pad))


def studio_world(strength=1.0):
    w = bpy.data.worlds.get("bake_sky") or bpy.data.worlds.new("bake_sky")
    bpy.context.scene.world = w
    w.use_nodes = True
    nt = w.node_tree
    for n in list(nt.nodes):
        if n.type not in ("BACKGROUND", "OUTPUT_WORLD"):
            nt.nodes.remove(n)
    bg = next(n for n in nt.nodes if n.type == "BACKGROUND")
    tc = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(tc.outputs["Generated"], sep.inputs[0])
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    els = ramp.color_ramp.elements
    els[0].position = 0.0
    els[0].color = (0.1, 0.09, 0.085, 1)  # below
    els[1].position = 1.0
    els[1].color = (1.35, 1.3, 1.22, 1)  # overhead
    e = els.new(0.5)
    e.color = (0.55, 0.52, 0.5, 1)  # the horizon
    e = els.new(0.62)
    e.color = (1.1, 1.05, 1.0, 1)  # a bright band just over it (metal catches it)
    e = els.new(0.7)
    e.color = (0.6, 0.58, 0.56, 1)
    # Generated coords of the world are the view direction (0..1 per axis is not right for z): use the z of the
    # normalised direction mapped to 0..1
    mp = nt.nodes.new("ShaderNodeMapRange")
    mp.inputs["From Min"].default_value = -1.0
    mp.inputs["From Max"].default_value = 1.0
    nt.links.new(sep.outputs["Z"], mp.inputs["Value"])
    nt.links.new(mp.outputs[0], ramp.inputs[0])
    nt.links.new(ramp.outputs[0], bg.inputs["Color"])
    bg.inputs["Strength"].default_value = strength


def bake(ob, img):
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = SAMPLES
    sc.render.bake.use_clear = False
    sc.render.bake.margin = 3
    sc.render.bake.margin_type = "EXTEND"
    for m in ob.data.materials:
        nt = m.node_tree
        n = nt.nodes.get("BakeTarget") or nt.nodes.new("ShaderNodeTexImage")
        n.name = "BakeTarget"
        n.image = img
        for o in nt.nodes:
            o.select = False
        n.select = True
        nt.nodes.active = n
    for o in sc.objects:
        o.hide_render = o is not ob and o.type == "MESH"
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.bake(type="COMBINED", pass_filter={"DIRECT", "INDIRECT", "DIFFUSE", "GLOSSY", "EMIT"})
    for o in sc.objects:
        o.hide_render = False


def main():
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(ART, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    make_mats()
    studio_world(1.0)
    img = bpy.data.images.new("goods_palette", TEX, TEX, alpha=False)
    img.colorspace_settings.name = "sRGB"
    # keep the other goods' cells from the current picture when baking only some
    if set(ONLY) != set(ORDER) and os.path.exists(PALETTE):
        old = bpy.data.images.load(PALETTE)
        if tuple(old.size) == (TEX, TEX):
            img.pixels.foreach_set(np.array(old.pixels[:], np.float32))
        bpy.data.images.remove(old)
    bad = 0
    built = {}
    for name in ORDER:
        if name not in ONLY or name in MARBLES:  # (the spices are glass shapes, exported below; their cells keep what they had)
            continue
        _mi.clear()
        bm = GOODS[name]()
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
        me = bpy.data.meshes.new(name)
        bm.to_mesh(me)
        bm.free()
        ob = link(bpy.data.objects.new(name, me))
        for key, i in sorted(_mi.items(), key=lambda kv: kv[1]):
            me.materials.append(MATS[key])
        for p in me.polygons:
            p.use_smooth = True
        me.set_sharp_from_angle(angle=math.radians(40))
        bad += check(ob)
        if name in RIM:  # the parts the hologram outlines (its rim_k): a colour attribute, 1 on them, 0 elsewhere
            ca = me.color_attributes.new("rim", "BYTE_COLOR", "CORNER")
            on = {_mi[k] for k in RIM[name] if k in _mi}
            for p in me.polygons:
                v = 1.0 if p.material_index in on else 0.0
                for li in p.loop_indices:
                    ca.data[li].color = (v, v, v, 1.0)
            me.color_attributes.active_color = ca
        bpy.ops.object.select_all(action="DESELECT")
        ob.select_set(True)
        bpy.context.view_layer.objects.active = ob
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.uv.smart_project(angle_limit=math.radians(55), island_margin=0.015, area_weight=0.0,
                                 scale_to_bounds=False)
        bpy.ops.uv.pack_islands(margin=0.015, rotate=True)
        bpy.ops.object.mode_set(mode="OBJECT")
        set_cell_uvs(ob, name)
        built[name] = ob
    for name, ob in built.items():
        print("BAKE", name, flush=True)
        lamps = []
        for (p, c, w, r) in LIGHTS.get(name, []):
            ld = bpy.data.lights.new("bake_" + name, "POINT")
            ld.color, ld.energy, ld.shadow_soft_size = c, w, r
            lamps.append(link(bpy.data.objects.new("bake_" + name, ld)))
            lamps[-1].location = p
        bake(ob, img)
        for o in lamps:
            bpy.data.objects.remove(o)
    img.filepath_raw = PALETTE
    img.file_format = "PNG"
    img.save()
    # each good gets ONE material with the picture (the parts' materials stay in the .blend's library for rebakes)
    gm = bpy.data.materials.new("goods_palette")
    gm.use_nodes = True
    b = next(n for n in gm.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    t = gm.node_tree.nodes.new("ShaderNodeTexImage")
    t.image = img
    gm.node_tree.links.new(t.outputs["Color"], b.inputs["Base Color"])
    for name, ob in built.items():
        keep = [m.name for m in ob.data.materials]
        ob["part_materials"] = ",".join(keep)
        ob.data.materials.clear()
        ob.data.materials.append(gm)
        for p in ob.data.polygons:
            p.material_index = 0
        bpy.ops.object.select_all(action="DESELECT")
        ob.select_set(True)
        bpy.context.view_layer.objects.active = ob
        bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + ".glb"), use_selection=True, export_apply=True,
                                  export_yup=True, export_image_format="NONE",
                                  export_vertex_color="ACTIVE" if name in RIM else "MATERIAL")
    for name in MARBLES:  # the spices: one glass mesh each, no palette
        if name not in ONLY:
            continue
        ob = marble_shape(name)
        bad += check(ob)
        bpy.ops.object.select_all(action="DESELECT")
        ob.select_set(True)
        bpy.context.view_layer.objects.active = ob
        bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + ".glb"), use_selection=True, export_apply=True,
                                  export_yup=True, export_image_format="NONE")
        ob.name = "Marble_" + name  # (so the next one is "Marble" again)
    for m in MATS.values():
        m.use_fake_user = True
    img.pack()
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ART, "goods_v3.blend" if set(ONLY) == set(ORDER) else
                                                       "goods_v3_%s.blend" % "_".join(ONLY)))
    print("GOODS DONE inside-out %d" % bad)
    if LOOK:
        pictures(built)


# ---------------------------------------------------------------- pictures
def cam_at(loc, target, ortho=None, lens=50):
    s = bpy.context.scene
    if s.camera is None:
        s.camera = link(bpy.data.objects.new("cam", bpy.data.cameras.new("cam")))
    c = s.camera
    if ortho:
        c.data.type = "ORTHO"
        c.data.ortho_scale = ortho
    else:
        c.data.type = "PERSP"
        c.data.lens = lens
    c.location = Vector(loc)
    c.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()


def render(path):
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


def grid(paths, cols, out):
    ims = []
    for p in paths:
        im = bpy.data.images.load(p)
        w, h = im.size
        ims.append(np.array(im.pixels[:], np.float32).reshape(h, w, 4))
        bpy.data.images.remove(im)
    h, w = ims[0].shape[:2]
    rows = (len(ims) + cols - 1) // cols
    big = np.zeros((rows * h, cols * w, 4), np.float32)
    big[..., 3] = 1
    for k, a in enumerate(ims):
        r, c = k // cols, k % cols
        big[(rows - 1 - r) * h:(rows - r) * h, c * w:(c + 1) * w] = a
    im = bpy.data.images.new("grid", cols * w, rows * h)
    im.pixels.foreach_set(big.ravel())
    im.filepath_raw = out
    im.file_format = "PNG"
    im.save()


def flat_look(img_mat_image):
    """Renders like the hologram does: the picture's colour, unlit except a soft key, on a dark card colour."""
    s = bpy.context.scene
    try:
        s.render.engine = "BLENDER_EEVEE_NEXT"
    except TypeError:
        s.render.engine = "BLENDER_EEVEE"
    s.view_settings.view_transform = "Standard"
    w = bpy.data.worlds.new("card")
    s.world = w
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.05, 0.035, 0.025, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = 1.0


def unlit_mat(image, name="unlit"):
    """The game's look: picture colour x (0.6 + 0.6 x a soft key), emission only."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes):
        if n.type != "OUTPUT_MATERIAL":
            nt.nodes.remove(n)
    out = next(n for n in nt.nodes if n.type == "OUTPUT_MATERIAL")
    t = nt.nodes.new("ShaderNodeTexImage")
    t.image = image
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    dot = nt.nodes.new("ShaderNodeVectorMath")
    dot.operation = "DOT_PRODUCT"
    dot.inputs[1].default_value = (0.35, -0.55, 0.75)
    nt.links.new(geo.outputs["Normal"], dot.inputs[0])
    cl = nt.nodes.new("ShaderNodeMath")
    cl.operation = "MULTIPLY_ADD"
    cl.use_clamp = False
    nt.links.new(dot.outputs["Value"], cl.inputs[0])
    cl.inputs[1].default_value = 0.6
    cl.inputs[2].default_value = 0.6
    mx = nt.nodes.new("ShaderNodeMath")
    mx.operation = "MAXIMUM"
    nt.links.new(cl.outputs[0], mx.inputs[0])
    mx.inputs[1].default_value = 0.6
    mul = nt.nodes.new("ShaderNodeMix")
    mul.data_type = "RGBA"
    mul.blend_type = "MULTIPLY"
    mul.inputs["Factor"].default_value = 1.0
    nt.links.new(t.outputs["Color"], mul.inputs["A"])
    nt.links.new(mx.outputs[0], mul.inputs["B"])
    em = nt.nodes.new("ShaderNodeEmission")
    nt.links.new(mul.outputs["Result"], em.inputs["Color"])
    nt.links.new(em.outputs[0], out.inputs["Surface"])
    return m


def pictures(built):
    os.makedirs(LOOK, exist_ok=True)
    flat_look(None)
    s = bpy.context.scene
    img = bpy.data.images.load(PALETTE, check_existing=False)
    um = unlit_mat(img)
    for ob in s.objects:
        if ob.type == "MESH":
            ob.data.materials.clear()
            ob.data.materials.append(um)
    # six sides and close, one good at a time
    for name, ob in built.items():
        for o in s.objects:
            o.hide_render = o.type == "MESH" and o is not ob
        s.render.resolution_x = s.render.resolution_y = 280
        t = Vector((0, 0, 0.5))
        d = 2.4
        shots = []
        tmp = os.path.join(LOOK, "_" + name)
        os.makedirs(tmp, exist_ok=True)
        for k, off in enumerate([(0, -d, 0.85), (d, 0, 0.85), (0, d, 0.85), (-d, 0, 0.85), (0.01, -0.3, d),
                                 (0.01, -0.3, -d)]):
            cam_at(t + Vector(off), t, lens=50)
            p = os.path.join(tmp, "%d.png" % k)
            render(p)
            shots.append(p)
        cam_at(t + Vector((0.9, -1.5, 0.55)), t + Vector((0, 0, 0.05)), lens=50)
        p = os.path.join(tmp, "close.png")
        render(p)
        shots.append(p)
        grid(shots, 7, os.path.join(LOOK, name + "_views.png"))
    for o in s.objects:
        o.hide_render = False
    # the sheet: new (this build), v2, v1, from the market camera's angle
    s.render.resolution_x, s.render.resolution_y = 1800, 620
    for o in list(s.objects):
        if o.type == "MESH" and o.name not in built:
            bpy.data.objects.remove(o)
    rows = [("new", OUT, img), ("v2", os.path.join(ART, "retired_v2"), None), ("v1", os.path.join(ART, "retired_v1"), None)]
    for r, (label, folder, im) in enumerate(rows):
        if im is None:
            im = bpy.data.images.load(os.path.join(folder, "goods_palette.png"), check_existing=False)
        m = unlit_mat(im, "unlit_" + label)
        for k, name in enumerate(ORDER):
            path = os.path.join(folder, name + ".glb")
            if not os.path.exists(path):
                continue
            before = set(bpy.data.objects)
            bpy.ops.import_scene.gltf(filepath=path)
            for o in set(bpy.data.objects) - before:
                if o.type == "MESH":
                    o.data.materials.clear()
                    o.data.materials.append(m)
                if o.parent is None:
                    o.location = Vector((k * 1.6 - 7.2, 0, -1.75 * r))
    for name, ob in built.items():
        ob.hide_render = True
    a = math.radians(14)
    cam_at((0, -40 * math.cos(a), 40 * math.sin(a) - 1.4), (0, 0, -1.4), ortho=18.0)
    render(os.path.join(LOOK, "goods_sheet.png"))


main()
