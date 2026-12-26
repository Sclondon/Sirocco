class_name Main
extends Node3D
## Sirocco (placeholder name): fly between planets, trade, upgrade, survive encounters; a run lasts
## RunState.DAYS days and the score is net worth. Flight is on the plane y = 0 with a chase camera.

enum S { TITLE, FLY, PORT, POPUP, MAP, END }

const DAY_SECONDS := 4.0 # seconds of flight per day

var state := S.TITLE
var run: RunState
var ship: Ship
var cam: Camera3D
var hud: Hud
var talk: TalkBox # the encounter box (scripts/ui/talk_box.gd), made on first use
var _talk_lift := 0.0 # 0..1: how far the chase camera has tipped to keep the ship above the open encounter box
var planets: Array[Node3D] = [] # what is drawn: shrunk toward its star when far (see _scale_systems)
var stars: Array[Node3D] = []
var star_lights: Array[OmniLight3D] = []
var sys_scale: Array[float] = []
# Distant systems are drawn shrunk about their star and grow to true size as the ship nears (the user,
# 2026-12-20). Game logic always uses the true places (Data.planet_pos); only the drawing shrinks.
# Stronger since 2026-12-20 (the user: "more pronounced, they should just look like a star point from a
# distance"): far systems shrink to a speck and are swapped for one glowing point.
var shrink_near := 650.0 # at or inside this distance from a star, its system is true size
var shrink_far := 1400.0 # at or beyond this, it is drawn at shrink_min
var shrink_min := 0.04
# One system at a time (the user, 2026-12-22: "there should only ever be 1 solar system active at 1 time"): each
# system owns a zone round its star (sys_zone: its share of the gap to every neighbour, by their reaches,
# less zone_slack, at most point_far), zones never touch, and only the system whose zone holds the ship is a place
# (active_system); every other is its star point. Its shrink is squeezed into its zone (_zone), so it is a point by
# the zone's edge. Through the live gate mouth the far system is drawn too (view only, gate_view).
var active_system := -1
var gate_view := -1
var sys_zone: Array[float] = []
var zone_slack := 40.0
var _zones_gated := false # zones were built with the gates' ends in them
var _zones_laned := false # ... and the stations
var sys_outer: Array[float] = [] # how far a system's own things reach from its star: planets, and its capital's station
var map_load_ms := 0.0 # how long the last system's maps took to load (the arrival hitch)
# the next system's maps are loaded a few a frame while it is still a star point (the web build has no threads, so
# a background load would still stop the frame): held here until it opens, so opening it reads them from memory
var prefetch_margin := 450.0 # starts this far before a zone's edge (and within prefetch_gate of a gate to it)
var prefetch_gate := 1200.0
var prefetch_in_systems := false # also while another system is open (smooths overlapping pairs like Ossuren-Sol, ~+17 MB peak)
var _prefetch_sys := -1
var _prefetch := {} # path -> the loaded texture, held
var _prefetch_old := {} # the last target's, held one frame more: when it opens this frame its maps are put on after this runs
var _prefetch_queue: Array[String] = []
var _prefetch_from := Vector3.INF # where the ship was last frame (how fast it closes decides how many load a frame)
# planet maps by drawn size (Models.set_detail): a map W texels wide gives W / PI texels across a disc's middle, so
# a tier holds a texel a pixel up to W / PI pixels across (small 81, mid 163); a body asks for the next tier in the
# background from detail_up of that and puts it on when loaded, and steps back under detail_down of it
var detail_up := 0.8
var detail_down := 0.55
var _detail_wait := {} # planet -> [tier, its map paths still loading]
var _maps_fresh := {} # planets whose maps came on this frame: their size is put on at once, not loaded behind
var point_far := 1500.0 # at or beyond this, a system is only a glowing point
var point_size := 0.06 # the point's width as a share of its distance from the camera (a steady size on screen)
var system_points: Array[MeshInstance3D] = []
# Inside a system too, the star and planets are drawn smaller the further they are from the ship, by less
# than whole systems shrink (the user, 2026-12-20: "the resizing aspect for within a solar system for the star
# and other planets, though to a smaller degree"). Each body shrinks about its own true centre, so docking,
# orbits and markers still line up. Distances are from the ship to the body's surface. Numbers Claude's.
var body_near := 80.0 # at or inside this, a planet is true size (docking is within 70 of the surface)
var body_far := 450.0 # at or beyond this, it is drawn at body_min
var body_min := 0.45 # (0.15 until the user, 2026-12-21: "they change size too noticeably")
# Stars have their own, steepest curve (the user, 2026-12-20: "the sun's shouldnt look so close and huge unless
# its a very close planet", then "The stars need to get extremely big as you approach, so they need the strongest
# scaling fake"): small from every planet, swelling past true size as you fly at the star itself. The drawn size is
# star_min + (star_big - star_min) x (1 - t)^star_pow, t going 0..1 from star_near to star_far (ship to the star's
# TRUE surface, so the curve never feeds on itself). Ships stop at the drawn surface (_star_stop).
var star_near := 20.0 # at or inside this, a star is drawn at star_big
var star_far := 420.0 # at or beyond this, it is drawn at star_min
# Toned down (the user, 2026-12-21: "they change size too noticeably"): was 0.12 / 1.8 / 5, a 15x swing; now ~3x.
var star_min := 0.4
var star_big := 1.25 # the largest a star is drawn, times its true size (Data.STAR_CLEAR_K keeps planets clear of it)
var star_pow := 3.0 # how steep: higher keeps it small longer, then swells it later and faster
# A star's orbit catches only on purpose (the user, 2026-12-21: "Stars are too easy to orbit ... you can
# accidentally leave a planet and get sucked into its star"): its catch is star_catch over its surface (planets
# keep orbit_reach), only with the nose within star_catch_aim degrees of the star, never in the first
# star_catch_wait seconds after leaving an orbit, and never while within twice a planet's reach of its surface.
var star_catch := 14.0
var star_catch_aim := 35.0
var star_catch_wait := 4.0
var _since_leave := 99.0
# Orbit (the user, 2026-12-20: "Once you get into the orbit of the of a planet you should be able to fly around
# it", "And then you can leave the planet to return to the interstellar medium", then "The orbit movement doesnt
# work, you should be able to fly over all points north pole south pole etc."). Within orbit_reach of a planet's
# surface the ship flies over it as a sphere (Ship.sphere): the stick turns the nose about the planet's radius and
# the throttle carries it along the surface, so it reaches the poles and the far side; the stick's up/down climbs
# and dives (between ship_pad and orbit_reach) and the height is held when let go. The ship's up and the camera's
# turn from the world's up to the radius as it arrives (the planet's curve fills the lower view), and back as it
# leaves (the leave button, or climbing out past orbit_reach): out and away from the star, eased down to y = 0.
# Numbers Claude's picks.
var orbit_reach := 28.0 # capture, from a planet's surface (the user: "The transition zone to orbit is too far out"; was
# 70); a star's is this times its drawn radius / 60 (body_reach). Also the dock key's reach from the plane.
var orbit_alt := 1.2 # on arrival the ship settles this far over the cloud tops, times the hull's size
var orbit_climb := 22.0 # world units a second at full stick up or down
var orbit_transit_time := 1.7 # seconds for the flydown into orbit and the same swoop out (one curve, played either way:
# the user, "The transition to orbit needs to be way faster", "The orbit entrance needs to be just like the exit",
# then "the ship needs a smooth flydown animarion it feels too abrupt")
var orbit_entry_lat := 30.0 # degrees: over the flydown a soft drift (added to the player's own flying, not a set path)
# carries the ship this far up over the body's northern face, so its up turns less than settling on the equator would
# (Claude's pick; was a forced 45 until the user's "You shouldn't lose control of the ship when transitioning")
var _edge_alt := 0.0 # the height the swoop runs between orbit and the plane: where the ship met the orbit / leaves it
# The ship's drawn size runs on ONE curve from the ground to open space (FlightScale.k: landed, orbit, space), so
# the orbit flydown, landing and lift-off never jump at the joins (the user, 2026-12-22: "you should get smaller when
# you go into orbit mode", then "a leaving the planet animation where the ships grow from tiny size, and a
# atmosphere entry one where they get small and land"). The camera keeps its distance, so the ship is smaller on
# screen; collision, engine glows and the hit box go with the model.
var ship_draw_k := 1.0 # what that comes to this frame
var title_view: Node = null # the title's live scene (scripts/ui/title_view.gd): drives the camera on the title
var land_time := 2.5 # seconds for the drop from orbit to the city, and for the lift-off back up (a tap skips)
var _land := -1 # the planet being landed on or lifted off from, -1 when neither
var _land_dir := 0 # 1 landing, -1 lifting off
var _land_t := 0.0
var _land_from := Vector3.ZERO # landing: the way up over the spot the drop began from (unit)
var _land_to := Vector3.ZERO # landing: the way up over the ground the docked view looks at, the crest overhead (PortView)
var _landed := false # docked on a planet's surface (drawn at the curve's ground end)
var _land_fx: MeshInstance3D # heat glow on the way through the air, or a dust puff on an airless world
var _land_trail: Node3D # with air, a heat trail streaming up behind the falling ship (bright engines on the way up)
var _land_wisps: Array[MeshInstance3D] = [] # on a world with clouds, two wisps sweep past the lens (children of the camera)
var _land_spot: MeshInstance3D # the landing spot's light (and on the way up, the engines' bright point), steady on screen
var _land_fade := 1.0 # a gas giant has no ground: the ship fades into the cloud tops (times its drawn size)
var orbit_cam_back := 16.0 # the orbit camera: how far behind the ship (portrait; times the hull's size)
var orbit_cam_up := 15.0 # how far over it, along the body's radius
var orbit_cam_pitch := 30.0 # how far it looks down, degrees (landscape: 10 less, lower and further back). Close to the
# cruise camera (20 back, 19 up, ~23 degrees), so arriving barely moves the view (the user: "changes the camera angle too much")
# Bodies the ship can orbit are numbered planets first (0 .. planets.size() - 1), then stars (planets.size() + s).
var orbit_body := -1 # the body whose orbit the ship is in, or -1
var orbit_planet := -1 # orbit_body when it is a planet, or -1
var orbit_star := -1 # the star (system number) when orbit_body is a star, or -1
var _ride := -1 # the body the ship rides in sphere mode (arriving, riding and leaving), or -1
var _leaving := -1 # the body being left (no hold, nose turned outward) until back on the plane
var _just_left := -1 # the body just left: its orbit does not catch the ship again until it is out of reach
var _orbit_t := 0.0 # 0 on the plane .. 1 riding the body; eases the ship's up and the camera's
var _hold := 0.0 # the height over the surface the ship keeps in orbit
var _hold_goal := 0.0 # where the hold is easing to (the arrival height until the player climbs or dives)
var planet_k: Array[float] = [] # each planet's drawn size (system shrink times its own)
var star_k: Array[float] = [] # each star's drawn size
var galaxy: Galaxy
var galaxy_depth := 25.0 # how far below the flight plane the galaxy's TOP lies (2400, 650, 220 mid-plane before; the user: "just below the movement plane")
var galaxy_bright := 1.0
var pirates: Array[Pirate] = []
var bullets: Array = []
var wing: Wing # the carrier's fighters (scripts/wing.gd)
var _beam := 1.0 # the hull's cross-section radius as drawn (ship_beam)
var _half := Vector3.ONE * 3.0 # the hull's half width, height and length as drawn (ship_half)
var _hull_box := AABB() # the hull model's box in model metres (hits_ship)
var derelicts: Array[Node3D] = []
var docked_at := -1
var near_planet := -1
var course := -1
## The route the star chart set (MapUI): gate passages to make first, each {entry, mid, exit}, and, when the place is
## not a planet (a destination, a station), its point as course_goal (course is then -1). course_point() says where
## to steer now; it drops a passage once the ship is through and the goal once it is reached.
var course_via: Array[Dictionary] = []
var course_goal := Vector3.INF
var next_encounter := 0.0 # unused since encounters are met in the world (Traffic); kept for old tools
var rng := RandomNumberGenerator.new()
var bot := false
var best := 0
var shake := 0.0
# The chase camera trails the ship's turns and speed changes a little (the user, 2026-12-21: "the camera should lag a
# bit behind movements"): how long it takes to catch up, in seconds (a time constant: after it, about two thirds of
# the way). 0: locked to the ship. Over a planet the orbit camera blends it out.
var cam_lag := 0.3
# How far the cruise chase camera looks down, degrees (sideways 10 less). The user, 2026-12-23: "The camera needs to
# be a tad more top down as well" (it was about 23.4: 20 back, 19 up, looking 24 ahead). Raised and tilted, not moved
# away: the camera keeps its distance from the ship and the ship its place on screen (CAM_DIST, CAM_BELOW), so only
# the angle changes; the horizon sits about a quarter down a phone held upright. Close to orbit's 30, so the swoop
# into orbit turns the view less.
var cam_pitch := 33.0
const CAM_DIST := [27.59, 24.17] # (portrait, sideways) the camera's distance from the ship, times the hull factor
# Degrees the ship is drawn below the view's centre, upright. 20.1 put it ~62% down a phone; 3 puts it about half way
# down, so the hand towed in a line behind it hangs below it down to the console (the coordinator, 2026-12-23, after
# the user's "Your hand should be towed in a line behind you"). Sideways it stays CAM_BELOW_WIDE.
var cam_below := 3.0
const CAM_BELOW_WIDE := 11.0
var _cam_f := Vector3.ZERO # the heading the camera follows: the ship's, eased by cam_lag
var _title_angle := 0.0
var _bot_wait := 0.0
var _ship_kind := 0
var traders: Array[Node3D] = [] # passing trader ships (looks only; the deal is the card)
var fold: FoldDrive # the long-distance drive and its wake (scripts/fold_drive.gd)
var dash: Dash # the swipe dash / dodge (scripts/dash.gd)
var traffic: Traffic # pirates, traders and wrecks out in the world (scripts/traffic.gd)
var wonders: Wonders # black hole, pulsar, nebulae, comets between the systems (scripts/wonders.gd)
var gates: Gates # the Wheel gates, portals between far systems (scripts/gates.gd)
var lanes: Lanes # trade routes, convoys, patrols, stations and satellites (scripts/lanes.gd)
var station_dock: StationDock # docking at a wheel station and the docked view (scripts/station_dock.gd), made on first use


func _ready() -> void:
	rng.randomize()
	bot = bot or OS.get_cmdline_user_args().has("--bot")
	_add_inputs()
	_build_world()
	wing = Wing.new()
	wing.main = self
	add_child(wing)
	hud = Hud.new()
	add_child(hud)
	hud.setup(self)
	fold = FoldDrive.new()
	fold.main = self
	add_child(fold)
	dash = Dash.new()
	dash.main = self
	add_child(dash)
	traffic = Traffic.new()
	traffic.main = self
	add_child(traffic)
	gates = Gates.new()
	gates.main = self
	add_child(gates)
	gates.build()
	lanes = Lanes.new()
	lanes.main = self
	add_child(lanes)
	lanes.build()
	_load_best()
	show_title()
	if bot:
		start_run()
	_title_drawn()


## Tells the page (web/shell.html) the title is on the screen: it fades its loading screen out.
func _title_drawn() -> void:
	if not OS.has_feature("web"):
		return
	for i in 3:
		await RenderingServer.frame_post_draw
	JavaScriptBridge.eval("window.siroccoDrawn && window.siroccoDrawn()", true)


# ---------------------------------------------------------------- setup

func _key(action: String, keys: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for k in keys:
		var e := InputEventKey.new()
		e.physical_keycode = k
		InputMap.action_add_event(action, e)


func _add_inputs() -> void:
	_key("turn_left", [KEY_A, KEY_LEFT])
	_key("turn_right", [KEY_D, KEY_RIGHT])
	_key("throttle_up", [KEY_W, KEY_UP])
	_key("throttle_down", [KEY_S, KEY_DOWN])
	_key("fire", [KEY_SPACE])
	_key("dock", [KEY_E, KEY_ENTER])
	_key("map", [KEY_M, KEY_TAB])
	_key("launch", [KEY_L])
	_key("climb", [KEY_R, KEY_PAGEUP]) # (over a body: climb and dive; the stick flies the ship now)
	_key("dive", [KEY_C, KEY_PAGEDOWN])
	_key("dev", [KEY_F1])


func _build_world() -> void:
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var pm := PanoramaSkyMaterial.new()
	pm.panorama = load("res://assets/sky/sky.png") # baked by tools/bake_sky.gd: nebulae, far galaxies, stars
	sky.sky_material = pm
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.6, 0.45, 0.35)
	e.ambient_light_energy = 0.5
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.glow_enabled = true
	e.glow_intensity = 0.5
	we.environment = e
	add_child(we)

	# one star and light per solar system; a faint far light keeps ships readable between systems
	for s in Data.SYSTEMS.size():
		var col: Color = Data.SYSTEMS[s]["col"]
		var st := Models.star(s)
		st.position = Data.system_pos(s)
		add_child(st)
		stars.append(st)
		sys_scale.append(1.0)
		star_k.append(1.0)
		var light := OmniLight3D.new()
		star_lights.append(light)
		light.omni_range = Data.system_reach(s) * 1.8
		light.omni_attenuation = 0.4
		light.light_energy = 2.2
		light.light_color = col.lerp(Color.WHITE, 0.3)
		light.position = Data.system_pos(s)
		add_child(light)
	var far := DirectionalLight3D.new()
	far.light_energy = 0.35
	far.light_color = Color(1.0, 0.85, 0.7)
	far.rotation_degrees = Vector3(-50, 30, 0)
	far.light_cull_mask = 1 # ships only: planets are on layer 2 and lit by their star (it tinted their dark side warm)
	add_child(far)

	for i in Data.PLANETS.size():
		var pl := Models.planet(i)
		pl.position = Data.planet_pos(i)
		add_child(pl)
		planets.append(pl)
		planet_k.append(1.0)

	ship = Ship.new()
	ship.setup(Models.hull_ship(0), Models.hull_engine(0))
	add_child(ship)
	ship.hide()

	cam = Camera3D.new()
	cam.near = 0.5
	cam.far = 16000.0 # reaches across the galaxy below from the title view
	add_child(cam)
	cam.position = Vector3(0, 900, 1800)
	cam.look_at(Vector3.ZERO)

	_build_galaxy()
	_build_system_points()
	wonders = Wonders.new()
	add_child(wonders)
	wonders.build(self)
	_scale_systems()


## A spiral galaxy of single stars under the plane, its core under the middle of the map (scripts/galaxy.gd).
## The old baked-picture layers (assets/galaxy/galaxy.png, galaxy_stars.png) are retired, unused.
func _build_galaxy() -> void:
	galaxy = Galaxy.new()
	galaxy.rotation.y = 0.6
	add_child(galaxy)
	galaxy.build()
	set_galaxy(galaxy_depth, galaxy_bright)


## depth: how far below the plane the galaxy's mid-plane lies; bright: 0 gone, 1 as baked.
func set_galaxy(depth: float, bright: float) -> void:
	galaxy_depth = depth
	galaxy_bright = bright
	galaxy.place(depth)
	galaxy.set_bright(bright)


## One glowing point per system, standing in for it from far off (the user, 2026-12-20: "they should just look
## like a star point from a distance"). Same baked glow as the galaxy's stars, tinted the star's colour.
func _build_system_points() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	for s in Data.SYSTEMS.size():
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.billboard_keep_scale = true
		m.albedo_texture = load(Galaxy.GLOW_PATH)
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		m.disable_fog = true
		var mi := MeshInstance3D.new()
		mi.mesh = quad
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Data.system_pos(s)
		add_child(mi)
		system_points.append(mi)


## Draw each system shrunk about its star by how far it is from the ship (or the camera on the title):
## true size inside shrink_near, shrink_min beyond shrink_far, eased in between. Toward point_far a glowing
## point fades in over it; beyond point_far only the point is drawn (planets, star and light hidden).
func _scale_systems() -> void:
	var from := ship.position if ship != null and ship.visible else Vector3(cam.position.x, 0.0, cam.position.z)
	if sys_zone.is_empty() or (gates != null and not _zones_gated) or (lanes != null and not _zones_laned):
		_build_zones()
	active_system = system_zone_at(from)
	gate_view = gates.view_system() if gates != null else -1
	_prefetch_step(from)
	var only: int = title_view.only_world() if title_view != null else -1 # (the title draws one world, alone)
	for s in Data.SYSTEMS.size():
		var c := Data.system_pos(s)
		var d := gates.seen(from, c) if gates != null else from.distance_to(c) # (through a gate's mouth too)
		stars[s].position = c
		star_lights[s].position = c
		var zn := _zone(s)
		var t := clampf((zn.y - d) / maxf(zn.y - zn.x, 1.0), 0.0, 1.0)
		t = t * t * (3.0 - 2.0 * t)
		var k := lerpf(clampf(shrink_min, 0.001, 1.0), 1.0, t)
		sys_scale[s] = k
		# the active system is drawn even past its zone's edge (at a gate end: tiny, then growing); the system through the
		# live gate mouth is drawn too, so the view through it is right and its maps are in before you come out
		var whole := s == active_system or s == gate_view
		var p := smoothstep(lerpf(zn.x, zn.z, 0.5), zn.z, d) if whole else 1.0
		var pt := system_points[s]
		pt.position = c
		pt.visible = p > 0.0
		pt.scale = Vector3.ONE * cam.global_position.distance_to(c) * point_size
		if p != float(pt.get_meta("p", -1.0)):
			pt.set_meta("p", p)
			(pt.material_override as StandardMaterial3D).albedo_color = (Data.SYSTEMS[s]["col"] as Color) * (2.5 * p)
		if whole != bool(stars[s].get_meta("maps_on", false)) or (whole and only != int(stars[s].get_meta("only", -1))): # its planets' maps: loaded only while it is a place
			stars[s].set_meta("maps_on", whole)
			stars[s].set_meta("only", only)
			var t0 := Time.get_ticks_usec()
			for i in planets.size():
				if Data.planet_system(i) == s:
					var on := whole and (only < 0 or i == only)
					if on and planets[i].has_meta("shown"):
						continue # (its maps are on: the title's world, as its sisters come)
					planets[i].set_meta("shown", true if on else null)
					Models.set_maps(planets[i], on)
					if on:
						_maps_fresh[i] = true # (its size is picked at once this frame: _map_detail)
			if whole:
				map_load_ms = (Time.get_ticks_usec() - t0) / 1000.0
		if not whole: # a point only: nothing else of it is drawn or worked out
			if stars[s].visible:
				stars[s].visible = false
				star_lights[s].visible = false
			continue
		var sc := star_curve(s, d)
		var close := 0.0
		if _ride == planets.size() + s: # riding it: held at the size it had where the ship met it (a fixed surface)
			close = orbit_ease()
			sc = lerpf(sc, star_ride_radius(s) / Data.star_radius(s), close)
		star_k[s] = k * sc
		var disc := stars[s].get_node("Disc") as MeshInstance3D
		if float(disc.get_meta("close", -1.0)) != close: # (only when it changes: riding one star, the others stay put)
			disc.set_meta("close", close)
			(disc.material_override as ShaderMaterial).set_shader_parameter("close", close)
		# the corona: down to a faint rim over the flydown onto the star, so in orbit it doesn't white out the sky
		var corona := stars[s].get_node("Corona") as MeshInstance3D
		(corona.material_override as StandardMaterial3D).albedo_color = (corona.get_meta("glow") as Color) * lerpf(1.0, 0.15, close)
		stars[s].scale = Vector3.ONE * star_k[s]
		# the star's wide soft glow: gone within 4 radii of the camera, full from 9 radii out
		var glow := stars[s].get_node("Glow") as MeshInstance3D
		var gd := cam.global_position.distance_to(c) / maxf(Data.star_radius(s) * star_k[s], 1.0)
		(glow.material_override as StandardMaterial3D).albedo_color = (glow.get_meta("glow") as Color) * smoothstep(4.0, 9.0, gd)
		stars[s].visible = true
		star_lights[s].omni_range = Data.system_reach(s) * 1.8 * k
		star_lights[s].visible = true
	for i in planets.size():
		var s := Data.planet_system(i)
		var on := stars[s].visible and (only < 0 or i == only)
		if planets[i].visible != on:
			planets[i].visible = on
		if not on:
			continue
		var c := Data.system_pos(s)
		var at := c + (Data.planet_pos(i) - c) * sys_scale[s]
		planets[i].position = at
		planet_k[i] = sys_scale[s] * _shrink((gates.seen(from, at) if gates != null else from.distance_to(at)) - Data.planet_radius(i) * sys_scale[s], body_near, body_far, body_min)
		planets[i].scale = Vector3.ONE * planet_k[i]
	_map_detail()


## Small, mid or full maps for each drawn body by how big it is on screen (Models.tier_tex, set_detail). The smaller
## two are decoded from the full map's own mip levels on the spot (a few ms); the full one loads in the background.
var _detail_gap := 0


func _map_detail() -> void:
	var px := get_viewport().get_visible_rect().size.y / (2.0 * tan(deg_to_rad(cam.fov) * 0.5))
	_detail_gap -= 1
	var ups := 1 # (stepping up to mid: one body a frame, so two decodes never land in one frame)
	for i in planets.size():
		var p := planets[i]
		if not p.visible or not bool(stars[Data.planet_system(i)].get_meta("maps_on", false)):
			_detail_wait.erase(i)
			continue
		var r := Data.planet_radius(i) * p.scale.x
		var d := maxf(cam.global_position.distance_to(p.global_position) - r, 0.01)
		var across := 2.0 * r / d * px
		var t := Models.tier(p)
		var want := t
		while want < 2 and across > 256.0 * (1 << want) / PI * detail_up: # (the tier's map is 256 << tier wide)
			want += 1
		while want > 0 and across < 256.0 * (1 << (want - 1)) / PI * detail_down:
			want -= 1
		# at once: small and mid (decoded here); just come on; or already twice too big for its map (a camera cut, a new
		# start world)
		var urgent := _maps_fresh.has(i) or across > 256.0 * (1 << t) / PI * 2.0
		if urgent or want < t or (want == 1 and ups > 0):
			if want > t and not urgent:
				ups -= 1
			_maps_fresh.erase(i)
			Models.set_detail(p, want)
			_detail_wait.erase(i)
			continue
		if want == t or want < 2:
			_detail_wait.erase(i)
			continue
		if not _detail_wait.has(i) or int(_detail_wait[i][0]) != want:
			_detail_wait[i] = [want, Models.tier_paths(p), 0]
		# one map asked for at a time, a few frames apart: a web page has no threads, so each is read on the spot (a
		# full map is a long frame, and two bodies' surfaces and clouds came in one)
		var asked: int = _detail_wait[i][2]
		if asked < (_detail_wait[i][1] as PackedStringArray).size():
			if _detail_gap <= 0:
				_detail_gap = 4
				ResourceLoader.load_threaded_request(_detail_wait[i][1][asked])
				_detail_wait[i][2] = asked + 1
			continue
		var ready := true
		for path: String in _detail_wait[i][1]:
			if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				ready = false
		if ready:
			for path: String in _detail_wait[i][1]:
				if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_LOADED:
					ResourceLoader.load_threaded_get(path) # (now in the cache, so set_detail's load() is instant)
			Models.set_detail(p, want)
			_detail_wait.erase(i)


## Each system's zone radius: its share of the gap to each neighbour (split by their reaches), less
## zone_slack, so no two zones touch (the ship is never in two at once, and between them it is in none).
func _build_zones() -> void:
	sys_zone.clear()
	sys_outer.clear()
	for s in Data.SYSTEMS.size():
		var r := Data.system_reach(s)
		if lanes != null:
			for o in lanes.outposts:
				if int(o["sys"]) == s and String(o["kind"]) == "station":
					var sp: Vector3 = o["pos"]
					r = maxf(r, Vector2(sp.x - Data.system_pos(s).x, sp.z - Data.system_pos(s).z).length() + Lanes.STATION_R + 120.0) # (and round it: docking reaches 70 past its rim)
		sys_outer.append(r)
	var n := Data.SYSTEMS.size()
	for s in n:
		var r := point_far
		var rs := sys_outer[s]
		for o in n:
			if o == s:
				continue
			var dd := Data.system_pos(s).distance_to(Data.system_pos(o))
			var ro := sys_outer[o]
			r = minf(r, rs + maxf(dd - rs - ro, 0.0) * rs / maxf(rs + ro, 1.0) - zone_slack)
		sys_zone.append(r)
	# (zones were stretched out to take in their gate ends until 2026-12-23: the highliners move now, so a tube counts
	# in its home system's zone by _gate_systems while it is there instead)
	# never inside its own outer planets: where two systems truly overlap (Data has such pairs), their zones do too,
	# and system_zone_at keeps the one the ship is in, else the nearer star
	for s in n:
		sys_zone[s] = maxf(sys_zone[s], sys_outer[s] + 100.0) # (so true size reaches past its last planet or station: _zone keeps 60 inside)
	_zones_gated = gates != null
	_zones_laned = lanes != null


## The system whose zone holds p (on the plane), or -1 (open space). Where zones overlap, the active
## system keeps it while p is still in its zone (no flicking between two), else the nearest star wins.
func system_zone_at(p: Vector3) -> int:
	if sys_zone.is_empty():
		_build_zones()
	var best := -1
	var bd := INF
	var core := -1 # among its own planets or by its station: that one wins, whatever was active (overlapping zones)
	var cd := INF
	var keep := false
	var by_gate := _gate_systems(p)
	for s in Data.SYSTEMS.size():
		var sp := Data.system_pos(s)
		var d := Vector2(p.x - sp.x, p.z - sp.z).length()
		if d < sys_outer[s] and d < cd:
			cd = d
			core = s
		if d < minf(sys_zone[s], point_far) or by_gate.has(s):
			if s == active_system:
				keep = true
			if d < bd:
				bd = d
				best = s
	if core >= 0:
		return core
	return active_system if keep else best


## Picks the system to load next (the nearest whose zone the ship is closing on, or the far side of a near gate)
## and loads its maps a few a frame (more while folding); lets go of them when it opens or is no longer next.
func _prefetch_step(from: Vector3) -> void:
	var want := -1
	var best := prefetch_margin
	# only out in open space, where no system's maps are in: then holding the next one costs no more memory than
	# being in one (inside a system it would be two at once; the coordinator's limit: no higher peak than before)
	if active_system >= 0 and not prefetch_in_systems:
		best = -INF
	for s in Data.SYSTEMS.size():
		if s == active_system:
			continue
		var d := Vector2(from.x - Data.system_pos(s).x, from.z - Data.system_pos(s).z).length() - minf(sys_zone[s], point_far)
		if d < best:
			best = d
			want = s
	var left := best
	if gates != null and best > -INF:
		var gbest := prefetch_gate
		for gi in gates.gates.size():
			var g: Dictionary = gates.gates[gi]
			var to := int(g["sys"])
			if to < 0 or to == active_system or not gates.parked(gi):
				continue
			var gd := from.distance_to(g["pos"])
			if gd < gbest and (want < 0 or gd - Gates.HALF < left): # (a gate only when nearer than the next zone)
				gbest = gd
				want = to
				left = gd - Gates.HALF
	_prefetch_old = {}
	if want != _prefetch_sys:
		_prefetch_old = _prefetch
		_prefetch = {}
		_prefetch_queue.clear()
		_prefetch_sys = want
		if want >= 0:
			for i in planets.size():
				if Data.planet_system(i) == want:
					for e: Array in planets[i].get_meta("maps", []):
						_prefetch_queue.append(String(e[2])) # (the small maps: a body loads its full ones when near)
	# enough a frame to finish before it opens at the speed the ship is closing (at least one; all at once if no time)
	var step := from.distance_to(_prefetch_from) if _prefetch_from != Vector3.INF else 0.0
	_prefetch_from = from
	var frames := maxf(left, 0.0) / maxf(step, 0.001) * 0.7
	var n := maxi(1, ceili(_prefetch_queue.size() / maxf(frames, 1.0)))
	if fold != null and fold.busy():
		n = maxi(n, 3)
	while n > 0 and not _prefetch_queue.is_empty():
		var path: String = _prefetch_queue.pop_back()
		if not _prefetch.has(path):
			_prefetch[path] = Models.tier_tex(path, 0) # (held here, so set_maps finds it made)
		n -= 1


## Is p in or just round one of system s's gate tubes? Gate ends often sit past the zone (neighbours are close),
## so the tube is part of its home system's zone: coming out of a gate lands you in the system, drawn small (it grows
## as you fly in) since it is still far.
## The systems p is by a tube (or the capital's station) of, as keys: one walk over the stations and gates a frame
## (it was one per system).
func _gate_systems(p: Vector3) -> Dictionary:
	var out := {}
	if lanes != null: # (and its capital's station, which may sit past the system's reach)
		if _stations_of != lanes.outposts.size():
			_stations_of = lanes.outposts.size()
			_station_at.clear()
			for o in lanes.outposts:
				if String(o["kind"]) == "station":
					_station_at.append(o)
		for o in _station_at:
			var q: Vector3 = o["pos"]
			if Vector2(p.x - q.x, p.z - q.z).length() < Lanes.STATION_R + 300.0:
				out[int(o["sys"])] = true
	if gates == null:
		return out
	for gi in gates.gates.size():
		var g: Dictionary = gates.gates[gi]
		if not gates.here(gi):
			continue
		var ax: Vector3 = g["axis"]
		var rel: Vector3 = p - (g["pos"] as Vector3)
		rel.y = 0.0
		var along := clampf(rel.dot(ax), -Gates.HALF - 80.0, Gates.HALF + 80.0)
		if (rel - ax * along).length() < Gates.OUTER + 80.0:
			out[int(g["home"])] = true
	return out


var _stations_of := -1
var _station_at: Array = []


## System s's shrink squeezed into its zone: x true size inside, y shrunk to shrink_min, z only a point beyond.
## A roomy system keeps the global shrink_near / shrink_far / point_far; a crowded one is true size past its
## outermost planet and a point by its zone's edge.
func _zone(s: int) -> Vector3:
	var pz := minf(point_far, sys_zone[s])
	var n := maxf(minf(shrink_near, pz - 400.0), minf(sys_outer[s] + 30.0, pz - 60.0))
	var f := maxf(minf(shrink_far, pz - 30.0), n + 10.0)
	return Vector3(n, f, maxf(pz, f + 1.0))


## How big star s is drawn (times its true size, inside its system) with the ship d from its centre.
func star_curve(s: int, d: float) -> float:
	var t := clampf((d - Data.star_radius(s) - star_near) / maxf(star_far - star_near, 1.0), 0.0, 1.0)
	return lerpf(clampf(star_min, 0.001, 50.0), maxf(star_big, 0.001), pow(1.0 - t, maxf(star_pow, 0.1)))


## How close to star s's centre a ship with the given pad may come: the drawn surface, which grows as it comes
## nearer, so this finds where the two meet (the gap to the drawn surface grows with distance, so halving works).
func _star_stop(s: int, pad: float) -> float:
	var r := Data.star_radius(s)
	var lo := pad
	var hi := r * maxf(maxf(star_big, star_min), 0.001) + pad
	for _n in 20:
		var mid := (lo + hi) * 0.5
		if mid - r * star_curve(s, mid) - pad < 0.0:
			lo = mid
		else:
			hi = mid
	return hi


## Star s's surface for orbiting it: where its drawn surface meets the ship coming in (the curve's size there).
## Over it the star is held at that size, so the ship flies over a fixed sphere.
func star_ride_radius(s: int) -> float:
	return _star_stop(s, 0.0)


## Where orbitable body b is (planets first, then stars: see orbit_body).
func body_pos(b: int) -> Vector3:
	if b >= planets.size() + stars.size(): # a destination between the systems (scripts/wonders.gd)
		return wonders.body_pos(b - planets.size() - stars.size())
	return Data.planet_pos(b) if b < planets.size() else Data.system_pos(b - planets.size())


## The surface the ship orbits body b over: a planet's radius, a star's drawn radius where the ship meets it.
func body_radius(b: int) -> float:
	if b >= planets.size() + stars.size():
		return wonders.body_radius(b - planets.size() - stars.size())
	return Data.planet_radius(b) if b < planets.size() else star_ride_radius(b - planets.size())


## How far over body b's surface its orbit catches the ship (and the most it climbs to): orbit_reach for planets,
## more for the big suns.
func body_reach(b: int) -> float:
	if b >= planets.size() + stars.size():
		return wonders.body_reach(b - planets.size() - stars.size())
	if b >= planets.size():
		return maxf(star_catch, orbit_floor() + 6.0) # a star: a thin catch, and only on purpose (_star_catchable)
	return orbit_reach * maxf(1.0, body_radius(b) / 60.0)


## Whether star s may catch the ship now: nosed at it, not just out of an orbit, not near one of its planets.
func _star_catchable(s: int) -> bool:
	if _since_leave < star_catch_wait:
		return false
	var c := Data.system_pos(s)
	var to := c - ship.position
	to.y = 0.0
	if to.length() > 0.01 and rad_to_deg(ship.forward().angle_to(to.normalized())) > star_catch_aim:
		return false
	if ship.position.distance_to(c) > Data.star_radius(s) * maxf(star_big, star_min) + maxf(star_catch, orbit_floor() + 6.0) + 1.0:
		return false # (out of its reach anyway: the caller only asks what may catch the ship here)
	for i in planets.size():
		if Data.planet_system(i) == s and ship.position.distance_to(Data.planet_pos(i)) - Data.planet_radius(i) < 2.0 * body_reach(i):
			return false
	return true


## A body's own shrink by its distance d (to its surface) from the ship: 1 within near, smallest beyond far,
## eased between.
func _shrink(d: float, near: float, far: float, smallest: float) -> float:
	var t := clampf((far - d) / maxf(far - near, 1.0), 0.0, 1.0)
	return lerpf(clampf(smallest, 0.001, 1.0), 1.0, t * t * (3.0 - 2.0 * t))


func system_scale(s: int) -> float:
	return sys_scale[s]


## How big planet i is drawn now, as a share of its true size (both shrinks). A port id past the planets (a station,
## since stations are ports) is drawn at its own size: 1.
func planet_scale(i: int) -> float:
	return planet_k[i] if i >= 0 and i < planet_k.size() else 1.0


## How big star s is drawn now, as a share of its true size (both shrinks).
func star_scale(s: int) -> float:
	return star_k[s]


# ---------------------------------------------------------------- flow

func show_title() -> void:
	state = S.TITLE
	ship.hide()
	hud.show_title(best)


## The end card's restart: back to the title scene with the choosing screen open (a new side, or the same).
func restart() -> void:
	show_title()
	hud.title.reopen_pick()


func start_run() -> void:
	_clear_space()
	run = RunState.new(0, 0, StartPick.last_planet(), StartPick.last_hull()) # the start world and hull picked on the title (StartPick; the side is the world's)
	course = -1
	course_via.clear()
	course_goal = Vector3.INF
	if hud != null and hud.map != null:
		hud.map.clear_pick() # (the chart's pick and its route belong to the run: a new run opens the chart with none)
	refit_ship()
	ship.show()
	ship.speed = 0.0
	# start beside the home planet, facing along its orbit rather than into its star
	var h0 := run.home # the side's seat (RunState.HOMES)
	var home := Data.planet_pos(h0) - Data.system_pos(Data.planet_system(h0))
	ship.position = Data.planet_pos(h0) + Vector3(-home.z, 0.0, home.x).normalized() * 100.0
	hud.lever.set_lever(0.0) # (no held cruise: the ship moves while the stick is pushed)
	_dock(h0, false)
	if run.first_port >= 0: # the first hand's match waits there (RunState._start_hand): its course is set, the chart shows it
		set_route(run.first_port, Vector3.INF, [] as Array[Dictionary], false)


## Puts the model of the run's hull on the ship (after a start or buying a hull at the shipyard).
func refit_ship() -> void:
	if _ship_kind != run.kind:
		_ship_kind = run.kind
		ship.setup(Models.hull_ship(run.kind), Models.hull_engine(run.kind))
	# a carrier is heavy: the bigger the hull, the slower it turns, gathers speed and banks (Claude's numbers)
	var ss := ship_size()
	ship.turn_rate = 1.7 / pow(ss, 0.35)
	ship.accel = 28.0 / pow(ss, 0.3)
	ship.bank = 0.55 / pow(ss, 0.5)
	var box := _model_box(ship.model.get_child(0) as Node3D) # (the glb, not the engine glow)
	_beam = Vector2(box.size.x, box.size.y).length() * 0.5 * Data.CARRIER_SCALE
	_half = box.size * 0.5 * Data.CARRIER_SCALE
	_hull_box = box.grow(1.0 / Data.CARRIER_SCALE)
	ShipRig.fit(self) # (moving parts, on hulls that have them; after the box, which is the closed ship's)


## A model's bounds in its own space (its own scale left out).
static func _model_box(n: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		var t := Transform3D.IDENTITY
		var p: Node = mi
		while p != null and p != n:
			if p is Node3D:
				t = (p as Node3D).transform * t
			p = p.get_parent()
		var b := t * mi.get_aabb()
		out = b if first else out.merge(b)
		first = false
	return out


## Buys hull h at the shipyard; true when it went through.
func buy_hull(h: int) -> bool:
	if run == null or not run.change_hull(h):
		return false
	refit_ship()
	return true


## The ship's size as drawn (a carrier: Data.CARRIER_SCALE times its model) against the starting hull's 6 m model:
## the chase camera, the stop distances, the orbit height and the hit distance grow with it.
func ship_size() -> float:
	return float(Data.HULLS[run.kind]["size"]) * Data.CARRIER_SCALE / 6.0 if run != null else Data.CARRIER_SCALE


## The hull's cross-section radius as drawn (half the diagonal of its width and height): what must clear a gate's bore.
func ship_beam() -> float:
	return _beam


## The hull's half extents as drawn (x across, y up, z along), from its model: a standing hull (the Barge, 35 m tall
## and 13 m long) is no longer "long", so what sits at the bow, keel or sides reads these, not ship_size.
func ship_half() -> Vector3:
	return _half


## How far reaches that should grow a little with the hull do (a trader's hail): gentler than ship_size.
func reach_k() -> float:
	return sqrt(ship_size())


func _dock(i: int, pass_day: bool) -> void:
	_clear_space()
	state = S.PORT
	docked_at = i
	if course == i:
		course = -1
		course_via.clear()
	run.visited[i] = true
	if pass_day:
		run.advance(1.0)
		_take_news()
	var restock := run.restock() # lost fighters replaced at the port
	if restock > 0:
		hud.toast("coin", "-%d" % restock, Icon.GOLD)
	if ship.sphere:
		# docked from somewhere over the planet: wait there, at the held height (on the ground after the drop)
		ship.position = Data.planet_pos(i) + (ship.position - Data.planet_pos(i)).normalized() * (Data.planet_radius(i) + (0.25 if _landed else _hold))
		ship.speed = 0.0
		_follow_cam(1.0, true)
		_scale_systems()
		if run.over():
			end_run()
			return
		hud.show_port(i)
		return
	var out := (ship.position - Data.planet_pos(i))
	out.y = 0.0
	if out.length() < 1.0:
		out = Data.planet_pos(i) - Data.system_pos(Data.planet_system(i))
	out = out.normalized()
	ship.position = Data.planet_pos(i) + out * (Data.planet_radius(i) + 30.0)
	ship.heading = atan2(-out.x, -out.z)
	ship.rotation.y = ship.heading
	ship.speed = 0.0
	_follow_cam(1.0, true)
	_scale_systems()
	if run.over():
		end_run()
		return
	hud.show_port(i)


func dock_near() -> void:
	if state == S.FLY and near_planet >= 0 and _land < 0:
		if station_dock != null and station_dock.active():
			return
		if Data.is_station(near_planet) and not bot:
			# a station: fly in to its docking head (StationDock), never the planet's drop
			var so := StationDock.outpost_for(self, near_planet)
			if not so.is_empty():
				if station_dock == null:
					station_dock = StationDock.new()
					station_dock.main = self
					add_child(station_dock)
				station_dock.begin(so, near_planet)
				return
		# over the planet (not a station's market): the drop to the city plays first, then the port opens
		if not bot and land_time > 0.0 and ship.sphere and _ride == near_planet and orbit_planet == near_planet and orbit_ease() >= 1.0:
			_start_land(near_planet, 1)
			return
		_dock(near_planet, true)


## How far down the drop is, 0 in orbit .. 1 on the ground (eased; the lift-off plays it backwards). The landing
## rolls over first (land_roll) and then goes down; the lift-off comes up first and then rolls back.
func _land_down() -> float:
	if _land_dir > 0:
		return smoothstep(LAND_DOWN_FROM, 1.0, _land_t)
	return 1.0 - smoothstep(0.0, 1.0 - LAND_DOWN_FROM, _land_t)


## How far the ship and the view have rolled over together, 0 .. 1 (half a turn): the landing's first part, the
## lift-off's last (the user, 2026-12-23: "your ship should flip upside down as well in time with the rotating planet
## (or rather the camera should rotate with the ship)"). PortView turns the camera and the ship by it.
func land_roll() -> float:
	if _land < 0:
		return 0.0
	if _land_dir > 0:
		return PortView.smoother((_land_t - LAND_ROLL_FROM) / LAND_ROLL_LEN)
	return 1.0 - PortView.smoother((_land_t - (1.0 - LAND_ROLL_FROM - LAND_ROLL_LEN)) / LAND_ROLL_LEN)


const LAND_ROLL_FROM := 0.06 # the landing's share of time before the roll starts (a small lead-in)
const LAND_ROLL_LEN := 0.5 # the roll's share of the landing's time
const LAND_DOWN_FROM := 0.4 # the drop starts as the roll is near done (overlapping a little, so it flows)


func _start_land(i: int, dir: int) -> void:
	_land = i
	_land_dir = dir
	_land_t = 0.0
	_land_to = Vector3.ZERO
	ship.speed = 0.0
	var look: Dictionary = Data.PLANETS[i]["look"]
	var air := float(look.get("atmo_k", 0.0)) > 0.0
	var giant := String((look.get("gen", {}) as Dictionary).get("type", look.get("kind", ""))) == "giant"
	_land_fx = Fx.sprite("glow", Color(1.0, 0.55, 0.2) * 2.2 if air else Color(0.75, 0.66, 0.52) * 1.2, 1.0)
	_land_fx.set_meta("air", air)
	_land_fx.set_meta("giant", giant)
	ship.add_child(_land_fx)
	if float(look.get("clouds", 0.0)) > 0.0 and not giant:
		var cc: Color = look.get("cloud_col", Color(0.95, 0.95, 1.0))
		for w in 3:
			# torn streaks of the clouds' own wisp picture (the shared cloud_detail.png), soft and see-through
			var wisp := Fx.sprite("glow", cc * 0.4, 1.0)
			var wm := (wisp.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
			# the soft glow keeps the edges soft; the wisp picture multiplied in (the material's detail layer) tears it
			wm.detail_enabled = true
			wm.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
			wm.detail_albedo = load("res://assets/planets/cloud_detail.png")
			wm.detail_mask = load("res://assets/planets/cloud_detail.png")
			wisp.material_override = wm
			wisp.visible = false
			cam.add_child(wisp)
			_land_wisps.append(wisp)
	if hud != null and hud.markers != null:
		hud.markers.visible = false # (no place labels over the ground while landing or lifting off)
	_land_spot = Fx.sprite("glow", Color(1.0, 0.8, 0.5) * 2.5 if dir > 0 else Color(1.0, 0.95, 0.85) * 4.0, 1.0)
	_land_spot.visible = false
	ship.get_parent().add_child(_land_spot)
	if air:
		_land_trail = Node3D.new()
		_land_trail.add_child(Fx.plume("comet_tail", Color(1.0, 0.5, 0.2) * 1.8, 1.0, 1.0))
		ship.get_parent().add_child(_land_trail)
	_land_step(0.0)


## The drop (or lift-off): straight down (up) under the ship to the surface, the nose tipping over and back, the size
## down (up) the one curve; with air, a heat glow round the ship through the cloud layer; without, a puff of dust
## at the ground. No steering here (it is short and a tap skips it); the camera follows as usual.
func _land_step(delta: float) -> void:
	_land_t = minf(1.0, _land_t + delta / maxf(land_time, 0.05))
	var e := _land_down()
	var c := Data.planet_pos(_land)
	var r := Data.planet_radius(_land)
	var up := ship.position - c
	up = up.normalized() if up.length() > 0.01 else Vector3.UP
	if _land_dir > 0:
		# down on a gentle curve to the middle of the ground the docked view looks at, so the eye can follow the
		# ship all the way to touchdown (the coordinator, 2026-12-23: it drifted off to the side and was gone)
		if _land_to == Vector3.ZERO:
			_land_from = up
			var pv: PortView = hud.port.get_node_or_null("PortView") if hud != null and hud.port != null else null
			_land_to = pv.land_target(self, _land, up) if pv != null else up
		var was := up
		up = _land_from.slerp(_land_to, smoothstep(0.0, 1.0, e)) if _land_from.angle_to(_land_to) > 0.001 else _land_from
		if ship.sphere and was.angle_to(up) > 1e-6:
			# (the ship's frame carried along with it, so it lands level and the lift-off's camera matches flight's)
			ship.dir = (Quaternion(was, up) * ship.dir).normalized()
			ship.up = up
			if absf(ship.dir.dot(up)) < 0.999:
				ship.basis = Basis.looking_at(ship.dir, up)
	var giant: bool = _land_fx != null and bool(_land_fx.get_meta("giant"))
	ship.position = c + up * (r + lerpf(_hold, r * Models.CLOUD_HIGH * 0.5 if giant else 0.25, e))
	ship.speed = 0.0
	_land_fade = 1.0 - smoothstep(0.75, 1.0, e) if giant else 1.0 # into the cloud tops, no ground
	ship.glow_extra = 1.2 * (1.0 - e) * sin(PI * minf(_land_t * 1.5, 1.0)) if _land_dir < 0 else 0.0 # engines bright on the way up
	if ship.model != null:
		ship.model.rotation.x = -0.45 * sin(PI * e) * float(_land_dir) # nose down falling, up climbing
	var size := ship_size() * FlightScale.k(1.0 - e) * 6.0
	if _land_fx != null:
		_land_fx.position = Vector3.ZERO
		if bool(_land_fx.get_meta("air")):
			_land_fx.scale = Vector3.ONE * maxf(size * pow(sin(PI * e), 2.0) * _land_fade, 0.001) # brightest in the cloud layer, mid-fall
		else:
			_land_fx.scale = Vector3.ONE * maxf(size * 4.0 * smoothstep(0.7, 1.0, e) * (1.0 - smoothstep(0.97, 1.0, e) * 0.5), 0.001)
	# streaks of cloud rushing past the lens while the ship is in the cloud layer: up the view falling, down it
	# climbing, stretched along the way of travel
	var alt := lerpf(_hold, 0.25, e)
	var band := clampf((r * Models.CLOUD_HIGH * 1.5 - alt) / maxf(r * Models.CLOUD_HIGH * 1.5 - r * Models.CLOUD_LOW * 0.4, 0.01), 0.0, 1.0)
	for w in _land_wisps.size():
		var wisp := _land_wisps[w]
		var u := clampf(band * 1.6 - 0.3 * w, 0.0, 1.0)
		wisp.visible = u > 0.0 and u < 1.0
		if wisp.visible:
			var a := sin(PI * u)
			wisp.position = Vector3([0.8, -0.9, 0.1][w], lerpf(-3.4, 3.4, u) * float(_land_dir), -2.4)
			wisp.scale = Vector3(2.2 + 0.6 * w, 7.0 + 2.0 * w, 1.0) * a
	# the landing spot's light: a point of steady size on screen, the ship settling onto it; on the way up it is
	# the engines' bright point leaving the surface, then it fades as the ship grows back into view
	if _land_spot != null:
		var cd := cam.global_position.distance_to(ship.position)
		var lit := smoothstep(0.55, 0.95, e) if _land_dir > 0 else smoothstep(0.3, 0.9, e)
		_land_spot.visible = lit > 0.01
		if _land_dir > 0:
			_land_spot.position = c + up * (r + 0.3) if not giant else ship.position
		else:
			# the engines' glow under and behind the ship (its keel and stern as drawn), not round it
			var hh := _half * ship_draw_k
			_land_spot.position = ship.position - up * hh.y * 0.8 - ship.forward() * hh.z * 0.9
		_land_spot.scale = Vector3.ONE * maxf(cd * lit * (0.07 if _land_dir < 0 else 0.1), 0.001)
	if _land_trail != null:
		# a streak up from the ship, longest and brightest through the air mid-fall; on the way up, a short glow under it
		var heat := pow(sin(PI * e), 1.5) * _land_fade
		_land_trail.position = ship.position
		_land_trail.look_at(ship.position - up, up.cross(Vector3.RIGHT) if absf(up.dot(Vector3.RIGHT)) < 0.9 else up.cross(Vector3.FORWARD))
		if _land_dir < 0:
			_land_trail.look_at(ship.position + up, up.cross(Vector3.RIGHT) if absf(up.dot(Vector3.RIGHT)) < 0.9 else up.cross(Vector3.FORWARD))
		# (never as long as the way to the camera: a falling ship's trail points up at it, and reaching it, the
		# plume's plane split the view down the middle)
		var reach := cam.global_position.distance_to(ship.position) * 0.35
		_land_trail.scale = Vector3(size * 0.5, size * 0.5, maxf(minf(size * 2.5, reach) * heat, 0.001))
		_land_trail.visible = heat > 0.02
	if _land_t < 1.0:
		return
	var i := _land
	var dir := _land_dir
	_land = -1
	if ship.model != null:
		ship.model.rotation = Vector3.ZERO # (the pitch and PortView's roll; the bank comes back with flight)
	if _land_fx != null:
		_land_fx.queue_free()
		_land_fx = null
	if _land_trail != null:
		_land_trail.queue_free()
		_land_trail = null
	if hud != null and hud.markers != null:
		hud.markers.visible = true
	for wisp in _land_wisps:
		wisp.queue_free()
	_land_wisps.clear()
	if _land_spot != null:
		_land_spot.queue_free()
		_land_spot = null
	ship.glow_extra = 0.0
	if dir < 0:
		_land_fade = 1.0
	if dir > 0:
		_landed = true
		_dock(i, true)


## Skips a landing or lift-off in progress (a tap anywhere).
func skip_land() -> void:
	if _land >= 0:
		_land_t = 1.0
		_land_step(0.0)


func undock() -> void:
	if state != S.PORT:
		return
	if station_dock != null and station_dock.docked():
		# out of a station's bay backwards, then flight along its axis (StationDock)
		state = S.FLY
		near_planet = -1
		_landed = false
		station_dock.leave()
		hud.show_flight()
		return
	state = S.FLY
	near_planet = -1
	var lift := _landed
	_landed = false
	if not lift:
		_land_fade = 1.0
	_into_orbit(docked_at)
	if lift and ship.sphere and not bot and land_time > 0.0:
		_start_land(docked_at, -1) # the lift-off from the city back up to the orbit
	_follow_cam(1.0, true)
	hud.show_flight()


## Puts the ship in planet i's orbit after leaving port: over the planet where it docked, at the held height,
## riding the sphere (the bot: on the plane, flying along the circle).
func _into_orbit(i: int) -> void:
	if i < 0:
		return
	var c := Data.planet_pos(i)
	var r := Data.planet_radius(i)
	_leaving = -1
	orbit_planet = i
	orbit_body = i
	orbit_star = -1
	ship.speed = run.max_speed() * 0.4 # (then it coasts to a stop unless the stick is pushed)
	hud.lever.set_lever(0.0)
	if bot:
		var flat := ship.position - c
		flat.y = 0.0
		if flat.length() < 1.0:
			flat = c - Data.system_pos(Data.planet_system(i))
		flat = flat.normalized()
		ship.position = c + flat * (r + 26.0 * ship_size())
		var tan := Vector3(-flat.z, 0.0, flat.x)
		ship.heading = atan2(-tan.x, -tan.z)
		ship.rotation.y = ship.heading
		_orbit_t = 0.0
		return
	var out := ship.position - c
	if out.length() < 1.0:
		out = c - Data.system_pos(Data.planet_system(i))
	out = out.normalized()
	if not ship.sphere:
		_enter_sphere()
	_ride = i
	_hold = arrival_height(i)
	_hold_goal = _hold
	ship.position = c + out * (r + _hold)
	ship.dir = _along(ship.dir, out)
	ship.up = out
	_orbit_t = 1.0


## The height over body b's surface the ship settles at on arrival: just over the cloud tops (a star: as high).
func arrival_height(b: int) -> float:
	return maxf(orbit_floor() + 0.5, body_radius(b) * Models.CLOUD_HIGH + orbit_alt * ship_size())


## Can the ship leave the orbit it is in now (the leave key, lit on the console when so)?
func can_leave() -> bool:
	return state == S.FLY and ship.sphere and _ride >= 0 and _leaving < 0


## The lowest the ship flies over a planet's surface while riding it (level, so less than ship_pad, which allows
## for any heading on the plane): just clear of the hull's underside, so it can skim and dive into the clouds.
func orbit_floor() -> float:
	return maxf(1.4 + 1.2 * ship_size(), _half.y + 2.5) # (a standing hull: its keel clear)


## The leave button: break orbit, climb out and head away from the star, back to the plane.
func leave_orbit() -> void:
	if not can_leave():
		return
	_leaving = _ride # (while leaving, _fly holds the thrust at cruise: the swoop carries the ship out)
	# the swoop out starts from wherever the ship is (mid-flydown too: _orbit_t just runs back down from there); the
	# heading stays the player's (the user, 2026-12-21: no losing control; the old auto-heading out is gone)
	_hold = ship.position.distance_to(body_pos(_leaving)) - body_radius(_leaving)
	_edge_alt = body_reach(_leaving)


func _enter_sphere() -> void:
	var f := ship.forward()
	ship.sphere = true
	ship.dir = f
	ship.up = Vector3.UP
	# the planet's orbit is safe space: pirates break off rather than follow the ship over the planet
	for p in pirates:
		p.leaving = true


func _exit_sphere() -> void:
	if _leaving >= 0:
		ship.speed = maxf(ship.speed, run.max_speed() * 0.9) # leaving ends at cruise and coasts on, off the planet
	var f := ship.dir
	f.y = 0.0
	if f.length() < 0.01:
		f = ship.right().cross(Vector3.UP)
	ship.sphere = false
	ship.position.y = 0.0
	ship.heading = atan2(-f.x, -f.z)
	ship.rotation = Vector3(0.0, ship.heading, 0.0)
	_just_left = _leaving
	_leaving = -1
	_ride = -1
	_orbit_t = 0.0
	_since_leave = 0.0


## v turned to lie along the surface whose up is n (kept as close to v as it can).
func _along(v: Vector3, n: Vector3) -> Vector3:
	var t := v - n * v.dot(n)
	if t.length() < 0.01:
		t = n.cross(Vector3.RIGHT if absf(n.x) < 0.9 else Vector3.FORWARD)
	return t.normalized()


## Orbit each frame: which body's orbit the ship is in (planets and stars); riding its sphere (climb and dive, the
## held height, the nose kept along the surface, the ship's up eased to the radius); and leaving it. True places
## (Data.planet_pos); planets in reach are drawn true size, a star ridden is held at its size where the ship met it.
func _orbit(delta: float) -> void:
	_since_leave += delta
	orbit_body = -1
	if not fold.busy():
		# the nearest body whose orbit has caught the ship (a moon inside its planet's reach, a planet by its star)
		var best := INF
		var bodies := PackedInt32Array(_nb_planets) if _nb(ship.position) and orbit_reach < NB_REACH * 0.2 else PackedInt32Array(range(planets.size()))
		bodies.append_array(range(planets.size(), planets.size() + stars.size() + wonders.count()))
		for b in bodies:
			if b >= planets.size() + stars.size() and not wonders.orbitable(b - planets.size() - stars.size()):
				continue # (only the black hole and the pulsar can be ridden)
			if b >= planets.size() and b < planets.size() + stars.size() and b != _ride and not _star_catchable(b - planets.size()):
				continue
			var over := ship.position.distance_to(body_pos(b)) - body_radius(b)
			if over < body_reach(b) and over < best:
				best = over
				orbit_body = b
	if _ride >= 0 and orbit_body != _ride and ship.position.distance_to(body_pos(_ride)) < body_radius(_ride) + body_reach(_ride) + 1.0:
		orbit_body = _ride # (a ridden star's reach is measured from its held size: keep it while over it)
	if _just_left >= 0:
		if ship.position.distance_to(body_pos(_just_left)) > body_radius(_just_left) + body_reach(_just_left):
			_just_left = -1
		elif orbit_body == _just_left:
			orbit_body = -1
	orbit_planet = orbit_body if orbit_body >= 0 and orbit_body < planets.size() else -1
	orbit_star = orbit_body - planets.size() if orbit_body >= planets.size() and orbit_body < planets.size() + stars.size() else -1
	if bot:
		return
	if _leaving >= 0:
		_leave_step(delta)
		return
	if orbit_body < 0:
		if ship.sphere: # pushed out some other way (towing, a fold): straight back to the plane
			_exit_sphere()
		return
	if not ship.sphere:
		_enter_sphere()
		_ride = orbit_body
		_orbit_t = 0.0
		_edge_alt = ship.position.distance_to(body_pos(_ride)) - body_radius(_ride)
		_hold_goal = arrival_height(_ride)
	var c := body_pos(_ride)
	var r := body_radius(_ride)
	var n := (ship.position - c).normalized()
	if _orbit_t < 1.0:
		# the flydown is a blend, not a takeover (the user, 2026-12-21: "You shouldn't lose control of the ship when
		# transitioning from orbit"): Ship.step has already turned and moved the ship by the stick and throttle; here
		# only the ship's up (and so the camera's) eases from the world's to the radius over orbit_transit_time, a
		# gentle pull draws the height toward the orbit's, and a soft drift (added, never a set path) carries it a
		# little up over the body's northern face (orbit_entry_lat), so the up turns by less than settling on the
		# equator would. The nose stays level in the ship's own turning frame.
		var e0 := orbit_ease()
		_orbit_t = move_toward(_orbit_t, 1.0, delta / maxf(orbit_transit_time, 0.01))
		var e := orbit_ease()
		_climb_input(delta)
		var drift := deg_to_rad(clampf(orbit_entry_lat, 0.0, 89.0)) * (e - e0)
		var side := n.cross(Vector3.UP)
		if drift > 0.0 and side.length() > 0.05 and n.y < 0.95:
			n = n.rotated(side.normalized(), -drift).normalized() # (toward the north pole)
		var alt := ship.position.distance_to(c) - r
		alt = lerpf(alt, lerpf(_edge_alt, _hold_goal, e), 1.0 - exp(-delta * 6.0))
		_hold = clampf(alt, orbit_floor(), body_reach(_ride) + 2.0)
		ship.position = c + n * (r + _hold)
		var u := _ride_up(n)
		ship.dir = _along(ship.dir, u)
		ship.up = _along(u, ship.dir)
		return
	# the stick's up/down climbs and dives; let go, the height stays
	var climb := _climb_input(delta)
	if absf(climb) <= 0.3:
		_hold = lerpf(_hold, _hold_goal, 1.0 - exp(-delta * 8.0))
	_hold = clampf(_hold, orbit_floor(), body_reach(_ride))
	if climb > 0.3 and _hold > body_reach(_ride) - 2.0: # climbed out: leave
		leave_orbit() # (as the leave key: the throttle goes up to cruise, so a ship idling in orbit is carried off)
		return
	var at := ship.position.distance_to(c)
	ship.position = c + n * lerpf(at, r + _hold, 1.0 - exp(-delta * 10.0))
	ship.dir = _along(ship.dir, n)
	ship.up = _along(_ride_up(n), ship.dir)


## Climb and dive over a body (keys; the stick flies the ship since 2026-12-21): the held height (also during the
## flydown). Returns it.
func _climb_input(delta: float) -> float:
	var climb := Input.get_axis("dive", "climb")
	if absf(climb) > 0.3:
		_hold_goal = clampf((_hold if _orbit_t >= 1.0 else _hold_goal) + signf(climb) * (absf(climb) - 0.3) / 0.7 * orbit_climb * delta, orbit_floor(), body_reach(_ride))
		if _orbit_t >= 1.0:
			_hold = _hold_goal
	return climb


## The unit direction a turned t of the way to b. Nearly there it snaps: Vector3.slerp between almost equal
## vectors divides by a vanishing cross product and errors ("axis must be normalized").
func _turn(a: Vector3, b: Vector3, t: float) -> Vector3:
	if a.dot(b) > 0.99999:
		return b.normalized()
	return a.slerp(b, t).normalized()


## The ship's size from FlightScale's one curve: stage 0 on the ground, 1 riding the orbit, 2 open space.
func flight_stage() -> float:
	if _land >= 0:
		return 1.0 - _land_down()
	if state == S.PORT and _landed:
		return 0.0
	if _ride >= 0:
		return 2.0 - orbit_ease()
	return 2.0


func _size_ship() -> void:
	if ship == null or ship.model == null:
		return
	var k := maxf(FlightScale.k(flight_stage()) * (_land_fade if (_land >= 0 or _landed) else 1.0), 0.0005)
	ship.model.visible = k > 0.002 # (faded into a gas giant's clouds)
	if k != ship_draw_k or not is_equal_approx(ship.model.scale.x, Data.CARRIER_SCALE * k):
		ship_draw_k = k
		ship.model.scale = Vector3.ONE * Data.CARRIER_SCALE * k


## How far into orbit the swoop is, 0..1, eased in and out the same both ways, so entering is leaving backwards.
func orbit_ease() -> float:
	return smoothstep(0.0, 1.0, _orbit_t)


## The ship's up while riding a planet: the world's up eased to the radius n by _orbit_t.
func _ride_up(n: Vector3) -> Vector3:
	var t := orbit_ease()
	if t >= 0.999 or t <= 0.001:
		return n if t >= 0.999 else Vector3.UP
	if n.dot(Vector3.UP) < -0.98: # straight under the planet: no single way to turn
		return n if t > 0.5 else Vector3.UP
	return _turn(Vector3.UP, n, t)


## Leaving body _leaving: the flydown's blend run back (same ease, same time), then ordinary flight.
func _leave_step(delta: float) -> void:
	# a blend, as the flydown (the user, 2026-12-21: no losing control): the stick keeps turning the ship, the
	# throttle keeps its speed, and nothing picks the heading (steer back at the body and it goes there; _just_left
	# stops it catching the ship again at once). Only the up eases back to the world's, and gentle pulls draw the
	# ship's latitude down onto the plane (scaled with the ease, so it is there exactly when the swoop ends) and its
	# height out toward the orbit's edge.
	var i := _leaving
	var c := body_pos(i)
	var r := body_radius(i)
	var n := (ship.position - c).normalized()
	var e0 := orbit_ease()
	_orbit_t = move_toward(_orbit_t, 0.0, delta / maxf(orbit_transit_time, 0.01))
	var e := orbit_ease()
	var el := asin(clampf(n.y, -1.0, 1.0))
	var flat := Vector3(n.x, 0.0, n.z)
	if flat.length() > 0.05:
		flat = flat.normalized()
		var el2 := el * (e / e0) if e0 > 0.0001 else 0.0
		n = flat * cos(el2) + Vector3.UP * sin(el2)
	var alt := ship.position.distance_to(c) - r
	alt = lerpf(alt, maxf(alt, lerpf(_edge_alt, _hold, e)), 1.0 - exp(-delta * 6.0))
	ship.position = c + n * (r + maxf(alt, orbit_floor()))
	var u := _ride_up(n)
	# the nose is drawn round to point away from the body (the user, 2026-12-21: "when you leave planets it should
	# point you flying away from the planet not towards it"): outward from it, blended with the way the ship was
	# going if that was outward too, and turned off any line into the body's star. As the up eases from the radius
	# to the world's, the same pull, kept along the surface, ends as a heading straight out on the plane. The stick
	# still turns the ship on top of this.
	var away := Vector3(n.x, 0.0, n.z)
	if away.length() > 0.05:
		away = away.normalized()
		var cur := Vector3(ship.dir.x, 0.0, ship.dir.z)
		if cur.length() > 0.05 and cur.normalized().dot(away) > 0.0:
			away = (away * 0.7 + cur.normalized() * 0.3).normalized()
		if i < planets.size():
			var sd := Data.system_pos(Data.planet_system(i)) - c
			sd.y = 0.0
			if sd.length() > 1.0:
				sd = sd.normalized()
				var k := away.dot(sd)
				if k > -0.2: # (never aimed into the star: turned to run past it or away)
					var side := Vector3(-sd.z, 0.0, sd.x) * (1.0 if away.dot(Vector3(-sd.z, 0.0, sd.x)) >= 0.0 else -1.0)
					away = (away - sd * (k + 0.2) + side * 0.3).normalized()
		ship.dir = _turn(ship.dir, _along(away, u), 1.0 - exp(-delta * 5.0))
	ship.dir = _along(ship.dir, u)
	ship.up = _along(u, ship.dir)
	if _orbit_t <= 0.0:
		_exit_sphere()


## How close the ship's centre may come to a planet's surface: grows with the hull, so no hull clips the sphere.
func ship_pad() -> float:
	return 4.0 + 3.0 * ship_size()


func open_map() -> void:
	if state != S.FLY:
		return
	state = S.MAP
	hud.stick.release()
	hud.fire_btn.release()
	hud.show_map()


func close_map() -> void:
	if hud.map.visible and hud.map.swoop_back():
		return # the chart flies the camera back down to the ship first, then calls close_map again (MapCamera)
	hud.map.hide()
	if state == S.MAP:
		state = S.FLY


func set_course(i: int) -> void:
	course = i
	course_via.clear()
	course_goal = Vector3.INF
	close_map()


## The star chart's "set course": a planet (i >= 0) or a point (goal), through the gate passages in via.
func set_route(i: int, goal: Vector3, via: Array[Dictionary], leave_chart := true) -> void:
	course = i
	course_goal = Vector3.INF if i >= 0 else goal
	course_via = via
	if leave_chart: # (false: set from the market over the chart, which stays to show the route)
		close_map()


## A planned passage whose highliner has left or moved: plan again (the chart's way), with a note.
func _check_via() -> void:
	if gates == null or course_via.is_empty():
		return
	for v: Dictionary in course_via:
		if v.has("gate") and not gates.still(int(v["gate"]), int(v.get("stop", -1))):
			course_via.clear()
			if hud != null:
				hud.toast("cross", EncounterLines.line("tube_gone", "keeper", rng, {}), Color(1.0, 0.7, 0.4))
			if course >= 0 and hud != null and hud.map != null:
				hud.map.course_to(course, false)
			return


func has_course() -> bool:
	return course_point() != Vector3.INF


## Where the course leads now: the next gate mouth to fly into (then down its tube), else the course planet or point;
## Vector3.INF with no course.
func course_point() -> Vector3:
	var p := ship.position
	_check_via()
	while course_via.size() > 0:
		var v: Dictionary = course_via[0]
		if p.distance_to(v["exit"]) < 700.0 and p.distance_to(v["entry"]) > 1000.0:
			course_via.remove_at(0) # through: the portal moved the ship to the far end
			continue
		var entry: Vector3 = v["entry"]
		var mid: Vector3 = v["mid"]
		# at the mouth: on down the tube to the portal and past it
		return mid + (mid - entry) if p.distance_to(mid) < entry.distance_to(mid) + 30.0 else entry
	if course >= 0:
		return Data.planet_pos(course)
	if course_goal != Vector3.INF and p.distance_to(course_goal) < 160.0:
		course_goal = Vector3.INF # arrived
	return course_goal


func end_run() -> void:
	if run == null:
		return
	_clear_space()
	state = S.END
	_close_boxes()
	var nw := run.net_worth()
	if nw > best:
		best = nw
		_save_best()
	hud.show_flight()
	hud.flight.hide()
	var rows: Array = [["coin", str(nw)], ["star", str(best)]]
	for n in run.note_unlocks(): # a ship won this run (afd3's unlocks; saved there): shown as now yours to start in
		rows.append(["ship", String(n)])
	hud.popup.open("star", Icon.GOLD, rows, [
		{"icon": "restart", "do": func() -> void: restart()},
	])


func _clear_space() -> void:
	if fold != null:
		fold.stop()
	if dash != null:
		dash.stop()
	if wing != null:
		wing.stow()
	if traffic != null:
		traffic.clear()
	if gates != null:
		gates.reset()
	for p in pirates:
		p.queue_free()
	pirates.clear()
	for b in bullets:
		(b["node"] as Node).queue_free()
	bullets.clear()
	for d in derelicts:
		d.queue_free()
	derelicts.clear()
	for t in traders:
		t.queue_free()
	traders.clear()


func _load_best() -> void:
	var cf := ConfigFile.new()
	if cf.load("user://best.cfg") == OK:
		best = int(cf.get_value("score", "best", 0))


func _save_best() -> void:
	var cf := ConfigFile.new()
	cf.set_value("score", "best", best)
	cf.save("user://best.cfg")


# ---------------------------------------------------------------- frame

func _process(delta: float) -> void:
	for pl in planets:
		if pl.visible:
			(pl.get_node("Body") as Node3D).rotate_y(delta * 0.03)
	match state:
		S.TITLE:
			if title_view != null:
				title_view.step(delta)
			else:
				_title_angle += delta * 0.05
				cam.position = Vector3(sin(_title_angle), 0.0, cos(_title_angle)) * 3000.0 + Vector3(0, 1300, 0)
				cam.look_at(Vector3.ZERO)
		S.FLY:
			if _land >= 0:
				_land_step(delta)
			else:
				_fly(delta)
			gates.cam_in() # a gate's far side: the camera follows the ship from its own side (scripts/gates.gd)
			_follow_cam(delta, false)
			gates.cam_out()
		S.PORT:
			if title_view != null:
				title_view.step(delta)
			if bot:
				_bot_port(delta)
		S.POPUP:
			if bot:
				_bot_wait -= delta
				if _bot_wait <= 0.0:
					if talk != null and talk.is_open():
						talk.choose(1 if pirates.size() > 0 else 0, true)
					else:
						hud.popup.choose(1 if pirates.size() > 0 else 0)
			if ((talk != null and talk.is_open()) or SwapView.is_up(self)) and _land < 0:
				_follow_cam(delta, false) # (keeps the ship drawn above the encounter box: _clear_console)
		_:
			pass
	_scale_systems()
	_size_ship()
	wonders.step(delta)


func _input(event: InputEvent) -> void:
	# a tap (or click, or key) skips a landing or lift-off
	if _land >= 0 and ((event is InputEventScreenTouch and event.pressed) or (event is InputEventMouseButton and event.pressed) \
			or (event is InputEventKey and event.pressed and not event.echo)):
		skip_land()
	if station_dock != null and station_dock.phase in [StationDock.IN, StationDock.OUT] and ((event is InputEventScreenTouch and event.pressed) \
			or (event is InputEventMouseButton and event.pressed)):
		station_dock.skip() # (a tap skips the slide into or out of a station's bay)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("dock"):
		dock_near()
	elif event.is_action_pressed("launch"):
		wing.toggle()
	elif event.is_action_pressed("map"):
		if state == S.MAP:
			close_map()
		else:
			open_map()


func _fly(delta: float) -> void:
	# The ship moves only while the stick is pushed (the user, 2026-12-21: "You should only move when you move your
	# joystick"): how far it is pushed is the thrust, which way sets the turn (straight up flies on, 45 degrees off or
	# more is a full turn, pulled back comes about); let go and it coasts to a stop (Ship.coast). Keys: W thrusts,
	# A/D turn. Hud.lever is no control any more: a held cruise for tools and the bot.
	var sv := hud.stick.value
	var thrust := clampf((sv.length() - 0.12) / 0.88, 0.0, 1.0)
	var steer := clampf(atan2(sv.x, sv.y) / (PI * 0.25), -1.0, 1.0) if thrust > 0.0 else 0.0
	steer += Input.get_axis("turn_left", "turn_right")
	if Input.is_action_pressed("throttle_up"):
		thrust = 1.0
	thrust = maxf(thrust, hud.lever.lever)
	if _leaving >= 0 or fold.mode == FoldDrive.F.FOLD:
		thrust = maxf(thrust, 0.9 if _leaving >= 0 else 1.0) # (the swoop out of orbit and a fold carry the ship)
	var firing := hud.fire_btn.held or Input.is_action_pressed("fire")
	if bot:
		var b := _bot_fly()
		steer = b.x
		firing = b.y > 0.5
		thrust = 1.0
	ship.steer = clampf(steer, -1.0, 1.0)
	ship.throttle = thrust
	ship.max_speed = run.max_speed() * (Data.RESERVE_SPEED if run.dry() else 1.0) # dry: reserve thrust only
	var was := ship.position
	fold.step(delta)
	ship.step(delta)
	dash.step(delta) # (a dash is laid over the ship's own move, then walked by the sweep like any move)
	_sweep(was)
	_burn_fuel(delta)
	if gates != null:
		gates.step_ship(was, delta)
	_orbit(delta)
	_push_out(ship, orbit_floor() if ship.sphere else ship_pad())
	run.advance(delta / DAY_SECONDS * fold.day_rate())
	_take_news()

	ship.cooldown -= delta
	if firing and ship.cooldown <= 0.0:
		ship.cooldown = run.fire_interval()
		_fire_player()
	_step_pirates(delta)
	wing.step(delta)
	_step_bullets(delta)
	if state != S.FLY:
		return
	_step_derelicts(delta)
	_step_traders(delta)

	near_planet = -1 # the nearest port in orbit reach (worlds without one can be orbited, not docked at)
	var near_best := INF
	for i: int in _nb_planets if orbit_reach < NB_REACH and _nb(ship.position) else PackedInt32Array(range(planets.size())):
		var over := ship.position.distance_to(Data.planet_pos(i)) - Data.planet_radius(i)
		if over < orbit_reach and over < near_best:
			near_best = over
			near_planet = i if Data.is_market(i) else -1
	if near_planet < 0:
		near_planet = lanes.dock_market(ship.position) # a capital's station docks you at the capital's market
	traffic.step(delta) # encounters are ships met out there, not a timer (the user's call, 2026-12-20)
	lanes.step(delta)
	if run.over():
		end_run()
		return
	hud.refresh()


func _follow_cam(delta: float, snap: bool) -> void:
	var vp := get_viewport().get_visible_rect().size
	var portrait := vp.y > vp.x
	# bigger hulls: the camera sits further back, though by less than the hull grows, so a carrier fills more of
	# the view than a small ship would (k 1.7 for the Drifter, 3.3 for the Barge; was 1-1.8 before the carriers)
	var k := pow(ship_size(), 0.75) * 0.88
	var pitch := deg_to_rad(clampf(cam_pitch if portrait else cam_pitch - 10.0, 2.0, 85.0))
	var dist: float = CAM_DIST[0 if portrait else 1] * k
	var fr := lanes.piracy.fight.frame() if lanes != null and lanes.piracy != null and not ship.sphere else Vector2(1.0, 0.0)
	dist *= fr.x # (a fight: drawn back a little and turned toward the target, so both are in view: Fight.frame)
	if lanes != null and lanes.piracy != null and not ship.sphere: # (a fight: lower behind you, so the target ahead is nearer the eye)
		pitch = maxf(pitch - deg_to_rad(lanes.piracy.fight.pitch_drop()), deg_to_rad(8.0))
	var down := minf(pitch + deg_to_rad(cam_below if portrait else CAM_BELOW_WIDE), deg_to_rad(89.0))
	var back := dist * cos(down)
	var up := gates.cam_up(dist * sin(down), ship.position) # low enough to pass through a gate
	var ahead := dist * sin(down) / tan(pitch) - back # (the look point: the view's centre ray meets the plane there)
	cam.keep_aspect = Camera3D.KEEP_WIDTH if portrait else Camera3D.KEEP_HEIGHT
	cam.fov = 62.0 + (fold.fov_add() if fold != null else 0.0)
	var f := _lagged_forward(delta, snap)
	if fr.y != 0.0:
		f = f.rotated(Vector3.UP, fr.y)
	# over a planet the camera's up is the ship's (eased to the planet's radius), so it rides behind and above
	# with the planet's curve filling the lower view
	var cu := ship.up if ship.sphere else Vector3.UP
	var want := ship.position - f * back + cu * up
	var look := ship.position + f * ahead
	if ship.sphere:
		# skimming a body: behind and over the ship along its radius, pitched a little further down than the cruise
		# camera, so the surface fills the play area above the console (the user: "you cant even see it behind the
		# ui") yet arriving barely moves the view (the user: "changes the camera angle too much"); blended in over
		# the flydown
		var o := orbit_ease()
		var ob := (orbit_cam_back if portrait else orbit_cam_back * 1.3) * k
		var ou := (orbit_cam_up if portrait else orbit_cam_up * 0.6) * k
		var p := deg_to_rad(orbit_cam_pitch if portrait else orbit_cam_pitch - 10.0)
		# landing (or lifting off): the camera follows the ship part of the way down, closer and lower, looking
		# further down, so the ground swells toward you (eased with the drop; pulled back up the same way)
		var ld := smoothstep(0.0, 1.0, _land_down()) if _land >= 0 else (1.0 if state == S.PORT and _landed else 0.0)
		ob *= lerpf(1.0, 0.3, ld)
		ou *= lerpf(1.0, 0.22, ld)
		p += deg_to_rad(28.0) * ld
		var ow := ship.position - f * ob + cu * ou
		want = want.lerp(ow, o)
		look = look.lerp(ow + (f * cos(p) - cu * sin(p)) * 30.0, o)
	want = _keep_out(want, 2.0)
	if snap:
		cam.position = want
	else:
		# over a body the camera keeps up tightly (eased in with the flydown, so the change of pace doesn't jolt)
		var base := 1.2 / maxf(cam_lag, 0.01) # (4 a second at the default 0.3, as before)
		var rate := lerpf(base, 10.0, orbit_ease()) if ship.sphere else base
		cam.position = cam.position.lerp(want, 1.0 - exp(-delta * rate * maxf(1.0, ship.speed / maxf(ship.max_speed, 1.0))))
	cam.position = _keep_out(cam.position, 2.0)
	if shake > 0.0:
		shake = maxf(0.0, shake - delta)
		look += Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * shake * 3.0
	var to := (look - cam.position).normalized()
	if absf(to.dot(cu)) < 0.999:
		cam.look_at(look, cu)
	_clear_console()
	if dash != null and not snap:
		cam.rotate_object_local(Vector3.BACK, dash.lean())


## The heading the chase camera follows: the ship's, eased over cam_lag (frame-rate free), so a turn shows the ship
## swinging round in the frame before the camera settles behind it. Over a body the orbit camera blends the lag out
## (its frame turns with the planet). A snap (dock, warp, start) takes the ship's at once.
func _lagged_forward(delta: float, snap: bool) -> Vector3:
	var f := ship.forward()
	if snap or _cam_f == Vector3.ZERO or cam_lag <= 0.0:
		_cam_f = f
		return f
	var g := _cam_f.lerp(f, 1.0 - exp(-delta / cam_lag))
	_cam_f = g.normalized() if g.length() > 0.001 else f # (a full about-turn passes through zero: take the ship's)
	if ship.sphere:
		_cam_f = _cam_f.lerp(f, orbit_ease()).normalized()
	return _cam_f


## Keeps the whole ship above the console (the user, 2026-12-21: "the ui covers the ship"): if any end of the hull
## (bow, stern, keel) would be drawn lower on the screen than a little above the console's top, the camera pitches
## down just enough to lift it clear. Worked out fresh each frame from where the ship is drawn, so it follows the
## console's real height on any screen and any hull size, and leaves the view alone when the ship is already clear.
func _clear_console() -> void:
	if hud == null or hud.console == null or not hud.console.is_visible_in_tree() or not ship.visible:
		return
	var vp := get_viewport().get_visible_rect().size
	var limit := hud.console.top() / maxf(hud.console.size.y, 1.0) - 0.035 # (a share of the screen's height)
	# while the encounter box is open, above the box instead, eased in and out so the view doesn't jump
	var box_open := (talk != null and talk.is_open()) or SwapView.is_up(self) # (the trader's swap view too)
	_talk_lift = move_toward(_talk_lift, 1.0 if box_open else 0.0, get_process_delta_time() * 2.5)
	if _talk_lift > 0.0 and (talk != null or SwapView.is_up(self)):
		var box_top := minf(talk.top_share() if talk != null and talk.is_open() else 1.0, SwapView.top_of(self))
		limit = lerpf(limit, minf(limit, box_top - 0.04), smoothstep(0.0, 1.0, _talk_lift))
	var f := ship.forward()
	var u := ship.up if ship.sphere else Vector3.UP
	var low := 0.0
	var hh := _half * ship_draw_k
	for p: Vector3 in [ship.position + f * hh.z, ship.position - f * hh.z, ship.position - u * hh.y]:
		if cam.is_position_behind(p):
			return
		low = maxf(low, cam.unproject_position(p).y / maxf(vp.y, 1.0))
	if low <= limit:
		return
	# the view's half-height as a slope: fov is across when the width is kept (portrait), else up and down
	var slope := tan(deg_to_rad(cam.fov) * 0.5)
	if cam.keep_aspect == Camera3D.KEEP_WIDTH:
		slope *= vp.y / maxf(vp.x, 1.0)
	var a := atan((low - 0.5) * 2.0 * slope) - atan((limit - 0.5) * 2.0 * slope)
	cam.rotate_object_local(Vector3.RIGHT, -minf(a, 0.6))


## p moved out of any planet drawn at true size, to pad above its surface (the camera never sits inside one).
func _keep_out(p: Vector3, pad: float) -> Vector3:
	for i in planets.size():
		if not planets[i].visible: # (a system far off: a point, drawn or not)
			continue
		var d := p - planets[i].position
		var m := Data.planet_radius(i) * planet_k[i] + pad
		if d.length() < m and d.length() > 0.01:
			p = planets[i].position + d.normalized() * m
	for s in stars.size():
		var ds := p - stars[s].position
		var ms := Data.star_radius(s) * star_k[s] + pad
		if ds.length() < ms and ds.length() > 0.01:
			p = stars[s].position + ds.normalized() * ms
	return p


## A long move in one frame (fold speed, a slow frame on a phone: 21 m at 15 fps) is walked in pieces of at most
## sweep_step, each pushed out of planets, stars, stations and the gates' walls, so the ship slides along what it
## meets instead of jumping past the push-out (a gate wall is only 19 thick; a station 15 + pad round).
var sweep_step := 4.0
func _sweep(was: Vector3) -> void:
	if ship.sphere:
		return
	var move := ship.position - was
	move.y = 0.0
	var n := ceili(move.length() / sweep_step)
	if n <= 1:
		return
	var beam: float = ship_beam()
	var at := was
	for k in n:
		ship.position = at + move / n
		_push_out(ship, ship_pad())
		if gates != null:
			for i in gates.gates.size():
				ship.position += gates._wall_push(i, ship.position, beam)
		at = ship.position


## The planets, stars and stations whose surface may be within NB_REACH of a place, kept for places within NB_MOVE of
## where the list was made: the ship's per-frame checks walk these few, not the whole galaxy (a fold on a slow phone
## runs _push_out ten times a frame). Places never move; star sizes are re-read by whoever walks the list.
const NB_MOVE := 400.0
const NB_REACH := 1200.0
var _nb_at := Vector3.INF
var _nb_planets := PackedInt32Array()
var _nb_stars := PackedInt32Array()
var _nb_stations: Array[Dictionary] = []


func _nb(p: Vector3) -> bool: # (true: the lists hold for p)
	if ship != null and _nb_at.distance_to(ship.position) > NB_MOVE:
		_nb_at = ship.position
		_nb_planets.clear()
		_nb_stars.clear()
		_nb_stations.clear()
		var reach := NB_MOVE + NB_REACH
		for i in planets.size():
			if _nb_at.distance_to(Data.planet_pos(i)) - Data.planet_radius(i) < reach:
				_nb_planets.append(i)
		for s in Data.SYSTEMS.size():
			if _nb_at.distance_to(Data.system_pos(s)) - Data.star_radius(s) * maxf(maxf(star_big, star_min), 1.0) < reach:
				_nb_stars.append(s)
		if lanes != null:
			for o in lanes.outposts:
				if String(o["kind"]).ends_with("station") and _nb_at.distance_to(o["pos"]) - float(o["rim"]) < reach:
					_nb_stations.append(o)
	return _nb_at.distance_to(p) <= NB_MOVE


func _push_out(n: Node3D, pad: float) -> void:
	var few := pad < NB_REACH * 0.5 and _nb(n.position)
	for i: int in _nb_planets if few else PackedInt32Array(range(planets.size())):
		var d := n.position - Data.planet_pos(i)
		var m := Data.planet_radius(i) + pad
		if d.length() < m:
			n.position = Data.planet_pos(i) + d.normalized() * m
	for s: int in _nb_stars if few else PackedInt32Array(range(Data.SYSTEMS.size())):
		var ds := n.position - Data.system_pos(s)
		if n == ship and ship.sphere and _ride == planets.size() + s:
			# riding this star: its surface is held at star_ride_radius, and the ship keeps pad over it
			var mr := star_ride_radius(s) + pad
			if ds.length() < mr:
				n.position = Data.system_pos(s) + ds.normalized() * mr
			continue
		var ms := Data.star_radius(s) * maxf(star_big, star_min) + pad + 10.0
		if ds.length() < ms:
			ms = _star_stop(s, pad + 10.0) # the star as drawn there
		if ds.length() < ms:
			n.position = Data.system_pos(s) + ds.normalized() * ms
	if gates != null:
		gates.push(n, pad) # off the gates' hulls
	if lanes != null:
		lanes.push(n, pad, _nb_stations if few else lanes.outposts) # outside the stations
	if n.position.length() > Data.WORLD_EDGE:
		n.position = n.position.normalized() * Data.WORLD_EDGE
	if not (n == ship and ship.sphere): # riding a planet's sphere the ship leaves the plane
		n.position.y = 0.0


# ---------------------------------------------------------------- combat

func _spawn_bullet(pos: Vector3, vel: Vector3, mine: bool, dmg: float) -> void:
	var mi := Fx.bolt(mine) # laser look: scripts/fx/fx.gd
	add_child(mi)
	Fx.muzzle(self, pos, mine)
	mi.position = pos
	mi.look_at(pos + vel)
	bullets.append({"node": mi, "vel": vel, "life": 1.3, "mine": mine, "dmg": dmg})


func _fire_player() -> void:
	var f := ship.forward()
	var dir := f
	var shot_speed := 150.0 + ship.speed
	var side := ship.right() * (1.0 if rng.randf() < 0.5 else -1.0)
	# (from the carrier's bow, off to one side of its beam)
	var from := ship.position + f * _half.z * 0.9 + side * _half.x * 0.6
	# aim help (Fight): led to the target within a wide cone of the nose, so the stick needs only rough aim
	var aimed := lanes.piracy.fight.aim(from, shot_speed) if lanes != null and lanes.piracy != null else Vector3.ZERO
	if aimed != Vector3.ZERO:
		dir = aimed
	_spawn_bullet(from, dir * shot_speed, true, run.gun_damage())
	bullets[-1]["aimed"] = aimed != Vector3.ZERO # (it bends a little toward the target on its way: Fight.bend)


## A fighter's shot (scripts/wing.gd): an ordinary bullet of the player's side.
func wing_fire(at: Vector3, dir: Vector3, dmg: float) -> void:
	_spawn_bullet(at, dir * 170.0, true, dmg)


## A fighter has been shot down: it is lost until a port replaces it.
func fighter_lost(at: Vector3) -> void:
	_blast(at, 4.0, Color(1.0, 0.55, 0.2))
	run.wing = maxi(0, run.wing - 1)
	hud.toast("ship", "-1", Color(1.0, 0.4, 0.3))


func _step_bullets(delta: float) -> void:
	for i in range(bullets.size() - 1, -1, -1):
		var b: Dictionary = bullets[i]
		var n: Node3D = b["node"]
		if b["mine"] and lanes != null and lanes.piracy != null:
			lanes.piracy.fight.bend(b, delta)
		n.position += (b["vel"] as Vector3) * delta
		b["life"] = float(b["life"]) - delta
		var hit := false
		if b["mine"]:
			for p in pirates:
				if p.position.distance_to(n.position) < Fight.hit_reach(p):
					if lanes != null and lanes.piracy != null:
						lanes.piracy.strike(p, float(b["dmg"])) # (its shield first, then the hit ends it)
					else:
						p.hp -= float(b["dmg"])
					hit = true
					break
			if not hit and lanes != null and lanes.skirmish != null and lanes.skirmish.hit(n.position, float(b["dmg"])):
				hit = true
			if not hit and lanes != null and lanes.piracy != null and lanes.piracy.hit(n.position, float(b["dmg"]), bool(b.get("aimed", false))):
				hit = true # (any ship, its towed cards, a wreck's loose cards: Piracy)
		elif wing.hit(n.position, float(b["dmg"])):
			hit = true # (a fighter in the way)
		elif lanes != null and lanes.piracy != null and lanes.piracy.tow_hit(n.position, float(b["dmg"]), String(b.get("by", "pirate"))):
			hit = true # (your towed hand is under your shield too)
			if state != S.FLY:
				return
		elif hits_ship(n.position):
			hit = true
			damage_player(float(b["dmg"]), String(b.get("by", "pirate")))
			if state != S.FLY: # wrecked: _clear_space has emptied the list already
				return
		if hit:
			Fx.impact(self, n.position, b["vel"], b["mine"], 1.0 if b["mine"] else clampf(ship_size() * 0.5, 1.0, 2.5))
		if hit or float(b["life"]) <= 0.0:
			n.queue_free()
			bullets.remove_at(i)
		if state != S.FLY:
			return


func _step_pirates(delta: float) -> void:
	Pirate.separate(pirates, 14.0)
	for i in range(pirates.size() - 1, -1, -1):
		var p := pirates[i]
		ShipRig.arm(self, p) # (a pirates' ship opens for the fight: scripts/ship_rig.gd)
		# its mark: the carrier, or one of its fighters if one is nearer it (they keep a smaller gap from a fighter)
		var mark := ship.position
		var mark_vel := ship.forward() * ship.speed
		p.gap = 12.0 + 3.0 * ship_size() # the carrier's half-length and a margin, from its centre
		var f := wing.nearest(p.position, minf(p.position.distance_to(ship.position) - ship_size() * 3.0, 90.0))
		if not f.is_empty():
			mark = (f["node"] as Node3D).position
			mark.y = 0.0
			mark_vel = f["vel"]
			p.gap = 8.0
		var may_fire := true
		var turns := f.is_empty() and lanes != null and lanes.piracy != null
		if turns:
			# raiders attack in turns from ahead, a run-in and a break, the rest waiting where you can see them (Fight)
			var mk: Array = lanes.piracy.fight.mark_for(p, delta)
			mark = mk[0]
			mark_vel = mk[1]
			may_fire = mk[2]
		var fire := p.step(delta, mark, mark_vel) and may_fire
		if turns:
			fire = lanes.piracy.fight.fires(p, delta) # (only the raider on its run, at its own rate: Fight)
		_push_out(p, 5.0)
		if fire:
			mark = ship.position # (a run-in fires at you)
			var t := p.position.distance_to(mark) / 130.0
			var aim := (mark + mark_vel * t * 0.7 - p.position).normalized()
			_spawn_bullet(p.position + p.forward() * 3.0, aim * 130.0, false, p.damage)
			bullets[-1]["by"] = "patrol" if p.has_meta("kill") else "pirate" # (who downs you decides the hand's fate)
		if p.hp <= 0.0:
			_blast(p.position, 9.0, Color(1.0, 0.55, 0.2))
			var loot := rng.randi_range(40, 120) + int(run.day)
			run.gold += loot
			hud.toast("coin", "+%d" % loot, Icon.GOLD)
			p.queue_free()
			pirates.remove_at(i)
			continue
		var dist := p.position.distance_to(ship.position)
		if dist > 450.0 or (p.leaving and dist > 260.0):
			# out of the fight: it flies on and shrinks away out of sight (Traffic.depart), no longer shooting or shot
			traffic.depart(p)
			pirates.remove_at(i)
			if pirates.is_empty() and not p.leaving:
				hud.toast("check", "")


## Does a shot at p hit the carrier? Inside its model's box (grown by a metre), turned with the hull: a long carrier
## is no ball, and a standing one (the Barge) no capsule along its length either.
func hits_ship(p: Vector3) -> bool:
	var g := ship.model.get_child(0) as Node3D
	var q := g.global_transform.affine_inverse() * p # (model metres)
	return _hull_box.has_point(q)


## A hit of d on your ship by `by` ("pirate", "patrol"...; "" a bump). The shield is all (the user: "if you get hit
## without shields thats it"): Piracy.absorb takes it from the shield or downs you.
func damage_player(d: float, by := "pirate") -> void:
	if lanes != null and lanes.piracy != null:
		lanes.piracy.absorb(d, by) # (its own looks: no red wash over the screen)
		return
	run.hull -= d
	shake = 0.35
	hud.flash()
	if run.hull <= 0.0:
		_wrecked()


func _wrecked(by := "") -> void:
	# downed (hit with the shield gone): RunState.downed settles the hand and the tow; or the run ends there
	var nearest := nearest_port()
	run.downed(by, nearest, ship.position.distance_to(Data.planet_pos(nearest)))
	_clear_space()
	if run.over():
		end_run()
		return
	run.advance(5.0)
	_take_news()
	hud.refresh() # (the hand and days have changed; the strip is refreshed only while flying, so the box showed the old hold)
	state = S.POPUP
	_bot_wait = 0.5
	hud.flight.hide()
	var vars := {"port": Data.planet_name(nearest), "days": 5}
	_talk().open({"bust": "", "icon": "pirate", "color": Color(1.0, 0.4, 0.3), "text": _say("wrecked", "narrator", vars), "choices": [
		{"text": EncounterLines.choice("go_on"), "note": "+5 days", "note_color": Icon.AMBER,
			"reply": _say("wrecked_ok", "narrator", vars), "do": func() -> void: _dock(nearest, false)},
	]})


func _blast(pos: Vector3, size: float, c: Color) -> void:
	Sound.blast(pos, size) # (the bang: scripts/sound.gd)
	var b := Models.blast(c)
	add_child(b)
	b.position = pos
	b.scale = Vector3.ONE * 0.3
	var m := b.material_override as StandardMaterial3D
	var tw := b.create_tween()
	tw.set_parallel(true)
	tw.tween_property(b, "scale", Vector3.ONE * size, 0.45)
	tw.tween_property(m, "albedo_color:a", 0.0, 0.45)
	tw.chain().tween_callback(b.queue_free)


# ---------------------------------------------------------------- encounters

func dev_encounter(k: int) -> void:
	if state == S.FLY:
		traffic.dev_spawn(k)


## Dev: pays for and buys the next hull in the list (wraps round to the first).
func dev_next_hull() -> void:
	var h := (run.kind + 1) % Data.HULLS.size()
	while not Data.for_sale(h):
		h = (h + 1) % Data.HULLS.size()
	run.gold += run.hull_cost(h)
	if buy_hull(h) and state == S.PORT:
		hud.port.rebuild()


func dev_warp() -> void:
	if state != S.FLY:
		return
	var target := course if course >= 0 else _next_market(docked_at)
	var pp := Data.planet_pos(target)
	var out := (ship.position - pp)
	out.y = 0.0
	out = out.normalized()
	ship.position = pp + out * (Data.planet_radius(target) + 50.0)
	ship.heading = atan2(out.x, out.z)
	_follow_cam(1.0, true)


## A pirate group has reached the ship (Traffic): they join the fight list and their leader speaks (TalkBox): pay,
## fight, or fold away (new: engages the fold drive once the box closes, so they are outrun as any chase is).
func meet_pirates(group: Array) -> void:
	var n := group.size()
	for p in group:
		pirates.append(p)
	var demand := maxi(60, int(run.net_worth() * 0.12))
	state = S.POPUP
	_bot_wait = 0.5
	var vars := {"demand": demand}
	var can_fold := ShipModules.components(run).has("fold")
	_talk().open({"bust": "pirate", "color": Color(1.0, 0.4, 0.3), "name": EncounterLines.name_for("pirate", rng),
		"who": "Pirates" if n < 1 else "Pirates, %d %s" % [n, "ship" if n == 1 else "ships"], "text": _say("pirate_meet", "pirate", vars), "choices": [
		{"text": EncounterLines.choice("pay", vars), "note": "-%d" % demand, "note_color": Icon.GOLD,
			"enabled": run.gold >= demand, "reason": EncounterLines.REASONS["gold"],
			"reply": _say("pirate_paid", "pirate"), "mood": "friendly", "do": func() -> void: _pay_pirates(demand)},
		{"text": EncounterLines.choice("fight"), "note": "Cards at risk", "note_color": Color(1.0, 0.45, 0.35),
			"reply": _say("pirate_fight", "pirate"), "mood": "hostile", "do": _resume},
		{"text": EncounterLines.choice("fold"), "note": "Spice", "note_color": Color(1.0, 0.6, 0.2),
			"enabled": can_fold and not run.dry(), "reason": EncounterLines.REASONS["no_fold" if not can_fold else "dry"],
			"reply": _say("pirate_fold", "pirate"), "do": _fold_away},
	]})


## A faction patrol meets you (Lanes._patrols, by run.patrol_mood): "stop" an inspection (open the hold: contraband,
## the jokers, is taken; or refuse), "attack" a fight: its warships turn on you as hostile ships (Lanes.turn_hostile).
## Reputation moves by run.rep_event. Words in EncounterLines (patrol_*); look and rules Claude's.
func meet_patrol(g: Dictionary, mood: String) -> void:
	var f := int(g.get("fac", -1))
	var v := String(Data.FACTIONS[f].name) if f >= 0 else "Corith"
	state = S.POPUP
	_bot_wait = 0.5
	var spec := {"bust": "trader", "color": _voice_color(v), "name": EncounterLines.name_for("%s patrol" % v, rng), "who": "%s patrol" % v}
	if mood == "attack":
		for p in lanes.turn_hostile(g):
			pirates.append(p)
		var can_fold := ShipModules.components(run).has("fold")
		spec["text"] = _say("patrol_attack", v)
		spec["mood"] = "hostile"
		spec["choices"] = [
			{"text": EncounterLines.choice("fight"), "note": "Cards at risk", "note_color": Color(1.0, 0.45, 0.35),
				"reply": _say("patrol_fight", "narrator"), "by": "narrator", "do": func() -> void:
					if f >= 0:
						run.rep_event(f, "fight_patrol")
					_resume()},
			{"text": EncounterLines.choice("fold"), "note": "Spice", "note_color": Color(1.0, 0.6, 0.2),
				"enabled": can_fold and not run.dry(), "reason": EncounterLines.REASONS["no_fold" if not can_fold else "dry"],
				"reply": _say("patrol_fold", v), "do": _fold_away},
		]
	else:
		var found := 0
		for c in run.hand:
			found += 1 if Cards.is_joker(c) else 0
		spec["text"] = _say("patrol_stop", v)
		spec["choices"] = [
			{"text": EncounterLines.choice("submit"), "note": "Contraband taken" if found > 0 else "",
				"note_color": Color(1.0, 0.45, 0.35),
				"reply": _say("patrol_found" if found > 0 else "patrol_clean", v), "mood": "hostile" if found > 0 else "friendly", "do": func() -> void:
					if found > 0:
						for i in range(run.hand.size() - 1, -1, -1):
							if Cards.is_joker(run.hand[i]):
								run.hand.remove_at(i)
								run.hand_from.remove_at(i)
						run._sync()
						if f >= 0:
							run.rep_event(f, "contraband")
					_resume()},
			{"text": EncounterLines.choice("refuse_inspection"), "note": "Reputation", "note_color": Color(1.0, 0.6, 0.2),
				"reply": _say("patrol_refused", v), "mood": "hostile", "do": func() -> void:
					if f >= 0:
						run.rep_event(f, "refused_inspection")
					_resume()},
		]
	_talk().open(spec)


## The encounter box (built on first use, over the HUD).
func _talk() -> TalkBox:
	if talk == null:
		talk = TalkBox.new()
		talk.main = self
		hud.add_child(talk)
	return talk


## A line of kind in voice v (EncounterLines, a random variant).
func _say(kind: String, v: String, vars := {}) -> String:
	return EncounterLines.line(kind, v, rng, vars)


## Pirates: fold away instead of paying or fighting.
func _fold_away() -> void:
	_resume()
	if fold != null and not fold.busy():
		fold.toggle()


func _pay_pirates(demand: int) -> void:
	run.gold -= demand
	for p in pirates:
		p.leaving = true
	_resume()


## The port nearest the ship (towing goes there).
func nearest_port() -> int:
	var nearest := 0
	var nd := INF
	for i in Data.markets():
		var d := ship.position.distance_to(Data.planet_pos(i))
		if d < nd:
			nd = d
			nearest = i
	return nearest


## Spice burnt this frame (Data.burn: cruise slowly, the fold fast, fighters a little; drifting and stopped burn
## nothing). Running dry drops the fold and offers a tow, once each time the tank empties.
func _burn_fuel(delta: float) -> void:
	if bot and run.fuel < 1.0:
		run.fuel = 1.0 # (the bot refuels at port; it never strands the smoke test)
	var share := ship.speed / maxf(run.max_speed(), 1.0)
	var had := not run.dry()
	run.burn(delta, minf(share, 1.0), fold.busy() and fold.mode == FoldDrive.F.FOLD, wing.out.size() if wing != null else 0)
	if had and run.dry():
		if fold.busy():
			fold.toggle() # (drops it)
		_offer_tow()


## The tank ran dry out there: a tow to the nearest port for gold and days, or crawl on (reserve thrust).
func _offer_tow() -> void:
	if state != S.FLY or bot:
		return
	var port := nearest_port()
	var cost := run.tow_cost(ship.position.distance_to(Data.planet_pos(port)))
	state = S.POPUP
	var vars := {"port": Data.planet_name(port), "days": 3}
	_talk().open({"bust": "", "icon": "fuel", "color": Color(1.0, 0.6, 0.2), "text": _say("dry", "narrator"), "choices": [
		{"text": EncounterLines.choice("tow", vars), "note": "-%d  +3 days" % cost, "note_color": Icon.GOLD,
			"enabled": run.gold >= cost, "reason": EncounterLines.REASONS["gold"],
			"reply": _say("tow_yes", "narrator", vars), "do": func() -> void: _tow(port, cost)},
		{"text": EncounterLines.choice("crawl"), "reply": _say("tow_no", "narrator"), "do": _resume},
	]})


func _tow(port: int, cost: int) -> void:
	run.gold -= cost
	run.advance(3.0)
	_take_news()
	_clear_space()
	_dock(port, false)


## The run's end wins over any open box: the encounter box is shut without taking its choice (its Done would
## resume flight over the end card), the swap view, the trade screen's letters and sets, the chart's order; the
## hand view sweeps itself back when the state leaves POPUP.
func _close_boxes() -> void:
	if talk != null and talk.visible:
		talk.hide()
	if has_meta("swap_view"):
		(get_meta("swap_view") as SwapView).close()
	if hud != null and hud.port != null and hud.port._exchange != null:
		hud.port._exchange.close_boxes()
	if hud != null and hud.map != null and hud.map._dcard != null:
		hud.map._dcard.hide()


func _resume() -> void:
	if state == S.END: # (a box closing after the run ended: the end card stays)
		return
	state = S.FLY
	hud.show_flight()


func _step_derelicts(delta: float) -> void:
	for i in range(derelicts.size() - 1, -1, -1):
		var d := derelicts[i]
		d.rotate_y(delta * 0.4)
		d.rotate_x(delta * 0.15)
		var dist := d.position.distance_to(ship.position)
		if dist < 10.0 and not d.has_meta("left"):
			# met it: the narrator describes it, board or leave (a left wreck stays where it is, never asked again)
			if state == S.FLY and not fold.busy():
				_meet_wreck(d)
				return
		elif dist > 900.0:
			d.queue_free()
			derelicts.remove_at(i)


## The ship has flown up to a trader (Traffic): its captain speaks in their house's voice (TalkBox, EncounterLines),
## buying what you carry or selling a good cheap.
func meet_trader(t: Node3D) -> void:
	if run.traders != null: # (since 2026-12-23 every trader is a real one with a hand: the made-up offers below are unused)
		var i := int(t.get_meta("trader")) if t != null and is_instance_valid(t) and t.has_meta("trader") \
				else (t.get_instance_id() if t != null else 0) % run.traders.list.size()
		meet_lane_trader(i, _trader_voice(t))
		return
	var held: Array[int] = []
	for g in Data.GOODS.size():
		if run.cargo[g] > 0:
			held.append(g)
	state = S.POPUP
	_bot_wait = 0.5
	var v := _trader_voice(t)
	var who := v if v != "trader" else "Free trader"
	if v == "Corith":
		who = "The Throne"
	var spec := {"bust": "trader", "color": _voice_color(v), "name": EncounterLines.name_for(v, rng), "who": who}
	if held.size() > 0 and rng.randf() < 0.5:
		# buys what you carry at a premium
		var g: int = held[rng.randi_range(0, held.size() - 1)]
		var q := run.cargo[g]
		var each := roundi(Data.good_base(g) * Cards.LOT * rng.randf_range(1.3, 1.6)) # a card is a lot
		var vars := {"q": q, "good": String(Data.GOODS[g]["name"]), "total": q * each}
		spec["text"] = _say("trader_buys", v, vars)
		spec["choices"] = [
			{"text": EncounterLines.choice("sell", vars), "note": "+%d" % (q * each), "note_color": Icon.GOLD,
				"reply": _say("trader_deal", v), "do": _trader_buys.bind(g, q, each)},
			{"text": EncounterLines.choice("keep"), "reply": _say("trader_no", v), "do": _resume},
		]
	else:
		# sells a good cheap
		var g: int = Cards.RANK_GOOD[rng.randi_range(0, Cards.RANK_GOOD.size() - 1)] # (goods that are cards)
		var q := mini(rng.randi_range(1, 3), run.space()) # cards
		var each := roundi(Data.good_base(g) * Cards.LOT * rng.randf_range(0.45, 0.7))
		var shown := maxi(q, 1) # (with a full hold it still names a lot, dimmed)
		var cost := shown * each
		var vars := {"q": shown, "good": String(Data.GOODS[g]["name"]), "total": cost}
		spec["text"] = _say("trader_sells", v, vars)
		spec["choices"] = [
			{"text": EncounterLines.choice("buy", vars), "note": "-%d" % cost, "note_color": Icon.GOLD,
				"enabled": q > 0 and run.gold >= cost, "reason": EncounterLines.REASONS["hold" if q <= 0 else "gold"],
				"reply": _say("trader_deal", v), "do": _trader_sells.bind(g, q, each)},
			{"text": EncounterLines.choice("no"), "reply": _say("trader_no", v), "do": _resume},
		]
	_talk().open(spec)


## A lane trader (RunState.traders, LaneTraders) shows its real hand (the user, 2026-12-23: "The npc traders should be
## real traders, and should haul their hands behind them"): buy one of its cards (it asks more for one its own set
## needs) or sell it one of yours (it pays gladly for one that completes its set); up to two deals, then Done.
func meet_lane_trader(i: int, v := "trader", deals := 0) -> void:
	var lt: LaneTraders = run.traders
	var t: Dictionary = lt.list[i]
	if int(t.side) >= 0:
		v = String(Data.FACTIONS[int(t.side)].name)
	state = S.POPUP
	_bot_wait = 0.5
	var want := "cheap cards"
	match String(t.goal.kind):
		"suit":
			want = "%s cards" % String(Data.FACTIONS[int(t.goal.v)].name)
		"rank":
			want = String(Data.GOODS[Cards.RANK_GOOD[int(t.goal.v) - 2]].name)
		"run":
			want = "a run"
	var choices: Array = []
	var bids_any := false # (nothing to swap with an empty-handed trader that bids on none of yours: no "Trade cards")
	for c: int in run.hand:
		bids_any = bids_any or int(lt.bid(i, c).gold) > 0
	if deals < 2 and not bot and SwapView.ON and ((t.hand as Array).is_empty() and not bids_any):
		pass # nothing to trade: only the parting choice below
	elif deals < 2 and not bot and SwapView.ON:
		# its cards above, your hand below, the deal between (scripts/ui/swap_view.gd); the bot keeps the choices
		choices.append({"text": EncounterLines.choice("swap"), "do": func() -> void: SwapView.open_for(self, i, v, deals)})
	elif deals < 2:
		var off := lt.offer(i)
		for j in off.size():
			var o: Dictionary = off[j]
			choices.append({"text": EncounterLines.choice("lane_buy", {"card": "%s %s" % [String(Data.FACTIONS[Cards.suit(int(o.card))].name), Cards.name_of(int(o.card))]}), "note": "-%d" % int(o.ask),
				"note_color": Icon.GOLD, "enabled": run.gold >= int(o.ask) and run.space() > 0,
				"reason": EncounterLines.REASONS["gold" if run.space() > 0 else "hold"],
				"reply": _say("trader_deal", v), "do": func() -> void:
					lt.player_buy(i, j)
					meet_lane_trader(i, v, deals + 1)})
		var bids: Array = []
		for k in run.hand.size():
			var b := lt.bid(i, run.hand[k])
			if int(b.gold) > 0:
				bids.append([float(b.gold) * (2.0 if b.need else 1.0), k, b])
		bids.sort_custom(func(a, b) -> bool: return float(a[0]) > float(b[0]))
		for x in bids.slice(0, 2):
			var k: int = x[1]
			choices.append({"text": EncounterLines.choice("lane_sell", {"card": "%s %s" % [String(Data.FACTIONS[Cards.suit(run.hand[k])].name) if not Cards.is_joker(run.hand[k]) else "", Cards.name_of(run.hand[k])]}), "note": "+%d" % int(x[2].gold),
				"note_color": Icon.GOLD, "reply": _say("trader_deal", v), "do": func() -> void:
					lt.player_sell(i, k)
					meet_lane_trader(i, v, deals + 1)})
	choices.append({"text": EncounterLines.choice("done" if deals > 0 else "no"), "reply": _say("trader_no", v), "do": _resume})
	_talk().open({"bust": "trader", "color": _voice_color(v), "name": EncounterLines.trader_name(v, i), "who": v if v != "trader" else "Free trader",
		"mood": mood_of(int(t.side)), "text": _say("lane_offer", v, {"want": want}), "choices": choices})


## How faction f's people sound to you (Voice.MOODS): hostile or friendly by your standing, "" between and for others.
func mood_of(f: int) -> String:
	return ["hostile", "", "", "friendly", "friendly"][run.rep_step(f)] if f >= 0 else ""


## Whose voice a trader speaks in: the faction that holds the system it flies in (Data.FACTIONS), the throne at
## Corith, else a free trader.
func _trader_voice(t: Node3D) -> String:
	var p := t.position if t != null and is_instance_valid(t) else ship.position
	var s := Data.system_at(p)
	if s < 0:
		return "trader"
	if Data.system_name(s) == "Corith":
		return "Corith"
	var n := Data.faction_name(s)
	return n if n != "" and EncounterLines.NAMES.has(n) else "trader"


func _voice_color(v: String) -> Color:
	for f: Dictionary in Data.FACTIONS:
		if String(f.name) == v:
			return f.col
	return Lanes.HOUSE_GLOW.get(v, Icon.AMBER)


## The ship has flown into a wreck: the narrator describes it; board it (the old pickup) or leave it.
func _meet_wreck(d: Node3D) -> void:
	state = S.POPUP
	_bot_wait = 0.5
	var g := rng.randi_range(0, Data.GOODS.size() - 1)
	var q := rng.randi_range(1, 2) # cards
	var gold := rng.randi_range(20, 90)
	var fits := mini(q, run.space())
	var got := "%d gold" % gold if fits <= 0 else "%d %s and %d gold" % [fits, String(Data.GOODS[g]["name"]), gold]
	_talk().open({"bust": "", "icon": "crate", "color": Color(0.75, 0.8, 0.85), "text": _say("wreck", "narrator"), "choices": [
		{"text": EncounterLines.choice("board"), "note": "Unknown", "note_color": Color(0.75, 0.8, 0.85),
			"reply": _say("wreck_take", "narrator", {"got": got}), "do": func() -> void: _board_wreck(d, g, q, gold)},
		{"text": EncounterLines.choice("leave"), "reply": _say("wreck_leave", "narrator"), "do": _leave_wreck.bind(d)},
	]})


func _leave_wreck(d: Node3D) -> void:
	if is_instance_valid(d):
		d.set_meta("left", true)
	_resume()


func _board_wreck(d: Node3D, g: int, q: int, gold: int) -> void:
	var got := run.add_cargo(g, q, 0)
	run.gold += gold
	if got > 0:
		hud.toast("good", "+%d %s" % [got, String(Data.GOODS[g]["name"])], Data.good_color(g))
	hud.toast("coin", "+%d" % gold, Icon.GOLD)
	var i := derelicts.find(d)
	if i >= 0:
		derelicts.remove_at(i)
	if is_instance_valid(d):
		if traffic.has_method("vanish"):
			traffic.call("vanish", d, 0.35) # (shrinks to nothing as it is taken aboard)
		else:
			d.queue_free()
	_resume()


func _step_traders(delta: float) -> void:
	for i in range(traders.size() - 1, -1, -1):
		var t := traders[i]
		var h := t.rotation.y
		t.position += Vector3(-sin(h), 0.0, -cos(h)) * 48.0 * delta
		if t.position.distance_to(ship.position) > 700.0:
			t.queue_free()
			traders.remove_at(i)


func _trader_buys(g: int, q: int, each: int) -> void:
	run.gold += q * each
	run.drop_good(g)
	_resume()


func _trader_sells(g: int, q: int, each: int) -> void:
	run.gold -= q * each
	run.add_cargo(g, q, each)
	_resume()


## The next port in the list after planet i (wrapping round).
func _next_market(i: int) -> int:
	for k in range(1, planets.size() + 1):
		if Data.is_market((i + k) % planets.size()):
			return (i + k) % planets.size()
	return i


# ---------------------------------------------------------------- bot (tests and the preview film)

func _bot_fly() -> Vector2:
	if course < 0:
		# one of the three nearest ports: a trader's hop, not a random port across the galaxy (a far pick took more than
		# the smoke test's two minutes to reach, so it saw no dock)
		var ports := Data.markets()
		ports.erase(docked_at)
		var here := ship.position
		ports.sort_custom(func(a: int, b: int) -> bool: return here.distance_to(Data.planet_pos(a)) < here.distance_to(Data.planet_pos(b)))
		course = ports[rng.randi_range(0, mini(2, ports.size() - 1))]
	var target := Data.planet_pos(course)
	var fire := 0.0
	if pirates.size() > 0:
		target = pirates[0].position
		fire = 1.0
		if wing.out.is_empty() and wing.usable(): # the carrier's fighters join in
			wing.toggle()
	var to := target - ship.position
	# go round stars
	for s in Data.SYSTEMS.size():
		var off := ship.position - Data.system_pos(s)
		if off.length() < _star_stop(s, ship_pad() + 10.0) + 100.0: # its drawn surface where the ship would meet it
			to += off.normalized() * 200.0
	var want := atan2(-to.x, -to.z)
	var diff := wrapf(want - ship.heading, -PI, PI)
	if near_planet == course and pirates.is_empty():
		dock_near()
	return Vector2(clampf(-diff * 2.0, -1.0, 1.0), fire)


func _bot_port(delta: float) -> void:
	_bot_wait -= delta
	if _bot_wait > 0.0:
		return
	_bot_wait = 0.6
	for g in Data.GOODS.size():
		run.sell_all(docked_at, g)
	var nxt := run.kind + 1
	while nxt < Data.HULLS.size() and not Data.for_sale(nxt):
		nxt += 1
	if nxt < Data.HULLS.size() and run.gold >= run.hull_cost(nxt) + 800:
		buy_hull(nxt)
	var pick := 0
	var low := INF
	for g in Data.GOODS.size():
		if not Data.sells(docked_at, g): # (a port sells six kinds at most)
			continue
		var r := float(run.price(docked_at, g)) / Data.good_base(g)
		if r < low:
			low = r
			pick = g
	run.fill(docked_at) # the tank first, so the bot never strands itself
	run.buy_max(docked_at, pick)
	if run.hull < run.max_hull() * 0.6:
		run.repair()
	course = -1
	undock()


## The territory game's news (RunState.news): one line each, a toast, never a pop-up; and when a system changed hands,
## its capital station is repainted (Lanes.refresh_factions; fleets re-dress on their own at trip ends).
func _take_news() -> void:
	# (never during a fight; the hails' shared pause and planet clearance: never on the first frames after a take-off
	# or over a landing)
	if state == S.FLY and (traffic == null or traffic.may_meet()) and not run.bribe_offer().is_empty():
		meet_envoy(run.offer)
	if run.news.is_empty():
		return
	for line in run.news:
		hud.toast("map", line)
	run.news.clear()
	if lanes != null:
		lanes.refresh_factions()


## A rival's envoy offers a bribe to switch sides (RunState.bribe_offer; the user, 2026-12-23: "Maybe they can try to
## bribe you to switch sides mid game via event"). Take it and switch, refuse (your side thanks you), or play along
## (a smaller sum to sell one hand in their space; risky). Lines in EncounterLines "envoy_*".
func meet_envoy(offer: Dictionary) -> void:
	var f := int(offer.faction)
	var v := String(Data.FACTIONS[f].name)
	state = S.POPUP
	_bot_wait = 0.5
	var vars := {"gift": offer.say_gift, "side": Data.FACTIONS[run.side].name, "f": v}
	_talk().open({"bust": "trader", "color": _voice_color(v), "name": EncounterLines.name_for(v, rng), "who": "%s envoy" % v,
		"mood": "friendly", "text": _say("envoy_offer", v, vars), "choices": [
		{"text": EncounterLines.choice("switch", vars), "note": String(offer.say_gift), "note_color": Icon.GOLD,
			"reply": _say("envoy_taken", v), "do": func() -> void:
				var line := run.take_bribe()
				hud.toast("map", line)
				refit_ship()
				if lanes != null:
					lanes.refresh_factions()
				_resume()},
		{"text": EncounterLines.choice("refuse"), "note": "+300", "note_color": Icon.GOLD,
			"reply": _say("envoy_refused", v), "mood": "", "do": func() -> void:
				hud.toast("map", run.refuse_bribe())
				_resume()},
		{"text": EncounterLines.choice("along"), "note": "Risky", "note_color": Color(1.0, 0.6, 0.2),
			"reply": _say("envoy_along", v), "do": func() -> void:
				hud.toast("coin", run.play_along(), Icon.GOLD)
				_resume()},
	]})
