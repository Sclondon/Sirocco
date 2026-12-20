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
SHIPS = {
    "dune_ship":            dict(sheet="00_original_dune_ship.png", upright=False, size=6.0, tris=9000),
    "monolith_cruiser":     dict(sheet="01_monolith_cruiser.png", upright=True, front_up=False, size=14.0, tris=10000),
    "ornithopter_scout":    dict(sheet="02_ornithopter_scout.png", upright=False, size=4.5, tris=7000),
    "flying_wing_dropship": dict(sheet="03_flying_wing_dropship.png", upright=False, size=7.0, tris=9000),
    "twin_hull_gunship":    dict(sheet="04_twin_hull_gunship.png", upright=False, size=7.0, tris=9000),
    "harkonnen":            dict(sheet="05_harkonnen.png", upright=False, size=8.0, tris=9500),
    "bene_gesserit":        dict(sheet="06_bene_gesserit.png", upright=True, front_up=True, size=6.5, tris=8000),
    "imperial":             dict(sheet="07_imperial.png", upright=False, size=9.0, tris=9500),
    "spacing_guild":        dict(sheet="08_spacing_guild.png", upright=False, size=13.0, tris=10000, hole_frac=0.05),
}
ROLES = ("front", "left", "top", "right", "back")
