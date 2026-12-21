# Crop each house ship out of its painted concept sheet and cut it from the sky and desert behind it.
#   <ai3d hunyuan3d21 venv python> tools/cut_houses.py [name...]      (names in tools/house_ships.py; default all)
# Out: art/ship/houses/<name>/<name>_view.png: RGBA on a square with a margin; the generator's input and the
#      picture tools/build_fighter.py projects back on as the colour.
# The sheets are paintings (dust, sky, a second ship behind), so the background goes by rembg (u2net, the same
# remover the shape server uses), then only the biggest piece is kept (drops the far ship and dust specks).
import os, sys
import numpy as np
from PIL import Image
from scipy import ndimage
from rembg import remove, new_session

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from house_ships import HOUSE_SHIPS

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
S = 1024
session = new_session()


def cut(name):
    cfg = HOUSE_SHIPS[name]
    im = Image.open(os.path.join(ROOT, "art", "concept", "houses", "v2", cfg["sheet"])).convert("RGB")
    im = im.crop(cfg["box"])
    rgba = np.asarray(remove(im, session=session)).copy()
    a = rgba[..., 3] > 128
    lab, n = ndimage.label(a)
    if n > 1:
        sizes = ndimage.sum(a, lab, range(1, n + 1))
        a = lab == 1 + int(np.argmax(sizes))
    a = ndimage.binary_fill_holes(a)
    rgba[..., 3] = np.where(a, rgba[..., 3], 0)
    ys, xs = np.where(a)
    rgba = rgba[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
    h, w = rgba.shape[:2]
    k = S * 0.88 / max(h, w)
    sm = Image.fromarray(rgba).resize((max(1, round(w * k)), max(1, round(h * k))), Image.LANCZOS)
    out = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    out.paste(sm, ((S - sm.width) // 2, (S - sm.height) // 2))
    d = os.path.join(ROOT, "art", "ship", "houses", name)
    os.makedirs(d, exist_ok=True)
    out.save(os.path.join(d, name + "_view.png"))
    print("CUT", name, "pieces", n, "kept px", int(a.sum()))


for nm in (sys.argv[1:] or list(HOUSE_SHIPS)):
    cut(nm)
