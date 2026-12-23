// The fold wake's bow wave, shared by the ribbon's dust (wake.gdshader, mode 2) and the lens's slope picture
// (wake_lens.gdshader), so both bend by the same field. uv: the ribbon's UV (x across 0..1, y world units behind the
// ship); col: its vertex colour (r edge fade, gb the across direction in the world, a strength).
// Out: the across direction (side) and along (the heading there), the slope across (per world unit), the crest's
// ridge (0..1), the strength here (amp: strongest by the ship, settling flat behind), and the sizes used.
void wake_wave(vec2 uv, vec4 col, float base, float spread, float wide, float strength, float t,
		out vec2 side, out vec2 along, out float slope, out float ridge, out float amp,
		out float hw, out float ax, out float crest, out float rw) {
	float x = uv.x * 2.0 - 1.0;
	float back = uv.y;
	side = normalize(col.gb * 2.0 - 1.0 + vec2(0.0001));
	along = vec2(side.y, -side.x);
	float g = wide * (1.0 - exp(-back / spread));
	hw = sqrt(base * base + g * g); // (rounded at the bow wave's point: base is its half-width there)
	ax = abs(x) * hw;
	crest = 0.74 * hw;
	// a broad ridge on each crest, a trough down the middle, and two or three long slow swells between that run
	// outward with time (t): wide and smooth, like thick glass or slow water (narrow ones read as busy contour lines)
	rw = min(9.0 + back * 0.1, 0.3 * hw + 1.0); // (narrower at the point, where the V is narrow)
	float q = (ax - crest) / rw;
	ridge = exp(-q * q);
	float d_ridge = -2.0 * q / rw * ridge;
	float tw = 0.3 * hw + 3.0;
	float tq = ax / tw;
	float d_trough = 0.5 * 2.0 * tq / tw * exp(-tq * tq);
	float kr = 6.2832 / (34.0 + back * 0.12);
	float env = smoothstep(0.05 * crest, 0.5 * crest, ax) * (1.0 - smoothstep(crest - 2.5 * rw, crest - 0.8 * rw, ax));
	float d_rip = -0.35 * kr * cos(kr * (crest - ax) - back * 0.02 - t) * env;
	slope = (d_ridge + d_trough + d_rip) * sign(x);
	float start = smoothstep(0.0, 3.0, back); // from the bow wave's point
	float edge = smoothstep(0.0, 1.0, col.r); // fades to where a side really ends
	amp = col.a * start * edge * strength * (0.35 + 0.65 * exp(-back / 350.0));
}
