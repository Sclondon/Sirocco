# Carrier fighters (2026-12-21; the user: "The ship(s) we fly should be large carriers, keep the models but we need
# concepts for smaller fighters that some ships can launch like thr barge"). One concept sheet,
# art/concept/fighters/01_carrier_fighters.png: four crafts, each drawn once in a three-quarter view from above.
# Read by tools/cut_fighters.py (crop each craft) and tools/build_fighter.py (Blender: generator shape -> game model).
#
# box: the craft's crop on the sheet (x0, y0, x1, y1 px of the 2688x1512 sheet).
# size: largest dimension in m; tris: triangle budget; tex: texture size. (Claude's picks: fighters 3.2-5 m, well
#   under the fleet's 6-14 m hulls; 3.5-4.5k triangles and 1024 px textures for phones.)
# turn: Euler degrees (X, Y, Z, applied in that order) that turn the generator's shape (Hunyuan3D 2.1 laid all four
#   level, nose -X, up +Z) to the game's frame: nose +Y (Godot -Z), up +Z, left-right symmetric about X = 0.
# dome: (drone only) paint the top-front hump a dark sensor dome with a glowing eye, so it reads as pilotless:
#   (centre x, y in the game frame as fractions of the half-extents, on the top surface there; radius as a share of
#   the length).
SHEET = "art/concept/fighters/01_carrier_fighters.png"
FIGHTERS = {
    "interceptor": dict(box=(130, 90, 1350, 690), size=5.0, tris=4000, tex=1024, turn=(0, 0, -90)),
    "bomber":      dict(box=(1530, 90, 2480, 700), size=4.5, tris=4500, tex=1024, turn=(0, 0, -90)),
    "drone":       dict(box=(320, 780, 1120, 1380), size=3.2, tris=3500, tex=1024, turn=(0, 0, -90), dome=(0.0, 0.55, 0.2)),
    "scout":       dict(box=(1540, 690, 2460, 1420), size=4.5, tris=4500, tex=1024, turn=(0, 0, -90)),
}
