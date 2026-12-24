// The ship's wake as a field that bends space (wake_lens.gdshader draws it). uv: the ribbon's UV (x across 0..1, y
// world units behind the bow wave's point); col: its vertex colour (r edge fade, gb the across direction in the world,
// a strength); shape: its size, a share of the fold's; t: a clock (radians).
// Each arm of the V is a broad swell that carries the picture aside, and on it a packet of three or four clear ripples
// running along it, strongest on the crest and dying away inward, wandering a little as water does. Both bend by a share of their OWN width, so the small wake at cruise
// bends as plainly as a fold's.
// Out: which way and how far a pixel reads from (bend, on the plane, world units); how much the picture is squeezed
// there (press: the bend's own slope; + squeezed, - spread out); the same surface's tilt there, a share of the steepest
// (tilt: which way it faces, for the light on it); the strength here (amp);
// and how much of the plane here is this wake's (cover), so where two wakes cross the nearer lies over the other.
void wake_wave(vec2 uv, vec4 col, float shape, float base, float spread, float wide, float t,
		out vec2 bend, out float press, out vec2 tilt, out float amp, out float cover) {
	float x = uv.x * 2.0 - 1.0;
	float back = uv.y;
	vec2 side = normalize(col.gb * 2.0 - 1.0 + vec2(0.0001));
	vec2 along = vec2(side.y, -side.x);
	side *= x < 0.0 ? -1.0 : 1.0;
	float g = wide * shape * (1.0 - exp(-back / (spread * shape)));
	float hw = sqrt(base * base * shape * shape + g * g); // (rounded at the bow wave's point: its half-width there)
	float ax = abs(x) * hw;
	float crest = 0.74 * hw;
	float rw = min((9.0 + back * 0.08) * max(shape, 1.0), 0.2 * hw + 0.6); // a ripple's scale (narrower at the point)
	float q = (ax - crest) / rw;
	float env = exp(-q * q * (q > 0.0 ? 0.8 : 0.22));
	// the ripples wander along the arm: two fixed lengths, the small wake's and the fold's, faded one into the other as
	// the wave swells (a length that followed the size would wind up into zig zags where the size changes)
	float big = smoothstep(0.15, 0.7, shape);
	float wander = mix(sin(back * 0.2 - t * 1.4), sin(back * 0.055 - t), big) + 0.5 * mix(sin(back * 0.11 + t), sin(back * 0.031 + t), big);
	const float K = 3.6; // radians of ripple to a width
	float ph = q * K + wander * 0.5;
	float s = sin(ph);
	float c = cos(ph);
	float sw = 0.3 * hw; // the swell's width
	float sq = (ax - crest) / sw;
	float swell = 0.8 * exp(-sq * sq);
	bend = side * (rw / K * s * env + sw * sq * swell) - along * (rw * 0.5 * c * env); // (and slid along the arm, so what is behind slants)
	press = c * env + 0.12 * (1.0 - 2.0 * sq * sq) * swell; // (the swell's light kept low: broad light reads as a beam)
	tilt = side * s * env;
	float start = smoothstep(0.0, 3.0, back); // from the bow wave's point
	float edge = smoothstep(0.0, 1.0, col.r); // fades to where a side really ends
	amp = col.a * start * edge * (0.35 + 0.65 * exp(-back / 350.0));
	// gone where a ripple is only a few pixels of the small picture (far off they drew as hairline cracks); right behind the
	// ship finer ones are let through, so the arms reach up to it
	float fine = mix(0.35, 0.14, smoothstep(40.0, 150.0, back));
	amp *= 1.0 - smoothstep(fine, fine * 2.0, fwidth(q));
	cover = clamp(max(env, swell) * 3.0, 0.0, 1.0) * smoothstep(0.0, 0.25, amp);
}
