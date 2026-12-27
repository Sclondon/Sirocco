class_name ShipRig
extends Node
## Ships rebuilt with moving parts (the user, 2026-12-23: "Can you make the ship models way better, with moving parts",
## then "The paint looks fine do the other ships now"): one table a hull (HULLS), one script that moves them all.
## Each rebuilt hull has two files in assets/models/ships/, made by its tools/build_<glb>.py and tools/bake_<glb>.py, brought
## in by tools/ship_import.sh:
##   <glb>.glb      every moving part its own node on its own pivot: your ship, the viewers, a pirate in a fight
##   <glb>_far.glb  the same ship as one mesh (one draw), wearing <glb>.tres: lane traffic, traders, wrecks, pirates about
## Models.fleet(model) gives the one-mesh ship, Models.fleet_parts(model) the one with parts, at rest. The files the
## game flew before stay on disk, retired; `-- --old-ships` on a run flies them (for before-and-after pictures).
## The rig only reads the game (Main, the ship, the fold drive, the dash, the landing, the fight) and moves the model's
## own nodes. Hit box, muzzles, camera and the tow line's start come from the resting model, so nothing here moves them.
##
## THE TABLE. HULLS[model] = {
##   "glb": file name,
##   "bells": [part, ...]   the engine mouths, in the order of the hull's "nozzles" (Data): each engine glow rides on its own
##   "hide": {part: channel}  parts not drawn while that channel is at rest (stowed legs, a glow behind closed plates)
##   "glow": [[[part, ...], base, {channel: gain, ...}], ...]  parts whose lit texels follow the ship (base: at rest)
##   "flare": [[part, Vector3 place in it, channel, colour, size m, from], ...]  a soft light that swells with the channel
##   "muzzles": [Vector3, ...]  where your shots leave it (model metres, the guns run out; may be left out: the bow's corners)
##   "fight": true          a pirate flies it: its model with parts only while it fights (arm)
##   "box": AABB            the box the game plays with (hits, beam, height over the ground, the house hulls' fit), in model
##                          metres; left out: the resting model's own. For a model that replaces one of other proportions.
##   "whole": true          one file only, its parts always there (the highliner)
##   "moves": {part: [move, ...]} }
## A part "Fin_*" stands for Fin_R and Fin_L: write the move for the right one; the left one gets its mirror image, except on
## the odd channels (turn, snap), where both go the same way about (rudders). A move is one of
##   ["turn", channel, axis, radians, from, to]    about its pivot (axis a Vector3 in its parent's space, or "span": from
##                                                 the pivot to the part's middle, for blades)
##   ["slide", channel, Vector3 metres, from, to]
##   ["swell", channel, Vector3 share, from, to]   grown by this share of its size
##   ["spin", channel, axis, radians a second]     goes on turning, faster with the channel
##   ["whirl", channel, axis, radians a second]    the same, but home again when the channel rests (rings that must meet)
## from, to (may be left out): the part of the channel's way this move uses, eased: staggers parts that follow each other.
## A part may have any number of moves (they add up); its children ride with it.
## CHANNELS, each a damped spring, so any may run at once and none jumps:
##   turn    -1..1 the stick, right positive          power  0..1 the engines; boost 0..1 what a fold adds past full
##   fold    0..1 while space is folded               land   0..1 landing gear out (0 in flight)
##   snap    a kick at a dash that swings and settles, on the side it pushes off from
##   bay     0..1 while fighters are out or coming home
##   fire    0..1 while your guns fire                recoil  a kick at each shot (yours, or the pirate's it sits on)
##   attack  0..1 a pirate in a fight: 0.35 with you in reach, 1 on its run at you
##   apart   0..1 folding, and on until every whirl of the ship is home again (what must keep clear of them)
##   idle, idle2  0..1 slow breathing out of step with each other, still in a fold      on  always 1 (steady spins)
##   open, way, burn_f, burn_b  a highliner's: 1 its mouths open; 1 on its way; the engines at its bow and stern
##   near, ajar, shut          and what of it is drawn: near by; the shutters moving; shut
## Code-driven, not clips, because all of it answers the player live (Claude's pick; numbers too).

static var old := "--old-ships" in OS.get_cmdline_user_args()
static var show := {} # tools: channel -> value held, instead of what the game says

const HULLS := {
	# the Drifter: fins and engine mouths steer, the side hulls part in a fold, belly doors and three legs
	"dune_ship": {"glb": "drifter",
		"bells": ["BellUp_L", "BellUp_R", "BellLo_L", "BellLo_R"],
		"hide": {"Leg_F": "land", "Leg_*": "land", "VentGlow_*": "fold"},
		"glow": [[["BellUp_*", "BellLo_*"], 0.35, {"power": 1.5, "boost": 0.8}], [["VentGlow_*"], 0.0, {"fold": 2.2}]],
		"moves": {
			"FinUp_*": [["turn", "turn", "span", 0.32], ["turn", "snap", "span", 0.9]],
			"FinLo_*": [["turn", "turn", "span", -0.32], ["turn", "snap", "span", -0.9]],
			"BellUp_*": [["turn", "turn", Vector3.UP, 0.19], ["swell", "power", Vector3(0.07, 0.07, 0)], ["slide", "power", Vector3(0, 0, 0.05)]],
			"BellLo_*": [["turn", "turn", Vector3.UP, 0.19], ["swell", "power", Vector3(0.07, 0.07, 0)], ["slide", "power", Vector3(0, 0, 0.05)]],
			"Pod_*": [["slide", "fold", Vector3(0.2, 0, 0.26)]],
			# (the louvres lift 3 cm off the belt and slide 5 cm aft: over half a gap, so the glow behind shows between them)
			"Louvre_*": [["slide", "fold", Vector3(0.0452, 0, 0.0572)], ["slide", "idle", Vector3(0.0041, 0, 0.0051)]],
			"Door_*": [["turn", "land", Vector3.BACK, 1.75, 0.0, 0.55]],
			"Door_F": [["turn", "land", Vector3.RIGHT, -1.75, 0.0, 0.55]],
			"Leg_F": [["slide", "land", Vector3(0, -0.66, 0), 0.3, 1.0]],
			"Leg_*": [["slide", "land", Vector3(0, -0.505, 0), 0.3, 1.0]],
		}},
	# the Lancer: fins and mouths as the Drifter; the side hulls slide out along lit beams in a fold; firing, the rotary guns
	# come out of their wells and spin up and the light guns kick; four legs
	"twin_hull_gunship": {"glb": "lancer",
		"bells": ["BellUp_L", "BellUp_R", "BellLo_L", "BellLo_R"],
		"hide": {"LegA_*": "land", "LegB_*": "land", "VentGlow": "fold"},
		"glow": [[["BellUp_*", "BellLo_*"], 0.35, {"power": 1.5, "boost": 0.8}], [["VentGlow"], 0.0, {"fold": 1.8}]],
		"moves": {
			"FinUp_*": [["turn", "turn", "span", 0.34], ["turn", "snap", "span", 0.9]],
			"FinLo_*": [["turn", "turn", "span", -0.34], ["turn", "snap", "span", -0.9]],
			"BellUp_*": [["turn", "turn", Vector3.UP, 0.19], ["swell", "power", Vector3(0.07, 0.07, 0)], ["slide", "power", Vector3(0, 0, 0.05)]],
			"BellLo_*": [["turn", "turn", Vector3.UP, 0.19], ["swell", "power", Vector3(0.07, 0.07, 0)], ["slide", "power", Vector3(0, 0, 0.05)]],
			"Pod_*": [["slide", "fold", Vector3(0.19, 0, 0)], ["slide", "fold", Vector3(0, 0, 0.12), 0.4, 1.0], ["slide", "snap", Vector3(-0.05, 0, 0)]],
			"Barrel_*": [["slide", "fire", Vector3(0.075, 0, -0.05)], ["slide", "recoil", Vector3(0, 0, 0.05)], ["spin", "fire", Vector3.BACK, 26.0]],
			"Gun_*": [["slide", "fire", Vector3(-0.05, 0, -0.06)], ["slide", "recoil", Vector3(0, 0, 0.12)]],
			"DoorA_*": [["turn", "land", Vector3.BACK, 1.75, 0.0, 0.55]],
			"DoorB_*": [["turn", "land", Vector3.BACK, 1.75, 0.1, 0.65]],
			"LegA_*": [["slide", "land", Vector3(0, -0.592, 0), 0.3, 1.0]],
			"LegB_*": [["slide", "land", Vector3(0, -0.592, 0), 0.4, 1.0]],
		}},
	# the Veil: in a fold it opens like a flower, the gold-edged cowl off its back and the two domes out from a lit core;
	# the fins steer and spread, two guns come out of their slots, the lift domes light under it to land on three legs
	"bene_gesserit": {"glb": "veil",
		"bells": ["Bell"],
		"hide": {"LegF": "land", "LegB_*": "land", "VentGlow": "fold"},
		"glow": [[["Bell"], 0.4, {"power": 1.5, "boost": 0.8}], [["VentGlow"], 0.0, {"fold": 2.4}]],
		"flare": [["Hull", Vector3(0.4, -0.72, 0.85), "land", Color(0.25, 0.5, 1.0), 1.3, 0.05], ["Hull", Vector3(-0.4, -0.72, 0.85), "land", Color(0.25, 0.5, 1.0), 1.3, 0.05]],
		"moves": {
			"Cowl": [["slide", "fold", Vector3(0, 0.1, 0.06)], ["turn", "fold", Vector3.RIGHT, 0.2]],
			"Shell_*": [["turn", "fold", Vector3.BACK, -0.62, 0.15, 1.0], ["slide", "fold", Vector3(0.05, 0, 0), 0.0, 0.5]],
			"Fin_*": [["turn", "turn", Vector3.UP, 0.32], ["turn", "snap", Vector3.UP, 0.8], ["turn", "fold", Vector3.UP, 0.3], ["turn", "power", Vector3.BACK, -0.12]],
			"Gun_*": [["slide", "fire", Vector3(0.1, 0.02, -0.26)], ["slide", "recoil", Vector3(0, 0, 0.12)]],
			"Bell": [["turn", "turn", Vector3.UP, 0.17], ["swell", "power", Vector3(0.06, 0.06, 0)]],
			"LegF": [["slide", "land", Vector3(0, -0.346, 0), 0.2, 1.0]],
			"LegB_*": [["slide", "land", Vector3(0, -0.367, 0), 0.2, 1.0]],
		}},
	# the pirates': near you its jaw parts; on its run at you it drops on the lit maw, two guns run out of it, the hatches
	# lift off a pair on each wing pod, the turret on its back rises. Steering, the pods tip against each other
	"harkonnen": {"glb": "raider", "fight": true,
		"bells": ["BellUp_L", "BellUp_R", "BellLo_L", "BellLo_R"],
		"glow": [[["BellUp_*", "BellLo_*"], 0.5, {"power": 1.4}], [["Maw"], 0.9, {"attack": 2.6, "recoil": 1.0}]],
		"flare": [["Hull", Vector3(0, 0.12, -3.75), "attack", Color(1.0, 0.24, 0.05), 4.2, 0.3]],
		"moves": {
			"Jaw": [["turn", "attack", Vector3.RIGHT, -0.95], ["turn", "recoil", Vector3.RIGHT, -0.12], ["turn", "idle", Vector3.RIGHT, -0.03]],
			"MawGun": [["slide", "attack", Vector3(0, 0, -0.75), 0.4, 1.0], ["slide", "recoil", Vector3(0, 0, 0.25)]],
			"Turret": [["slide", "attack", Vector3(0, 0.2, 0), 0.1, 0.8], ["turn", "turn", Vector3.UP, -0.35]],
			"TurretGun": [["slide", "attack", Vector3(0, 0, -0.6), 0.4, 1.0], ["slide", "recoil", Vector3(0, 0, 0.2)]],
			"Pod_*": [["slide", "attack", Vector3(0.32, 0, -0.15)], ["turn", "turn", Vector3.RIGHT, 0.08]],
			"Hatch_*": [["turn", "attack", Vector3.BACK, 2.0, 0.15, 0.75]],
			"Gun_*": [["slide", "attack", Vector3(0.42, 0, -0.55), 0.45, 1.0], ["slide", "recoil", Vector3(0, 0, 0.25)]],
			"BellUp_*": [["turn", "turn", Vector3.UP, 0.19], ["swell", "power", Vector3(0.05, 0.05, 0)]],
			"BellLo_*": [["turn", "turn", Vector3.UP, 0.19], ["swell", "power", Vector3(0.05, 0.05, 0)]],
		}},
	# the Mantle: the outer wings fold down in a fold and flex in a turn, flaps roll it, the scoops over the engines open
	# with power, cargo doors for the fighters, and its two ramps when it lands (it stands on its keel pads)
	"flying_wing_dropship": {"glb": "mantle",
		"bells": ["Bell_L", "Bell_R"],
		"glow": [[["Bell_*"], 0.35, {"power": 1.5, "boost": 0.8}], [["Nac_*"], 0.0, {"power": 0.5, "fold": 1.8}]],
		"moves": {
			"Wing_*": [["turn", "fold", Vector3.BACK, -0.27], ["turn", "turn", Vector3.BACK, -0.05], ["turn", "idle", Vector3.BACK, 0.012]],
			"Flap_*": [["turn", "turn", Vector3(0.967, 0, -0.256), -0.38], ["turn", "snap", Vector3(0.967, 0, -0.256), -1.0],
				["turn", "land", Vector3(0.967, 0, -0.256), -0.5, 0.0, 0.5]],
			"Shut_*": [["turn", "power", Vector3(0.97, 0, 0.236), 0.13], ["turn", "fold", Vector3(0.97, 0, 0.236), 0.36]],
			"Bell_*": [["turn", "turn", Vector3.UP, 0.17], ["swell", "power", Vector3(0.06, 0.06, 0)], ["slide", "power", Vector3(0, 0, 0.05)]],
			"DoorA_*": [["turn", "bay", Vector3.BACK, 1.55], ["turn", "land", Vector3.BACK, 1.55, 0.25, 0.9]],
			"DoorB_*": [["turn", "bay", Vector3.BACK, 1.55], ["turn", "land", Vector3.BACK, 1.55, 0.35, 1.0]],
			"Ramp_F": [["turn", "land", Vector3.RIGHT, -0.52, 0.2, 1.0]],
			"Ramp_B": [["turn", "land", Vector3.RIGHT, 0.56, 0.2, 1.0]],
			"Brake": [["turn", "land", Vector3.RIGHT, -0.6, 0.0, 0.4], ["turn", "fold", Vector3.RIGHT, -0.3]],
		}},
	# the Regent: its sun turns slowly behind the bridge; in a fold the rays reach out and it spins up, the prow's two rails
	# part and the gaps between the bays light; eight bay doors, four legs
	"imperial": {"glb": "regent",
		"bells": ["BellU_L", "BellU_R", "BellD_L", "BellD_R"],
		"hide": {"LegF_*": "land", "LegB_*": "land"},
		"glow": [[["BellU_*", "BellD_*"], 0.35, {"power": 1.5, "boost": 0.8}], [["Core"], 0.0, {"fold": 5.0}],
			[["Sun", "SunA", "SunB"], 0.12, {"fold": 0.55, "idle": 0.05}]],
		"moves": {
			"Sun": [["spin", "on", Vector3.BACK, 0.1], ["spin", "fold", Vector3.BACK, 4.5], ["turn", "turn", Vector3.BACK, -0.35]],
			"SunA": [["swell", "fold", Vector3(0.14, 0.14, 0)]],
			"SunB": [["swell", "fold", Vector3(0.2, 0.2, 0), 0.2, 1.0]],
			"Rail_*": [["slide", "fold", Vector3(0.17, 0, -0.32)]],
			"BellU_*": [["turn", "turn", Vector3.UP, 0.17], ["swell", "power", Vector3(0.06, 0.06, 0)], ["slide", "power", Vector3(0, 0, 0.06)]],
			"BellD_*": [["turn", "turn", Vector3.UP, 0.17], ["swell", "power", Vector3(0.06, 0.06, 0)], ["slide", "power", Vector3(0, 0, 0.06)]],
			"DoorU_*": [["turn", "bay", Vector3.BACK, 1.9], ["turn", "land", Vector3.BACK, 1.9, 0.4, 1.0]],
			"DoorD_*": [["turn", "bay", Vector3.BACK, -1.9], ["turn", "land", Vector3.BACK, -1.9, 0.4, 1.0]],
			"LegF_*": [["slide", "land", Vector3(0, -0.67, 0), 0.1, 0.9]],
			"LegB_*": [["slide", "land", Vector3(0, -0.67, 0), 0.2, 1.0]],
		}},
	# the Barge, standing: the big side slabs and the cargo pods part in a fold and the fin rises; the fin is its rudder, the
	# keel gun looks where it turns; the grey door under the prow for the fighters, four legs
	"monolith_cruiser": {"glb": "barge",
		"bells": ["BellA", "BellB", "BellC"],
		"hide": {"LegF_*": "land", "LegB_*": "land", "VentGlow_*": "fold"},
		"glow": [[["BellA", "BellB", "BellC"], 0.35, {"power": 1.5, "boost": 0.8}], [["VentGlow_*"], 0.0, {"fold": 2.0}], [["Pod_*"], 0.0, {"fold": 1.8}]],
		"moves": {
			"Flank_*": [["slide", "fold", Vector3(0.36, 0, 0)]],
			"Pod_*": [["slide", "fold", Vector3(0.75, 0, 0), 0.15, 1.0]],
			"Fin": [["turn", "turn", Vector3.UP, 0.16], ["turn", "snap", Vector3.UP, 0.4], ["slide", "fold", Vector3(0, 0.3, 0)]],
			"Gun": [["turn", "turn", Vector3.UP, -0.28], ["turn", "idle", Vector3.UP, 0.05]],
			"Hatch": [["turn", "bay", Vector3.RIGHT, 1.5], ["turn", "land", Vector3.RIGHT, 1.1, 0.4, 1.0]],
			"BellA": [["turn", "turn", Vector3.UP, 0.15], ["swell", "power", Vector3(0.05, 0.05, 0)], ["slide", "power", Vector3(0, 0, 0.07)]],
			"BellB": [["turn", "turn", Vector3.UP, 0.15], ["swell", "power", Vector3(0.05, 0.05, 0)], ["slide", "power", Vector3(0, 0, 0.07)]],
			"BellC": [["turn", "turn", Vector3.UP, 0.15], ["swell", "power", Vector3(0.05, 0.05, 0)], ["slide", "power", Vector3(0, 0, 0.07)]],
			"LegF_*": [["slide", "land", Vector3(0, -0.52, 0), 0.1, 0.9]],
			"LegB_*": [["slide", "land", Vector3(0, -0.52, 0), 0.2, 1.0]],
		}},
	# ---- the great houses Karst, Sable and Astrel (rebuilt 2026-12-26; "house:<model>", their files beside the hulls') ----
	# Karst: the prow opens like a press in a fold, upper slabs up and lower ones down off a furnace; the two armoured
	# collars lift on their hinges with power, the stacks rise lit; the great gun runs out between the slabs; belly fins steer
	"house:karst": {"glb": "karst",
		"box": AABB(Vector3(-1.7945, -2.0816, -7.5047), Vector3(3.5905, 4.1597, 15.0075)), # (the first model's: play is unchanged)
		"bells": ["Bell_L", "Bell_R"],
		"hide": {"LegF_*": "land", "LegB_*": "land", "VentGlow_*": "fold"},
		"muzzles": [Vector3(0, 0, -8.1)],
		"glow": [[["Bell_*"], 0.4, {"power": 1.5, "boost": 0.8}], [["VentGlow_*"], 0.0, {"fold": 2.4}],
			[["Hull"], 0.8, {"power": 0.5, "fold": 1.2, "idle": 0.15}], [["Stack_*"], 0.6, {"power": 0.5, "fold": 2.0}]],
		"flare": [["Stack_R", Vector3(0, 0.62, 0), "fold", Color(1.0, 0.24, 0.05), 1.3, 0.3], ["Stack_L", Vector3(0, 0.62, 0), "fold", Color(1.0, 0.24, 0.05), 1.3, 0.3]],
		"moves": {
			"Upper_*": [["slide", "fold", Vector3(0.17, 0.3, 0)], ["turn", "fold", Vector3.BACK, -0.07], ["slide", "snap", Vector3(-0.04, 0, 0)]],
			"Lower_*": [["slide", "fold", Vector3(0.09, -0.2, 0), 0.15, 1.0]],
			"CowlA_*": [["turn", "power", Vector3.BACK, 0.06], ["turn", "fold", Vector3.BACK, 0.27], ["turn", "land", Vector3.BACK, 0.2, 0.3, 1.0]],
			"CowlB_*": [["turn", "power", Vector3.BACK, 0.06], ["turn", "fold", Vector3.BACK, 0.27, 0.25, 1.0], ["turn", "turn", Vector3.BACK, 0.08]],
			"Stack_*": [["slide", "fold", Vector3(0, 0.4, 0), 0.2, 1.0], ["slide", "idle", Vector3(0, 0.015, 0)], ["slide", "land", Vector3(0, -0.3, 0), 0.0, 0.6]],
			"Fin_*": [["turn", "turn", "span", 0.36], ["turn", "snap", "span", 0.9]],
			"Bell_*": [["turn", "turn", Vector3.UP, 0.17], ["swell", "power", Vector3(0.07, 0.07, 0)], ["slide", "power", Vector3(0, 0, 0.06)]],
			"Gun": [["slide", "fire", Vector3(0, 0, -0.85)], ["slide", "recoil", Vector3(0, 0, 0.35)]],
			"LegF_*": [["slide", "land", Vector3(0, -0.52, 0), 0.1, 0.9], ["swell", "land", Vector3(0, 0.8, 0), 0.3, 1.0]],
			"LegB_*": [["slide", "land", Vector3(0, -0.52, 0), 0.2, 1.0]],
		}},
	# Sable: the tower comes apart in a fold, its four pillars standing off a turning violet heart, every slot lit; flying
	# they slip past each other as it turns, the feet lean as rudders, the crown's spires breathe; it lands on splayed feet
	"house:sable": {"glb": "sable",
		"box": AABB(Vector3(-1.6433, -7.0024, -1.6446), Vector3(3.2862, 14.0038, 3.2917)), # (the first model's)
		"bells": ["Bell_L", "Bell_R"],
		"hide": {"VentGlow_*": "fold"},
		"muzzles": [Vector3(1.5, 0, -1.85), Vector3(-1.5, 0, -1.85)],
		"glow": [[["Bell_*"], 0.4, {"power": 1.5, "boost": 0.8}], [["Hull"], 1.7, {"power": 0.4, "fold": 2.6, "idle2": 0.4}],
			[["VentGlow_*"], 0.0, {"fold": 2.2}], [["Heart"], 0.6, {"fold": 2.0}]],
		"moves": {
			"PilF_*": [["slide", "fold", Vector3(0.34, 0.12, -0.34)], ["slide", "turn", Vector3(0, 0.13, 0)], ["slide", "idle", Vector3(0, 0.05, 0)], ["slide", "snap", Vector3(-0.07, 0, 0)]],
			"PilB_*": [["slide", "fold", Vector3(0.34, -0.12, 0.34), 0.12, 1.0], ["slide", "turn", Vector3(0, 0.13, 0)], ["slide", "idle2", Vector3(0, 0.05, 0)], ["slide", "snap", Vector3(-0.07, 0, 0)]],
			"FootF_*": [["turn", "turn", Vector3.BACK, 0.05], ["turn", "fold", Vector3(1, 0, 1), 0.1, 0.3, 1.0], ["turn", "land", Vector3(1, 0, 1), 0.2]],
			"FootB_*": [["turn", "turn", Vector3.BACK, 0.05], ["turn", "power", Vector3(-1, 0, 1), 0.03], ["turn", "fold", Vector3(-1, 0, 1), 0.1, 0.3, 1.0], ["turn", "land", Vector3(-1, 0, 1), 0.2]],
			"SpireF_*": [["slide", "idle2", Vector3(0, 0.05, 0)], ["slide", "fold", Vector3(0, 0.3, 0), 0.4, 1.0], ["slide", "land", Vector3(0, -0.35, 0)]],
			"SpireB_*": [["slide", "idle", Vector3(0, 0.05, 0)], ["slide", "fold", Vector3(0, 0.3, 0), 0.4, 1.0], ["slide", "land", Vector3(0, -0.35, 0)]],
			"Lance_*": [["slide", "fire", Vector3(0.13, 0, -0.42)], ["slide", "recoil", Vector3(-0.05, 0, 0.16)]],
			"Bell_*": [["turn", "turn", Vector3.UP, 0.15], ["swell", "power", Vector3(0.06, 0.06, 0)]],
			"Heart": [["spin", "on", Vector3.UP, 0.25], ["spin", "fold", Vector3.UP, 3.0]],
		}},
	# Astrel: in a fold the joints let go, the two inner rings draw in and all three tumble round the ball, which comes open
	# along its seams on a violet heart; flying, the cage leans into a turn while the ball looks ahead; a lens runs out of
	# the bow port to fire; two feet under the standing ring
	"house:astrel": {"glb": "astrel",
		"box": AABB(Vector3(-6.2361, -6.5, -5.5674), Vector3(12.4722, 13.0, 11.1348)), # (the first model's)
		"bells": ["Bell"],
		"hide": {"LegF": "land", "LegB": "land"},
		"muzzles": [Vector3(0, 0, -3.45)],
		"glow": [[["Bell"], 0.4, {"power": 1.5, "boost": 0.8}], [["Hull"], 0.5, {"power": 0.3, "fold": 2.2}], [["Eye"], 0.7, {"fire": 5.0, "recoil": 3.0}]],
		"flare": [["Eye", Vector3(0, 0, -2.6), "fire", Color(0.55, 0.42, 1.0), 1.6, 0.2]],
		"moves": {
			"RingA": [["whirl", "fold", Vector3.BACK, 1.7, 0.55, 1.0], ["turn", "turn", Vector3(0, 0.35, 1), -0.24], ["turn", "idle", Vector3(1, 0, 0.4), 0.025]],
			"RingB": [["swell", "apart", Vector3(-0.14, -0.14, -0.14), 0.0, 0.55], ["whirl", "fold", Vector3.UP, -2.2, 0.55, 1.0], ["turn", "turn", Vector3(0, 0.35, 1), -0.24], ["turn", "idle", Vector3(1, 0, 0.4), 0.025]],
			"RingC": [["swell", "apart", Vector3(-0.19, -0.19, -0.19), 0.0, 0.55], ["whirl", "fold", Vector3.RIGHT, 2.8, 0.55, 1.0], ["turn", "turn", Vector3(0, 0.35, 1), -0.24], ["turn", "idle", Vector3(1, 0, 0.4), 0.025]],
			"OctTF_*": [["slide", "fold", Vector3(0.2, 0.2, -0.2), 0.3, 1.0], ["slide", "fire", Vector3(0.05, 0.05, 0)]],
			"OctUF_*": [["slide", "fold", Vector3(0.2, -0.2, -0.2), 0.3, 1.0], ["slide", "fire", Vector3(0.05, -0.05, 0)]],
			"OctTB_*": [["slide", "fold", Vector3(0.2, 0.2, 0.2), 0.3, 1.0]],
			"OctUB_*": [["slide", "fold", Vector3(0.2, -0.2, 0.2), 0.3, 1.0]],
			"Eye": [["slide", "fire", Vector3(0, 0, -0.75)], ["slide", "recoil", Vector3(0, 0, 0.35)]],
			"Bell": [["turn", "turn", Vector3.UP, 0.17], ["swell", "power", Vector3(0.07, 0.07, 0)], ["slide", "power", Vector3(0, 0, 0.05)]],
			"LegF": [["slide", "land", Vector3(0, -0.7, 0), 0.1, 0.9]],
			"LegB": [["slide", "land", Vector3(0, -0.7, 0), 0.2, 1.0]],
		}},
	# ---- end of Karst, Sable and Astrel ----
	# ---- Corith, the Emperor's, and the highliner ----
	# Corith, the Emperor's (ships-others: Corith, the highliner): seen with its parts only while a patrol of his fights you.
	# The towers' tops rise off lit necks, bow first, twin guns run out of the two bow towers' doors, the wheel in its
	# gallery spins up and the ring under the wall comes down; that ring leans into a turn, the wheel always creeps round
	"house:corith": {"glb": "corith", "fight": true,
		"bells": ["Bell_L", "Bell_R"],
		"glow": [[["Bell_*"], 0.5, {"power": 1.4}], [["Drum"], 0.7, {"attack": 1.6, "recoil": 0.8}], [["Skirt"], 0.15, {"attack": 1.6}]],
		"flare": [["Hull", Vector3(0, -0.4, 0), "attack", Color(1.0, 0.78, 0.4), 8.5, 0.2]],
		"moves": {
			"CapF": [["slide", "attack", Vector3(0, 0.40, 0), 0.0, 0.6], ["slide", "idle", Vector3(0, 0.03, 0)], ["slide", "recoil", Vector3(0, 0.06, 0)]],
			"CapM": [["slide", "attack", Vector3(0, 0.40, 0), 0.2, 0.8], ["slide", "idle2", Vector3(0, 0.03, 0)]],
			"CapB": [["slide", "attack", Vector3(0, 0.40, 0), 0.4, 1.0], ["slide", "idle", Vector3(0, 0.03, 0)]],
			"Gun_*": [["slide", "attack", Vector3(0.23, 0, -0.71), 0.3, 1.0], ["slide", "recoil", Vector3(-0.06, 0, 0.2)]],
			"Drum": [["spin", "on", Vector3.UP, 0.12], ["spin", "attack", Vector3.UP, 1.4]],
			"Skirt": [["slide", "attack", Vector3(0, -0.34, 0)], ["turn", "turn", Vector3.BACK, 0.05], ["turn", "power", Vector3.RIGHT, 0.02]],
			"Bell_*": [["turn", "turn", Vector3.UP, 0.19], ["swell", "power", Vector3(0.06, 0.06, 0)]],
		}},
	# the highliner (Gates.tube, not a ship you fly): shutters close both mouths while it is on its way, sliding out of the
	# walls; the wheels in its wide gaps turn and light up; the engines burn at the end it flies away from. Built shut
	"spacing_guild": {"glb": "highliner", "whole": true,
		# (drawn: the hull; near, the wheels; the shutters as one when shut, singly only as they move; the fires near by.
		# Parked: 2 draws near, 1 far. On its way: 4 near, 2 far)
		"hide": {"Belt": "near", "DoorF0": "ajar", "DoorF1": "ajar", "DoorF2": "ajar", "DoorF3": "ajar", "DoorB0": "ajar", "DoorB1": "ajar",
			"DoorB2": "ajar", "DoorB3": "ajar", "Doors": "shut", "FireB": "burn_b", "FireF": "burn_f"},
		"glow": [[["Belt"], 0.55, {"way": 1.5}], [["FireB"], 0.0, {"burn_b": 2.4}], [["FireF"], 0.0, {"burn_f": 2.4}]],
		"moves": {
			"DoorF0": [["slide", "open", Vector3(2.42, 0, 0), 0.0, 0.75]],
			"DoorF1": [["slide", "open", Vector3(0, 2.42, 0), 0.25, 1.0]],
			"DoorF2": [["slide", "open", Vector3(-2.42, 0, 0), 0.0, 0.75]],
			"DoorF3": [["slide", "open", Vector3(0, -2.42, 0), 0.25, 1.0]],
			"DoorB0": [["slide", "open", Vector3(2.42, 0, 0), 0.0, 0.75]],
			"DoorB1": [["slide", "open", Vector3(0, 2.42, 0), 0.25, 1.0]],
			"DoorB2": [["slide", "open", Vector3(-2.42, 0, 0), 0.0, 0.75]],
			"DoorB3": [["slide", "open", Vector3(0, -2.42, 0), 0.25, 1.0]],
			"Belt": [["spin", "on", Vector3.BACK, -0.09], ["spin", "way", Vector3.BACK, -0.5]],
		}},
	# ---- end of Corith and the highliner ----
	# ---- house ships Ossuren, Rusk, Solenne (2026-12-26)
	# Ossuren's crescent: its ribs breathe, and in a fold the cage opens over a gold light while the horns run out and close in;
	# the horns steer, two guns run out under the back plates, three legs
	"house:ossuren": {"glb": "ossuren",
		"box": AABB(Vector3(-7.4976, -0.9926, -3.5348), Vector3(14.9937, 1.988, 7.069)), # (the first model's)
		"bells": ["Bell_L", "Bell_R", "BellC"],
		"hide": {"Leg_C": "land", "Leg_*": "land", "VentGlow": "fold"},
		"muzzles": [Vector3(4.55, 0, -1.8), Vector3(-4.55, 0, -1.8)],
		"glow": [[["Bell_*", "BellC"], 0.4, {"power": 1.5, "boost": 0.8}], [["VentGlow"], 0.0, {"fold": 2.4}], [["Hull"], 0.9, {"idle": 0.35, "fold": 1.0}]],
		"moves": {
			"Rib0": [["turn", "fold", Vector3.RIGHT, 0.62, 0.0, 0.7], ["turn", "idle", Vector3.RIGHT, 0.035]],
			"RibA_*": [["turn", "fold", Vector3(0.98, 0, -0.17), 0.60, 0.1, 0.8], ["turn", "idle", Vector3(0.98, 0, -0.17), 0.03]],
			"RibB_*": [["turn", "fold", Vector3(0.95, 0, -0.31), 0.55, 0.2, 0.9], ["turn", "idle2", Vector3(0.95, 0, -0.31), 0.03]],
			"RibC_*": [["turn", "fold", Vector3(0.90, 0, -0.44), 0.48, 0.3, 1.0], ["turn", "idle2", Vector3(0.90, 0, -0.44), 0.02]],
			"Horn_*": [["slide", "fold", Vector3(0.22, 0, -0.34)], ["turn", "fold", Vector3.UP, 0.20], ["turn", "turn", Vector3.UP, -0.12], ["turn", "snap", Vector3.UP, 0.35],
				["slide", "recoil", Vector3(-0.03, 0, 0.05)]],
			"Dorsal_*": [["turn", "fold", Vector3(0.75, 0, 0.66), -0.16, 0.1, 1.0], ["turn", "land", Vector3(0.75, 0, 0.66), -0.10, 0.0, 0.5]],
			"Gun_*": [["slide", "fire", Vector3(0, 0, -1.45)], ["slide", "recoil", Vector3(0, 0, 0.16)]],
			"Bell_*": [["turn", "turn", Vector3.UP, 0.17], ["swell", "power", Vector3(0.06, 0.06, 0)], ["slide", "power", Vector3(0, 0, 0.05)]],
			"BellC": [["turn", "turn", Vector3.UP, 0.17], ["swell", "power", Vector3(0.06, 0.06, 0)], ["slide", "power", Vector3(0, 0, 0.05)]],
			"Leg_C": [["slide", "land", Vector3(0, -0.59, 0), 0.2, 1.0]],
			"Leg_*": [["slide", "land", Vector3(0, -0.75, 0), 0.2, 1.0]],
		}},
	# Rusk's hauler: its eight ball tanks swivel their vents to steer and drift off the furnace in a fold, when the front drum's
	# shells part too; firing, the round hatch slides open and a rotary gun runs out; four long legs
	"house:rusk": {"glb": "rusk",
		"box": AABB(Vector3(-3.7598, -3.8936, -7.4951), Vector3(7.5141, 7.7602, 15.011)), # (the first model's)
		"bells": ["Bell_L", "Bell_R", "BellU", "BellD"],
		"hide": {"LegF_*": "land", "LegB_*": "land", "VentGlow": "fold"},
		"glow": [[["Bell_*", "BellU", "BellD"], 0.35, {"power": 1.5, "boost": 0.8}], [["VentGlow"], 0.0, {"fold": 2.0}],
			[["Core"], 0.9, {"power": 0.5, "idle": 0.25, "fold": 1.4}]],
		"muzzles": [Vector3(0, 0, -7.7)],
		"flare": [["Hull", Vector3(0, 0, -7.0), "fire", Color(1.0, 0.42, 0.12), 2.2, 0.3]],
		"moves": {
			"ShellU": [["slide", "fold", Vector3(0, 0.34, 0.0)]],
			"ShellD": [["slide", "fold", Vector3(0, -0.34, 0.0)]],
			"TankA_*": [["slide", "fold", Vector3(0.36, 0.26, -0.10), 0.0, 0.8], ["turn", "turn", Vector3.UP, 0.55], ["turn", "snap", Vector3.UP, 1.3], ["turn", "idle", Vector3.UP, 0.08]],
			"TankB_*": [["slide", "fold", Vector3(0.36, -0.26, -0.10), 0.1, 0.9], ["turn", "turn", Vector3.UP, 0.55], ["turn", "snap", Vector3.UP, 1.3], ["turn", "idle2", Vector3.UP, 0.08]],
			"TankC_*": [["slide", "fold", Vector3(0.34, 0.24, 0.14), 0.1, 0.9], ["turn", "turn", Vector3.UP, -0.45], ["turn", "snap", Vector3.UP, 1.3], ["turn", "idle2", Vector3.UP, -0.08]],
			"TankD_*": [["slide", "fold", Vector3(0.34, -0.24, 0.14), 0.2, 1.0], ["turn", "turn", Vector3.UP, -0.45], ["turn", "snap", Vector3.UP, 1.3], ["turn", "idle", Vector3.UP, -0.08]],
			"Door_*": [["slide", "fire", Vector3(0.80, 0, 0), 0.0, 0.5]],
			"Barrel": [["slide", "fire", Vector3(0, 0, -1.15), 0.3, 1.0], ["slide", "recoil", Vector3(0, 0, 0.14)], ["spin", "fire", Vector3.BACK, 24.0]],
			"Bell_*": [["turn", "turn", Vector3.UP, 0.17], ["swell", "power", Vector3(0.06, 0.06, 0)]],
			"BellU": [["turn", "turn", Vector3.UP, 0.17], ["swell", "power", Vector3(0.06, 0.06, 0)]],
			"BellD": [["turn", "turn", Vector3.UP, 0.17], ["swell", "power", Vector3(0.06, 0.06, 0)]],
			"LegF_*": [["slide", "land", Vector3(0, -2.45, 0), 0.1, 0.9]],
			"LegB_*": [["slide", "land", Vector3(0, -2.45, 0), 0.2, 1.0]],
		}},
	# Solenne's crown: its fourteen petals dip and lift to steer and close up from the nose in a fold, when the split tower parts
	# on its light; a lance runs out between the first two petals; it lands on the tower's foot, four prongs spread
	"house:solenne": {"glb": "solenne",
		"box": AABB(Vector3(-6.0042, -3.9663, -5.9828), Vector3(12.0033, 7.9372, 11.9705)), # (the first model's)
		"bells": ["Petal7_L", "Petal7_R"],
		"muzzles": [Vector3(0, 0, -6.4)],
		"glow": [[["Core"], 0.9, {"idle": 0.2, "power": 0.3, "fold": 1.5}]],
		"moves": {
			"Petal1_*": [["turn", "fold", Vector3(0.975, 0, 0.223), 0.78, 0.00, 0.65], ["turn", "turn", Vector3(0.975, 0, 0.223), -0.062], ["turn", "snap", Vector3(0.975, 0, 0.223), 0.22], ["turn", "idle", Vector3(0.975, 0, 0.223), 0.02]],
			"Petal2_*": [["turn", "fold", Vector3(0.782, 0, 0.623), 0.72, 0.05, 0.70], ["turn", "turn", Vector3(0.782, 0, 0.623), -0.102], ["turn", "snap", Vector3(0.782, 0, 0.623), 0.34], ["turn", "idle2", Vector3(0.782, 0, 0.623), 0.02]],
			"Petal3_*": [["turn", "fold", Vector3(0.434, 0, 0.901), 0.64, 0.10, 0.75], ["turn", "turn", Vector3(0.434, 0, 0.901), -0.130], ["turn", "snap", Vector3(0.434, 0, 0.901), 0.42], ["turn", "idle", Vector3(0.434, 0, 0.901), 0.02]],
			"Petal4_*": [["turn", "fold", Vector3(0.000, 0, 1.000), 0.52, 0.15, 0.80], ["turn", "turn", Vector3(0.000, 0, 1.000), -0.140], ["turn", "snap", Vector3(0.000, 0, 1.000), 0.45], ["turn", "idle2", Vector3(0.000, 0, 1.000), 0.02]],
			"Petal5_*": [["turn", "fold", Vector3(-0.434, 0, 0.901), 0.38, 0.20, 0.85], ["turn", "turn", Vector3(-0.434, 0, 0.901), -0.130], ["turn", "snap", Vector3(-0.434, 0, 0.901), 0.42], ["turn", "idle", Vector3(-0.434, 0, 0.901), 0.02]],
			"Petal6_*": [["turn", "fold", Vector3(-0.782, 0, 0.623), 0.24, 0.25, 0.90], ["turn", "turn", Vector3(-0.782, 0, 0.623), -0.102], ["turn", "snap", Vector3(-0.782, 0, 0.623), 0.34], ["turn", "idle2", Vector3(-0.782, 0, 0.623), 0.02]],
			"Petal7_*": [["turn", "fold", Vector3(-0.975, 0, 0.223), 0.06, 0.30, 0.95], ["turn", "turn", Vector3(-0.975, 0, 0.223), -0.062], ["turn", "snap", Vector3(-0.975, 0, 0.223), 0.22], ["turn", "idle", Vector3(-0.975, 0, 0.223), 0.02]],
			"Tower_*": [["slide", "fold", Vector3(0.15, 0.12, 0)]],
			"FootF_*": [["slide", "fold", Vector3(0.10, -0.12, -0.10)], ["turn", "land", Vector3(0.707, 0, 0.707), 0.20, 0.1, 1.0]],
			"FootB_*": [["slide", "fold", Vector3(0.10, -0.12, 0.10)], ["turn", "land", Vector3(-0.707, 0, 0.707), 0.20, 0.1, 1.0]],
			"Gun": [["slide", "fire", Vector3(0, 0, -2.7)], ["slide", "recoil", Vector3(0, 0, 0.25)]],
		}},
	# ---- (end of Ossuren, Rusk, Solenne)
	# ---- the house ships Vael, Rhime and Lirr (2026-12-26)
	# Vael: a fold opens it like a beetle, the wing cases lifting off the lit core, the nose and the chin parting; the tail is
	# its rudder and swings whole, its two halves gaping in a fold; guns out of the gap; it stands on three pebbles
	"house:vael": {"glb": "vael",
		"bells": ["Bell"],
		"muzzles": [Vector3(1.67, -0.41, -3.94), Vector3(-1.67, -0.41, -3.94)],
		"box": AABB(Vector3(-1.6271, -1.2666, -7.0072), Vector3(3.2527, 2.5372, 14.0098)), # (the first model's: the belly hangs 0.6 m under it)
		"hide": {},
		"glow": [[["Bell"], 0.5, {"power": 1.4, "boost": 0.8}], [["Hull", "Tail"], 1.3, {"power": 0.4, "fold": 1.3, "idle": 0.2, "recoil": 0.3}]],
		"moves": {
			"Nose": [["slide", "fold", Vector3(0, 0.12, -0.3)], ["turn", "fold", Vector3.RIGHT, 0.05]],
			"Chin": [["turn", "fold", Vector3.RIGHT, -0.08], ["slide", "fold", Vector3(0, -0.06, -0.2)], ["turn", "land", Vector3.RIGHT, -0.1, 0.4, 1.0], ["turn", "idle", Vector3.RIGHT, -0.006]],
			"Case_*": [["turn", "fold", Vector3.BACK, 0.5, 0.1, 1.0], ["turn", "fold", Vector3.UP, 0.13], ["slide", "fold", Vector3(0.16, 0.1, 0.05)],
				["slide", "snap", Vector3(-0.12, 0, 0)], ["slide", "idle", Vector3(0.012, 0.008, 0)]],
			"Tail": [["turn", "turn", Vector3.UP, 0.1], ["turn", "snap", Vector3.UP, 0.2], ["turn", "idle2", Vector3.UP, 0.012]],
			"TailUp": [["turn", "fold", Vector3.RIGHT, -0.07, 0.2, 1.0], ["turn", "power", Vector3.RIGHT, -0.012]],
			"TailLo": [["turn", "fold", Vector3.RIGHT, 0.08, 0.2, 1.0], ["turn", "power", Vector3.RIGHT, 0.014], ["turn", "land", Vector3.RIGHT, 0.05]],
			"Bell": [["turn", "turn", Vector3.UP, 0.1], ["swell", "power", Vector3(0.08, 0.08, 0)], ["slide", "power", Vector3(0, 0, 0.06)]],
			"Gun_*": [["slide", "fire", Vector3(0.3, 0, -0.5)], ["slide", "recoil", Vector3(0, 0, 0.22)]],
			"Foot_F": [["slide", "land", Vector3(0, -0.69, 0), 0.1, 0.9]],
			"Foot_*": [["slide", "land", Vector3(0, -0.46, 0), 0.2, 1.0]],
		}},
	# Rhime: the four bow slabs break apart on the light in a fold; the side decks bank it, the bridge is a turret looking where
	# it turns, its two prongs the guns; slow and heavy, four legs
	"house:rhime": {"glb": "rhime",
		"bells": ["Bell_L", "Bell_R"],
		"muzzles": [Vector3(0.31, 1.78, -0.35), Vector3(-0.31, 1.78, -0.35)],
		"hide": {"LegF_*": "land", "LegB_*": "land", "VentGlow": "fold"},
		"glow": [[["Bell_*"], 0.45, {"power": 1.4, "boost": 0.8}], [["VentGlow"], 0.0, {"fold": 2.0}], [["Hull"], 1.1, {"power": 0.3, "fold": 0.9, "idle": 0.15}],
			[["Prongs"], 0.8, {"fire": 1.4, "recoil": 1.2}]],
		"moves": {
			"Top_*": [["slide", "fold", Vector3(0.36, 0.22, -0.2)], ["turn", "fold", Vector3.UP, -0.03], ["slide", "snap", Vector3(-0.05, 0, 0)]],
			"Keel_*": [["slide", "fold", Vector3(0.32, -0.24, -0.08), 0.15, 1.0], ["turn", "fold", Vector3.UP, -0.045, 0.15, 1.0]],
			"Wing_*": [["turn", "turn", Vector3.BACK, 0.09], ["turn", "snap", Vector3.BACK, 0.2], ["turn", "fold", Vector3.BACK, 0.16], ["turn", "land", Vector3.BACK, -0.06], ["turn", "idle", Vector3.BACK, 0.008]],
			"TailU_*": [["slide", "fold", Vector3(0.12, 0.06, 0.22)], ["turn", "turn", Vector3.UP, 0.03]],
			"Bridge": [["turn", "turn", Vector3.UP, -0.42], ["turn", "idle2", Vector3.UP, 0.05]],
			"Prongs": [["slide", "fire", Vector3(0, 0, -0.42)], ["slide", "recoil", Vector3(0, 0, 0.3)]],
			"Bell_*": [["turn", "turn", Vector3.UP, 0.15], ["swell", "power", Vector3(0.05, 0.05, 0)], ["slide", "power", Vector3(0, 0, 0.07)]],
			"LegF_*": [["slide", "land", Vector3(0, -1.06, 0), 0.1, 0.9]],
			"LegB_*": [["slide", "land", Vector3(0, -1.42, 0), 0.2, 1.0]],
		}},
	# Lirr: in a fold the four crystals rise out of their cradles and blaze, front to back, and the copper ribs lift like gills;
	# the ribs and the stern's flaps steer, the domes lift off a lance each while it fires
	"house:lirr": {"glb": "lirr",
		"bells": ["Bell_L", "Bell_R", "BellC"],
		"muzzles": [Vector3(1.84, 0.3, -0.6), Vector3(-1.84, 0.3, -0.6)],
		"hide": {"LegF_*": "land", "LegB_*": "land"},
		"glow": [[["Bell_*", "BellC"], 0.5, {"power": 1.4, "boost": 0.8}], [["CrysA", "CrysB"], 0.4, {"fold": 1.6, "fire": 0.6, "recoil": 0.9, "idle": 0.35}],
			[["CrysC", "CrysD"], 0.4, {"fold": 1.6, "power": 0.3, "idle2": 0.35}], [["Gun_*"], 0.6, {"recoil": 2.5}]],
		"moves": {
			"CrysA": [["slide", "fold", Vector3(0, 0.3, -0.12), 0.0, 0.7], ["slide", "recoil", Vector3(0, 0, 0.12)]],
			"CrysB": [["slide", "fold", Vector3(0, 0.32, 0), 0.12, 0.82], ["slide", "idle", Vector3(0, 0.02, 0)]],
			"CrysC": [["slide", "fold", Vector3(0, 0.36, 0), 0.24, 0.94], ["slide", "idle2", Vector3(0, 0.02, 0)]],
			"CrysD": [["slide", "fold", Vector3(0, 0.26, 0.05), 0.3, 1.0]],
			"Ribs_*": [["turn", "fold", Vector3.BACK, 0.2, 0.1, 1.0], ["turn", "turn", Vector3.BACK, 0.07], ["turn", "snap", Vector3.BACK, 0.22], ["turn", "power", Vector3.BACK, 0.03]],
			"RibsB_*": [["turn", "fold", Vector3.BACK, 0.16, 0.25, 1.0], ["turn", "idle", Vector3.BACK, 0.012]],
			"Bow_*": [["slide", "fold", Vector3(0.1, 0.04, -0.14)]],
			"BowLo_*": [["slide", "fold", Vector3(0.12, -0.1, -0.06), 0.1, 1.0]],
			"Flap_*": [["turn", "turn", Vector3(0.0, 0.0, 1.0), -0.07], ["turn", "land", Vector3.BACK, 0.12], ["turn", "fold", Vector3.BACK, 0.1]],
			"Dome_*": [["turn", "fire", Vector3.RIGHT, 0.28], ["slide", "fire", Vector3(0, 0.14, 0.06)], ["turn", "recoil", Vector3.RIGHT, 0.05]],
			"Gun_*": [["slide", "fire", Vector3(0, 0.05, -0.75)], ["slide", "recoil", Vector3(0, 0, 0.3)]],
			"Bell_*": [["turn", "turn", Vector3.UP, 0.16], ["swell", "power", Vector3(0.05, 0.05, 0)], ["slide", "power", Vector3(0, 0, 0.06)]],
			"BellC": [["turn", "turn", Vector3.UP, 0.16], ["swell", "power", Vector3(0.05, 0.05, 0)], ["slide", "power", Vector3(0, 0, 0.06)]],
			"LegF_*": [["slide", "land", Vector3(0, -1.0, 0), 0.1, 0.9]],
			"LegB_*": [["slide", "land", Vector3(0, -1.24, 0), 0.2, 1.0]],
		}},
	# ---- (end of Vael, Rhime and Lirr)
	# ---- the house ships Nacre, Verdane and Aurelline
	# Nacre: in a fold the coils on its flanks stand out turn by turn, winding as they go, off the lit drum inside; the gills down
	# the prow ripple with it and lean into a turn, the prow's two slabs part on its throat, which lights when it fires
	"house:nacre": {"glb": "nacre",
		"box": AABB(Vector3(-4.177, -3.535, -7.515), Vector3(8.337, 7.061, 15.021)), # (the first model's: play is unchanged)
		"muzzles": [Vector3(0, 0, -7.6)],
		"bells": ["Bell_L", "Bell_R", "Bell_C"],
		"hide": {"LegF": "land", "LegB_*": "land"},
		"glow": [[["Bell_*", "Bell_C"], 0.5, {"power": 1.4, "boost": 0.8}], [["Whorl_*", "Coil_*", "Hub_*"], 0.85, {"fold": 1.0, "idle": 0.25}],
			[["Throat"], 0.6, {"fold": 1.5, "fire": 2.4, "idle2": 0.3}]],
		"flare": [["Throat", Vector3(0, 0, -1.25), "fire", Color(1.0, 0.35, 0.6), 2.6, 0.1]],
		"moves": {
			"Whorl_*": [["slide", "fold", Vector3(0.62, 0, 0)], ["turn", "fold", Vector3.RIGHT, 0.2], ["slide", "idle", Vector3(0.05, 0, 0)]],
			"Coil_*": [["slide", "fold", Vector3(0.5, 0, 0), 0.15, 1.0], ["turn", "fold", Vector3.RIGHT, 0.3, 0.1, 1.0], ["slide", "idle", Vector3(0.04, 0, 0)]],
			"Hub_*": [["slide", "fold", Vector3(0.36, 0, 0), 0.3, 1.0], ["turn", "fold", Vector3.RIGHT, 0.5, 0.2, 1.0], ["slide", "idle", Vector3(0.03, 0, 0)]],
			"GillA_*": [["slide", "fold", Vector3(0.34, 0, 0.1), 0.0, 0.7], ["slide", "turn", Vector3(0.12, 0, 0)], ["slide", "idle", Vector3(0.03, 0, 0)]],
			"GillB_*": [["slide", "fold", Vector3(0.34, 0, 0.1), 0.3, 1.0], ["slide", "turn", Vector3(0.12, 0, 0)], ["slide", "idle2", Vector3(0.03, 0, 0)]],
			"JawU": [["turn", "fold", Vector3.RIGHT, 0.10], ["turn", "fire", Vector3.RIGHT, 0.06], ["turn", "recoil", Vector3.RIGHT, 0.05]],
			"JawD": [["turn", "fold", Vector3.RIGHT, -0.10], ["turn", "fire", Vector3.RIGHT, -0.06], ["turn", "recoil", Vector3.RIGHT, -0.05]],
			"Throat": [["slide", "fire", Vector3(0, 0, -0.3)], ["slide", "recoil", Vector3(0, 0, 0.2)]],
			"VaneU_*": [["turn", "turn", Vector3.RIGHT, 0.12], ["turn", "snap", Vector3.RIGHT, 0.3], ["turn", "fold", Vector3.RIGHT, -0.17]],
			"VaneD_*": [["turn", "turn", Vector3.RIGHT, 0.12], ["turn", "snap", Vector3.RIGHT, 0.3], ["turn", "fold", Vector3.RIGHT, 0.17], ["turn", "land", Vector3.RIGHT, 0.12]],
			"Bell_*": [["turn", "turn", Vector3.UP, 0.14], ["swell", "power", Vector3(0.05, 0.05, 0)]],
			"Bell_C": [["turn", "turn", Vector3.UP, 0.14], ["swell", "power", Vector3(0.05, 0.05, 0)]],
			"LegF": [["turn", "land", Vector3.RIGHT, 1.605, 0.0, 0.9]],
			"LegB_*": [["slide", "land", Vector3(0, -1.15, 0), 0.2, 1.0]],
		}},
	# Verdane: in a fold its husks lift off beside the garden, one pair after the other, over rows of green light; four engines on
	# gimbals, the wedges at the stern roll it, two light guns slide out of the belt, the belly opens for its two fighters
	"house:verdane": {"glb": "verdane",
		"box": AABB(Vector3(-2.841, -2.092, -7.485), Vector3(5.675, 4.183, 14.988)), # (the first model's)
		"muzzles": [Vector3(1.8, 0, -5.95), Vector3(-1.8, 0, -5.95)],
		"bells": ["BellU_L", "BellU_R", "BellD_L", "BellD_R"],
		"hide": {"LegF": "land", "LegB_*": "land", "VentGlow": "fold"},
		"glow": [[["BellU_*", "BellD_*"], 0.5, {"power": 1.3, "boost": 0.8}], [["VentGlow"], 0.0, {"fold": 2.4}]],
		"moves": {
			"PetalA_*": [["turn", "fold", Vector3.BACK, -0.62, 0.0, 0.75], ["slide", "fold", Vector3(0.12, 0, 0)], ["turn", "snap", Vector3.BACK, 0.1]],
			"PetalB_*": [["turn", "fold", Vector3.BACK, -0.62, 0.25, 1.0], ["slide", "fold", Vector3(0.12, 0, 0)]],
			"Door_*": [["turn", "bay", Vector3.BACK, 1.05], ["turn", "land", Vector3.BACK, 0.2, 0.4, 1.0]],
			"Fin_*": [["turn", "turn", Vector3.RIGHT, 0.2], ["turn", "snap", Vector3.RIGHT, 0.6], ["slide", "fold", Vector3(0.16, 0, 0)]],
			"Gun_*": [["slide", "fire", Vector3(0.2, 0, -0.42)], ["slide", "recoil", Vector3(0, 0, 0.18)]],
			"BellU_*": [["turn", "turn", Vector3.UP, 0.17], ["swell", "power", Vector3(0.05, 0.05, 0)], ["slide", "power", Vector3(0, 0, 0.05)], ["turn", "land", Vector3.RIGHT, -0.25]],
			"BellD_*": [["turn", "turn", Vector3.UP, 0.17], ["swell", "power", Vector3(0.05, 0.05, 0)], ["slide", "power", Vector3(0, 0, 0.05)], ["turn", "land", Vector3.RIGHT, -0.25]],
			"LegF": [["slide", "land", Vector3(0, -1.3, 0), 0.1, 0.9]],
			"LegB_*": [["slide", "land", Vector3(0, -1.3, 0), 0.2, 1.0]],
		}},
	# Aurelline: a bird. The wings beat slowly as it cruises, flex in a turn and sweep back into a dart in a fold, when the
	# shoulders slide apart on a lit core; flaps in the gold edge roll it, the red plates under the engines trim it
	"house:aurelline": {"glb": "aurelline",
		"box": AABB(Vector3(-7.048, -1.421, -7.504), Vector3(14.096, 2.827, 15.003)), # (the first model's)
		"muzzles": [Vector3(0.96, 0, -4.7), Vector3(-0.96, 0, -4.7)],
		"bells": ["BellC_L", "BellB_L", "BellA_L", "BellA_R", "BellB_R", "BellC_R"],
		"hide": {"LegF": "land", "LegB_*": "land", "VentGlow": "fold"},
		"glow": [[["BellA_*", "BellB_*", "BellC_*"], 0.45, {"power": 1.3, "boost": 0.8}], [["VentGlow"], 0.0, {"fold": 2.0}]],
		"moves": {
			"Wing_*": [["turn", "fold", Vector3.UP, -0.27], ["turn", "fold", Vector3.BACK, -0.09], ["turn", "idle", Vector3.BACK, 0.055], ["turn", "turn", Vector3.BACK, -0.05],
				["turn", "snap", Vector3.BACK, -0.16], ["turn", "land", Vector3.BACK, 0.06]],
			"Flap_*": [["turn", "turn", Vector3(0.88, 0, -0.47), -0.3], ["turn", "snap", Vector3(0.88, 0, -0.47), -0.8], ["turn", "land", Vector3(0.88, 0, -0.47), -0.45, 0.0, 0.5]],
			"Cowl_*": [["slide", "fold", Vector3(0.05, 0.05, 0.42)]],
			"Lip_*": [["turn", "power", Vector3.RIGHT, 0.10], ["turn", "turn", Vector3.RIGHT, 0.12], ["turn", "land", Vector3.RIGHT, 0.45]],
			"Gun_*": [["slide", "fire", Vector3(0.12, 0, -0.75)], ["slide", "recoil", Vector3(0, 0, 0.22)]],
			"BellA_*": [["turn", "turn", Vector3.UP, 0.15], ["swell", "power", Vector3(0.05, 0.05, 0)]],
			"BellB_*": [["turn", "turn", Vector3.UP, 0.15], ["swell", "power", Vector3(0.05, 0.05, 0)]],
			"BellC_*": [["turn", "turn", Vector3.UP, 0.15], ["swell", "power", Vector3(0.05, 0.05, 0)]],
			"LegF": [["slide", "land", Vector3(0, -1.2, 0), 0.1, 0.9]],
			"LegB_*": [["slide", "land", Vector3(0, -1.2, 0), 0.2, 1.0]],
		}},
	# ---- (end of Nacre, Verdane and Aurelline)
}

const TUBE_NEAR := 900.0 # a highliner further than this (as seen: through a mouth too) drops its wheels and fires,
const TUBE_SHUT := 1800.0 # and further than this its shutters: a few pixels
const SNAP := 12.0 # the kick a dash gives (a second)
const ODD := ["turn", "snap"]

var main: Main
var raider: Pirate # the pirate it sits on (null: the player's ship)
var _tube_was: Array = [] # (its channels at the last pose)
var tube := {} # the highliner it sits on (Gates.gates' row), or {}
var _row := {}
var _part := {} # part name -> Node3D
var _rest := {} # part name -> its resting transform
var _moves := {} # part name -> its moves, made ready (_ready_move)
var _glow: Array = [] # [material, base, gains]
var _flare: Array = [] # [sprite, channel, from, size]
var _nozzle: Array = [] # [part, its place at rest in the model], in the glow's order
var _t := 0.0
var _dash_seen := 0
var _cool := 0.0
var _away := 0.0 # how far the ship's whirls still are from home, 0..1 (channel apart)
var _hot := 0.0 # s since the last shot, counted down
# springs: [place, speed]
var _s := {"turn": [0.0, 0.0], "power": [0.0, 0.0], "fold": [0.0, 0.0], "land": [0.0, 0.0], "attack": [0.0, 0.0],
	"recoil": [0.0, 0.0], "bay": [0.0, 0.0], "fire": [0.0, 0.0]}
var _snap := {"R": [0.0, 0.0], "L": [0.0, 0.0], "C": [0.0, 0.0]}


## The rebuilt hull's row for a fleet model name, {} when the model is still the old one.
static func row(model: String) -> Dictionary:
	return {} if old else HULLS.get(model, {})


## Where the player's next shot leaves hull h's model, in the world: the row's muzzle on that side (1 right, -1 left; one
## in the middle serves both). `at` unchanged when the row has none. Shots fly and hit on the ship's own plane, so
## only the place along and across is the gun's, never its height.
static func muzzle(h: int, model: Node3D, side: float, at: Vector3) -> Vector3:
	var places: Array = row(String(Data.HULLS[h]["model"])).get("muzzles", [])
	if places.is_empty() or model == null:
		return at
	var best: Vector3 = places[0]
	for p: Vector3 in places:
		if p.x * side > best.x * side:
			best = p
	var ship := model.get_parent() as Node3D
	var up := ship.global_basis.y.normalized()
	var from := model.global_transform * (best * Models.hull_fit(h))
	return from - up * (from - ship.global_position).dot(up)


## A model with parts as it stands with no rig (the viewers, the start's choice): what the table hides is hidden.
static func rest(root: Node3D, model: String) -> Node3D:
	root.set_meta("hull", model)
	for key: String in row(model).get("hide", {}):
		for n: String in _names(key):
			var p := root.find_child(n, true, false) as Node3D
			if p != null:
				p.visible = false
	return root


static func _names(key: String) -> Array:
	return [key.replace("*", "R"), key.replace("*", "L")] if key.contains("*") else [key]


## Gives the player's hull its rig when the model has moving parts (Main.refit_ship). Nothing otherwise.
static func fit(m: Main) -> void:
	var model := m.ship.model
	if model == null or model.has_node("Rig") or not model.has_meta("hull"):
		return
	_add(m, model, m.ship.glow)


## A pirate in a fight changes to its model with parts, and gets its rig (Main._step_pirates calls it for each, each
## frame: it returns at once when there is nothing to do). Nothing for other ships.
static func arm(m: Main, p: Pirate) -> void:
	var model := p.model
	if model == null or not model.has_meta("one") or model.has_node("Rig"):
		return
	var key := String(model.get_meta("one"))
	if not row(key).has("fight"):
		return
	var was := model.get_child(0) as Node3D
	var parts := Models.fleet_parts(key)
	var glb := parts.get_child(0)
	parts.remove_child(glb)
	parts.free()
	for mi: MeshInstance3D in glb.find_children("*", "MeshInstance3D", true, false):
		mi.set_surface_override_material(0, (was.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).get_active_material(0)) # (its side's tint)
	model.remove_child(was)
	was.queue_free()
	model.add_child(glb)
	model.move_child(glb, 0)
	model.remove_meta("one")
	model.set_meta("hull", key)
	_add(m, model, p.glow).raider = p


## A highliner's model gets its rig (Gates.build). Nothing for the old model.
static func fit_tube(m: Main, model: Node3D, g: Dictionary) -> void:
	if model.has_meta("hull"):
		_add(m, model, null).tube = g


static var _kept := {} # glb -> its scene with parts, held


## Holds a pirates' hull's parts ready (Models.fleet, when one is made far off).
static func keep(r: Dictionary) -> void:
	if not _kept.has(r["glb"]):
		_kept[r["glb"]] = load("res://assets/models/ships/%s.glb" % r["glb"])


static func _add(m: Main, model: Node3D, g: EngineGlow) -> ShipRig:
	var r := ShipRig.new()
	r.name = "Rig"
	r.main = m
	r.process_priority = 5 # (after Main has flown the ship and set its glow)
	r._row = row(String(model.get_meta("hull")))
	model.add_child(r)
	r._setup(model.get_child(0), g)
	return r


func _setup(glb: Node, g: EngineGlow) -> void:
	for n: Node3D in glb.find_children("*", "Node3D", true, false):
		_part[String(n.name)] = n
		_rest[String(n.name)] = n.transform
	for key: String in _row["moves"]:
		for n: String in _names(key):
			if key.contains("*") and _row["moves"].has(n):
				continue # (a name written out wins over its "_*" row)
			if not _part.has(n):
				push_error("ShipRig: no part %s in %s" % [n, _row["glb"]])
				continue
			var list: Array = []
			for mv: Array in _row["moves"][key]:
				list.append(_ready_move(mv, n, n.ends_with("_L")))
			_moves[n] = list
	for gl: Array in _row.get("glow", []):
		var names: Array = []
		for key: String in gl[0]:
			names.append_array(_names(key))
		_glow.append([_own_glow(names), gl[1], gl[2]])
	for f: Array in _row.get("flare", []):
		var sp := Fx.sprite("glow", f[3], f[4])
		sp.position = f[1]
		sp.visible = false
		(_part[f[0]] as Node3D).add_child(sp)
		_flare.append([sp, f[2], f[5], f[4]])
	var bells: Array = _row.get("bells", [])
	for i in mini(bells.size(), g.get_child_count() if g != null else 0):
		_nozzle.append([bells[i], (g.get_child(i) as Node3D).position])


## A move as _pose reads it, mirrored for a left part: [kind, channel, vector, amount, from, to (-1: no window), angle so far].
func _ready_move(mv: Array, n: String, left: bool) -> Array:
	var kind := String(mv[0])
	var odd := ODD.has(String(mv[1]))
	var v := Vector3.ZERO
	var k := 1.0
	var at := 3
	if kind == "turn" or kind == "spin" or kind == "whirl":
		k = float(mv[3])
		at = 4
		if mv[2] is Vector3:
			v = (mv[2] as Vector3).normalized()
			if left:
				v = Vector3(v.x, -v.y, -v.z) * (-1.0 if odd else 1.0)
		else: # "span": already the left blade's own, so its mirror turn is the other way about
			v = (_part[n] as MeshInstance3D).get_aabb().get_center().normalized()
			if left and not odd:
				k = -k
	else:
		v = mv[2]
		if left and kind == "slide":
			v = Vector3(-v.x, v.y, v.z) * (-1.0 if odd else 1.0)
	return [kind, String(mv[1]), v, k, float(mv[at]) if mv.size() > at else 0.0,
		float(mv[at + 1]) if mv.size() > at + 1 else -1.0, 0.0]


## One material of their own for these parts, so their glow can follow the ship (the same setup, so the same program).
func _own_glow(names: Array) -> StandardMaterial3D:
	var m: StandardMaterial3D
	for n: String in names:
		if not _part.has(n):
			continue
		var mi := _part[n] as MeshInstance3D
		if m == null:
			m = (mi.get_active_material(0) as StandardMaterial3D).duplicate() as StandardMaterial3D
		mi.set_surface_override_material(0, m)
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
	var dt := minf(delta, 0.1)
	_t += dt
	if not tube.is_empty() and not (get_parent() as Node3D).is_visible_in_tree():
		return
	var c := {"on": 1.0, "attack": 0.0, "recoil": 0.0, "fold": 0.0, "land": 0.0, "bay": 0.0, "fire": 0.0}
	if not tube.is_empty():
		if not _read_tube(c):
			return
	elif raider != null:
		if not is_instance_valid(raider) or raider.model != get_parent():
			return
		_read_raider(c, dt)
	else:
		if main.ship == null or main.ship.model != get_parent():
			return
		_read_player(c, dt)
	var still := 1.0 - clampf(c.fold, 0.0, 1.0)
	c.idle = (0.5 + 0.5 * sin(_t * 0.8)) * still
	c.idle2 = (0.5 + 0.5 * sin(_t * 0.53 + 2.0)) * still
	for s: String in ["R", "L", "C"]:
		c["snap" + s] = spring(_snap[s], 0.0, 15.0, 0.32, dt)
	if tube.is_empty():
		for k: String in show:
			c[k] = show[k]
	c.apart = maxf(c.fold, _away)
	_pose(c, dt)
	if raider == null and tube.is_empty():
		var ghost: Ship = main.gates.get("_ghost") if main.gates != null else null
		if ghost != null and ghost.visible and ghost.model != null and ghost.model.get_child_count() > 0:
			_copy(ghost.model.get_child(0)) # (the half of the ship past a tube's plane)


func _read_player(c: Dictionary, dt: float) -> void:
	var ship := main.ship
	var flying := main.state == Main.S.FLY
	var folding := flying and main.fold != null and main.fold.busy()
	c.turn = spring(_s.turn, clampf(ship.steer, -1.0, 1.0) if flying else 0.0, 11.0, 0.85, dt)
	_engines(c, ship.glow.power if flying else 0.0, dt)
	c.fold = spring(_s.fold, 1.0 if folding else 0.0, 8.5 if folding else 6.0, 0.72, dt)
	c.land = spring(_s.land, _land_goal(), 9.0, 0.9, dt)
	c.bay = spring(_s.bay, 1.0 if main.wing != null and not (main.wing.out.is_empty() and main.wing._going.is_empty()) else 0.0, 7.0, 0.85, dt)
	if ship.cooldown > _cool + 0.05: # (a shot has just gone off: the wait for the next is set)
		_s.recoil[1] += 9.0
		_hot = maxf(0.5, ship.cooldown + 0.15)
	_cool = ship.cooldown
	_hot -= dt
	c.fire = spring(_s.fire, 1.0 if _hot > 0.0 and flying else 0.0, 9.0, 0.9, dt)
	c.recoil = spring(_s.recoil, 0.0, 18.0, 0.6, dt)
	if main.dash != null and main.dash.count != _dash_seen:
		_dash_seen = main.dash.count
		var side: float = main.dash._roll # -1 left, 1 right, 0 ahead or a slip in a fold
		if side >= 0.0:
			_snap.R[1] -= SNAP * (0.55 if side == 0.0 else 1.0)
		if side <= 0.0:
			_snap.L[1] -= SNAP * (0.55 if side == 0.0 else 1.0)
		_snap.C[1] -= SNAP * side


## False when nothing about it has changed and it is too far to see its wheels turn: nothing to pose.
func _read_tube(c: Dictionary) -> bool:
	var d := float(tube.get("seen", 0.0))
	c.open = float(tube.get("open", 1.0))
	var burn := float(tube.get("burn", 0.0))
	c.way = maxf(float(tube.get("lit", 0.0)), burn)
	var bow_first := (tube.get("dir", tube["axis"]) as Vector3).dot(tube.get("look", tube["axis"])) >= 0.0
	c.burn_b = burn if bow_first else 0.0
	c.burn_f = 0.0 if bow_first else burn
	for k: String in show:
		c[k] = show[k]
	c.near = 1.0 if d < TUBE_NEAR else 0.0
	c.ajar = 1.0 if c.open > 0.005 and c.open < 0.995 else 0.0
	c.shut = 1.0 if c.open <= 0.005 and d < TUBE_SHUT else 0.0
	c.burn_b *= c.near
	c.burn_f *= c.near
	var now := [c.near, c.ajar, c.shut, c.open, c.burn_b, c.burn_f]
	if c.near == 0.0 and now == _tube_was:
		return false
	_tube_was = now
	return true


func _engines(c: Dictionary, goal: float, dt: float) -> void:
	var power := spring(_s.power, clampf(goal, 0.0, 2.0), 7.0, 1.0, dt)
	c.power = clampf(power, 0.0, 1.0)
	c.boost = clampf(power - 1.0, 0.0, 1.0)


func _land_goal() -> float:
	if main._land >= 0:
		return 1.0 if (main._land_t > 0.12 if main._land_dir == 1 else main._land_t < 0.45) else 0.0
	return 1.0 if main.state == Main.S.PORT else 0.0


func _read_raider(c: Dictionary, dt: float) -> void:
	c.turn = spring(_s.turn, clampf(-raider._bank / 0.4, -1.0, 1.0), 9.0, 0.85, dt)
	_engines(c, raider.glow.power, dt)
	var goal := 0.0
	if not raider.leaving and main.pirates.has(raider) and raider.position.distance_to(main.ship.position) < 300.0:
		goal = 0.35
		var fight: Fight = main.lanes.piracy.fight if main.lanes != null and main.lanes.piracy != null else null
		var ro: Dictionary = fight._roles.get(raider, {}) if fight != null else {}
		if String(ro.get("state", "")) == "run":
			goal = 1.0
		var cd := float(ro.get("cd", 0.0))
		if cd > _cool + 0.3: # (its gun has just gone off: the wait for the next is set)
			_s.recoil[1] += 14.0
		_cool = cd
	c.attack = spring(_s.attack, goal, 6.5, 0.75, dt)
	c.recoil = spring(_s.recoil, 0.0, 16.0, 0.6, dt)


func _pose(c: Dictionary, dt: float) -> void:
	var away := 0.0
	for n: String in _moves:
		var r: Transform3D = _rest[n]
		var side := n.right(1) if n.ends_with("_R") or n.ends_with("_L") else "C"
		var turned := Basis()
		var grown := Vector3.ONE
		var moved := Vector3.ZERO
		for mv: Array in _moves[n]:
			var x: float = c["snap" + side] if mv[1] == "snap" else c[mv[1]]
			if mv[5] >= 0.0: # (eased over its share of the way; a spring's overshoot kept)
				x = smoothstep(mv[4], mv[5], x) + maxf(0.0, x - 1.0)
			match mv[0]:
				"turn":
					turned = turned * Basis(mv[2], mv[3] * x)
				"spin":
					mv[6] = wrapf(mv[6] + mv[3] * x * dt, -PI, PI)
					turned = turned * Basis(mv[2], mv[6])
				"whirl": # (a spin that comes home the short way as its channel lets go)
					mv[6] = wrapf(mv[6] + mv[3] * x * dt, -PI, PI) * exp(-5.0 * dt * clampf(1.0 - x, 0.0, 1.0))
					away = maxf(away, absf(mv[6]))
					turned = turned * Basis(mv[2], mv[6])
				"slide":
					moved += mv[2] * x
				"swell":
					grown += mv[2] * x
		(_part[n] as Node3D).transform = Transform3D(turned * Basis.from_scale(grown) * r.basis, r.origin + moved)
	_away = smoothstep(0.015, 0.2, away)
	for key: String in _row.get("hide", {}):
		var out: bool = c[_row["hide"][key]] > 0.02
		for n: String in _names(key):
			if _part.has(n):
				(_part[n] as Node3D).visible = out
	for g: Array in _glow:
		var e: float = g[1]
		for k: String in g[2]:
			e += g[2][k] * clampf(c[k], 0.0, 1.2)
		(g[0] as StandardMaterial3D).emission_energy_multiplier = e
	for f: Array in _flare:
		var on := smoothstep(f[2], 1.0, c[f[1]]) + 0.35 * clampf(c.recoil, 0.0, 1.0) * float(c[f[1]] > f[2])
		(f[0] as Node3D).visible = on > 0.02
		(f[0] as Node3D).scale = Vector3.ONE * maxf(on, 0.01) * f[3]
	_carry_glow()


## The engine glow's nozzles ride on the mouths (EngineGlow makes one child a nozzle).
func _carry_glow() -> void:
	if _nozzle.is_empty():
		return
	var g: EngineGlow = main.ship.glow if raider == null else raider.glow
	if g == null or g.get_child_count() < _nozzle.size():
		return
	var glb := get_parent().get_child(0) as Node3D
	for i in _nozzle.size():
		var now := Transform3D()
		var was := Transform3D()
		var p := _part[_nozzle[i][0]] as Node3D
		while p != null and p != glb:
			now = p.transform * now
			was = (_rest[String(p.name)] as Transform3D) * was
			p = p.get_parent() as Node3D
		var d := now * was.affine_inverse()
		(g.get_child(i) as Node3D).transform = Transform3D(d.basis.orthonormalized(), glb.transform * (d * (_nozzle[i][1] as Vector3)))


func _copy(to: Node) -> void:
	for n: String in _moves:
		var o := to.find_child(n, true, false) as Node3D
		if o != null:
			o.transform = (_part[n] as Node3D).transform
	for key: String in _row.get("hide", {}):
		for n: String in _names(key):
			var o := to.find_child(n, true, false) as Node3D
			if o != null and _part.has(n):
				o.visible = (_part[n] as Node3D).visible
