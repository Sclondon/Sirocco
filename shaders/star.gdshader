shader_type spatial;
// Every star's disc (one shared program; colours and speed per star from Data.SYSTEMS). Colour and markings are in
// the baked plasma map (assets/stars/plasma.png: R cells, G big flows and spots, B / A a swirling flow field, all
// from 3D noise on the sphere); this shader only moves them. The map is carried along its own flow field in two
// phases cross-faded (the usual flow-map method), each phase's start put off by the big flows so the fade never
// pulses all at once; dark spots, cells and bright filaments (a contour of the big flows) all drift with it, the
// filaments' contour wanders, and patches well up brighter and fade on their own clocks. Up close the fine granules
// (assets/stars/granules.png, read three ways round the sphere, so no poles pinch) fade in, bent by the same churn.
// The disc is brighter in the middle and dims and reddens toward its edge, where faint arcs come and go.
// Each star reads the map turned and mirrored by its own `seed`, and its colour sets the look: red stars get big
// soft cells and few filaments, blue ones fine grain and bright filaments, so no two look recoloured.
// TIME wraps every hour: every rate here repeats a whole number of times an hour, so nothing jumps.

render_mode unshaded, cull_back, shadows_disabled;

uniform sampler2D plasma : filter_linear_mipmap, repeat_enable;
uniform sampler2D granules : filter_linear_mipmap, repeat_enable;
uniform vec3 hot : source_color = vec3(1.0, 0.95, 0.75); // the middle of the disc
uniform vec3 cool : source_color = vec3(0.95, 0.42, 0.1); // the edge and the dark lanes
uniform float bright = 1.2;
uniform float flow = 1.0; // how fast it churns (per star)
uniform float churn = 1.0; // how far the surface is carried each cycle (all stars)
uniform float seed = 0.0; // per star, 0..1: turns the map round and mirrors it north to south
uniform float close = 0.0; // set by Main: 0 from afar .. 1 riding the star. Dimmer and finer grained, so its face
// fills the view below the ship without whiting it out

const float PERIOD = 6.0; // seconds per cross-fade cycle (3600 / 6 = 600: whole)
const float CARRY = 0.17; // how far the map is carried each cycle along its flow (was 0.05: too slight to see)
const float WELL = 12.0; // seconds for a patch to well up and fade (300 an hour)
const float WANDER = 20.0; // seconds for the filaments' contour to wander and back (180 an hour)
const float ARCS = 15.0; // seconds for the rim arcs to come and go (240 an hour)

varying vec3 dir; // the point on the unit sphere, in the star's own space


void vertex() {
	dir = VERTEX;
}


float tri_grain(vec3 n, vec2 shift, float scale) {
	vec3 w = pow(abs(n), vec3(4.0));
	w /= (w.x + w.y + w.z);
	vec3 p = n * scale;
	float a = texture(granules, p.yz + shift).r;
	float b = texture(granules, p.zx - shift.yx).r;
	float c = texture(granules, p.xy + shift * vec2(-1.0, 1.0)).r;
	return a * w.x + b * w.y + c * w.z;
}


void fragment() {
	vec3 n = normalize(dir);
	// how blue the star is, 0 red .. 1 blue, from its middle colour (Karst ~0, Sol ~0.55, Vael 1)
	float temp = clamp((hot.b - hot.r + 0.65) / 0.7, 0.0, 1.0);
	// the whole face turns slowly: a whole number of turns an hour, faster for quick stars
	float turn = max(1.0, floor(flow * 5.0 + 0.5)) / 3600.0;
	vec2 at = vec2(UV.x, mix(UV.y, 1.0 - UV.y, step(0.5, fract(seed * 7.13))));
	vec2 uv = at + vec2(seed - fract(TIME * turn), 0.0);
	vec4 base = texture(plasma, uv);
	// the flow at this point, east / north (radians a cycle), turned into the map's u / v; held still near the poles,
	// where the map's u squeezes together
	float cl = cos((0.5 - UV.y) * PI);
	vec2 vel = vec2(base.b * 2.0 - 1.0, (base.a - 0.55) / 0.45);
	vec2 duv = vec2(vel.x / (2.0 * PI * max(cl, 0.2)), -vel.y / PI) * smoothstep(0.08, 0.3, cl);
	duv *= CARRY * flow * churn;
	// each patch starts its cycle at its own time (by the big flows and the cells), so the fades never line up into a
	// pulse; both phases read the same place, carried a different way (no jump), so a fade only blurs by part of a cell
	float ph = TIME / PERIOD + base.g * 1.7 + base.r * 0.9;
	float f0 = fract(ph);
	float f1 = fract(ph + 0.5);
	float w0 = 1.0 - abs(1.0 - 2.0 * f0);
	float w1 = 1.0 - w0;
	vec4 s0 = texture(plasma, uv - duv * (f0 - 0.5));
	vec4 s1 = texture(plasma, uv - duv * (f1 - 0.5));
	// blend keeping the contrast (two different samples averaged go flat mid-fade)
	float keep = inversesqrt(w0 * w0 + w1 * w1);
	float cells = clamp(0.42 + (s0.r * w0 + s1.r * w1 - 0.42) * keep, 0.0, 1.0);
	float flows = clamp(0.5 + (s0.g * w0 + s1.g * w1 - 0.5) * keep, 0.0, 1.0);
	// fine granules once a texel of the map covers more than a pixel or so (and always when riding); red stars' are
	// big and soft, blue stars' small
	float texel = length(fwidth(n)) * 512.0 / (2.0 * PI);
	float detail = max(smoothstep(1.2, 0.35, texel), close);
	vec2 bend = (vec2(flows, cells) - 0.5) * 0.14;
	float fine = tri_grain(n, bend + vec2(TIME / 3600.0 * 12.0 + seed, seed * 0.61), mix(1.8, 4.2, temp));
	cells = mix(cells, cells * 0.6 + fine * 0.4, detail * mix(0.75, 1.0, temp));
	// bright filaments along one contour of the big flows, which wanders a little so they slide and curl; faded out
	// where they'd be thinner than a pixel
	float lev = 0.63 + 0.04 * sin(2.0 * PI * (TIME / WANDER + base.r * 0.6));
	float fil = (1.0 - smoothstep(0.0, 0.045, abs(s0.g - lev))) * w0 + (1.0 - smoothstep(0.0, 0.045, abs(s1.g - lev))) * w1;
	fil *= smoothstep(3.0, 1.2, texel);
	// patches welling up brighter and fading, each on its own clock (by the cells and flows under it)
	float well = sin(2.0 * PI * (TIME / WELL + base.g * 2.3 + base.r * 1.4));
	float mu = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float limb = pow(mu, 0.5);
	float v = cells * 0.55 + flows * 0.45 + fil * mix(0.12, 0.32, temp);
	v *= 1.0 + 0.16 * well * smoothstep(0.35, 0.6, cells);
	v *= mix(mix(0.42, 0.55, temp), 1.0, smoothstep(0.16, 0.32, flows)); // dark spots where the big flow is low
	// (riding: more contrast, so the churn reads across a face that fills the view; red stars softer)
	float gam = mix(1.6, 2.3, close) * mix(0.85, 1.1, temp);
	vec3 col = mix(cool, hot, clamp(pow(v, gam) * limb * mix(1.5, 1.35, close), 0.0, 1.0));
	// faint arcs near the rim: a contour of the cells that comes and goes, only where the disc turns away
	float rim = pow(1.0 - mu, 3.0) * (1.0 - close);
	float arc = 1.0 - smoothstep(0.0, 0.05, abs(s1.r - 0.55 - 0.08 * sin(2.0 * PI * TIME / ARCS + base.g * 4.0)));
	col += hot * arc * rim * 0.45;
	ALBEDO = col * bright * mix(0.55, 1.0, limb) * mix(1.0, 0.72, close);
}
