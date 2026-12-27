# Paints and exports House Astrel's ship (tools/build_astrel.py) with tools/ship_bake.py: aged cream blocks laid out round
# each ring in its own frame, bronze, the near-black blue ball in eight pieces with violet between them. (After
# tools/build_house_scripted.py's painting, whose blocks, colours and even fill are kept.)
#   blender -b --factory-startup art/ship/houses/astrel/v2/astrel.blend --python tools/bake_astrel.py
import os, sys
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_astrel as b
import ship_bake as sb


def hash1(*a):
    h = np.zeros(a[0].shape, np.float64)
    for k, x in enumerate(a):
        h = h + np.asarray(x, np.float64) * (12.9898 + 31.7 * k)
    return np.modf(np.abs(np.sin(h) * 43758.5453))[0].astype(np.float32)


def near(x, period):
    """How far x is from the nearest whole number of periods."""
    return np.abs((x / period + 0.5) % 1.0 - 0.5) * period


def rings(c):
    p = np.stack([c.x, -c.s, -c.z], -1)
    n = np.stack([c.sx, c.ny, c.nz], -1)
    for k in b.RINGS:
        m = c.is_obj("Ring" + k)
        f = np.array(b.FR[k], np.float32)
        l, ln = p @ f, n @ f
        th = np.arctan2(l[..., 1], l[..., 0])
        yield k, m, th, np.hypot(l[..., 0], l[..., 1]), l[..., 2], ln[..., 0] * np.cos(th) + ln[..., 1] * np.sin(th), ln[..., 2]


def look(c, img):
    fine, mid = c.fine, c.mid
    grain = (1 + 0.16 * (mid - 0.5) + 0.04 * (fine - 0.5))[..., None]
    stain = np.clip((c.fbm(22, 141, 4) - 0.50) * 6, 0, 1)
    for k, m, th, r, z, out, ax in rings(c):
        _, rad, w, d = b.RINGS[k]
        stone = m & c.tan
        face = np.abs(ax) < 0.6                               # the broad outer face, against the two sides
        n = int(round(2 * np.pi * rad / 94))
        arc = th / (2 * np.pi) * n
        v = np.where(face, z / w, (r - rad) / d)
        cut = 0.12 + 0.5 * (hash1(np.floor(arc), np.sign(ax) * (~face) + 3.0) - 0.5)
        row = np.where(v > cut, 1.0, 0.0)
        # each course is a block or two long; one side now and then in halves
        half = hash1(np.floor(arc), row + 7, face * 1.0) > 0.6
        a2 = arc + 0.5 * row
        seam = near(a2, 1.0) * 94
        seam = np.where(half, np.minimum(seam, near(a2 + 0.5, 1.0) * 94), seam)
        seam = np.minimum(seam, np.abs(v - cut) * np.where(face, w, d))
        wob = 1.3 * (c.fbm(9, 151, 3) - 0.5)
        line = np.clip(1.5 - (seam + wob) / 1.0, 0, 1)
        tone = 0.74 + 0.36 * hash1(np.floor(a2 * np.where(half, 2, 1)), row, face * 1.0 + 11)
        hue = hash1(np.floor(a2 * np.where(half, 2, 1)), row + 5, face * 1.0 + 31)[..., None]
        s = (c.col(0.61, 0.565, 0.49) * (1 - hue) + c.col(0.565, 0.54, 0.49) * hue) * tone[..., None] * grain
        # old dirt: broad brown weathering, darker toward the joints, runs across the faces
        s = s * (1 - 0.62 * stain[..., None]) + c.col(0.40, 0.325, 0.245) * grain * 0.62 * stain[..., None]
        grime = np.clip(1.0 - seam / 13.0, 0, 1) ** 1.5 * np.clip(0.35 + 1.6 * (c.fbm(13, 171, 3) - 0.35), 0.1, 1) * 0.62
        s = s * (1 - grime[..., None]) + c.col(0.27, 0.205, 0.145) * grime[..., None]
        run = np.clip((hash1(np.floor(th * rad / 2.6), face * 1.0) - 0.80) * 6, 0, 1) * np.clip((c.fbm(26, 181, 3) - 0.42) * 6, 0, 1) * 0.40
        s = s * (1 - run[..., None]) + c.col(0.22, 0.165, 0.12) * run[..., None]
        # spalled edges: the skin of the stone broken off along the joints in ragged bites, a pale lip round each
        bite = seam + 13 * (c.fbm(11, 161, 4) - 0.40)
        spall = np.clip(1.0 - (bite - 1.5) / 0.9, 0, 1)
        lip = np.clip(1 - np.abs(bite - 3.6) / 1.2, 0, 1) * 0.55
        s = s * (1 - lip[..., None]) + c.col(0.70, 0.655, 0.565) * lip[..., None]
        s = s * (1 - 0.85 * spall[..., None]) + c.col(0.335, 0.265, 0.19) * (0.7 + 0.6 * mid)[..., None] * 0.85 * spall[..., None]
        line = np.clip(1.5 - (seam + 0.6 * wob) / 1.15, 0, 1)
        s = s * (1 - line[..., None]) + c.col(0.085, 0.065, 0.05) * line[..., None]
        chip = spall
        # window slits in pairs on a few blocks, cuts on others
        q = (a2 % 1.0 - 0.5) * 94
        pick = hash1(np.floor(a2), row + 21, face * 1.0)
        slit = face & (pick > 0.80) & (np.abs(np.abs(q) - 4.5) < 1.7) & (np.abs(z - np.sign(v - cut) * w * 0.5) < 7)
        tee = face & (pick < 0.12) & (((np.abs(q - 6) < 1.5) & (np.abs(z - np.sign(v - cut) * w * 0.45 - 4) < 8)) | ((np.abs(q) < 7.5) & (np.abs(z - np.sign(v - cut) * w * 0.45 + 3) < 1.6)))      # an L cut in the stone
        s[slit | tee] = c.col(0.13, 0.10, 0.09)
        img[stone] = s[stone]
        c.height[stone] = np.minimum(-0.012 * np.maximum(line, chip * 0.4), np.where(slit | tee, -0.012, 0))[stone]
        # the works in the inner channel: a run of small blocks and dark slots
        ch = m & c.dark
        i = np.floor(th * rad / 13)
        q = hash1(i, np.floor(z / 9.0))
        g = c.col(0.23, 0.18, 0.14) * (0.45 + 1.1 * q)[..., None] * grain
        g = np.where((np.minimum(near(th * rad, 13), near(z, 9.0)) < 1.1)[..., None], c.col(0.06, 0.05, 0.05), g)
        img[ch] = g[ch]
        # bronze lips and clamps: worn brown metal, a groove along each clamp, studs
        br = m & (c.is_gold)
        t = 1 + 0.5 * (c.fbm(12, 171, 3) - 0.5) + 0.3 * (fine - 0.5)
        bz = c.col(0.325, 0.23, 0.15) * t[..., None]
        bz = bz * (1 - 0.35 * stain[..., None]) + c.col(0.27, 0.20, 0.15) * 0.35 * stain[..., None]
        # the plain clamps: a sunk panel with studs at its corners (the joints have real straps)
        nc = {"A": 10, "B": 8, "C": 8}[k]
        al = np.abs(((th / (2 * np.pi) * nc) % 1.0 - 0.5) * 2 * np.pi * rad / nc)
        cl = br & (al < 18) & (out > 0.7)
        pan = np.maximum(al - 10.5, np.abs(z) - w * 0.78)
        bz = np.where((cl & (pan < 0))[..., None], bz * 0.66, bz)
        bz = np.where((cl & (np.abs(pan) < 1.3))[..., None], c.col(0.13, 0.09, 0.07), bz)
        bz = np.where((cl & (np.hypot(al - 14, np.abs(z) - w * 0.9) < 2.4))[..., None], bz * 1.6, bz)
        rub = np.clip((c.fbm(6, 231, 3) - 0.56) * 9, 0, 1)[..., None] * 0.55
        bz = bz * (1 - rub) + c.col(0.52, 0.385, 0.26) * rub
        gr = (np.abs(np.abs(z) - w * 0.62) < 2.2) & (out > 0.7) & (r > rad + d + 3)
        bz[gr] *= 0.4
        bz = np.where(c.is_goldedge[..., None], bz * 1.45, bz)
        img[br] = bz[br]
    # the ball: blue plates, scuffed toward grey, a faint net of joints, darker at the seams
    m = (c.is_obj("Oct") & c.tan) | (c.is_obj("Hull", "Eye") & np.isin(c.rid, [5, 8]))
    p = np.stack([c.x, -c.s, -c.z], -1)
    q = p / np.maximum(np.linalg.norm(p, axis=-1, keepdims=True), 1e-6)
    lat, lon = np.arcsin(np.clip(q[..., 2], -1, 1)), np.arctan2(q[..., 1], np.abs(q[..., 0]))
    warp = 0.10 * (c.fbm(70, 181, 2) - 0.5)
    r0 = np.floor((lat + warp) / 0.42)
    j = np.minimum(near(lat + warp, 0.42) * 262, near(lon + 0.31 * r0 + warp, 0.62) * 262 * np.cos(lat))
    seam = np.clip(1.4 - j / 1.0, 0, 1)
    pv = hash1(r0, np.floor((lon + 0.31 * r0 + warp) / 0.62 + 0.5))
    # deep, near black, bluer where hands and dust have rubbed it, scored round and down, bare metal at the lips of the seams
    deep = c.col(0.075, 0.098, 0.195) * (0.80 + 0.40 * pv)[..., None]
    rub = np.clip((c.fbm(46, 191, 4) - 0.34) * 3.2, 0, 1)
    blue = deep * (1 - 0.72 * rub[..., None]) + c.col(0.130, 0.195, 0.41) * 0.72 * rub[..., None]
    blue = blue * (1 + 0.5 * (mid - 0.5) + 0.10 * (fine - 0.5))[..., None]
    band = np.clip((hash1(np.floor((lat + 0.02 * c.fbm(40, 221, 2)) * 262 / 2.2), np.zeros_like(lat) + 3.0) - 0.78) * 5, 0, 1) * np.clip((c.fbm(24, 231, 3, 3.0) - 0.50) * 7, 0, 1) * 0.40
    blue = blue * (1 - band[..., None]) + c.col(0.24, 0.27, 0.36) * band[..., None]
    scuff = np.clip((c.fbm(9, 201, 4) - 0.665) * 11, 0, 1)[..., None] * 0.55
    blue = blue * (1 - scuff) + c.col(0.27, 0.255, 0.25) * scuff
    from_seam = np.min(np.abs(p), -1)
    lip = (np.clip(1 - np.abs(from_seam - 6.0) / 1.5, 0, 1) * np.clip((c.fbm(12, 241, 3) - 0.40) * 6, 0, 1) * 0.55)[..., None]
    edge = np.clip(1.6 - from_seam / 3.6, 0, 1)
    rimj = (np.clip(1 - np.abs(j - 2.2) / 1.0, 0, 1) * np.clip((c.fbm(14, 251, 3) - 0.46) * 6, 0, 1) * 0.30)[..., None]
    blue = blue * (1 - rimj) + c.col(0.22, 0.26, 0.38) * rimj
    oct_ = c.is_obj("Oct")
    # the wide round ports abeam, and the small ones: a dark ring round each, plugs a shade bluer
    rx, ry, rz = np.hypot(p[..., 1], p[..., 2]), np.hypot(p[..., 0], p[..., 2]), np.hypot(p[..., 0], p[..., 1])
    near_port = oct_ & ((rx < 72) | (ry < 45) | (rz < 45))
    seam = np.where(near_port | ~oct_, 0, seam)
    blue = np.where(oct_[..., None], blue * (1 - lip) + c.col(0.30, 0.33, 0.44) * lip, blue * 1.25)
    blue = blue * (1 - 0.8 * (edge * oct_)[..., None]) * (1 - 0.75 * seam[..., None])
    blue = np.where((near_port & (np.minimum(np.minimum(np.abs(rx - 65), np.abs(ry - 40)), np.abs(rz - 40)) < 3.2))[..., None], blue * 0.45, blue)
    img[m] = blue[m]
    c.height[m] = (-0.010 * seam)[m]


def glow(c):
    emi = np.zeros(c.on.shape + (3,), np.float32)
    violet = c.col(0.42, 0.26, 1.0)
    fill = c.col(0.145, 0.148, 0.155)              # the faint even light that keeps the stone pale in the game's warm light
    a = c.is_obj("Ring") & c.tan
    emi[a] = fill
    # the ball: light along the seams, soft on their lips, uneven; a lit ring round the wide port abeam
    a = c.is_obj("Oct") & c.tan
    p = np.min(np.stack([np.abs(c.x), np.abs(c.s), np.abs(c.z)], -1), -1)
    run = np.clip(0.62 + 1.5 * (c.fbm(60, 211, 2) - 0.42), 0.45, 1)
    rx = np.hypot(c.s, c.z)
    lit = np.maximum(np.clip(1.6 - p / 2.5, 0, 1), 0.20 * np.clip(1 - p / 15.0, 0, 1) ** 2)
    lit = np.maximum(lit, np.clip(1.5 - np.abs(rx - 65) / 2.4, 0, 1))
    emi[a] = (c.col(0.035, 0.055, 0.135) + violet * (lit * run)[..., None])[a]
    a = c.is_obj("Hull") & (c.rid == 5) & (np.abs(c.x) > 200) & (rx > 50) & (rx < 56.5)
    emi[a] = violet * 0.55
    a = c.rid == 4
    emi[a] = violet
    a = c.is_obj("Eye") & (c.rid == 4)
    emi[a] = c.col(0.20, 0.17, 0.34)
    a = c.is_obj("Bell") & (c.rid == 4)
    emi[a] = c.col(0.55, 0.45, 1.0)
    a = c.is_obj("Bell") & (c.rid == 2)
    emi[a] = c.col(0.20, 0.13, 0.50)
    return np.clip(emi, 0, 1)


def unroll(parts, q):
    """The rings' bands laid out as straight strips, four to a turn: outer face, two sides, the inner channel (smaller)."""
    k0 = 0
    for o in parts:
        if not o.name.startswith("Ring"):
            continue
        k = o.name[4:]
        rad, w = b.RINGS[k][1], b.RINGS[k][2]
        f = b.FR[k].transposed()
        sec = [np.array(p, float) for p, _ in b.section(k)]
        n = len(sec)
        soft = o.data.attributes["soft"].data
        uv = o.data.uv_layers[0].data
        me = o.data
        for p in me.polygons:
            if soft[p.index].value < 1:
                continue
            l = [f @ me.vertices[i].co * 100 for i in p.vertices]
            th = [np.arctan2(v.y, v.x) for v in l]
            mid = np.arctan2(np.mean(np.sin(th)), np.mean(np.cos(th))) % (2 * np.pi)
            quarter = int(mid / (np.pi / 2)) % 4
            i = [int(np.argmin([np.hypot(np.hypot(v.x, v.y) - rad - s[0], v.z - s[1]) for s in sec])) for v in l]
            j = next(a for a in set(i) if (a + 1) % n in i)            # the strip of the section it lies on
            g, first, sc = (0, 0, 1.0) if j == 0 else (1, 1, 1.0) if j == 1 else (2, n - 1, 1.0) if j == n - 1 else (3, 2, 0.6)
            for li, a, t in zip(p.loop_indices, i, th):
                v, s = 0.0, first
                while s % n != a:
                    v += np.hypot(*(sec[(s + 1) % n] - sec[s % n]))
                    s += 1
                d = (t - quarter * np.pi / 2 + np.pi) % (2 * np.pi) - np.pi
                uv[li].uv = ((d * rad * sc * 0.01 * q) + 2 * (k0 + quarter), v * sc * 0.01 * q + 2 * g)
        k0 += 5


def look0(c, img):
    c.is_gold, c.is_goldedge = np.isin(c.rid, [10, 11]), c.rid == 11
    look(c, img)


if __name__ == "__main__":
    sb.run(dict(name="astrel", art=b.ART, seams=[], plates=[], glow=glow, look=look0, unroll=unroll, cull=("RingA", "RingB", "RingC", "Hull"), sym=(),
                small={"Hull": 0.8, "Oct": 1.25, "Bell": 0.5, "Eye": 0.4, "Leg": 0.35}, role_small={"dark": 0.7, "gold": 0.7, "glow": 0.2, "steel": 0.6}, base=(0.7, 0.68, 0.63), gun=(0.16, 0.145, 0.14),
                gold=(0.40, 0.29, 0.19), line=1.7, ao=0.6, slab=0.0, metallic=0.1, rough=0.75, grain=0.3, jpeg=60, glow_col=(0.20, 0.13, 0.46), gloss=(("Oct", "Hull", "Eye"), 0.2, 0.38), far_small=0.74))
