shader_type spatial;
// The glow of a planet's air past its edge (one shared program; colour and size per planet). A shell a little
// bigger than the planet, drawn from its inside faces (cull_front, on purpose) so the glow sits behind the planet
// and fades out at the shell's edge. How bright a point is comes from how close the view ray passes to the
// planet's centre, so it does not depend on which faces are drawn. Brighter on the side facing the sun.

render_mode unshaded, blend_add, depth_draw_never, cull_front, shadows_disabled;

uniform vec3 atmo_color : source_color = vec3(0.5, 0.7, 1.0);
uniform float strength = 1.0;
uniform float inner = 1.0; // the planet's radius, in the mesh's units
uniform float outer = 1.1; // the shell's radius, in the mesh's units
uniform vec3 sun_pos; // the star, in world space

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	vec3 ctr = MODEL_MATRIX[3].xyz;
	float sc = length(MODEL_MATRIX[0].xyz);
	vec3 d = normalize(wpos - cam);
	float t = max(dot(ctr - cam, d), 0.0);
	vec3 p = cam + d * t;
	float b = length(p - ctr) / sc;
	float h = clamp((b - inner) / (outer - inner), 0.0, 1.0);
	float a = pow(1.0 - h, 2.6);
	vec3 n = (p - ctr) / max(b * sc, 0.0001);
	float day = mix(0.3, 1.0, smoothstep(-0.45, 0.5, dot(n, normalize(sun_pos - ctr)))); // a faint ring on the dark side too
	ALBEDO = atmo_color * strength * a * day;
}
