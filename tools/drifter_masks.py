# The Drifter's sheet views (art/ship/fleet/dune_ship/views/*.png, cut from the user's turnaround sheet 00) as
# silhouette masks and outline polygons, for tools/build_drifter_v4.py. Pure numpy (runs inside Blender's Python).
#   masks(view) -> bool array (rows top-down), the ship without its fins (they are separate parts)
#   outline(mask) -> list of (x, y) pixel points round the outside, simplified
import os
import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
VIEWS = os.path.join(ROOT, "art", "ship", "fleet", "dune_ship", "views")

# Fin regions to leave out of each body silhouette (pixel polygons in the view's own picture, x right, y down).
# Top view: the outer (lower) fins past the pods' edges. Side view: the upper and lower fins past the body's
# profile. Front and back: the four thin fin rods (removed by an opening, see masks()).
_ROD = [[(30, 0), (46, 0), (76, 44), (64, 52)], [(18, 228), (32, 228), (70, 180), (58, 172)]]
FIN_CUTS = {
    "top": [[(380, 0), (480, 0), (480, 54), (430, 49), (380, 40)],
            [(380, 380), (480, 380), (480, 326), (430, 331), (380, 340)]],
    "left": [[(345, 0), (470, 0), (470, 41), (465, 42), (385, 30), (345, 27)],
             [(350, 227), (470, 227), (470, 193), (460, 194), (372, 216), (350, 218)]],
    "front": _ROD + [[(361 - x, y) for x, y in p] for p in _ROD],
    "back": _ROD + [[(361 - x, y) for x, y in p] for p in _ROD],
}


def load(view):
    import bpy
    img = bpy.data.images.load(os.path.join(VIEWS, view + ".png"), check_existing=True)
    w, h = img.size
    a = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)[::-1]  # rows top-down
    return a


def _poly_mask(h, w, pts):
    yy, xx = np.mgrid[0:h, 0:w]
    xx = xx + 0.5
    yy = yy + 0.5
    inside = np.zeros((h, w), bool)
    n = len(pts)
    for i in range(n):
        x0, y0 = pts[i]
        x1, y1 = pts[(i + 1) % n]
        cond = ((y0 > yy) != (y1 > yy))
        xc = x0 + (yy - y0) * (x1 - x0) / ((y1 - y0) if y1 != y0 else 1e-9)
        inside ^= cond & (xx < xc)
    return inside


def _fill_holes(m):
    h, w = m.shape
    out = np.zeros((h + 2, w + 2), bool)  # background reached from the border
    pad = np.zeros((h + 2, w + 2), bool)
    pad[1:-1, 1:-1] = m
    out[0, :] = out[-1, :] = True
    out[:, 0] = out[:, -1] = True
    while True:
        grown = out.copy()
        grown[1:, :] |= out[:-1, :]
        grown[:-1, :] |= out[1:, :]
        grown[:, 1:] |= out[:, :-1]
        grown[:, :-1] |= out[:, 1:]
        grown &= ~pad
        if (grown == out).all():
            break
        out = grown
    return ~out[1:-1, 1:-1]


def _erode(m, r):
    o = m.copy()
    for _ in range(r):
        e = o.copy()
        e[1:, :] &= o[:-1, :]
        e[:-1, :] &= o[1:, :]
        e[:, 1:] &= o[:, :-1]
        e[:, :-1] &= o[:, 1:]
        o = e
    return o


def _dilate(m, r):
    o = m.copy()
    for _ in range(r):
        d = o.copy()
        d[1:, :] |= o[:-1, :]
        d[:-1, :] |= o[1:, :]
        d[:, 1:] |= o[:, :-1]
        d[:, :-1] |= o[:, 1:]
        o = d
    return o


def mask(view, keep_fins=False):
    a = load(view)
    bg = np.median(np.concatenate([a[0, :, :3], a[-1, :, :3], a[:, 0, :3], a[:, -1, :3]]), axis=0)
    d = np.abs(a[:, :, :3] - bg).sum(2)
    m = d > 0.09
    m = _fill_holes(m)
    if keep_fins:
        return m
    h, w = m.shape
    for pts in FIN_CUTS.get(view, []):
        m &= ~_poly_mask(h, w, pts)
    # keep the largest piece
    return _largest(m)


def _largest(m):
    h, w = m.shape
    lab = np.zeros((h, w), np.int32)
    best, best_n, cur = 0, 0, 0
    for y in range(h):
        for x in range(w):
            if m[y, x] and lab[y, x] == 0:
                cur += 1
                st = [(y, x)]
                lab[y, x] = cur
                n = 0
                while st:
                    cy, cx = st.pop()
                    n += 1
                    for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                        ny, nx = cy + dy, cx + dx
                        if 0 <= ny < h and 0 <= nx < w and m[ny, nx] and lab[ny, nx] == 0:
                            lab[ny, nx] = cur
                            st.append((ny, nx))
                if n > best_n:
                    best, best_n = cur, n
    return lab == best


def outline_cols(m, tol=1.2):
    """The outline of a mask that is one span in every column: its upper edge left to right, then its lower edge
    back, each point at a pixel edge, simplified (no stair steps: each edge is a function of x)."""
    h, w = m.shape
    cols = [x for x in range(w) if m[:, x].any()]
    up = []
    lo = []
    for x in cols:
        ys = np.nonzero(m[:, x])[0]
        up.append((x + 0.5, float(ys[0])))
        lo.append((x + 0.5, float(ys[-1] + 1)))
    # the sheet's inked edges are dashed and anti-aliased: a running median over `med` columns takes the jitter off
    med = 7
    for e in (up, lo):
        ys = np.array([p[1] for p in e])
        sm = ys.copy()
        for i in range(len(ys)):
            sm[i] = np.median(ys[max(0, i - med // 2):i + med // 2 + 1])
        for i in range(len(e)):
            e[i] = (e[i][0], float(sm[i]))
    # close at the two ends with the end columns' edges
    up = [(cols[0], up[0][1])] + up + [(cols[-1] + 1.0, up[-1][1])]
    lo = [(cols[0], lo[0][1])] + lo + [(cols[-1] + 1.0, lo[-1][1])]
    a = _dp(up, tol)
    b = _dp(lo[::-1], tol)
    return a + b[1:-1] if b[0] == a[-1] else a + b


def outline(m, tol=1.0):
    """The outer boundary of mask m as pixel-corner points (x, y), traced along pixel edges, then simplified."""
    h, w = m.shape
    pad = np.zeros((h + 2, w + 2), bool)
    pad[1:-1, 1:-1] = m
    # start: the first filled pixel's top-left corner, walking with the filled side on the right
    ys, xs = np.nonzero(pad)
    i = np.lexsort((xs, ys))[0]
    sy, sx = ys[i], xs[i]
    # corners in padded pixel coords; directions: 0 right, 1 down, 2 left, 3 up
    D = [(1, 0), (0, 1), (-1, 0), (0, -1)]
    x, y, d = sx, sy, 0
    pts = [(x, y)]

    def filled(px, py):
        return pad[py, px] if 0 <= px < w + 2 and 0 <= py < h + 2 else False

    def right_left(x, y, d):
        # the two pixels ahead of corner (x, y) going d: (right-hand, left-hand)
        if d == 0:
            return filled(x, y), filled(x, y - 1)
        if d == 1:
            return filled(x - 1, y), filled(x, y)
        if d == 2:
            return filled(x - 1, y - 1), filled(x - 1, y)
        return filled(x, y - 1), filled(x - 1, y - 1)
    for _ in range(4 * (w + 2) * (h + 2)):
        r, l = right_left(x, y, d)
        if l:
            d = (d + 3) % 4  # turn left
        elif not r:
            d = (d + 1) % 4  # turn right
        else:
            x, y = x + D[d][0], y + D[d][1]
            pts.append((x, y))
            if (x, y) == (sx, sy):
                break
            continue
    pts = [(px - 1.0, py - 1.0) for px, py in pts[:-1]]
    return _dp_closed(pts, tol)


def _dp(pts, tol):
    if len(pts) < 3:
        return pts
    a = np.array(pts[0], float)
    b = np.array(pts[-1], float)
    ab = b - a
    L = np.linalg.norm(ab)
    P = np.array(pts, float)
    if L < 1e-9:
        dist = np.linalg.norm(P - a, axis=1)
    else:
        dist = np.abs(np.cross(ab, P - a)) / L
    k = int(np.argmax(dist))
    if dist[k] > tol:
        return _dp(pts[:k + 1], tol)[:-1] + _dp(pts[k:], tol)
    return [pts[0], pts[-1]]


def _dp_closed(pts, tol):
    P = np.array(pts, float)
    far = int(np.argmax(np.linalg.norm(P - P[0], axis=1)))
    a = _dp(pts[:far + 1], tol)
    b = _dp(pts[far:] + [pts[0]], tol)
    return a[:-1] + b[:-1]
