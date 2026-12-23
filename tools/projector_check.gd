extends SceneTree
## The notice projector in play (scripts/ui/notice_projector.gd, fed by FlightOverlay): light checks.
##   burst: money twice, a news line, a crossing and then Shield down at once: Shield down first (cutting in), the
##     money one card (+65), nothing waiting past MAX_WAIT.
##   box: a notice pushed while an encounter box is open waits and shows after it closes.
##   dock: a card open when the ship docks folds away unseen; nothing old shows after undocking.
##   --clip: frames of one notice at true speed (run with --fixed-fps 30), the top of the screen.
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x844 [--fixed-fps 30] -s res://tools/projector_check.gd -- --out=<dir> [--clip]

var out := "user://projector_check"
var clip := false
var main: Main
var pj: NoticeProjector
var fails := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a == "--clip":
			clip = true
	DirAccess.make_dir_recursive_absolute(out)
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _check(ok: bool, what: String) -> void:
	print("%s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		fails += 1


func _words() -> String:
	if pj._cur.is_empty():
		return ""
	var s := ""
	for p: Array in pj._cur["parts"]:
		if String(p[0]) == "text":
			s += String(p[1])
	return s


## Every card shown until all is quiet (or `limit` frames): the words of each, in order.
func _watch(limit := 1200) -> Array:
	var seen: Array = []
	var last := ""
	for i in limit:
		await process_frame
		var k := String(pj._cur.get("key", "")) if not pj._cur.is_empty() else ""
		if k != "" and k != last:
			seen.append(_words())
		if not pj._cur.is_empty() and pj._cur.has("sum"):
			seen[-1] = _words() # (counts up while open)
		last = k
		if not pj.busy():
			break
	return seen


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(5)
	main.start_run()
	main.undock()
	main.traffic.enabled = false
	await _frames(60)
	var away := Vector3(1, 0, 0.4).normalized()
	main.orbit_planet = -1
	main.ship.sphere = false
	main.ship.basis = Basis()
	main.ship.position = Data.system_pos(maxi(Data.planet_system(maxi(int(main.run.start_planet), 0)), 0)) + away * 900.0
	main.ship.heading = atan2(-away.x, -away.z)
	main.ship.speed = 0.0
	main._follow_cam(1.0, true)
	main.hud.top_bar.visible = false
	main.hud.overlay._fight_seen = -100.0
	main.hud.toast("map", "Quiet for now") # (makes the projector; shown first, then cleared below)
	pj = main.hud.overlay.projector
	_check(pj != null, "the overlay made the projector")
	await _watch()
	if clip:
		await _clip()
		quit()
		return
	# burst
	main.hud.toast("coin", "+40", Icon.GOLD)
	main.hud.toast("map", "Grain short at Kesh")
	main.hud.overlay._push({"kind": "cross", "f": 1})
	main.hud.toast("coin", "+25", Icon.GOLD)
	await _frames(20) # (the first card is opening)
	main.hud.toast("warn", "Shield down", Color(1.0, 0.35, 0.25))
	_check(pj.waiting() <= NoticeProjector.MAX_WAIT, "waiting %d <= %d" % [pj.waiting(), NoticeProjector.MAX_WAIT])
	var first := _words()
	var t_cut: float = pj._t
	var seen := await _watch()
	seen.pop_front() # (the card already open)
	print("BURST first %s (open %.2f s when cut) then %s" % [first, t_cut, seen])
	_check(seen.size() > 0 and String(seen[0]) == "Shield down", "Shield down cut in")
	_check(seen.count("+65") + (1 if first == "+65" else 0) == 1 and not seen.has("+25"), "the money summed into one card")
	# box
	main.state = Main.S.POPUP
	main.hud.toast("map", "Vael fleet at Tarn")
	await _frames(90)
	_check(pj._cur.is_empty() and not pj._card.visible, "nothing shown while the box is open")
	main.state = Main.S.FLY
	seen = await _watch()
	_check(seen.has("Vael fleet at Tarn"), "the notice came after the box (%s)" % [seen])
	# dock with one open
	main.hud.toast("map", "Sable raiders sighted")
	await _frames(40)
	var was_open: bool = pj._card.visible
	var p: int = maxi(int(main.run.start_planet), 0)
	main._dock(p, false)
	await _frames(60)
	_check(was_open and not pj.is_visible_in_tree(), "docked: the projector hidden (card was open %s)" % was_open)
	await _frames(120)
	main.undock()
	await _frames(30)
	_check(not pj._card.visible and pj._cur.is_empty(), "after undocking nothing old shows")
	await _frames(10)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out + "/after.png")
	print("PROJECTOR fails %d" % fails)
	quit()


func _clip() -> void:
	DirAccess.make_dir_recursive_absolute(out + "/clip")
	var vw := root.get_visible_rect().size
	main.hud.overlay._take_war() # (nothing)
	var parts: Array = [["emblem", 1, 1.0], ["text", "Vael took Sennet", FlightOverlay._metal(1)]]
	pj.push(parts, FlightOverlay._metal(1), {"rank": 3})
	for i in 120:
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		var s := img.get_size()
		img = img.get_region(Rect2i(0, 0, s.x, int(s.y * 0.16)))
		img.save_png("%s/clip/f%03d.png" % [out, i])
	print("CLIP 120 frames ", vw)
