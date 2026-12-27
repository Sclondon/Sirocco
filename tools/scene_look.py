# Pictures of a house ship beside its sheet. The house sheets are single painted scenes, not turnarounds, so this stands a
# camera where the painter stood (VIEWS, found by eye against each sheet) and adds the four sides, above and below.
#   from a build script (`--look <dir>`), or on a painted ship:
#   blender -b <ship>_painted.blend --python tools/scene_look.py -- <name> <dir>
# writes <dir>/sheet.png (the painter's view) and front, back, side, top, below, quarter.png. Then
#   python tools/scene_compare.py <sheet picture> <dir>   lays the first beside the sheet, the rest under it.
import bpy, math, os, sys
from mathutils import Matrix, Vector

# the painter's place: degrees round from the starboard beam toward the nose, degrees up, metres off, what it looks at, the
# lens's width in degrees, roll
VIEWS = {
    "nacre": (28, 4, 20, (0, 0.6, -0.4), 44, 0),
    "verdane": (180 + 36, 24, 22, (0, 0.2, 0), 42, -8),
    "aurelline": (180 + 40, 23, 22, (0.6, -0.9, -0.3), 46, 0),
}


def look(out, name, painted=False, only=None):
    os.makedirs(out, exist_ok=True)
    sc = bpy.context.scene
    hid = [o for o in sc.objects if o.name.startswith(("Leg", "VentGlow"))]
    for o in hid:
        o.hide_render = True
    sh = sc.display.shading
    sc.render.engine = "BLENDER_WORKBENCH"
    sh.light = "STUDIO"
    sh.color_type = "TEXTURE" if painted else "MATERIAL"
    sh.show_cavity = not painted
    sh.cavity_type = "BOTH"
    sh.show_shadows = True
    sh.show_specular_highlight = False
    if painted:
        sc.view_settings.view_transform = "Standard"
        sc.view_settings.exposure = 0.85
        for m in bpy.data.materials:       # (workbench draws the active picture)
            if m.use_nodes:
                for n in m.node_tree.nodes:
                    if n.type == "TEX_IMAGE" and n.image and "_color" in n.image.name:
                        m.node_tree.nodes.active = n
    sc.render.film_transparent = True
    sc.render.resolution_x, sc.render.resolution_y = 1200, 675
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.clip_end = 300

    def stand(k, az, el, far, at, wide, roll=0.0):
        a, e = math.radians(az), math.radians(el)
        z = Vector((math.cos(a) * math.cos(e), math.sin(a) * math.cos(e), math.sin(e)))
        x = Vector((0, 0, 1)).cross(z).normalized() if abs(z.z) < 0.99 else Vector((1, 0, 0))
        m = Matrix((x, z.cross(x), z)).transposed() @ Matrix.Rotation(math.radians(roll), 3, "Z")
        cam.matrix_world = Matrix.Translation(Vector(at) + z * far) @ m.to_4x4()
        cam.data.type = "PERSP" if wide else "ORTHO"
        if wide:
            cam.data.angle = math.radians(wide)
        else:
            cam.data.ortho_scale = 27.0 if k in ("top", "below") else 17.0
    shots = {"sheet": VIEWS[name], "side": (0, 0, 60, (0, 0, 0), 0), "front": (90, 0, 60, (0, 0, 0), 0), "back": (-90, 0, 60, (0, 0, 0), 0), "top": (0, 89.99, 60, (0, 0, 0), 0),
             "below": (0, -89.99, 60, (0, 0, 0), 0), "quarter": (-50, 28, 24, (0, 0, 0), 40)}
    for k, v in shots.items():
        if only and k not in only:
            continue
        stand(k, *v)
        sc.render.filepath = os.path.join(out, k + ".png")
        bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(cam)
    for o in hid:
        o.hide_render = False
    print("LOOK", out)


if __name__ == "__main__":
    a = sys.argv[sys.argv.index("--") + 1:]
    look(a[1], a[0], True)
