# Crop each carrier fighter out of the concept sheet and cut it from the background and its drop shadow.
#   <ai3d hunyuan3d21 venv python> tools/cut_fighters.py [name...]      (names in tools/fighters.py; default all)
# Out: art/ship/fighters/<name>/<name>_view.png: RGBA, tight, on a square with a margin, the generator's input and the
#      picture build_fighter.py projects back on as the colour.
# The background is the sheet's light grey; the shadow is a soft neutral grey under each craft. A pixel is the craft
# when it is far from the background colour AND (dark-outlined, coloured, or well away from grey): tan paint has
# chroma, and the grey metal parts are darker than any shadow and sit inside the outline, so holes are filled.
import os, sys
import numpy as np
from PIL import Image
from scipy import ndimage

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from fighters import FIGHTERS, SHEET

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
S = 1024


def cut(name):
    cfg = FIGHTERS[name]
    sheet = np.asarray(Image.open(os.path.join(ROOT, SHEET)).convert("RGB")).astype(np.float32)
    x0, y0, x1, y1 = cfg["box"]
    rgb = sheet[y0:y1, x0:x1]
    border = np.concatenate([sheet[4:20].reshape(-1, 3), sheet[:, 4:20].reshape(-1, 3)])
    bg = np.median(border, axis=0)
    diff = np.abs(rgb - bg).max(axis=2)
    chroma = rgb.max(axis=2) - rgb.min(axis=2)
    lum = rgb.mean(axis=2)
    # shadow: neutral and mid-grey; craft: chroma, or dark (outlines, metal), or a bright glow
    craft = (diff > 14) & ((chroma > 18) | (lum < 120) | (lum > bg.mean() + 10))
    craft = ndimage.binary_closing(craft, iterations=3)
    craft = ndimage.binary_fill_holes(craft)
    craft = ndimage.binary_opening(craft, iterations=1)
    lab, n = ndimage.label(craft)
    sizes = ndimage.sum(craft, lab, range(1, n + 1))
    keep = 1 + np.where(sizes > max(300, sizes.max() * 0.002))[0]
    craft = np.isin(lab, keep)
    ys, xs = np.where(craft)
    rgb, craft = rgb[ys.min():ys.max() + 1, xs.min():xs.max() + 1], craft[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
    h, w = craft.shape
    k = S * 0.88 / max(h, w)
    img = np.zeros((h, w, 4), np.uint8)
    img[..., :3] = np.clip(rgb, 0, 255)
    img[..., 3] = craft * 255
    im = Image.fromarray(img).resize((max(1, round(w * k)), max(1, round(h * k))), Image.LANCZOS)
    out = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    out.paste(im, ((S - im.width) // 2, (S - im.height) // 2))
    d = os.path.join(ROOT, "art", "ship", "fighters", name)
    os.makedirs(d, exist_ok=True)
    out.save(os.path.join(d, name + "_view.png"))
    print("CUT", name, out.size, "craft px", int(craft.sum()))


for n in (sys.argv[1:] or list(FIGHTERS)):
    cut(n)
