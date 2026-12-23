class_name Fonts
extends RefCounted
## The game's two type roles, the one place fonts come from (the coordinator, 2026-12-23: "made so that it can be
## changed in one place"). Every script takes its font from here; nothing else preloads a font file for drawing.
##   DISPLAY: names, planet names, headings, button and option words, notices, the deal's value.
##   TEXT: sentences, prices, money, days, small figures (Rajdhani).
## Change FACE to switch the display face; `-- --display-face=<key>` does the same for one run (pictures).
## Metamorphous's figures are old-style (uneven) and it has no lining set, so the game carries a renamed copy with the
## figures and number marks unmapped (`SiroccoDisplay-Regular.otf`, assets/fonts/OFL-SiroccoDisplay.txt): any number
## in display text falls back whole to the TEXT face. The others' figures are lining and stay.
## Not covered: the carved title and the cards' engraved numerals (baked pictures), and the Guild runes (RuneText).

const FACES := {
	"metamorphous": "res://assets/fonts/SiroccoDisplay-Regular.otf",
	"guild_roman": "res://assets/fonts/GuildRoman-Bold.otf",
	"audiowide": "res://assets/fonts/Audiowide-Regular.ttf",
	"rajdhani": "res://assets/fonts/Rajdhani-Bold.ttf", # (the look before 2026-12-23: display = text)
}
const FACE := "metamorphous" # the coordinator's pick (and Claude's) until the user chooses
const TEXT_PATH := "res://assets/fonts/Rajdhani-Bold.ttf"
## Display faces draw bigger or smaller than Rajdhani at one size: callers that share a size with TEXT may scale by this.
const SCALE := {"metamorphous": 0.86, "guild_roman": 0.96, "audiowide": 0.92, "rajdhani": 1.0} # (cap heights over Rajdhani's)

static var _display: Font
static var _text: Font
static var _face := ""


static func face() -> String:
	if _face == "":
		_face = FACE
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--display-face=") and FACES.has(a.substr(15)):
				_face = a.substr(15)
	return _face


static func text() -> Font:
	if _text == null:
		_text = load(TEXT_PATH)
	return _text


static func display() -> Font:
	if _display == null:
		var f: Font = load(FACES[face()])
		if f != text():
			f.fallbacks = [text()] # (figures and anything else the face lacks)
		_display = f
	return _display


## A size for DISPLAY that matches the cap height TEXT has at `size` (sizes are tuned for Rajdhani across the game).
## Small sizes are not taken down (at most to SMALL): they are already near the least that reads on a phone.
const SMALL := 34 # UI units, ~18 px on a 390-wide phone
static func dsize(size: int) -> int:
	return maxi(mini(size, SMALL), roundi(size * float(SCALE.get(face(), 1.0))))


## Puts a Label, Button or other Control in the display face at a size matched to `size` in the text face.
static func use_display(c: Control, size: int) -> void:
	c.add_theme_font_override("font", display())
	c.add_theme_font_size_override("font_size", dsize(size))
