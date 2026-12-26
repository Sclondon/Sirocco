// A thin glowing shell of air round the planet, brightest on the lit side, fading out past the
// edge. Added on; cut by the same build-up as the planet.
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, blend_premul_alpha;

uniform vec4 air_col : source_color = vec4(1.0, 0.62, 0.3, 1.0);
uniform float strength = 0.9;
uniform vec3 light_dir = vec3(-0.55, 0.5, 0.67);
uniform vec3 center = vec3(0.0);
uniform float radius = 1.0;
uniform float form = 1.0;
uniform float unform = 0.0;

varying vec3 wnrm;
varying vec3 wpos;

void vertex() {
	wnrm = normalize((MODEL_MATRIX * vec4(VERTEX, 0.0)).xyz);
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float h = (wpos.y - center.y) / radius;
	if (h > mix(-1.1, 1.1, form) || h > mix(1.1, -1.1, unform)) discard;
	// x: 0 at the shell's own edge, ~0.36 where the planet's limb is; fades out to nothing at the edge
	float x = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = 0.55 * pow(smoothstep(0.0, 0.4, x), 2.0) * smoothstep(0.85, 0.3, x);
	float lit = 0.25 + 0.75 * smoothstep(-0.4, 0.8, dot(wnrm, normalize(light_dir)));
	ALBEDO = air_col.rgb * rim * lit * strength;
	ALPHA = 0.0; // (premultiplied: pure added light, so the clear view keeps no dark ring)
}
