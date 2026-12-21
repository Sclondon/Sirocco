# The great houses' ships (2026-12-21; the user: the house ships "needs to be all unified in a jodorowsky and
# villeneuve dune aesthetic, a more brutalist, otherworldly vibe", then picked sheets 1, 4, 6, 7, 8, 10 and 11 of
# art/concept/houses/v2/). Each sheet is one painted scene of one ship design (a second copy far behind it), so each
# house gets one ship. Same pipeline and keys as the fighters (tools/fighters.py): tools/cut_houses.py (crop +
# background removal), tools/gen_fighters.sh houses (Hunyuan3D 2.1), tools/build_fighter.py <name> houses.
# box: the foreground ship's crop on its 2688x1512 sheet. size: largest dimension in m, tris, tex: Claude's picks
# (the fleet's 6-14 m hulls; 5-6k triangles since a dozen fly near the camera at once).
# glow: the drawing's lit colours (hue range, min saturation, min value) baked into an emission map; rot: n-fold
# symmetry about the up axis for colouring the unseen side (tools/build_fighter.py).
# turn: degrees (X, Y, Z) from the generator's frame to nose +Y, up +Z; read off a look of the raw shape. Sable and
# Solenne fly standing up as drawn (a tower; a crown of petals round a spire): Claude's pick.
SETDIR = "houses"
HOUSE_SHIPS = {
    "vael":    dict(sheet="01_vael.png", box=(156, 300, 1905, 990), size=14.0, tris=5000, tex=1024, turn=(0, 0, 180),
               glow=[(0.42, 0.58, 0.25, 0.3)]),
    "karst":   dict(sheet="04_karst.png", box=(145, 155, 2145, 1220), size=15.0, tris=6000, tex=1024, turn=(0, 0, 180),
               glow=[(0.97, 0.04, 0.4, 0.4)]),
    "sable":   dict(sheet="06_sable.png", box=(800, 50, 1210, 1250), size=14.0, tris=5000, tex=1024, turn=(0, 0, -90), rot=4,
               glow=[(0.68, 0.8, 0.3, 0.25)]),
    "rhime":   dict(sheet="07_rhime.png", box=(150, 255, 2205, 1300), size=15.0, tris=6000, tex=1024, turn=(0, 0, 180),
               glow=[(0.48, 0.6, 0.2, 0.4)]),
    "solenne": dict(sheet="08_solenne.png", box=(115, 130, 2120, 1290), size=12.0, tris=6000, tex=1024, turn=(0, 0, -90), rot=14),
    "lirr":    dict(sheet="10_lirr.png", box=(160, 350, 2390, 1345), size=15.0, tris=6000, tex=1024, turn=(0, 0, 90),
               glow=[(0.66, 0.85, 0.12, 0.6)]),
    "nacre":   dict(sheet="11_nacre.png", box=(105, 205, 2445, 1320), size=15.0, tris=6000, tex=1024, turn=(0, 0, 90),
               glow=[(0.83, 1.0, 0.12, 0.4)]),
}
for _row in HOUSE_SHIPS.values():
    _row.setdefault("min_facing", 0.2)  # (see tools/build_fighter.py for these keys)
    _row.setdefault("fill", "near")
