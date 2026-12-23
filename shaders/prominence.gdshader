shader_type spatial;
// Prominences and flares on a star (the user, 2026-12-22: "stars need flares and arcs"). One shared program, one
// static mesh of ribbons (scripts/fx/prominences.gd): 5 big loop slots, 6 small ones that crowd round a big one,
// and 3 flare slots, each a sheet of fine strands. Everything moves here, from one clock, so the CPU only feeds the clock.
//   Loops: rooted on the surface at both feet, rising, swaying, then either sinking back or blowing out (bending
//   aside, spreading and fading from the top down), and coming up again somewhere else. Most come up near the
//   star's edge as seen when the system came into view (`view`, set by Prominences), where they show against space.
//   Strands are thin with gaps between them, brightest at the feet, broken and ragged over the top; the painted
//   strip (assets/stars/prominence.png: R threads and knots, G hot core) runs down the legs like falling rain.
//   Flares: now and then a bright tongue thrown out from one spot, bending, tapering to nothing, fading in seconds.
// Strands face the camera (a ribbon turned about its own length), soft to nothing across, and fade where the ribbon
// is seen end on (where it would fold). Over the bright face they are thin, faint, darker filaments.
// Faded out near the camera (never blots out the ship) and while the star is small on screen (no pop from a point).
// The clock wraps every hour: every period and speed here is a whole number of times an hour, so nothing jumps.

render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

uniform sampler2D strands : filter_linear_mipmap, repeat_enable;
uniform vec3 hot : source_color = vec3(1.0, 0.9, 0.6);
uniform vec3 cool : source_color = vec3(1.0, 0.35, 0.1);
uniform float radius = 100.0; // the star's, in its own space
uniform float seed = 0.0;
uniform float turn = 1.0; // whole turns an hour, as the star's face turns
uniform vec3 view = vec3(0.0); // where the camera was (its own space) when it last moved far round the star; 0: none
uniform vec3 view_old = vec3(0.0); // the one before: loops that began before view_at keep standing by it
uniform float view_at = -1.0; // the clock when view was set
uniform float clock = 0.0; // seconds, wrapping every hour (Prominences feeds it, so view_at can be compared)
uniform float limb_bias = 0.9; // share of loops that come up at that edge
uniform float loops = 4.0; // big loop slots in use (of BIG)
uniform float small = 4.0; // small loop slots in use (of SMALL)
uniform float span = 1.0; // how far apart the feet stand
uniform float tall = 1.0; // how high a loop rises for its span
uniform float life = 60.0; // seconds a loop lives (rounded to a whole number an hour)
uniform float width = 0.004; // a strand's half width, of the radius
uniform float flare_every = 72.0; // seconds between a flare slot's chances
uniform float flare_hard = 1.0;
uniform float bright = 1.3;
uniform float veil = 0.4; // how much a loop's veil thins the corona behind it
uniform float near_fade = 40.0; // fully faded this close to the camera, or within half the star's drawn radius if more

const float BIG = 5.0;
const float SMALL = 6.0;
const float LOOP_SLOTS = 11.0; // BIG + SMALL
const float STRANDS = 10.0;
const float WRITHE = 24.0; // seconds a sway takes (150 an hour)
const float FLOW = 0.1; // strip lengths a second down the legs (360 an hour), times a whole tenth per strand

varying float v_a;
varying float v_heat;
varying float v_over;
varying float v_top;
varying float v_flow;
varying float v_body; // 1 on a loop's soft middle strand: drawn as a dark veil that thins the corona behind the threads
varying vec2 v_uv;


float h(float n) {
	// (Dave Hoskins' hash without sine: the sine one put neighbouring slots in clumps)
	float p = fract((n + seed * 137.31) * 0.1031);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
}


float period(float p) {
	return 3600.0 / max(1.0, floor(3600.0 / p + 0.5));
}


vec3 rot_y(vec3 p, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec3(p.x * c + p.z * s, p.y, -p.x * s + p.z * c);
}


vec3 any_perp(vec3 n) {
	vec3 a = abs(n.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
	return normalize(cross(a, n));
}


// The camera place a cycle that began at `start` stands by.
vec3 view_for(float start) {
	return start >= view_at ? view : view_old;
}


// A slot's cycle: its period, the cycle number and how far through it is.
vec3 cycle_of(float slot, bool flare) {
	float P = flare ? period(flare_every * (1.0 + 0.5 * mod(slot, 2.0))) : period(life * (slot >= BIG ? 0.5 : 1.0) * (0.75 + 0.5 * h(slot * 5.3)));
	float ph = clock / P + h(slot * 9.1 + 0.3);
	return vec3(P, floor(ph), fract(ph));
}


// Where a cycle's loop stands: mostly on the edge seen at arrival, now and then anywhere.
vec3 centre_of(float k, float P, float cyc, float slot) {
	vec3 c;
	float lon = 6.28318530718 * h(k + 1.0);
	float start = (cyc - h(slot * 9.1 + 0.3)) * P;
	vec3 v = view_for(start);
	float vl = length(v);
	if (vl > radius && h(k + 14.0) < limb_bias) {
		vec3 vd = v / vl;
		// the edge as seen from there, turned back to where the face stood when this cycle began
		vd = rot_y(vd, -6.28318530718 * fract(start * turn / 3600.0));
		vec3 u = any_perp(vd);
		vec3 w = cross(vd, u);
		vec3 ring = u * cos(lon) + w * sin(lon);
		float edge = acos(clamp(radius / vl, 0.0, 1.0)); // the limb's angle from the point under the camera
		float off = edge + (h(k + 2.0) - 0.7) * 0.3; // mostly just this side of the edge: from close by, past it hides the feet and most of the arch
		if (vl < radius * 1.4) {
			off = edge + 0.12 + 0.4 * h(k + 2.0); // riding it: out past the horizon, so only the arches rise into view, never beside the ship
		}
		c = vd * cos(off) + ring * sin(off);
	} else {
		float lat = (h(k + 2.0) - 0.5) * 1.3;
		c = vec3(cos(lat) * sin(lon), sin(lat), cos(lat) * cos(lon));
	}
	return normalize(c);
}


// A loop's centre line at t (0 one foot .. 1 the other) or a flare's (0 its root .. 1 its tip).
vec3 line_at(bool flare, vec3 c, vec3 d, vec3 b, float ang, float H, float t, float lean, float sway, float reach, vec2 sh) {
	if (flare) {
		float te = t * reach;
		float th = ang * 4.0 * te * te; // bending over as it goes
		vec3 base = c * cos(th) + d * sin(th);
		return base * (radius + H * te) + b * (sway * H * te * te);
	}
	float th = mix(-ang, ang, t);
	vec3 base = c * cos(th) + d * sin(th);
	// uneven legs (the top shifted toward one foot) and now and then a sagging top
	float tt = pow(t, sh.x);
	float arch = sin(PI * tt);
	float rise = pow(arch, 0.8) - sh.y * arch * exp(-pow((tt - 0.5) / 0.16, 2.0));
	return base * (radius + H * rise) + d * (lean * H * arch * arch) + b * (sway * H * arch);
}


void vertex() {
	float t = UV.x;
	float side = UV.y * 2.0 - 1.0;
	float slot = UV2.x;
	float strand = UV2.y;
	bool flare = slot >= LOOP_SLOTS;
	bool little = !flare && slot >= BIG;
	vec3 cy = cycle_of(slot, flare);
	float P = cy.x;
	float cyc = cy.y;
	float age = cy.z;
	float k = slot * 17.0 + cyc * 3.7;
	vec3 c = centre_of(k, P, cyc, slot);
	if (little) {
		// small arcs crowd round a big one (its cycle now), a little way off
		float par = mod(slot - BIG, BIG);
		vec3 pc = cycle_of(par, false);
		vec3 pcen = centre_of(par * 17.0 + pc.y * 3.7, pc.x, pc.y, par);
		vec3 u = any_perp(pcen);
		float a0 = 6.28318530718 * h(k + 15.0);
		vec3 dir = u * cos(a0) + cross(pcen, u) * sin(a0);
		float off = 0.06 + 0.12 * h(k + 16.0);
		c = normalize(pcen * cos(off) + dir * sin(off));
	}
	vec3 e = any_perp(c);
	vec3 nn = cross(c, e);
	float psi = 6.28318530718 * h(k + 3.0);
	float start = (cyc - h(slot * 9.1 + 0.3)) * P;
	if (length(view_for(start)) > radius) {
		// feet set mostly along the edge seen at arrival, so a loop shows its arch, not end on as a spike
		vec3 vd = rot_y(normalize(view_for(start)), -6.28318530718 * fract(start * turn / 3600.0));
		vec3 along = cross(vd, c);
		if (length(along) > 0.05) {
			vec3 a0 = normalize(along);
			psi = atan(dot(a0, nn), dot(a0, e)) + (h(k + 3.0) - 0.5) * 1.1;
		}
	}
	vec3 d = e * cos(psi) + nn * sin(psi);
	vec3 b = cross(c, d);
	// (the user, 2026-12-23: "too big": big loops 12-18% of the radius high on narrow feet, small ones 4-8%)
	float ang = little ? span * (0.02 + 0.03 * h(k + 4.0)) : span * (0.06 + 0.08 * h(k + 4.0) * h(k + 4.5));
	float H = radius * (little ? mix(0.04, 0.08, h(k + 5.0)) : mix(0.12, 0.18, h(k + 5.0))) * clamp(tall, 0.9, 1.1);
	float lean = (h(k + 6.0) - 0.5) * 0.9;
	vec2 sh = vec2(mix(0.65, 1.5, h(k + 17.0)), step(0.55, h(k + 18.0)) * 0.3 * h(k + 19.0));
	float sway = 0.08 * sin(6.28318530718 * (clock / WRITHE + h(k + 7.0)));
	float a = 1.0;
	float heat = 0.15;
	float spread_k = 1.0;
	float reach = 1.0;
	float top_cut = 0.0;
	if (!flare) {
		if ((!little && slot >= loops) || (little && slot - BIG >= small)) {
			a = 0.0;
		}
		float erupt = step(0.6, h(k + 9.0));
		float end = smoothstep(0.7, 1.0, age);
		// rising over the first fifth; at the end it sinks back, or blows out: bends aside and spreads, no higher
		H *= smoothstep(0.0, 0.2, age) * mix(1.0 - 0.7 * end, 1.0 + 0.15 * end, erupt);
		lean += erupt * end * (lean < 0.0 ? -0.8 : 0.8);
		spread_k = 1.0 + 1.5 * end * erupt;
		a *= smoothstep(0.0, 0.06, age) * (1.0 - end * (1.0 - erupt * 0.5));
		top_cut = erupt * smoothstep(0.55, 0.95, age); // blowing out: the top breaks away first
	} else {
		// a burst lasting 5-11 s at the start of its cycle; most cycles have one
		float dur = (5.0 + 6.0 * h(k + 10.0)) / P;
		float s = age / dur;
		a = step(h(k + 11.0), 0.8) * (1.0 - step(1.0, s));
		reach = smoothstep(0.0, 0.45, s);
		ang = 0.06 + 0.1 * h(k + 4.0);
		H = radius * (0.14 + 0.11 * h(k + 13.0)) * min(flare_hard, 1.0); // (at most a quarter of the radius)
		a *= (1.0 - smoothstep(0.3, 1.0, s)) * flare_hard;
		heat = 0.9 - 0.7 * t;
	}
	// one standing right by the camera (riding the sun) stays low, so it never stands up the screen as a pillar
	vec3 cam0 = rot_y((inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz, -6.28318530718 * fract(clock * turn / 3600.0));
	H *= mix(0.25, 1.0, smoothstep(radius * 0.15, radius * 0.7, length(c * radius - cam0)));
	vec3 p = line_at(flare, c, d, b, ang, H, t, lean, sway, reach, sh);
	vec3 tang = line_at(flare, c, d, b, ang, H, min(t + 0.01, 1.0), lean, sway, reach, sh)
		- line_at(flare, c, d, b, ang, H, max(t - 0.01, 0.0), lean, sway, reach, sh);
	// the strands of a loop lie in a loose sheet across it, gathered at the feet, a gentle twist along it
	float sk = h(strand * 7.3 + slot * 1.7);
	float sj = h(strand * 3.1 + slot * 4.3 + cyc);
	float arch = flare ? t : sin(PI * t);
	float across = (sj * 2.0 - 1.0) * (0.35 + 0.65 * sk); // uneven: bunches and gaps
	v_body = 0.0;
	bool body = strand < 0.5; // strand 0: a soft faint glow along the middle, wide, nothing at its edges
	if (body) {
		across = 0.0;
		v_body = 1.0;
		if (little || flare) {
			a = 0.0; // (a veil only behind the big loops)
		}
	}
	float tw = 0.6 * sin(PI * t * (1.0 + 2.0 * h(k + 12.0)) + 6.28318530718 * clock / WRITHE * 0.5);
	float spread = radius * (little ? 0.01 : 0.03) * pow(arch, 0.7) * spread_k * span;
	vec3 radial = normalize(p);
	p += (b * cos(tw) + radial * sin(tw)) * across * spread + radial * (sk - 0.5) * spread * 0.5;
	p += radial * radius * 0.004 * arch * sin(t * (9.0 + 8.0 * sk) + 6.28318530718 * (sj + clock / WRITHE)); // a ragged wander per strand
	// turning with the star's face
	float rot = 6.28318530718 * fract(clock * turn / 3600.0);
	p = rot_y(p, rot);
	tang = rot_y(tang, rot);
	// a ribbon turned to face the camera about its own length
	vec3 cam = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	vec3 to = p - cam;
	vec3 sdv = cross(tang, to);
	float edge_on = length(sdv) / max(length(tang) * length(to), 1e-6);
	a *= smoothstep(0.06, 0.25, edge_on); // seen along its length it would fold: fade it there
	vec3 sd = sdv / max(length(sdv), 1e-6);
	// against the bright face: a thin faint filament
	vec3 ray = normalize(to);
	float past = length(cross(cam, ray));
	float over = (1.0 - smoothstep(radius * 0.92, radius * 1.02, past)) * step(dot(p, cam), dot(cam, cam));
	float w = radius * width * (0.7 + 0.6 * sk) * (flare ? 1.6 * (1.0 - t) + 0.05 : 1.0) * mix(1.0, 0.5, over);
	w *= body ? 10.0 * arch : 1.0;
	// never thinner than about a pixel and a half: thinner, it is widened and dimmed by as much (no shimmer)
	float pxs = abs(PROJECTION_MATRIX[1][1]); // (abs: the Compatibility renderer flips y into a viewport)
	float px = length(to) * 2.0 / (pxs * VIEWPORT_SIZE.y);
	float wide = max(w, px * 1.2);
	a *= sqrt(w / wide); // (softer than by area: a thin thread still glows)
	w = wide;
	VERTEX = p + sd * side * w;
	// only once the star is a few percent of the screen across: from far off it shrinks away, no pop
	float frac = radius / max(length(cam), 0.001) * pxs;
	a *= smoothstep(0.012, 0.045, frac);
	// brightest at the feet; over the top thinner and broken, more so as it blows out
	a *= flare ? (1.0 - 0.5 * t) : mix(1.0, 0.55, arch);
	a *= 1.0 - top_cut * smoothstep(0.2, 0.7, arch);
	v_a = a;
	v_heat = flare ? heat : heat + 0.25 * (1.0 - arch);
	v_over = flare ? 0.0 : over;
	v_top = arch;
	v_flow = FLOW * (0.6 + floor(sk * 8.0) * 0.1);
	float tiles = (2.0 * ang * radius + 2.0 * H) / (radius * 0.12);
	v_uv = vec2((flare ? t : abs(t - 0.5)) * max(tiles, 1.0) + sk * 3.0, UV.y);
}


void fragment() {
	vec4 tx = texture(strands, vec2(v_uv.x - clock * v_flow, 0.5 + (v_uv.y - 0.5) * 0.3));
	float across = 1.0 - abs(v_uv.y * 2.0 - 1.0);
	float a = v_a * across * across * (1.1 + 1.6 * tx.r);
	a *= 1.0 - v_top * 0.75 * smoothstep(0.25, 0.65, 1.0 - tx.r); // gaps over the top
	float nf = max(near_fade, radius * length(MODEL_MATRIX[0].xyz) * 0.5); // (riding a sun, a loop beside the ship would stand up the screen)
	a *= smoothstep(nf * 0.3, nf, length(VERTEX));
	vec3 col = mix(cool, hot, clamp(tx.g * 0.5 + v_heat, 0.0, 1.0));
	col = mix(col, cool * 0.7, v_over * 0.5);
	a *= 1.0 - 0.6 * v_over;
	ALBEDO = min(col * bright, vec3(1.0));
	ALPHA = clamp(a, 0.0, 1.0);
	if (v_body > 0.5) {
		// the corona thinned where a loop stands (seen against space it is dark on dark: nothing)
		ALBEDO = cool * 0.08;
		ALPHA = clamp(v_a * across * across * veil * (1.0 - v_over), 0.0, 1.0);
	}
}
