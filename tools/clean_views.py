"""A concept picture's views made ready to be projected onto its generated model as the hologram's shading (the
coordinator, 2026-12-23: "Shading for the hologram from the PICTURE (projected front/side/back onto the mesh,
highlights flattened), not the washed-out paint"). For each view (front, left, back; right is the left mirrored):
- brightness only (the hologram is one colour);
- the drawn outline round the figure taken out: the figure's edge eroded by EDGE px and the rim filled from inside,
  so no dark silhouette line lands on a surface seen edge on;
- painted highlights flattened: what stands above the local mean (a wide blur) is kept at HIGH of its height, what
  lies below it (engraving, seams, grooves) is kept whole, so lines stay and gloss goes;
- spread to the full range (2nd to 98th percentile of the figure), so pale mask against dark cap reads.

Run with the generator's Python (numpy, scipy, PIL):
  ai3d/hunyuanpaint/.venv/Scripts/python.exe -I tools/clean_views.py <views dir> <out dir>
"""
import os
import sys

import numpy as np
from PIL import Image, ImageOps
from scipy import ndimage

EDGE = 6       # px eroded off the figure's edge (the drawn outline is 2-4 px)
BLUR = 40      # px: the local mean the highlights are measured against (a painted gloss is broad)
HIGH = 0.3     # share of a highlight's height kept

src, out = sys.argv[1], sys.argv[2]
os.makedirs(out, exist_ok=True)
for view in ("front", "left", "back"):
	im = Image.open(os.path.join(src, view + ".png")).convert("RGBA")
	a = np.asarray(im).astype(np.float32) / 255.0
	lum = a[..., 0] * 0.3 + a[..., 1] * 0.59 + a[..., 2] * 0.11
	inside = ndimage.binary_erosion(a[..., 3] > 0.5, iterations=EDGE)
	# fill everything outside the eroded figure from its nearest inside pixel
	_, (iy, ix) = ndimage.distance_transform_edt(~inside, return_indices=True)
	lum = lum[iy, ix]
	mean = ndimage.gaussian_filter(lum, BLUR)
	d = lum - mean
	lum = mean + np.where(d > 0, d * HIGH, d)
	lo, hi = np.percentile(lum[inside], (2, 98))
	lum = np.clip((lum - lo) / max(hi - lo, 1e-3), 0.0, 1.0)
	alpha = (a[..., 3] > 0.5).astype(np.float32)
	g = Image.fromarray((np.dstack([lum, lum, lum, alpha]) * 255).astype(np.uint8), "RGBA")
	g.save(os.path.join(out, view + ".png"))
	if view == "left":
		ImageOps.mirror(g).save(os.path.join(out, "right.png"))
	print("CLEAN", view, im.size, "range", round(float(lo), 3), round(float(hi), 3))
