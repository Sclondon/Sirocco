# Print the generator shape's hull profile (half-width, deck and belly heights along the length, scaled to 6 m,
# nose to +Y) that tools/build_player_ship.py's HULL_ST stations were taken from.
#   blender -b --factory-startup --python tools/measure_ship_profile.py -- art/ship/ship_gen_raw.glb
import bpy, sys
import numpy as np
src = sys.argv[sys.argv.index("--") + 1]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
ms = [o for o in bpy.context.scene.objects if o.type == "MESH"]
co = np.concatenate([np.array([(o.matrix_world @ v.co)[:] for v in o.data.vertices]) for o in ms])
lo, hi = co.min(0), co.max(0)
co -= (lo + hi) / 2
co *= 6.0 / (hi[1] - lo[1])
if np.ptp(co[co[:, 1] > 2.64][:, 0]) > np.ptp(co[co[:, 1] < -2.64][:, 0]):
    co[:, :2] *= -1
for y in np.linspace(-2.95, 2.95, 21):
    s = co[np.abs(co[:, 1] - y) < 0.1]
    ax = np.abs(s[:, 0])
    # also: top height near centre line and at x=0.6
    c = s[ax < 0.2]
    m = s[(ax > 0.5) & (ax < 0.8)]
    print("y %5.2f w %.2f zt %.2f zb %.2f | centre zt %.2f zb %.2f | x0.65 zt %.2f zb %.2f" % (
        y, np.percentile(ax, 98), np.percentile(s[:, 2], 98), np.percentile(s[:, 2], 2),
        c[:, 2].max() if len(c) else 0, c[:, 2].min() if len(c) else 0,
        m[:, 2].max() if len(m) else 0, m[:, 2].min() if len(m) else 0))
# x profile at the rear (pods?)
s = co[(co[:, 1] > -2.9) & (co[:, 1] < -2.5)]
for x in np.linspace(0, 1.3, 14):
    t = s[np.abs(np.abs(s[:, 0]) - x) < 0.05]
    if len(t):
        print("rear x %.2f zt %.2f zb %.2f" % (x, t[:, 2].max(), t[:, 2].min()))
