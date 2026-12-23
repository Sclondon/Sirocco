// The fold wake's lens, step 2 of 2 (scripts/fx/wake_lens.gd): over the finished 3D picture, under the UI, each pixel
// is read from where the slope picture (wake_lens.gdshader) says, so everything behind the wake bends at once: stars,
// haze, planets, suns, nebulae. The slope is blurred over about a dozen pixels first, so the bends are broad and
// smooth (thick glass, slow water) and neighbouring pixels never jump. Where the shift spreads out the background is
// squeezed into fewer pixels and drawn a little brighter, as along a lens's edge, and only there red and blue part a
// touch. The player's ship and nearby ships are masks: no shift on them and no reads from them, so they stay crisp.
shader_type canvas_item;
render_mode unshaded;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform sampler2D slope_tex : filter_linear;
uniform float range = 0.08;
uniform float blur = 7.0;       // screen pixels between the blur's taps (the slope picture is a quarter size)
uniform float chroma = 0.6;     // how far red and blue part where the picture is squeezed, in pixels per unit squeeze
uniform float squeeze = 0.45;   // brightening where the background is squeezed
uniform int mask_count = 0;
uniform vec4 masks[8];          // x, y: centre (screen share); z, w: half width and height (pixels), an ellipse
uniform int line_count = 0;
uniform vec4 lines[4];          // strips kept unbent (the pulsar's beams): both ends (screen share)
uniform float line_w[4];        // and their half widths (pixels)

float free_at(vec2 uv, vec2 px) {
	float k = 1.0;
	for (int i = 0; i < 4; i++) {
		if (i >= line_count) {
			break;
		}
		vec2 a = lines[i].xy * px;
		vec2 ab = lines[i].zw * px - a;
		vec2 p = uv * px - a;
		float d = length(p - ab * clamp(dot(p, ab) / max(dot(ab, ab), 1.0), 0.0, 1.0));
		k *= smoothstep(line_w[i], line_w[i] + 4.0, d); // (4 px of feather)
	}
	for (int i = 0; i < 8; i++) {
		if (i >= mask_count) {
			break;
		}
		float dn = length((uv - masks[i].xy) * px / max(masks[i].zw, vec2(1.0)));
		k *= smoothstep(1.0, 1.0 + 4.0 / max(min(masks[i].z, masks[i].w), 4.0), dn); // (4 px of feather)
	}
	return k;
}

vec2 shift_at(vec2 uv) {
	vec4 s = texture(slope_tex, uv);
	return (s.rg - 0.5 * s.a) * 2.0 * range;
}

// the shift, blurred: a centre tap and eight round it (a 3x3 tent over ~2 blur steps each way)
vec2 smooth_shift(vec2 uv, vec2 st) {
	vec2 d = shift_at(uv) * 4.0;
	d += (shift_at(uv + vec2(st.x, 0.0)) + shift_at(uv - vec2(st.x, 0.0)) + shift_at(uv + vec2(0.0, st.y))
		+ shift_at(uv - vec2(0.0, st.y))) * 2.0;
	d += shift_at(uv + st) + shift_at(uv - st) + shift_at(uv + vec2(st.x, -st.y)) + shift_at(uv + vec2(-st.x, st.y));
	return d / 16.0;
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 st = SCREEN_PIXEL_SIZE * blur;
	vec2 d = smooth_shift(uv, st);
	vec2 px = 1.0 / SCREEN_PIXEL_SIZE;
	float k = 1.0;
	if (mask_count > 0 || line_count > 0) {
		k = free_at(uv, px) * free_at(uv + d, px);
	}
	d *= k;
	// how much the shift spreads here (its divergence, from the shift two blur steps either way, which the slope
	// picture's own quarter size already smooths): the background is squeezed into these pixels
	vec2 h = st * 2.0;
	float gx = (shift_at(uv + vec2(h.x, 0.0)).x - shift_at(uv - vec2(h.x, 0.0)).x) / (2.0 * h.x);
	float gy = (shift_at(uv + vec2(0.0, h.y)).y - shift_at(uv - vec2(0.0, h.y)).y) / (2.0 * h.y);
	// never fold the picture over itself (a stretch past -0.6: creases with hard edges) or squeeze it past 1.5 (skipped
	// texels sparkle): where the bend is that steep, the whole shift here is turned down to fit
	float fit = min(0.6 / max(-min(gx, gy), 0.6), 1.5 / max(max(gx, gy), 1.5));
	d *= fit;
	float div = (gx + gy) * fit * k;
	float sq = clamp(div, 0.0, 2.0);
	float bright = 1.0 + sq * squeeze;
	vec2 split = normalize(d + vec2(1e-6)) * SCREEN_PIXEL_SIZE * chroma * sq;
	vec3 c;
	c.r = texture(screen_tex, uv + d + split).r;
	c.g = texture(screen_tex, uv + d).g;
	c.b = texture(screen_tex, uv + d - split).b;
	COLOR = vec4(c * bright, 1.0);
}
