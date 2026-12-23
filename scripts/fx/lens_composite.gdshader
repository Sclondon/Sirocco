// The fold wake's lens, step 2 of 2 (scripts/fx/wake_lens.gd): over the finished 3D picture, under the UI, each pixel
// is read from where the slope picture (wake_lens.gdshader) says, so everything behind the wake bends at once: stars,
// haze, planets, suns, nebulae. Where the shift spreads out, the background is squeezed into fewer pixels and drawn
// brighter, as along the edge of a lens; red and blue are read a little further and nearer than green, a thin split of
// warm and blue where the bending changes. The player's ship and nearby ships are masks: no shift on them and no
// reads from them, so they stay crisp and are never smeared out.
shader_type canvas_item;
render_mode unshaded;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform sampler2D slope_tex : filter_linear;
uniform float range = 0.08;
uniform float chroma = 0.08;    // how much further red and nearer blue are read, as a share of the shift
uniform float squeeze = 0.35;   // brightening where the background is squeezed
uniform int mask_count = 0;
uniform vec4 masks[8];          // x, y: centre (screen share); z: radius (pixels)

float free_at(vec2 uv, vec2 px) {
	float k = 1.0;
	for (int i = 0; i < 8; i++) {
		if (i >= mask_count) {
			break;
		}
		float r = masks[i].z;
		float dist = length((uv - masks[i].xy) * px);
		k *= smoothstep(r, r * 1.6 + 6.0, dist);
	}
	return k;
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec4 s = texture(slope_tex, uv);
	vec2 d = (s.rg - 0.5 * s.a) * 2.0 * range;
	vec2 px = 1.0 / SCREEN_PIXEL_SIZE;
	if (mask_count > 0) {
		d *= free_at(uv, px) * free_at(uv + d, px);
	}
	// how much the shift spreads here (its divergence): the background is squeezed into these pixels
	float div = dFdx(d.x) / max(SCREEN_PIXEL_SIZE.x, 1e-6) + dFdy(d.y) / max(SCREEN_PIXEL_SIZE.y, 1e-6);
	float bright = clamp(1.0 + max(div, 0.0) * squeeze, 1.0, 1.8);
	vec3 c;
	c.r = texture(screen_tex, uv + d * (1.0 + chroma)).r;
	c.g = texture(screen_tex, uv + d).g;
	c.b = texture(screen_tex, uv + d * (1.0 - chroma)).b;
	COLOR = vec4(c * bright, 1.0);
}
