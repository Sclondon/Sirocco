// The fold drive's wake (scripts/fold_drive.gd): the one animated shader for the effect, shared by its three
// meshes (the tunnel round the ship, the ribbons spiralling behind it, the streaks of light rushing past).
// Colour is in the baked textures (tools/bake_fx.gd); this only moves, twists and fades them.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float strength = 0.0;   // 0 gone, 1 full
uniform float flow = 1.0;       // texture runs along the length, lengths a second
uniform float spin = 0.0;       // texture turns round, turns a second
uniform float twist = 0.0;      // turns of texture over the length
uniform float wobble = 0.0;     // sideways ripple of the texture
uniform float breathe = 0.0;    // the tunnel's walls swell and pinch
uniform float streak_run = 0.0; // > 0: the mesh is streaks that run back along z over this distance and wrap
uniform float streak_speed = 0.0;
uniform float stretch = 1.0;    // streak length
uniform vec2 tile = vec2(1.0);  // texture repeats round and along

varying float v_fade;

void vertex() {
	v_fade = 1.0;
	if (streak_run > 0.0) {
		// UV2.x: this streak's place along the run (0..1); VERTEX.z: its own length about its middle
		float z = mod(UV2.x * streak_run + TIME * streak_speed, streak_run) - streak_run * 0.5;
		VERTEX.z = VERTEX.z * stretch + z;
		float e = abs(z) / (streak_run * 0.5);
		v_fade = 1.0 - e * e * e * e;
	} else {
		float s = 1.0 + breathe * sin(UV.y * 18.0 - TIME * 5.0 + UV.x * 12.566);
		VERTEX.xy *= s;
	}
}

void fragment() {
	vec2 uv = UV * tile;
	float ends = 1.0;
	if (streak_run <= 0.0) {
		uv.x += twist * UV.y * tile.x + TIME * spin + wobble * sin(UV.y * 14.0 + TIME * 3.0);
		uv.y += TIME * flow;
		ends = smoothstep(0.0, 0.18, UV.y) * (1.0 - smoothstep(0.55, 1.0, UV.y));
	}
	ALBEDO = texture(tex, uv).rgb * strength * ends * v_fade;
}
