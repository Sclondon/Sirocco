class_name MarketGraph
extends Control
## The market panel's large line graph: price over game days, one axis (prices), the galaxy-wide line in the
## primary ink and up to three ports' lines, told apart by colour AND dash (solid, dashed, dotted). Recessive grid,
## 3-4 readable price ticks, day ticks under it (days before the run are 0 and below), a legend along the top in the
## text ink. Touch or drag: a crosshair on that day, a dot on each line and a box with the day and each line's price.
## After the dataviz skill's mark specs (2 px lines here ~4-6 UI units, dots >= 8 px with a surface ring).

const PAD_L := 104.0
const PAD_R := 24.0
const PAD_T := 64.0
const PAD_B := 56.0
const FS := 32

var series: Array = [] # [{"v": PackedFloat32Array, "col", "dash", "w", "name"}]
var first_day := 0
var span := 30
var hover := -1 # index into the series under the finger, or -1

var _i0 := 0
var _n := 0
var _lo := 0.0
var _hi := 1.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	gui_input.connect(_input_on_graph)


func show_series(s: Array, first: int, sp: int) -> void:
	series = s
	first_day = first
	span = sp
	queue_redraw()


func _plot() -> Rect2:
	return Rect2(PAD_L, PAD_T, size.x - PAD_L - PAD_R, size.y - PAD_T - PAD_B)


func _x(i: int) -> float:
	var r := _plot()
	return r.position.x + r.size.x * float(i - _i0) / float(maxi(1, _n - 1 - _i0))


func _y(v: float) -> float:
	var r := _plot()
	return r.end.y - r.size.y * (v - _lo) / maxf(_hi - _lo, 0.001)


## A tick step of 1, 2 or 5 x 10^k giving about `count` ticks over `range_`.
static func nice_step(range_: float, count: int) -> float:
	var raw := range_ / maxf(1.0, count)
	var mag := pow(10.0, floorf(log(maxf(raw, 0.0001)) / log(10.0)))
	for m in [1.0, 2.0, 5.0, 10.0]:
		if raw <= m * mag:
			return m * mag
	return 10.0 * mag


## A polyline solid (0), dashed (1) or dotted (2), so lines are told apart without colour.
static func pattern_line(c: CanvasItem, pts: PackedVector2Array, col: Color, w: float, dash: int) -> void:
	if pts.size() < 2:
		return
	if dash == 0:
		c.draw_polyline(pts, col, w, true)
		return
	var on := 22.0 if dash == 1 else 3.0
	var off := 12.0 if dash == 1 else 10.0
	var phase := 0.0 # distance along the current on/off cycle
	for k in pts.size() - 1:
		var a := pts[k]
		var b := pts[k + 1]
		var seg := a.distance_to(b)
		var t := 0.0
		while t < seg:
			var cyc := on + off
			var into := fmod(phase, cyc)
			if into < on:
				var run := minf(on - into, seg - t)
				var p0 := a.lerp(b, t / seg)
				var p1 := a.lerp(b, (t + run) / seg)
				if dash == 2:
					c.draw_circle(p0, w * 0.6, col)
				else:
					c.draw_line(p0, p1, col, w, true)
				t += run
				phase += run
			else:
				var gap := minf(cyc - into, seg - t)
				t += gap
				phase += gap


func _draw() -> void:
	if series.is_empty():
		return
	var font := Skins.font()
	var v0: PackedFloat32Array = series[0]["v"]
	_n = v0.size()
	if _n < 2:
		return
	_i0 = maxi(0, _n - span) if span > 0 else 0
	# the price range over what is shown, padded, on nice ticks
	_lo = INF
	_hi = -INF
	for s: Dictionary in series:
		var v: PackedFloat32Array = s["v"]
		for i in range(_i0, v.size()):
			_lo = minf(_lo, v[i])
			_hi = maxf(_hi, v[i])
	var pad := maxf((_hi - _lo) * 0.12, _hi * 0.03 + 1.0)
	_lo = maxf(0.0, _lo - pad)
	_hi += pad
	var step := nice_step(_hi - _lo, 3)
	_lo = floorf(_lo / step) * step
	_hi = ceilf(_hi / step) * step
	var r := _plot()
	# grid and price ticks
	var t := _lo
	while t <= _hi + step * 0.01:
		var y := _y(t)
		draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), MarketPanel.GRID, 2.0)
		draw_string(font, Vector2(0, y + FS * 0.35), str(roundi(t)), HORIZONTAL_ALIGNMENT_RIGHT, PAD_L - 14, FS, MarketPanel.INK2)
		t += step
	draw_line(Vector2(r.position.x, r.end.y), Vector2(r.end.x, r.end.y), MarketPanel.AXIS, 2.0)
	# day ticks
	var shown := _n - _i0
	var dstep := int(nice_step(shown, 4))
	var d0 := first_day + _i0
	var d := int(ceilf(float(d0) / dstep)) * dstep
	while d <= first_day + _n - 1:
		var x := _x(d - first_day)
		draw_line(Vector2(x, r.end.y), Vector2(x, r.end.y + 8), MarketPanel.AXIS, 2.0)
		draw_string(font, Vector2(x - 60, r.end.y + 8 + FS), str(d), HORIZONTAL_ALIGNMENT_CENTER, 120, FS, MarketPanel.INK2)
		d += dstep
	# the run's first day, if shown: a faint mark
	if 1 - first_day >= _i0:
		var x1 := _x(1 - first_day)
		draw_line(Vector2(x1, r.position.y), Vector2(x1, r.end.y), Color(1, 1, 1, 0.12), 2.0)
	# lines, the galaxy-wide one last so it sits on top
	for k in range(series.size() - 1, -1, -1):
		var s: Dictionary = series[k]
		var v: PackedFloat32Array = s["v"]
		var pts := PackedVector2Array()
		for i in range(_i0, v.size()):
			pts.append(Vector2(_x(i), _y(v[i])))
		pattern_line(self, pts, s["col"], float(s["w"]), int(s["dash"]))
	# legend along the top: a sample of each line and its name, in the text ink
	var lx := r.position.x
	for s: Dictionary in series:
		var name_: String = s["name"]
		var tw := font.get_string_size(name_, HORIZONTAL_ALIGNMENT_LEFT, -1, FS).x
		if lx + 48 + tw > size.x:
			break
		pattern_line(self, PackedVector2Array([Vector2(lx, 26), Vector2(lx + 40, 26)]), s["col"], float(s["w"]), int(s["dash"]))
		draw_string(font, Vector2(lx + 48, 26 + FS * 0.35), name_, HORIZONTAL_ALIGNMENT_LEFT, -1, FS, MarketPanel.INK)
		lx += 48 + tw + 28
	# the touched day
	if hover >= _i0 and hover < _n:
		var hx := _x(hover)
		draw_line(Vector2(hx, r.position.y), Vector2(hx, r.end.y), Color(1, 1, 1, 0.45), 2.0)
		var rows: Array = []
		for s: Dictionary in series:
			var v: PackedFloat32Array = s["v"]
			if hover < v.size():
				var p := Vector2(hx, _y(v[hover]))
				draw_circle(p, 9.0, MarketPanel.SURFACE)
				draw_circle(p, 6.0, s["col"])
				rows.append([s, roundi(v[hover])])
		var bw := 250.0
		var bh := 14.0 + (rows.size() + 1) * (FS + 6)
		var bx := hx + 18 if hx + 18 + bw < size.x else hx - 18 - bw
		var box := Rect2(bx, r.position.y + 4, bw, bh)
		draw_rect(box, Color(0.04, 0.04, 0.05, 1.0))
		draw_rect(box, Color(1, 1, 1, 0.15), false, 2.0)
		var ty := box.position.y + 8 + FS * 0.8
		draw_string(font, Vector2(bx + 12, ty), "Day %d" % (first_day + hover), HORIZONTAL_ALIGNMENT_LEFT, -1, FS, MarketPanel.INK2)
		for row: Array in rows:
			ty += FS + 6
			var s: Dictionary = row[0]
			pattern_line(self, PackedVector2Array([Vector2(bx + 12, ty - FS * 0.3), Vector2(bx + 52, ty - FS * 0.3)]), s["col"], 4.0, int(s["dash"]))
			draw_string(font, Vector2(bx + 60, ty), str(row[1]), HORIZONTAL_ALIGNMENT_RIGHT, bw - 72, FS, MarketPanel.INK)


func _input_on_graph(e: InputEvent) -> void:
	var at := Vector2.INF
	if e is InputEventScreenTouch and (e as InputEventScreenTouch).pressed:
		at = (e as InputEventScreenTouch).position
	elif e is InputEventScreenDrag:
		at = (e as InputEventScreenDrag).position
	# the mouse (and touch emulated as mouse): setting the same day twice does no harm
	elif e is InputEventMouseButton and (e as InputEventMouseButton).pressed:
		at = (e as InputEventMouseButton).position
	elif e is InputEventMouseMotion and (e as InputEventMouseMotion).button_mask != 0:
		at = (e as InputEventMouseMotion).position
	if at == Vector2.INF or _n < 2:
		return
	var r := _plot()
	var f := clampf((at.x - r.position.x) / maxf(r.size.x, 1.0), 0.0, 1.0)
	hover = _i0 + roundi(f * (_n - 1 - _i0))
	queue_redraw()
	accept_event()
