class_name FarSize
extends RefCounted
## How big other ships are drawn by their distance from the player's ship (the user, 2026-12-22: "ships often pop in
## an out of existence, they should instead just shrink when they get too far away"). One curve for every ship the
## player does not fly: pirates, traders, lane traffic, fighters, wrecks.
##   - True size within NEAR (fights, hails and fighters all happen inside it).
##   - From NEAR to SPECK the model shrinks by the same ratio for every metre flown (like the outposts, so a ship
##     beside a station keeps its place in size), to MODEL_MIN; then it shrinks to nothing by SPECK + MODEL_FADE.
##   - Over the same stretch a soft light in its engine colour grows in (a steady few pixels on screen: the speck),
##     holds to LIGHT_FULL, and fades to nothing by GONE.
## So a ship is only made or removed past GONE (or SPECK + MODEL_FADE when it has no light: wrecks), and nothing
## appears or vanishes while it is drawn. Numbers Claude's picks.

const NEAR := 300.0
const SPECK := 520.0
const MODEL_MIN := 0.25
const MODEL_FADE := 60.0
const LIGHT_FULL := 640.0
const GONE := 820.0
const PX := 0.012 # the speck's size: this times its distance from the camera (a steady few pixels)


## The model's drawn scale, 0..1, at distance d from the player's ship.
static func model_k(d: float) -> float:
	if d <= NEAR:
		return 1.0
	if d <= SPECK:
		return pow(MODEL_MIN, (d - NEAR) / (SPECK - NEAR))
	return MODEL_MIN * clampf(1.0 - (d - SPECK) / MODEL_FADE, 0.0, 1.0)


## The speck light's share, 0..1, at distance d; reach stretches the far end (lane traffic at fold speed).
static func light_k(d: float, reach := 1.0) -> float:
	var grow := smoothstep(NEAR + 40.0, SPECK + MODEL_FADE, d)
	var fade := 1.0 - smoothstep(LIGHT_FULL * reach, GONE * reach, d)
	return grow * fade


## Is anything of it drawn at distance d?
static func seen(d: float, reach := 1.0) -> bool:
	return d < GONE * reach


## The far end of the light stretch for the ship's speed: at fold speed the specks show from further off, so ships
## grow out of nothing over a moment instead of bursting up ahead (3x at a fold's ~450 m/s: a speck fades in over
## about a second, and shows ~5 s before it is reached).
static func reach_for(speed: float) -> float:
	return clampf(speed / 150.0, 1.0, 3.0)
