# Paints and exports House Sable's ship (tools/build_sable.py) with tools/ship_bake.py: near-black ceramic plates, worn
# silver on every edge, the violet strip. Seams read off the painting through its camera: (across from the slot, h).
#   blender -b --factory-startup art/ship/houses/sable/v2/sable.blend --python tools/bake_sable.py
import os, sys
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_sable as b
import ship_bake as sb

R = lambda a0, a1, h0, h1: [(a0, h0), (a1, h0), (a1, h1), (a0, h1), (a0, h0)]
# the pillar's two faces in the painting: the bow face's halves (they differ: one goes on the bow and stern, one on the sides)
ONE = [[(102, 1104), (64, 1101), (39, 1067), (20, 1068)], [(118, 967), (74, 968), (62, 1024), (20, 1022)], [(62, 1014), (64, 931), (22, 929)], [(58, 1195), (58, 1151), (34, 1151)], [(58, 1151), (63, 1104)], R(29, 56, 911, 924),
       [(67, 862), (71, 668)], [(134, 764), (71, 763)], [(68, 777), (23, 778)], [(70, 687), (25, 687)], [(110, 732), (111, 685), (71, 682)], [(118, 839), (69, 822)],
       [(134, 676), (60, 597), (60, 505), (26, 472)], [(60, 559), (21, 559)], [(70, 700), (73, 610)], [(115, 446), (114, 377), (72, 357), (65, 296)], [(109, 460), (39, 451)], [(68, 902), (66, 864)], [(92, 902), (90, 864)],
       [(135, 222), (116, 219), (60, 177), (58, 149), (36, 130), (22, 130)], [(75, 288), (73, 188)], [(30, 122), (26, 20)], [(102, 84), (62, 41), (57, 66)]]
TWO = [[(65, 1202), (67, 1104)], [(108, 1104), (71, 1103), (47, 1066), (22, 1066)], [(72, 1102), (76, 967), (118, 967)], [(32, 1024), (70, 1021), (70, 905)], R(30, 52, 915, 930), [(70, 902), (72, 864)], [(50, 902), (52, 864)],
       [(136, 674), (69, 596), (69, 507), (39, 471), (22, 455)], [(72, 700), (73, 596)], [(24, 557), (69, 557)], [(150, 443), (120, 430), (120, 377), (76, 349), (72, 296)], [(24, 683), (76, 683)], [(78, 862), (76, 700)],
       [(78, 800), (100, 800), (100, 862)], [(100, 740), (136, 742)], [(100, 800), (100, 700)], [(124, 221), (64, 175), (63, 148), (27, 129)], [(46, 128), (28, 116), (32, 24)], [(72, 72), (60, 47), (79, 66)], [(80, 281), (67, 180)], [(23, 235), (66, 236)]]
Z = lambda ls: [[(a, -h) for a, h in l] for l in ls]
SG = lambda ls, k: [[(k * a, -h) for a, h in l] for l in ls]
arm = lambda c: c.is_obj("Pil", "Foot") & c.tan & (np.abs(c.nz) < 0.7)
fore = lambda c: arm(c) & (np.abs(c.ny) > 0.6)
SEAMS = [
    (fore, "uz", Z(ONE)),
    (lambda c: arm(c) & (c.nx > 0.6), "sz", SG(TWO, 1) + SG(TWO, -1)),
    (lambda c: c.is_obj("Heart"), "uz", [[(0, -90), (0, -1190)]]),
]


def runs(c, x, cell, seed):
    """0..1 per texel: thin runs down the plates, steady along the height, drawn at random places across them."""
    t = np.random.default_rng(seed).random(4096).astype(np.float32)
    i = np.floor(x / cell)
    f = x / cell - i
    a, b = t[(i.astype(int)) % 4096], t[(i.astype(int) + 1) % 4096]
    return a * (1 - f) + b * f


def mid(c):
    return c.fbm(16, 201, 4, 3.0)


def look(c, img):
    """Silver where the black has worn off: ragged bands along every edge, broad at the shoulders' corners."""
    h = -c.z
    w = np.interp(h, [l for l, _ in b.LEVELS], [v for _, v in b.LEVELS])
    side = c.nx > np.abs(c.ny)
    a = np.where(side, np.abs(c.s), c.u)                    # across the face from the slot's middle
    m = arm(c) & (a > 18)
    n = c.fbm(26, 141, 4)
    f = c.fbm(7, 151, 3)
    rag = 9 * (n - 0.42) + 5 * (f - 0.5)
    edge = np.minimum(a - b.SLOT, w - a)                    # to the slot, to the corner
    lev = np.full(h.shape, 1e9, np.float32)
    for l in (0, 292, 353, 863, 902, 1207):
        lev = np.minimum(lev, np.abs(h - l))
    corner = np.clip(1 - np.hypot(np.clip(w - a, 0, None), lev) / 42, 0, 1)
    notch = (h > 440) & (h < 645) & (w - a < 36)
    d = np.minimum(np.where(notch, 1e3, edge) - 2.6 - rag * 0.3, lev - 2.6 - rag * 0.5) - 15 * corner * np.clip((n - 0.33) * 4, 0, 1)
    d = np.where((h > 863) & (h < 902), d - 5 - 15 * np.clip((n - 0.45) * 4, 0, 1), d)            # the shoulder, worn most
    k = (np.clip(0.6 - d / 1.6, 0, 1) * m)[..., None] * (0.72 + 0.28 * np.clip(f * 2 - 0.5, 0, 1))[..., None]
    silver = c.col(0.51, 0.515, 0.535) * (0.68 + 0.62 * c.fine)[..., None]
    rim = (np.clip(1 - np.abs(d - 1.4) / 1.1, 0, 1) * m * 0.6)[..., None]                          # the broken lip of the black
    img[:] = img * (1 - k) + silver * k
    img[:] = img * (1 - rim * (1 - k)) + c.col(0.05, 0.05, 0.06) * rim * (1 - k)
    # a breath of violet in the black, uneven
    tint = (np.clip((c.fbm(60, 161, 2) - 0.5) * 5, -1, 1) * m)[..., None] * (1 - k)
    img[:] = img * (1 + tint * c.col(0.02, -0.015, 0.045))
    # smaller plates within the big ones, some browner, some paler, each with a fine dark outline; runs down the faces
    r = np.floor((h + 13) / 61.0)
    q = (a - 22) / 39.0 + 0.37 * (r % 3)
    t = np.modf(np.abs(np.sin(r * 12.9898 + np.floor(q) * 78.233 + side * 5.1 + c.obj * 3.7) * 43758.5453))[0]
    plate = m & ~notch
    tone = np.where(t > 0.72, 1.10, np.where(t < 0.25, 0.89, 1.0))
    img[plate] = (img * (1 + (tone[..., None] - 1) * (1 - k)))[plate]
    b2 = ((t > 0.42) & (t < 0.56) & plate)[..., None] * 0.16 * (1 - k)
    img[:] = img * (1 - b2) + c.col(0.21, 0.165, 0.15) * b2
    line = np.minimum(np.abs((h + 13) % 61.0 - 0.5), np.abs(q % 1.0) * 39.0)
    ln = (np.clip(1.3 - line, 0, 1) * plate * (np.abs(tone - 1) > 0.05) * 0.55)[..., None] * (1 - k)
    img[:] = img * (1 - ln) + c.col(0.04, 0.04, 0.045) * ln
    run = (np.clip((runs(c, a + 300 * side, 1.9, 5) - 0.60) * 4, 0, 1) * np.clip(1.1 - ((1207 - h) % 172) / (50 + 130 * runs(c, a, 7.0, 6)), 0, 1) * m * 0.30)[..., None] * (1 - k)
    img[:] = img * (1 - run) + c.col(0.30, 0.29, 0.29) * run
    inn = notch & m
    img[inn] = img[inn] * 0.75
    # the strip itself is violet stuff, not a black slot with a light in it
    strip = c.is_obj("Hull") & (np.abs(c.ny) > 0.7) & (np.abs(np.abs(c.s) - (w - 17)) < 5) & (c.u < 11.5)
    img[strip] = (c.col(0.26, 0.14, 0.58) * (0.6 + 0.8 * mid(c))[..., None])[strip]


def glow(c):
    h = -c.z
    emi = np.zeros(c.on.shape + (3,), np.float32)
    flow = np.clip(0.78 + 2.4 * (c.fbm(16, 201, 4, 3.0) - 0.47), 0.42, 1.15)
    violet = c.col(0.40, 0.16, 1.0)
    w = np.interp(h, [l for l, _ in b.LEVELS], [v for _, v in b.LEVELS])
    a = c.is_obj("Hull") & (np.abs(c.ny) > 0.7) & (np.abs(np.abs(c.s) - (w - 17)) < 5) & (c.u < 11.5)
    fade = np.clip((1200 - h) / 60, 0, 1) * np.clip((h - 8) / 40, 0, 1)
    emi[a] = (violet * (flow * fade * np.clip((11.5 - c.u) / 2, 0, 1))[..., None])[a]
    # its light on the slot's walls, bow and stern
    a = (c.is_obj("Hull") | c.is_obj("Pil", "Foot")) & c.dark & (c.u < 27) & (np.abs(c.s) > w - 60) & (emi.sum(-1) == 0)
    emi[a] = (violet * 0.13 * fade[..., None])[a]
    v = c.is_obj("VentGlow")
    emi[v] = (violet * flow[..., None])[v]
    v = c.is_obj("Heart")
    emi[v] = (c.col(0.50, 0.24, 1.0) * np.clip(flow + 0.15, 0, 1.2)[..., None])[v]
    emi[c.is_obj("Bell") & (c.rid == 4)] = c.col(0.55, 0.30, 1.0)
    t = c.is_obj("Bell") & (c.rid == 2)
    emi[t] = (c.col(0.22, 0.09, 0.55))
    return np.clip(emi, 0, 1)


if __name__ == "__main__":
    sb.run(dict(name="sable", art=b.ART, seams=SEAMS, plates=[], glow=glow, look=look, cull=("Hull", "PilF_R", "PilB_R", "FootF_R", "FootB_R", "SpireF_R", "SpireB_R"), sym=("Hull", "Heart"),
                small={"VentGlow": 0.25, "Bell": 0.5, "Heart": 0.4, "Spire": 0.6, "Lance": 0.8, "Hull": 0.8}, role_small={"dark": 0.55, "steel": 0.6}, base=(0.228, 0.233, 0.246), gun=(0.105, 0.105, 0.122),
                pale=(0.50, 0.51, 0.54), seam_col=(0.03, 0.03, 0.035), grime=(0.8, 0.76, 0.74), chip_col=(0.10, 0.09, 0.09), chips=0.3, stain=0.8, line=1.5, ao=0.4, dust=0.0, slab=0.05,
                glow_col=(0.26, 0.14, 0.58), emission=1.7, grain=0.5, metallic=0.2, rough=0.6, edge=1.1))
