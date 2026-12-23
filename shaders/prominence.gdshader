shader_type spatial;
// Prominences and flares on a star (the user, 2026-12-22: "stars need flares and arcs"). One shared program, one
// static mesh of ribbons (scripts/fx/prominences.gd): 11 loop slots and 3 flare slots, each a bundle of fine strands.
// Everything moves here, from TIME, so the CPU does nothing per frame.
//   Loops: rooted on the surface at both feet, rising over a fifth of their life, writhing and twisting, then either
//   sinking back or blowing out (the top breaks first), and coming up again somewhere else.
//   Flares: now and then a bright tongue thrown out from one spot, fading in seconds.
// Strands face the camera (a ribbon turned about its own length). A painted strip (assets/stars/prominence.png: R the
// strands' brightness, G the hot core) flows down both legs. Per star (Prominences.tune): how many loops, how wide and
// tall, how long they live, how often and how hard it flares, strand width, colours. Its own arrangement from `seed`.
// Faded out near the camera (never blots out the ship) and while the star is small on screen (no pop from a point).
// TIME wraps every hour: every period here is a whole number of times an hour, so nothing jumps.

render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

uniform sampler2D strands : filter_linear_mipmap, repeat_enable;
uniform vec3 hot : source_color = vec3(1.0, 0.9, 0.6);
uniform vec3 cool : source_color = vec3(1.0, 0.35, 0.1);
uniform float radius = 100.0; // the star's, in its own space
uniform float seed = 0.0;
uniform float turn = 1.0; // whole turns an hour, as the star's face turns
uniform float loops = 4.0; // loop slots in use (of LOOP_SLOTS; some are always fading or round the back)
uniform float span = 1.0; // how far apart the feet stand
uniform float tall = 1.0; // how high a loop rises for its span
uniform float life = 60.0; // seconds a loop lives (rounded to a whole number an hour)
uniform float width = 0.010; // a strand's half width, of the radius
uniform float flare_every = 72.0; // seconds between a flare slot's chances
uniform float flare_hard = 1.0;
uniform float bright = 1.4;
uniform float near_fade = 40.0; // fully faded this close to the camera

const float LOOP_SLOTS = 11.0;
const float WRITHE = 24.0; // seconds a sway takes (150 an hour)
const float FLOW = 0.1; // strip lengths a second down the legs (360 an hour)

varying float v_a;
varying float v_heat;
varying float v_over;
varying vec2 v_uv;


float h(float n) {
	return fract(sin(n * 12.9898 + seed * 78.233 + 0.5) * 43758.5453);
}


float period(float p) {
	return 3600.0 / max(1.0, floor(3600.0 / p + 0.5));
}


vec3 rot_y(vec3 p, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec3(p.x * c + p.z * s, p.y, -p.x * s + p.z * c);
}


// A loop's centre line at t (0 one foot .. 1 the other) or a flare's (0 its root .. 1 its tip).
vec3 line_at(bool flare, vec3 c, vec3 d, vec3 b, float ang, float H, float t, float lean, float sway, float reach) {
	if (flare) {
		float te = t * reach;
		float th = ang * 2.2 * te * te;
		vec3 base = c * cos(th) + d * sin(th);
		return base * (radius + H * (te + 0.8 * te * te)) + b * (sway * H * te);
	}
	float th = mix(-ang, ang, t);
	vec3 base = c * cos(th) + d * sin(th);
	float arch = sin(3.14159265 * t);
	return base * (radius + H * pow(arch, 0.75)) + d * (lean * H * arch * arch) + b * (sway * H * arch);
}


void vertex() {
	float t = UV.x;
	float side = UV.y * 2.0 - 1.0;
	float slot = UV2.x;
	float strand = UV2.y;
	bool flare = slot >= LOOP_SLOTS;
	float P = flare ? period(flare_every * (1.0 + 0.5 * mod(slot, 2.0))) : period(life * (0.75 + 0.5 * h(slot * 5.3)));
	float ph = TIME / P + h(slot * 9.1 + 0.3);
	float cyc = floor(ph);
	float age = fract(ph);
	// this cycle's place: a middle in the active belts, a direction for the span, the span and the height
	float k = slot * 17.0 + cyc * 3.7;
	float lon = TAU * h(k + 1.0);
	float lat = (h(k + 2.0) - 0.5) * 1.3;
	vec3 c = vec3(cos(lat) * sin(lon), sin(lat), cos(lat) * cos(lon));
	vec3 e = normalize(cross(vec3(0.0, 1.0, 0.0), c));
	vec3 nn = cross(c, e);
	float psi = TAU * h(k + 3.0);
	vec3 d = e * cos(psi) + nn * sin(psi);
	vec3 b = cross(c, d);
	float ang = span * (0.15 + 0.4 * h(k + 4.0) * h(k + 4.5)); // mostly small, now and then a big one
	float H = min(tall * radius * ang * (0.7 + 0.8 * h(k + 5.0)), radius * 0.7 * tall);
	float lean = (h(k + 6.0) - 0.5) * 0.7;
	float sway = 0.1 * sin(TAU * (TIME / WRITHE + h(k + 7.0))) + 0.015 * sin(TAU * 2.0 * TIME / WRITHE + t * 5.0 + strand * 1.7);
	float a = 1.0;
	float heat = 0.15;
	float spread_k = 1.0;
	float reach = 1.0;
	if (!flare) {
		if (slot >= loops) {
			a = 0.0;
		}
		float erupt = step(0.55, h(k + 9.0));
		float end = smoothstep(0.7, 1.0, age);
		H *= smoothstep(0.0, 0.22, age) * mix(1.0 - 0.8 * end, 1.0 + 0.9 * end, erupt);
		spread_k = 1.0 + 1.2 * end * erupt;
		a *= smoothstep(0.0, 0.06, age) * (1.0 - end);
		a *= 1.0 - erupt * smoothstep(0.6, 0.85, age) * (1.0 - 2.0 * abs(t - 0.5));
	} else {
		// a burst lasting 5-11 s at the start of its cycle; most cycles have one
		float dur = (5.0 + 6.0 * h(k + 10.0)) / P;
		float s = age / dur;
		a = step(h(k + 11.0), 0.8) * (1.0 - step(1.0, s));
		reach = smoothstep(0.0, 0.45, s);
		ang *= 0.6;
		H = radius * (0.18 + 0.2 * h(k + 13.0)) * flare_hard;
		a *= (1.0 - smoothstep(0.3, 1.0, s)) * flare_hard * (1.0 - 0.6 * t);
		heat = 0.9 - 0.6 * t;
	}
	vec3 p = line_at(flare, c, d, b, ang, H, t, lean, sway, reach);
	vec3 tang = line_at(flare, c, d, b, ang, H, min(t + 0.01, 1.0), lean, sway, reach)
		- line_at(flare, c, d, b, ang, H, max(t - 0.01, 0.0), lean, sway, reach);
	// the strands of a bundle wind round its middle line, gathered at the feet
	float sk = h(strand * 7.3 + slot * 1.7);
	float twist = 1.0 + 2.0 * h(k + 12.0);
	float phase = TAU * (sk + t * twist) + TAU * TIME / WRITHE * sign(sk - 0.5) * 0.25;
	float spread = radius * width * 3.5 * (0.3 + 0.7 * sin(3.14159265 * t)) * spread_k * (0.4 + 0.6 * sk);
	// strand 0 of each bundle is its soft body: on the middle line, five times as wide, faint
	bool body = strand < 0.5;
	if (body) {
		spread = 0.0;
		a *= 0.3;
	}
	vec3 radial = normalize(p);
	p += (b * cos(phase) + radial * sin(phase)) * spread;
	// turning with the star's face
	float rot = TAU * fract(TIME * turn / 3600.0);
	p = rot_y(p, rot);
	tang = rot_y(tang, rot);
	// a ribbon turned to face the camera about its own length
	vec3 cam = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	vec3 sd = normalize(cross(tang, p - cam));
	float w = radius * width * (0.6 + 0.8 * sk) * (flare ? 1.6 - t : 1.0);
	w *= body ? 5.0 : 1.0;
	// never thinner than about a pixel and a half: thinner, it is widened and dimmed by as much (no shimmer)
	float px = length(p - cam) * 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
	float wide = max(w, px * 0.75);
	a *= w / wide;
	w = wide;
	VERTEX = p + sd * side * w;
	// only once the star is a few percent of the screen across: from far off it shrinks away, no pop
	float frac = radius / max(length(cam), 0.001) * abs(PROJECTION_MATRIX[1][1]); // (abs: the Compatibility renderer flips y into a viewport)
	a *= smoothstep(0.012, 0.045, frac);
	v_a = a;
	v_heat = heat;
	// seen against the bright face, a loop is a dark filament (as on the real sun), against space a glowing one
	vec3 ray = normalize(p - cam);
	float past = length(cross(cam, ray));
	v_over = (1.0 - smoothstep(radius * 0.9, radius * 1.02, past)) * step(dot(p, cam), dot(cam, cam));
	float tiles = (2.0 * ang * radius + 2.0 * H) / (radius * 0.12);
	v_uv = vec2((flare ? t : abs(t - 0.5)) * max(tiles, 1.0) + sk * 3.0, UV.y);
}


void fragment() {
	vec4 tx = texture(strands, vec2(v_uv.x - TIME * FLOW, v_uv.y));
	float a = v_a * (0.45 + 1.6 * tx.r);
	a *= smoothstep(near_fade * 0.25, near_fade, length(VERTEX));
	vec3 col = mix(cool, hot, clamp(tx.g * 0.5 + v_heat, 0.0, 1.0));
	col = mix(col, cool * 0.55, v_over * 0.6);
	a *= 1.0 - 0.4 * v_over;
	ALBEDO = min(col * bright, vec3(1.0));
	ALPHA = clamp(a, 0.0, 1.0);
}
