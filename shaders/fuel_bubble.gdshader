shader_type canvas_item;
// The fuel bubble on the flight console (the user, 2026-12-23: "The fuel gauge should be a little bubble filled with
// your spice melange fluid, and you should have to consume spice cards to fill it up"). One quad, drawn by
// scripts/ui/fuel_bubble.gd over the desk's bronze claw. A glass sphere seen face on: the fluid below a surface line
// that leans (`tilt`) and bobs (`bob`), swirls in a fold (`swirl`), marbled from the four spices by their shares in
// the tank (`mix`: Ochre, Amaranth, Cerule, Solferine) rather than averaged. The look of shaders/marble.gdshader,
// cheaper: two reads of its noise. Under a fifth a red pulse; empty, dry glass with a stain.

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

void fragment() {
	vec2 p = UV * 2.0 - 1.0; // -1..1, +y down
	p.x += shake * sin(TIME * 90.0) * 0.06;
	float r = length(p);
	if (r > 1.0) {
		discard;
	}
	float z = sqrt(max(0.0, 1.0 - r * r)); // the sphere's depth: rims thin, the middle thick
	// the surface: a line across at height h, leaning by tilt, with a small wave running along it
	// the level as drawn: a full tank keeps a little air at the top, so the surface (and its slosh) always shows
	float lv = clamp(level, 0.0, 1.0) * 0.84;
	float h = 1.0 - 2.0 * lv; // +1 at the bottom (empty) .. up toward the top (full)
	vec2 dirn = vec2(sin(tilt), cos(tilt));
	float along = dot(p, vec2(dirn.y, -dirn.x));
	float wave = (0.035 + abs(bob) * 0.6 + swirl * 0.05) * sin(along * 5.0 + TIME * 3.14159)
		+ 0.015 * sin(along * 11.0 - TIME * 6.28318);
	float d = dot(p, dirn) - (h + bob) - wave; // > 0: under the surface
	float wet = smoothstep(-0.02, 0.02, d) * step(0.003, level);
	// the fluid: slowly turning marbled bands of the four spices (always moving; a fold spins them hard)
	float a = TIME * 0.20944 * (1.0 + 6.0 * swirl) + (1.2 + 3.0 * swirl) * (1.0 - r);
	mat2 rot = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
	vec2 q = rot * p * 0.38 + vec2(0.0, TIME * 0.0167);
	vec4 n1 = texture(noise, q + vec2(0.13, 0.41));
	vec4 n2 = texture(noise, q * 2.3 - vec2(n1.g, n1.r) * 0.45 + vec2(TIME * 0.0333, 0.0));
	vec4 s = mix_share + 1e-3;
	vec4 w = pow(s * (0.45 + vec4(n1.r, n1.g, n2.r, n2.g) * 1.1), vec4(6.0));
	w /= max(dot(w, vec4(1.0)), 1e-5);
	vec3 fluid = col_ochre * w.x + col_amaranth * w.y + col_cerule * w.z + col_solferine * w.w;
	// darker and lighter bands folded through it
	float band = sin((n1.r + n2.g * 0.6) * 18.0 + a * 2.0);
	fluid *= 0.72 + 0.42 * band;
	// Solferine's burning edge: its dark bands rim-lit red
	fluid += vec3(1.0, 0.15, 0.04) * w.w * smoothstep(0.55, 0.8, n2.b) * 0.8;
	fluid = mix(fluid, col_new, new_k * (0.6 + 0.4 * n1.b));
	// a few sparks carried in it
	float spark = smoothstep(0.9, 0.985, n2.a) * (0.6 + 0.4 * sin(TIME * 12.566 + n1.b * 40.0));
	float grain = smoothstep(0.75, 0.95, n2.a) * 0.3;
	vec3 lit = fluid * (0.5 + 0.8 * z) * glow_k + fluid * grain + vec3(1.0, 0.92, 0.75) * spark * 0.9;
	// deeper toward the bottom, lit just under the surface
	lit *= 0.75 + 0.45 * smoothstep(0.35, 0.0, d);
	float meniscus = (1.0 - smoothstep(0.0, 0.05, abs(d))) * step(0.003, level);
	// the glass: dark inside, a thin bright rim, a sky glint upper left, a stain when empty
	vec3 glass = vec3(0.05, 0.035, 0.03) * (0.6 + 0.4 * z);
	float stain = (1.0 - step(0.003, level)) * smoothstep(0.5, 0.9, p.y + n1.r * 0.4) * 0.6;
	glass = mix(glass, vec3(0.32, 0.17, 0.06), stain);
	vec3 c = mix(glass, lit, wet) + fluid * meniscus * 0.9 * glow_k;
	float h2 = 1.0 - 2.0 * clamp(level + preview, 0.0, 1.0) * 0.84;
	float pre = smoothstep(-0.02, 0.02, dot(p, dirn) - (h2 + bob) - wave) * (1.0 - wet) * step(0.001, preview);
	c = mix(c, mix(col_new, vec3(1.0), 0.45) * (0.7 + 0.2 * sin(TIME * 6.0)), pre * 0.6);
	c = mix(c, vec3(1.0, 0.1, 0.05), low * 0.55 * (0.5 + 0.5 * (1.0 - r)));
	// the glass: a bright rim, the fluid's own light caught round the lower edge, a window highlight and a small glint
	float rim = smoothstep(0.84, 0.97, r);
	c = mix(c, vec3(1.0, 0.92, 0.8), rim * 0.65);
	c += fluid * smoothstep(0.7, 0.95, r) * smoothstep(-0.2, 0.6, p.y) * wet * 0.6;
	float win = smoothstep(0.32, 0.12, length((p - vec2(-0.36, -0.44)) * vec2(1.0, 1.7)));
	c = mix(c, vec3(1.0), win * 0.75);
	c += vec3(smoothstep(0.09, 0.0, length(p - vec2(0.4, 0.5)))) * 0.5;
	COLOR = vec4(c, smoothstep(1.0, 0.95, r));
}
