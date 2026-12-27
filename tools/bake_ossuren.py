# Paints and exports House Ossuren's ship (tools/build_ossuren.py) with tools/ship_bake.py: bleached bone, streaked along
# the horns, cracked and rust-stained, with worn indigo tribal bands; dark machinery between, gold light in its mouths.
#   blender -b --factory-startup art/ship/houses/ossuren/v2/ossuren.blend --python tools/bake_ossuren.py
# Marks are drawn in the ship's own places: t along the arm, w across it (see build_ossuren), looked up per texel.
import os, sys
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_ossuren as bo
import ship_bake as sb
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
    def lay(f, k):
        f = np.clip(f, 0, 1)[..., None]
        img[:] = img * (1 - f) + k * f
    x, y = np.clip(c.u - 0.5, 0, 778.0), np.clip(c.s + 379.5, 0, 758.0)
    ix, iy = x.astype(int), y.astype(int)
    fx, fy = x - ix, y - iy
    t, w = ((G[ix, iy] * (1 - fx) + G[ix + 1, iy] * fx) * (1 - fy) + (G[ix, iy + 1] * (1 - fx) + G[ix + 1, iy + 1] * fx) * fy for G in (LT, LW))
    c.t, c.w = t, w
    L, W = t * 1130.0, w * 200.0          # (about centimetres on the hull)
    bone = c.on & np.isin(c.rid, [0, 6])
    horn, plates = bone & c.is_obj("Horn"), bone & c.is_obj("Hull") & (w < 0.63)
    keel, dors, rib = bone & c.is_obj("Hull") & (w >= 0.63), bone & c.is_obj("Dorsal"), bone & c.is_obj("Rib")
    top = c.nz > 0.12
    wear = c.fbm(9, 61, 4)
    # grain along the arm: long streaks, deep on the horns
    grain = c.fbm(4.5, 91, 3)
    g = np.sin(W * 0.55 + 5 * c.fbm(60, 12, 3) + (c.z * 0.12)) * 0.5 + 0.5
    lay(np.where(horn, np.clip(g * 1.7 - 0.95, 0, 1) * np.clip(c.fbm(40, 13, 3) * 2.6 - 0.8, 0, 1) * 0.85, 0), col(0.25, 0.195, 0.15))
    lay(np.where(bone & ~horn, np.clip(g * 1.6 - 1.05, 0, 1) * np.clip(c.fbm(30, 14, 3) * 2.4 - 0.9, 0, 1) * 0.30, 0), col(0.36, 0.29, 0.22))
    lay(np.where(horn, np.clip((c.fbm(45, 17, 3) - 0.42) * 3, 0, 1) * 0.5 * np.clip((t - 0.72) * 6, 0, 1), 0), col(0.36, 0.26, 0.19))
    lay(np.where(dors | rib, 0.28, 0) * np.clip(c.ao * 2 - 0.9, 0, 1), col(0.95, 0.925, 0.85))
    # rust, in ragged patches, running down from the edges; more on the keel
    rust = np.clip((c.fbm(30, 71, 4) - 0.51) * 7, 0, 1) * np.clip(wear * 2.6 - 0.75, 0, 1)
    lay(np.where(bone, rust * np.where(keel, 0.62, np.where(horn, 0.28, 0.48)), 0), col(0.48, 0.25, 0.11))
    lay(np.where(keel, 0.22, 0) + np.where(bone & (c.nz < -0.2), 0.22, 0), col(0.42, 0.375, 0.32))
    lay(np.where(rib, np.clip((c.fbm(12, 45, 3) - 0.5) * 4, 0, 1) * 0.55, 0), col(0.50, 0.33, 0.19))
    # indigo bands, worn away in places
    ink = np.zeros(c.s.shape, np.float32)
    on = plates & top & (c.ny > -0.9)

    def band(l0, l1, w0, w1, m=on, lean=0.0):
        l = L + lean * (W - 60)
        d = np.minimum(np.minimum(l - l0, l1 - l), np.minimum(W - w0, w1 - W))
        ink[:] = np.maximum(ink, np.where(m, np.clip(d * 0.8 + 0.5, 0, 1), 0))

    def line(pts, r=2.6, m=on):
        ink[:] = np.maximum(ink, np.where(m, np.clip((r - segdist(L, W, pts)) * 0.8, 0, 1), 0))
    band(388, 402, 12, 118)
    band(407, 411, 30, 118)
    band(380, 384, 60, 118)
    band(414, 424, 14, 26)
    band(414, 424, 32, 44)
    line([(416, 92), (440, 78), (440, 106), (416, 92)])
    line([(424, 58), (440, 66)])
    line([(446, 60), (446, 116)], 2.0)
    band(626, 652, 8, 122)
    band(658, 663, 8, 90)
    band(614, 619, 20, 118)
    for x0, y0 in ((668, 20), (668, 34), (677, 27), (668, 66), (677, 73), (668, 80), (604, 50), (604, 64)):
        band(x0, x0 + 6, y0, y0 + 8)
    band(742, 748, 14, 74)
    band(753, 758, 30, 58)
    band(764, 768, 40, 110)
    k2 = keel & (c.nz > -0.6)
    ink[:] = np.maximum(ink, np.where(k2 & (((L > 470) & (L < 480)) | ((L > 486) & (L < 494)) | ((L > 200) & (L < 206)) | ((L > 212) & (L < 226)) | ((L > 500) & (L < 503))), 1, 0))
    h2 = horn & top & (((L > 812) & (L < 819)) | ((L > 826) & (L < 830) & (W > 40)))
    ink[:] = np.maximum(ink, np.where(h2, 1, 0))
    ink *= np.clip((c.fbm(15, 33, 5) - 0.29) * 6, 0, 1) * np.clip(c.ao * 2.2 - 0.6, 0, 1) * 0.92
    lay(np.where(c.rid == 6, ink * 0.3, ink), col(0.13, 0.17, 0.42) * (0.85 + 0.4 * c.mid)[..., None])
    # seams and cracks
    dark = col(0.13, 0.105, 0.085)
    seam = np.full(c.s.shape, 1e9, np.float32)
    jl, jw = L + 9 * (c.fbm(24, 51, 3) - 0.5), W + 9 * (c.fbm(24, 52, 3) - 0.5)

    def crack(m, pts):
        seam[m] = np.minimum(seam[m], segdist(jl, jw, pts)[m])
    for pts in ([(455, -20), (462, 40), (452, 80), (460, 140)], [(355, 58), (452, 56)], [(600, -20), (592, 50), (600, 130)], [(690, 52), (786, 60)]):
        crack(plates & top, pts)
    for pts in ([(0, 60), (170, 60)], [(90, 60), (92, 0)], [(300, 0), (304, 100)], [(180, 62), (480, 62)], [(400, 0), (404, 60)], [(500, 66), (780, 66)], [(620, 0), (626, 130)], [(690, 66), (694, 130)]):
        crack(bone & c.is_obj("Hull") & (c.nz < -0.2), pts)
    for l0 in (78, 128, 248, 330, 470, 560):
        crack(keel & (c.nz > -0.2), [(l0, 120), (l0 + 5, 260)])
    for pts in ([(795, 92), (850, 84), (905, 96), (960, 88)], [(905, 96), (920, 20), (918, -20)], [(960, 88), (1010, 96)], [(850, 84), (846, 150)]):
        crack(horn, pts)
    crack(dors, [(420, -60), (426, 60)])
    crack(dors, [(560, -60), (552, 60)])
    lay(np.where(bone, np.clip(2.1 - seam, 0, 1) * 0.72, 0), dark)
    lay(np.where(bone, np.clip(1 - np.abs(seam - 3.2) / 1.4, 0, 1) * 0.35, 0), col(0.88, 0.80, 0.66))
    c.height[:] = np.where(bone, np.minimum(c.height, -0.016 * np.clip(2.6 - seam, 0, 1)), c.height)
    c.height[:] = np.where(horn, c.height - 0.010 * np.clip(g * 1.7 - 0.95, 0, 1), c.height)
    # machinery: ribbed
    mach = c.on & (c.rid == 1)
    lay(np.where(mach, np.clip(np.sin(L * 0.42) * 3 - 1.4, 0, 1) * 0.55, 0), col(0.045, 0.04, 0.04))
    lay(np.where(mach, np.clip((c.fbm(8, 66, 3) - 0.55) * 6, 0, 1) * 0.4, 0), col(0.33, 0.21, 0.12))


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


sb.run({"name": "ossuren", "uv_angle": 62, "art": bo.ART, "seams": [], "plates": [], "glow": glow, "look": look, "cull": ("Hull", "Works", "Horn_R", "Dorsal_R", "Rib0", "RibA_R", "RibB_R", "RibC_R", "Gun_R", "Bell_R", "BellC"),
        "sym": ("Hull", "Works", "VentGlow", "Rib0", "BellC", "Leg_C"), "rough": 0.86, "metallic": 0.0, "base": (0.725, 0.70, 0.635), "pale": (0.93, 0.905, 0.83), "gun": (0.155, 0.142, 0.135), "steel": 1.55,
        "grime": (0.43, 0.385, 0.33), "chips": 0.5, "slab": 0.10, "stain": 1.1, "ao": 0.55, "glow_col": (0.62, 0.41, 0.10),
        "small": {"Leg": 0.45, "VentGlow": 0.25, "Bell": 0.7, "Gun": 0.6}, "role_small": {"dark": 0.65, "steel": 0.55}, "far_drop": ("Leg", "VentGlow", "Gun", "Works")})
