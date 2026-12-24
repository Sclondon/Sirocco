// The wake's lens, step 2 of 2 (scripts/fx/wake_lens.gd): over the finished 3D picture, under the UI, each pixel is
// read from where the slope picture (wake_lens.gdshader) says, so everything behind the wake bends at once: stars,
// haze, planets, suns, nebulae. Where the picture is squeezed it is a little brighter and where it is spread a little
// darker, as light through water, with a breath of neutral light for black space: no colour of its own (the user,
// 2026-12-23: "the wake just looks red and blue rather than refractive"). The player's ship and nearby ships are
// masks: no shift on them and no reads from them, so they stay crisp. Drawn only over the wake's box on the screen.
shader_type canvas_item;
render_mode unshaded;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform sampler2D slope_tex : filter_linear;
uniform float range = 0.1;
uniform vec2 ui_size = vec2(782.0, 1280.0); // the screen in UI units: masks and blur are in these, the same on every screen
uniform float blur = 3.0;       // between the four taps that smooth the slope picture (a third size: one texel)
uniform float light = 0.33;     // how much brighter squeezed (gathering faster than the squeeze, as a caustic does)
uniform float dark = 0.42;      // and how much darker spread
uniform float glow = 0.15;     // and the light it gives over black space where squeezed
uniform vec3 pale = vec3(0.86, 0.92, 1.0); // of a neutral pale
uniform int mask_count = 0;
uniform vec4 masks[8];          // x, y: centre (screen share); z, w: half width and height (pixels), an ellipse
uniform int line_count = 0;
uniform vec4 lines[4];          // strips kept unbent (the pulsar's beams): both ends (screen share)
uniform float line_w[4];        // and their half widths (pixels)

// (soft: pixels over which a mask lets go)
float free_at(vec2 uv, vec2 px, float soft) {
	float k = 1.0;
	for (int i = 0; i < 4; i++) {
		if (i >= line_count) {
			break;
		}
		vec2 a = lines[i].xy * px;
		vec2 ab = lines[i].zw * px - a;
		vec2 p = uv * px - a;
		float d = length(p - ab * clamp(dot(p, ab) / max(dot(ab, ab), 1.0), 0.0, 1.0));
		k *= smoothstep(line_w[i], line_w[i] + soft, d);
	}
	for (int i = 0; i < 8; i++) {
		if (i >= mask_count) {
			break;
		}
		float dn = length((uv - masks[i].xy) * px / max(masks[i].zw, vec2(1.0)));
		k *= smoothstep(1.0, 1.0 + soft / max(min(masks[i].z, masks[i].w), 4.0), dn);
	}
	return k;
}

void fragment() {
	vec2 uv = SCREEN_UV;
	// a box of four taps on top of the filtering: smooth bends, no steps from the small picture's texels or its 8 bits
	vec2 h = 0.5 * blur / ui_size;
	vec4 s = 0.25 * (texture(slope_tex, uv + h) + texture(slope_tex, uv - h)
		+ texture(slope_tex, uv + vec2(h.x, -h.y)) + texture(slope_tex, uv + vec2(-h.x, h.y)));
	if (s.a < 0.004) {
		discard; // (no wake here)
	}
	vec2 d = (s.rg - 0.5 * s.a) * 2.0 * range;
	float press = (s.b - 0.5 * s.a) * 4.0;
	if (mask_count > 0 || line_count > 0) {
		d *= free_at(uv, ui_size, 10.0) * free_at(uv + d, ui_size, 10.0);
		press *= free_at(uv, ui_size, 20.0); // (the light lets go over a wider edge, or the masks' outlines show)
	}
	vec3 c = texture(screen_tex, uv + d).rgb;
	float up = max(press, 0.0);
	float lit = up * up; // (light gathers: faint on the slopes, bright where the squeeze is tightest)
	COLOR = vec4(c * max(1.0 + lit * light + min(press, 0.0) * dark, 0.0) + pale * lit * glow, 1.0);
}
