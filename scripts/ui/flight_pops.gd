class_name FlightPops
extends Control
## The flight's two context buttons (the user, 2026-12-23: "The land button should be context only button that pops
## up above the radar ... And the leave button should pop up over the joystick"): drawn over the console by Console,
## which places them each frame and hands them its touches first. Not part of the console's model (a new console is
## being designed), so they keep their own look: the panel kit's main teal plate for land, a bronze one for leave.
##
## RETIRED 2026-12-23, kept, never asked for (Console passes false for both): the user, "Your radar screen should just
## turn into the dock button on screen", then "The leave button then instead should pop up above the radar, and not
## just a disembodied button but like a digetic panel pops up out of rhe controls" (Console._step_dock, the desk's plate).
## - Land, centred over the radar screen, only while you can land or dock (Console._can_dock), the same symbol over a
##   world's port and at a station. It pulses once when it comes up.
## - Leave, over the stick, only in orbit (Main.can_leave).
## Each springs in (a little overshoot) and shrinks out; while out it takes no touches. Symbols: FlightGlyphs.

const SIZE := 132.0 # layout units across, land (thumb-sized: ~72 px on a 390-wide phone)
const SIZE_LEAVE := 116.0
const GAP := 14.0 # layout units between a button and the housing under it
const IN_TIME := 0.28
const OUT_TIME := 0.14

var land := {"t": 0.0, "on": false, "rect": Rect2(), "kind": FlightGlyphs.LAND, "pulse": -1.0,
	"pressed": 0.0, "main": true}
var leave := {"t": 0.0, "on": false, "rect": Rect2(), "kind": FlightGlyphs.LEAVE, "pulse": -1.0,
	"pressed": 0.0, "main": false}
var _theme: Theme


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_theme = Skins.theme("desert")


## Each frame: whether each is wanted and where it stands (its centre bottom, pixels), and the pixels of a unit.
func step(delta: float, land_on: bool, land_at: Vector2, leave_on: bool,
		leave_at: Vector2, unit: float) -> void:
	if land_on and float(land["t"]) <= 0.0:
		land["pulse"] = 0.0 # (comes up from nothing: one pulse)
	_ease(land, land_on, delta)
	_ease(leave, leave_on, delta)
	var s := SIZE * unit
	land["rect"] = Rect2(land_at.x - s * 0.5, land_at.y - GAP * unit - s, s, s)
	var s2 := SIZE_LEAVE * unit
	leave["rect"] = Rect2(leave_at.x - s2 * 0.5, leave_at.y - GAP * unit - s2, s2, s2)
	if land["pulse"] >= 0.0:
		land["pulse"] += delta
		if land["pulse"] > 0.9:
			land["pulse"] = -1.0
	for b in [land, leave]:
		b["pressed"] = move_toward(b["pressed"], 0.0, delta * 5.0)
	queue_redraw()


func _ease(b: Dictionary, on: bool, delta: float) -> void:
	b["on"] = on
	b["t"] = move_toward(b["t"], 1.0 if on else 0.0, delta / (IN_TIME if on else OUT_TIME))


## Which button (if any) a finger at this place hits: "land", "leave" or "".
func hit(at: Vector2) -> String:
	for n in ["land", "leave"]:
		var b: Dictionary = land if n == "land" else leave
		if b["on"] and b["t"] > 0.5 and (b["rect"] as Rect2).grow((b["rect"] as Rect2).size.x * 0.1).has_point(at):
			b["pressed"] = 1.0
			return n
	return ""


## How far up the screen the shown buttons reach (pixels; INF when none is up), so the chase camera keeps the ship clear.
func top() -> float:
	var y := INF
	for b in [land, leave]:
		if b["t"] > 0.0:
			var r: Rect2 = b["rect"]
			y = minf(y, r.end.y - r.size.y * _grow(b["t"]))
	return y


# The spring: out of nothing, a little past full size, back to it (easeOutBack); going, plain shrink.
func _grow(t: float) -> float:
	var c := 1.7
	var u := t - 1.0
	return 1.0 + (c + 1.0) * u * u * u + c * u * u


func _draw() -> void:
	for b in [land, leave]:
		var t: float = b["t"]
		if t <= 0.0:
			continue
		var r: Rect2 = b["rect"]
		var k := _grow(t) if b["on"] else t
		k *= 1.0 - 0.08 * float(b["pressed"])
		var c := Vector2(r.get_center().x, r.end.y) # (grows out of its foot, over the housing)
		var rr := Rect2(c.x - r.size.x * 0.5 * k, c.y - r.size.y * k, r.size.x * k, r.size.y * k)
		var main: bool = b["main"]
		if float(b["pulse"]) >= 0.0:
			var p: float = b["pulse"] / 0.9
			var ring := rr.grow(rr.size.x * 0.35 * p)
			draw_rect(ring, Color(0.35, 1.0, 0.9, 0.5 * (1.0 - p)), false, maxf(2.0, rr.size.x * 0.05 * (1.0 - p)))
		var box: StyleBox = _theme.get_stylebox("pressed" if float(b["pressed"]) > 0.3 else "normal", "BuyButton" if main else "Button")
		box.draw(get_canvas_item(), rr)
		var ink: Color = Skins.pal("desert")["buy_text"] if main else Icon.AMBER
		FlightGlyphs.draw(self, String(b["kind"]), rr.grow(-rr.size.x * 0.2), Color(ink, clampf(t * 2.0, 0.0, 1.0)))
