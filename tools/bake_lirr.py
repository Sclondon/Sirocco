# Paints and exports House Lirr's ship (tools/build_lirr.py) with tools/ship_bake.py: blocks of black stone with rubbed
# edges, dark iron ribs and straps, bronze fretwork over the dark in the split, and ember crystals with red-orange fire in them
# (their inner facets painted on: they are not see-through).
# Violet crystals, blue-black stone and copper until 2026-12-29, when Lirr went over to Karst's side (that paint: v2/retired_violet/).
#   blender -b --factory-startup art/ship/houses/lirr/v2/lirr.blend --python tools/bake_lirr.py
import os, sys
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_lirr as bl
import ship_bake as sb
from bake_vael import RND, cells, lean_far
from bake_rhime import deck, side, sz
from ship_bake import col

SEAMS = [
    (side("Bow_R"), "sz", [sz((58, 108), (44, -6)), sz((132, 104), (124, -6)), sz((176, 100), (176, 62), (138, 58)), sz((176, 62), (196, 40), (188, 12), (172, 2)), sz((205, 98), (214, -6)), sz((214, 56), (384, 50)),
                           sz((44, 24), (125, 26)), sz((10, 30), (44, 24)), sz((268, 97), (262, 82), (268, 74)), sz((300, 52), (306, -6))]),
    (deck("Bow_R"), "su", [[(s, 20), (s - 3, 120)] for s in (62, 132, 176, 300)] + [[(20, 58), (132, 58)], [(176, 56), (384, 58)]]),
    (side("BowLo"), "sz", [sz((62, -30), (70, -100)), sz((168, -40), (176, -104)), sz((250, -48), (262, -108)), sz((70, -72), (168, -76)), sz((262, -80), (380, -84))]),
    (deck("Flap"), "su", [[(s, 100), (s + 6, 330)] for s in (986, 1022, 1060)] + [[(940, 200), (1022, 204)], [(1022, 250), (1100, 252)], [(986, 160), (1140, 160)]]),
]
CRYS = {"CrysA": (233, 442, 112, (300, 352)), "CrysB": (510, 834, 128, (600, 640)), "CrysC": (874, 1152, 176, (1010, 1060)), "CrysD": (1192, 1330, 114, (1250,))}


def shards(c):
    """The crystals: flat inner facets, each its own tone, bright along their edges, and a burning heart. Gives (mask, colour, light)."""
    if hasattr(c, "shard"):
        return c.shard
    m = c.on & (c.rid == 3)
    out = np.zeros((*c.s.shape, 3), np.float32)
    lit = np.zeros((*c.s.shape, 3), np.float32)
    rng = np.random.default_rng(5)
    for name, (s0, s1, h0, hearts) in CRYS.items():
        k = np.nonzero(m & c.is_obj(name))
        if not len(k[0]):
            print("EMPTY crystal", name)
            continue
        s, a = c.s[k], np.arctan2(-c.z[k] - h0, c.u[k]) * 24
        n = int((s1 - s0) / 5.5)
        ps, pa, tone, tint = rng.uniform(s0, s1, n), rng.uniform(-38, 38, n), rng.random(n), rng.random(n)
        d1, d2, who = np.full(s.shape, 1e9), np.full(s.shape, 1e9), np.zeros(s.shape, int)
        for i in range(n):
            q = np.abs((s - ps[i]) * 0.40 + (a - pa[i]) * 0.45) + np.abs(a - pa[i] - (s - ps[i]) * 0.25)
            nearer = q < d1
            d2 = np.where(nearer, d1, np.minimum(d2, q))
            who = np.where(nearer, i, who)
            d1 = np.where(nearer, q, d1)
        t, v = tone[who], tint[who]
        base = col(0.80, 0.25, 0.10) * (0.62 + 0.55 * t)[:, None]
        base = np.where((v > 0.80)[:, None], base * 0.62 + col(1.0, 0.46, 0.14) * 0.42, base)
        base = np.where((v < 0.14)[:, None], base * 0.55 + col(0.42, 0.05, 0.05) * 0.32, base)
        edge = np.clip(1.2 - (d2 - d1) / 0.9, 0, 1)[:, None]
        base = base * (1 - 0.55 * edge) + col(1.0, 0.62, 0.34) * 0.55 * edge
        heart = np.zeros(s.shape)
        for i, sc in enumerate(hearts):
            r = np.hypot((s - sc) / 34, (a - 8 + 10 * i) / 17)
            spark = np.clip(1.15 - np.minimum(np.abs(s - sc) / 3 + np.abs(a - 8 + 10 * i) / 20, np.abs(s - sc) / 26 + np.abs(a - 8 + 10 * i) / 2.4), 0, 1)
            heart = np.maximum(heart, np.exp(-r * r) * (0.35 + 0.65 * t))
            base = base * (1 - spark[:, None] * 0.9) + col(1.0, 0.80, 0.48) * spark[:, None] * 0.9
            heart = np.maximum(heart, spark)
        base = base * (1 - 0.6 * heart[:, None]) + col(1.0, 0.36, 0.08) * 0.6 * heart[:, None]
        # (red kept deep in the light, so a fold's blaze stays ember and does not burn out to yellow)
        out[k] = np.clip(base, 0, 1)
        lit[k] = np.clip(col(0.95, 0.17, 0.03) * (0.10 + 0.16 * t[:, None] + heart[:, None] * 0.70) + edge * col(0.05, 0.02, 0.01), 0, 1)
    c.shard = (m, out, lit)
    return c.shard


def look(c, img):
    def lay(f, k):
        f = np.clip(f, 0, 1)[..., None]
        img[:] = img * (1 - f) + k * f
    h = -c.z
    up = np.abs(c.nz) > 0.6
    stone = c.on & (c.rid == 0)
    a = np.where(up, c.u, h)
    domed = stone & c.is_obj("Dome")
    ang = np.arctan2(c.u - 187, c.s - 862)
    rad = np.hypot((c.s - 862) / 90, (c.u - 187) / 53)
    # blocks: each its own tone, some rusty, some blue-black
    n1 = cells(c.s, a, 47, 23, 1)
    tone = 0.84 + 0.34 * n1 + 0.10 * (cells(c.s, a, 13, 8, 2) - 0.5)
    img[stone] = (img * tone[..., None])[stone]
    m1 = cells(c.s, a, 24, 23, 4) * 0.5 + cells(c.s, a, 11, 9, 5) * 0.3 + 1.2 * c.fbm(60, 19, 3)
    lay(np.where(stone, np.clip((m1 - 1.12) * 5, 0, 1) * 0.42, 0), col(0.285, 0.225, 0.19) * (0.8 + 0.4 * c.fine)[..., None])
    lay(np.where(stone, np.clip((c.fbm(8, 63, 4) - 0.60) * 9, 0, 1) * np.clip((c.fbm(70, 15, 2) - 0.46) * 6, 0, 1) * 0.6, 0), col(0.36, 0.235, 0.165))
    # block joints where the sheet's own long seams are not
    j = np.floor(a / 23)
    along = c.s + 19 * np.mod(j, 2) + 7 * np.mod(j, 5)
    ds = np.where(cells(c.s, a, 47, 23, 3) > 0.25, np.abs(np.mod(along, 47) - 23.5), 9)
    dh = np.where(cells(c.s, a, 94, 23, 8) > 0.30, np.abs(np.mod(a + 207, 23) - 11.5), 9)
    d = np.where(domed, np.minimum(np.abs(np.mod(ang * 100, 52) - 26) * np.clip(rad, 0.2, 1) + (rad < 0.34) * 9, np.minimum(np.abs(rad - 0.36), np.minimum(np.abs(rad - 0.66), np.abs(rad - 0.9))) * 62), np.minimum(ds, dh))
    big = c.is_obj("Bow_", "BowLo", "Flap")
    d = np.where(big, np.maximum(d, 0.35), d)
    k = np.where(big, 0.5, 0.85)
    lay(np.where(stone, np.clip(1.35 - d / 0.7, 0, 1) * k, 0), col(0.045, 0.047, 0.055))
    lay(np.where(stone, np.clip(1 - np.abs(d - 1.7) / 0.8, 0, 1) * 0.22 * c.wear, 0), col(0.44, 0.42, 0.40))
    c.height[:] = np.minimum(c.height, -0.012 * np.where(stone, np.clip(1.3 - d / 0.9, 0, 1) * k, 0))
    # fretwork: bars of bronze in a maze over the dark
    fret = c.on & (c.rid == 1) & c.is_obj("Hull") & ~up
    gs, gh = 6.4, 5.6
    fs, fh = np.mod(c.s, gs), np.mod(h + 200, gh)
    i, q = np.floor(c.s / gs).astype(int), np.floor((h + 200) / gh).astype(int)
    r1, r2 = _hash(i, q, 1), _hash(i, q, 2)
    bar = ((fs < 1.7) & (r1 > 0.42)) | ((fh < 1.6) & (r2 > 0.36)) | (np.mod(c.s, 51) < 4.5)
    img[fret] = (col(0.052, 0.054, 0.062) * (0.8 + 0.4 * c.mid)[..., None])[fret]
    lay(np.where(fret & bar, 0.95, 0), col(0.330, 0.255, 0.200) * (0.75 + 0.5 * c.mid)[..., None])
    # iron with a little of the old copper in it: streaked, dark in its channels, with a bright rubbed edge
    cu = c.on & (c.rid == 10)
    streak = 0.78 + 0.44 * c.fbm(5, 31, 3)
    img[cu] = (col(0.315, 0.245, 0.215) * streak[..., None] * (0.55 + 0.45 * np.clip(c.ao * 1.3, 0, 1))[..., None])[cu]
    lay(np.where(cu, np.clip((c.fbm(7, 88, 3) - 0.56) * 7, 0, 1) * 0.4, 0), col(0.30, 0.165, 0.105))
    groove = cu & c.is_obj("Ribs") & (np.abs(np.mod(c.s - np.where(c.is_obj("RibsB"), 984, 534) + np.where(c.is_obj("RibsB"), 16.5, 15.5), np.where(c.is_obj("RibsB"), 33, 31)) - np.where(c.is_obj("RibsB"), 16.5, 15.5)) < 2.0)
    lay(groove * 0.6, col(0.15, 0.10, 0.085))
    st = c.on & (c.rid == 5) & c.is_obj("Ribs")
    img[st] = (col(0.205, 0.205, 0.225) * streak[..., None])[st]
    edge = st & (np.abs(np.abs(np.mod(c.s - 534 + 15.5, 31) - 15.5) - 5.6) < 1.1)
    lay(edge * 0.6, col(0.44, 0.37, 0.31))
    m, shard, _ = shards(c)
    img[m] = shard[m]


def _hash(i, q, k):
    return RND[(i * 37 + k * 11 + q * 5) % 256, (q * 53 + k * 29 + i * 3) % 256]


def glow(c):
    emi = shards(c)[2].copy()
    b = c.is_obj("Bell") & (c.rid == 4)
    emi[b] = (col(1.0, 0.24, 0.05) * np.ones((*c.s.shape, 1), np.float32))[b]
    return emi


if __name__ == "__main__":
    sb.run({"name": "lirr", "art": bl.ART, "seams": SEAMS, "plates": [], "glow": glow, "cull": ("Hull",), "look": look, "sym": ("Hull", "CrysA", "CrysB", "CrysC", "CrysD", "BellC"), "line": 1.2,
            "rough": 0.62, "metallic": 0.15, "base": (0.232, 0.246, 0.274), "pale": (0.42, 0.42, 0.43), "gun": (0.13, 0.135, 0.15), "grime": (0.70, 0.66, 0.62), "seam_col": (0.045, 0.047, 0.055), "chips": 0.5, "chip_col": (0.30, 0.215, 0.165), "dust": 0.06,
            "stain": 0.8, "slab": 0.10, "ao": 0.35, "small": {"Leg": 0.45, "Bell": 0.6, "Crys": 1.35, "Gun": 0.6}, "role_small": {"dark": 0.8, "steel": 0.7, "black": 0.5}, "glow_col": (0.42, 0.18, 0.08), "far_drop": ("Leg", "Gun")})
    lean_far("lirr")
