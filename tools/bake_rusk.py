# (Painted lighter and cooler than its sheet: the game's warm light browns it.)
# Paints and exports House Rusk's ship (tools/build_rusk.py) with tools/ship_bake.py: plates patched from other ships, red
# paint and yellow bands rubbed down to grey steel and rust, brown iron girders, a furnace burning in the middle.
#   blender -b --factory-startup art/ship/houses/rusk/v2/rusk.blend --python tools/bake_rusk.py
import os, sys
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_rusk as br
import ship_bake as sb
from ship_bake import col


def rnd(*a):
    h = 0.0
    for i, v in enumerate(a):
        h = h + v * (12.9898, 78.233, 37.719, 9.151)[i]
    return np.sin(h) * 43758.5453 % 1.0


def look(c, img):
    def lay(f, k):
        f = np.clip(f, 0, 1)[..., None]
        img[:] = img * (1 - f) + k * f
    y, x, z = -c.s, c.u, -c.z
    tan = c.on & np.isin(c.rid, [0, 6])
    iron = c.on & np.isin(c.rid, [5, 8])
    works = c.on & np.isin(c.rid, [1, 7])
    # every plate's place: (long way, round) in plates, and how far to its nearest seam (cm)
    pa, pb = np.zeros(c.s.shape), np.zeros(c.s.shape)
    seam = np.full(c.s.shape, 99.0, np.float32)
    yellow = np.zeros(c.s.shape, bool)
    ang = np.degrees(np.arctan2(z, x))
    r = np.hypot(x, z)
    drum = tan & (c.is_obj("Shell") | (c.is_obj("Hull") & (y < -455) & (r < 210)))

    def grid(m, a, b, da, db, ka, kb, kind):
        """Seams every da and db of a and b, ka and kb centimetres to one of each."""
        fa, fb = a / da, b / db
        pa[m], pb[m] = np.floor(fa)[m] + kind * 17, np.floor(fb)[m]
        d = np.minimum(np.abs(fa - np.rint(fa)) * da * ka, np.abs(fb - np.rint(fb)) * db * kb)
        seam[m] = d[m]
    grid(drum, y + 12, ang + 17, 118.0, 30.0, 1.0, 200 * 0.01745, 0)
    yellow |= drum & (((y > 268) & (y < 385)) | ((y < -468) & (y > -545)))
    long_ = tan & c.is_obj("Hull") & ~drum
    a2 = np.degrees(np.arctan2(np.abs(z) - 294, x))
    grid(long_, y + 30, a2, 105.0, 45.0, 1.0, 82 * 0.01745, 1)
    for i, (n, (q, rad, d)) in enumerate(br.TANKS.items()):
        m = tan & c.is_obj(n)
        v = np.array(d) / np.linalg.norm(d)
        e = np.cross(v, [0, 0, 1.0])
        e /= np.linalg.norm(e)
        f = np.cross(v, e)
        px, py, pz = x / 100 - q[0], y / 100 - q[1], z / 100 - q[2]
        h = np.clip((px * v[0] + py * v[1] + pz * v[2]) / rad, -1, 1)
        lat = np.degrees(np.arccos(h))
        lon = np.degrees(np.arctan2(px * e[0] + py * e[1] + pz * e[2], px * f[0] + py * f[1] + pz * f[2]))
        grid(m, lat, lon + 180, 32.0, 45.0, rad * 1.745, rad * 1.745 * np.sin(np.radians(lat)), 2 + i)
        yellow |= m & (lat > 97) & (lat < 129)
    pick, shade = rnd(pa, pb, 1.0), rnd(pb, pa, 2.0)
    n1, n2, n3 = c.fbm(40, 41, 5), c.fbm(14, 43, 5), c.fbm(60, 47, 3)
    lay(np.where(tan, 0.5, 0) * (shade - 0.2), col(0.36, 0.37, 0.39))
    # red paint on most plates, ragged at its edges
    left = np.clip((n1 * 0.65 + n2 * 0.35 - 0.60 + 0.22 * pick) * 11, 0, 1)
    red = col(0.49, 0.19, 0.135) * (0.78 + 0.45 * shade)[..., None]
    lay(np.where(tan & ~yellow, left * 0.85, 0), red)
    keep = np.clip((n1 * 0.6 + n2 * 0.4 - 0.40) * 11, 0, 1)
    lay(np.where(yellow, keep * 0.95, 0), col(0.67, 0.52, 0.16) * (0.80 + 0.3 * shade)[..., None])
    # pale old primer where the red has flaked; rust creeping out of the seams and down
    lay(np.where(tan & (pick > 0.62), np.clip((c.fbm(15, 61, 4) - 0.56) * 9, 0, 1) * 0.45, 0), col(0.66, 0.645, 0.61))
    rust = np.clip((n2 * 0.6 + c.fbm(24, 63, 4) * 0.4 - 0.50) * 7 + np.clip(1 - seam / 14, 0, 1) * 0.35, 0, 1)
    lay(np.where(tan, rust * 0.60, 0), col(0.30, 0.145, 0.075))
    run = np.clip((c.fbm(6, 67, 3) - 0.5) * 5, 0, 1) * np.clip((n3 - 0.45) * 5, 0, 1)
    lay(np.where(tan, run * 0.45, 0), col(0.15, 0.10, 0.075))
    # a brown film over all of it, thicker toward the seams, so the colours sit down into the iron
    lay(np.where(tan, 0.11 + 0.26 * np.clip(c.fbm(28, 73, 4) * 2.6 - 0.85, 0, 1) + 0.12 * np.clip(1 - seam / 22, 0, 1), 0), col(0.27, 0.20, 0.165))
    lay(np.where(tan, np.clip(1.9 - seam, 0, 1) * 0.62, 0), col(0.10, 0.07, 0.06))
    lay(np.where(tan, np.clip(1 - np.abs(seam - 3.0) / 1.4, 0, 1) * 0.22, 0), col(0.62, 0.50, 0.42))
    c.height[:] = np.where(tan, np.minimum(c.height, -0.014 * np.clip(3.0 - seam, 0, 1)), c.height)
    # iron: brown, plated, flecked with the old red
    for m, base, k in ((iron, col(0.335, 0.295, 0.275), 0.85), (works, col(0.125, 0.105, 0.095), 0.75)):
        lay(np.where(m, k, 0), base * (0.72 + 0.56 * n2)[..., None])
        lay(np.where(m, np.clip((n1 - 0.55) * 8, 0, 1) * 0.55, 0), col(0.36, 0.165, 0.095))
    lay(np.where(c.on & (c.rid == 8), 0.35 * c.wear, 0), col(0.62, 0.52, 0.44))
    hoop = iron & c.is_obj("Hull") & (r > 325) & (y > -225) & (y < -80)
    pl = np.abs(((ang + 7.5) / 15) % 1 - 0.5) * 15 * 6.2
    lay(np.where(hoop, np.clip(2.0 - pl, 0, 1) * 0.7, 0), col(0.06, 0.045, 0.04))
    # the front face: spokes and rivet rings
    face = works & (y > 672) & (r < 168)
    sp_ = np.abs((np.degrees(np.arctan2(z, x)) / 15) % 1 - 0.5) * 15 * 0.01745 * r
    lay(np.where(face & (r > 92), np.clip(1.6 - sp_, 0, 1) * 0.7, 0), col(0.045, 0.035, 0.03))
    door = iron & c.is_obj("Door")
    lay(np.where(door, np.clip(1.8 - np.minimum(np.abs(r - 52), np.abs(r - 28)), 0, 1) * 0.7, 0), col(0.05, 0.04, 0.035))
    lay(np.where(door & (np.abs(z) < 7), 0.6, 0), col(0.60, 0.44, 0.13))
    # soot round the vents
    for n, (q, rad, d) in br.TANKS.items():
        v = np.array(d) / np.linalg.norm(d)
        h = ((x / 100 - q[0]) * v[0] + (y / 100 - q[1]) * v[1] + (z / 100 - q[2]) * v[2]) / rad
        lay(np.where(c.is_obj(n) & tan, np.clip((h - 0.72) * 5, 0, 1) * 0.55, 0), col(0.075, 0.055, 0.045))


def glow(c):
    emi = np.zeros((*c.s.shape, 3), np.float32)
    lit = c.rid == 4
    fire = np.clip(c.fbm(26, 83, 4) * 2.4 - 0.7, 0.08, 1)
    hot = col(1.0, 0.27, 0.045) * fire[..., None] + col(0.35, 0.30, 0.10) * np.clip(fire - 0.72, 0, 1)[..., None]
    m = lit & (c.is_obj("Core") | c.is_obj("VentGlow"))
    emi[m] = hot[m]
    m = lit & c.is_obj("Bell")
    emi[m] = (col(1.0, 0.52, 0.20) * 0.95)[None]
    # embers showing in the furnace shaft and the drums' open sides
    cell = rnd(np.floor(c.s / 13), np.floor(c.z / 9), 3.0)
    m = c.on & (c.rid == 1) & c.is_obj("Hull") & (cell > 0.88) & (np.abs(c.s / 13 % 1 - 0.5) < 0.34) & (np.abs(c.z / 9 % 1 - 0.5) < 0.24) & (c.nx > 0.2)
    emi[m] = col(1.0, 0.33, 0.07) * 0.8
    return emi


sb.run({"name": "rusk", "uv_angle": 62, "art": br.ART, "seams": [], "plates": [], "glow": glow, "look": look,
        "cull": ("Hull", "Works", "ShellU", "ShellD", "Barrel", "Bell_R", "BellU", "BellD", "TankA_R", "TankB_R", "TankC_R", "TankD_R"),
        "sym": ("Hull", "Works", "ShellU", "ShellD", "Core", "VentGlow", "Barrel", "BellU", "BellD"), "rough": 0.62, "metallic": 0.15, "base": (0.485, 0.49, 0.495), "pale": (0.62, 0.52, 0.44),
        "grime": (0.20, 0.15, 0.12), "chips": 0.6, "slab": 0.05, "ao": 0.6, "edge": 0.7, "glow_col": (0.34, 0.09, 0.03),
        "small": {"Leg": 0.4, "VentGlow": 0.22, "Core": 0.45, "Bell": 0.6, "Barrel": 0.45}, "role_small": {"dark": 0.55, "steel": 0.62}, "far_drop": ("Leg", "VentGlow", "Barrel", "Works")})
