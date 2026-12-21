# The fleet: the user's nine ship turnaround sheets (art/concept/user_ships/, 2026-12-20) and how each is built.
# Read by tools/cut_fleet_sheet.py (cuts the views, prepares the generator inputs) and
# tools/build_ship_from_sheet.py (Blender: generator shape -> game model).
#
# Every sheet is one row of five views at one scale on light grey: front, left side, top, right side, rear.
# upright: the sheet draws the ship nose-up (01, 06): the generator is then given the ship standing (front, left,
#   right, rear views as drawn, the middle view unused) and the result is laid down nose-forward afterwards.
#   front_up: after laying it down, the sheet's front view faces up (True) or down (False).
#   stand: (upright ships) fly it standing as drawn instead, tall axis up, the sheet's front view forward and its
#   rear view (the engines) aft. The Barge (01), the user, 2026-12-21: "Wasnt the barge supposed to be vertical?"
# size: the ship's largest dimension in metres (Claude's pick, 2026-12-20: scouts ~4-5 m, gunships/dropships
#   ~6-8 m, cruiser and Guild ring ~12-15 m).
# tris: triangle budget of the game mesh. tex: texture size (default 1024).
# stretch: lengthen the ship along its axis (generator frame, metres after scaling to size, nose at -Y). The plain
#   slab of the shape between a and b is stretched so the ship grows by n module lengths; the colour repeats the
#   sheet's band between length fractions mod[0] and mod[1] from the nose (groove to groove) n more times, so the
#   panels repeat instead of smearing. The result is recentred.
# lining: paint the bore (faces looking in at the axis) a dark lining with glowing rings under each repeated
#   groove, colour col, ring_w metres wide: an emission texture, since the sheet never shows the inside.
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
    "monolith_cruiser":     dict(sheet="01_monolith_cruiser.png", upright=True, stand=True, size=14.0, tris=10000),
    "ornithopter_scout":    dict(sheet="02_ornithopter_scout.png", upright=False, size=4.5, tris=7000),
    "flying_wing_dropship": dict(sheet="03_flying_wing_dropship.png", upright=False, size=7.0, tris=9000),
    "twin_hull_gunship":    dict(sheet="04_twin_hull_gunship.png", upright=False, size=7.0, tris=9000,
                                 cuts=[dict(poly=_TWIN_SLOT)]),
    "harkonnen":            dict(sheet="05_harkonnen.png", upright=False, size=8.0, tris=9500),
    "bene_gesserit":        dict(sheet="06_bene_gesserit.png", upright=True, front_up=True, size=6.5, tris=8000),
    "imperial":             dict(sheet="07_imperial.png", upright=False, size=9.0, tris=9500),
    # The Wheel: lengthened into a long open tube to fly through (the user, 2026-12-21: "The wheel ship needs to be a
    # much longer tube", then "Rather than docking its a tube you fly through", a shortcut between systems).
    # size stays the sheet ring's 13 m across; see "stretch" and "lining" in build_ship_from_sheet.py.
    "spacing_guild":        dict(sheet="08_spacing_guild.png", upright=False, size=13.0, tris=15000, hole_frac=0.05,
                                 tex=2048,
                                 stretch=dict(a=-0.6, b=1.2, mod=(0.315, 0.665), n=19),
                                 lining=dict(col=(0.6, 0.45, 1.0), ring_w=0.3)),
}
ROLES = ("front", "left", "top", "right", "back")
