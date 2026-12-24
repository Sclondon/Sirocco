class_name RuneText
extends Control
## Text that types in through the Guild script (the user, 2026-12-23: "the text needs to type writer in with an
## animation using our rune alphabet"): each letter arrives as its Guild rune and turns into the English letter
## `band` letters later, so a short run of runes leads the readable text. Laid out once in the English font (words
## wrapped to the width), and each rune is fitted into its letter's box, so nothing moves or reflows while it types.
## The runes are the Guild alphabet font (assets/fonts/GuildScript-Regular.otf, one-to-one with English, copied from
## GuildArchive, whose scripts/guild_text.gd this follows). `visible_characters` works like a Label's (-1: all of it,
## readable). Runes are drawn nearly the letters' height (RUNE_MIN, rune_scale), a little wider than the letter if
## need be. Drawn with a dark outline so it reads over a sun.

const GUILD := preload("res://assets/fonts/GuildScript-Regular.otf")

var text := "":
	set(v):
		text = v
		_lay()
var font_size := 38:
	set(v):
		font_size = v
		_lay()
var color := Color.WHITE
var rune_color := Color(0.6, 1.0, 0.95)
var outline := Color(0, 0, 0, 0.7)
var outline_size := 10
var wrap := true
var face: Font = null: # the letters' face (Fonts.display() for a name); null: the theme's Label font (Fonts.text())
	set(v):
		face = v
		_lay()
const RUNE_WIDE := 1.35 # a rune may be this much wider than its letter
const RUNE_MIN := 0.85 # and never drawn under this share of the font size
var rune_scale := 1.3 # the rune font's size against the text's (its glyphs run smaller: 1.3 brings them near cap height)
var band := 8.0 # letters drawn as runes ahead of the readable ones
var shown := -1.0: # letters arrived (runes included); -1 all of it, readable
	set(v):
		shown = v
		queue_redraw()
var visible_characters: int:
	get:
		return -1 if shown < 0.0 else int(shown)
	set(v):
		shown = -1.0 if v < 0 else float(v)

var _chars: Array = [] # {c, pos (baseline left), adv}
var _h := 0.0
var _w := 0.0
var _laid_w := -1.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(_on_resized)
	_lay()


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED:
		_lay()


func _font() -> Font:
	return face if face != null else get_theme_font("font", "Label")


## True once every letter has arrived and turned readable.
func done() -> bool:
	return shown < 0.0 or shown >= text.length() + band


func _on_resized() -> void:
	if wrap and absf(size.x - _laid_w) > 0.5:
		_lay()


func _lay() -> void:
	if not is_inside_tree():
		return
	var f := _font()
	var sz := font_size
	var width := size.x if wrap and size.x > 1.0 else 1e9
	_laid_w = size.x
	_chars.clear()
	var line_h := f.get_height(sz)
	var asc := f.get_ascent(sz)
	var space := f.get_char_size(32, sz).x
	var x := 0.0
	var y := asc
	var widest := 0.0
	var words := text.split(" ", true)
	for wi in words.size():
		var word := words[wi]
		var ww := 0.0
		for k in word.length():
			ww += f.get_char_size(word.unicode_at(k), sz).x
		if x > 0.0 and x + ww > width:
			x = 0.0
			y += line_h
		for k in word.length():
			var code := word.unicode_at(k)
			var adv := f.get_char_size(code, sz).x
			_chars.append({"c": code, "pos": Vector2(x, y), "adv": adv})
			x += adv
		widest = maxf(widest, x)
		if wi < words.size() - 1:
			_chars.append({"c": 32, "pos": Vector2(x, y), "adv": space}) # (a space counts as a letter in time)
			x += space
	_h = y - asc + line_h if text != "" else 0.0
	_w = widest
	update_minimum_size()
	queue_redraw()


## The text's width on one line at size `sz`, laid as _lay lays it (for a box that fits it before laying out).
func line_width(sz: int) -> float:
	var f := _font()
	if f == null:
		return 0.0
	var x := 0.0
	for k in text.length():
		x += f.get_char_size(text.unicode_at(k), sz).x
	return x


## The widest single word at size `sz`.
func word_width(sz: int) -> float:
	var f := _font()
	if f == null:
		return 0.0
	var widest := 0.0
	for word in text.split(" ", false):
		var x := 0.0
		for k in word.length():
			x += f.get_char_size(word.unicode_at(k), sz).x
		widest = maxf(widest, x)
	return widest


func _get_minimum_size() -> Vector2:
	return Vector2(0.0 if wrap else _w, _h)


func _draw() -> void:
	var f := _font()
	var n := float(_chars.size())
	var upto := n + band + 1.0 if shown < 0.0 else shown
	for i in _chars.size():
		if float(i) >= upto:
			break
		var ch: Dictionary = _chars[i]
		var code: int = ch.c
		if code == 32:
			continue
		var s := String.chr(code)
		var p: Vector2 = ch.pos
		if upto - float(i) < band and _letter(code):
			# a rune, fitted into its letter's box, brightest as it arrives
			var age := (upto - float(i)) / band
			var up := s.to_upper()
			var gs := GUILD.get_char_size(up.unicode_at(0), font_size)
			# nearly the letter's height (the coordinator: tiny runes were easy to miss), up to RUNE_WIDE of the
			# letter's width, so a wide rune may overlap its neighbours a little
			var k := clampf(ch.adv * RUNE_WIDE / maxf(gs.x, 1.0), RUNE_MIN, 1.0) * rune_scale
			var at := p + Vector2((ch.adv - gs.x * k) * 0.5, 0.0)
			draw_set_transform(at, 0.0, Vector2(k, k))
			var rc := rune_color.lerp(Color.WHITE, (1.0 - age) * 0.6)
			rc.a = color.a * smoothstep(0.0, 0.25, upto - float(i))
			if outline_size > 0:
				draw_char_outline(GUILD, Vector2.ZERO, up, font_size, int(outline_size / k), outline)
			draw_char(GUILD, Vector2.ZERO, up, font_size, rc)
			draw_set_transform_matrix(Transform2D.IDENTITY)
		else:
			if outline_size > 0:
				draw_char_outline(f, p, s, font_size, outline_size, outline)
			draw_char(f, p, s, font_size, color)


static func _letter(code: int) -> bool:
	return (code >= 65 and code <= 90) or (code >= 97 and code <= 122) or (code >= 48 and code <= 57)
