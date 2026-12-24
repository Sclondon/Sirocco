# Paints and exports the pirates' ship (tools/build_raider.py) with tools/ship_bake.py: dark worn iron, seams traced from
# sheet 05 in its own pixels (s along, u out from the centre line, z down), rust in the joints, ember vents, a lit maw.
#   blender -b --factory-startup art/ship/fleet/harkonnen/v2/raider.blend --python tools/bake_raider.py
import os, sys
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_raider as br
import ship_parts as sp
import ship_bake as sb
from ship_bake import rect, col

hull = lambda c: c.is_obj("Hull") & c.tan
shell = lambda c: hull(c) & (c.s < 346) & (c.z < 113) & (c.u < 74)
core = lambda c: hull(c) & (c.u > 60)
podup = lambda c: c.is_obj("Pod") & c.up & c.tan
podside = lambda c: c.is_obj("Pod") & (c.nx > 0.3) & c.tan
E = br.ENGINES
SEAMS = [
    (lambda c: shell(c) & (c.u > 25), "sz", [[(180, 53), (343, 52)], [(158, 60), (180, 53)], [(342, 10), (342, 62)]]),
    (lambda c: shell(c) & c.up, "su", [[(22, 0), (22, 45)], [(161, 0), (161, 24)], [(252, 26), (343, 26)]]),
    (lambda c: hull(c) & (c.s < 346) & (c.u < 30) & (c.z < 60), "su", [[(x, 0), (x, 24)] for x in (64, 103, 119, 185, 209, 218)]),
    (podup, "su", [[(206, 201), (152, 122), (152, 100)], [(222, 201), (222, 100)], [(152, 126), (222, 126)], [(228, 135), (330, 135)], [(330, 135), (345, 110)]]),
    (podside, "sz", [[(202, 122), (202, 190)], [(147, 98), (202, 127)], [(157, 216), (202, 187)], [(220, 84), (220, 222)], [(202, 187), (220, 187)], [(202, 127), (220, 127)],
                     rect(238, 304, 135.5, 174.5), [(317, 125), (317, 185)], [(384, 105), (384, 201)], rect(405, 449, 139, 169), [(404, 122), (464, 127)], [(404, 184), (464, 180)]]),
    (lambda c: core(c) & (c.nx > 0.3), "sz", [
        [(142, 78), (142, 92)], [(80, 232), (86, 212)], [(138, 266), (145, 219)], [(105, 219), (108, 206)], [(145, 222), (198, 224), (200, 246)],
        rect(174, 192, 229, 246), [(47, 211), (105, 219), (232, 232), (330, 230)], [(37, 150), (55, 194), (105, 204), (125, 210)], [(40, 150), (88, 122)],
        [(332, 222), (334, 240)], [(110, 88), (112, 120)], [(150, 80), (333, 79)]]),
    (lambda c: hull(c) & c.up & (c.s > 340) & (c.u < 60), "su", [[(405, 31), (405, 58)], [(349, 24), (349, 70)], [(488, 0), (488, 44)]]),
    (lambda c: hull(c) & (c.s > 370) & (c.u > 44) & (np.abs(c.z - 138) > 13), "sz", [[(403, 40), (403, 240)], [(466, 40), (466, 240)], rect(413, 452, 40, 60)]),
    (lambda c: hull(c) & (c.s < 120), "uz", [[(58, 105), (72, 125)], [(70, 118), (55, 135)], [(33, 178), (46, 240)], [(20, 75), (24, 112)], [(68, 210), (90, 214)]]),
    (lambda c: c.is_obj("Jaw") & c.tan, "uz", [[(20, 138), (17, 165)], [(20, 138), (31, 134)], [(0, 157), (17, 157)]]),
    (lambda c: c.is_obj("Turret") & c.tan, "su", [[(262, 0), (262, 14)], [(297, 0), (297, 22)], [(300, 17), (332, 17)]]),
]
PLATES = [
    (lambda c: core(c) & c.up, "su", (155, 160, 73, 88), "plate"), (lambda c: core(c) & c.up, "su", (165, 170, 73, 88), "plate"),
    (lambda c: core(c) & c.up, "su", (174, 179, 73, 88), "plate"),
]


def look(c, img):
    tone = 1 + 0.18 * (c.big - 0.5) + 0.22 * (c.mid - 0.5) + 0.16 * (c.fine - 0.5) + 0.12 * (c.isl - 0.5)
    r = lambda n: c.rid == sp.ROLES.index(n)
    rib = col(0.195, 0.220, 0.270) * tone[..., None]
    img[r("rib")] = rib[r("rib")]
    e = (0.3 + 0.7 * c.wear)[..., None]
    er = rib * (1 - e) + col(0.36, 0.38, 0.43) * e
    img[r("edge_rib")] = er[r("edge_rib")]
    img[r("ember")] = col(0.62, 0.30, 0.13)
    # rust: in the joints and beside the seams, never on the clean crowns
    metal = ~(r("ember") | r("glow") | r("black") | r("glass"))
    damp = np.clip((0.90 - c.ao) * 2.4, 0, 1) + 0.9 * c.seam + 0.35 * c.rimlit
    rust = np.clip(damp * np.clip((c.fbm(11, 91, 4) - 0.47) * 6, 0, 1), 0, 1) * 0.5
    rust = np.where(metal & ~(c.is_obj("Pod") & r("dark")), rust, 0)[..., None]
    img[:] = img * (1 - rust) + (col(0.50, 0.24, 0.11) * (0.8 + 0.5 * c.fine)[..., None]) * rust
    # the engines' bores: dark, only the middle hot
    far = np.hypot(c.u - 80, c.z - np.where(c.z < 138, 89, 187))
    f = np.where(c.is_obj("Bell") & r("glow"), np.clip((far - 8) / 3, 0, 1), 0)[..., None]
    img[:] = img * (1 - f) + col(0.07, 0.055, 0.05) * f
    # slots round the engines' collars and mouths
    for cu, cz in E.values():
        near = np.hypot(c.u - cu, c.z - cz)
        a = np.arctan2(c.z - cz, c.u - cu)
        on = metal & (near < 40) & (near > 22)
        for m, s0, s1, n in ((c.is_obj("Hull"), 473, 489, 14), (c.is_obj("Bell"), 502, 524, 14)):
            f = np.clip((np.cos(a * n) - 0.80) * 12, 0, 1) * np.clip(np.minimum(c.s - s0, s1 - c.s) / 1.5, 0, 1)
            f = np.where(on & m, f, 0)[..., None]
            img[:] = img * (1 - f) + (col(0.10, 0.065, 0.05) + col(0.25, 0.09, 0.02) * np.clip((c.fine - 0.4) * 2, 0, 1)[..., None]) * f


def glow(c):
    emi = np.zeros((*c.s.shape, 3), np.float32)
    lit = c.rid == 4
    m = c.is_obj("Maw") & lit
    hot = np.clip(1.25 - np.hypot(c.u, (c.z - 122) * 1.6) / 40, 0.2, 1)[..., None]
    emi[m] = (col(1.0, 0.30, 0.06) * hot * np.array([1, 0.6, 0.5]) ** (1 - hot))[m]
    b = c.is_obj("Bell") & lit
    r = np.hypot(c.u - 80, c.z - np.where(c.z < 138, 89, 187))
    hot = np.clip(1.6 - r / 9, 0.06, 1)[..., None]
    emi[b] = (col(1.0, 0.34, 0.08) * hot * np.array([1, 0.6, 0.5]) ** (1 - hot))[b]
    emi[c.rid == sp.ROLES.index("ember")] = col(0.75, 0.20, 0.03)
    # (what stands round the maw catches its light)
    t = c.is_obj("Hull") & (c.rid == 2) & (c.s < 48) & (c.z < 175)
    emi[t] = (col(0.45, 0.10, 0.02) * np.clip(1 - np.abs(c.z - 124) / 40, 0, 1)[..., None])[t]
    return emi


sb.run({"name": "raider", "art": br.ART, "seams": SEAMS, "plates": PLATES, "glow": glow, "cull": ("Hull", "Pod_R"), "look": look,
        "base": (0.118, 0.138, 0.182), "pale": (0.30, 0.33, 0.39), "seam_col": (0.032, 0.033, 0.040), "gun": (0.075, 0.083, 0.105), "grime": (0.55, 0.45, 0.38),
        "chips": 0.0, "dust": 0.0, "small": {"Bell": 0.8, "Gun": 0.7, "MawGun": 0.7, "TurretGun": 0.7, "Maw": 0.3}, "glow_col": (0.34, 0.12, 0.05),
        "far_drop": ("MawGun", "TurretGun", "Gun")})
