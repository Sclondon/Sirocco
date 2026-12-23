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
	float h = 1.0 - 2.0 * clamp(level, 0.0, 1.0); // +1 at the bottom (empty) .. -1 at the top (full)
	vec2 dirn = vec2(sin(tilt), cos(tilt));
	float wave = 0.04 * sin(dot(p, vec2(dirn.y, -dirn.x)) * 6.0 + TIME * 3.0) * (0.3 + abs(bob) * 6.0 + swirl);
	float d = dot(p, dirn) - (h + bob) - wave; // > 0: under the surface
	float wet = smoothstep(-0.02, 0.02, d) * step(0.003, level);
	// the fluid: marbled bands of the four spices, carried round in a fold
	float a = swirl * (TIME * 1.5 + 2.5 * (1.0 - r));
	mat2 rot = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
	vec2 q = rot * p * 0.32 + vec2(TIME * 0.011, -TIME * 0.017);
	vec4 n1 = texture(noise, q + vec2(0.13, 0.41));
	vec4 n2 = texture(noise, q * 1.9 - vec2(n1.g, n1.r) * 0.25 + vec2(TIME * 0.02, 0.0));
	vec4 s = mix_share + 1e-3;
	vec4 w = pow(s * (0.45 + vec4(n1.r, n1.g, n2.r, n2.g) * 1.1), vec4(6.0));
	w /= max(dot(w, vec4(1.0)), 1e-5);
	vec3 fluid = col_ochre * w.x + col_amaranth * w.y + col_cerule * w.z + col_solferine * w.w;
	// Solferine's burning edge: its dark bands rim-lit red
	fluid += vec3(1.0, 0.15, 0.04) * w.w * smoothstep(0.55, 0.8, n2.b) * 0.8;
	fluid = mix(fluid, col_new, new_k * (0.6 + 0.4 * n1.b));
	float grain = smoothstep(0.7, 0.95, n2.a) * 0.5;
	vec3 lit = fluid * (0.55 + 0.75 * z) * glow_k + fluid * grain;
	float meniscus = (1.0 - smoothstep(0.0, 0.06, abs(d))) * step(0.003, level);
	// the glass: dark inside, a thin bright rim, a sky glint upper left, a stain when empty
	vec3 glass = vec3(0.05, 0.035, 0.03) * (0.6 + 0.4 * z);
	float stain = (1.0 - step(0.003, level)) * smoothstep(0.5, 0.9, p.y + n1.r * 0.4) * 0.6;
	glass = mix(glass, vec3(0.32, 0.17, 0.06), stain);
	vec3 c = mix(glass, lit, wet) + fluid * meniscus * 0.9 * glow_k;
	float h2 = 1.0 - 2.0 * clamp(level + preview, 0.0, 1.0);
	float band = smoothstep(-0.02, 0.02, dot(p, dirn) - (h2 + bob) - wave) * (1.0 - wet) * step(0.001, preview);
	c = mix(c, mix(col_new, vec3(1.0), 0.45) * (0.7 + 0.2 * sin(TIME * 6.0)), band * 0.6);
	c = mix(c, vec3(1.0, 0.1, 0.05), low * 0.55 * (0.5 + 0.5 * (1.0 - r)));
	float rim = smoothstep(0.86, 0.97, r);
	c = mix(c, vec3(0.9, 0.8, 0.65), rim * 0.55);
	float glint = smoothstep(0.24, 0.05, length(p - vec2(-0.38, -0.42))) * 0.8;
	c += vec3(glint);
	COLOR = vec4(c, smoothstep(1.0, 0.95, r));
}
