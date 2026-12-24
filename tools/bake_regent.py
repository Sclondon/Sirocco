# Paints and exports the Regent (tools/build_regent.py) with tools/ship_bake.py: dark worn slabs, inlaid gold lines and
# the gold sun. Lines from art/concept/regent/regent_turn.png, in its pixels.
#   blender -b --factory-startup art/ship/fleet/imperial/v2/regent.blend --python tools/bake_regent.py
import os, sys
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_regent as br
import ship_bake as sb
from ship_bake import rect

hul = lambda c: c.is_obj("Hull", "Rail", "Door") & c.tan
side = lambda c: hul(c) & (c.nx > 0.35)
top = lambda c: hul(c) & (c.nz > 0.35)
sidefar = lambda c: side(c) & (c.u > 100)
sidein = lambda c: side(c) & (c.u < 62)
bays = lambda c: side(c) & (c.u > 60) & (c.s < 374)
pod = lambda c: side(c) & (c.s > 463) & (c.u > 100)
B = br.MODS
T = lambda x: 10 + (x - 10) * 1.036
U = lambda y: abs(y - 148.5) * 1.11
tl = lambda *p: [(T(x), U(y)) for x, y in p]
SEAMS = [
    (sidein, "sz", [[(40, 170), (40, 312)], [(12, 240), (40, 225)], [(40, 244), (60, 252), (84, 253)], [(83, 260), (50, 288)], [(120, 190), (120, 210)], [(110, 268), (110, 288)],
                    [(100, 236), (100, 222), (112, 215), (137, 215)], [(100, 252), (110, 268), (137, 268)], [(120, 192), (120, 214)], [(405, 172), (412, 190)], [(316, 188), (334, 170)]]),
    (lambda c: side(c) & (c.u < 60) & (c.z > 291), "sz", [[(350, 292), (354, 316)], [(395, 293), (395, 316)], [(425, 293), (425, 316)], [(250, 316), (250, 336)], [(330, 316), (330, 336)], [(420, 316), (420, 336)],
                    [(300, 336), (300, 352)], [(390, 336), (390, 352)]]),
    (sidefar, "sz", [[(377, 208), (391, 221), (497, 221)], [(391, 259), (497, 259)], [(391, 221), (391, 259)], rect(439, 459, 268, 288), [(478, 212), (474, 221)], [(389, 192), (393, 209), (427, 209)],
                     [(393, 288), (393, 275), (430, 275), (430, 288)]]),
    (bays, "sz", [l for a, b in B for l in ([(a + 12, 228), (a + 14, 205), (b - 14, 205), (b - 12, 228)], [(a + 12, 253), (a + 14, 279), (b - 14, 279), (b - 12, 253)], [(a + 9, 223), (b - 9, 223)], [(a + 9, 258), (b - 9, 258)])]),
    (pod, "sz", [[(490, 164), (490, 232)], [(490, 249), (490, 318)], [(540, 164), (540, 182)], [(540, 300), (540, 318)], rect(541, 570, 191, 205), rect(541, 570, 276, 290), [(490, 187), (529, 187)], [(490, 293), (529, 293)], [(529, 187), (529, 232)], [(529, 249), (529, 293)]]),
    (lambda c: top(c) & (c.u < 60), "su", [tl((186, 148), (186, 123)), tl((244, 148), (244, 116)), tl((188, 163), (206, 154), (213, 140), (215, 124)), tl((330, 118), (346, 128)), tl((315, 173), (315, 123)), [(152, 0), (152, 30)], [(170, 0), (170, 30)],
                    [(120, 37), (120, 50)], [(222, 38), (222, 56)], [(285, 38), (285, 56)], [(340, 38), (340, 56)]]),
    (lambda c: top(c) & (c.u >= 60) & (c.s > 374), "su", [tl((372, 180), (380, 52)), tl((376, 72), (388, 52)), tl((402, 52), (402, 97)), tl((411, 22), (455, 22), (474, 45)), tl((458, 15), (456, 22)),
                    tl((472, 61), (472, 86)), rect(T(473), T(499), U(86), U(61)), rect(T(519), T(552), U(82), U(64)), [(505, 60), (505, 118)]]),
    (lambda c: top(c) & (c.u >= 72) & (c.s < 374), "su", [l for a, b in B for l in ([(a + 15, 108), (a + 15, 101)], [(b - 15, 108), (b - 15, 101)], [(a + 9, 106), (b - 9, 106)])]),
    (lambda c: hul(c) & (c.nz < -0.35) & (c.u >= 72) & (c.s < 374), "su", [l for a, b in B for l in ([(a + 15, 108), (a + 15, 101)], [(b - 15, 108), (b - 15, 101)], [(a + 9, 106), (b - 9, 106)])]),
    (lambda c: hul(c) & (c.nz < -0.35) & (c.u < 60), "su", [[(250, 0), (250, 50)], [(440, 0), (440, 50)], [(180, 0), (180, 40)], [(60, 0), (60, 36)], [(110, 0), (110, 50)]]),
    (lambda c: hul(c) & (c.ny > 0.35) & (c.s < 60), "uz", [[(30, 176), (30, 306)], [(24, 170), (24, 312)]]),
    (lambda c: hul(c) & (c.z < 168), "sz", [[(380, 126), (380, 137)], [(405, 142), (405, 152)], [(392, 153), (398, 163)]]),
]
GILT = [
    (sidein, "sz", [[(60, 170), (60, 198), (40, 214)], [(60, 198), (85, 198)], [(50, 312), (50, 288), (58, 281)], [(100, 256), (100, 238)], [(152, 184), (192, 184)], [(197, 184), (251, 184)], [(197, 297), (251, 297)], [(256, 297), (310, 297)]]),
    (sidefar, "sz", [rect(413, 481, 230, 250), [(419, 190), (419, 230)], [(419, 250), (419, 290)], [(475, 226), (475, 212), (490, 208)]]),
    (bays, "sz", [l for a, b in B for l in ([(a + 10, 228), (a + 10, 206)], [(b - 10, 228), (b - 10, 206)], [(a + 10, 253), (a + 10, 276)], [(b - 10, 253), (b - 10, 276)])]),
    (lambda c: top(c) & (c.u >= 60), "su", [[(T(408), 90), (T(408), 148)], [(522, 60), (522, 122)]] + [l for a, b in B for l in ([(a, 95), (a + 9, 95)], [(b - 9, 95), (b, 95)], [(a + 11, 76), (b - 11, 76)])]),
    (lambda c: top(c) & (c.u < 60), "su", [[(62, 14), (62, 36)], [(155, 18), (192, 18)], [(326, 0), (326, 28)], [(197, 50), (251, 50)]]),
    (lambda c: top(c) & (c.z < 140), "su", [[(362, 17), (374, 27), (404, 27)]]),
    (lambda c: hul(c) & (c.z < 172) & (c.z > 148) & (c.s > 338) & (c.s < 440), "sz", [[(352, 157), (398, 157), (406, 152)]]),
    (lambda c: hul(c) & (c.z > 334) & (c.nx > 0.35), "sz", [[(250, 341), (455, 341)]]),
]


def look(c, img):
    # the bridge's slit is lit gold, darker behind the bars
    m = (c.rid == 3)
    img[m] = c.col(0.80, 0.58, 0.22)
    # the disc behind the rays sits in the shade
    # the sun is beaten metal: darker toward the hub and in the creases, bright at the rays' ends
    au = c.is_obj("Sun") & np.isin(c.rid, [10, 11])
    r = np.hypot(c.u, c.z - 119)
    k = (0.62 + 0.48 * np.clip((r - 34) / 60, 0, 1)) * (1 + 0.45 * (c.streak - 0.5) + 0.3 * (c.fine - 0.5))
    k = np.where(r < 36, 0.78 + 0.35 * np.clip(1 - r / 30, 0, 1), k)
    img[au] *= k[..., None][au]
    d = c.is_obj("Sun") & (np.abs(c.s - 446) < 2.4) & (np.isin(c.rid, [10, 11]))
    img[d] *= 0.62


def glow(c):
    emi = np.zeros(c.on.shape + (3,), np.float32)
    g = (c.rid == 4) & c.is_obj("Bell")
    emi[g] = c.col(1.0, 0.86, 0.52)
    r = c.is_obj("Bell") & (c.rid == 2)
    emi[r] = c.col(0.55, 0.40, 0.18)
    emi[c.rid == 3] = c.col(1.0, 0.74, 0.32)
    hold = (c.rid == 2) & c.is_obj("Hull") & (c.s < 374)
    emi[hold] = (c.col(0.85, 0.58, 0.24) * (0.35 + 0.65 * np.clip(1 - np.abs(c.z - 240.5) / 14, 0, 1))[..., None])[hold]
    core = c.is_obj("Core")
    emi[core] = c.col(0.30, 0.19, 0.07)
    au = c.is_obj("Sun") & np.isin(c.rid, [10, 11])
    emi[au] = c.col(0.85, 0.62, 0.27)
    # the gold lines catch a little light of their own, so the dark hull still reads against space
    emi += (c.gilt * c.is_obj("Hull", "Rail"))[..., None] * c.col(0.24, 0.16, 0.06) * (c.rid == 0)[..., None]
    return emi


sb.run(dict(name="regent", art=br.ART, seams=SEAMS, plates=[], gilt=GILT, glow=glow, look=look, cull=("Hull",), sym=("Hull", "Core"), stain=0.35,
            small={"Leg": 0.5, "Core": 0.4, "Sun": 0.9}, role_small={"black": 0.35, "steel": 0.6, "dark": 0.6}, base=(0.098, 0.114, 0.160), gun=(0.055, 0.062, 0.082),
            grime=(0.62, 0.61, 0.60), pale=(0.27, 0.295, 0.36), seam_col=(0.030, 0.032, 0.040), chips=0.5, chip_col=(0.09, 0.095, 0.11), dust=0.0, edge=0.5, edge2=0.35, slab=0.5, gold=(0.64, 0.445, 0.18),
            line=1.3, glow_col=(0.45, 0.36, 0.20), ao=0.6))
