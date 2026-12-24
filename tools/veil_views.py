# The Veil sheet's upright views turned to lie nose left, as the ship flies (for tools/ship_compare.py):
#   python tools/veil_views.py art/ship/fleet/bene_gesserit/views <out dir>     then ship_compare.py <out dir> <look dir> 0.8 top,left,bottom
import sys
from PIL import Image
V,O=sys.argv[1:3]
import os
os.makedirs(O,exist_ok=True)
Image.open(V+"/front.png").transpose(Image.ROTATE_90).save(O+"/top.png")
Image.open(V+"/left.png").transpose(Image.ROTATE_90).transpose(Image.FLIP_TOP_BOTTOM).save(O+"/left.png")
Image.open(V+"/back.png").transpose(Image.ROTATE_90).save(O+"/bottom.png")
