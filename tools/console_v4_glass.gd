extends Node2D
## A stand-in for the round radar glass of console v4, for tools/console_v4_look.gd only: how ConsoleScreen's round
## layout could look (amber rings and sweep with blips, or a hail with the caller's portrait), drawn into a square
## SubViewport the glass shows. Not the game's screen: ConsoleScreen gets its round layout at hook-up.

const SIZE := 512
const AMBER := Color(1.0, 0.68, 0.25)
const DIM := Color(1.0, 0.6, 0.2, 0.35)

var mode := "scan" # or "hail"
var sweep := 0.9 # radians


func _draw() -> void:
	var c := Vector2(SIZE, SIZE) * 0.5
	var r := SIZE * 0.5
	draw_circle(c, r, Color(0.02, 0.018, 0.012))
	draw_circle(c, r * 0.97, Color(0.05, 0.035, 0.02))
	if mode == "scan":
		for k in [0.3, 0.55, 0.8]:
			draw_arc(c, r * k, 0.0, TAU, 96, DIM, 2.0, true)
		draw_line(c - Vector2(r * 0.86, 0), c + Vector2(r * 0.86, 0), DIM, 1.5, true)
		draw_line(c - Vector2(0, r * 0.86), c + Vector2(0, r * 0.86), DIM, 1.5, true)
		# the sweep: a fading wedge behind the bright line
		for i in 28:
			var a0 := sweep - 0.04 * (i + 1)
			var a1 := sweep - 0.04 * i
			var pts := PackedVector2Array([c, c + Vector2.from_angle(a0) * r * 0.86, c + Vector2.from_angle(a1) * r * 0.86])
			draw_colored_polygon(pts, Color(AMBER, 0.22 * (1.0 - i / 28.0)))
		draw_line(c, c + Vector2.from_angle(sweep) * r * 0.86, AMBER, 3.0, true)
		for b in [[Vector2(0.3, -0.42), Color(1, 0.3, 0.2)], [Vector2(-0.5, 0.2), AMBER], [Vector2(0.55, 0.35), AMBER],
				[Vector2(-0.15, -0.6), Color(0.4, 1.0, 0.9)]]:
			draw_circle(c + (b[0] as Vector2) * r, 9.0, b[1])
		# the ship, heading up
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, -16), c + Vector2(11, 12), c + Vector2(-11, 12)]), AMBER)
		# the course: an arrow on the rim
		var a := -2.2
		var tip := c + Vector2.from_angle(a) * r * 0.93
		draw_colored_polygon(PackedVector2Array([tip, tip - Vector2.from_angle(a + 0.35) * 30, tip - Vector2.from_angle(a - 0.35) * 30]),
				Color(0.4, 1.0, 0.9))
	else:
		# a hail: the caller's hooded bust in amber, rings of the signal round it
		for k in [0.62, 0.78, 0.92]:
			draw_arc(c, r * k, 0.0, TAU, 96, Color(AMBER, 0.25 - k * 0.15), 3.0, true)
		var col := AMBER
		var head := c + Vector2(0, -40)
		draw_colored_polygon(PackedVector2Array([head + Vector2(-78, -40), head + Vector2(0, -120), head + Vector2(78, -40),
				head + Vector2(70, 60), head + Vector2(-70, 60)]), Color(col, 0.85))
		draw_circle(head + Vector2(0, 0), 46.0, Color(0.05, 0.035, 0.02))
		draw_circle(head + Vector2(-17, -4), 7.0, col)
		draw_circle(head + Vector2(17, -4), 7.0, col)
		draw_colored_polygon(PackedVector2Array([c + Vector2(-150, 170), c + Vector2(-90, 40), c + Vector2(90, 40),
				c + Vector2(150, 170)]), Color(col, 0.7))
		draw_line(c + Vector2(-120, 196), c + Vector2(120, 196), Color(col, 0.6), 3.0)
