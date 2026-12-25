// The planet's cloud shell: the baked cloud map drifting, lit like the ground, cut by the same
// build-up as the planet.
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, blend_mix;

uniform sampler2D clouds : filter_linear_mipmap, repeat_enable;
uniform vec4 cloud_col : source_color = vec4(1.0, 0.7, 0.4, 1.0);
uniform float cloud_k = 0.5;
uniform float cover = 0.5; // the share of the sky under cloud (Data.PLANETS look "clouds")
uniform float drift = 0.0;
uniform vec3 light_dir = vec3(-0.55, 0.5, 0.67);
uniform vec3 center = vec3(0.0);
uniform float radius = 1.0;
uniform float form = 1.0;
uniform float unform = 0.0;

varying vec3 lnrm;
varying vec3 wnrm;
varying vec3 wpos;

void vertex() {
	lnrm = normalize(VERTEX);
	wnrm = normalize((MODEL_MATRIX * vec4(VERTEX, 0.0)).xyz);
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float h = (wpos.y - center.y) / radius;
	if (h > mix(-1.08, 1.08, form) || h > mix(1.08, -1.08, unform)) discard;
	float a = atan(lnrm.z, lnrm.x);
	float u = 0.5 - a / 6.2831853 + drift;
	float v = acos(clamp(lnrm.y, -1.0, 1.0)) / 3.1415927;
	// mip level from the screen size of the map, taken from whichever of u, u+0.5 is continuous,
	// a little blurrier than exact so the drifting shapes never shimmer
	float u2 = fract(u + 0.5) - 0.5;
	vec2 dx = vec2(dFdx(u), dFdx(v));
	vec2 dy = vec2(dFdy(u), dFdy(v));
	vec2 dx2 = vec2(dFdx(u2), dx.y);
	vec2 dy2 = vec2(dFdy(u2), dy.y);
	if (abs(dx2.x) + abs(dy2.x) < abs(dx.x) + abs(dy.x)) { dx = dx2; dy = dy2; }
	float d = textureGrad(clouds, vec2(u, v), dx * 1.3, dy * 1.3).r;
	float lit = 0.1 + 0.78 * smoothstep(-0.35, 0.85, dot(wnrm, normalize(light_dir)));
	ALBEDO = cloud_col.rgb * lit;
	ALPHA = smoothstep(1.0 - cover, 1.35 - cover, d) * cloud_k;
}
