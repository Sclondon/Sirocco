# Put the ship sheet's cut-out views (art/ship/views/*.png, from tools/crop_ship_sheet.py) on square white canvases at
# ONE shared scale, for the multi-view generator run with recenter: false (see the blender-models skill).
#   <ai3d venv python> tools/prep_ship_views.py art/ship/views art/ship/views_gen [beam_ratio]
# The side views set the scale (ship length = FILL of the canvas). The front and back views are drawn with the
# ship's beam = beam_ratio x length (the sheet's own views disagree: its top view is 0.64, its side+front views
# about 0.43; the sheet's side view is the one to follow, so 0.40 by default: long and slim).
import sys
import numpy as np
from PIL import Image
from scipy import ndimage

src, out = sys.argv[1], sys.argv[2]
BEAM = float(sys.argv[3]) if len(sys.argv) > 3 else 0.40
S, FILL = 1024, 0.86


def load(name):
    a = np.asarray(Image.open(f"{src}/{name}.png").convert("RGBA")).astype(np.float32)
    m = a[..., 3] > 127
    # drop the paper-coloured fringe: erode, then keep the biggest piece
    m = ndimage.binary_erosion(m, iterations=2)
    lab, n = ndimage.label(m)
    m = lab == (np.argmax(ndimage.sum(m, lab, range(1, n + 1))) + 1)
    ys, xs = np.where(m)
    a = a[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
    m = m[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
    # soft 1 px edge
    alpha = ndimage.gaussian_filter(m.astype(np.float32), 0.7)
    a[..., 3] = np.clip(alpha * 255, 0, 255)
    return Image.fromarray(a.astype(np.uint8))


def place(im, width_px, name):
    h = round(im.height * width_px / im.width)
    im = im.resize((round(width_px), h), Image.LANCZOS)
    c = Image.new("RGBA", (S, S), (255, 255, 255, 0))
    c.paste(im, ((S - im.width) // 2, (S - im.height) // 2), im)
    c.save(f"{out}/{name}.png")
    print(name, im.size)


length = S * FILL
for n in ("left", "right"):
    place(load(n), length, n)
for n in ("front", "back"):
    place(load(n), length * BEAM, n)
# check sheet on grey
c = Image.new("RGB", (S * 4, S), (110, 110, 110))
for i, n in enumerate(("front", "left", "back", "right")):
    im = Image.open(f"{out}/{n}.png")
    c.paste(im, (i * S, 0), im)
c.resize((S, S // 4)).save(f"{out}/check.png")
