shader_type canvas_item;
// The fuel globe on the flight console (the user, 2026-12-23: "The fuel gauge should be a little bubble filled with
// your spice melange fluid, and you should have to consume spice cards to fill it up"; then "fuel gauge liquid needs to
// be a real volume in the guage not an overlay", and "The fuel gauge should be larger than the containeing panel").
// One quad, drawn by scripts/ui/fuel_bubble.gd over the desk's bronze collar. A glass ball seen a little from above
// (VIEW_DOWN). Per pixel the view ray through the ball meets the liquid's plane, which is flat, leans (`tilt`) and bobs
// (`bob`) about the ball's middle, at the height that holds the tank's share of the ball's volume (a spherical cap,
// solved in closed form: no division, exact at empty and full). Three cases along a ray:
// - it enters the liquid through the front glass (below the waterline): the body, deep and dark through the middle and
//   toward the bottom, lighter where the ray runs short (at the glass);
// - it meets the surface first (the ellipse seen from above): the top, brighter than the body, with slow ripples in
//   its sheen and a thin bright line where it meets the glass;
// - it misses the liquid: the empty glass's back wall, dark, faintly lit from below by the liquid.
// Swirls are few, large and soft (the marble noise read at a coarse mip), at two depths turning at different rates.
// The front glass is over all: a rim, a window highlight, a glint. The colour is the four spices by their shares
// (`mix_share`: Ochre, Amaranth, Cerule, Solferine). Under a fifth a red pulse; empty, dry glass with a stain. No fluid
// simulation: the slosh is fuel_bubble.gd's springs.

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float level = 1.0;   // 0 empty .. 1 full
uniform float tilt = 0.0;    // the surface's lean, radians
uniform float bob = 0.0;     // the surface's rise and fall (share of the radius)
uniform float swirl = 0.0;   // 0 .. 1 in a fold
uniform float glow_k = 1.0;  // brighter while the bubble is pressed or a card dissolves in
uniform float low = 0.0;     // 0 .. 1 the red pulse
uniform float shake = 0.0;
uniform vec4 mix_share = vec4(1.0, 0.0, 0.0, 0.0);
uniform vec3 col_ochre : source_color = vec3(1.0, 0.5, 0.1);
uniform vec3 col_amaranth : source_color = vec3(0.95, 0.12, 0.6);
uniform vec3 col_cerule : source_color = vec3(0.15, 0.55, 1.0);
uniform vec3 col_solferine : source_color = vec3(0.32, 0.02, 0.04);
uniform vec3 col_new : source_color = vec3(0.0);  // a card just dissolved: its colour washed through for a moment
uniform float new_k = 0.0;
uniform float preview = 0.0; // the share a card held over the bubble would add: a paler band up to it

const float VIEW_DOWN = 0.3; // radians the ball is seen from above

// The height of the surface over the middle (-1 .. 1) that holds share f of the ball: t^3 - 3t = 2 - 4f.
float cap_height(float f) {
	float c = clamp(1.0 - 2.0 * clamp(f, 0.0, 1.0), -1.0, 1.0);
	return 2.0 * cos(acos(c) / 3.0 + 4.18879);
}

// The spice's colour at a place in the ball (ball units, +y up the liquid), turned by a about the up: large soft
// patches of each spice by its share, a slow soft swirl of light and dark.
vec3 spice(vec3 q, float a, float depth_k, out float swirl_v) {
	mat2 rot = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
	vec2 xz = rot * q.xz;
	vec2 uvq = vec2(xz.x + q.y * 0.3, q.y * 0.5 + xz.y * 0.4) * 0.16 + vec2(depth_k * 0.37, TIME * 0.0083);
	vec4 n1 = textureLod(noise, uvq, 4.0);
	vec4 n2 = textureLod(noise, uvq * 1.7 + n1.rg * 0.25 + vec2(0.5, TIME * 0.0111), 3.5);
	vec4 s = mix_share + 1e-3;
	vec4 w = pow(s * (0.6 + vec4(n1.r, n1.g, n2.r, n2.g) * 0.8), vec4(5.0));
	w /= max(dot(w, vec4(1.0)), 1e-5);
	vec3 fluid = col_ochre * w.x + col_amaranth * w.y + col_cerule * w.z + col_solferine * w.w;
	swirl_v = smoothstep(0.35, 0.75, n2.b + (n1.a - 0.5) * 0.5);
	return mix(fluid, col_new, new_k * (0.6 + 0.4 * n1.b));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	p.y = -p.y; // -1..1, +y up
	p.x += shake * sin(TIME * 90.0) * 0.06;
	float r = length(p);
	if (r > 1.0) {
		discard;
	}
	float zf = sqrt(max(0.0, 1.0 - r * r)); // the ray enters the ball at z = zf (toward the viewer) and leaves at -zf
	// the liquid's up as seen: leaning by tilt, toward the viewer by VIEW_DOWN (so the surface is seen from above)
	vec3 up = normalize(vec3(sin(tilt) * cos(VIEW_DOWN), cos(tilt) * cos(VIEW_DOWN), sin(VIEW_DOWN)));
	vec3 side = normalize(cross(up, vec3(0.0, 0.0, 1.0)));
	vec3 fwd = cross(side, up);
	float wet = step(0.002, level);
	float a = TIME * 0.10472 * (1.0 + 8.0 * swirl);
	// a flat level (the slosh fades out at empty and full, so a full ball stays full)
	float lvl = cap_height(level) + bob * smoothstep(0.0, 0.05, level) * smoothstep(1.0, 0.95, level);
	// along the ray s(z) = dot((p, z), up) rises toward the viewer (up.z > 0); the liquid is where s < lvl
	float s0 = dot(p, up.xy);
	float zc = (lvl - s0) / up.z;     // where the ray meets the surface's plane (up.z >= sin(VIEW_DOWN))
	float z_near = min(zf, zc);       // the liquid's near end on this ray
	float thick = max(0.0, z_near + zf) * wet; // the ray's length in the liquid (0 .. 2)
	bool through_top = zc < zf;       // the ray reaches the liquid through its surface (seen from above)
	// the body: two samples along the ray's run in the liquid, the nearer over the farther
	vec3 body = vec3(0.0);
	float sw0;
	float sw1;
	vec3 q0 = vec3(p, mix(z_near, -zf, 0.3));
	vec3 q1 = vec3(p, mix(z_near, -zf, 0.75));
	vec3 b0 = vec3(dot(q0, side), dot(q0, up), dot(q0, fwd));
	vec3 b1 = vec3(dot(q1, side), dot(q1, up), dot(q1, fwd));
	vec3 f0 = spice(b0 * 1.3, a, 0.0, sw0);
	vec3 f1 = spice(b1 * 1.3, -a * 0.7 + 1.7, 1.0, sw1);
	float dens = 1.0 - exp(-1.9 * thick);           // denser where the ray runs long (through the middle)
	float deep0 = clamp(lvl - b0.y, 0.0, 2.0);      // how far under the surface each sample is
	float deep1 = clamp(lvl - b1.y, 0.0, 2.0);
	vec3 c0 = f0 * (0.62 + 0.7 * sw0) * exp(-0.32 * deep0);
	vec3 c1 = f1 * (0.55 + 0.6 * sw1) * exp(-0.5 * deep1);
	body = mix(c1, c0, 0.55) * (1.4 - 0.6 * dens) * glow_k; // lighter at the glass, darker through the deep middle
	body += f0 * 0.25 * smoothstep(0.55, 1.0, r) * smoothstep(0.0, 0.1, thick) * glow_k; // the glass lit through
	vec3 fluid = f0;
	vec3 c = body;
	if (through_top && thick > 0.0) {
		// the surface: lit from the upper left, with slow soft ripples in its sheen, a bright line at the glass
		vec3 h = vec3(p, zc);
		vec2 sp = vec2(dot(h, side), dot(h, fwd)); // on the surface plane
		vec4 rn = textureLod(noise, sp * 0.35 + vec2(TIME * 0.02, -TIME * 0.013), 2.5);
		vec3 n = normalize(up + (side * (rn.r - 0.5) + fwd * (rn.g - 0.5)) * (0.35 + 1.5 * abs(bob) + swirl * 0.6));
		vec3 L = normalize(vec3(-0.45, 0.7, 0.55));
		float lit = 0.6 + 0.4 * max(dot(n, L), 0.0);
		float spec = pow(max(dot(reflect(-L, n), vec3(0.0, 0.0, 1.0)), 0.0), 24.0);
		vec3 top = fluid * (1.05 + 0.35 * sw0) * lit * glow_k + vec3(1.0, 0.95, 0.85) * spec * 0.4;
		float edge = smoothstep(0.9, 0.995, length(h)); // the meniscus where the top meets the glass
		top += mix(fluid, vec3(1.0, 0.95, 0.85), 0.5) * edge * 1.1;
		c = mix(body, top, 0.7);
	}
	// the waterline seen through the front glass (where the surface meets the front of the ball)
	float wl = smoothstep(0.06, 0.0, abs(zc - zf)) * step(0.0, thick) * wet;
	c += mix(fluid, vec3(1.0), 0.4) * wl * 0.55 * glow_k;
	// the empty glass: its back wall, dark, lit a little toward the bottom by the liquid, its own rim faintly; dry, a stain
	vec3 back = vec3(0.045, 0.035, 0.03) * (0.6 + 0.4 * zf) + vec3(0.08, 0.07, 0.06) * smoothstep(0.75, 0.98, r);
	back += fluid * 0.18 * smoothstep(0.3, -0.9, p.y) * wet * (0.3 + level);
	vec4 sn = textureLod(noise, p * 0.4, 2.0);
	float stain = (1.0 - wet) * smoothstep(-0.5, -0.9, p.y - sn.r * 0.4) * 0.6;
	back = mix(back, vec3(0.32, 0.17, 0.06), stain);
	c = mix(back, c, smoothstep(0.0, 0.03, thick));
	// a card held over the bubble: a pale band up to the level it would bring
	float lvl2 = cap_height(level + preview) + bob;
	float zc2 = (lvl2 - s0) / up.z;
	float pre = step(0.001, preview) * step(-zf, zc2) * (1.0 - smoothstep(0.0, 0.03, thick));
	c = mix(c, mix(col_new, vec3(1.0), 0.45) * (0.7 + 0.2 * sin(TIME * 6.0)), pre * 0.5);
	c = mix(c, vec3(1.0, 0.1, 0.05), low * 0.55 * (0.5 + 0.5 * (1.0 - r)));
	// the front glass: its edge darker then a bright rim, the window highlight, a glint
	c *= 1.0 - 0.35 * smoothstep(0.7, 0.93, r);
	float rim = smoothstep(0.9, 0.985, r);
	c = mix(c, vec3(1.0, 0.93, 0.82), rim * 0.55);
	float win = smoothstep(0.3, 0.1, length((p - vec2(-0.38, 0.46)) * vec2(1.0, 1.8)));
	c = mix(c, vec3(1.0), win * 0.6);
	c += vec3(1.0, 0.97, 0.9) * smoothstep(0.5, 0.0, length((p - vec2(-0.6, 0.15)) * vec2(3.5, 1.0))) * smoothstep(0.75, 0.9, r) * 0.25;
	c += vec3(smoothstep(0.07, 0.0, length(p - vec2(0.42, -0.5)))) * 0.4;
	COLOR = vec4(c, smoothstep(1.0, 0.96, r));
}
