"""A concept picture's views made ready to be projected onto its generated model as the hologram's shading (the
coordinator, 2026-12-23: "Shading for the hologram from the PICTURE (projected front/side/back onto the mesh,
highlights flattened), not the washed-out paint"). For each view (front, left, back; right is the left mirrored, or the
view's own picture where there is one and --own-right is given):
- brightness only (the hologram is one colour);
- ground left round the cut-out (pale, joined to its edge) and the drawn outline round the figure taken out: the
  figure's edge eroded by EDGE px and the rim filled from inside, so no dark silhouette line lands on a surface seen
  edge on;
- painted highlights flattened: what stands above the local mean (a wide blur) is kept at HIGH of its height, what
  lies below it (engraving, seams, grooves) is kept whole and made LINE times deeper where it is thin, so lines stay
  and gloss goes;
- spread to the full range (2nd to 98th percentile of the figure), so pale mask against dark cap reads, over FLOOR;
- --tone h0,h1,smin,to: what is of that hue (degrees; 330,15 runs through red) and at least that saturated (a cloth) is shifted so its middle
  brightness is `to`: a head's jacket and its body's coat, drawn on two sheets, come out alike, and dark cloth readable;
- --gain n: the whole part's brightness times n (a robe painted alone comes out paler than beside its hood);
- --line n: LINE for this picture (one drawn with heavy outlines wants less);
- --glow h0,h1,smin,vmin,n[,top,foot]: what (between those shares of the picture's height) is of that hue, saturation and value in its n biggest pieces (an eye line, a visor,
  furnace slots) glows. The result's brightness is 0..GREY; full white marks glow (shaders/bust_holo.gdshader).

Run with the generator's Python (numpy, scipy, PIL):
  ai3d/hunyuanpaint/.venv/Scripts/python.exe -I tools/clean_views.py <views dir> <out dir> [options]
Each speaker's line is in tools/fit_gen_head.py, beside its PARTS row.
"""
import os
import sys

import numpy as np
from PIL import Image, ImageOps
from scipy import ndimage

EDGE = 6       # px eroded off the figure's edge (the drawn outline is 2-4 px)
BLUR = 40      # px: the local mean the highlights are measured against (a painted gloss is broad)
HIGH = 0.3     # share of a highlight's height kept
LINE = 1.6     # thin dark lines this much deeper than drawn (a phone shows them a pixel wide)
FLOOR = 0.12   # the darkest surface
GREY = 0.9     # the palest surface; 1.0 is glow
PALE = 175     # ground: at least this bright in every channel, joined to the outside


def opt(name):
	return [[float(x) for x in a.split("=", 1)[1].split(",")] for a in sys.argv[3:] if a.startswith(name + "=")]


def of_hue(a, h0, h1, smin):
	mx, mn = a[..., :3].max(axis=2), a[..., :3].min(axis=2)
	d = np.maximum(mx - mn, 1e-6)
	r, g, b = a[..., 0], a[..., 1], a[..., 2]
	h = np.where(mx == r, ((g - b) / d) % 6, np.where(mx == g, (b - r) / d + 2, (r - g) / d + 4)) * 60
	return ((h >= h0) & (h <= h1) if h0 <= h1 else (h >= h0) | (h <= h1)) & ((mx - mn) / np.maximum(mx, 1e-6) >= smin), mx


src, out = sys.argv[1], sys.argv[2]
line = opt("--line")[0][0] if opt("--line") else LINE
views = ("front", "left", "back") + (("right",) if "--own-right" in sys.argv else ())
os.makedirs(out, exist_ok=True)
for view in views:
	im = Image.open(os.path.join(src, view + ".png")).convert("RGBA")
	a = np.asarray(im).astype(np.float32) / 255.0
	lum = a[..., 0] * 0.3 + a[..., 1] * 0.59 + a[..., 2] * 0.11
	fg = a[..., 3] > 0.5
	holes = ndimage.binary_fill_holes(fg) & ~fg  # (a gloss the cut-out took for ground: pale again)
	lum = np.where(ndimage.binary_dilation(holes, iterations=2), 0.9, lum)
	fg |= holes
	lab, _ = ndimage.label(np.pad(~fg | (a[..., :3].min(axis=2) > PALE / 255.0), 1, constant_values=True))
	fg &= (lab != lab[0, 0])[1:-1, 1:-1] | holes
	fg = ndimage.binary_opening(fg, iterations=2)
	inside = ndimage.binary_erosion(fg, iterations=EDGE)
	glow = np.zeros_like(fg)
	for h0, h1, smin, vmin, n, *rows in opt("--glow"):
		m, v = of_hue(a, h0, h1, smin)
		if rows:
			m[:int(rows[0] * im.height)] = m[int(rows[1] * im.height):] = False
		m = ndimage.binary_fill_holes(ndimage.binary_closing(ndimage.binary_opening(m & (v > vmin) & inside, iterations=1), iterations=3))
		lb, k = ndimage.label(m)
		if k:
			size = ndimage.sum(m, lb, range(1, k + 1))
			glow |= np.isin(lb, np.argsort(size)[::-1][:int(n)] + 1) & np.isin(lb, np.where(size > 60)[0] + 1)
	# everything outside the eroded figure from its nearest inside pixel
	_, (iy, ix) = ndimage.distance_transform_edt(~inside, return_indices=True)
	lum = lum[iy, ix]
	base = lum.copy()
	if glow.any():  # (the light is not a surface's brightness: filled from round it)
		_, (gy, gx) = ndimage.distance_transform_edt(ndimage.binary_dilation(glow, iterations=8), return_indices=True)
		base = lum[gy, gx]
	mean = ndimage.gaussian_filter(base, BLUR)
	d = np.where(glow, 0.0, lum - mean)
	lum = mean + np.where(d > 0, d * HIGH, d)
	near = ndimage.median_filter(lum, 21)
	lum += np.minimum(lum - near, 0.0) * (line - 1.0)
	lo, hi = np.percentile(lum[inside], (2, 98))
	lum = FLOOR + (1.0 - FLOOR) * np.clip((lum - lo) / max(hi - lo, 1e-3), 0.0, 1.0)
	for h0, h1, smin, to in opt("--tone"):
		m, _ = of_hue(a, h0, h1, smin)
		m = ndimage.binary_opening(m & inside & ~glow, iterations=2)
		if m.sum() < 200:
			continue
		mid = float(np.median(lum[m]))
		m = ndimage.binary_opening(ndimage.binary_closing(np.pad(m, 20), iterations=14)[20:-20, 20:-20] | m, iterations=3)
		w = ndimage.gaussian_filter(m[iy, ix].astype(np.float32), 2.0)
		lum = np.clip(lum + (to - mid) * w * np.clip(lum / max(mid, 0.05), 0.35, 1.0), 0.0, 1.0)  # (its lines stay dark)
		print("TONE", view, "middle", round(mid, 2), "->", to)
	lum = lum * GREY * (opt("--gain")[0][0] if opt("--gain") else 1.0)
	lum = np.maximum(lum, ndimage.gaussian_filter(glow[iy, ix].astype(np.float32), 0.7))
	g = Image.fromarray((np.dstack([lum, lum, lum, fg.astype(np.float32)]) * 255).astype(np.uint8), "RGBA").convert("LA")
	g.save(os.path.join(out, view + ".png"))
	if view == "left" and "--own-right" not in sys.argv:
		ImageOps.mirror(g).save(os.path.join(out, "right.png"))
	print("CLEAN", view, im.size, "range", round(float(lo), 3), round(float(hi), 3), "glow px", int(glow.sum()))
