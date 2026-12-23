class_name ShipModules
extends RefCounted
## What is fitted to the ship, and which console control each fitted part brings (the user, 2026-12-21: the console
## "needs to be modular for the components you have installed on your ship (or otherwise on the ship's screen HUD)").
##
## `components(run)` is THE list of what the ship has fitted: the console builds its controls from it and the ship
## viewer shows the same list. A component is a plain name: "fold" (the fold drive), "guns", "bay" (a fighter bay).
## Upgrade levels (hold, hull, engine, guns) stay in `RunState.levels`: they make a part better, they don't add one.
##
## `LIST` is the component -> control table. Each row: id, needs (the component), socket (the kind of place it fits on
## the console: "lever", "button" or "key"), part (its node in console.glb, built at its socket by
## tools/build_console.py; "" for a control with no 3D part), icon (for its button on the console's screen), rank
## (lower fits first), hold (true: works while held, like the guns; else a press). The core (the stick, the screen,
## the chart and ship-viewer keys, the two layer keys under the screen, the hull lamp) is always there and not in the
## table; landing and leaving orbit are FlightPops, buttons that pop up only when usable. "layers" (every ship) lights
## the layer keys (Console; the user, 2026-12-23: "the current land and take off buttons change to the layer switching
## buttons"; they were two buttons on the screen).
## When a socket kind runs out, the rest go onto the screen as small buttons, lowest rank first.
## To add a component: put a row here (or `register()` it), give it a `hook()` (can it be used now? use it), and if it
## should be a 3D part, build it in tools/build_console.py at a socket of its kind and name it as `part`.

const LIST := [
	{"id": "guns", "needs": "guns", "socket": "button", "part": "ModFire", "icon": "fire", "rank": 0, "hold": true},
	{"id": "fold", "needs": "fold", "socket": "lever", "part": "ModFold", "icon": "fold", "rank": 1},
	{"id": "launch", "needs": "bay", "socket": "key", "part": "ModLaunch", "icon": "launch", "rank": 2},
]

## The console's sockets by kind, in the order they fill (each has a blank cover in console.glb: Blank<socket>).
const SOCKETS := {"button": ["FireSocket"], "lever": ["LeverSocket"], "key": ["KeySocket1"]}

## Rows added at run time (future components, or a test's).
static var extra: Array = []
## Components added on top of the hull's (tests and pictures; empty in play).
static var test_components: Array[String] = []
## id -> {can: Callable -> bool, use: Callable, up: Callable (a held control let go)}
static var hooks := {}


static func register(row: Dictionary) -> void:
	for r in extra:
		if r["id"] == row["id"]:
			return
	extra.append(row)


static func hook(id: String, can: Callable, use: Callable, up := Callable()) -> void:
	hooks[id] = {"can": can, "use": use, "up": up}


static func rows() -> Array:
	return LIST + extra


## What the ship has fitted (the hull's parts; a hull row may say "fold": false or "guns": false to go without).
static func components(run: RunState) -> Array[String]:
	var out: Array[String] = []
	if run == null:
		return out
	var h: Dictionary = Data.HULLS[run.kind]
	if bool(h.get("fold", true)):
		out.append("fold")
	if bool(h.get("guns", true)):
		out.append("guns")
	if Data.hull_bay(run.kind) > 0:
		out.append("bay")
	if Data.LAYERS.size() > 1: # every ship can switch layers (the two keys under the screen)
		out.append("layers")
	for c in test_components:
		if not out.has(c):
			out.append(c)
	return out


## The controls for these components, placed: {"slots": {socket name: row}, "screen": [rows]}. `has_part` says
## whether console.glb has a node of that name (a row without a 3D part goes onto the screen).
static func fit(comps: Array[String], has_part: Callable) -> Dictionary:
	var want: Array = []
	for r in rows():
		if comps.has(String(r["needs"])):
			want.append(r)
	want.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["rank"]) < int(b["rank"]))
	var free := {}
	for k: String in SOCKETS:
		free[k] = (SOCKETS[k] as Array).duplicate()
	var slots := {}
	var screen: Array = []
	for r in want:
		var kind := String(r["socket"])
		var part := String(r.get("part", ""))
		if part != "" and has_part.call(part) and free.has(kind) and not (free[kind] as Array).is_empty():
			slots[(free[kind] as Array).pop_front()] = r
		else:
			screen.append(r)
	return {"slots": slots, "screen": screen}
