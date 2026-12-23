extends SceneTree
## Prints every port's world kind and its card suit, with the count of ports per suit on each layer.
##   "$G" --headless --path . --audio-driver Dummy -s res://tools/card_suits.gd


func _initialize() -> void:
	var kinds := {}
	var by := {}
	for p in Data.markets():
		var k := String((Data.PLANETS[p].get("look", {}) as Dictionary).get("kind", "?"))
		var moon: bool = Data.PLANETS[p].has("parent")
		var key := k + (" (moon)" if moon else "")
		var l := Data.system_layer(Data.planet_system(p))
		if not kinds.has(key):
			kinds[key] = {}
		kinds[key][l] = int(kinds[key].get(l, 0)) + 1
		var s := Cards.suit_of_port(p)
		if not by.has(s):
			by[s] = {}
		by[s][l] = int(by[s].get(l, 0)) + 1
	print("world kinds (layer: ports):")
	for k in kinds:
		print("  %-14s %s" % [k, kinds[k]])
	print("suits (layer: ports):")
	for s in by:
		var tot := 0
		for l in by[s]:
			tot += by[s][l]
		print("  %-8s %3d  %s" % ["nobody" if s < 0 else Cards.SUITS[s], tot, by[s]])
	quit()
