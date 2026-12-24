class_name ShipRig
extends Node
## Moves the parts of a hull that has them (the user, 2026-12-23: "Can you make the ship models way better, with
## moving parts"): so far the rebuilt Drifter, assets/models/ships/drifter.glb (tools/build_drifter.py,
## tools/bake_drifter.py). It only reads the game (Main, the ship, the fold drive, the dash, the landing) and turns or
## slides the model's own nodes; a hull without a Pod_R gets no rig and stays exactly as it was. Hit box, muzzles and
## the tow line's start are measured by Main from the resting model, so nothing here changes them.
##   turning  fins tilt like rudders, the engine mouths swing a little the way that turns the ship
##   thrust   the mouths open and slide back a touch with power, their throats glow; the engine glow rides on them
##   fold     the side hulls part from the centre and slide back, the belt's louvres open and glow; shut at the end
##   dash     the fins on the side it pushes off from snap over, then settle
##   landing  belly doors open, three legs slide down; the lift-off shuts them
##   idle     the louvres breathe, barely
## Every motion is a damped spring toward its goal, so any of them may run at once and none can jump. Code-driven, not
## clips, because all of it answers the player live (Claude's pick; numbers too).
## Switch: ShipRig.new_drifter (off: the game flies the old dune_ship.glb), or `-- --new-drifter` on any run.

static var new_drifter := "--new-drifter" in OS.get_cmdline_user_args()

## Where the new Drifter's engine glows sit (model metres), in the bells' order below; read off its engine mouths.
const NOZZLES := [Vector3(-0.8, 0.37, 2.86), Vector3(0.8, 0.37, 2.86), Vector3(-0.79, -0.37, 2.78), Vector3(0.79, -0.37, 2.78)]
const BELLS := ["BellUp_L", "BellUp_R", "BellLo_L", "BellLo_R"]
const FINS := ["FinUp_L", "FinUp_R", "FinLo_L", "FinLo_R"]

const FIN_TURN := 0.32 # radians a fin tilts at full stick
const FIN_SNAP := 12.0 # the kick a dash gives the fins (radians a second)
const BELL_TURN := 0.19 # radians the mouths swing at full stick
const BELL_OPEN := 0.07 # how much wider the mouths stand at full power than idling
const BELL_BACK := 0.05 # m they slide back at full power
const POD_OUT := 0.2 # m each side hull parts from the centre in a fold
const POD_BACK := 0.26 # m it slides back
const VENT_OUT := 0.03 # m the belt's louvres lift
const VENT_ALONG := 0.05 # m they slide aft (over half a gap: the glow behind shows between them)
const DOOR := 1.75 # radians a belly door opens
const LEGS := {"Leg_F": 0.66, "Leg_R": 0.505, "Leg_L": 0.505} # m each leg travels

var main: Main
var _rest := {} # part name -> its resting transform
var _part := {} # part name -> Node3D
var _span := {} # fin -> the axis it turns about (root to tip, in its side hull's space)
var _bell_mat: StandardMaterial3D
var _vent_mat: StandardMaterial3D
var _t := 0.0
var _dash_seen := 0
# springs: [place, speed]
var _turn := [0.0, 0.0]
var _power := [0.0, 0.0]
var _fold := [0.0, 0.0]
var _legs := [0.0, 0.0]
var _snap := {} # fin -> spring


## A model as it stands with no rig (the ship viewer, the yard, the start's choice): legs stowed inside and the glow
## behind the louvres out, both hidden, so they cost nothing.
static func rest(model: Node3D) -> Node3D:
	for n: Node3D in model.find_children("*", "MeshInstance3D", true, false):
		if n.name.begins_with("Leg_") or n.name.begins_with("VentGlow_"):
			n.visible = false
	return model


## Gives the player's hull its rig when the model has moving parts (Main.refit_ship). Nothing otherwise.
static func fit(m: Main) -> void:
	var model := m.ship.model
	if model == null or model.has_node("Rig") or model.find_child("Pod_R", true, false) == null:
		return
	var r := ShipRig.new()
	r.name = "Rig"
	r.main = m
	r.process_priority = 5 # (after Main has flown the ship and set its glow)
	model.add_child(r)
	r._setup(model.get_child(0))


func _setup(glb: Node) -> void:
	for n: Node3D in glb.find_children("*", "Node3D", true, false):
		_part[String(n.name)] = n
		_rest[String(n.name)] = n.transform
	for f: String in FINS:
		_snap[f] = [0.0, 0.0]
		# the span: from the root to the blade's middle
		_span[f] = (_part[f] as MeshInstance3D).get_aabb().get_center().normalized()
	_bell_mat = _own_glow(BELLS)
	_vent_mat = _own_glow(["VentGlow_R", "VentGlow_L"])


## One material of their own for these parts, so their glow can follow the ship (the same setup, so the same program).
func _own_glow(names: Array) -> StandardMaterial3D:
	var m := ((_part[names[0]] as MeshInstance3D).get_active_material(0) as StandardMaterial3D).duplicate() as StandardMaterial3D
	for n: String in names:
		(_part[n] as MeshInstance3D).set_surface_override_material(0, m)
	return m


## A damped spring one frame on: k how stiff (1/s), z how damped (1 never overshoots). Exact for any frame time.
static func spring(s: Array, goal: float, k: float, z: float, dt: float) -> float:
	var steps := maxi(1, ceili(dt * k / 0.25))
	var h := dt / steps
	for i in steps:
		s[1] += (k * k * (goal - s[0]) - 2.0 * z * k * s[1]) * h
		s[0] += s[1] * h
	return s[0]


func _process(delta: float) -> void:
	var ship := main.ship
	if ship == null or ship.model != get_parent():
		return
	var dt := minf(delta, 0.1)
	_t += dt
	var flying := main.state == Main.S.FLY
	var folding := flying and main.fold != null and main.fold.busy()
	var turn: float = spring(_turn, clampf(ship.steer, -1.0, 1.0) if flying else 0.0, 11.0, 0.85, dt)
	var power: float = spring(_power, clampf(ship.glow.power, 0.0, 2.0) if flying else 0.0, 7.0, 1.0, dt)
	var fold: float = spring(_fold, 1.0 if folding else 0.0, 8.5 if folding else 6.0, 0.72, dt)
	var legs: float = spring(_legs, _legs_goal(), 9.0, 0.9, dt)
	_dash()
	_pose(turn, power, fold, legs, dt)
	var ghost: Ship = main.gates.get("_ghost") if main.gates != null else null
	if ghost != null and ghost.visible and ghost.model != null and ghost.model.get_child_count() > 0:
		_copy(ghost.model.get_child(0)) # (the half of the ship past a tube's plane)


func _legs_goal() -> float:
	if main._land >= 0:
		return 1.0 if (main._land_t > 0.12 if main._land_dir == 1 else main._land_t < 0.45) else 0.0
	return 1.0 if main.state == Main.S.PORT else 0.0


## A dash begun since the last frame kicks the fins of the side it pushes off from.
func _dash() -> void:
	if main.dash == null or main.dash.count == _dash_seen:
		return
	_dash_seen = main.dash.count
	var side: float = main.dash._roll # -1 left, 1 right, 0 ahead or a slip in a fold
	for f: String in FINS:
		var s := 1.0 if f.ends_with("_R") else -1.0
		if side == 0.0 or s != side:
			_snap[f][1] += FIN_SNAP * (0.55 if side == 0.0 else 1.0) * -s


func _pose(turn: float, power: float, fold: float, legs: float, dt: float) -> void:
	var on := clampf(power, 0.0, 1.0)
	for f: String in FINS:
		var snap := spring(_snap[f], 0.0, 15.0, 0.32, dt)
		# as rudders: all four push the tail the same way (the lower pair's span points down, so its sign turns over)
		var up := 1.0 if f.begins_with("FinUp") else -1.0
		_place(f, Basis(_span[f], (turn * FIN_TURN + snap * 0.9) * up), Vector3.ZERO)
	var wide := 1.0 + BELL_OPEN * (on - 0.45)
	for i in BELLS.size():
		var turned := Basis(Vector3.UP, turn * BELL_TURN) * Basis.from_scale(Vector3(wide, wide, 1.0))
		_place(BELLS[i], turned, Vector3(0, 0, BELL_BACK * on))
	for side: String in ["R", "L"]:
		var s := 1.0 if side == "R" else -1.0
		_place("Pod_" + side, Basis(), Vector3(POD_OUT * s, 0.0, POD_BACK) * fold)
		(_part["VentGlow_" + side] as Node3D).visible = fold > 0.02
		var open := clampf(fold, 0.0, 1.2) + 0.09 * (0.5 + 0.5 * sin(_t * 0.8)) * (1.0 - clampf(fold, 0.0, 1.0))
		_place("Louvre_" + side, Basis(), Vector3(0.94 * s * VENT_OUT, 0, 0.34 * VENT_OUT) * open + Vector3(0.34 * s, 0, 0.94) * VENT_ALONG * open)
		# (the keel doors swing out and up about their outer edges)
		_place("Door_" + side, Basis(Vector3.BACK, DOOR * s * _share(legs, 0.0, 0.55)), Vector3.ZERO)
	_place("Door_F", Basis(Vector3.RIGHT, -DOOR * _share(legs, 0.0, 0.55)), Vector3.ZERO)
	for l: String in LEGS:
		var down := _share(legs, 0.3, 1.0)
		(_part[l] as Node3D).visible = down > 0.01
		_place(l, Basis(), Vector3(0, -float(LEGS[l]) * down, 0))
	_bell_mat.emission_energy_multiplier = 0.35 + 1.5 * on + 0.8 * clampf(power - 1.0, 0.0, 1.0)
	_vent_mat.emission_energy_multiplier = 2.2 * clampf(fold, 0.0, 1.0)
	_carry_glow()


## x's place between a and b, eased.
func _share(x: float, a: float, b: float) -> float:
	return smoothstep(a, b, x) + maxf(0.0, x - 1.0)


func _place(n: String, turned: Basis, moved: Vector3) -> void:
	var r: Transform3D = _rest[n]
	(_part[n] as Node3D).transform = Transform3D(turned * r.basis, r.origin + moved)


## The engine glow's nozzles ride on the mouths (EngineGlow makes one child a nozzle, in NOZZLES' order).
func _carry_glow() -> void:
	var g := main.ship.glow
	if g == null or g.get_child_count() < BELLS.size():
		return
	var glb := get_parent().get_child(0) as Node3D
	for i in BELLS.size():
		var b := _part[BELLS[i]] as Node3D
		var pod := b.get_parent() as Node3D
		var now := pod.transform * b.transform
		var rest: Transform3D = (_rest[String(pod.name)] as Transform3D) * (_rest[BELLS[i]] as Transform3D)
		var d := now * rest.affine_inverse()
		(g.get_child(i) as Node3D).transform = Transform3D(d.basis.orthonormalized(), glb.transform * (d * NOZZLES[i]))


func _copy(to: Node) -> void:
	for n: String in _part:
		if n in _rest:
			var o := to.find_child(n, true, false) as Node3D
			if o != null:
				o.transform = (_part[n] as Node3D).transform
				o.visible = (_part[n] as Node3D).visible
