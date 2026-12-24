// The wake's lens, step 1 of 2 (scripts/fx/wake_lens.gd): the wake ribbon drawn into a small off-screen picture from
// the play camera's place, each pixel holding which way and how far (in screen units) the finished picture should be
// shifted there, and how much it is squeezed there. Step 2 (lens_composite.gdshader) shifts it.
// Encoding: red and green are 0.5 + shift / range / 2 (range: the largest shift, a share of the screen), blue is
// 0.5 + light / 4, laid over what other wakes left there by its cover (alpha). The picture is cleared to 0 alpha and the
// pass reads rgb - 0.5 a, so filtering at the ribbon's outline blends to no shift.
// The renderer writes it as it is, no sRGB, on the desktop and in WebGL (checked 2026-12-23: outside its bends 128).
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, fog_disabled, shadows_disabled;

#include "res://scripts/fx/wake_field.gdshaderinc"

uniform float ribbon_base = 4.0;
uniform float ribbon_spread = 180.0;
uniform float ribbon_wide = 230.0;
uniform float power = 0.95;     // how hard it bends (past about 0.8 the spread sides show a star twice, as a real lens does)
uniform float caustic = 1.0;    // the light: how much from the squeeze
uniform float relief = 0.25;    // and how much from the surface facing it
uniform float range = 0.1;      // the largest shift stored, a share of the screen

varying vec3 v_world;
varying vec2 v_shape; // UV2: the ribbon's size as a share of the fold's (Galaxy._shape) and how much harder it bends (Galaxy._bend_share)

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_shape = vec2(max(UV2.x, 0.05), UV2.y);
}

void fragment() {
	vec2 bend;
	float press;
	vec2 tilt;
	float amp;
	float cover;
	wake_wave(UV, COLOR, v_shape.x, ribbon_base, ribbon_spread, ribbon_wide, TIME * 1.2566, bend, press, tilt, amp, cover);
	amp = min(amp * v_shape.y * power, 1.05);
	vec2 sh = bend * amp;
	mat4 vp = PROJECTION_MATRIX * VIEW_MATRIX;
	vec4 a = vp * vec4(v_world, 1.0);
	vec4 b = vp * vec4(v_world + vec3(sh.x, 0.0, sh.y), 1.0);
	vec2 d = (b.xy / b.w - a.xy / a.w) * vec2(0.5, -0.5) / range; // screen units, y down
	d /= sqrt(1.0 + dot(d, d)); // (eased into the range, no corner)
	// the light: gathered where the picture is squeezed, and on the sides that face up and to the left on the screen, so
	// the clear surface reads as one with height
	vec2 lamp = normalize(INV_VIEW_MATRIX[1].xz * 0.8 - INV_VIEW_MATRIX[0].xz);
	float tone = (press * caustic + dot(tilt, lamp) * relief) * amp;
	vec3 c = vec3(0.5 + d * 0.5, clamp(0.5 + tone * 0.25, 0.0, 1.0));
	ALBEDO = c;
	ALPHA = cover;
}
