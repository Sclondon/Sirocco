# Pictures of a ship built from ONE painted view (the great houses' sheets), for checking it against the painting:
# look() renders it through the painting's own camera (worked out by a fit; see build_karst.py's CAM) and from the
# right, front, back, top and below. Then
#   python tools/sheet_look.py <sheet.png> <look dir> [x0 y0 x1 y1]
# writes <look dir>/beside.png (the painting's crop, the model) and over.png (the model at half strength over it).
#   blender -b <ship>_painted.blend --python tools/sheet_look.py -- <build module> <look dir>     the painted model
import math, os, sys


def look(out, cam, s0, k, hide=("Leg",), paint=False, size=1.0):
    """cam: f, at (u, y = s0 - s, h), rot (a rotation vector: rows right, down, ahead), size of the picture in px, h0 the
    height that is the model's z = 0; all in the build script's units of k metres."""
    import bpy
    from mathutils import Matrix, Vector
    os.makedirs(out, exist_ok=True)
    sc = bpy.context.scene
    hid = [o for o in sc.objects if o.name.startswith(hide)]
    for o in hid:
        o.hide_render = True
    sc.render.engine = "BLENDER_WORKBENCH"
    sh = sc.display.shading
    sh.light = "STUDIO"
    sh.color_type = "TEXTURE" if paint else "MATERIAL"
    sh.show_cavity = not paint
    sh.cavity_type = "BOTH"
    if paint:                       # its own maps under a high sun from the right and a sky, glow and sheen as they are
        sc.render.engine = "BLENDER_EEVEE_NEXT"
        sc.view_settings.view_transform = "Standard"
        wo = bpy.data.worlds.new("look")
        wo.use_nodes = True
        next(n for n in wo.node_tree.nodes if n.type == "BACKGROUND").inputs[0].default_value = (0.62, 0.60, 0.56, 1)
        sc.world = wo
        cr = Matrix.Rotation(Vector(cam["rot"]).length, 3, Vector(cam["rot"]))
        right, down, ahead = (Vector(v) for v in cr)
        for d, e in ((right * 0.45 - down * 1.0 - ahead * 0.35, 3.2), (-right - ahead * 0.6, 0.9)):
            la = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
            la.data.energy = e
            la.rotation_euler = d.to_track_quat("Z", "Y").to_euler()
            sc.collection.objects.link(la)
    sc.render.film_transparent = True
    co = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(co)
    sc.camera = co
    co.data.clip_start, co.data.clip_end = 0.1, 200
    w, h = cam["size"]
    sc.render.resolution_x, sc.render.resolution_y = int(w * size), int(h * size)
    co.data.sensor_fit = "HORIZONTAL"
    co.data.sensor_width = 36.0
    co.data.lens = cam["f"] / w * 36.0
    r = Vector(cam["rot"])
    m = Matrix.Rotation(r.length, 3, r)             # world -> (right, down, ahead)
    x, d, a = (Vector(v) for v in m)
    co.matrix_world = Matrix((x, -d, -a)).transposed().to_4x4()
    u, y, hh = cam["at"]
    co.location = Vector((u, y, hh - cam["h0"])) * k
    sc.render.filepath = os.path.join(out, "sheet.png")
    bpy.ops.render.render(write_still=True)
    lo, hi = Vector((1e9,) * 3), Vector((-1e9,) * 3)
    for o in sc.objects:
        if o.type == "MESH" and o not in hid:
            for v in o.data.vertices:
                p = o.matrix_world @ v.co
                lo, hi = Vector(map(min, lo, p)), Vector(map(max, hi, p))
    c, e = (lo + hi) / 2, hi - lo
    co.data.type = "ORTHO"
    co.data.sensor_fit = "AUTO"
    for name, z, up, a, b in (("right", (1, 0, 0), (0, 0, 1), e.y, e.z), ("front", (0, 1, 0), (0, 0, 1), e.x, e.z), ("back", (0, -1, 0), (0, 0, 1), e.x, e.z),
                              ("top", (0, 0, 1), (1, 0, 0), e.y, e.x), ("below", (0, 0, -1), (1, 0, 0), e.y, e.x)):
        z = Vector(z)
        x = Vector(up).cross(z)
        co.matrix_world = Matrix((x, z.cross(x), z)).transposed().to_4x4()
        co.location = c + z * 60
        ppm = min(1600 / a, 900 / b)
        sc.render.resolution_x, sc.render.resolution_y = int(a * ppm) + 20, int(b * ppm) + 20
        co.data.ortho_scale = max(a, b) + 20 / ppm
        sc.render.filepath = os.path.join(out, name + ".png")
        bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(co)
    for o in hid:
        o.hide_render = False
    print("LOOK", out)


if __name__ == "__main__":
    if "--" in sys.argv:
        A = sys.argv[sys.argv.index("--") + 1:]
        sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
        b = __import__(A[0])
        look(A[1], b.CAM, b.S0, b.K, hide=("Leg", "VentGlow"), paint=True)
    else:
        from PIL import Image
        src, d = sys.argv[1:3]
        a = Image.open(src).convert("RGB")
        b = Image.open(os.path.join(d, "sheet.png")).convert("RGBA").resize(a.size, Image.LANCZOS)
        bx = tuple(int(v) for v in sys.argv[3:7]) if len(sys.argv) > 6 else (0, 0) + a.size
        g = Image.new("RGB", a.size, (150, 145, 135))
        g.paste(b, (0, 0), b)
        a2, g2 = a.crop(bx), g.crop(bx)
        w = 1500 / a2.width
        s = (1500, int(a2.height * w))
        im = Image.new("RGB", (1500, s[1] * 2 + 8))
        im.paste(a2.resize(s, Image.LANCZOS), (0, 0))
        im.paste(g2.resize(s, Image.LANCZOS), (0, s[1] + 8))
        im.save(os.path.join(d, "beside.png"))
        o = a.copy()
        h = b.copy()
        h.putalpha(b.getchannel("A").point(lambda v: int(v * 0.5)))
        o.paste(h, (0, 0), h)
        o.crop(bx).resize(s, Image.LANCZOS).save(os.path.join(d, "over.png"))
        print("BESIDE", d)
