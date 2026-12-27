# Paints and exports House Rhime's ship (tools/build_rhime.py) with tools/ship_bake.py: pale stone slabs stained brown,
# rimed with frost on their decks and running down from their edges, ice, and dark machinery with ice-blue panes in the splits.
#   blender -b --factory-startup art/ship/houses/rhime/v2/rhime.blend --python tools/bake_rhime.py
import os, sys
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_rhime as br
import ship_bake as sb
from bake_vael import RND, cells, lean_far
from ship_bake import col


def sz(*pts):
    return [(s, -h) for s, h in pts]


on = lambda *n: (lambda c: c.is_obj(*n) & (c.rid == 0))
side = lambda *n: (lambda c: c.is_obj(*n) & (c.rid == 0) & (np.abs(c.nz) < 0.6))
deck = lambda *n: (lambda c: c.is_obj(*n) & (c.rid == 0) & (c.nz > 0.6))
SEAMS = [
    (side("Top"), "sz", [sz((125, 97), (136, 10)), sz((231, 98), (245, 9)), sz((361, 98), (376, 7)), sz((456, 98), (474, 20)), sz((125, 60), (231, 62)), sz((180, 61), (188, 10)), sz((231, 45), (361, 42)),
                         sz((300, 44), (306, 8)), sz((361, 66), (456, 60)), sz((410, 63), (418, 20)), sz((474, 40), (590, 36)), sz((60, 92), (12, 48)), sz((110, 18), (10, 58)), sz((290, 8), (280, 22), (262, 20), (250, 9)),
                         sz((130, 24), (112, 20), (100, 13)), sz((560, 96), (570, 40))]),
    (deck("Top"), "su", [[(s, 0), (s + 6, 120)] for s in (125, 231, 361, 456, 560)] + [[(40, 40), (231, 48), (361, 54)], [(456, 52), (560, 52)]]),
    (side("Keel"), "sz", [sz((131, -12), (92, -150)), sz((250, -18), (212, -124)), sz((330, -22), (292, -120)), sz((440, -26), (404, -130)), sz((104, -92), (225, -84), (330, -80), (440, -84), (560, -78)), sz((160, -48), (238, -46)),
                          sz((275, -20), (262, -82)), sz((345, -56), (426, -52)), sz((66, -10), (12, -76)), sz((108, -120), (12, -72), (2, -84)), sz((180, -84), (168, -132)), sz((500, -28), (478, -82)),
                          sz((14, -18), (40, -24), (42, -40))]),
    (side("TailU"), "sz", [sz((1210, 96), (1206, 26)), sz((1296, 96), (1290, 26)), sz((1206, 60), (1290, 64)), sz((1400, 92), (1396, 40)), sz((1290, 48), (1396, 62))]),
    (deck("TailU"), "su", [[(s, 0), (s, 110)] for s in (1210, 1300, 1400)] + [[(1210, 44), (1400, 40)]]),
    (deck("Wing"), "su", [[(690, 104), (722, 214)], [(770, 104), (792, 214)], [(868, 104), (880, 214)], [(985, 104), (965, 214)], [(690, 150), (780, 150)], [(870, 168), (975, 168)]]),
]
SPOTS = [(56, -6, 30, 14, 1.0), (130, 0, 26, 8, 0.9), (222, 2, 24, 7, 0.7), (326, 0, 26, 7, 0.6), (430, 4, 30, 10, 1.0), (500, 2, 26, 12, 0.8), (596, 4, 24, 12, 1.0), (640, 0, 14, 10, 0.7),
         (700, -8, 20, 6, 0.55), (800, -8, 40, 6, 0.6), (930, -8, 50, 6, 0.5), (1150, 14, 40, 9, 0.6), (1270, 20, 50, 9, 0.6), (1390, 26, 40, 8, 0.4), (14, -40, 24, 30, 0.9)]


def machine(c):
    return c.on & np.isin(c.rid, [1, 5, 7, 8]) & ~c.is_obj("Leg", "Bell")


def lights(c):
    if hasattr(c, "lit"):
        return c.lit
    h, dark = -c.z, c.on & np.isin(c.rid, [1, 7])
    f = np.zeros(c.s.shape, np.float32)
    pane = (np.mod(c.s, 23) < 17) & (np.mod(h + 200, 8.5) < 3.4)
    fine = (cells(c.s, h, 9, 5, 31) > 0.9) & (np.mod(h + 200, 5) < 2.2)
    for s, z, a, b, k in SPOTS:
        g = k * np.exp(-((c.s - s) / a) ** 2 - ((h - z) / b) ** 2)
        f = np.maximum(f, np.where(pane, np.minimum(1, g * 1.35), g * 0.34))
    f = np.maximum(f, fine * 0.30 * (np.abs(h - 4) < 26))
    f = np.where(c.nz > 0.7, 0, f)
    # panes of blue ice along the floor of the slot, and in the bridge's prongs
    slot = dark & c.is_obj("Hull") & (c.u < 9.5) & (c.nz > 0.35) & (h > 60)
    f = np.where(slot, 0.62 * (np.mod(c.s, 80) < 62) * np.clip(1.35 - np.abs(c.u) / 6.5, 0, 1) * (0.7 + 0.3 * cells(c.s, c.u, 20, 3, 5)), f)
    f = np.where(dark & c.is_obj("Prong"), 0.8 * (np.mod(c.s, 14) < 10), f)
    f = np.where(dark & c.is_obj("Bridge"), 0.25, f)
    c.lit = np.where(dark, np.clip(f * 1.25, 0, 1), 0)[..., None] * col(0.42, 0.84, 1.0)
    return c.lit


def look(c, img):
    def lay(f, k):
        f = np.clip(f, 0, 1)[..., None]
        img[:] = img * (1 - f) + k * f
    h = -c.z
    up = c.nz > 0.6
    stone = c.on & (c.rid == 0)
    a = np.where(np.abs(c.nz) > 0.6, c.u, h)
    # plates and patches: brown stain, cool grey, as brushed on in blocks
    m1 = cells(c.s, a, 52, 26, 1) * 0.55 + cells(c.s, a, 19, 13, 2) * 0.45 + 1.1 * c.fbm(80, 19, 3)
    lay(np.where(stone, np.clip((m1 - 1.22) * 5, 0, 1) * 0.5, 0), col(0.47, 0.405, 0.335) * (0.9 + 0.2 * c.fine)[..., None])
    m2 = cells(c.s, a, 44, 31, 5) * 0.6 + cells(c.s, a, 15, 20, 6) * 0.4 + 1.1 * c.fbm(66, 77, 3)
    lay(np.where(stone, np.clip((m2 - 1.18) * 5, 0, 1) * 0.42, 0), col(0.50, 0.525, 0.545))
    lay(np.where(stone & ~up, np.clip((c.fbm(11, 63, 4) - 0.58) * 9, 0, 1) * np.clip((c.fbm(70, 15, 2) - 0.48) * 6, 0, 1) * 0.6, 0), col(0.40, 0.325, 0.255))
    # every plate its own tone, and streaks run along it
    pid = np.where(c.is_obj("Hull", "Bridge", "Prong"), 0, np.digitize(c.s, [125, 231, 361, 456, 560, 1210, 1296, 1400]) * 3 + np.where(np.abs(c.nz) > 0.6, 2, np.where(c.is_obj("Keel"), h > -80, h > 52)).astype(int) + 40 * c.is_obj("Keel"))
    tone = np.where(pid > 0, RND[pid % 256, 61], cells(c.s + 37 * np.mod(np.floor(a / 31), 3) + 90 * c.isl, a, 96, 31, 17))
    img[stone] = (img * (0.88 + 0.20 * tone)[..., None])[stone]
    st = c.fbm(7, 133, 4, 9.0)
    lay(np.where(stone, np.clip((st - 0.54) * 5, 0, 1) * 0.32, 0), col(0.40, 0.345, 0.29))
    # brick seams on the bodies of the middle, which have none of their own
    mid = stone & c.is_obj("Hull", "Bridge", "Prong")
    j = np.floor(a / 31)
    along = c.s + 37 * np.mod(j, 3) + 90 * c.isl
    d = np.minimum(np.abs(np.mod(along, 96) - 48), np.where(cells(c.s, a, 96, 31, 8) > 0.35, np.abs(np.mod(a + 200, 31) - 15.5), 9))
    line = np.where(mid, np.clip(1.35 - d / 0.75, 0, 1), 0)
    lay(line * 0.8, col(0.235, 0.215, 0.20))
    c.height[:] = np.minimum(c.height, -0.012 * np.where(mid, np.clip(1.3 - d / 0.9, 0, 1), 0))
    img[stone & (c.nz < -0.25)] *= np.array([0.86, 0.81, 0.76], np.float32)
    img[stone & c.is_obj("Keel")] *= np.array([0.93, 0.89, 0.85], np.float32)
    # frost: drifts on the decks, thick at the edges, running down the sides from them
    white = col(0.86, 0.90, 0.94)
    fr = c.fbm(26, 201, 4) * 0.7 + c.fbm(5, 211, 3) * 0.3
    lay(np.where(stone & up, np.clip((fr - 0.47) * 5, 0, 1) * 0.42, 0), white)
    edges = c.on & np.isin(c.rid, [6]) & (c.nz > -0.2)
    lay(np.where(edges, 0.10 + 0.6 * np.clip((fr - 0.44) * 7, 0, 1), 0), white)
    top = np.select([c.is_obj("Top"), c.is_obj("Keel"), c.is_obj("TailU"), c.is_obj("Wing")],
                    [np.interp(c.s, [15, 231, 672], [89, 98, 87]), np.interp(c.s, [1, 512, 561], [-10, -28, -90]), np.full(c.s.shape, 95 - 0.03 * (c.s - 1128).clip(0)), np.full(c.s.shape, 9.0)], 1e4)
    run = 2 + 24 * np.clip(c.fbm(70, 231, 2) - 0.34, 0, 1) * 2 * (0.25 + 1.1 * cells(c.s, c.s * 0, 3.1, 1e6, 12) * cells(c.s, c.s * 0, 11, 1e6, 13) + 0.3 * c.fine)
    lay(np.where(stone & ~up, np.clip((run - (top - h)) / 3.0, 0, 1) * (top - h > -4) * 0.62, 0), white)
    lay(np.where(c.on & (c.rid == 10), 1.0, 0), col(0.80, 0.90, 0.97) * (0.86 + 0.28 * c.fine)[..., None])
    img[c.on & np.isin(c.rid, [0, 6])] *= np.array([0.88, 1.03, 1.25], np.float32)      # (cooler than the sheet: the game's warm light turns it sand)
    # the machinery
    m = machine(c)
    v = np.where(up, c.u, h)
    k = 0.6 + 0.8 * cells(c.s, v, 24, 8, 7) * cells(c.s, v, 9, 3.4, 8)
    base = col(0.245, 0.26, 0.27) * k[..., None] * np.where((np.mod(c.s, 27) < 1.6) | (np.mod(v + 200, 12) < 1.1), 0.5, 1.0)[..., None]
    mm = m & (c.rid == 1)
    img[mm] = base[mm]
    g = lights(c)
    lay(g.max(2) * 1.15, np.clip(g * 1.1 + 0.04, 0, 1))


def glow(c):
    emi = lights(c).copy()
    b = c.is_obj("Bell") & (c.rid == 4)
    r = np.hypot(c.u - 60, -c.z - 30) / 14
    emi[b] = (col(0.55, 0.9, 1.0) * np.clip(1.3 - r, 0.25, 1)[..., None])[b]
    v = c.is_obj("VentGlow")
    veins = 0.35 + 0.65 * np.clip(1.5 - np.abs(np.sin(c.s * 0.07)) * 2.2, 0, 1)
    emi[v] = (col(0.40, 0.80, 1.0) * veins[..., None])[v]
    return emi


if __name__ == "__main__":
    sb.run({"name": "rhime", "art": br.ART, "seams": SEAMS, "plates": [], "glow": glow, "cull": ("Hull", "Top_R", "Keel_R", "Bridge"), "look": look, "sym": ("Hull", "Bridge", "Prongs", "VentGlow"), "line": 1.25,
            "rough": 0.78, "metallic": 0.0, "base": (0.640, 0.625, 0.595), "pale": (0.84, 0.85, 0.85), "gun": (0.20, 0.205, 0.215), "grime": (0.62, 0.56, 0.50), "seam_col": (0.20, 0.18, 0.165), "chips": 0.8, "dust": 0.05,
            "stain": 0.35, "slab": 0.06, "ao": 0.4, "edge": 0.5, "small": {"Leg": 0.45, "VentGlow": 0.25, "Bell": 0.7}, "role_small": {"dark": 0.8, "steel": 0.55, "black": 0.5, "gold": 0.4}, "glow_col": (0.12, 0.24, 0.32),
            "far_drop": ("Leg", "VentGlow")})
    lean_far("rhime")
