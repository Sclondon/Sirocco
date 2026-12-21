shader_type spatial;
// The Wheel gates' portal (scripts/gates.gd): the disc halfway down a tube shows what the portal camera sees at the
// partner gate, read at this pixel's place on the screen, so the far side lines up with the near side. One program
// for every gate. Beyond range (live 0) it is a plain violet glow, brighter toward the middle.
render_mode unshaded, fog_disabled;

uniform sampler2D view : source_color, filter_linear, repeat_disable;
uniform float live = 0.0;
uniform vec3 glow_col : source_color = vec3(0.6, 0.45, 1.0);

void fragment() {
	vec3 far_side = texture(view, SCREEN_UV).rgb;
	vec3 glow = glow_col * (0.15 + 0.6 * (1.0 - UV.x * UV.x));
	ALBEDO = mix(glow, far_side, live);
}
