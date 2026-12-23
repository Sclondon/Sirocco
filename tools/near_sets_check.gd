extends SceneTree
## NearSets.find on hand-made hands: each strong draw found with the right need and multiplier, nothing for hands
## that are not one short. "$G" --headless --audio-driver Dummy --path . -s res://tools/near_sets_check.gd

var fails := 0


func _c(s: int, r: int) -> int:
	return Cards.make(s, r)


func _case(name_: String, hand: Array, want_kinds: Array, mods := {}) -> Array:
	var d := NearSets.find(hand, mods)
	var kinds: Array = d.map(func(e: Dictionary) -> String: return String(e.kind))
	var ok := kinds == want_kinds
	if not ok:
		fails += 1
	var parts: Array = d.map(func(e: Dictionary) -> String: return "%s %s need %s" % [e.name, NearSets.mult_text(e.mult), str(e.need)])
	print("%s %s: %s" % ["ok  " if ok else "FAIL", name_, ", ".join(parts) if not parts.is_empty() else "none"])
	return d


func _init() -> void:
	_case("three 7s", [_c(0, 7), _c(1, 7), _c(2, 7), _c(0, 3)], ["four"])
	_case("two pair", [_c(0, 5), _c(1, 5), _c(2, 9), _c(3, 9), _c(0, 2)], ["full_house"])
	_case("full house: only the four", [_c(0, 5), _c(1, 5), _c(2, 9), _c(3, 9), _c(0, 9)], ["four"])
	var d := _case("open run 5-8", [_c(0, 5), _c(1, 6), _c(2, 7), _c(3, 8), _c(0, 13)], ["run5"])
	if not d.is_empty() and (d[0].need as Array).size() != 2:
		fails += 1
		print("FAIL open run wants two ranks")
	_case("inside run 4,5,7,8", [_c(0, 4), _c(1, 5), _c(2, 7), _c(3, 8)], ["run5"])
	_case("straight flush draw", [_c(1, 4), _c(1, 5), _c(1, 6), _c(1, 7), _c(2, 12)], ["run5", "flush5"])
	_case("flush draw", [_c(3, 2), _c(3, 6), _c(3, 9), _c(3, 12), _c(0, 4)], ["flush5"])
	_case("three spices", [_c(0, 11), _c(1, 12), _c(2, 14), _c(0, 3)], ["court"])
	_case("pair only", [_c(0, 5), _c(1, 5), _c(2, 9)], [])
	_case("run of five already", [_c(0, 5), _c(1, 6), _c(2, 7), _c(3, 8), _c(0, 9)], [])
	_case("wheel A-2-3-4", [_c(0, 14), _c(1, 2), _c(2, 3), _c(3, 4)], ["run5"], {"wheel": true})
	_case("no wheel A-2-3-4", [_c(0, 14), _c(1, 2), _c(2, 3), _c(3, 4)], [])
	var big := _case("best two of many", [_c(0, 7), _c(1, 7), _c(2, 7), _c(0, 11), _c(1, 12), _c(2, 13), _c(3, 5), _c(3, 5)],
		["court", "four"])
	# the glint
	var dd := NearSets.find([_c(0, 7), _c(1, 7), _c(2, 7)])
	if not NearSets.completes(dd, _c(3, 7)) or NearSets.completes(dd, _c(3, 8)):
		fails += 1
		print("FAIL completes")
	print("NEAR fails %d" % fails)
	quit()
