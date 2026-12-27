# Paints and exports House Karst's ship (tools/build_karst.py) with tools/ship_bake.py. Seams read off the painting through
# its camera, in the build's units: (s back from the prow, h up).
#   blender -b --factory-startup art/ship/houses/karst/v2/karst.blend --python tools/bake_karst.py
import os, sys
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_karst as b
import ship_bake as sb

H = lambda *ls: [[(s, -h) for s, h in l] for l in ls]          # (s, h) as the painter wants it: z runs down
R = lambda s0, s1, h0, h1: [(s0, h0), (s1, h0), (s1, h1), (s0, h1), (s0, h0)]
up = lambda c: c.is_obj("Upper") & c.tan & (c.nx > 0.5)
lo = lambda c: c.is_obj("Lower") & c.tan & (c.nx > 0.5)
flat = lambda c: c.tan & (c.nz > 0.8)
prow = lambda c: c.is_obj("Upper", "Lower") & c.tan & (c.ny > 0.7)
cowlA = lambda c: c.is_obj("CowlA") & c.tan & (c.nz > 0.4)
cowlB = lambda c: c.is_obj("CowlB") & c.tan & (c.nz > 0.4)
side = lambda c: c.is_obj("Hull") & c.tan & (c.nx > 0.45)
boom = lambda c: side(c) & (c.s > 1050)
under = lambda c: side(c) & (c.s > 645) & (c.s < 1050) & (-c.z < 205)
stk = lambda c: (c.is_obj("Stack") | (c.is_obj("Hull") & (-c.z > 335) & (c.s > 815) & (c.s < 900))) & c.tan & (np.abs(c.nz) < 0.5)
fin = lambda c: c.is_obj("Fin") & c.tan
SEAMS = [
    (up, "sz", H([(100, 300), (105, 246), (108, 209)], [(105, 246), (37, 248), (-5, 251)], [(72, 247), (73, 211)], [(36, 248), (37, 212)], [(45, 300), (48, 249)], [(39, 300), (38, 280)],
                 [(159, 271), (106, 272)], [(142, 291), (142, 271)], [(156, 291), (158, 234), (177, 232)], [(177, 232), (109, 233)], [(179, 237), (181, 208)], [(192, 236), (179, 237)],
                 [(15, 230), (15, 213)], [(15, 230), (-3, 232)], [(73, 217), (37, 220)], [(207, 296), (0, 296)],
                 [(584, 299), (612, 237), (590, 228), (588, 214)], [(689, 224), (590, 228)], [(593, 290), (601, 263)], [(645, 256), (613, 257)], [(640, 296), (502, 296)], [(387, 292), (351, 296)],
                 [(400, 229), (316, 231)], [(383, 261), (362, 262)], [(306, 258), (220, 260)], [(310, 230), (275, 206)], [(222, 236), (196, 236), (196, 213)], [(226, 213), (200, 214)],
                 [(498, 282), (482, 300)], [(288, 298), (263, 299)], [(449, 296), (381, 296)], [(559, 267), (564, 258)], [(470, 296), (478, 262), (510, 262)], [(250, 300), (246, 262)],
                 [(545, 296), (572, 216)], [(520, 311), (640, 311)], [(480, 330), (480, 300)], [(520, 330), (520, 300)], [(612, 330), (612, 300)])),
    (lo, "sz", H([(435, 182), (433, 129)], [(432, 160), (333, 166)], [(433, 129), (323, 135)], [(280, 188), (275, 139)], [(276, 158), (190, 163)], [(649, 159), (647, 121), (568, 126)],
                 [(615, 179), (623, 122)], [(503, 145), (494, 122)], [(498, 141), (460, 144)], [(115, 193), (115, 152)], [(78, 195), (77, 155)], [(78, 174), (25, 178)], [(64, 192), (26, 195)],
                 [(24, 200), (23, 158)], [(59, 173), (59, 158)], [(113, 158), (76, 161)], [(175, 177), (125, 182)], [(5, 199), (6, 165), (27, 164)], [(385, 184), (380, 134)], [(235, 192), (235, 143)])),
    (prow, "uz", H([(17, 262), (34, 266)], [(23, 262), (22, 232), (30, 226)], [(20, 238), (46, 240)], [(42, 262), (45, 232), (55, 230)], [(24, 224), (52, 226)], [(35, 238), (37, 213)], [(29, 296), (28, 278)],
                   [(50, 198), (34, 164)], [(18, 188), (32, 190), (31, 200)], [(20, 180), (42, 182)], [(34, 182), (33, 163)])),
    (lambda c: c.is_obj("Upper") & flat(c), "su", [[(100, 10), (100, 40)], [(45, 10), (45, 40)], [(152, 10), (152, 28), (210, 28)], [(250, 10), (250, 40)], [(340, 10), (340, 26), (378, 26)], [(430, 10), (430, 40)], [(0, 21), (45, 21)], [(100, 24), (152, 24)],
                                                    [(520, 10), (520, 30)], [(580, 10), (580, 30)], [(480, 19), (640, 19)]]),
    (cowlA, "su", [[(697, 15), (704, 54), (767, 56)], [(704, 54), (722, 68)], [(679, 31), (654, 36)], [(722, 68), (654, 69)], [(722, 68), (742, 109)], [(653, 104), (838, 104)], [(707, 90), (707, 109)], [(827, 53), (738, 55)],
                   [(822, 76), (724, 73)], [(759, 15), (774, 52)], [(664, 20), (664, 104)], [(827, 20), (827, 104)], [(790, 74), (798, 104)]]),
    (lambda c: c.is_obj("CowlA") & c.tan & (c.nx > 0.75), "sz", H([(700, 260), (703, 241)], [(764, 260), (762, 241)], [(664, 262), (664, 240)])),
    (cowlB, "su", [[(960, 15), (966, 52)], [(916, 52), (1040, 54)], [(1002, 54), (1008, 94)], [(916, 94), (1040, 94)], [(916, 18), (916, 94)], [(1040, 18), (1040, 94)], [(966, 74), (1002, 74)]]),
    (boom, "sz", H([(1082, 325), (1221, 259)], [(1161, 327), (1264, 266)], [(1251, 326), (1324, 283)], [(1371, 325), (1407, 288)], [(1397, 294), (1096, 295)], [(1240, 323), (1085, 318)], [(1136, 306), (1214, 270)],
                   [(1120, 210), (1150, 140)], [(1205, 216), (1250, 160)], [(1310, 220), (1350, 178)], [(1400, 224), (1425, 190)], [(1125, 186), (1360, 200)], [(1160, 322), (1160, 346)])),
    (under, "sz", H([(700, 201), (703, 182)], [(764, 201), (762, 182)], [(1005, 192), (1003, 172)], [(660, 150), (836, 146)], [(700, 182), (735, 92)], [(764, 182), (800, 92)], [(700, 118), (790, 116)],
                    [(960, 172), (985, 104)], [(915, 140), (1040, 138)])),
    (stk, "sz", H([(815, 441), (890, 436)], [(815, 412), (846, 412), (856, 400), (900, 398)], [(866, 398), (872, 336)], [(850, 457), (850, 412)], [(836, 398), (834, 340)])),
    (stk, "uz", H([(8, 398), (60, 398)], [(30, 440), (30, 410)], [(42, 398), (44, 340)], [(8, 372), (30, 372)])),
    (fin, "su", [[(1040, 80), (1100, 82)], [(1062, 120), (1112, 124)], [(1070, 60), (1092, 150)]]),
    (lambda c: c.is_obj("Hull") & flat(c), "su", [[(1120, 30), (1120, 90)], [(1200, 20), (1200, 90)], [(1290, 20), (1290, 90)], [(1390, 20), (1390, 90)], [(1200, 56), (1390, 56)], [(700, 0), (700, 24)], [(770, 0), (770, 24)], [(900, 0), (900, 20)], [(960, 0), (960, 20)]]),
]
PLATES = [
    (up, "sz", (560, 606, -300, -258), "soft"), (up, "sz", (330, 372, -290, -236), "soft"), (up, "sz", (110, 150, -268, -238), "soft"), (cowlA, "su", (708, 760, 18, 52), "soft"),
    (cowlA, "su", (746, 820, 80, 100), "soft"), (boom, "sz", (1262, 1322, -322, -298), "soft"),
]
STRIPE = (0.60, 0.30, 0.12)


def runs(c, x, cell, seed):
    """0..1 per texel: thin runs down the plates, steady along the height, drawn at random places across them."""
    t = np.random.default_rng(seed).random(4096).astype(np.float32)
    i = np.floor(x / cell)
    f = x / cell - i
    a, b = t[(i.astype(int)) % 4096], t[(i.astype(int) + 1) % 4096]
    return a * (1 - f) + b * f


def look(c, img):
    """Rust along the plates' feet and edges, blue-grey patches left of the old paint, the worn orange stripe."""
    h = -c.z
    steel = (c.tan | c.dark) & c.on
    n = c.fbm(34, 141, 4)
    m = c.fbm(11, 151, 4)
    rust = np.clip((0.55 * n + 0.45 * m - 0.52) * 9, 0, 1) * 0.5
    foot = np.clip(1 - (h - 212) / 26, 0, 1) * c.is_obj("Upper") + np.clip(1 - (h - 150) / 40, 0, 1) * (h < 200)
    rust = np.clip(rust + 0.45 * foot * np.clip((m - 0.40) * 6, 0, 1), 0, 0.72) * c.tan
    r = rust[..., None]
    brown = c.col(0.235, 0.165, 0.128) * (0.8 + 0.5 * c.mid)[..., None]
    img[steel] = (img * (1 - r) + brown * r)[steel]
    blue = (np.clip((c.fbm(27, 171, 3) - 0.55) * 10, 0, 1) * 0.5 * (1 - rust) * c.tan)[..., None]
    img[steel] = (img * (1 - blue) + c.col(0.255, 0.285, 0.325) * (0.85 + 0.3 * c.fine)[..., None] * blue)[steel]
    # rain and rust run down from the plates' heads, each stopping at its own height
    run = np.clip((runs(c, c.s, 2.6, 5) - 0.62) * 4, 0, 1) * np.clip(1.15 - ((300 - h) % 88) / (30 + 75 * runs(c, c.s, 9.0, 6)), 0, 1)
    run = (run * up(c) * 0.42)[..., None]
    img[:] = img * (1 - run) + c.col(0.12, 0.095, 0.085) * run
    pale = (np.clip((runs(c, c.s, 3.4, 8) - 0.72) * 5, 0, 1) * np.clip((c.fbm(20, 211, 3) - 0.45) * 5, 0, 1) * c.tan * (np.abs(c.nz) < 0.6) * 0.16)[..., None]
    img[:] = img * (1 - pale) + c.col(0.46, 0.46, 0.47) * pale
    mid = 282.5 - 5.0 * c.s / 655.0 + 0.0
    d = np.abs(h - mid - 0) / 4.6
    keep = np.clip((0.6 * c.fbm(15, 181, 4) + 0.4 * c.fine - 0.36) * 9, 0, 1)
    st = (np.clip((1.05 - d) * 6, 0, 1) * keep * up(c) * (c.s < 655) * (1 - 0.8 * c.seam))[..., None]
    img[:] = img * (1 - st) + c.col(*STRIPE) * (0.85 + 0.3 * c.mid)[..., None] * st


def lamps(c, period, share, seed):
    """Short lit slits along s, some out."""
    i = np.floor(c.s / period)
    on = np.modf(np.abs(np.sin(i * 12.9898 + seed) * 43758.5))[0] < share
    a = np.abs((c.s / period) % 1 - 0.5) < 0.33
    return (on & a).astype(np.float32)


def glow(c):
    h = -c.z
    emi = np.zeros(c.on.shape + (3,), np.float32)
    red = c.col(1.0, 0.20, 0.045)
    # the furnaces: the slot under each collar, the hearth amidships
    n = np.clip(0.1 + 1.6 * (c.fbm(9, 201, 3) - 0.18), 0, 1.1)
    a = c.is_obj("Hull") & (c.s > 655) & (c.s < 832) & (h > 196) & (h < 238) & (c.u < 100) & ((c.rid == 2) | c.dark)
    emi[a] = (red * (np.clip(1.15 - (c.s - 655) / 230, 0.25, 1) * n * np.clip(0.25 + (h - 200) / 30, 0.25, 1))[..., None] * 0.85)[a]
    a = c.is_obj("Hull") & c.dark & (c.s > 655) & (c.s < 832) & (h > 196) & (h < 238) & (c.ny > 0.5)
    emi[a] *= 0.18
    a = c.is_obj("Hull") & (c.rid == 2) & (c.s > 388) & (c.s < 466) & (c.u > 34)
    emi[a] = (red * (np.clip(1 - np.abs(c.s - 420) / 60, 0.2, 1) * n)[..., None])[a]
    a = c.is_obj("Hull") & (c.dark | (c.rid == 1)) & (c.s > 385) & (c.s < 600) & (c.u > 28) & (h > 168) & (h < 246)
    emi[a] = np.maximum(emi, red * (0.17 * np.clip(1.2 - np.abs(c.s - 450) / 110, 0, 1) * n)[..., None])[a]
    # small lamps along the prow's gap, in its front and along the stern's
    a = c.is_obj("Hull") & (c.rid != 0) & (c.s > 20) & (c.s < 384) & (np.abs(h - 206 + c.s * 0.03) < 1.3) & (c.nx > 0.5)
    emi[a] = (c.col(1.0, 0.30, 0.07) * lamps(c, 13.0, 0.42, 3.0)[..., None])[a]
    a = c.is_obj("Hull") & (c.rid != 0) & (c.s > 1050) & (c.nx > 0.5) & ((np.abs(h - 229) < 1.6) | (np.abs(h - 245) < 1.6)) & (c.u < 90)
    emi[a] = (c.col(1.0, 0.24, 0.05) * lamps(c, 26.0, 0.45, 5.0)[..., None])[a]
    a = c.is_obj("Hull") & (c.rid != 0) & (c.s < 32) & (c.ny > 0.5) & (np.abs(c.u - 16) < 1.2) & (h > 196) & (h < 222)
    emi[a] = c.col(1.0, 0.26, 0.05)
    a = c.is_obj("Hull") & c.dark & (c.nz > 0.6) & (h > 280) & (h < 296)
    emi[a] = (c.col(0.8, 0.18, 0.04) * lamps(c, 17.0, 0.3, 9.0)[..., None])[a]
    a = c.is_obj("Stack") & ((c.rid == 4) | (c.rid == 2))
    emi[a] = c.col(0.9, 0.17, 0.035)
    emi[c.is_obj("Bell") & (c.rid == 4)] = c.col(1.0, 0.22, 0.05)
    t = c.is_obj("Bell") & (c.rid == 2)
    emi[t] = (c.col(0.6, 0.12, 0.025) * np.clip(1 - np.abs(c.s - 1470) / 26, 0, 1)[..., None])[t]
    v = c.is_obj("VentGlow")
    emi[v] = (c.col(1.0, 0.22, 0.05) * n[..., None])[v]
    return np.clip(emi, 0, 1)


if __name__ == "__main__":
    sb.run(dict(name="karst", art=b.ART, seams=SEAMS, plates=PLATES, glow=glow, look=look, cull=("Hull", "Upper_R", "Lower_R", "CowlA_R", "CowlB_R"), sym=("Hull", "Gun"),
                small={"Leg": 0.35, "VentGlow": 0.1, "Bell": 0.6, "Gun": 0.6, "Upper": 1.15}, role_small={"black": 0.55, "steel": 0.5, "dark": 0.5}, base=(0.262, 0.282, 0.318), gun=(0.125, 0.128, 0.14),
                pale=(0.47, 0.465, 0.455), seam_col=(0.07, 0.068, 0.07), grime=(0.62, 0.55, 0.50), chip_col=(0.19, 0.135, 0.105), chips=0.7, stain=1.0, line=1.7, ao=0.5, dust=0.06, slab=0.24, edge=1.2,
                grain=0.35, far_small=0.42, metallic=0.25, rough=0.72))
