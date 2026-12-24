# The painted ship in its sheet's views (then tools/ship_compare.py), and an odd view from close behind:
#   blender -b <name>_painted.blend --python tools/ship_look.py -- <build module> <out dir>
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import importlib
import ship_parts as sp

mod, out = sys.argv[sys.argv.index("--") + 1:][:2]
m = importlib.import_module(mod)
for o in bpy.data.objects:
    if o.name.startswith(("VentGlow", "Leg")):
        o.hide_render = True
views = dict(m.LOOK)
sp.look(out, views, paint=True)
