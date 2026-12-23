# Renders a station glb from four sides, above, below and close up (Cycles, a warm key light and a dim fill on black,
# backfaces culled so inside-out faces show as holes), for checking models. If the mesh has a second UV map and a
# detail map is given, it is multiplied over the palette as in the game (station_mat.tres).
#   blender -b --factory-startup -P tools/look_station.py -- <model.glb> <out_dir> <prefix> [detail.png] [house]
import bpy, math, os, sys
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:]
glb, out_dir, prefix = argv[0], argv[1], argv[2]
detail = argv[3] if len(argv) > 3 and argv[3] != "-" else ""
house = argv[4] if len(argv) > 4 else ""
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
os.makedirs(out_dir, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=glb)
meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in meshes)
lo = Vector((1e9,) * 3)
hi = Vector((-1e9,) * 3)
for o in meshes:
    for c in o.bound_box:
        w = o.matrix_world @ Vector(c)
        lo = Vector(map(min, lo, w))
        hi = Vector(map(max, hi, w))
size = (hi - lo).length
print("LOOK %s tris %d bounds %s .. %s" % (prefix, tris, tuple(round(v, 2) for v in lo), tuple(round(v, 2) for v in hi)))

for o in meshes:
    for m in o.data.materials:
        nt = m.node_tree
        bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
        for n in nt.nodes:
            if n.type == "TEX_IMAGE":
                n.interpolation = "Closest"
                if house and n.image and "neutral" in (n.image.filepath + n.image.name):
                    emit = "emit" in n.image.name
                    n.image = bpy.data.images.load(os.path.join(ROOT, "assets", "models", "stations", "palettes",
                                                                house + ("_emit" if emit else "") + ".png"))
        bsdf.inputs["Emission Strength"].default_value = 3.0
        if detail and len(o.data.uv_layers) > 1:
            base_link = bsdf.inputs["Base Color"].links[0]
            src = base_link.from_socket
            uv = nt.nodes.new("ShaderNodeUVMap")
            uv.uv_map = o.data.uv_layers[1].name
            dt = nt.nodes.new("ShaderNodeTexImage")
            dt.image = bpy.data.images.load(detail)
            dt.image.colorspace_settings.name = "sRGB"
            nt.links.new(uv.outputs["UV"], dt.inputs["Vector"])
            mix = nt.nodes.new("ShaderNodeMix")
            mix.data_type = "RGBA"
            mix.blend_type = "MULTIPLY"
            mix.inputs["Factor"].default_value = 1.0
            nt.links.new(src, mix.inputs["A"])
            nt.links.new(dt.outputs["Color"], mix.inputs["B"])
            nt.links.new(mix.outputs["Result"], bsdf.inputs["Base Color"])
        if bsdf.inputs["Alpha"].links:
            nt.links.remove(bsdf.inputs["Alpha"].links[0])
        m.use_backface_culling = True

sc = bpy.context.scene
sc.render.engine = "CYCLES"
sc.cycles.samples = 32
sc.cycles.use_denoising = True
sc.render.resolution_x = 640
sc.render.resolution_y = 640
sc.world = bpy.data.worlds.new("w")
sc.world.use_nodes = True
sc.world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.012, 0.012, 0.018, 1)
sc.view_settings.view_transform = "Standard"
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
sun.data.energy = 4.0
sun.data.color = (1.0, 0.9, 0.75)
sun.rotation_euler = (math.radians(50), 0, math.radians(35))
sc.collection.objects.link(sun)
fill = bpy.data.objects.new("fill", bpy.data.lights.new("fill", "SUN"))
fill.data.energy = 0.6
fill.data.color = (0.6, 0.7, 1.0)
fill.rotation_euler = (math.radians(-120), 0, math.radians(-150))
sc.collection.objects.link(fill)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
sc.collection.objects.link(cam)
sc.camera = cam
cam.data.lens = 50
mid = (lo + hi) / 2
dist = size * 1.35
# glTF -Z forward arrives in Blender as +Y: "front" looks into the basin from +Y
views = [("front", 90, 18), ("right", 0, 18), ("back", -90, 18), ("left", 180, 18), ("above", 90, 80),
         ("below", 90, -60), ("chase", 70, 24)]
for name, az, el in views:
    a, e = math.radians(az), math.radians(el)
    d = dist * (0.55 if name == "chase" else 1.0)
    t = mid + (Vector((0, 4, 0)) if name == "chase" else Vector())
    cam.location = t + Vector((d * math.cos(a) * math.cos(e), d * math.sin(a) * math.cos(e), d * math.sin(e)))
    cam.rotation_euler = (t - cam.location).to_track_quat("-Z", "Y").to_euler()
    sc.render.filepath = os.path.join(out_dir, "%s_%s.png" % (prefix, name))
    bpy.ops.render.render(write_still=True)
print("LOOK DONE")
