class_name FlightScale
## One size curve for a ship from the ground to open space (the user, 2026-12-22: "a leaving the planet animation
## where the ships grow from tiny size, and a atmosphere entry one where they get small and land"; and "you should get
## smaller when you go into orbit mode"). stage: 0 landed on the surface, 1 riding the planet's orbit, 2 open space;
## any value between, so landing, orbit entry and leaving all read one curve and never jump at the joins.
## Main sizes the player's ship by it (Main._size_ship); other ships can use the same (FlightScale.k(stage)).

static var surface_k := 0.06 # times its open-space size, on the ground: a speck at the city
static var orbit_k := 0.5 # riding a planet's or sun's orbit


static func k(stage: float) -> float:
	if stage <= 1.0:
		var t := clampf(stage, 0.0, 1.0)
		# grows by the same ratio for each step of height, so the fall reads as distance, not a sudden shrink
		return surface_k * pow(orbit_k / maxf(surface_k, 0.001), t)
	var u := clampf(stage - 1.0, 0.0, 1.0)
	return lerpf(orbit_k, 1.0, u)
