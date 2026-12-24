"""A speaker's head picture (front, left side, back in a row on pale grey: art/concept/characters/heads/<who>_head.png)
cut into one cut-out per view for the picture-to-3D generator and tools/clean_views.py: whatever pale is joined to the
picture's edge is ground (glow halos too), stopped by the drawing's dark outline; the right view is the left mirrored.

ai3d/hunyuanpaint/.venv/Scripts/python.exe -I tools/cut_head_sheet.py <sheet.png> <out dir> [pale level, 150]
"""
import os
import sys

import numpy as np
from PIL import Image, ImageOps
from scipy import ndimage

src, out = sys.argv[1], sys.argv[2]
PALE = int(sys.argv[3]) if len(sys.argv) > 3 else 150
PAD = 24
os.makedirs(out, exist_ok=True)
rgb = np.asarray(Image.open(src).convert("RGB"))
lab, n = ndimage.label(rgb.min(axis=2) > PALE)
ground = lab == lab[2, 2]
bg = np.median(rgb[ground], axis=0)
for k, sl in enumerate(ndimage.find_objects(lab), start=1):  # (ground seen through a gap: flat, and the ground's own colour)
	m = lab[sl] == k
	if k != lab[2, 2] and m.sum() > 150:
		px = rgb[sl][m].astype(np.float32)
		if np.abs(np.median(px, axis=0) - bg).max() < 14 and px.std(axis=0).max() < 16:
			ground[sl] |= m
			print("GAP", m.sum())
fg = ndimage.binary_opening(~ground, iterations=2)
lab, n = ndimage.label(fg)
sizes = ndimage.sum(fg, lab, range(1, n + 1))
boxes = ndimage.find_objects(lab)
top = sorted(np.argsort(sizes)[::-1][:3] + 1, key=lambda k: boxes[k - 1][1].start)
for name, k in zip(("front", "left", "back"), top):
	ys, xs = boxes[k - 1]
	m = lab[ys, xs] == k
	soft = np.clip(ndimage.gaussian_filter(m.astype(np.float32), 1.0) * 2 - 0.6, 0, 1)
	h, w = m.shape
	o = np.zeros((h + 2 * PAD, w + 2 * PAD, 4), np.uint8)
	o[..., :3] = 255
	o[PAD:PAD + h, PAD:PAD + w, :3] = rgb[ys, xs]
	o[PAD:PAD + h, PAD:PAD + w, 3] = (soft * 255).astype(np.uint8)
	im = Image.fromarray(o)
	im.save(os.path.join(out, name + ".png"))
	if name == "left":
		ImageOps.mirror(im).save(os.path.join(out, "right.png"))
	print("CUT", name, im.size)
