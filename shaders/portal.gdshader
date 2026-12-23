shader_type spatial;
// The Wheel gates' portal (scripts/gates.gd): the disc halfway down a tube shows what the portal camera sees at the
// partner gate, read at this pixel's place on the screen, so the far side lines up with the near side. One program
// for every gate. Beyond range (live 0) it is a plain violet glow, brighter toward the middle.
// Shut (a toll not paid, Gates' tolls): a dim red field across it, eased in by `shut`, solid as the walls are; slow
// rings run in from the rim (6 s a ring: a whole number an hour, so Godot's hourly TIME wrap is clean).
render_mode unshaded, fog_disabled;

uniform sampler2D view : source_color, filter_linear, repeat_disable;
uniform float live = 0.0;
uniform float shut = 0.0;
uniform vec3 glow_col : source_color = vec3(0.6, 0.45, 1.0);

void fragment() {
	vec3 far_side = texture(view, SCREEN_UV).rgb;
	vec3 glow = glow_col * (0.15 + 0.6 * (1.0 - UV.x * UV.x));
	vec3 open = mix(glow, far_side, live);
	float r = clamp(UV.x, 0.0, 1.0);
	float rings = 0.5 + 0.5 * sin(r * 3.0 * 6.2831853 + TIME * (6.2831853 / 6.0));
	vec3 field = vec3(0.32, 0.035, 0.03) * (0.75 + 0.25 * rings) + vec3(0.55, 0.08, 0.05) * smoothstep(0.75, 1.0, r);
	ALBEDO = mix(open, field, clamp(shut, 0.0, 1.0));
}
