// The fold wake's lens, step 1 of 2 (scripts/fx/wake_lens.gd): the wake ribbon drawn into a small off-screen picture
// from the play camera's place, each pixel holding which way and how far (in screen units) the finished picture
// should be shifted there. Step 2 (lens_composite.gdshader) shifts it. The bow wave is wake_field.gdshaderinc, the
// same field the ribbon's dust uses.
// Encoding: red and green are 0.5 + shift / range / 2 (range: the largest shift, a share of the screen), alpha 1;
// the picture is cleared to 0 alpha, and the pass reads rg - 0.5 a, so filtering at the ribbon's outline blends to no
// shift. `linear_out` undoes the renderer's linear-to-sRGB write if it applies one (set by WakeLens after a read-back).
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, fog_disabled, shadows_disabled;

#include "res://scripts/fx/wake_field.gdshaderinc"

uniform float ribbon_base = 8.0;
uniform float ribbon_spread = 180.0;
uniform float ribbon_wide = 230.0;
uniform float ribbon_strength = 1.0;
uniform float lens = 110.0;     // world units the picture is shifted at slope 1, full strength
uniform float drag = 8.0;       // and slid back along the ridges
uniform float range = 0.08;     // the largest shift stored, a share of the screen
uniform bool linear_out = false;

varying vec3 v_world;
varying vec2 v_shape; // UV2: the ribbon's size as a share of the fold's (the small wake, Galaxy._shape) and the share of its light bent here

vec3 to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_shape = vec2(max(UV2.x, 0.05), UV2.y);
}

void fragment() {
	vec2 side;
	vec2 along;
	float slope;
	float ridge;
	float amp;
	float hw;
	float ax;
	float crest;
	float rw;
	wake_wave(UV, COLOR, ribbon_base * v_shape.x, ribbon_spread * v_shape.x, ribbon_wide * v_shape.x, ribbon_strength, TIME * 1.2566, side, along, slope,
		ridge, amp, hw, ax, crest, rw);
	// a pixel shows what lies where the wave pushed it from: against the slope, and from ahead along the ridges
	vec2 sh = -(side * slope * lens + along * ridge * drag) * amp * v_shape.y; // (only the fold's part bends: the small wake does not)
	sh *= max(v_shape.x, 1.0); // a wave wider than a fold's (a highliner's) bends more, so its broad slope reads
	mat4 vp = PROJECTION_MATRIX * VIEW_MATRIX;
	vec4 a = vp * vec4(v_world, 1.0);
	vec4 b = vp * vec4(v_world + vec3(sh.x, 0.0, sh.y), 1.0);
	vec2 d = (b.xy / b.w - a.xy / a.w) * vec2(0.5, -0.5); // screen units, y down
	d = clamp(d / range, -1.0, 1.0) * 0.5;
	vec3 c = vec3(0.5 + d, 0.0);
	ALBEDO = linear_out ? to_linear(c) : c;
}
