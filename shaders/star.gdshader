shader_type spatial;
// Every star's disc (one shared program; colours and speed per star from Data.SYSTEMS). The baked plasma map
// (assets/stars/plasma.png: R small cells, G big flows) is read twice, drifting and bent by itself, so the
// surface churns; the disc is brighter in the middle and dims and reddens toward its edge.

render_mode unshaded, cull_back, shadows_disabled;

uniform sampler2D plasma : filter_linear_mipmap, repeat_enable;
uniform vec3 hot : source_color = vec3(1.0, 0.95, 0.75); // the middle of the disc
uniform vec3 cool : source_color = vec3(0.95, 0.42, 0.1); // the edge and the dark lanes
uniform float bright = 1.2;
uniform float flow = 1.0; // how fast it churns

void fragment() {
	float t = TIME * 0.004 * flow;
	vec2 big = texture(plasma, UV * vec2(2.0, 1.0) + vec2(-t * 0.7, 0.0)).gg;
	vec2 warp = (big - 0.5) * vec2(0.03, 0.02);
	float g1 = texture(plasma, UV + vec2(t, 0.0) + warp).r;
	float g2 = texture(plasma, UV * vec2(3.0, 1.0) + vec2(-t * 1.6, 0.0) - warp * 1.5).r;
	float cells = mix(g1, g2, 0.45);
	float flows = texture(plasma, UV + vec2(t * 0.35, 0.0)).g;
	float mu = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float limb = pow(mu, 0.5);
	float v = cells * 0.55 + flows * 0.45;
	v *= mix(0.55, 1.0, smoothstep(0.18, 0.32, flows)); // dim patches where the big flow is low
	vec3 col = mix(cool, hot, clamp(pow(v, 1.6) * limb * 1.5, 0.0, 1.0));
	ALBEDO = col * bright * mix(0.55, 1.0, limb);
}
