# Paints and exports House Ossuren's ship (tools/build_ossuren.py) with tools/ship_bake.py: bleached bone, streaked along
# the horns, cracked and rust-stained, with worn indigo tribal bands; dark machinery between, gold light in its mouths.
#   blender -b --factory-startup art/ship/houses/ossuren/v2/ossuren.blend --python tools/bake_ossuren.py
# Marks are drawn in the ship's own places: t along the arm, w across it (see build_ossuren), looked up per texel.
import os, sys
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_ossuren as bo
import ship_bake as sb
import ship_sweep as sw
import house_paint as hp
from ship_bake import col, segdist

# (t, w) of every centimetre of the plan
GT, GW = np.meshgrid(np.linspace(0, 1, 1200), np.linspace(-0.16, 1.1, 260), indexing="ij")
LT = np.full((780, 760), -1, np.float32)
LW = np.zeros((780, 760), np.float32)
for i, t in enumerate(GT[:, 0]):
    a, b = bo.at(float(t), 0, 0), bo.at(float(t), 1, 0)
    x, y = a.x + (b.x - a.x) * GW[i], a.y + (b.y - a.y) * GW[i]
    ix, iy = np.clip((x * 100).astype(int), 0, 779), np.clip((-y * 100 + 380).astype(int), 0, 759)
    LT[ix, iy], LW[ix, iy] = t, GW[i]
for _ in range(12):
    for ax, d in ((0, 1), (0, -1), (1, 1), (1, -1)):
        e = (LT < 0) & (np.roll(LT, d, ax) >= 0)
        LT[e], LW[e] = np.roll(LT, d, ax)[e], np.roll(LW, d, ax)[e]


def look(c, img):
    P = hp.Paint(c, img)
    lay = P.lay
    x, y = np.clip(c.u - 0.5, 0, 778.0), np.clip(c.s + 379.5, 0, 758.0)
    ix, iy = x.astype(int), y.astype(int)
    fx, fy = x - ix, y - iy
    t, w = ((G[ix, iy] * (1 - fx) + G[ix + 1, iy] * fx) * (1 - fy) + (G[ix, iy + 1] * (1 - fx) + G[ix + 1, iy + 1] * fx) * fy for G in (LT, LW))
    c.t, c.w = t, w
    L, W = t * 1130.0, w * 200.0          # (about centimetres on the hull)
    bone = c.on & np.isin(c.rid, [0, 6])
    horn, hull = bone & c.is_obj("Horn"), bone & c.is_obj("Hull")
    under = hull & (c.nz < -0.25)
    plates, keel = hull & (w < 0.63) & ~under, hull & (w >= 0.63) & ~under
    dors, rib = bone & c.is_obj("Dorsal"), bone & c.is_obj("Rib")
    round_ = W - 0.9 * c.z                # (across the face and on down its side, so grain never smears on the steep parts)
    dark, brown, rust, pale = col(0.115, 0.082, 0.058), col(0.385, 0.295, 0.215), col(0.47, 0.265, 0.125), col(1.0, 0.975, 0.90)
    # plates: the big ones are bodies; these are the cracks and joints cut across them
    tone, seam, run = np.full(L.shape, 0.5), np.full(L.shape, 99.0), np.full(L.shape, 99.0)

    def put(m, r):
        tone[m], seam[m], run[m] = r[0][m], r[1][m], r[2][m]
    wob, wow = 5 * (hp.noise(L / 26, W / 26, 51) - 0.5), 5 * (hp.noise(L / 26, W / 26, 52) - 0.5)
    jl, jw = L + wob, W + wow
    put(plates, hp.boxes(jl, jw, [(340, 404, -30, 56), (404, 470, -30, 56), (340, 455, 56, 150), (455, 550, 56, 150), (470, 550, -30, 56),
                                  (550, 640, -30, 48), (640, 715, -30, 62), (715, 800, -30, 40), (550, 612, 48, 150), (612, 700, 48, 150), (700, 800, 40, 150)]))
    put(keel, hp.courses(jl, round_ + wow, [-10, 62, 118, 178, 262, 330, 415, 478, 552, 640], 120, 4.0))
    put(under, hp.courses(jl, jw, [-10, 88, 170, 290, 372, 490, 610, 700, 800], 74, 6.0))
    put(horn, hp.boxes(jl, jw, [(780, 850, -40, 84), (780, 905, 84, 260), (850, 960, -40, 84), (905, 1010, 84, 260), (960, 1140, -40, 260)]))
    put(dors, hp.boxes(jl, jw, [(330, 428, -60, 60), (428, 560, -60, 60), (560, 710, -60, 60)]))
    P.plates(bone & ~rib, tone, 0.13, cool=col(0.70, 0.69, 0.655), warm=col(0.83, 0.73, 0.55))
    # grain of the bone, drawn along it: long and deep on the horns
    P.streaks(horn, L, round_, brown, pale, 150, 3.0, 0.62, 11)
    P.streaks(plates | dors, L, round_, brown, pale, 95, 2.6, 0.55, 14)
    P.streaks(keel | under, L, round_, col(0.35, 0.265, 0.19), pale, 110, 3.0, 0.72, 17)
    lay(np.where(horn, hp.step(hp.noise(L / 260, round_ / 9, 71, 2) + 0.5 * (t - 0.86), 0.64, 7) * 0.45, 0), col(0.36, 0.27, 0.195))
    # rust: from the seams and edges, in ragged tongues, never all over
    near = np.exp(-seam / 16) + 0.8 * c.crev
    r = hp.step(hp.noise(L / 34, round_ / 12, 81, 4) + 0.24 * near + 0.18 * (hp.noise(L / 190, W / 90, 83, 2) - 0.5), 0.745, 9)
    lay(np.where(bone & ~rib, r * np.where(keel | under, 0.74, np.where(horn, 0.40, 0.60)), 0), rust)
    lay(np.where(bone & ~rib, hp.step(hp.noise(L / 20, round_ / 7, 85, 3) + 0.24 * near, 0.80, 14) * r * 0.7, 0), col(0.25, 0.115, 0.045))
    # indigo: clean stencilled bands, scratched along the grain
    ink = np.zeros(L.shape, np.float32)

    def band(l0, l1, w0, w1, m=plates):
        d = np.minimum(np.minimum(L - l0, l1 - L), np.minimum(W - w0, w1 - W))
        ink[:] = np.maximum(ink, np.where(m, np.clip(d + 0.5, 0, 1), 0))

    def line(pts, r=2.8, m=plates):
        ink[:] = np.maximum(ink, np.where(m, np.clip(r - segdist(L, W, pts) + 0.5, 0, 1), 0))
    for q in ((388, 402, 12, 118), (407, 412, 30, 118), (379, 384, 60, 118), (416, 426, 14, 26), (416, 426, 32, 44), (626, 652, 8, 122), (658, 664, 8, 90), (613, 619, 20, 118), (742, 749, 14, 74), (755, 761, 30, 58)):
        band(*q)
    line([(418, 92), (442, 76), (442, 108), (418, 92)])
    line([(424, 58), (440, 66)])
    line([(449, 60), (449, 116)], 2.2)
    for x0, y0 in ((669, 20), (669, 34), (679, 27), (669, 66), (679, 73), (669, 80), (603, 50), (603, 64)):
        band(x0, x0 + 7, y0, y0 + 9)
    for l0, l1 in ((200, 206), (212, 227), (470, 481), (487, 496), (501, 504.5)):
        band(l0, l1, 0, 400, keel & (c.nz > -0.6))
    for l0, l1 in ((812, 820), (827, 831.5)):
        band(l0, l1, 0, 400, horn & (c.nz > 0.12))
    lost = np.maximum(hp.step(hp.noise(L / 38, round_ / 4.0, 91, 3) + 0.30 * c.edge, 0.74, 12), hp.step(hp.noise(L / 14, W / 14, 93, 3), 0.78, 12))
    lay(ink * (1 - 0.9 * lost) * 0.94, col(0.105, 0.135, 0.385) * (0.86 + 0.28 * hp.noise(L / 50, round_ / 3, 95, 2))[..., None])
    P.seams(bone & ~rib, seam, run, round_, dark, pale, 1.6, 0.88, 34, 0.55)
    # ribs: pale and polished where they bend outward, brown in their hollows and down toward the trench
    along = np.clip((W + 6) / 160, 0, 1)
    lay(np.where(rib, 0.30 + 0.55 * hp.step(along, 0.80, 4), 0), col(0.60, 0.465, 0.325))
    lay(np.where(rib, np.exp(-((W - 90) / 17.0) ** 2) * 0.80 + np.exp(-((W + 1) / 13.0) ** 2) * 0.75, 0) * np.clip(c.nz * 1.6 + 0.35, 0, 1), pale)
    P.streaks(rib, W, L * 1.0, brown, pale, 60, 2.2, 0.60, 19)
    lay(np.where(rib, np.clip(0.30 - c.nz, 0, 1) * 0.65, 0), col(0.30, 0.215, 0.145))
    P.crevices(bone, dark, 0.75)
    P.worn(bone & ~rib, pale, col(0.42, 0.31, 0.20), 0.85, L, round_)
    # machinery: dark iron in ribs and boxes, its edges rubbed
    mach = c.on & np.isin(c.rid, [1, 7, 5, 8])
    lay(np.where(mach & (c.rid == 1), hp.step(np.sin(L * 0.40), 0.35, 5) * 0.65, 0), col(0.030, 0.026, 0.024))
    lay(np.where(mach, hp.step(hp.noise(L / 14, W / 14, 97, 3), 0.62, 10) * 0.45, 0), col(0.30, 0.165, 0.075))
    P.crevices(mach, col(0.02, 0.017, 0.015), 0.85)
    P.worn(mach, col(0.60, 0.53, 0.45), None, 0.75)
    gold = c.on & (c.rid == 4) & c.is_obj("Hull")
    lay(np.where(gold, hp.step(np.abs(np.sin(L * 0.19)), 0.965, 14) * 0.7, 0), col(0.23, 0.12, 0.02))


def glow(c):
    emi = np.zeros((*c.s.shape, 3), np.float32)
    lit = c.rid == 4
    gold = col(1.0, 0.66, 0.16)
    v = 0.30 + 0.70 * np.clip(c.fbm(16, 83, 3) * 2.2 - 0.6, 0, 1)
    m = lit & c.is_obj("Hull")
    emi[m] = (gold * (v * 0.75)[..., None])[m]
    m = lit & c.is_obj("VentGlow")
    emi[m] = (gold * (0.55 + 0.45 * np.sin(c.t * 1130 * 0.21) ** 2)[..., None])[m]
    m = lit & c.is_obj("Bell")
    emi[m] = (col(1.0, 0.74, 0.32) * 0.9)[None]
    # little lit windows on the machinery between the ribs and in the trench
    L, W = c.t * 1130, c.w * 200
    cell = np.sin(np.floor(L / 7) * 12.9898 + np.floor(W / 5) * 78.233) * 43758.5453 % 1.0
    m = c.on & (c.rid == 1) & c.is_obj("Hull") & (c.nz > 0.3) & (cell > 0.86) & (np.abs(L / 7 % 1 - 0.5) < 0.32) & (np.abs(W / 5 % 1 - 0.5) < 0.25)
    emi[m] = gold * 0.7
    return emi


sb.run({"name": "ossuren", "uv_angle": 62, "art": bo.ART, "seams": [], "plates": [], "glow": glow, "look": look, "cull": ("Hull", "Works", "Horn_R", "Dorsal_R", "Rib0", "RibA_R", "Gun_R", "Bell_R"),
        "sym": ("Hull", "Works", "VentGlow", "Rib0"), "rough": 0.86, "metallic": 0.0, "base": (0.800, 0.755, 0.655), "pale": (0.95, 0.91, 0.81), "gun": (0.155, 0.142, 0.135), "steel": 1.55,
        "grime": (0.43, 0.385, 0.33), "chips": 0.0, "slab": 0.12, "stain": 0.25, "grain": 0.0, "edges": 0.065, "edge": 0.25, "edge2": 0.0, "cull_with": ("Hull", "Works"), "drop": sw.drop_ends,
        "island_k": lambda p, n: 0.62 if n.z < -0.45 else 1.0, "ao": 0.55, "glow_col": (0.62, 0.41, 0.10),
        "small": {"Leg": 0.45, "VentGlow": 0.25, "Bell": 0.7, "Gun": 0.6}, "role_small": {"dark": 0.65, "steel": 0.55}, "far_drop": ("Leg", "VentGlow", "Gun", "Works")})
