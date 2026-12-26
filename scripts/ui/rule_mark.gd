class_name RuleMark
extends Control
## A port's rule (Cards.RULES, RunState.port_rules; the user's E, 2026-12-26: "some ports twist the deal") as a small
## bronze-edged plaque: its symbol and what the rest pays. On the trade page by the planet's name (a tap says it in
## words), on the chart's card and at the head of the lore page. Looks Claude's.

const INK := Color(1.0, 0.88, 0.62)
const EDGE := Color(0.95, 0.72, 0.36)
const BAR := Color(1.0, 0.42, 0.34)

var rule := "":
	set(v):
		if v != rule:
			rule = v
			queue_redraw()
var spent := false: # (the one-card rule: its card is sold, none again till a fresh table)
	set(v):
		if v != spent:
			spent = v
			queue_redraw()


func _init() -> void:
	custom_minimum_size = Vector2(96, 96)


func _draw() -> void:
	RuleMark.draw(self, rule, Rect2(Vector2.ZERO, size), 0.4 if spent else 1.0)


## The plaque in r: an eight-sided plate, the symbol over the multiplier.
static func draw(ci: CanvasItem, id: String, r: Rect2, a := 1.0) -> void:
	if not Cards.RULES.has(id):
		return
	var s := minf(r.size.x, r.size.y)
	var o := r.get_center() - Vector2(s, s) * 0.5
	var q := s * 0.22
	var pts := PackedVector2Array([o + Vector2(q, 0), o + Vector2(s - q, 0), o + Vector2(s, q), o + Vector2(s, s - q),
		o + Vector2(s - q, s), o + Vector2(q, s), o + Vector2(0, s - q), o + Vector2(0, q)])
	ci.draw_colored_polygon(pts, Color(0.06, 0.045, 0.06, 0.92 * a))
	pts.append(pts[0])
	ci.draw_polyline(pts, Color(EDGE, a), maxf(2.0, s * 0.035), true)
	var ink := Color(INK, a)
	var w := maxf(2.0, s * 0.03)
	var c := o + Vector2(s * 0.5, s * 0.34)
	var h := s * 0.36
	var card := func(at: Vector2, k: float, full: bool) -> void:
		var z := Vector2(h * 0.62, h) * k
		var b := Rect2(at - z * 0.5, z)
		ci.draw_rect(b, Color(0.03, 0.03, 0.05, a))
		if full:
			ci.draw_rect(b, Color(INK, 0.85 * a))
		else:
			ci.draw_rect(b, ink, false, w)
	match id:
		"no_pairs": # two alike, struck out
			card.call(c + Vector2(-h * 0.24, -h * 0.06), 0.9, false)
			card.call(c + Vector2(h * 0.24, h * 0.06), 0.9, false)
			ci.draw_line(c + Vector2(-h * 0.62, h * 0.5), c + Vector2(h * 0.62, -h * 0.5), Color(BAR, a), w * 1.8, true)
		"one": # one card
			card.call(c, 1.0, true)
		"own": # yours, a wall, the planet's beyond it
			card.call(c + Vector2(-h * 0.42, 0), 0.85, true)
			ci.draw_line(c + Vector2(0, -h * 0.55), c + Vector2(0, h * 0.55), Color(BAR, a), w * 1.8, true)
			card.call(c + Vector2(h * 0.42, 0), 0.85, false)
		"low": # small cards standing over the tall
			card.call(c + Vector2(-h * 0.5, h * 0.18), 0.64, true)
			card.call(c + Vector2(-h * 0.02, h * 0.18), 0.64, true)
			card.call(c + Vector2(h * 0.52, 0), 1.0, false)
		"five": # five in a row
			for k in 5:
				var z := Vector2(h * 0.24, h * 0.9)
				ci.draw_rect(Rect2(c + Vector2((k - 2) * h * 0.32, 0) - z * 0.5, z), Color(INK, 0.85 * a))
	var f := Fonts.text()
	var t := String(Cards.RULES[id].short)
	var fs := maxi(12, int(s * 0.34))
	var tw := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	ci.draw_string(f, o + Vector2((s - tw) * 0.5, s * 0.88), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1.0, 0.95, 0.82, a))
