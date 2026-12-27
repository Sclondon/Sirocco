# A house ship beside its sheet, and its other sides under them (tools/scene_look.py made the pictures):
#   python tools/scene_compare.py <sheet picture> <look dir>
# writes <look dir>/compare.png. Needs Pillow (ai3d's venv python has it).
import os, sys
from PIL import Image

sheet, d = sys.argv[1:3]


def pic(name, w):
    i = Image.open(os.path.join(d, name + ".png")).convert("RGBA")
    b = Image.new("RGBA", i.size, (150, 146, 138, 255))
    b.alpha_composite(i)
    return b.convert("RGB").resize((w, round(i.height * w / i.width)), Image.LANCZOS)


s = Image.open(sheet).convert("RGB")
s = s.resize((1000, round(s.height * 1000 / s.width)), Image.LANCZOS)
out = Image.new("RGB", (2000, 562 + 2 * 375), (150, 146, 138))
out.paste(s, (0, 0))
out.paste(pic("sheet", 1000), (1000, 0))
for i, n in enumerate(["side", "front", "back", "top", "below", "quarter"]):
    out.paste(pic(n, 666), (i % 3 * 667, 562 + i // 3 * 375))
out.save(os.path.join(d, "compare.png"))
print("COMPARE", d)
