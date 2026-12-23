# The cargo hold over the port (the user, 2026-12-23, of the trade screen: "we need to make the top ui part look like
# your ship and cargo hold"). One hold interior shared by every hull, set into the lower side of the ship you fly
# (scripts/ui/hold_view.gd, HoldView), its open face toward the camera, your cargo cards standing in it.
#
# Parts, each its own object so HoldView can stretch and repeat them (Godot names in brackets):
#   Shell   the bay itself: floor, ceiling, back wall of stacked plates, end walls. Stretched across.
#   Rib     one frame rib (post on the back wall, floor and ceiling beams, knee braces). Repeated across.
#   Clamp   one cargo cradle on the floor between ribs. Repeated with the ribs.
#   Lamp    one downlight under a rib's ceiling beam (lit). Repeated with the ribs.
#   Rails   two floor rails and the lit strip along the floor's front lip. Stretched.
#   Lintel  the hull plating over the opening, with a recess for the readouts. Stretched; HoldView gives it the hull's
#           own material, so the plating is that ship's colour and wear.
#   Strip   the bronze readout plate in the lintel's recess (money, hold, fuel are drawn over it). Stretched.
#   Sill    the hull plating under the opening, a channel along its face for the berth lamps. Stretched; hull material.
#   JambL / JambR  the plating at the ends. Moved, not stretched; hull material.
#   Berth   one berth lamp (one per unit of hold capacity, drawn as a MultiMesh in that channel).
#
# The authored opening is 10 m wide and 4.6 tall, centred on the origin, 3 deep, open toward Blender -Y (Godot +Z,
# the camera). Colour is in the materials (flat colours, the shell's plates a little uneven): no texture.
#   "C:/Program Files/Blender Foundation/Blender 4.3/blender.exe" -b --factory-startup -P tools/build_hold.py
import bpy, bmesh, math, os, sys
from mathutils import Vector

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "models", "hold")
ART = os.path.join(ROOT, "art", "hold")
W, H, D = 10.0, 4.6, 3.0  # opening width, height, bay depth
X0, X1, Z0, Z1 = -W / 2, W / 2, -H / 2, H / 2
RIB_W = 0.34

MATS = {}


def mat(name, col, metal=0.5, rough=0.5, emit=None, strength=0.0):
    if name in MATS:
        return MATS[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value = (*col, 1.0)
    b.inputs["Metallic"].default_value = metal
    b.inputs["Roughness"].default_value = rough
    if emit is not None:
        b.inputs["Emission Color"].default_value = (*emit, 1.0)
        b.inputs["Emission Strength"].default_value = strength
    MATS[name] = m
    return m


def box(bm, x0, x1, y0, y1, z0, z1):
    """An axis box into bm (outward faces)."""
    r = bmesh.ops.create_cube(bm, size=1.0)
    vs = r["verts"]
    for v in vs:
        v.co.x = x0 if v.co.x < 0 else x1
        v.co.y = y0 if v.co.y < 0 else y1
        v.co.z = z0 if v.co.z < 0 else z1
    return vs


def bevel_box(bm, x0, x1, y0, y1, z0, z1, off):
    vs = box(bm, x0, x1, y0, y1, z0, z1)
    es = list({e for v in vs for e in v.link_edges})
    bmesh.ops.bevel(bm, geom=es, offset=off, segments=1, affect="EDGES", profile=0.5)


def quad(bm, a, b, c, d, n, mat=0):
    """A quad facing n (corners in any turn: put in the order whose normal is n)."""
    vs = [Vector(a), Vector(b), Vector(c), Vector(d)]
    if (vs[1] - vs[0]).cross(vs[2] - vs[0]).dot(Vector(n)) < 0:
        vs.reverse()
    f = bm.faces.new([bm.verts.new(v) for v in vs])
    f.material_index = mat
    return f


def make(name, build, m, closed=True):
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    build(bm)
    if closed:
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    if isinstance(m, list):
        for x in m:
            me.materials.append(x)
    else:
        me.materials.append(m)
    for p in me.polygons:
        p.use_smooth = False
    return ob


# ---------------------------------------------------------------- parts

def shell(bm):
    # Inward faces only: the game draws the hold over the hull (it stands inside it), so no outside face may show.
    xa, xb = X0 - 0.2, X1 + 0.2
    quad(bm, (xa, 0, Z0), (xb, 0, Z0), (xb, D, Z0), (xa, D, Z0), (0, 0, 1))  # floor, facing up
    quad(bm, (xa, 0, Z1), (xb, 0, Z1), (xb, D, Z1), (xa, D, Z1), (0, 0, -1))  # ceiling, facing down
    quad(bm, (xa, 0, Z0), (xa, D, Z0), (xa, D, Z1), (xa, 0, Z1), (1, 0, 0))  # end walls, facing in
    quad(bm, (xb, 0, Z0), (xb, D, Z0), (xb, D, Z1), (xb, 0, Z1), (-1, 0, 0))
    # the back wall in stacked plates of two shades, a dark seam between each
    bands = [(Z0, Z0 + 0.9, 0), (Z0 + 0.94, Z0 + 2.2, 1), (Z0 + 2.24, Z0 + 3.4, 0), (Z0 + 3.44, Z1, 1)]
    for z0, z1, m in bands:
        quad(bm, (xa, D, z0), (xb, D, z0), (xb, D, z1), (xa, D, z1), (0, -1, 0), m)
    for z0, z1 in ((Z0 + 0.9, Z0 + 0.94), (Z0 + 2.2, Z0 + 2.24), (Z0 + 3.4, Z0 + 3.44)):
        quad(bm, (xa, D, z0), (xb, D, z0), (xb, D, z1), (xa, D, z1), (0, -1, 0), 2)


def rib(bm):
    w = RIB_W / 2
    bevel_box(bm, -w, w, D - 0.32, D, Z0, Z1, 0.04)  # post on the back wall
    bevel_box(bm, -w, w, 0.25, D, Z1 - 0.3, Z1, 0.04)  # ceiling beam
    bevel_box(bm, -w, w, 0.25, D, Z0, Z0 + 0.14, 0.03)  # floor beam
    # knee braces (diagonals, back corners)
    for zc, s in ((Z1 - 0.3, -1), (Z0 + 0.14, 1)):
        vs = box(bm, -w * 0.8, w * 0.8, -0.12, 0.12, -0.55, 0.55)
        for v in vs:
            c = Vector((v.co.x, v.co.y, v.co.z))
            ang = math.radians(45) * s
            y = c.y * math.cos(ang) - c.z * math.sin(ang)
            z = c.y * math.sin(ang) + c.z * math.cos(ang)
            v.co = Vector((c.x, y + D - 0.62, z + zc + s * 0.38))


def clamp(bm):
    # a cradle: two blocks with lips either side of where a crate stands, on a base plate
    box(bm, -0.55, 0.55, 0.6, 2.4, Z0, Z0 + 0.06)
    for sx in (-1, 1):
        bevel_box(bm, sx * 0.55 - 0.09, sx * 0.55 + 0.09, 0.7, 2.3, Z0 + 0.06, Z0 + 0.42, 0.03)
        bevel_box(bm, sx * 0.55 - 0.09 - sx * 0.12, sx * 0.55 + 0.09 - sx * 0.12, 0.7, 2.3, Z0 + 0.32, Z0 + 0.42, 0.02)


def lamp(bm):
    box(bm, -0.11, 0.11, 0.45, 0.85, Z1 - 0.34, Z1 - 0.3)


def rails(bm):
    for y in (1.0, 2.0):
        box(bm, X0, X1, y - 0.05, y + 0.05, Z0, Z0 + 0.07)


def floor_light(bm):
    box(bm, X0, X1, 0.06, 0.16, Z0, Z0 + 0.025)


def lintel(bm):
    # a thin coaming over the opening, flush with the hull's plating (v1's thick plate read as a box stuck on)
    bevel_box(bm, X0 - 0.2, X1 + 0.2, -0.5, 0.3, Z1, Z1 + 0.16, 0.04)
    bevel_box(bm, X0 - 0.15, X1 + 0.15, -0.58, -0.46, Z1 - 0.05, Z1 + 0.08, 0.03)  # the lip over the bay


def strip(bm):
    bevel_box(bm, X0 + 0.3, X1 - 0.3, -0.62, -0.5, Z1 + 0.28, Z1 + 1.32, 0.05)


def sill(bm):
    bevel_box(bm, X0 - 0.2, X1 + 0.2, -0.5, 0.3, Z0 - 1.0, Z0, 0.05)
    bevel_box(bm, X0 - 0.15, X1 + 0.15, -0.58, -0.46, Z0 - 0.08, Z0 + 0.05, 0.03)  # the lip under the bay


def jamb(bm, s):
    x0, x1 = (X1 + 0.05, X1 + 0.22) if s > 0 else (X0 - 0.22, X0 - 0.05)
    bevel_box(bm, x0, x1, -0.5, 0.3, Z0 - 1.0, Z1 + 0.16, 0.04)


def door(bm):
    # one leaf of the bay doors: half the opening, its edge on z 0 (the game slides the upper leaf up and the lower down
    # into the coaming and sill), a raised rib along it, set just behind the lips
    bevel_box(bm, X0 - 0.05, X1 + 0.05, -0.46, -0.36, 0.0, H / 2 + 0.1, 0.04)
    for x in (X0 + 1.5, 0.0, X1 - 1.5):
        bevel_box(bm, x - 0.12, x + 0.12, -0.52, -0.46, 0.15, H / 2, 0.03)
    bevel_box(bm, X0, X1, -0.54, -0.46, 0.0, 0.14, 0.03)


def hang_rail(bm):
    # the rail the cards hang from: a thin bronze bar W long (stretched in game), its top on z 0, toward the camera of
    # the bay's lips, with a fine lip along its foot
    bevel_box(bm, X0, X1, -0.75, -0.55, -0.12, 0.0, 0.03)
    bevel_box(bm, X0, X1, -0.78, -0.7, -0.16, -0.1, 0.02)


def rail_arm(bm):
    # an arm the rail hangs from: a slim strut from the rail's top (z 0) up 1 m (scaled in game to reach the hull), a
    # foot plate where it meets the hull and a collar on the rail
    bevel_box(bm, -0.06, 0.06, -0.7, -0.6, 0.0, 1.0, 0.02)
    bevel_box(bm, -0.16, 0.16, -0.72, -0.58, 0.92, 1.0, 0.02)
    bevel_box(bm, -0.12, 0.12, -0.8, -0.52, -0.02, 0.1, 0.02)


def crate(bm):
    # a cargo crate standing in a cradle: a block with two bands, its foot on the floor (z = Z0), its middle on y 1.5
    bevel_box(bm, -0.42, 0.42, 1.05, 1.95, Z0 + 0.06, Z0 + 0.86, 0.05)
    for z in (Z0 + 0.22, Z0 + 0.66):
        bevel_box(bm, -0.44, 0.44, 1.03, 1.97, z, z + 0.08, 0.02)


def hanger(bm):
    # one card's clamp, riding the rail: a carriage on it, a slim strap down and a jaw across the card's top edge;
    # origin at the rail's top, the jaw's foot at z -0.8
    bevel_box(bm, -0.28, 0.28, -0.9, -0.72, -0.26, 0.06, 0.04)
    bevel_box(bm, -0.05, 0.05, -0.86, -0.76, -0.66, -0.24, 0.02)
    bevel_box(bm, -0.42, 0.42, -0.92, -0.74, -0.8, -0.64, 0.03)


def berth(bm):
    bevel_box(bm, -0.5, 0.5, -0.04, 0.0, -0.5, 0.5, 0.12)


# ---------------------------------------------------------------- build

def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(ART, exist_ok=True)
    m_shell = mat("HoldShell", (0.13, 0.135, 0.14), 0.5, 0.6)
    m_shell2 = mat("HoldShell2", (0.1, 0.1, 0.105), 0.5, 0.65)
    m_seam = mat("HoldSeam", (0.02, 0.02, 0.02), 0.3, 0.8)
    m_rib = mat("HoldRib", (0.34, 0.25, 0.15), 0.8, 0.42)
    m_clamp = mat("HoldClamp", (0.07, 0.07, 0.075), 0.7, 0.4)
    m_lamp = mat("HoldLamp", (1.0, 0.8, 0.55), 0.0, 0.5, (1.0, 0.78, 0.5), 6.0)
    m_floor = mat("HoldFloorLight", (1.0, 0.62, 0.25), 0.0, 0.5, (1.0, 0.6, 0.22), 4.0)
    m_rail = mat("HoldRail", (0.3, 0.27, 0.22), 0.9, 0.3)
    m_bronze = mat("HoldBronze", (0.62, 0.42, 0.2), 0.9, 0.32)
    m_crate = mat("HoldCrate", (0.42, 0.36, 0.28), 0.2, 0.7)
    m_hull = mat("HoldHull", (0.55, 0.5, 0.42), 0.3, 0.6)  # (replaced by the hull's own material in game)
    m_strip = mat("HoldStrip", (0.5, 0.34, 0.16), 0.9, 0.38)
    m_berth = mat("HoldBerth", (1.0, 1.0, 1.0), 0.0, 0.5)
    make("Shell", shell, [m_shell, m_shell2, m_seam], closed=False)
    make("Rib", rib, m_rib)
    make("Clamp", clamp, m_clamp)
    make("Lamp", lamp, m_lamp)
    make("Rails", rails, m_rail)
    make("FloorLight", floor_light, m_floor)
    make("Lintel", lintel, m_hull)
    make("Strip", strip, m_strip)
    make("Sill", sill, m_hull)
    make("JambL", lambda bm: jamb(bm, -1), m_hull)
    make("JambR", lambda bm: jamb(bm, 1), m_hull)
    make("Berth", berth, m_berth)
    make("Door", door, m_hull)
    make("HangRail", hang_rail, m_bronze)
    make("RailArm", rail_arm, m_bronze)
    make("Crate", crate, m_crate)
    make("Hanger", hanger, m_bronze)
    # inside-out check: every closed part's signed volume must be positive
    for ob in bpy.context.scene.objects:
        tris = sum(len(p.vertices) - 2 for p in ob.data.polygons)
        if ob.name == "Shell":  # open: every face must face the bay's middle
            mid = Vector((0, D * 0.5, 0))
            bad = sum(1 for p in ob.data.polygons if p.normal.dot(mid - p.center) <= 0)
            print("PART %-11s tris %5d  faces turned away from the bay %d%s" % (ob.name, tris, bad, "  INSIDE OUT" if bad else ""))
            continue
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        vol = bm.calc_volume(signed=True)
        bm.free()
        print("PART %-11s tris %5d  volume %+.3f%s" % (ob.name, tris, vol, "  INSIDE OUT" if vol < 0 else ""))
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ART, "hold.blend"))
    for ob in bpy.context.scene.objects:
        ob.select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "hold.glb"), use_selection=True, export_apply=True,
                              export_yup=True, export_format="GLB")
    print("HOLD written", os.path.join(OUT, "hold.glb"))


main()
