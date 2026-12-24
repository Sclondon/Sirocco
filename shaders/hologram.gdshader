// The market's goods holograms (the user, 2026-12-21: "little 3d models that are colored holograms", then "the
// holograms should be full color"). One program for every good and its projector: the model keeps its own painted
// colours (the shared goods palette texture); the live part is the hologram on top: a little see-through,
// scanlines, a soft flicker, a rising sweep and an edge glow in the local skin's colour. mode 1 draws the
// projector's base disc, mode 2 its faint beam, both in the skin's glow colour.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_always, cull_back;

uniform sampler2D albedo : source_color, filter_linear_mipmap; // painted goods textures (v2): smooth, mipmapped
uniform vec4 glow_col : source_color = vec4(0.5, 0.9, 1.0, 1.0);
uniform float bright = 1.0;   // raised while the good is picked
uniform float alpha = 0.95;  // nearly solid: see-through over a dark card read as grey-brown
uniform float mode = 0.0;     // 0 model, 1 base disc, 2 beam
uniform float seed = 0.0;     // so the goods don't flicker together
// an optional rim light round the parts a good marks in its vertex colour (Labor's worker, a silhouette): rim_k 0 is off
uniform float rim_k = 0.0;
uniform vec4 rim_col : source_color = vec4(1.0, 0.72, 0.38, 1.0);
uniform vec3 rim_dir = vec3(0.0);  // model space: the rim is strongest on faces turned this way (0: even all round)
uniform float glow_mix = 0.0; // colours pushed toward the glow colour, shading kept (the yard's ships: light, not paint)
uniform float lit_k = 0.35; // how much the key light lifts the lit side
uniform float scan_k = 0.07; // scanline depth (the shipyard's ships: deeper, so they read as light)

varying vec3 lpos;
varying vec3 lnrm;
varying float rmask;

void vertex() {
	lpos = VERTEX;
	lnrm = NORMAL;
	rmask = COLOR.r;
}

float hash(float n) {
	return fract(sin(n) * 43758.5453);
}

void fragment() {
	float flick = 1.0 - 0.12 * step(0.9, hash(floor(TIME * 11.0) + seed * 17.0));
	if (mode > 1.5) {
		// beam: brightest at the disc, fading up; softer toward the silhouette
		float up = clamp(1.0 - UV.y, 0.0, 1.0);
		float side = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		ALBEDO = glow_col.rgb * bright;
		ALPHA = (1.0 - up) * 0.22 * side * flick * glow_col.a;
	} else if (mode > 0.5) {
		vec2 d = UV * 2.0 - 1.0;
		float r = length(d);
		float ring = smoothstep(0.1, 0.0, abs(r - 0.78)) + smoothstep(1.0, 0.1, r) * 0.45;
		ring *= 0.8 + 0.2 * sin(r * 30.0 - TIME * 4.0);
		ALBEDO = glow_col.rgb * (1.2 * bright);
		ALPHA = clamp(ring, 0.0, 1.0) * flick * glow_col.a;
	} else {
		// full colour (the user: "the holograms should be full color"): the baked texture already carries its shading,
		// so the key light only lifts the lit side, and the skin's glow is a thin rim and a faint sweep, not a tint
		vec3 c = texture(albedo, UV).rgb;
		float ndl = clamp(dot(NORMAL, normalize(vec3(0.45, 0.75, 0.5))), 0.0, 1.0);
		c *= 1.05 + lit_k * ndl;
		float grey = dot(c, vec3(0.299, 0.587, 0.114));
		c = mix(vec3(grey), c, 1.15);
		c = mix(c, glow_col.rgb * (0.25 + 1.3 * grey), glow_mix); // a touch more saturation, so colours hold on the dark cards
		float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
		float scan = 1.0 - scan_k + scan_k * sin(FRAGCOORD.y * 1.7 - TIME * 9.0);
		float sweep = smoothstep(0.95, 1.0, fract(lpos.y * 0.9 - TIME * 0.45 + seed));
		c = c * scan * flick * bright + glow_col.rgb * (fres * 0.3 + sweep * 0.12);
		if (rim_k > 0.0) {
			float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0); // a thin line, the body left dark
			float side = length(rim_dir) > 0.0 ? 0.35 + 0.65 * clamp(dot(normalize(lnrm), normalize(rim_dir)) * 0.5 + 0.5, 0.0, 1.0) : 1.0;
			c += rim_col.rgb * (rim_k * edge * side * rmask * flick * bright);
		}
		ALBEDO = c;
		ALPHA = alpha * (0.94 + 0.06 * scan) + fres * 0.05;
	}
}
