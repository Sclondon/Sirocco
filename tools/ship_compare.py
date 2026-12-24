# A ship built from a sheet beside that sheet (a build script's `--look <dir>` pictures, 2x the sheet's pixels):
#   python tools/ship_compare.py <views dir> <look dir> [zoom] [view,view]
# writes <look dir>/compare.png (sheet left, model right, one row a view) and overlay.png (the model at 55% over the
# sheet). Needs Pillow (ai3d's venv python has it).
import os, sys
from PIL import Image

V, D = sys.argv[1:3]
Z = float(sys.argv[3]) if len(sys.argv) > 3 else 1.0
names = sys.argv[4].split(",") if len(sys.argv) > 4 else ["front", "left", "top", "right", "back"]
rows, over = [], []
for n in names:
    a = Image.open(os.path.join(V, n + ".png")).convert("RGBA")
    b = Image.open(os.path.join(D, "m_%s.png" % n)).convert("RGBA")
    size = (round(a.width * Z), round(a.height * Z))
    a, b = a.resize(size, Image.LANCZOS), b.resize(size, Image.LANCZOS)
    r = Image.new("RGBA", (size[0] * 2 + 12, size[1] + 10), (205, 205, 208, 255))
    r.alpha_composite(a, (0, 5))
    r.alpha_composite(b, (size[0] + 12, 5))
    rows.append(r)
    o = Image.new("RGBA", (size[0], size[1] + 10), (205, 205, 208, 255))
    o.alpha_composite(a, (0, 5))
    f = b.copy()
    f.putalpha(b.getchannel("A").point(lambda x: int(x * 0.55)))
    o.alpha_composite(f, (0, 5))
    over.append(o)
for rs, nm in ((rows, "compare"), (over, "overlay")):
    im = Image.new("RGB", (max(r.width for r in rs), sum(r.height for r in rs)), (60, 60, 64))
    y = 0
    for r in rs:
        im.paste(r.convert("RGB"), (0, y))
        y += r.height
    im.save(os.path.join(D, nm + ".png"))
print("COMPARE", D)
