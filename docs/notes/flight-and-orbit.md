# Sirocco notes: flight, camera, dash, orbit, landing

Main (`scripts/main.gd`) flies the ship; `scripts/ship.gd` moves it. Fold and wake: `fold-and-wake.md`. The
controls: `console.md`.

## Basics

- No physics engine in play: ships, shots and hits are moved and checked by distance in `main.gd`.
- Everything happens on the plane y = 0; `Ship.heading` is yaw, forward is `(-sin h, 0, -cos h)`. Except the player's ship
  over a planet (`ship.sphere`, see Orbit): then `ship.forward()` is `ship.dir`, 3D, and `heading` only follows it.

## Chase camera

**The chase camera keeps the ship above the console and lags a little** (the user, 2026-12-21, on an iPhone: "the
ui covers the ship", "the camera should lag a bit behind movements"): `Main._clear_console` projects the hull's
bow, stern and keel each frame and, if any is drawn lower than 3.5% of the screen above `hud.console.top()`, pitches
the camera down just enough (any screen, any hull, orbit included; no change when already clear).
`Main._lagged_forward` eases the heading the camera follows over `cam_lag` (0.3 s, dev slider "camera lag"; the
position's ease rate is 1.2 / cam_lag, 4 a second as before), frame-rate free; the orbit frame blends the lag
out, and snaps take the ship's heading at once. Numbers Claude's picks.

**Cruise pitch** (the user, 2026-12-23: "The camera needs to be a tad more top down as well"): `Main.cam_pitch`
(33 degrees, sideways 10 less; dev slider "camera pitch"; it was ~23.4) is the one number. The camera keeps its
distance from the ship (`CAM_DIST` 27.6 / 24.2 sideways, times k) and the ship its place on screen (`cam_below`
3 degrees under the view's centre upright, about half way down a phone, so the hand towed behind hangs below it
to the console (the coordinator, after the user's "Your hand should be towed in a line behind you"; it was 20.1,
~62% down; dev slider "ship below centre"), `CAM_BELOW_WIDE` 11 sideways), so raising the pitch raises and tilts the camera and only the angle
changes; the look point is where the view's centre meets the plane. Gates still lower it (`gates.cam_up`).
`tools/cam_shots.gd` (`--pitch=23.4` the old view) takes stills in open space, by a lane, at a planet and folding.

## The dash

**The dash** (the user, 2026-12-23: "Lets add a dash / dodge as well, by swiping"): `scripts/dash.gd` (`Dash`,
`Main.dash`; hooks: `dash.step` after `Ship.step` and before `_sweep`, `dash.lean()` rolls the camera, `stop()` in
`_clear_space`). A flick on the open view above the console (`SWIPE` 8% of the short side within `SWIPE_TIME` 0.16 s;
its own touch tracking in `_input`, never handled, so the stick and taps keep theirs): left/right a dodge with a barrel
roll, up ahead, down brakes and slips back; screen directions as seen, diagonals blend. Keys: double tap or Shift
with a steering key; a real mouse swipe (emulated mouse ignored). A displacement eased over `TIME` 0.35 s (1.3x for
the Barge), ~2.6 widths across (1.8 for big hulls), laid over the ship's own move, so speed and heading are kept;
the sweep walks it, so it never enters a solid. `COOLDOWN` 1.5 s a charge, 2 charges for hulls up to size 3; the
engines dim while none is left and flash back. Not in orbit, landing, leaving, by a tube, folding or docked; no spice.
`dodging` (10-65% of the dash) and `dir` for shots, grabs and the tow (acd1e's). A one-time swipe mark over the ship
the first fight (`user://settings.cfg` dash/hinted). Looks: Fx flash and glow on the far side, a fading streak plume.
`tools/dash_check.gd` (fake fingers with the stick held, taps, slow drags, stick flicks, charges, keys, folding, a
planet edge; `--clip`): fails 0 at 390x844, 360x640, 844x390; a dodge 23.24 across at 15, 30 and 60 fps.
Numbers Claude's.

## Orbit: flying over the whole planet

**Orbit: flying over the whole planet** (the user, 2026-12-20: "Once you get into the orbit of the of a planet you
should be able to fly around it", "And then you can leave the planet to return to the interstellar medium", then
"The orbit movement doesnt work, you should be able to fly over all points north pole south pole etc."; that
REPLACES Claude's first pick, an equator-only circle on the plane). Within `orbit_reach` (28, was 70; the user: "The
transition zone to orbit is too far out") of a planet's surface the ship rides the planet as a sphere
(`Ship.sphere`, `dir`, `up`; `Main._orbit`): the stick turns the nose
about the planet's radius and the throttle carries it along the surface, so great circles reach the poles and the
far side. The stick's up/down climbs and dives (`orbit_climb` 22/s, between `orbit_floor` (1.4 + 1.2 x hull size, level
flight, so lower than `ship_pad`) and `orbit_reach`), the height is held when let go; on arrival and after undocking
it settles `orbit_alt` (1.2 x hull size) over the cloud tops, ~3.5-4 over the ground (the user: "You orbit too far off
the planet you cant even see it behind the ui"; it was ~13). Entering and leaving are one swoop played either way
(the user: "The transition to orbit needs to be way faster",
then "The orbit entrance needs to be just like the exit", then "the ship needs a smooth flydown animarion it feels too
abrupt and changes the camera angle too much"): `_orbit_t` runs 0..1 over `orbit_transit_time` (1.7 s, dev
panel "orbit flydown time") on a smoothstep (`orbit_ease`), and that one value sets the height (from where the orbit
caught the ship to the held height and back), the latitude (in: a soft drift up over the body's northern face,
`orbit_entry_lat` 30 degrees; out: scaled down to 0 with the ease), the ship's and camera's up (world up to the
radius) and the camera's move to its orbit frame. **The swoops are blends, not takeovers** (the user, 2026-12-21:
"You shouldn't lose control of the ship when transitioning from orbit"): the stick turns the ship, the throttle sets
its speed, guns fire and the stick's up/down climbs the whole way; height and latitude are pulls and drifts layered
on that (`Main._orbit` / `_leave_step`), and nothing steers for the player. Measured at 390x844, steering hard both
ways and changing throttle mid-swoop: the nose turns at the full turn rate at once, no position jumps, at most ~2.5
degrees of camera turn a frame (the up turning plus the player's own steering). The nose is kept level in the ship's
turning frame (`_along(dir, up)`),
so ship, nose and camera tilt together by only as much as the up turns; the flydown starts exactly where the ship is.
Why a drift north (Claude's pick): the ship arrives on the plane at the equator, where "down" to the planet is
sideways, so settling there turned the view a quarter turn; drifting up over the top turns it less. In orbit, the
camera sits close to the cruise camera's place with that up
(`orbit_cam_back` 16, `orbit_cam_up` 15, `orbit_cam_pitch` 30 degrees, vs cruise ~17 / ~22 / 33; landscape 1.3x back,
0.6x up, 10 degrees less), so arriving barely moves the view; the horizon sits about mid-screen. All four (and the
catch distance and arrival latitude) are on the dev panel.

**Suns can be orbited too** (the user: "you should be able to orbit suns"): bodies are numbered planets first, then
stars (`orbit_body`, `body_pos`, `body_radius`, `body_reach`; `orbit_planet` / `orbit_star` split it). A star's
surface for orbiting is `star_ride_radius` (where its growing drawn surface meets the ship, `_star_stop(s, 0)`), and
while ridden the star is drawn held at that size (blended in by the flydown), so it is a fixed sphere; its catch is
`star_catch` and only on purpose (above). `_push_out` keeps the ship `orbit_floor` over it; there is no heat damage, so nothing
burns. Over a sun: no dock or trade (docking is planets only), no clouds or air, pirates break off as over planets,
leaving as from a planet. The star shader's `close` uniform (set by Main while riding) dims the face and
adds a finer grain, and the corona drops to 15%, so the view below the ship doesn't white out.
This follows the usual spherical-gravity setup (local up = from the centre, the body's basis rebuilt from up and a
forward kept along the surface each frame, no Euler angles, so nothing locks at the poles). Leaving: the Leave
plate, or climbing out past the top: the swoop out, ending on the plane, heading away from the body (the user,
2026-12-21: "when you leave planets it should point you flying away from
the planet not towards it"): `_leave_step` eases the nose (rate 5/s) toward outward from the body, blended 30% with
the old heading when that was outward too, and turned off any line into the planet's star; the stick still turns
the ship on top of it; the throttle goes to cruise (0.9) when the leave starts and again at the exit; `_just_left`
keeps that orbit from catching the ship again until it is out of reach; then ordinary flight (pirates, markers,
chart, fold all on the
plane again). Docking works from anywhere over the planet (the ship waits there; undocking resumes from there).
While over a planet: pirates break off (it is safe space, Claude's pick), encounters wait (as before), and pressing the fold
drive swoops out first (~0.9 s) and then folds, as one action (`FoldDrive.waiting`; the user's "no rules"). The bot
stays on the plane. `_push_out` leaves the ship's y alone while
`ship.sphere`. Numbers Claude's (dev panel "orbit ..." sliders).

## Ship size from the ground to space; landing and lift-off

**Now (checked in the code 2026-12-24):** at a wheel station the ship docks at the station itself
(`scripts/station_dock.gd`), not by the planet's drop: see `highliners-and-stations.md`.

**Now (2026-12-26): the landing is watched from space, and the ship shrinks to nothing over the planet's face.** This
replaces the drop, dust, spot light, cloud streaks and counter-roll described below. The user, in order: "The landing
animation is bad"; "The ship needs to properly shrink away and is flipped the wrong way"; "No scaling it down is fine but
it stops shrinking and doesn't look like its "descending" it just flies in to the sphere and get a little smaller"; "No,
it should not even touch the "ground" we're viewing from space so itd be way too tiny to see it actually land". They also
turned down a nose-over dive to a touchdown.
- What was wrong (filmed on Ochre, 390x844): 65 px for the first second, then a slide to the side (0.50 to 0.82 of the
  width) as the camera left for the docked view, then stuck at 2.7 px from 0.9 of the landing (FlightScale's landed size)
  and hidden with a pop a second later. The flip: PortView turned the ship's model back against the camera's roll, so it
  stayed upright on screen under a planet overhead, its back to the ground.
- Now: `PortView.land_place` makes one camera move from the chase view to the docked view, rolling half round about the
  ship as it goes; the ship is not turned back, so ship and planet turn together and its belly faces the planet all the
  way. The ship's place is set in the picture, a straight line to a spot inside the planet's edge (`LAND_IN`), and Main
  puts it there at a falling height, its size on screen `Main.land_size()`: 1 to 0, no floor. Gone at `LAND_GONE` 0.94 of
  `land_time` and not drawn while docked (`_land_fade` 0). Heat glow of the ship's own size on worlds with air. Gas
  giants: the same, vanishing in the cloud tops. The towed cards fade out at once. The lift-off is the same backwards. A
  tap skips either, and the view eases on from where it was.
- On a very small moon (radius 9) the orbiting ship is already past the moon's edge in the picture; it comes in over the
  face half way through and vanishes there. Not built: hold the ship's place in the picture (`at` in `land_place`) inside the
  moon's disc from about a quarter of the way.
- A skipped lift-off: the view swings back close past the ship, so its size on screen grows evenly from what it was
  (`PortView._skip_size`, `Main.view_k`; at full size it filled a third of a sideways screen), and its cards and the place labels
  wait until the view is back.
- Other ships that dock (`lanes.gd`, `FlightScale.k`) are unchanged: they still go down to `surface_k` 0.06 and are taken
  to nothing over the last tenth.
- See it: `tools/port_view_shots.gd --at=Ochre --ease --film=1` prints the ship's size on screen per frame; `--skip` taps.
How it moves, the curve and the numbers are Claude's.

**Before that:** **The ship's size runs on one curve from the ground to space** (the user, 2026-12-22: "you should get smaller
when you go into orbit mode", then "a leaving the planet animation where the ships grow from tiny size, and a
atmosphere entry one where they get small and land"): `FlightScale.k(stage)` (`scripts/flight_scale.gd`; stage 0
on the ground, 1 riding an orbit, 2 open space), `surface_k` 0.06 and `orbit_k` 0.5, shared with other ships
(the carrier agent's). `Main.flight_stage()` maps the flydown (planets and suns) and landing onto it; the camera
keeps its distance, so the ship is smaller on screen. Docking from orbit plays the drop (`_start_land`,
`_land_step`, `land_time` 2 s, a tap skips): straight down to 0.25 over the ground, nose over, shrinking, with air
a heat glow round it and a heat trail streaming up (Fx glow sprite and `comet_tail` plume: no new shader), on an
airless world a dust puff, on a gas giant (no ground) it fades into the cloud tops (`_land_fade`). Undocking
after a landing plays the lift-off backwards with the engines bright. **The ship rolls over with the view** (the
user, 2026-12-23: "your ship should flip upside down as well in time with the rotating planet (or rather the camera
should rotate with the ship)"): over the landing's first half (`Main.land_roll`, `LAND_ROLL_FROM` 0.06,
`LAND_ROLL_LEN` 0.5) PortView turns the camera and the ship's model half round about the line from the camera
through the ship, so the ship stays put on screen while the planet wheels from below to overhead; then the drop
(`LAND_DOWN_FROM` 0.4 on): the camera rides with the ship (where the chase camera had it, in the ship's frame), so
it shrinks in place toward the ground, and settles into the docked view over the last half of the drop. **The drop
ends at the middle of the ground overhead** (the coordinator, 2026-12-23: it drifted off to the side and was lost):
`PortView.land_target` gives the crest point at the top middle of the docked view, and `Main._land_step` slerps the
ship's up from where the drop began (`_land_from`) to it (`_land_to`) over the drop, carrying its heading along, so
it comes down on a gentle curve and stays near the middle of the screen; the cards rise from there. The docked
view's spot is fixed from the drop's start (`PortView._pose_up`) until the lift-off ends. The
lift-off is the same backwards. `tools/port_view_shots.gd --ease --film=1` films both (no cuts at Zahra and
Glacis; at most 9 degrees a frame of roll). The bot docks straight away. Dev sliders
"ship size in orbit", "ship size landed", "landing time". Numbers Claude's.
