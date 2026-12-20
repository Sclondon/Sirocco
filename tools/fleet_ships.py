# The fleet: the user's nine ship turnaround sheets (art/concept/user_ships/, 2026-12-20) and how each is built.
# Read by tools/cut_fleet_sheet.py (cuts the views, prepares the generator inputs) and
# tools/build_ship_from_sheet.py (Blender: generator shape -> game model).
#
# Every sheet is one row of five views at one scale on light grey: front, left side, top, right side, rear.
# upright: the sheet draws the ship nose-up (01, 06): the generator is then given the ship standing (front, left,
#   right, rear views as drawn, the middle view unused) and the result is laid down nose-forward afterwards.
#   front_up: after laying it down, the sheet's front view faces up (True) or down (False).
# size: the ship's largest dimension in metres (Claude's pick, 2026-12-20: scouts ~4-5 m, gunships/dropships
#   ~6-8 m, cruiser and Guild ring ~12-15 m).
# tris: triangle budget of the game mesh.
# hole_frac: enclosed background holes smaller than this share of a view's box are filled (paint inside outlines);
#   bigger ones stay open (the Guild ring's hole).
# cuts: post-generator fix for gaps the generator filled in (it is only given front, side and rear views, so a slot
#   seen only from above comes out solid). Each cut is a top-view polygon [(x m, length fraction from the nose), ...]
#   in the generator frame (x across the beam, 0 = centre line), removed through the ship's full height with an exact
#   boolean after the shape is sharpened, before decimation. Optional "z": (lo m, hi m) limits the height.
#   twin_hull_gunship (2026-12-20, the user: "This one doesnt have its cutout"): the sheet's top view has an open slot
#   between the two outer hulls ahead of a shorter centre hull, and thin slits along the centre hull's front sides;
#   the generator ran the centre hull to the nose. Numbers measured off the sheet's top view (inner hull edges
#   ~0.55 m off the centre line, centre hull starting ~32% back, ~0.36 m half-width).
_TWIN_SLOT = [(-0.54, -0.1), (0.54, -0.1), (0.54, 0.40), (0.36, 0.40), (0.36, 0.35), (0.22, 0.32),
              (-0.22, 0.32), (-0.36, 0.35), (-0.36, 0.40), (-0.54, 0.40)]
SHIPS = {
    "dune_ship":            dict(sheet="00_original_dune_ship.png", upright=False, size=6.0, tris=9000),
    "monolith_cruiser":     dict(sheet="01_monolith_cruiser.png", upright=True, front_up=False, size=14.0, tris=10000),
    "ornithopter_scout":    dict(sheet="02_ornithopter_scout.png", upright=False, size=4.5, tris=7000),
    "flying_wing_dropship": dict(sheet="03_flying_wing_dropship.png", upright=False, size=7.0, tris=9000),
    "twin_hull_gunship":    dict(sheet="04_twin_hull_gunship.png", upright=False, size=7.0, tris=9000,
                                 cuts=[dict(poly=_TWIN_SLOT)]),
    "harkonnen":            dict(sheet="05_harkonnen.png", upright=False, size=8.0, tris=9500),
    "bene_gesserit":        dict(sheet="06_bene_gesserit.png", upright=True, front_up=True, size=6.5, tris=8000),
    "imperial":             dict(sheet="07_imperial.png", upright=False, size=9.0, tris=9500),
    "spacing_guild":        dict(sheet="08_spacing_guild.png", upright=False, size=13.0, tris=10000, hole_frac=0.05),
}
ROLES = ("front", "left", "top", "right", "back")
