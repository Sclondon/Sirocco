# Paints and exports Nacre's ship (tools/build_nacre.py) with tools/ship_bake.py: a mosaic of pale stone tiles with a mother-of-
# pearl sheen over the crowns of the coil, worn pale ribs, pink light down in the grooves, orange windows in the slot.
# The coil's paint follows the spiral itself: which plate a texel is on, and how far across the band (coil()).
#   blender -b --factory-startup art/ship/houses/nacre/v2/nacre.blend --python tools/bake_nacre.py
import os, sys
import bpy, bmesh
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_nacre as bn
import ship_parts as sp
import ship_bake as sb
from ship_bake import col
from ship_tiles import h2, tiles, lay, groove as cut

TAU = np.pi * 2
# the faces that close the coils on the inside, never seen (black in the build)
for ob in bpy.context.scene.objects:
    if ob.type == "MESH" and ob.name.startswith(("Hull", "Whorl", "Coil", "Hub")):
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        k = [i for i, m in enumerate(ob.data.materials) if m.name == "black"]
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index in k], context="FACES")
        bm.to_mesh(ob.data)
        bm.free()
        sp.face_normals(ob)

ST = {}


def coil(c):
    """For the coil's texels: m (which), phi, t across the band, f along the plate, w metres across, x."""
    if ST:
        return ST
    y, z, x = (750 - c.s) / 100, -c.z / 100, c.u / 100
    a = np.mod(np.arctan2(z - bn.CZ, y - bn.CY), TAU)
    r = np.hypot(z - bn.CZ, y - bn.CY)
    gold = c.on & np.isin(c.rid, [sp.ROLES.index("gold"), sp.ROLES.index("glass")])
    turn = np.zeros(a.shape)
    seg = np.full(a.shape, (bn.END - bn.MOUTH) / round((bn.END - bn.MOUTH) / bn.SEG))
    at = np.full(a.shape, bn.MOUTH)
    w = c.is_obj("Whorl")
    a = np.where(w & (a > TAU * 0.98) & (r > bn.R(TAU * 1.4)), a - TAU, a)
    turn[w] = 1
    n = round(TAU * 1.015 / bn.SEG1)
    seg[w], at[w] = TAU * 1.015 / n, TAU * 0.985
    k = c.is_obj("Coil")
    turn[k] = 2
    seg[k], at[k] = bn.SEG2, TAU * 2
    h = c.is_obj("Hub")
    inner = r < 0.97 * bn.R0 * bn.GROW ** (-(a / TAU + 4))
    turn[h] = np.where(inner, 4, 3)[h]
    n = round((TAU * 1.35) / bn.SEG3)
    seg[h], at[h] = TAU * 1.35 / n, TAU * 3
    phi = a + TAU * turn
    R = bn.R0 * bn.GROW ** (-phi / TAU)
    band = R * (1 - 1 / bn.GROW)
    p = (phi - at) / seg
    crown = 1.92 + 2.2 * (1 - np.exp(-phi / TAU * 0.85))
    t = (R - r) / band
    ST.update(m=gold, step=c.on & (c.rid == sp.ROLES.index("glass")), tip=h & (r < bn.R(TAU * 4.35) * 1.02), phi=phi, t=t, f=p - np.floor(p), n=np.floor(p), band=band, R=R, x=x, crown=crown, side=np.where(t < 0.07, x, crown + t * band),
              rib=np.where(c.is_obj("Hull") | w, 0.80, 0.88))
    return ST


def look(c, img):
    k = coil(c)
    m = k["m"]
    arc = k["phi"] * k["R"]
    # tiles
    big = np.clip(k["band"] / 1.6, 0.35, 1.0)
    na, nb, e = tiles(arc / big, k["side"] / big, 0.42, 0.24, 3)
    e = e * big
    v, v2 = h2(na, nb, 11), h2(na, nb, 12)
    tone = np.zeros((*m.shape, 3), np.float32)
    tone[:] = col(0.715, 0.680, 0.665)
    for lo, hi, q in ((0.0, 0.17, col(0.705, 0.545, 0.550)), (0.17, 0.32, col(0.540, 0.620, 0.580)), (0.32, 0.42, col(0.565, 0.515, 0.530)), (0.42, 0.55, col(0.800, 0.775, 0.755))):
        tone[(v >= lo) & (v < hi)] = q * 0.6 + col(0.715, 0.680, 0.665) * 0.4
    tone *= (0.94 + 0.12 * v2)[..., None]
    # the pearl: over the crowns, in drifts
    drift = np.clip((c.fbm(150, 140, 3) - 0.38) * 5.5, 0, 1) * np.clip(1.15 - np.abs(k["t"] - 0.40) * 2.0, 0, 1)
    hue = np.mod(k["phi"] * 1.7 + k["t"] * 2.2 + v * 0.22, 1.0)
    stops = [col(0.52, 0.90, 0.84), col(0.94, 0.93, 0.95), col(0.97, 0.66, 0.80), col(0.74, 0.72, 0.94), col(0.52, 0.90, 0.84)]
    g = hue * 4
    i = np.clip(g.astype(int), 0, 3)
    st = np.stack(stops)
    pearl = st[i] + (st[i + 1] - st[i]) * (g - i)[..., None]
    lay(tone, drift * (0.5 + 0.45 * v2), pearl)
    tone *= (1 + 0.09 * (c.fine - 0.5) + 0.14 * (c.mid - 0.5))[..., None]
    lay(tone, np.clip(1 - e / 0.013, 0, 1) * 0.42, col(0.25, 0.20, 0.18))
    lay(tone, np.clip((c.streak - 0.55) * 3, 0, 1) * 0.28, col(0.36, 0.30, 0.26))
    # ribs, pale and worn, with the dark joint before each
    f, rib = k["f"], k["rib"]
    arcm = k["R"] * bn.SEG
    on_rib = np.clip((f - rib) * arcm / 0.02, 0, 1)
    lay(tone, on_rib * 0.9, col(0.815, 0.775, 0.740) * (1 + 0.25 * (c.mid - 0.5))[..., None])
    lay(tone, np.clip(1 - np.abs(f - rib) * arcm / 0.035, 0, 1) * 0.85, col(0.17, 0.13, 0.125))
    lay(tone, np.clip(1 - f * arcm / 0.05, 0, 1) * 0.8, col(0.17, 0.13, 0.125))
    # the grooves: dusk, then pink light at the bottom, barred by the ribs
    down = np.clip((k["t"] - 0.72) / 0.14, 0, 1)
    lay(tone, down * 0.45, col(0.30, 0.22, 0.22))
    lit = groove(c)
    lay(tone, np.clip(lit * 1.2, 0, 1), col(0.84, 0.50, 0.60))
    tone[k["step"]] = (col(0.42, 0.365, 0.345) * (0.85 + 0.3 * c.mid)[..., None])[k["step"]]
    lay(tone, np.where(k["tip"], 1.0, 0.0), col(0.77, 0.73, 0.70) * (1 + 0.3 * (c.mid - 0.5))[..., None])
    img[m] = tone[m]
    cut(c, m & ~k["step"], e, 0.016, 0.006)
    cut(c, m & ~k["step"], np.abs(f - rib) * arcm, 0.035, 0.014)
    # the prow's stone: the same tiles, plainer
    s, u = c.s / 100, c.u / 100
    flat = np.abs(c.nz) > 0.5
    stone = c.on & np.isin(c.rid, [sp.ROLES.index("tan")])
    na, nb, e = tiles(s, np.where(flat, u, c.z / 100 + 7), 0.55, 0.27, 5)
    v, v2 = h2(na, nb, 21), h2(na, nb, 22)
    q = np.ones((*m.shape, 3), np.float32)
    q[v < 0.16] = col(1.02, 0.84, 0.80)
    q[(v >= 0.16) & (v < 0.30)] = col(0.88, 0.99, 0.94)
    q[(v >= 0.30) & (v < 0.42)] = col(0.86, 0.82, 0.80)
    q *= (0.95 + 0.10 * v2)[..., None]
    img[stone] *= q[stone]
    lay(img, np.where(stone, np.clip(1 - e / 0.012, 0, 1) * 0.38, 0), col(0.24, 0.19, 0.17))
    cut(c, stone, e, 0.016, 0.008)
    lay(img, np.where(stone, np.clip(1 - np.abs(e - 0.035) / 0.016, 0, 1) * c.wear * 0.4, 0), col(0.86, 0.80, 0.74))
    # pipes: rosy where they stand over the light
    glow_ = c.on & (c.rid == sp.ROLES.index("glow"))
    img[glow_] = (col(0.80, 0.40, 0.54) * (0.75 + 0.5 * c.mid)[..., None])[glow_]
    w = windows(c)
    lay(img, np.clip(w, 0, 1), col(0.95, 0.55, 0.28))


def groove(c):
    """How lit the floor of a groove is, 0..1."""
    k = coil(c)
    bars = np.clip(1.25 - 1.6 * np.abs(np.mod(k["f"] * 4, 1.0) - 0.5), 0, 1) * np.clip((k["rib"] - k["f"]) / 0.05, 0, 1) * np.clip(k["f"] / 0.05, 0, 1)
    floor = np.clip((k["t"] - 0.83) / 0.06, 0, 1)
    skirt = np.where((k["t"] < 0.06) & ~c.is_obj("Hull"), np.clip((k["crown"] - k["x"] - 0.66 * k["band"]) / (0.30 * k["band"]), 0, 1), 0)
    return np.where(k["m"] & ~k["step"] & ~k["tip"], np.maximum(floor, skirt) * bars, 0)


def windows(c):
    dark = c.on & np.isin(c.rid, [sp.ROLES.index("dark"), sp.ROLES.index("steel")]) & c.is_obj("Hull") & (np.abs(c.nz) < 0.5)
    a, b = c.s / 7.0, (c.z + 200) / 5.0
    n, r = np.floor(a), np.floor(b)
    inn = (np.abs(a - n - 0.5) < 0.30) & (np.abs(b - r - 0.5) < 0.26)
    return np.where(dark & inn & (h2(n, r, 31) > 0.80), 1.0, 0.0)


def glow(c):
    emi = np.zeros((*c.s.shape, 3), np.float32)
    pink = col(1.0, 0.30, 0.50)
    emi += pink * (groove(c) * 0.75)[..., None]
    lit = c.on & (c.rid == sp.ROLES.index("glow"))
    y = (750 - c.s) / 100
    bars = 0.45 + 0.55 * np.clip(1.3 - np.abs(np.sin(y * 9.0 + c.u / 30)) * 1.6, 0, 1)
    emi[lit] = (pink * (0.62 * bars)[..., None])[lit]
    b = lit & c.is_obj("Bell")
    emi[b] = col(1.0, 0.62, 0.74)
    emi += col(1.0, 0.45, 0.12) * (windows(c) * 0.9)[..., None]
    return emi


# (paler and cooler than the sheet, toward lilac: the game's warm light turned the sheet's own sand to brown wood)
sb.run({"name": "nacre", "art": bn.ART, "seams": [], "plates": [], "glow": glow, "cull": ("Hull",), "look": look, "line": 2.5,
        "sym": ("Hull", "JawU", "JawD", "Throat", "Bell_C", "LegF"),
        "rough": 0.62, "metallic": 0.12, "base": (0.685, 0.645, 0.625), "pale": (0.85, 0.81, 0.78), "seam_col": (0.17, 0.13, 0.125), "gun": (0.175, 0.165, 0.175),
        "grime": (0.60, 0.56, 0.56), "chips": 0.7, "dust": 0.1, "stain": 0.6, "slab": 0.14, "ao": 0.5,
        "small": {"Leg": 0.45, "Bell": 0.8, "Throat": 0.8}, "role_small": {"dark": 0.7, "glow": 0.4, "glass": 0.25}, "far_drop": ("Leg",), "far_cull": True})
