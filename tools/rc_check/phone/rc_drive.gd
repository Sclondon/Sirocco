extends Node
## Scratch release-check driver: runs GDScript sent from the page (window.__q), result in window.__r.
var n := 0
var hitch: Array = []
var last := 0
var tag := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = -1000


func _process(_d: float) -> void:
	var now := Time.get_ticks_usec()
	if last > 0 and now - last > 33000 and hitch.size() < 400:
		hitch.append([now / 1000, (now - last) / 1000, tag])
	last = now
	if not OS.has_feature("web"):
		return
	var s = JavaScriptBridge.eval("(window.__q&&window.__q.length)?window.__q.shift():''", true)
	if s is String and s != "":
		_do(s)


func _do(code: String) -> void:
	n += 1
	var id := n
	var g := GDScript.new()
	g.source_code = "extends Node\nvar D: Node\nvar main: Main\nfunc w(s: float) -> void:\n\tawait get_tree().create_timer(s).timeout\nfunc f(k := 1) -> void:\n\tfor i in k:\n\t\tawait get_tree().process_frame\n" + code
	if g.reload() != OK:
		_out(id, "COMPILE FAIL")
		return
	var o: Node = g.new()
	o.D = self
	o.main = get_tree().current_scene
	add_child(o)
	var r = await o.go()
	_out(id, str(r))
	o.queue_free()


func _out(id: int, s: String) -> void:
	JavaScriptBridge.eval("window.__r=window.__r||{};window.__r[%d]=%s" % [id, JSON.stringify(s)], true)
