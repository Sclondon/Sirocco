extends SceneTree
## The trade screen's two cloth banners (PortBanner): docks at a port (--at=<planet>, default the first Nacre-held
## port), hangs the want banner left and the holder's right of the planet's cards (placed here, as the screen's owner
## will), and takes one still. --want=<rank> shows that rank as the want; --state=lit|sated; --unroll films the
## entrance (frames <out>/unroll_###.png every 2nd frame at --fixed-fps 30).
## "$G" --path . --audio-driver Dummy --position 400,1500 --resolution 390x638 -s res://tools/banner_shots.gd -- --out=<dir> [--want=10]

var out := "user://banner_shots"
var at := ""
var want_rank := 10
var state := ""
var film := false


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--at="):
			at = a.substr(5)
		elif a.begins_with("--want="):
			want_rank = int(a.substr(7))
		elif a.begins_with("--state="):
			state = a.substr(8)
		elif a == "--unroll":
			film = true
		elif a == "--sheet":
			state = "sheet"
	DirAccess.make_dir_recursive_absolute(out)
	if state == "sheet":
		_sheet()
	else:
		_run()


## --sheet: the five kinds of want (a rank, a faction, runs, pairs, spices) side by side at their true width in play
## (sheet_true.png), the same enlarged 2.4x (sheet_big_a/b.png), and a rank normal, lit and sated (sheet_states.png).
func _sheet() -> void:
	var scr: Vector2 = root.get_visible_rect().size
	var bg := ColorRect.new()
	bg.color = Color(0.09, 0.08, 0.1)
	bg.size = scr
	root.add_child(bg)
	var wants := [{"kind": "rank", "rank": 10}, {"kind": "suit", "suit": 3}, {"kind": "runs"}, {"kind": "sets"},
			{"kind": "faces"}]
	var bw := 140.0
	var made: Array[PortBanner] = []
	for i in 5:
		var b := PortBanner.new(0)
		b.position = Vector2(12.0 + i * (bw + 14.0), 0)
		b.size = Vector2(bw, scr.y * 0.6)
		b.set_want(wants[i])
		bg.add_child(b)
		made.append(b)
	await _frames(40)
	await _shot("sheet_true")
	for half in 2:
		for i in 5:
			var b := made[i]
			var j := i - half * 3
			b.visible = j >= 0 and j < 3 and (half == 0 or i >= 3)
			b.scale = Vector2.ONE * 2.4
			b.position = Vector2(10.0 + j * (bw * 2.4 + 12.0), -scr.y * 0.6 * 2.4 + scr.y - 10.0)
		await _frames(4)
		await _shot("sheet_big_%s" % ["a", "b"][half])
	for i in 5:
		var b := made[i]
		b.scale = Vector2.ONE * 1.6
		b.visible = i < 3
		b.position = Vector2(14.0 + i * (bw * 1.6 + 20.0), -scr.y * 0.6 * 1.6 + scr.y - 10.0)
		if i < 3:
			b.set_want({"kind": "rank", "rank": 10}, i == 2, 6, i == 1)
	await _frames(60)
	await _shot("sheet_states")
	print("DONE")
	quit()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])


func _run() -> void:
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(30)
	main.start_run()
	main.traffic.enabled = false
	await _frames(20)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--look="): # GoodsCard.look, with a hand of seven mixed cards (card colour variants)
			GoodsCard.look = int(a.substr(7))
			main.run.hand.clear()
			main.run.hand_from.clear()
			for sr in [[1, 2], [2, 5], [0, 7], [3, 9], [1, 10], [2, 12], [0, 14]]:
				main.run.hand.append(Cards.make(sr[0], sr[1]))
				main.run.hand_from.append([-1, 0, 0])
	var p := -1
	for i in Data.PLANETS.size():
		if not Data.is_market(i):
			continue
		if (at != "" and String(Data.PLANETS[i]["name"]) == at) or (at == "" and Data.planet_faction(i) == 3):
			p = i
			break
	print("BANNER port ", Data.PLANETS[p]["name"], " holder ", Data.planet_faction(p), " want ", Cards.want(p))
	main.undock()
	await _frames(5)
	main._dock(p, false)
	await _frames(10)
	var port: PortUI = main.hud.port
	var ex: TradeExchange = port._exchange
	TradeExchange._sets_shown = true
	ex.show_sets(false)
	ex.enter(TradeExchange.ENTER_TIME)
	await _frames(int(TradeExchange.ENTER_TIME * 60.0) + 30)
	ex.finish()
	await _frames(10)
	ex._want.visible = false # (the banner stands in for the small want flag)
	var strip := ex._strip.get_global_rect()
	var name_r := ex._name_row.get_global_rect()
	var cards_x := INF
	var cards_x1 := -INF
	for c: Control in ex._tcards:
		if c.visible:
			cards_x = minf(cards_x, c.get_global_rect().position.x)
			cards_x1 = maxf(cards_x1, c.get_global_rect().end.x)
	print("BANNER strip ", strip, " name ", name_r, " cards x ", cards_x, " - ", cards_x1)
	var scr: Vector2 = root.get_visible_rect().size # (canvas units: the window is stretched from the base size)
	var win := Vector2(DisplayServer.window_get_size())
	var gap := 4.0
	var bw := minf(minf(cards_x, scr.x - cards_x1) - gap * 2.0, 80.0 * scr.x / 390.0) # (at most ~80 px at 390)
	var foot := strip.position.y - 4.0
	var inv: Transform2D = port.get_global_transform().affine_inverse()
	var banners: Array[PortBanner] = []
	for s in 2:
		var b := PortBanner.new(s)
		var x0 := gap if s == 0 else scr.x - gap - bw
		var tl: Vector2 = inv * Vector2(x0, 0)
		var br: Vector2 = inv * Vector2(x0 + bw, foot)
		b.position = tl
		b.size = br - tl
		port.add_child(b)
		port.move_child(b, 1)
		banners.append(b)
	banners[0].set_want({"kind": "rank", "suit": -1, "rank": want_rank}, state == "sated", 6, state == "lit")
	banners[1].set_side(Data.planet_faction(p))
	if film:
		for f in 90:
			for b in banners:
				b.unroll(clampf(f / 40.0, 0.0, 1.0))
			await process_frame
			if f % 2 == 0:
				await _shot("unroll_%03d" % (f / 2))
	await _frames(20)
	await _shot("%dx%d_banners%s" % [win.x, win.y, "" if state == "" else "_" + state])
	print("DONE")
	quit()
