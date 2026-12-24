"""The keeper's head picture cut into views without his frame, copper ring and lens (they are modelled by hand,
tools/build_busts.py keeper): the figure's outline traced by hand on the sheet (its frame and ring touch it, so no
colour cut finds it), the thin ring filled down each column from the skin or cloth just over and under it, the eye
behind the lens taken from the bare one mirrored, the frame's foot across his back filled like the ring. What little
smears lies behind the hand-made ring and lens again.

ai3d/hunyuanpaint/.venv/Scripts/python.exe -I tools/cut_keeper_head.py art/concept/characters/heads/keeper_head.png <out dir>
"""
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageOps
from scipy import ndimage

src, out = sys.argv[1], sys.argv[2]
os.makedirs(out, exist_ok=True)
sheet = np.asarray(Image.open(src).convert("RGB")).astype(np.float32)
H, W = sheet.shape[:2]
PAD = 24
OUTLINE = {
	"front": [(525, 407), (480, 413), (435, 432), (400, 455), (370, 490), (350, 530), (340, 580), (332, 630), (322, 700),
		(318, 780), (314, 850), (303, 920), (301, 950), (312, 975), (340, 1000), (378, 1028), (392, 1034), (385, 1046), (330, 1078),
		(240, 1113), (170, 1145), (130, 1170), (110, 1195), (90, 1240), (70, 1290), (52, 1352), (998, 1352), (980, 1290),
		(955, 1230), (930, 1180), (905, 1155), (850, 1130), (780, 1102), (700, 1065), (668, 1044), (664, 1032), (700, 1010),
		(735, 975), (752, 945), (748, 900), (740, 850), (735, 800), (733, 740), (728, 690), (720, 630), (708, 575), (695, 530),
		(680, 495), (655, 462), (620, 435), (580, 415)],
	"left": [(1130, 458), (1175, 442), (1230, 425), (1280, 417), (1325, 417), (1365, 430), (1410, 450), (1445, 475),
		(1470, 520), (1485, 560), (1497, 600), (1500, 650), (1499, 690), (1493, 745), (1497, 790), (1508, 850), (1523, 900),
		(1520, 912), (1500, 922), (1448, 942), (1455, 975), (1465, 1015), (1475, 1022), (1500, 1060), (1525, 1095),
		(1522, 1122), (1545, 1160), (1575, 1210), (1600, 1265), (1615, 1310), (1624, 1352), (1116, 1352), (1135, 1300),
		(1155, 1250), (1178, 1205), (1190, 1170), (1205, 1158), (1203, 1120), (1194, 1075), (1215, 1055), (1212, 1040),
		(1200, 1025), (1198, 1010), (1152, 1030), (1147, 1010), (1148, 980), (1110, 985), (1085, 972), (1075, 950), (1083, 915),
		(1073, 888), (1078, 880), (1068, 850), (1064, 832), (1040, 832), (1022, 820), (1022, 800), (1035, 765), (1042, 742),
		(1056, 712), (1058, 690), (1054, 665), (1055, 645), (1065, 620), (1070, 590), (1078, 555), (1092, 530), (1092, 515),
		(1120, 487), (1125, 470)],
	"back": [(2195, 412), (2150, 418), (2100, 442), (2055, 475), (2030, 510), (2015, 550), (2005, 610), (1995, 690),
		(1990, 760), (1988, 830), (1977, 900), (1971, 950), (1980, 975), (2010, 1000), (2040, 1015), (2049, 1005), (2050, 948),
		(2086, 940), (2090, 970), (2070, 975), (2062, 1010), (2048, 1040), (2000, 1065), (1950, 1090), (1900, 1113),
		(1850, 1135), (1800, 1165), (1785, 1190), (1765, 1240), (1745, 1290), (1724, 1352), (2668, 1352), (2650, 1300),
		(2630, 1240), (2605, 1185), (2590, 1165), (2545, 1138), (2480, 1110), (2430, 1090), (2390, 1068), (2345, 1042),
		(2328, 1005), (2320, 975), (2305, 968), (2307, 940), (2340, 948), (2340, 1010), (2348, 1017), (2380, 1000), (2408, 975),
		(2418, 950), (2415, 900), (2405, 830), (2402, 750), (2398, 690), (2388, 610), (2375, 550), (2355, 505), (2325, 470),
		(2280, 435), (2240, 418)],
}
RING = {  # the ring's middle line across the figure
	"front": [(300, 688), (340, 698), (400, 706), (450, 709), (500, 711), (550, 711), (660, 706), (700, 701), (745, 692)],
	"left": [(1070, 712), (1100, 711), (1150, 709), (1200, 705), (1250, 700), (1300, 694), (1350, 687), (1400, 678), (1450, 669), (1505, 658)],
	"back": [(1980, 696), (2000, 700), (2050, 706), (2100, 709), (2195, 711), (2300, 708), (2350, 704), (2410, 696)],
}
HALF = 19  # px from its middle to past its dark edge
MIDDLE = 527  # the face's middle column, front


def poly(pts):
	m = Image.new("L", (W, H))
	ImageDraw.Draw(m).polygon(pts, fill=255)
	return np.asarray(m) > 0


def fill_columns(img, hole, body):
	"""Each column's run of hole filled between the picture just over and just under it."""
	for x in np.where(hole.any(axis=0))[0]:
		col = hole[:, x]
		lab, n = ndimage.label(col)
		for sl, in ndimage.find_objects(lab):
			a, b = sl.start, sl.stop
			up = [y for y in range(a - 5, a) if body[y, x] and not col[y]]
			dn = [y for y in range(b, b + 5) if body[y, x] and not col[y]]
			if not up and not dn:
				continue
			u = img[up, x].mean(axis=0) if up else img[dn, x].mean(axis=0)
			d = img[dn, x].mean(axis=0) if dn else u
			t = np.linspace(0, 1, b - a)[:, None]
			img[a:b, x] = u * (1 - t) + d * t


for view in ("front", "left", "back"):
	img = sheet.copy()
	body = poly(OUTLINE[view])
	xs = np.arange(W)
	mid = np.interp(xs, *zip(*RING[view]))
	yy = np.arange(H)[:, None]
	ring = (np.abs(yy - mid[None]) < HALF) & (xs[None] >= RING[view][0][0]) & (xs[None] <= RING[view][-1][0]) & body
	if view == "front":
		lens = np.hypot(xs[None] - 605, yy - 705) < 70
		fill_columns(img, ring & ~lens, body & ~lens)
		eye = Image.fromarray(np.clip(img, 0, 255).astype(np.uint8))  # (the bare eye's lower half, under the ring)
		d = ImageDraw.Draw(eye)
		d.ellipse((428, 688, 482, 712), fill=(150, 122, 108), outline=(62, 36, 28), width=2)
		d.ellipse((445, 688, 463, 706), fill=(24, 18, 16))
		eye = ndimage.gaussian_filter(np.asarray(eye).astype(np.float32), (1.0, 1.0, 0))
		at = (ring & (xs[None] > 420) & (xs[None] < 490))[..., None]
		img = np.where(at, eye, img)
		soft = np.clip((74 - np.hypot(xs[None] - 605, yy - 705)) / 6, 0, 1)[..., None]
		m = np.clip(2 * MIDDLE - xs, 0, W - 1)
		img = img * (1 - soft) + img[:, m] * 0.93 * soft  # (that side of his face lies a little darker)
		for flap in ([(388, 958), (420, 948), (420, 960), (402, 976), (397, 1026), (391, 1010)], [(664, 958), (632, 948), (632, 960), (652, 976), (658, 1026), (664, 1010)]):
			img[poly(flap)] = (34, 36, 40)  # (the frame seen between hood and collar: the hood's dark inside)
	elif view == "left":
		lens = poly([(1030, 645), (1086, 645), (1086, 775), (1045, 775), (1030, 745)]) & body
		fill_columns(img, ring & ~lens, body & ~lens)
		ok = body & ~lens & ~(ndimage.binary_dilation(~body, iterations=6))
		for y in np.where(lens.any(axis=1))[0]:  # (brow and nose bridge from the skin beside the lens)
			x = np.where(lens[y])[0]
			img[y, x] = img[y, 1088:1096].mean(axis=0)
		img = np.where(lens[..., None], ndimage.gaussian_filter(img, (5, 2, 0)), img)
		edge = body & ~ndimage.binary_erosion(body, iterations=5) & ndimage.binary_dilation(lens, iterations=3)
		img[edge & (xs[None] < 1075)] = (74, 44, 36)
	else:
		fill_columns(img, ring, body)
		beige = body & (img[..., 0] > img[..., 2] + 10) & (img.max(axis=2) > 95) & (yy > 1040)
		lab, n = ndimage.label(ndimage.binary_closing(beige, iterations=4))
		size = ndimage.sum(beige, lab, range(1, n + 1))
		foot = ndimage.binary_dilation(ndimage.binary_fill_holes(lab == np.argmax(size) + 1), iterations=12) & body
		fill_columns(img, foot, body)
		img = np.where(foot[..., None], ndimage.gaussian_filter(img, (2, 6, 0)), img)
	y0, y1 = np.where(body.any(axis=1))[0][[0, -1]]
	x0, x1 = np.where(body.any(axis=0))[0][[0, -1]]
	soft = np.clip(ndimage.gaussian_filter(body.astype(np.float32), 1.2) * 2 - 0.6, 0, 1)
	o = np.full((y1 - y0 + 1 + 2 * PAD, x1 - x0 + 1 + 2 * PAD, 4), 255, np.uint8)
	o[..., 3] = 0
	o[PAD:-PAD, PAD:-PAD, :3] = np.clip(img[y0:y1 + 1, x0:x1 + 1], 0, 255)
	o[PAD:-PAD, PAD:-PAD, 3] = soft[y0:y1 + 1, x0:x1 + 1] * 255
	im = Image.fromarray(o)
	im.save(os.path.join(out, view + ".png"))
	if view == "left":
		ImageOps.mirror(im).save(os.path.join(out, "right.png"))
	print("CUT", view, im.size, "from", x0 - PAD, y0 - PAD)
