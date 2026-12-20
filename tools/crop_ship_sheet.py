# Cut the Sirocco ship sheet (beige paper background) into alpha cut-outs per view.
import sys
import numpy as np
from PIL import Image
from scipy import ndimage

src, out = sys.argv[1], sys.argv[2]
rgb = np.asarray(Image.open(src).convert("RGB")).astype(np.int16)
H, W, _ = rgb.shape
# paper colour: median of the border
border = np.concatenate([rgb[5:15].reshape(-1, 3), rgb[-15:-5].reshape(-1, 3)])
paper = np.median(border, axis=0)
print("paper", paper, "size", W, H)
# regions (x0, y0, x1, y1) on the 1536x1024 sheet
regions = {
    "front": (945, 500, 1510, 700),
    "back": (935, 700, 1515, 890),
    "left": (20, 450, 910, 610),   # nose points left
    "right": (20, 630, 880, 800),  # nose points right
    "top": (900, 10, 1215, 480),
    "bottom": (1220, 10, 1520, 480),
}
sx, sy = W / 1536.0, H / 1024.0
for name, (x0, y0, x1, y1) in regions.items():
    x0, x1 = int(x0 * sx), int(x1 * sx)
    y0, y1 = int(y0 * sy), int(y1 * sy)
    sub = rgb[y0:y1, x0:x1]
    d = np.abs(sub - paper).max(axis=2)
    fg = d > 28
    fg = ndimage.binary_closing(fg, iterations=3)
    lab, n = ndimage.label(fg)
    sizes = ndimage.sum(fg, lab, range(1, n + 1))
    k = int(np.argmax(sizes)) + 1
    m = ndimage.binary_fill_holes(lab == k)
    m = ndimage.binary_opening(m, iterations=1)
    ys, xs = np.where(m)
    ya, yb, xa, xb = ys.min(), ys.max() + 1, xs.min(), xs.max() + 1
    pad = 24
    h, w = yb - ya, xb - xa
    rgba = np.zeros((h + 2 * pad, w + 2 * pad, 4), np.uint8)
    rgba[..., :3] = 255
    rgba[pad:pad + h, pad:pad + w, :3] = sub[ya:yb, xa:xb].astype(np.uint8)
    rgba[pad:pad + h, pad:pad + w, 3] = m[ya:yb, xa:xb] * 255
    Image.fromarray(rgba).save(f"{out}/{name}.png")
    print(name, "box", x0 + xa, y0 + ya, x0 + xb, y0 + yb)
# contact sheet on grey to check the cut-outs
ims = [Image.open(f"{out}/{n}.png") for n in regions]
cw = sum(i.width for i in ims) + 10 * len(ims)
ch = max(i.height for i in ims)
c = Image.new("RGB", (cw, ch), (90, 140, 90))
x = 0
for i in ims:
    c.paste(i, (x, 0), i)
    x += i.width + 10
c.save(f"{out}/check.png")
