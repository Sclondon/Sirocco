shader_type spatial;
// Every star's disc (one shared program; colours and speed per star from Data.SYSTEMS). Colour and markings are in
// the baked plasma map (assets/stars/plasma.png: R cells, G big flows and spots, B / A a swirling flow field, all
// from 3D noise on the sphere); this shader only moves them. The map is carried along its own flow field in two
// phases cross-faded (the usual flow-map method), each phase's start put off by the big flows so the fade never
// pulses all at once; dark spots, cells and bright filaments (a contour of the big flows) all drift with it. Up close
// the fine granules (assets/stars/granules.png, read three ways round the sphere, so no poles pinch) fade in,
// bent by the same churn. The disc is brighter in the middle and dims and reddens toward its edge.
// TIME wraps every hour: every rate here repeats a whole number of times an hour, so nothing jumps.

render_mode unshaded, cull_back, shadows_disabled;

uniform sampler2D plasma : filter_linear_mipmap, repeat_enable;
uniform sampler2D granules : filter_linear_mipmap, repeat_enable;
uniform vec3 hot : source_color = vec3(1.0, 0.95, 0.75); // the middle of the disc
uniform vec3 cool : source_color = vec3(0.95, 0.42, 0.1); // the edge and the dark lanes
uniform float bright = 1.2;
uniform float flow = 1.0; // how fast it churns (per star)
uniform float churn = 1.0; // how far the surface is carried each cycle (all stars)
uniform float close = 0.0; // set by Main: 0 from afar .. 1 riding the star. Dimmer and finer grained, so its face
// fills the view below the ship without whiting it out

const float PERIOD = 9.0; // seconds per cross-fade cycle (3600 / 9 = 400: whole)

varying vec3 dir; // the point on the unit sphere, in the star's own space


void vertex() {
	dir = VERTEX;
}


float tri_grain(vec3 n, vec2 shift) {
	vec3 w = pow(abs(n), vec3(4.0));
	w /= (w.x + w.y + w.z);
	vec3 p = n * 3.0;
	float a = texture(granules, p.yz + shift).r;
	float b = texture(granules, p.zx - shift.yx).r;
	float c = texture(granules, p.xy + shift * vec2(-1.0, 1.0)).r;
	return a * w.x + b * w.y + c * w.z;
}


void fragment() {
	vec3 n = normalize(dir);
	// the whole face turns slowly: a whole number of turns an hour, faster for quick stars
	float turn = max(1.0, floor(flow * 5.0 + 0.5)) / 3600.0;
	vec2 uv = UV + vec2(-fract(TIME * turn), 0.0);
	vec4 base = texture(plasma, uv);
	// the flow at this point, east / north (radians a cycle), turned into the map's u / v; held still near the poles,
	// where the map's u squeezes together
	float cl = cos((0.5 - UV.y) * PI);
	vec2 vel = vec2(base.b * 2.0 - 1.0, (base.a - 0.55) / 0.45);
	vec2 duv = vec2(vel.x / (2.0 * PI * max(cl, 0.2)), -vel.y / PI) * smoothstep(0.08, 0.3, cl);
	duv *= 0.05 * flow * churn;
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
	// fine granules once a texel of the map covers more than a pixel or so (and always when riding)
	float texel = length(fwidth(n)) * 512.0 / (2.0 * PI);
	float detail = max(smoothstep(1.2, 0.35, texel), close);
	vec2 bend = (vec2(flows, cells) - 0.5) * 0.06;
	float fine = tri_grain(n, bend + vec2(TIME / 3600.0 * 3.0, 0.0));
	cells = mix(cells, cells * 0.6 + fine * 0.4, detail);
	// bright filaments along one contour of the big flows, faded out where they'd be thinner than a pixel
	float fil = (1.0 - smoothstep(0.0, 0.045, abs(s0.g - 0.63))) * w0 + (1.0 - smoothstep(0.0, 0.045, abs(s1.g - 0.63))) * w1;
	fil *= smoothstep(3.0, 1.2, texel);
	float mu = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float limb = pow(mu, 0.5);
	float v = cells * 0.55 + flows * 0.45 + fil * 0.22;
	v *= mix(0.5, 1.0, smoothstep(0.16, 0.32, flows)); // dark spots where the big flow is low
	// (riding: more contrast, so the churn reads across a face that fills the view)
	vec3 col = mix(cool, hot, clamp(pow(v, mix(1.6, 2.3, close)) * limb * mix(1.5, 1.35, close), 0.0, 1.0));
	ALBEDO = col * bright * mix(0.55, 1.0, limb) * mix(1.0, 0.72, close);
}
