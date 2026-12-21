shader_type spatial;
render_mode unshaded;
// The flight console's paint (one program for every part): the picture Blender bakes for the low-poly model
// (assets/console/console_atlas.png, tools/build_console.py: colour, light from the upper left, contact shadows),
// drawn unlit, so its little world needs no lights. On top: a little light that follows a part as it moves, a shine
// on bare metal, and a lamp's own light (`glow`), set per lamp, key and button by scripts/ui/console_model.gd.

uniform sampler2D atlas : source_color, filter_linear_mipmap;
uniform vec3 tint : source_color = vec3(1.0);
// Bare metal (0 dull .. 1 polished): a highlight, brighter above than below.
uniform float shine = 0.0;
// Light of its own: added over the paint (a lit lamp, a lit key).
uniform vec3 glow : source_color = vec3(0.0);

void fragment() {
	vec3 colour = texture(atlas, UV).rgb * tint;
	vec3 n = normalize(NORMAL);
	vec3 light = normalize(vec3(-0.5, 0.62, 0.6));
	float d = dot(n, light);
	float lit = mix(1.0, 0.75 + 0.45 * clamp(d * 0.5 + 0.5, 0.0, 1.0), 0.5);
	vec3 half_way = normalize(light + vec3(0.0, 0.0, 1.0));
	float spark = pow(max(dot(n, half_way), 0.0), 24.0) * shine;
	ALBEDO = colour * lit + spark * mix(vec3(1.0), colour * 2.5, 0.5) * 0.5 + glow;
}
