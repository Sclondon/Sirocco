// The speaker over the event box as a hologram (the user, 2026-12-23: "We need character models in instead of just
// simple sillouhettes"). The bust's vertex colours carry how light each surface is (ambient occlusion baked in, R)
// and where it glows (visors, lenses, A); here it is lit in the speaker's colour by a fixed key from the upper left
// and a faint fill, with the goods holograms' look on top: scanlines, a soft flicker, a rising sweep, a bright rim.
// The cut at the foot dissolves into light; `open` raises the figure out of the box's top edge (0 hidden, 1 whole).
// Drawn opaque (so the figure hides its own back, which a blended mesh can't: its faces aren't sorted), with the
// thinning at the foot and the rise dithered away; the see-through is the whole view's, BustView's modulate.
// v2 busts (tools/build_bust_v2.py) carry baked maps instead (use_tex): how light each surface is comes from the colour
// map's brightness times its occlusion map, and its form from the normal map; nothing glows. Same program either way.
shader_type spatial;
render_mode unshaded, cull_back;

uniform vec4 col : source_color = vec4(1.0, 0.3, 0.25, 1.0);
uniform float pale = 0.6;      // how far its rims and highlights go to white (a deep red goes pink: Karst less)
uniform vec4 glow_col : source_color = vec4(0.0); // what glows in a colour of its own (alpha 1): Karst's embers, the keeper's lens
uniform float open = 1.0;
uniform float fade_lo = -0.2;  // model metres: nothing under this (the view's foot, on the box's edge, cuts higher)
uniform float fade_hi = -0.1;  // whole from here up
uniform float top = 0.66;      // the figure's height (for the rise and the sweep)
uniform float arm_lo = -0.2;  // the same for the arms and hands of a rigged speaker (BustView sets these lower than the
uniform float arm_hi = -0.1;  // body's, so a hand comes down over the box's rim while the torso ends at its edge)
uniform bool use_tex = false;
uniform sampler2D col_tex : source_color, filter_linear_mipmap, hint_default_white;
uniform sampler2D nrm_tex : filter_linear_mipmap, hint_default_white;
uniform sampler2D ao_tex : filter_linear_mipmap, hint_default_white;
// busts with generated parts (tools/build_busts.py shade_bake): <name>_shade.png, the concept picture's own light and dark
// projected onto them (0..0.9), times the vertex value, and what glows in the picture (1: an eye line, a visor, a
// furnace's slot); the rest (glass, rings) reads a plain corner, so their vertex colour, glow and glass mark stand
uniform bool use_shade = false;
uniform sampler2D shade_tex : filter_linear_mipmap, hint_default_white;
uniform float shade_gamma = 1.7; // (over 1: the picture's darks deeper)
uniform float shade_gain = 1.4; // (and its pale parts paler: a pale mask against a dark cap)
const float BAYER[16] = float[](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);

varying vec3 lpos;
varying float armv; // 1 on arms and hands (tools/build_ossuren_rig.py carries it in the UV: u + 2 x 8 there)

void vertex() {
	lpos = VERTEX;
	float q = floor(UV.x * 0.5);
	UV.x -= q * 2.0;
	armv = clamp(q / 8.0, 0.0, 1.0);
}

// a little form on a coloured light (a domed lens): brighter toward the upper left
float spec_lit(vec3 n) {
	return pow(clamp(dot(n, normalize(vec3(-0.4, 0.5, 0.75))), 0.0, 1.0), 6.0);
}

float hash(float n) {
	return fract(sin(n) * 43758.5453);
}

void fragment() {
	float v = COLOR.r;
	float glow = COLOR.a;
	vec3 n = NORMAL;
	if (use_shade) {
		float s = texture(shade_tex, UV).r;
		v *= pow(min(s / 0.9, 1.0), shade_gamma) * shade_gain;
		glow = max(glow, smoothstep(0.92, 0.98, s));
	}
	if (use_tex) {
		vec3 alb = texture(col_tex, UV).rgb;
		v = pow(dot(alb, vec3(0.3, 0.59, 0.11)), 0.4545) * texture(ao_tex, UV).r * 1.15;
		glow = 0.0;
		vec3 m = texture(nrm_tex, UV).rgb * 2.0 - 1.0;
		n = normalize(TANGENT * m.x + BINORMAL * m.y + NORMAL * m.z);
	}
	vec3 key = normalize(vec3(-0.55, 0.65, 0.55));
	vec3 fill = normalize(vec3(0.8, -0.1, 0.4));
	float ndl = clamp(dot(n, key), 0.0, 1.0);
	// strong contrast between the lit and the shadowed side, so the form reads at a glance; a bright rim all round
	float lit = 0.05 + 1.5 * pow(ndl, 1.3) + 0.12 * clamp(dot(n, fill), 0.0, 1.0);
	if (use_shade) { // (the picture carries its own light and dark: the form's light only half as strong over it)
		lit = mix(lit, 0.75, 0.5);
	}
	float fres = pow(1.0 - clamp(dot(n, VIEW), 0.0, 1.0), 3.0);
	vec3 hi = mix(col.rgb, vec3(1.0), pale);
	float rim = use_shade ? 0.9 * mix(0.15, 1.0, v) : 0.9; // (picture-shaded: the rim no paler than the surface it edges, so a dark hood stays dark)
	vec3 c = col.rgb * v * lit * 1.45 + hi * fres * rim;
	c = mix(c + hi * glow * 1.8, glow_col.rgb * (1.3 + 0.9 * spec_lit(n)), glow_col.a * smoothstep(0.1, 0.6, glow));
	// glass (vertex colour blue 0 against red: Vael's helms): thin and see-through, so the face inside shows; bright
	// only toward its rim and in its highlights, a faint dither between
	float glass = use_tex ? 0.0 : clamp((COLOR.r - COLOR.b) * 20.0, 0.0, 1.0);  // (grey parts, black ones too: R = B, never glass)
	float spec = pow(clamp(dot(n, normalize(key + VIEW)), 0.0, 1.0), 48.0);
	float pane = clamp(0.06 + fres * 2.2 + spec * 2.5, 0.0, 1.0);
	// clear glass (value under 0.5: the Vael officer's shell, so the helm's panels show through): only its rim and one
	// soft short highlight high on its lit side
	float clear = 1.0 - smoothstep(0.45, 0.6, COLOR.r);
	vec2 g = mat2(vec2(0.86, -0.5), vec2(0.5, 0.86)) * (lpos.xy - vec2(-0.062, 0.575)); // (lying along the shell's slope)
	float shine = exp(-g.x * g.x / 0.00006 - g.y * g.y / 0.0012) * step(0.0, lpos.z);
	pane = mix(pane, clamp(pow(fres, 1.6) * 2.4 + shine * 0.7, 0.0, 1.0), clear);
	spec = mix(spec, shine * 0.5, clear);
	c = mix(c, hi * (0.35 + fres * 1.4 + spec * 2.2), glass);
	float flick = 1.0 - 0.1 * step(0.92, hash(floor(TIME * 12.0)));
	float scan = 0.82 + 0.18 * sin(FRAGCOORD.y * 1.9 - TIME * 10.0);
	float sweep = smoothstep(0.035, 0.0, abs(fract(lpos.y / top * 0.8 - TIME * 0.32) - 0.5));
	c = c * scan * flick + hi * sweep * 0.18;
	// the foot: fades into light, a bright seam where it thins
	float foot = mix(smoothstep(fade_lo, fade_hi, lpos.y), smoothstep(arm_lo, arm_hi, lpos.y), armv);
	c += hi * (1.0 - foot) * foot * 1.6;
	// rising out of the box: shown up to a line that climbs with `open`, bright at that line
	float line = mix(-0.05, top + 0.05, open);
	float shown = smoothstep(line + 0.004, line - 0.004, lpos.y);
	c += hi * smoothstep(0.03, 0.0, abs(lpos.y - line)) * (1.0 - step(0.999, open)) * 1.5;
	ALBEDO = c;
	ivec2 q = ivec2(FRAGCOORD.xy) % 4;
	float th = (BAYER[q.y * 4 + q.x] + 0.5) / 16.0;
	if (foot * shown * mix(1.0, pane, glass) < th) {
		discard;
	}
}
