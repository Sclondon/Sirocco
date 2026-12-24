# A painted ship in its sheet's five views (for tools/ship_compare.py):
#   blender -b <art>/<name>_painted.blend --python tools/ship_painted.py -- <build module, e.g. build_lancer> <out dir>
import bpy, importlib, os, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ship_parts as sp

mod, out = sys.argv[sys.argv.index("--") + 1:][:2]
m = importlib.import_module(mod)
for o in list(bpy.context.scene.objects):
    if o.name.startswith("VentGlow"):
        o.hide_render = True
for mat in bpy.data.materials:      # (the workbench draws the active picture)
    if mat.use_nodes:
        for n in mat.node_tree.nodes:
            if n.type == "TEX_IMAGE" and n.image and n.image.name.endswith("_color"):
                mat.node_tree.nodes.active = n
real = bpy.types.View3DShading
sc = bpy.context.scene
render = bpy.ops.render.render


def textured(**kw):
    sc.display.shading.color_type = "TEXTURE"
    sc.display.shading.show_cavity = False
    sc.display.shading.show_specular_highlight = False
    sc.view_settings.view_transform = "Standard"
    sc.view_settings.exposure = 0.55
    return render(**kw)


sp.bpy = type("B", (), {"ops": type("O", (), {"render": type("R", (), {"render": staticmethod(textured)})}), "context": bpy.context, "data": bpy.data})
sp.look(out, m.VIEWS)
