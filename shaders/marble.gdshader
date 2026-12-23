// The four spices as glass shapes with something alive inside (the user, 2026-12-23: "The 4 spices models should be
// marbles filled with cool particles and fluid vfx to represent each", then "I like the marbles, but actually lets
// have them each but a unique 3d shape"). ONE program for all four; `kind` picks the shape and the insides, four
// colours (each good's marble_<good>.tres) the hues, and each recalls its world seen from space:
//   0 Ochre (J)     an hourglass: a sandstorm swirling in the upper bulb, pouring through the waist onto a heap
//   1 Amaranth (Q)  a closed bud of six twisted lobes: magenta smoke folding upward, darker petals forming and fading
//   2 Cerule (K)    a ring twisted once on itself: iridescent liquid (blue, teal, violet) running round and round it,
//                   a few broad filaments and small lights carried along the ring
//   3 Solferine (A) an eight-pointed star crystal (two crossed tetrahedra), black glass: a black sun with a burning
//                   rim at its heart, light bleeding out along the points, embers thrown out and falling back
// The mesh (tools/build_goods.py MARBLES) is only where the glass starts: the shape itself is the inside test here
// (`inside`), in unit space round `centre` scaled by `size`, so the ray can leave and re-enter (the ring's hole).
// The view ray is bent at the glass by the mesh's normal, then STEPS samples through the unit ball read ONE small
// tiling noise texture (marble_noise.png, baked by tools/bake_marble.gd: R soft clouds, G turbulence, B cells, A a
// second cloud) once or twice each, only where inside; grains, lights and embers come from hashed cells and points
// (no particles in Compatibility). Then the glass, from the mesh's own normals so facets and edges catch the light:
// a dark edge, a reflected sky band and two highlights fixed to the view (they stay put while the shape turns).
// Every time rate is a whole number of cycles an hour, and every hashed grid wraps, so Godot's hourly TIME wrap lands
// on the same frame. `still` >= 0 freezes it (pictures). The ball version is kept in art/goods/retired_marbles_v1/.
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_opaque;

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform int kind = 0;
uniform vec3 centre = vec3(0.0, 0.5, 0.0);
uniform float size = 0.42; // one unit of the shape's own space, in the model's units
uniform vec4 col_deep : source_color = vec4(0.25, 0.08, 0.02, 1.0);
uniform vec4 col_main : source_color = vec4(0.85, 0.38, 0.1, 1.0);
uniform vec4 col_hot : source_color = vec4(1.0, 0.7, 0.3, 1.0);
uniform vec4 col_glint : source_color = vec4(1.0, 0.85, 0.5, 1.0);
uniform float bright = 1.0;
uniform float still = -1.0; // >= 0: a fixed moment in seconds, for pictures

const int STEPS = 7;
const float SUN = 0.25; // Solferine's black sun, in shape units
const float RING_R = 0.62; // Cerule's ring: its radius, the tube's half width and half thickness
const float RING_A = 0.3;
const float RING_B = 0.14;

varying vec3 lpos;
varying vec3 lnorm;
varying vec3 ldir;

void vertex() {
	lpos = VERTEX;
	lnorm = NORMAL;
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 fwd = -INV_VIEW_MATRIX[2].xyz;
	// orthographic (the market's stage): every ray runs along the camera's forward
	vec3 wd = PROJECTION_MATRIX[3][3] > 0.5 ? fwd : wp - INV_VIEW_MATRIX[3].xyz;
	ldir = inverse(mat3(MODEL_MATRIX)) * wd;
}

float h21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float h11(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
}

vec2 rot(vec2 v, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec2(c * v.x - s * v.y, s * v.x + c * v.y);
}

vec4 tex(vec2 uv) {
	return texture(noise_tex, uv);
}

// n whole cycles an hour: the phase, 0..1
float cyc(float t, float n) {
	return fract(t * n / 3600.0);
}

// ---------------------------------------------------------------- the shapes (unit space, y up; the same sums as
// tools/build_goods.py's meshes)
float hourglass_r(float y) {
	float ay = abs(y);
	return min(sqrt(max(1.0 - ay * ay, 0.0)) * 0.98, 0.085 + 0.56 * smoothstep(0.0, 0.5, ay));
}

float bud_r(float y, float th) {
	float t = clamp((y + 1.0) * 0.5, 0.0, 1.0);
	float r = 0.64 * sin(3.14159 * pow(t, 0.72)) * (1.0 - 0.32 * t);
	return r * (1.0 + 0.22 * cos(6.0 * (th + 1.1 * y)));
}

// Solferine's star, from the shape's frame to the cube's (a body diagonal stood upright), corners at +-1
vec3 to_cube(vec3 p) {
	return vec3(dot(vec3(0.78868, 0.57735, -0.21132), p), dot(vec3(-0.57735, 0.57735, -0.57735), p),
			dot(vec3(-0.21132, 0.57735, 0.78868), p)) * 1.7320508;
}

bool inside(vec3 p) {
	if (kind == 0) {
		return abs(p.y) < 1.0 && length(p.xz) < hourglass_r(p.y);
	} else if (kind == 1) {
		return abs(p.y) < 1.0 && length(p.xz) < bud_r(p.y, atan(p.z, p.x));
	} else if (kind == 2) {
		float ph = atan(p.y, p.x);
		vec2 uv = rot(vec2(length(p.xy) - RING_R, p.z), -ph * 0.5);
		return (uv.x * uv.x) / (RING_A * RING_A) + (uv.y * uv.y) / (RING_B * RING_B) < 1.0;
	}
	vec3 q = to_cube(p);
	float ma = max(max(-q.x - q.y - q.z, -q.x + q.y + q.z), max(q.x - q.y + q.z, q.x + q.y - q.z));
	float mb = max(max(q.x + q.y + q.z, q.x - q.y - q.z), max(-q.x + q.y - q.z, -q.x - q.y + q.z));
	return min(ma, mb) < 1.0;
}

// ---------------------------------------------------------------- what is inside, at p: colour, density
vec4 ochre(vec3 p, float t) {
	float a = atan(p.z, p.x) / TAU; // -0.5..0.5 round the upright axis
	float rr = length(p.xz);
	float heap = -0.62 + 0.1 * (1.0 - smoothstep(0.0, 0.5, rr)); // the heap in the lower bulb, a cone under the stream
	if (p.y < heap) {
		vec4 s = tex(p.xz * 0.9 + vec2(0.0, cyc(t, 4.0)));
		vec3 c = mix(col_deep.rgb, col_main.rgb * 1.1, 0.35 + 0.5 * s.r);
		float tw = step(0.985, h21(floor(p.xz * 60.0) + floor(cyc(t, 1800.0) * 4.0)));
		return vec4(c + col_glint.rgb * tw * 1.5, 40.0);
	}
	// the stream through the waist: a thin falling column, grains running down it
	if (rr < 0.075 && p.y < 0.45) {
		vec2 g = vec2(a * 6.0, p.y * 24.0 + cyc(t, 2400.0) * 48.0);
		float gr = step(0.55, h21(vec2(mod(floor(g.x), 6.0), mod(floor(g.y), 48.0))));
		return vec4(mix(col_main.rgb, col_glint.rgb * 1.4, gr), 14.0);
	}
	float sp = cyc(t, 720.0); // the storm goes round every 5 s and sinks toward the waist
	vec2 uv = vec2(a - sp, p.y * 3.2 + rr * 0.6 + cyc(t, 240.0)); // one tile round, three high: long streams
	uv.y += 0.05 * sin(TAU * (a * 3.0 + cyc(t, 240.0)));
	vec4 s = tex(uv);
	float up = smoothstep(-0.1, 0.2, p.y); // the storm fills the upper bulb, a thin haze below
	float streak = (smoothstep(0.45, 0.8, s.g) * 1.1 + 0.08) * (0.15 + 0.85 * up);
	// grains: one in some cells of a grid that wraps round the bulb, carried faster than the dust
	vec2 g = vec2((a + 0.5 - cyc(t, 1080.0)) * 64.0, p.y * 14.0 + 0.3 * sin(TAU * (a * 2.0 + cyc(t, 180.0))));
	vec2 id = vec2(mod(floor(g.x), 64.0), floor(g.y));
	vec2 gp = vec2(h21(id + 3.7), h21(id + 9.2)) * 0.6 + 0.2;
	float grain = smoothstep(0.24, 0.0, length((fract(g) - gp) * vec2(1.0, 1.7))) * step(0.5, h21(id)) * (0.3 + up);
	vec3 c = mix(col_deep.rgb, col_main.rgb, clamp(s.r * 0.8 + 0.3, 0.0, 1.0)) * (0.7 + 0.6 * s.a);
	c = mix(c, col_glint.rgb * 1.6, clamp(grain, 0.0, 1.0));
	return vec4(c * 1.2, streak * 3.6 + grain * 3.0);
}

vec4 amaranth(vec3 p, float t) {
	float ang = cyc(t, 60.0) * TAU + 0.5 * sin(TAU * cyc(t, 40.0) + p.y * 2.5);
	vec2 r2 = rot(p.xz, ang);
	vec2 base = r2 * 0.45 + vec2(p.y * 0.23, p.y * 0.31);
	vec4 w = tex(base * 0.7 + vec2(cyc(t, 12.0), 0.0));
	vec4 s = tex(base + (w.ra - 0.5) * 0.5 - vec2(0.0, cyc(t, 24.0))); // folding upward
	float smoke = smoothstep(0.3, 0.78, s.r);
	float breathe = 0.5 + 0.5 * sin(TAU * cyc(t, 30.0) + w.a * TAU);
	float petal = smoothstep(0.5, 0.64, s.b * (0.7 + 0.45 * breathe)) * smoothstep(0.1, 0.5, smoke);
	vec3 c = mix(col_main.rgb, col_hot.rgb, smoothstep(0.62, 0.95, s.r) * 0.7);
	c = mix(c, col_deep.rgb, petal);
	return vec4(c * (0.95 + 0.45 * s.a), smoke * 2.2 + petal * 3.0 + 0.2);
}

vec4 cerule(vec3 p, float t, float film) {
	// round the ring (in the xy plane): the flow is carried along its angle
	float ph = atan(p.y, p.x) / TAU;
	float rho = length(p.xy) - RING_R;
	vec2 base = vec2(ph * 2.0 - cyc(t, 60.0) * 2.0, rho * 0.9 + p.z * 0.7); // two tiles round
	vec4 w = tex(base + vec2(0.0, cyc(t, 9.0)));
	vec4 s = tex(base * 2.0 + (w.ga - 0.5) * 0.35 - vec2(cyc(t, 120.0) * 2.0, 0.0));
	float h = s.r * 1.6 + rho * 0.8 + cyc(t, 45.0) + film;
	vec3 k = 0.5 + 0.5 * cos(TAU * (h + vec3(0.0, 0.333, 0.667)));
	k *= k;
	k /= k.x + k.y + k.z;
	vec3 c = col_deep.rgb * k.x + col_main.rgb * k.y + col_hot.rgb * k.z;
	// a few broad slow filaments (thin ones glittered at card size): a contour of the larger, slower read
	float fil = (1.0 - smoothstep(0.0, 0.07, abs(w.g - 0.5))) * smoothstep(0.45, 0.75, s.r);
	c = c * (0.8 + 0.6 * s.a) + col_glint.rgb * fil * 1.8;
	return vec4(c, 1.6 + fil * 2.0);
}

vec4 solferine(vec3 p, float t) {
	float l = length(p);
	vec2 r2 = rot(p.xz, cyc(t, 36.0) * TAU - l * 1.5);
	vec4 s = tex(r2 * 0.6 + vec2(p.y * 0.4, p.y * 0.2) + vec2(0.0, cyc(t, 12.0)));
	float shell = smoothstep(SUN - 0.01, SUN + 0.05, l) * (1.0 - smoothstep(SUN + 0.08, SUN + 0.3, l));
	float flick = 0.5 + 0.5 * sin(TAU * cyc(t, 20.0) + s.a * TAU);
	float arc = (1.0 - smoothstep(0.0, 0.05, abs(s.g - 0.5))) * shell * (0.3 + 0.7 * flick);
	// light bleeding out along the eight points, pulsing outward
	vec3 q = to_cube(p);
	float along = dot(normalize(abs(q) + 1e-4), vec3(0.57735));
	float beam = pow(clamp(along, 0.0, 1.0), 60.0) * smoothstep(SUN, SUN + 0.15, l);
	beam *= 0.55 + 0.45 * sin(TAU * (l * 2.0 - cyc(t, 900.0)));
	vec3 c = mix(col_deep.rgb, col_main.rgb, s.r * s.r * 1.3);
	c += col_hot.rgb * (arc * 3.0 + beam * 2.2 + 0.25 * exp(-(l - SUN) * 12.0));
	return vec4(c, 0.5 + s.r * 0.6 + arc * 2.0 + beam * 2.0);
}

// ---------------------------------------------------------------- points of light: embers (3), lights (2)
// Each point's glow on the ray o + d t (t 0..tmax), from its nearest approach.
vec3 points(vec3 o, vec3 d, float tmax, float t) {
	vec3 sum = vec3(0.0);
	int n = kind == 3 ? 12 : 9;
	for (int i = 0; i < 12; i++) {
		if (i >= n) {
			break;
		}
		float fi = float(i);
		float rate = (kind == 3 ? 700.0 : 160.0) + fi * 53.0; // cycles an hour, whole
		float x = t * rate / 3600.0 + h11(fi * 1.31);
		float ph = fract(x);
		float ci = mod(floor(x), rate); // which throw this is; wraps with the hour
		vec3 pos;
		float k;
		vec3 col;
		if (kind == 3) {
			// thrown out of the sun along a point of the star and falling back
			vec3 v = vec3(h11(fi * 3.1 + ci * 1.7), h11(fi * 5.3 + ci * 2.9), h11(fi * 7.7 + ci * 0.37));
			vec3 dir = sign(v - 0.5) * 0.57735 + (v - 0.5) * 0.25; // a cube corner, a little off
			dir = normalize(vec3(dot(vec3(0.78868, -0.57735, -0.21132), dir), dot(vec3(0.57735, 0.57735, 0.57735), dir),
					dot(vec3(-0.21132, -0.57735, 0.78868), dir))); // back to the shape's frame
			float up = 0.3 + 0.4 * h11(fi * 9.1 + ci * 4.3);
			pos = dir * (SUN + 4.0 * up * ph * (1.0 - ph));
			k = (1.0 - 0.55 * ph) * smoothstep(0.0, 0.04, ph);
			col = mix(col_glint.rgb, col_hot.rgb, ph);
		} else {
			// carried round the ring, each in its own lane of the tube
			float a = TAU * (ph + h11(fi * 2.3));
			vec2 off = vec2(h11(fi * 4.9) - 0.5, h11(fi * 6.1) - 0.5) * vec2(RING_A, RING_B) * 1.1;
			off = rot(off, a * 0.5);
			pos = vec3(cos(a) * (RING_R + off.x), sin(a) * (RING_R + off.x), off.y);
			k = 0.6 + 0.4 * sin(TAU * ph * 3.0 + fi);
			col = col_glint.rgb;
		}
		float tt = clamp(dot(pos - o, d), 0.0, tmax);
		vec3 q = o + d * tt - pos;
		float d2 = dot(q, q);
		sum += col * k * (exp(-d2 * 2600.0) * 2.2 + exp(-d2 * 160.0) * 0.25);
	}
	return sum;
}

void fragment() {
	float t = still >= 0.0 ? still : TIME;
	vec3 q0 = (lpos - centre) / size; // where the ray enters, in the shape's units
	vec3 d = normalize(ldir);
	vec3 ln = normalize(lnorm);
	vec3 dr = refract(d, ln, 1.0 / 1.45);
	dr = dot(dr, dr) > 0.0 ? normalize(dr) : d;
	vec3 vn = normalize(NORMAL);
	float ndv = clamp(dot(vn, VIEW), 0.0, 1.0);
	// through the unit ball that holds every shape
	float b = dot(q0, dr);
	float far = max(-b + sqrt(max(b * b - (dot(q0, q0) - 1.0), 0.0)), 0.0);
	float tmax = far;
	vec3 back = col_deep.rgb * 0.2;
	if (kind == 3) {
		// the black sun: stops the ray, a glowing rim where it is seen edge on
		float disc = b * b - (dot(q0, q0) - SUN * SUN);
		if (disc > 0.0) {
			float ts = -b - sqrt(disc);
			if (ts > 0.0 && ts < far) {
				tmax = ts;
				vec3 sn = normalize(q0 + dr * ts);
				float rim = pow(1.0 - clamp(dot(sn, -dr), 0.0, 1.0), 4.0);
				back = col_hot.rgb * rim * 3.0 + col_glint.rgb * pow(rim, 10.0) * 2.5;
			}
		}
		float near = length(cross(-q0, dr)); // the ray's nearest pass by the middle
		if (tmax == far && b < 0.0) {
			back += col_hot.rgb * 0.9 * exp(-(near - SUN) * 12.0); // the corona, beside the disc only
		}
	}
	vec3 col = vec3(0.0);
	float trans = 1.0;
	float dt = tmax / float(STEPS);
	for (int i = 0; i < STEPS; i++) {
		vec3 p = q0 + dr * (dt * (float(i) + 0.5));
		if (!inside(p)) {
			continue;
		}
		vec4 s;
		if (kind == 0) {
			s = ochre(p, t);
		} else if (kind == 1) {
			s = amaranth(p, t);
		} else if (kind == 2) {
			s = cerule(p, t, (1.0 - ndv) * 0.7);
		} else {
			s = solferine(p, t);
		}
		float a = 1.0 - exp(-s.a * dt);
		col += trans * a * s.rgb;
		trans *= 1.0 - a;
	}
	col += trans * back;
	if (kind >= 2) {
		col += points(q0, dr, tmax, t) * (0.45 + 0.55 * trans);
	}
	// the glass, in view space so its lights stay put while the shape turns; facets catch them one by one
	vec3 r = reflect(-VIEW, vn);
	float fres = 0.06 + 0.75 * pow(1.0 - ndv, 3.0);
	vec3 sky = mix(vec3(0.02, 0.02, 0.03), vec3(0.55, 0.56, 0.6), smoothstep(-0.1, 0.7, r.y));
	col = col * (1.0 - fres) + sky * fres;
	col *= mix(0.45, 1.0, smoothstep(0.0, 0.3, ndv)); // a dark edge, so the shape reads as glass
	float spec = pow(max(dot(r, normalize(vec3(-0.45, 0.65, 0.6))), 0.0), 320.0) * 2.5;
	spec += pow(max(dot(r, normalize(vec3(0.6, 0.15, 0.75))), 0.0), 90.0) * 0.35;
	col += col_main.rgb * 0.3 * smoothstep(-0.45, -0.95, vn.y) * ndv; // light gathered low in the glass
	ALBEDO = col * bright + vec3(spec);
}
