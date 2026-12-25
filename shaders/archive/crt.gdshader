// The terminal's text and line work as if lit on a screen: phosphor glow round the strokes,
// scanlines inside them, red and blue fringing, a slow rolling band, a faint flicker, and short
// glitch bursts that tear the picture into sideways-shifted slices. Added onto the glass.
// Every moving part repeats within `period`, so the entry's loop stays exact.
shader_type canvas_item;
render_mode blend_add;

uniform float t = 0.0;
uniform float period = 15.0;
uniform float glitch = 0.0;
uniform float gseed = 0.0;
uniform vec2 gy = vec2(0.0, 1.0);    // torn band, as fractions of the page height
uniform float fringe_px = 3.0;
uniform float scan_px = 7.0;
uniform float scan_k = 0.6;
uniform float glow = 1.1;
uniform float roll = 0.2;
uniform float flicker = 1.0;
uniform float tear = 0.07;
uniform float unit = 1.0; // screen pixels to a design unit (the page is 1080 wide)
uniform vec4 read = vec4(0.0); // the part being read (left, top, right, bottom; shares of the page): calm there

float h1(float x) { return fract(sin(x * 127.1) * 43758.5453); }

vec3 emit(sampler2D tex, vec2 uv) {
	vec4 c = texture(tex, uv);
	return c.rgb * c.a;
}

void fragment() {
	vec2 uv = UV;
	vec2 px = TEXTURE_PIXEL_SIZE;
	float g = glitch;
	if (g > 0.0 && uv.y > gy.x && uv.y < gy.y) {
		float sl = floor(uv.y * 72.0);
		if (h1(sl + gseed * 13.0) > 0.5) {
			uv.x += (h1(sl * 1.7 + gseed) - 0.5) * tear * g;
		}
		uv.y += (h1(floor(uv.y * 11.0) + gseed * 3.1) - 0.5) * 0.004 * g;
	} else {
		g = 0.0;
	}
	float calm = step(read.x, uv.x) * step(read.y, uv.y) * step(uv.x, read.z) * step(uv.y, read.w);
	float fr = fringe_px * unit * (1.0 - 0.75 * calm) * (1.0 + 2.5 * g);
	vec3 c = emit(TEXTURE, uv);
	vec3 col = vec3(emit(TEXTURE, uv + vec2(fr, 0.0) * px).r, c.g, emit(TEXTURE, uv - vec2(fr, 0.0) * px).b);
	col = max(col, c * 0.35);

	// phosphor glow: two rings of taps
	vec3 gl = vec3(0.0);
	for (int k = 0; k < 8; k++) {
		float a = float(k) * 0.785398;
		vec2 d = vec2(cos(a), sin(a));
		gl += emit(TEXTURE, uv + d * (k % 2 == 0 ? 4.0 : 9.0) * unit * px); // (one tap a direction, near and far by turns: phones)
	}
	gl /= 8.0;

	// scanlines inside the strokes (wide enough to survive a phone screen and compression)
	float s = 0.5 + 0.5 * cos(FRAGCOORD.y * 6.2831853 / scan_px);
	col *= 1.0 - scan_k * (1.0 - 0.55 * calm) * s;

	// a slow bright band rolling down twice a period, and a faint flicker
	float d = fract(uv.y - t / (period * 0.5)) - 0.5;
	float band = exp(-d * d / 0.0025);
	float fl = 1.0 + flicker * (0.02 * sin(6.2831853 * t * 100.0 / period) + 0.012 * sin(6.2831853 * t * 37.0 / period));
	vec3 outc = (col * (1.0 + roll * band) + gl * glow * (1.0 - 0.4 * calm) * (1.0 - 0.35 * s) * (1.0 + roll * band)) * fl * (1.0 + 0.4 * g);
	COLOR = vec4(outc, 1.0);
}
