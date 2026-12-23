extends SceneTree
## Prints every highliner pair: its two ends, the way it saves (the gap between the tubes), the toll (Gates.toll),
## what that way would cost folding (spice, days) and cruising (days), so the tolls can be checked against trade.
## "$G" --headless --path . --audio-driver Dummy -s res://tools/toll_table.gd

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	for i in 5:
		await process_frame
	main.start_run()
	var g: Gates = main.gates
	var fold_v: float = main.run.max_speed() * main.fold.speed_mult
	var cruise_v: float = main.run.max_speed()
	var spice_price := float(Data.good_base(Data.SPICES[0]))
	print("TOLL fold speed %.0f, cruise %.0f, spice base %.0f, burn fold %.3f/s" % [fold_v, cruise_v, spice_price,
		Data.burn(1.0, true, main.run.kind, 0)])
	for i in g.gates.size():
		var j: int = g.gates[i]["to"]
		if j < i:
			continue
		var gap := g.offset(i).length()
		var t := gap / fold_v
		var spice := Data.burn(1.0, true, main.run.kind, 0) * t
		var fold_days := t / Main.DAY_SECONDS
		var cruise_days := gap / cruise_v / Main.DAY_SECONDS
		print("TOLL %-9s - %-9s layer %2d  gap %5.0f  toll %3d | vs folding: %+.1f days, %.1f spice (~%d gold) saved | vs cruising: %.1f days saved" % [
			g.dest_name(j), g.dest_name(i), int(g.gates[i]["layer"]), gap, g.toll(i), fold_days - g.gate_days, spice,
			int(spice * spice_price), cruise_days - g.gate_days])
	quit()
