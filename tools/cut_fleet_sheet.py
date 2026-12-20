# Cut one of the user's ship turnaround sheets into its five views and prepare the generator inputs.
#   <ai3d venv python> tools/cut_fleet_sheet.py <name>      (names in tools/fleet_ships.py; "all" for every ship)
# Out: art/ship/fleet/<name>/views/<role>.png  (tight RGBA cut-outs, background removed, sheet scale kept)
#      art/ship/fleet/<name>/views_gen/<role>.png (front/left/right/back on 1024 squares at ONE shared scale, for the
#      Hunyuan3D-2mv server with recenter: false) and views_gen/check.png.
import os, sys
import numpy as np
from PIL import Image
from scipy import ndimage

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from fleet_ships import SHIPS, ROLES

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
S, FILL = 1024, 0.86


def cut(name):
    cfg = SHIPS[name]
    src = os.path.join(ROOT, "art", "concept", "user_ships", cfg["sheet"])
    out = os.path.join(ROOT, "art", "ship", "fleet", name)
    vdir, gdir = os.path.join(out, "views"), os.path.join(out, "views_gen")
    os.makedirs(vdir, exist_ok=True)
    os.makedirs(gdir, exist_ok=True)
    rgb = np.asarray(Image.open(src).convert("RGB")).astype(np.int16)
    H, W, _ = rgb.shape
    border = np.concatenate([rgb[4:20].reshape(-1, 3), rgb[-20:-4].reshape(-1, 3),
                             rgb[:, 4:20].reshape(-1, 3), rgb[:, -20:-4].reshape(-1, 3)])
    bg = np.median(border, axis=0)
    fg = np.abs(rgb - bg).max(axis=2) > 16
    fg = ndimage.binary_opening(fg, iterations=1)
    lab, n = ndimage.label(fg)
    sizes = ndimage.sum(fg, lab, range(1, n + 1))
    fg = np.isin(lab, 1 + np.where(sizes > 400)[0])
    # five views = five runs of occupied columns
    cols = fg.any(axis=0)
    runs, x = [], 0
    while x < W:
        if cols[x]:
            x0 = x
            while x < W and cols[x]:
                x += 1
            runs.append([x0, x])
        x += 1
    # merge runs split by tiny gaps until five remain
    while len(runs) > 5:
        gaps = [runs[i + 1][0] - runs[i][1] for i in range(len(runs) - 1)]
        i = int(np.argmin(gaps))
        runs[i] = [runs[i][0], runs[i + 1][1]]
        del runs[i + 1]
    assert len(runs) == 5, (name, runs)
    print(name, "bg", bg, "columns", runs)
    boxes = {}
    for role, (x0, x1) in zip(ROLES, runs):
        m = fg[:, x0:x1]
        ys = np.where(m.any(axis=1))[0]
        y0, y1 = ys.min(), ys.max() + 1
        m = m[y0:y1]
        # fill small enclosed background (paint inside outlines); keep big holes open
        holes = ndimage.binary_fill_holes(m) & ~m
        hl, hn = ndimage.label(holes)
        if hn:
            hs = ndimage.sum(holes, hl, range(1, hn + 1))
            small = 1 + np.where(hs < cfg.get("hole_frac", 0.08) * m.size)[0]
            m = m | np.isin(hl, small)
        a = np.zeros(m.shape + (4,), np.uint8)
        a[..., :3] = rgb[y0:y1, x0:x1]
        a[..., 3] = ndimage.gaussian_filter(m.astype(np.float32), 0.6).clip(0, 1) * 255 * (
            ndimage.binary_dilation(m, iterations=1))
        Image.fromarray(a).save(os.path.join(vdir, role + ".png"))
        boxes[role] = (x0, y0, x1, y1)
    gen = ("front", "left", "right", "back")
    big = max(max(Image.open(os.path.join(vdir, r + ".png")).size) for r in gen)
    k = S * FILL / big
    for r in gen:
        im = Image.open(os.path.join(vdir, r + ".png"))
        im = im.resize((max(1, round(im.width * k)), max(1, round(im.height * k))), Image.LANCZOS)
        c = Image.new("RGBA", (S, S), (255, 255, 255, 0))
        c.paste(im, ((S - im.width) // 2, (S - im.height) // 2), im)
        c.save(os.path.join(gdir, r + ".png"))
    chk = Image.new("RGB", (S * 5, S), (90, 140, 90))
    for i, r in enumerate(gen):
        im = Image.open(os.path.join(gdir, r + ".png"))
        chk.paste(im, (i * S, 0), im)
    top = Image.open(os.path.join(vdir, "top.png"))
    t = top.resize((max(1, round(top.width * k)), max(1, round(top.height * k))))
    if t.width <= S and t.height <= S:
        chk.paste(t, (4 * S + (S - t.width) // 2, (S - t.height) // 2), t)
    chk.resize((S * 5 // 4, S // 4)).save(os.path.join(gdir, "check.png"))


names = list(SHIPS) if sys.argv[1] == "all" else sys.argv[1:]
for nm in names:
    cut(nm)
