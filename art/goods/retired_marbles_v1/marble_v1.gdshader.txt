// The four spices as glass marbles with something alive inside (the user, 2026-12-23: "The 4 spices models should be
// marbles filled with cool particles and fluid vfx to represent each"). ONE program for all four; `kind` and four
// colours (set in each good's marble_<good>.tres) pick which, and each recalls its world seen from space:
//   0 Ochre (J)     an endless sandstorm streaming round over tiny dunes, amber glints in the grains
//   1 Amaranth (Q)  heavy magenta smoke folding slowly like ink in water, darker petals forming and dissolving
//   2 Cerule (K)    iridescent liquid, blue to teal and violet, thin bright filaments curling, small lights rising
//   3 Solferine (A) near-black blood-red fluid round a tiny black sun with a glowing rim, embers thrown out and falling
//                   back, arcs over the sun
// They part in greyscale by build as well as colour: a solid floor and fast sideways streaks; slow soft billows;
// a full liquid with hair-thin lines and rising points; a dark ball round a black disc with a bright ring.
// The mesh is any sphere round `centre` (the model's own units): the shader looks into it. The view ray is bent at
// the glass, then STEPS samples through the ball read ONE small tiling noise texture (marble_noise.png, baked by
// tools/bake_marble.gd: R soft clouds, G turbulence, B cells, A a second cloud) once or twice each; grains, lights
// and embers are worked out from hashed cells and points (no particles in Compatibility); then the glass: a dark
// edge, a reflected sky band, two sharp highlights fixed to the view (they stay put while the marble turns) and a
// soft caustic low in the ball. Every time rate is a whole number of cycles an hour, and every hashed grid wraps
// round the ball, so Godot's hourly TIME wrap lands on the same frame. `still` >= 0 freezes it (pictures).
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_opaque;

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform int kind = 0;
uniform vec3 centre = vec3(0.0, 0.5, 0.0);
uniform vec4 col_deep : source_color = vec4(0.25, 0.08, 0.02, 1.0);
uniform vec4 col_main : source_color = vec4(0.85, 0.38, 0.1, 1.0);
uniform vec4 col_hot : source_color = vec4(1.0, 0.7, 0.3, 1.0);
uniform vec4 col_glint : source_color = vec4(1.0, 0.85, 0.5, 1.0);
uniform float bright = 1.0;
uniform float still = -1.0; // >= 0: a fixed moment in seconds, for pictures

const int STEPS = 5;

varying vec3 lpos;
varying vec3 ldir;

void vertex() {
	lpos = VERTEX;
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

// ---------------------------------------------------------------- what is inside, at p (|p| < 1): colour, density
vec4 ochre(vec3 p, float t) {
	float a = atan(p.z, p.x) / TAU; // -0.5..0.5 round the upright axis
	float rr = length(p.xz);
	float lo = 1.0 - smoothstep(-0.3, 0.8, p.y); // the storm hugs the dunes
	float sp = cyc(t, 720.0); // the storm goes round every 5 s
	vec2 uv = vec2(a - sp, p.y * 3.2 + rr * 0.6); // one tile round, three high: long streams
	uv.y += 0.05 * sin(TAU * (a * 3.0 + cyc(t, 240.0)));
	vec4 s = tex(uv);
	float streak = (smoothstep(0.45, 0.8, s.g) * (0.3 + 0.9 * lo) + 0.05) * (0.35 + 0.65 * smoothstep(-0.3, 0.0, p.y)); // thin over the dunes
	// grains: one in some cells of a grid that wraps round the ball, carried faster than the dust
	vec2 g = vec2((a + 0.5 - cyc(t, 1080.0)) * 64.0, p.y * 14.0 + 0.3 * sin(TAU * (a * 2.0 + cyc(t, 180.0))));
	vec2 id = vec2(mod(floor(g.x), 64.0), floor(g.y));
	vec2 gp = vec2(h21(id + 3.7), h21(id + 9.2)) * 0.6 + 0.2;
	float grain = smoothstep(0.24, 0.0, length((fract(g) - gp) * vec2(1.0, 1.7))) * step(0.5, h21(id)) * (0.35 + lo);
	vec3 c = mix(col_deep.rgb, col_main.rgb, clamp(s.r * 0.8 + lo * 0.35, 0.0, 1.0)) * (0.7 + 0.6 * s.a);
	c = mix(c, col_glint.rgb * 1.6, clamp(grain, 0.0, 1.0));
	return vec4(c, streak * 1.8 + grain * 3.0);
}

vec4 amaranth(vec3 p, float t) {
	float ang = cyc(t, 60.0) * TAU + 0.5 * sin(TAU * cyc(t, 40.0) + p.y * 2.5);
	vec2 r2 = rot(p.xz, ang);
	vec2 base = r2 * 0.45 + vec2(p.y * 0.23, p.y * 0.31);
	vec4 w = tex(base * 0.7 + vec2(cyc(t, 12.0), 0.0));
	vec4 s = tex(base + (w.ra - 0.5) * 0.5 + vec2(0.0, cyc(t, 24.0)));
	float smoke = smoothstep(0.3, 0.78, s.r);
	float breathe = 0.5 + 0.5 * sin(TAU * cyc(t, 30.0) + w.a * TAU);
	float petal = smoothstep(0.5, 0.64, s.b * (0.7 + 0.45 * breathe)) * smoothstep(0.1, 0.5, smoke);
	vec3 c = mix(col_main.rgb, col_hot.rgb, smoothstep(0.62, 0.95, s.r) * 0.7);
	c = mix(c, col_deep.rgb, petal);
	return vec4(c * (0.75 + 0.4 * s.a), smoke * 1.7 + petal * 2.5 + 0.1);
}

vec4 cerule(vec3 p, float t, float film) {
	vec2 r2 = rot(p.xz, cyc(t, 60.0) * TAU + p.y * 1.2);
	vec2 base = r2 * 0.5 + vec2(p.y * 0.37, -p.y * 0.21);
	vec4 w = tex(base * 0.6 - vec2(0.0, cyc(t, 9.0)));
	vec4 s = tex(base + (w.ga - 0.5) * 0.35 + vec2(cyc(t, 15.0), 0.0));
	float h = s.r * 1.6 + p.y * 0.4 + cyc(t, 45.0) + film;
	vec3 k = 0.5 + 0.5 * cos(TAU * (h + vec3(0.0, 0.333, 0.667)));
	k *= k;
	k /= k.x + k.y + k.z;
	vec3 c = col_deep.rgb * k.x + col_main.rgb * k.y + col_hot.rgb * k.z;
	// few broad slow filaments (thin ones glittered at card size): a contour of the larger, slower read
	float fil = (1.0 - smoothstep(0.0, 0.07, abs(w.g - 0.5))) * smoothstep(0.45, 0.75, s.r);
	c = c * (0.55 + 0.55 * s.a) + col_glint.rgb * fil * 1.8;
	return vec4(c, 0.85 + fil * 2.0);
}

const float SUN = 0.27; // Solferine's black sun, a share of the ball's radius

vec4 solferine(vec3 p, float t) {
	float l = length(p);
	vec2 r2 = rot(p.xz, cyc(t, 36.0) * TAU - l * 1.5);
	vec4 s = tex(r2 * 0.6 + vec2(p.y * 0.4, p.y * 0.2) + vec2(0.0, cyc(t, 12.0)));
	float shell = smoothstep(SUN - 0.01, SUN + 0.05, l) * (1.0 - smoothstep(SUN + 0.08, SUN + 0.3, l));
	float flick = 0.5 + 0.5 * sin(TAU * cyc(t, 20.0) + s.a * TAU);
	float arc = (1.0 - smoothstep(0.0, 0.05, abs(s.g - 0.5))) * shell * (0.3 + 0.7 * flick);
	vec3 c = mix(col_deep.rgb, col_main.rgb, s.r * s.r * 1.3);
	c += col_hot.rgb * (arc * 3.0 + 0.25 * exp(-(l - SUN) * 12.0));
	return vec4(c, 0.35 + s.r * 0.6 + arc * 2.0);
}

// ---------------------------------------------------------------- points of light: embers (3), rising lights (2)
// Each point's glow on the ray o + d t (t 0..tmax), from its nearest approach.
vec3 points(vec3 o, vec3 d, float tmax, float t) {
	vec3 sum = vec3(0.0);
	int n = kind == 3 ? 12 : 9;
	for (int i = 0; i < 12; i++) {
		if (i >= n) {
			break;
		}
		float fi = float(i);
		float rate = (kind == 3 ? 700.0 : 260.0) + fi * 53.0; // cycles an hour, whole
		float x = t * rate / 3600.0 + h11(fi * 1.31);
		float ph = fract(x);
		float ci = mod(floor(x), rate); // which throw this is; wraps with the hour
		vec3 pos;
		float k;
		vec3 col;
		if (kind == 3) {
			// thrown out of the sun and falling back, bending a little sideways
			vec3 dir = normalize(vec3(h11(fi * 3.1 + ci * 1.7), h11(fi * 5.3 + ci * 2.9), h11(fi * 7.7 + ci * 0.37)) - 0.5);
			float up = 0.28 + 0.38 * h11(fi * 9.1 + ci * 4.3);
			float r = SUN + 4.0 * up * ph * (1.0 - ph);
			vec3 side = normalize(cross(dir, vec3(0.31, 0.9, 0.27)));
			pos = dir * r + side * ph * ph * 0.12;
			k = (1.0 - 0.55 * ph) * smoothstep(0.0, 0.04, ph);
			col = mix(col_glint.rgb, col_hot.rgb, ph);
		} else {
			// rising through the liquid on its own column, fading in and out
			float ang = TAU * h11(fi * 2.3);
			float rad = 0.65 * sqrt(h11(fi * 4.9));
			pos = vec3(cos(ang) * rad, -0.85 + 1.7 * ph, sin(ang) * rad);
			pos.xz += 0.06 * vec2(sin(TAU * ph * 2.0 + fi), cos(TAU * ph * 2.0 + fi));
			k = sin(3.14159 * ph);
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
	vec3 q0 = normalize(lpos - centre); // where the ray enters, on the unit ball
	vec3 d = normalize(ldir);
	vec3 dr = normalize(refract(d, q0, 1.0 / 1.45));
	float L = max(-2.0 * dot(q0, dr), 0.0); // the chord through the ball
	vec3 vn = normalize(NORMAL);
	float ndv = clamp(dot(vn, VIEW), 0.0, 1.0);
	float tmax = L;
	vec3 exitp = q0 + dr * L;
	vec3 back = col_deep.rgb * 0.25 + col_main.rgb * 0.45 * smoothstep(-0.3, -0.95, exitp.y); // far wall, a caustic low
	if (kind == 0 && dr.y < -0.0001) {
		// Ochre's dunes: a floor across the bottom of the ball, rippled and drifting
		float tf = (-0.3 - q0.y) / dr.y;
		if (tf > 0.0 && tf < L) {
			tmax = tf;
			vec3 fp = q0 + dr * tf;
			vec4 s = tex(fp.xz * 0.8 + vec2(cyc(t, 6.0), 0.0));
			float rip = 0.5 + 0.5 * sin((fp.x * 0.8 + fp.z * 0.6 + s.r * 0.5) * 48.0);
			back = mix(col_deep.rgb, col_main.rgb * 1.15, clamp(0.25 + 0.55 * s.r + 0.2 * rip, 0.0, 1.0));
			back *= 0.7 + 0.5 * smoothstep(0.3, 0.7, s.g);
			vec2 sc = floor(fp.xz * 70.0);
			float tw = step(0.985, h21(sc + floor(cyc(t, 1800.0) * 4.0)));
			back += col_glint.rgb * tw * 1.5;
		}
	}
	if (kind == 3) {
		// the black sun: stops the ray, a glowing rim where it is seen edge on
		float b = dot(q0, dr);
		float disc = b * b - (1.0 - SUN * SUN);
		if (disc > 0.0) {
			float ts = -b - sqrt(disc);
			if (ts > 0.0 && ts < L) {
				tmax = ts;
				vec3 sn = normalize(q0 + dr * ts);
				float rim = pow(1.0 - clamp(dot(sn, -dr), 0.0, 1.0), 4.0);
				back = col_hot.rgb * rim * 3.0 + col_glint.rgb * pow(rim, 10.0) * 2.5;
			}
		}
		float near = length(cross(-q0, dr)); // the ray's nearest pass by the centre
		if (tmax == L) {
			back += col_hot.rgb * 0.9 * exp(-(near - SUN) * 12.0); // the corona, beside the disc only
		}
	}
	vec3 col = vec3(0.0);
	float trans = 1.0;
	float dt = tmax / float(STEPS);
	for (int i = 0; i < STEPS; i++) {
		vec3 p = q0 + dr * (dt * (float(i) + 0.5));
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
	// the glass, in view space so its lights stay put while the marble turns
	vec3 r = reflect(-VIEW, vn);
	float fres = 0.05 + 0.75 * pow(1.0 - ndv, 3.0);
	vec3 sky = mix(vec3(0.02, 0.02, 0.03), vec3(0.55, 0.56, 0.6), smoothstep(-0.1, 0.7, r.y));
	col = col * (1.0 - fres) + sky * fres;
	col *= mix(0.45, 1.0, smoothstep(0.0, 0.3, ndv)); // a dark edge, so the ball reads as glass
	float spec = pow(max(dot(r, normalize(vec3(-0.45, 0.65, 0.6))), 0.0), 320.0) * 2.5;
	spec += pow(max(dot(r, normalize(vec3(0.6, 0.15, 0.75))), 0.0), 90.0) * 0.35;
	col += col_main.rgb * 0.3 * smoothstep(-0.45, -0.95, vn.y) * ndv; // light gathered low in the glass
	ALBEDO = col * bright + vec3(spec);
}
