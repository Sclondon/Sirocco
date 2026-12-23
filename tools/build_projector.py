"""Builds the notice projector: a small device hanging from the top edge of the screen, centred, that projects the
flight's notices as little holograms (the user, 2026-12-23: "The only thing up top should be a little projector model,
and it projects little hologram popup notifications, for any of the world notifications"). Same family as the flight
console (tools/build_console_v4.py, af50922ea7bbf7e3d's): the same materials, light and bake, drawn in the game by the
console's one unshaded shader (shaders/console.gdshader).

    blender -b --factory-startup --python tools/build_projector.py [-- --no-bake] [--samples N] [--look <dir>]

Writes assets/models/projector.glb, assets/console/projector_atlas.png and art/console/projector.blend.

Blender: Z up, the viewer toward -Y. A bronze bracket at the top (it runs off the screen's top edge), a short neck,
a pale ceramic pod wider than tall with a bronze band round it and two small fins each side, and under it a bronze
bezel round a dark glass lens pointing down into the view. The camera the game draws it with is in the glb
(ProjectorEye): a little below, looking up LOOK_UP degrees, FRAME wide at the aspect ASPECT.
Parts: Bracket, Neck, Pod, Band, Fins, Bezel, LensGlow (the glass: the game adds its light), ProjectorEye.
Materials in the glb: "ceramic" and "bronze" (one atlas).
"""
import bpy
import bmesh
import math
import os
import sys
from mathutils import Vector, Matrix

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, ".."))
GLB = os.path.join(ROOT, "assets", "models", "projector.glb")
ATLAS = os.path.join(ROOT, "assets", "console", "projector_atlas.png")
BLEND = os.path.join(ROOT, "art", "console", "projector.blend")
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
BAKE = "--no-bake" not in ARGS
SAMPLES = int(ARGS[ARGS.index("--samples") + 1]) if "--samples" in ARGS else 64
LOOK = ARGS[ARGS.index("--look") + 1] if "--look" in ARGS else ""
ATLAS_SIZE = 256

# the view (shared with the game: the camera is in the glb)
LOOK_UP = 12.0       # degrees the camera looks up at it
CAM_DIST = 8.0
CAM_AT = (0.0, 0.0, 0.12)
FRAME = 2.1          # metres across at CAM_AT's distance
ASPECT = 2.0         # width over height (the game reads it from the camera)
POD_X = 1.45         # the pod is this much wider than deep

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
coll = scene.collection


# ---------------------------------------------------------------- materials (as the console's, for the bake only)

def _mix(nt, a, b, fac):
    m = nt.nodes.new("ShaderNodeMix")
    m.data_type = "RGBA"
    for slot, v in (("A", a), ("B", b)):
        if isinstance(v, tuple):
            m.inputs[slot].default_value = (*v, 1)
        else:
            nt.links.new(v, m.inputs[slot])
    if isinstance(fac, float):
        m.inputs["Factor"].default_value = fac
    else:
        nt.links.new(fac, m.inputs["Factor"])
    return m.outputs["Result"]


def _noise(nt, scale, detail, lo, hi):
    n = nt.nodes.new("ShaderNodeTexNoise")
    n.inputs["Scale"].default_value = scale
    n.inputs["Detail"].default_value = detail
    r = nt.nodes.new("ShaderNodeMapRange")
    r.inputs["From Min"].default_value = lo
    r.inputs["From Max"].default_value = hi
    r.clamp = True
    nt.links.new(n.outputs["Fac"], r.inputs["Value"])
    return r.outputs["Result"]


def _edges(nt, width):
    bev = nt.nodes.new("ShaderNodeBevel")
    bev.inputs["Radius"].default_value = width
    bev.samples = 8
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    dot = nt.nodes.new("ShaderNodeVectorMath")
    dot.operation = "DOT_PRODUCT"
    nt.links.new(bev.outputs["Normal"], dot.inputs[0])
    nt.links.new(geo.outputs["Normal"], dot.inputs[1])
    r = nt.nodes.new("ShaderNodeMapRange")
    r.inputs["From Min"].default_value = 0.99
    r.inputs["From Max"].default_value = 0.88
    r.clamp = True
    nt.links.new(dot.outputs["Value"], r.inputs["Value"])
    return r.outputs["Result"]


def _cavity(nt, dist):
    ao = nt.nodes.new("ShaderNodeAmbientOcclusion")
    ao.inputs["Distance"].default_value = dist
    ao.samples = 16
    inv = nt.nodes.new("ShaderNodeMath")
    inv.operation = "SUBTRACT"
    inv.inputs[0].default_value = 1.0
    nt.links.new(ao.outputs["AO"], inv.inputs[1])
    r = nt.nodes.new("ShaderNodeMapRange")
    r.inputs["From Max"].default_value = 0.45
    r.clamp = True
    nt.links.new(inv.outputs[0], r.inputs["Value"])
    return r.outputs["Result"]


def surface(name, base, worn=None, grime=None, metal=0.0, rough=0.6, noise=6.0, edge_w=0.03, cavity=0.35):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Metallic"].default_value = metal
    b.inputs["Roughness"].default_value = rough
    if metal == 0.0:
        b.inputs["Specular IOR Level"].default_value = 0.12
    col = _mix(nt, base, tuple(c * 0.82 for c in base), _noise(nt, noise * 3, 6, 0.3, 0.7))
    if grime:
        col = _mix(nt, col, grime, _cavity(nt, cavity))
    if worn:
        col = _mix(nt, col, worn, _edges(nt, edge_w))
    nt.links.new(col, b.inputs["Base Color"])
    return mat


# the console's own numbers (build_console_v4.py M), edge wear scaled to this smaller piece
M = {
    "ceramic": surface("ceramic", (0.74, 0.59, 0.39), worn=(0.36, 0.23, 0.12), grime=(0.16, 0.09, 0.04),
                       rough=0.7, noise=2.5, edge_w=0.04, cavity=0.3),
    "ceramic_d": surface("ceramic_d", (0.13, 0.085, 0.05), grime=(0.03, 0.02, 0.012), rough=0.85, noise=5.0),
    "bronze": surface("bronze", (0.38, 0.22, 0.095), worn=(0.80, 0.55, 0.29), grime=(0.03, 0.02, 0.012), metal=1.0,
                      rough=0.3, noise=8.0, edge_w=0.015, cavity=0.08),
    "glass_d": surface("glass_d", (0.01, 0.009, 0.008), rough=0.15, noise=12.0),
}
BRONZE_KEYS = {"bronze", "glass_d"}
_mi = {}


# ---------------------------------------------------------------- geometry (closed, wound outward)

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


def revolve(bm, prof, seg, M_, key, sx=1.0):
    """About the frame's Z: prof [(r, z)] from tip (r 0) to tip (r 0); sx stretches it along X."""
    rings = []
    for r, z in prof:
        if r < 1e-7:
            rings.append([bm.verts.new(M_ @ Vector((0, 0, z)))])
        else:
            rings.append([bm.verts.new(M_ @ Vector((sx * r * math.cos(2 * math.pi * i / seg), r * math.sin(2 * math.pi * i / seg), z)))
                          for i in range(seg)])
    fs = []
    for j in range(len(prof) - 1):
        a, b = rings[j], rings[j + 1]
        for i in range(seg):
            i2 = (i + 1) % seg
            if len(a) == 1:
                fs.append(bm.faces.new((a[0], b[i2], b[i])))
            elif len(b) == 1:
                fs.append(bm.faces.new((a[i], a[i2], b[0])))
            else:
                fs.append(bm.faces.new((a[i], a[i2], b[i2], b[i])))
    tag(fs, key)
    outward(bm, fs)
    return fs


def ring_sweep(bm, M_, loop, prof, key):
    """The closed profile [(d out from the loop, w)] carried round the closed loop [(u, v)] in the frame M_."""
    n = len(loop)
    rings = []
    for i in range(n):
        p0, p1 = Vector(loop[i - 1]), Vector(loop[(i + 1) % n])
        t = (p1 - p0).normalized()
        out = Vector((t.y, -t.x))
        u, v = loop[i]
        rings.append([bm.verts.new(M_ @ Vector((u + out.x * d, v + out.y * d, w))) for d, w in prof])
    m = len(prof)
    fs = []
    for i in range(n):
        a, b = rings[i], rings[(i + 1) % n]
        for j in range(m):
            fs.append(bm.faces.new((a[j], b[j], b[(j + 1) % m], a[(j + 1) % m])))
    tag(fs, key)
    outward(bm, fs)
    return fs


def prism(bm, M_, poly, w0, w1, key):
    a = [bm.verts.new(M_ @ Vector((u, v, w0))) for u, v in poly]
    b = [bm.verts.new(M_ @ Vector((u, v, w1))) for u, v in poly]
    caps = [bm.faces.new(list(reversed(a))), bm.faces.new(b)]
    n = len(poly)
    sides = [bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i])) for i in range(n)]
    res = bmesh.ops.triangulate(bm, faces=caps, quad_method="BEAUTY", ngon_method="EAR_CLIP")
    fs = list(res["faces"]) + sides
    tag(fs, key)
    outward(bm, fs)
    return fs


def blob(hu, hv, n=4.0, count=24):
    pts = []
    for i in range(count):
        t = 2 * math.pi * i / count
        c, s = math.cos(t), math.sin(t)
        pts.append((hu * math.copysign(abs(c) ** (2 / n), c), hv * math.copysign(abs(s) ** (2 / n), s)))
    return pts


def make(name, build, parent=None, smooth=40.0):
    _mi.clear()
    bm = bmesh.new()
    build(bm)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for key, i in sorted(_mi.items(), key=lambda kv: kv[1]):
        me.materials.append(M[key])
    for p in me.polygons:
        p.use_smooth = True
    me.set_sharp_from_angle(angle=math.radians(smooth))
    ob = bpy.data.objects.new(name, me)
    coll.objects.link(ob)
    if parent is not None:
        ob.parent = parent
    return ob


def bevel(ob, width, segments=2, angle=35.0):
    mod = ob.modifiers.new("bevel", "BEVEL")
    mod.width = width
    mod.segments = segments
    mod.limit_method = "ANGLE"
    mod.angle_limit = math.radians(angle)
    for o in bpy.context.selected_objects:
        o.select_set(False)
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    bpy.ops.object.modifier_apply(modifier="bevel")


# ---------------------------------------------------------------- the device

root = bpy.data.objects.new("Projector", None)
coll.objects.link(root)
I = Matrix.Identity(4)

# the bracket: a bronze plate under the ceiling, off the top of the screen, a ceramic block on it
br = make("Bracket", lambda bm: (prism(bm, I, blob(0.62, 0.3, 5.0, 28), 0.64, 0.74, "bronze"),
                                 prism(bm, I, blob(0.48, 0.24, 5.0, 28), 0.74, 1.2, "ceramic")), root)
bevel(br, 0.025, 2, 40)
make("Neck", lambda bm: (revolve(bm, [(0, 0.3), (0.13, 0.3), (0.13, 0.4), (0.09, 0.44), (0.09, 0.58), (0.15, 0.6),
                                      (0.15, 0.66), (0, 0.66)], 24, I, "bronze")), root)
# the pod: a pale ceramic lozenge, flat under for the lens
POD = [(0, -0.12), (0.3, -0.12), (0.4, -0.08), (0.5, 0.0), (0.56, 0.09), (0.575, 0.18), (0.55, 0.26), (0.47, 0.33),
       (0.33, 0.37), (0, 0.38)]
make("Pod", lambda bm: revolve(bm, POD, 48, I, "ceramic", POD_X), root)
# a bronze band round its widest
band_loop = [(0.575 * POD_X * math.cos(2 * math.pi * i / 64), 0.575 * math.sin(2 * math.pi * i / 64)) for i in range(64)]
make("Band", lambda bm: ring_sweep(bm, Matrix.Translation((0, 0, 0.17)), band_loop,
                                   [(-0.03, -0.035), (-0.03, 0.035), (0.012, 0.03), (0.02, 0.0), (0.012, -0.03)], "bronze"), root)


def _fins(bm):
    for s in (-1, 1):
        for k, z in enumerate((0.06, 0.2)):
            x0 = s * (0.56 * POD_X - 0.06)
            x1 = s * (0.56 * POD_X + 0.11 - k * 0.03)
            poly = [(min(x0, x1), -0.05), (max(x0, x1), -0.05), (max(x0, x1), 0.05), (min(x0, x1), 0.05)]
            prism(bm, I, poly, z - 0.022, z + 0.022, "bronze")


fins = make("Fins", _fins, root)
bevel(fins, 0.008, 1, 40)
# the lens: a bronze bezel and a dark glass dome looking down
lens_loop = [(0.3 * math.cos(2 * math.pi * i / 40), 0.3 * math.sin(2 * math.pi * i / 40)) for i in range(40)]
make("Bezel", lambda bm: ring_sweep(bm, Matrix.Translation((0, 0, -0.1)), lens_loop,
                                    [(-0.04, 0.03), (-0.04, -0.07), (0.0, -0.1), (0.06, -0.08), (0.08, -0.02), (0.06, 0.03)],
                                    "bronze"), root)
make("LensGlow", lambda bm: revolve(bm, [(0, -0.09), (0.27, -0.09), (0.265, -0.15), (0.22, -0.21), (0.13, -0.25),
                                         (0, -0.262)], 32, I, "glass_d"), root)

every = [o for o in bpy.data.objects if o.type == "MESH"]


# ---------------------------------------------------------------- checks

def _same_way(e):
    if len(e.link_faces) != 2:
        return False
    a, b = e.verts
    dirs = []
    for f in e.link_faces:
        vs = list(f.verts)
        i = vs.index(a)
        dirs.append(vs[(i + 1) % len(vs)] is b)
    return dirs[0] == dirs[1]


bad = opened = 0
for ob in every:
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    seen = set()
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
        if any(not e.is_manifold for g in isl for e in g.edges):
            opened += 1
            print("CHECK open", ob.name)
        elif signed_volume(isl) < 0 or any(_same_way(e) for g in isl for e in g.edges):
            bad += 1
            print("CHECK inside-out", ob.name)
    bm.free()
print("INSIDE-OUT total", bad, "open", opened)

# ---------------------------------------------------------------- the camera the game draws it with
d = Vector((0.0, -math.cos(math.radians(LOOK_UP)), -math.sin(math.radians(LOOK_UP))))  # toward the camera
cam_data = bpy.data.cameras.new("ProjectorEye")
cam_data.sensor_fit = "HORIZONTAL"
cam_data.sensor_width = 36.0
cam_data.lens = 18.0 / (FRAME / 2 / CAM_DIST)
cam_data.clip_start = 2.0
cam_data.clip_end = 20.0
cam = bpy.data.objects.new("ProjectorEye", cam_data)
coll.objects.link(cam)
cam.location = Vector(CAM_AT) + d * CAM_DIST
cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
scene.camera = cam
scene.render.resolution_x, scene.render.resolution_y = 600, int(600 / ASPECT)

# ---------------------------------------------------------------- one small atlas, baked as the console's
bpy.ops.object.select_all(action="DESELECT")
for o in every:
    o.select_set(True)
bpy.context.view_layer.objects.active = every[0]
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.01, area_weight=0.0, scale_to_bounds=False)
bpy.ops.object.mode_set(mode="OBJECT")
cam_pos = cam.location.copy()
for o in every:  # faces turned from the camera (the bracket's top, the pod's back) get little room
    uv = o.data.uv_layers.active.data
    mw = o.matrix_world
    for p in o.data.polygons:
        n = (mw.to_3x3() @ p.normal).normalized()
        c = mw @ p.center
        if n.dot((cam_pos - c).normalized()) < -0.05:
            cc = sum((uv[i].uv for i in p.loop_indices), Vector((0.0, 0.0))) / len(p.loop_indices)
            for i in p.loop_indices:
                uv[i].uv = cc + (uv[i].uv - cc) * 0.1
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.pack_islands(margin=0.008, rotate=True)
bpy.ops.object.mode_set(mode="OBJECT")

img = bpy.data.images.new("projector_atlas", ATLAS_SIZE, ATLAS_SIZE, alpha=False)
img.generated_color = (0.3, 0.22, 0.14, 1)
for mat in M.values():
    nt = mat.node_tree
    node = nt.nodes.new("ShaderNodeTexImage")
    node.image = img
    for n in nt.nodes:
        n.select = False
    node.select = True
    nt.nodes.active = node

if BAKE:
    scene.render.engine = "CYCLES"
    scene.cycles.samples = SAMPLES
    scene.cycles.device = "CPU"
    try:
        prefs = bpy.context.preferences.addons["cycles"].preferences
        prefs.compute_device_type = "OPTIX"
        prefs.get_devices()
        for dv in prefs.devices:
            dv.use = True
        scene.cycles.device = "GPU"
    except Exception as ex:
        print("no GPU bake:", ex)
    w = bpy.data.worlds.new("bake_sky")  # the console's sky: cool and dim overhead, warm low
    scene.world = w
    w.use_nodes = True
    nt = w.node_tree
    bg = next(n for n in nt.nodes if n.type == "BACKGROUND")
    tc = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(tc.outputs["Generated"], sep.inputs[0])
    mp = nt.nodes.new("ShaderNodeMapRange")
    mp.inputs["From Min"].default_value = -1.0
    mp.inputs["From Max"].default_value = 1.0
    nt.links.new(sep.outputs["Z"], mp.inputs["Value"])
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    els = ramp.color_ramp.elements
    els[0].color = (0.02, 0.015, 0.01, 1)
    els[1].color = (0.55, 0.5, 0.48, 1)
    e = els.new(0.55)
    e.color = (0.2, 0.15, 0.1, 1)
    nt.links.new(mp.outputs[0], ramp.inputs[0])
    nt.links.new(ramp.outputs[0], bg.inputs["Color"])
    bg.inputs["Strength"].default_value = 0.5
    sun_data = bpy.data.lights.new("sun", "SUN")
    sun_data.energy = 2.4
    sun_data.angle = math.radians(5)
    sun_data.color = (1.0, 0.95, 0.88)
    sun = bpy.data.objects.new("BakeSun", sun_data)
    coll.objects.link(sun)
    L = Vector((-0.72, -0.55, 0.6)).normalized()  # the console's sun, a little lower: the pod is seen from below
    sun.rotation_euler = L.to_track_quat("Z", "Y").to_euler()
    for o in every:
        o.cycles.shadow_terminator_geometry_offset = 0.6
        o.cycles.shadow_terminator_offset = 0.15
    bpy.ops.object.select_all(action="DESELECT")
    for o in every:
        o.select_set(True)
    bpy.context.view_layer.objects.active = every[0]
    print("BAKE", flush=True)
    bpy.ops.object.bake(type="COMBINED", pass_filter={"DIRECT", "INDIRECT", "DIFFUSE", "GLOSSY", "EMIT"},
                        use_clear=True, margin=4)
    os.makedirs(os.path.dirname(ATLAS), exist_ok=True)
    img.filepath_raw = ATLAS
    img.file_format = "PNG"
    img.save()
    bpy.data.objects.remove(sun, do_unlink=True)
    print("baked", ATLAS)

# ---------------------------------------------------------------- the glb
final = {}
for name in ("ceramic", "bronze"):
    fm = bpy.data.materials.new(name + "_out")
    fm.use_nodes = True
    bsdf = next(n for n in fm.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    if os.path.exists(ATLAS):
        tex = fm.node_tree.nodes.new("ShaderNodeTexImage")
        tex.image = bpy.data.images.load(ATLAS, check_existing=True)
        fm.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    final[name] = fm
for o in every:
    me = o.data
    keys = [m.name for m in me.materials]
    idx = [1 if k in BRONZE_KEYS else 0 for k in keys]
    for p in me.polygons:
        p.material_index = idx[p.material_index] if p.material_index < len(idx) else 0
    me.materials.clear()
    me.materials.append(final["ceramic"])
    me.materials.append(final["bronze"])
for m in M.values():
    m.use_fake_user = True
    m.name = "bake_" + m.name
final["ceramic"].name = "ceramic"
final["bronze"].name = "bronze"
os.makedirs(os.path.dirname(GLB), exist_ok=True)
os.makedirs(os.path.dirname(BLEND), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=GLB, export_format="GLB", export_materials="EXPORT", export_image_format="NONE",
                          export_apply=True, export_yup=True, use_selection=False, export_cameras=True, export_lights=False)
bpy.ops.wm.save_as_mainfile(filepath=BLEND)
tris = 0
for o in every:
    o.data.calc_loop_triangles()
    tris += len(o.data.loop_triangles)
print("PROJECTOR triangles", tris, "lens %.2f" % cam_data.lens)

if LOOK:
    os.makedirs(LOOK, exist_ok=True)
    look = bpy.data.materials.new("look")
    look.use_nodes = True
    nt = look.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    outn = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(ATLAS, check_existing=True)
    nt.links.new(tex.outputs["Color"], em.inputs["Color"])
    nt.links.new(em.outputs["Emission"], outn.inputs["Surface"])
    look.use_backface_culling = True
    for o in every:
        for i in range(len(o.data.materials)):
            o.data.materials[i] = look
    scene.render.engine = "BLENDER_EEVEE_NEXT"
    scene.view_settings.view_transform = "Standard"
    wl = bpy.data.worlds.new("look_bg")
    wl.use_nodes = True
    next(n for n in wl.node_tree.nodes if n.type == "BACKGROUND").inputs["Color"].default_value = (0.25, 0.1, 0.3, 1)
    scene.world = wl
    scene.render.filepath = os.path.join(LOOK, "projector_game.png")
    bpy.ops.render.render(write_still=True)
    view = bpy.data.objects.new("view", bpy.data.cameras.new("view"))
    coll.objects.link(view)
    scene.camera = view
    scene.render.resolution_x, scene.render.resolution_y = 700, 500
    target = Vector((0, 0, 0.2))
    for nm, at in (("left", (-5, -3, 0.5)), ("right", (5, -3, 0.5)), ("back", (0, 5, 0.6)), ("below", (0.3, -1.5, -4)),
                   ("above", (0, -2, 5))):
        view.location = at
        view.rotation_euler = (target - Vector(at)).to_track_quat("-Z", "Y").to_euler()
        view.data.lens = 50
        scene.render.filepath = os.path.join(LOOK, "projector_%s.png" % nm)
        bpy.ops.render.render(write_still=True)
    print("LOOK", LOOK)
