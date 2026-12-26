// A small globe for the list of entries, drawn from the same surface map as the planet.
shader_type canvas_item;

uniform sampler2D surface : source_color, filter_linear_mipmap, repeat_enable;
uniform float turn = 0.0;
uniform float scanned = 1.0;
uniform vec4 dark : source_color = vec4(0.16, 0.12, 0.08, 1.0);

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r > 1.0) discard;
	vec3 n = vec3(p.x, -p.y, sqrt(1.0 - r * r));
	float lit = 0.2 + 0.9 * smoothstep(-0.3, 0.9, dot(n, normalize(vec3(-0.55, 0.5, 0.67))));
	float lon = atan(n.z, n.x);
	vec2 uv = vec2(0.5 - lon / 6.2831853 + turn, acos(n.y) / 3.1415927);
	vec3 c = mix(dark.rgb, textureLod(surface, uv, 1.0).rgb, scanned) * lit;
	float aa = smoothstep(1.0, 0.94, r);
	COLOR = vec4(c, aa);
}
