# Paints and exports Nacre's ship (tools/build_nacre.py) with tools/ship_bake.py: mother-of-pearl in large uneven plates
# with growth lines over the coil, worn pale ribs, pink light down in the grooves, orange windows in the slot.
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
    crown = 1.74 + 2.38 * (1 - np.exp(-phi / TAU * 0.85))
    lag = np.where(c.is_obj("Hull") & (R - r < bn.TC * band), bn.SWEEP * (1 - np.clip(x / crown, 0, 1) ** 2), 0)
    p = (phi + lag - at) / seg
    t = (R - r) / band
    ST.update(m=gold, step=c.on & (c.rid == sp.ROLES.index("glass")), tip=h & (r < bn.R(TAU * 4.35) * 1.02), phi=phi, t=t, f=p - np.floor(p), n=np.floor(p), turn=turn, band=band, R=R, x=x, crown=crown, side=np.where(c.is_obj("Hull") & (t < bn.TC), x + np.clip(t, 0, 1) * band, crown + t * band),
              rib=np.where(c.is_obj("Hull") | w, bn.RIB, 0.88))
    return ST


def slabs(c, k):
    """The shell between two ribs is a few large plates, no two alike, their joints wandering along the growth of the shell:
    (a random a plate, another, how near its joint in metres)."""
    arc = k["f"] * k["R"] * bn.SEG
    size = 0.95 * np.clip(k["band"] / 1.6, 0.30, 1.0)
    row = k["n"] + 40 * k["turn"]
    lean = (h2(row, row * 0, 71) - 0.5) * 0.5
    w = k["side"] / size + lean * k["f"] + 0.16 * np.sin(arc / size * 3.1 + 6.3 * h2(row, row * 0, 72)) + 0.55 * (c.fbm(55, 151, 2) - 0.5)
    base = np.floor(w)
    d1, d2, who = np.full(w.shape, 9.0), np.full(w.shape, 9.0), np.zeros(w.shape)
    for o in (-2, -1, 0, 1, 2):
        at = base + o + 0.5 + 0.80 * (h2(base + o, row, 73) - 0.5)
        d = np.abs(w - at)
        near = d < d1
        d2 = np.where(near, d1, np.minimum(d2, d))
        who = np.where(near, base + o, who)
        d1 = np.where(near, d, d1)
    e = (d2 - d1) / 2 * size
    # a few are broken across
    br = h2(who, row, 74)
    y = k["f"] - (0.25 + 0.3 * h2(who, row, 75)) - 0.10 * np.sin(w * 4.0)
    cut_ = br > 0.62
    e = np.where(cut_, np.minimum(e, np.abs(y) * k["R"] * bn.SEG), e)
    who = who * 2 + np.where(cut_ & (y > 0), 1, 0)
    return h2(who, row, 76), h2(who, row, 77), e


def pearl(h):
    """Mother-of-pearl round its circle: cream, rose, lilac, teal, mint, back to cream."""
    stops = np.stack([col(0.97, 0.94, 0.92), col(0.99, 0.72, 0.82), col(0.86, 0.78, 0.98), col(0.50, 0.84, 0.90), col(0.68, 0.95, 0.84), col(0.97, 0.94, 0.92)])
    g = np.mod(h, 1.0) * 5
    i = np.clip(g.astype(int), 0, 4)
    f = g - i
    f = f * f * (3 - 2 * f)
    return stops[i] + (stops[i + 1] - stops[i]) * f[..., None]


def shell(c):
    """The coil's own colour, before any grime."""
    if "tone" in ST:
        return ST["tone"], ST["lines"], ST["e"]
    k = coil(c)
    v, v2, e = slabs(c, k)
    crown = np.clip(1.25 - np.abs(k["t"] - 0.32) * 1.9, 0, 1)
    slow = c.fbm(210, 160, 3)
    # cream, warm here and grey there; the colours come over it in drifts, a little different on each plate
    tone = np.zeros((*k["m"].shape, 3), np.float32)
    tone[:] = col(0.860, 0.815, 0.810)
    lay(tone, np.clip((c.fbm(60, 165, 2) - 0.40) * 3, 0, 1) * 0.5, col(0.80, 0.70, 0.70))
    drift = np.clip((c.fbm(120, 155, 3) + 0.22 * (v2 - 0.5) - 0.40) * 4.5, 0, 1)
    lay(tone, (0.10 + 0.72 * drift) * (0.45 + 0.55 * crown), pearl(2.2 * slow + 0.45 * (v - 0.5) + 0.16 * k["side"] + 0.06 * k["n"]))
    tone *= (0.88 + 0.20 * h2(v * 65535, v2 * 65535, 78))[..., None]
    # growth lines: fine, uneven, running with the ribs
    g = k["f"] * k["R"] * bn.SEG + 0.10 * (c.fbm(45, 170, 2) - 0.5)
    fine = 0.5 + 0.5 * np.sin(g * 38 + 3 * np.sin(g * 11))
    broad = 0.5 + 0.5 * np.sin(g * 14 + 2 * np.sin(g * 6 + k["n"]))
    lines = 0.55 * fine + 0.45 * broad
    tone *= (0.90 + 0.16 * lines)[..., None]
    ST.update(tone=tone, lines=lines, e=e)
    return tone, lines, e


def look(c, img):
    k = coil(c)
    m = k["m"]
    tone, lines, e = shell(c)
    tone = tone.copy()
    lay(tone, np.clip(1.3 - e / 0.020, 0, 1) * 0.60, col(0.33, 0.24, 0.30))
    lay(tone, np.clip(1 - np.abs(e - 0.050) / 0.022, 0, 1) * 0.45, col(0.99, 0.95, 0.94))
    lay(tone, np.clip((c.streak - 0.58) * 3, 0, 1) * 0.16, col(0.46, 0.36, 0.40))
    # ribs, pale and worn, with the dark joint before each
    f, rib = k["f"], k["rib"]
    arcm = k["R"] * bn.SEG
    on_rib = np.clip((f - rib) * arcm / 0.02, 0, 1)
    lay(tone, on_rib * 0.9, col(0.920, 0.870, 0.850) * (1 + 0.20 * (c.mid - 0.5))[..., None])
    lay(tone, np.clip(1 - np.abs(f - rib) * arcm / 0.045, 0, 1) * 0.85, col(0.24, 0.16, 0.20))
    lay(tone, np.clip(1 - f * arcm / 0.060, 0, 1) * 0.75, col(0.24, 0.16, 0.20))
    # the grooves: dusk, then pink light at the bottom, barred by the ribs
    lay(tone, np.clip((k["t"] - 0.76) / 0.12, 0, 1) * 0.35, col(0.42, 0.24, 0.33))
    lay(tone, np.clip(groove(c) * 1.2, 0, 1), col(0.98, 0.50, 0.68))
    tone[k["step"]] = (col(0.52, 0.42, 0.45) * (0.85 + 0.3 * c.mid)[..., None])[k["step"]]
    lay(tone, np.where(k["tip"], 1.0, 0.0), pearl(0.12 + 0.3 * c.big) * (1 + 0.2 * (c.mid - 0.5))[..., None])
    img[m] = tone[m]
    cut(c, m & ~k["step"], e, 0.026, 0.010)
    cut(c, m & ~k["step"], np.abs(f - rib) * arcm, 0.040, 0.014)
    c.height[:] = np.where(m & ~k["step"], c.height - 0.0022 * lines, c.height)
    # the prow's stone: the same tiles, plainer
    s, u = c.s / 100, c.u / 100
    flat = np.abs(c.nz) > 0.5
    stone = c.on & np.isin(c.rid, [sp.ROLES.index("tan")])
    na, nb, e = tiles(s, np.where(flat, u, c.z / 100 + 7), 1.05, 0.52, 5)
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
    floor = np.clip((k["t"] - 0.80) / 0.09, 0, 1)
    skirt = np.where((k["t"] < 0.06) & ~c.is_obj("Hull"), np.clip((k["crown"] - k["x"] - 0.68 * k["band"]) / (0.22 * k["band"]), 0, 1), 0)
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
    # (a little light of its own in the shell: pearl shines from within, and the game's warm lamp cannot brown it)
    k = coil(c)
    tone, _, e = shell(c)
    own = k["m"] & ~k["step"]
    emi[own] = (tone * col(0.150, 0.190, 0.310) * np.clip(e / 0.04, 0.3, 1)[..., None])[own]
    stone = c.on & (c.rid == sp.ROLES.index("tan"))
    emi[stone] = (np.broadcast_to(col(0.060, 0.072, 0.115), emi.shape) * (0.7 + 0.6 * c.mid)[..., None])[stone]
    emi += pink * groove(c)[..., None]
    lit = c.on & (c.rid == sp.ROLES.index("glow"))
    y = (750 - c.s) / 100
    bars = 0.45 + 0.55 * np.clip(1.3 - np.abs(np.sin(y * 9.0 + c.u / 30)) * 1.6, 0, 1)
    emi[lit] = (pink * (0.62 * bars)[..., None])[lit]
    b = lit & c.is_obj("Bell")
    emi[b] = col(1.0, 0.62, 0.74)
    emi += col(1.0, 0.45, 0.12) * (windows(c) * 0.9)[..., None]
    return emi


# (paler and cooler than the sheet, with a faint glow of its own: the game's warm light turned the sheet's own sand to brown)
sb.run({"name": "nacre", "art": bn.ART, "seams": [], "plates": [], "glow": glow, "cull": ("Hull",), "look": look, "line": 2.5,
        "sym": ("Hull", "JawU", "JawD", "Throat", "Bell_C", "LegF"),
        "rough": 0.45, "metallic": 0.12, "base": (0.790, 0.755, 0.775), "pale": (0.95, 0.92, 0.91), "seam_col": (0.17, 0.13, 0.125), "gun": (0.175, 0.165, 0.175),
        "grime": (0.60, 0.56, 0.56), "chips": 0.7, "dust": 0.1, "stain": 0.6, "slab": 0.14, "ao": 0.5,
        "small": {"Leg": 0.45, "Bell": 0.8, "Throat": 0.8}, "role_small": {"dark": 0.7, "glow": 0.4, "glass": 0.25}, "far_drop": ("Leg",), "far_cull": True, "far_ratio": 0.44, "uv_angle": 60})
