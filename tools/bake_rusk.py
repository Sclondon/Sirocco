# Paints and exports House Rusk's ship (tools/build_rusk.py) with tools/ship_bake.py: plates patched from other ships, red
# paint and yellow bands rubbed down to grey steel and rust, brown iron girders, a furnace burning in the middle.
#   blender -b --factory-startup art/ship/houses/rusk/v2/rusk.blend --python tools/bake_rusk.py
import math, os, sys
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_rusk as br
import ship_bake as sb
import house_paint as hp
from ship_bake import col


def look(c, img):
    P = hp.Paint(c, img)
    lay = P.lay
    y, x, z = -c.s, c.u, -c.z
    tan = c.on & np.isin(c.rid, [0, 6])
    iron = c.on & np.isin(c.rid, [5, 8])
    works = c.on & np.isin(c.rid, [1, 7])
    ang = np.degrees(np.arctan2(z, x))          # 0 abeam, 90 on top
    r = np.hypot(x, z)
    # each plate's number, its nearest edge, how far down it a place is; flow: the way the rust runs, side: across that
    tone, seam, run, flow, side = (np.full(c.s.shape, v) for v in (0.5, 99.0, 99.0, 0.0, 0.0))
    yellow, edge_y = np.zeros(c.s.shape, bool), np.full(c.s.shape, 99.0)

    def put(m, t, f, g):
        tone[m], seam[m], run[m], flow[m], side[m] = t[0][m], t[1][m], t[2][m], f[m], g[m]
    drum = tan & (c.is_obj("Shell") | (c.is_obj("Top") & (y < -455) & (r < 210)))
    down = (90 - ang) * 0.01745 * 200           # from the crown round and down, in centimetres
    put(drum, hp.courses(down, y + 800, [-20, 66, 142, 204, 270], 92, 3.0), down, y)
    for a, b in ((268, 372), (-548, -468)):
        yellow |= drum & (y > a) & (y < b)
        edge_y = np.where(drum, np.minimum(edge_y, np.minimum(np.abs(y - a), np.abs(y - b))), edge_y)
    long_ = tan & c.is_obj("Top") & ~drum
    a2 = 90 - np.degrees(np.arctan2(z - 294, x))
    put(long_, hp.courses(a2 * 0.01745 * 82, y + 700, [-10, 52, 118, 180, 270], 96, 5.0), a2 * 1.43, y)
    q, rad, d = br.TANKS["TankA_R"]
    m = tan & c.is_obj("Tank")
    v = np.array(d) / np.linalg.norm(d)
    e = np.cross(v, [0, 0, 1.0])
    e /= np.linalg.norm(e)
    f = np.cross(v, e)
    px, py, pz = x / 100 - q[0], y / 100 - q[1], z / 100 - q[2]
    h = np.clip((px * v[0] + py * v[1] + pz * v[2]) / rad, -1, 1)
    lat = np.degrees(np.arccos(h))
    lon = np.degrees(np.arctan2(px * e[0] + py * e[1] + pz * e[2], px * f[0] + py * f[1] + pz * f[2])) + 180
    # (gores: joints by the degree, so they close round the tank and meet at its ends)
    row = np.searchsorted([24, 52, 88, 96, 131, 158], lat)
    gore = np.array([1, 5, 8, 8, 8, 5, 1])[row]
    fl = lon / 360 * gore + 0.5 * (row % 2)
    ds = np.abs(fl - np.rint(fl)) / gore * 360 * 0.01745 * 128 * np.sin(np.radians(lat))
    dl = np.min([np.abs(lat - k) for k in (24, 52, 96, 131, 158)], axis=0) * 2.23
    top_ = np.array([0, 24, 52, 88, 96, 131, 158])[row]
    put(m, (hp.rnd(np.floor(fl) % gore, row, 7.0), np.minimum(ds, dl), (lat - top_) * 2.23), lat * 2.23, lon * 2.23 * np.maximum(np.sin(np.radians(lat)), 0.35))
    yellow |= m & (lat > 96) & (lat < 131)
    edge_y = np.where(m, np.minimum(np.abs(lat - 96), np.abs(lat - 131)) * 2.23, edge_y)

    steel, red, gold = col(0.545, 0.565, 0.58), col(0.510, 0.180, 0.120), col(0.735, 0.560, 0.155)
    dark, rust, deep, pale = col(0.075, 0.048, 0.036), col(0.42, 0.185, 0.075), col(0.215, 0.105, 0.06), col(0.80, 0.755, 0.69)
    # bare plates of grey steel among red ones: the paint comes off in from the plates' edges, clean-edged, and along the runs
    chip = 0.66 * hp.noise(flow / 13, side / 9, 41, 5) + 0.34 * hp.noise(flow / 40, side / 6, 42, 3) + 0.17 * np.exp(-seam / 7) + 0.16 * c.edge
    painted = tan & ~yellow & (tone > 0.34)
    film = 1 - hp.step(chip + 0.10 * (hp.rnd(tone, 3.0) - 0.5), 0.565, 14)
    lay(np.where(tan & (tone <= 0.34), 0.9, 0), steel)
    lay(np.where(painted, film * 0.96, 0), red)
    lay(np.where(painted, film * hp.step(hp.noise(flow / 60, side / 17, 45, 3), 0.62, 6) * 0.35, 0), col(0.60, 0.30, 0.22))       # (sun-faded)
    film_y = 1 - hp.step(chip + 0.12 * np.exp(-edge_y / 5), 0.635, 14)
    lay(np.where(yellow, film_y * 0.96, 0), gold)
    P.plates(tan, hp.rnd(tone, 9.0), 0.17)
    lay(np.where(tan, 0.05 + 0.20 * hp.step(hp.noise(flow / 70, side / 34, 48, 4), 0.55, 4), 0), col(0.30, 0.20, 0.145))
    # a rim of rust round every bare place, then fine runs of it down the plates
    rim = np.clip(1 - np.abs(chip - np.where(yellow, 0.625, 0.555)) / 0.035, 0, 1)
    lay(np.where(tan & (yellow | painted), rim * 0.62, 0), rust)
    bare = np.where(yellow, 1 - film_y, np.where(painted, 1 - film, 0.62))
    lay(np.where(tan, bare * hp.step(hp.noise(flow / 16, side / 9, 47, 4), 0.56, 8) * 0.62, 0), rust)
    P.streaks(tan, flow, side, deep, None, 90, 1.6, 0.42, 51)
    P.streaks(tan, flow, side, rust, col(0.62, 0.55, 0.49), 48, 1.4, 0.42, 57)
    P.seams(tan, seam, run, side, dark, pale, 1.5, 0.86, 46, 0.68)
    # iron: brown, rolled along its length, its edges rubbed to metal
    iflow, iside = np.where(np.abs(c.ny) > 0.6, z, ang * 3.0 + y * 0.35), np.where(np.abs(c.ny) > 0.6, x, y)
    for mm, base, k in ((iron, col(0.345, 0.295, 0.265), 0.9), (works, col(0.120, 0.098, 0.088), 0.8)):
        lay(np.where(mm, k, 0), base)
        P.streaks(mm, iflow, iside, base * 0.45, base * 1.7, 60, 2.2, 0.6, 61)
        lay(np.where(mm, hp.step(hp.noise(iflow / 22, iside / 9, 63, 4), 0.60, 11) * 0.62, 0), col(0.36, 0.155, 0.065))
    hoop = iron & c.is_obj("Hull") & (r > 325) & (y > -225) & (y < -80)
    pl = np.abs(((ang + 11) / 22.5) % 1 - 0.5)
    lay(np.where(hoop & (pl > 0.36) & (np.abs(c.ny) < 0.5), 0.30, 0), col(0.46, 0.40, 0.36))
    lay(np.where(hoop, np.clip(2.0 - np.abs(pl - 0.36) * 22.5 * 6.2, 0, 1) * 0.85, 0), dark)
    # panels on the dark works
    wt, ws, wr = hp.courses(np.where(r < 175, y, z) + 800, ang * 3.0 + 600, [0, 60, 96, 150, 190, 260, 300, 372, 420, 505, 560, 640, 700, 790, 850, 930, 1010, 1090, 1180, 1260, 1340, 1420, 1500, 1600], 46, 8.0)
    P.plates(works, wt, 0.30)
    lay(np.where(works, np.clip(1.9 - ws, 0, 1) * 0.8, 0), col(0.028, 0.022, 0.02))
    lay(np.where(works, np.clip(1.3 - np.abs(ws - 3.2), 0, 1) * 0.35, 0), col(0.40, 0.34, 0.30))
    # the front face: spokes and rings; the hatch's yellow bar
    face = works & (y > 672) & (r < 168)
    sp_ = np.abs((ang / 15) % 1 - 0.5) * 15 * 0.01745 * r
    lay(np.where(face & (r > 92), np.clip(2.0 - sp_, 0, 1) * 0.8, 0), col(0.030, 0.024, 0.02))
    door = iron & c.is_obj("Door")
    lay(np.where(door, np.clip(1.9 - np.minimum(np.abs(r - 52), np.abs(r - 28)), 0, 1) * 0.85, 0), dark)
    lay(np.where(door & (np.abs(z) < 7), (1 - hp.step(hp.noise(x / 8, z / 5, 66, 3), 0.60, 12)) * 0.9, 0), gold)
    lay(np.where(m, hp.step(h + 0.14 * (hp.noise(lon / 14, lat / 40, 69, 3) - 0.5), 0.86, 9) * 0.72, 0), col(0.045, 0.034, 0.03))      # (soot at the vent)
    P.crevices(tan | iron, dark, 0.85)
    P.crevices(works, col(0.02, 0.016, 0.014), 0.9)
    P.worn(tan, col(0.70, 0.62, 0.55), deep, 0.85, flow, side)
    P.worn(iron, col(0.52, 0.445, 0.385), None, 0.62)
    P.worn(works, col(0.33, 0.28, 0.245), None, 0.6)


def hidden(name, p, n, role):
    """Under the shells nothing of the drums is ever seen (the fold's light lies between)."""
    if role == "glass":
        return True         # (bars' buried ends)
    if name in ("ShellU", "Top") and p.z > 0.3 and math.hypot(p.x, p.z) < 1.9 and (n.x * p.x + n.z * p.z) < -0.5 and -6.9 < p.y < 6.3 and (p.y > 2.7 or p.y < -4.7):
        return True         # (the shells' insides, but for the lips that stand clear)
    return name == "Hull" and math.hypot(p.x, p.z) > 1.5 and math.hypot(p.x, p.z) < 1.75 and abs(n.y) < 0.3 and (p.y > 2.7 or p.y < -4.7) and abs(p.z) > 0.95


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
    cell = hp.rnd(np.floor(c.s / 13), np.floor(c.z / 9), 3.0)
    m = c.on & (c.rid == 1) & c.is_obj("Hull") & (cell > 0.88) & (np.abs(c.s / 13 % 1 - 0.5) < 0.34) & (np.abs(c.z / 9 % 1 - 0.5) < 0.24) & (c.nx > 0.2)
    emi[m] = col(1.0, 0.33, 0.07) * 0.8
    return emi


sb.run({"name": "rusk", "uv_angle": 62, "art": br.ART, "seams": [], "plates": [], "glow": glow, "look": look,
        "cull": ("Hull", "Works", "Top", "ShellU", "Barrel", "Bell_R", "TankA_R"), "cull_with": ("Hull", "Works", "Top"), "drop": hidden,
        "sym": ("Hull", "Works", "Top", "ShellU", "Core", "VentGlow", "Barrel"), "rough": 0.62, "metallic": 0.15, "base": (0.47, 0.465, 0.46), "pale": (0.62, 0.52, 0.44),
        "grime": (0.20, 0.15, 0.12), "chips": 0.0, "slab": 0.06, "stain": 0.2, "grain": 0.0, "edges": 0.055, "ao": 0.6, "edge": 0.0, "edge2": 0.0, "glow_col": (0.34, 0.09, 0.03),
        "small": {"Leg": 0.4, "VentGlow": 0.22, "Core": 0.45, "Bell": 0.6, "Barrel": 0.45}, "role_small": {"dark": 0.55, "steel": 0.62}, "far_drop": ("Leg", "VentGlow", "Barrel", "Works")})
