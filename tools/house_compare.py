# A house ship (tools/ship_sweep.py's look: m_sheet.png, from the sheet's viewpoint) beside its painted sheet, 1344 px each:
#   python tools/house_compare.py <sheet.png> <look dir>       writes <look dir>/compare.png (needs Pillow)
import os, sys
from PIL import Image
a = Image.open(sys.argv[1]).convert("RGB").resize((1344, 756), Image.LANCZOS)
b = Image.open(os.path.join(sys.argv[2], "m_sheet.png")).convert("RGBA").resize((1344, 756), Image.LANCZOS)
o = Image.new("RGB", (1344, 1518), (152, 143, 128))
o.paste(a, (0, 0))
o.paste(b, (0, 762), b)
o.save(os.path.join(sys.argv[2], "compare.png"))
