// The event box as a screen of light projected from the radar's glass (the user, 2026-12-23: "The even[t] popups
// need to be hologram screens projected from the radar bubble"). One program, two modes, after the goods holograms'
// look (shaders/hologram.gdshader: scanlines, a soft flicker, a rising sweep, a bright edge):
//   mode 0, the screen: dark tinted glass (dark enough that text reads over a sun), thin bright edge lines with
//     brighter corners, faint scanlines and a slow sweep; `open` reveals it upward from its lower edge with a bright
//     line at the front.
//   mode 1, the beam: a fan of light from the radar (the rect's lower edge) up to the screen (its upper edge), soft
//     at the sides, brightest at the radar, with streaks running up.
// The flicker only touches the lines and the beam, never the glass behind the text.
shader_type canvas_item;
render_mode blend_mix;

uniform vec4 col : source_color = vec4(0.35, 0.95, 0.9, 1.0);
uniform float open = 1.0;      // 0..1: how much of the screen has unfolded (from the bottom up)
uniform vec2 px = vec2(400.0, 300.0); // the rect's size in pixels (edges and scanlines in pixels)
uniform float mode = 0.0;
uniform float glass = 0.8;     // the glass's darkness behind the text

float hash(float n) {
	return fract(sin(n) * 43758.5453);
}

void fragment() {
	float flick = 1.0 - 0.1 * step(0.88, hash(floor(TIME * 13.0)));
	if (mode > 0.5) {
		// the beam, drawn as a quad from the screen's lower edge (UV.y 0) to the radar's glass (UV.y 1)
		float y = UV.y;
		float x = abs(UV.x - 0.5) * 2.0;
		float side = 1.0 - smoothstep(0.45, 1.0, x);
		float streak = 0.75 + 0.25 * sin(UV.x * 90.0 + hash(floor(UV.x * 30.0)) * 6.0)
				* (0.5 + 0.5 * sin(y * 14.0 + TIME * 9.0));
		float a = side * (0.5 + 0.4 * y) * streak * flick;
		a *= smoothstep(0.0, 0.08, y + 0.04); // (soft where it meets the screen)
		// grows up out of the radar with `open`
		a *= smoothstep(1.0 - open * 1.1, 1.05 - open * 1.1, y);
		COLOR = vec4(mix(col.rgb, vec3(1.0), 0.25) * 1.4, a * col.a);
	} else {
		vec2 p = UV * px;
		float reveal = 1.0 - open; // shown below this (UV.y)
		if (UV.y < reveal) {
			discard;
		}
		float d = min(min(p.x, px.x - p.x), min(p.y, px.y - p.y));
		float edge = 1.0 - smoothstep(0.5, 2.5, d); // a thin bright line round it
		float c_len = 26.0;
		bool corner = (p.x < c_len || p.x > px.x - c_len) && (p.y < c_len || p.y > px.y - c_len);
		float bracket = corner ? 1.0 - smoothstep(2.5, 5.0, d) : 0.0;
		float inner = (1.0 - smoothstep(7.5, 9.0, d)) * smoothstep(6.0, 7.5, d) * 0.35; // a faint second line
		float scan = 0.5 + 0.5 * sin(p.y * 2.1 - TIME * 7.0);
		float sweep = smoothstep(0.92, 1.0, fract(UV.y * 0.8 + TIME * 0.35));
		float front = (1.0 - smoothstep(0.0, 6.0 / px.y, abs(UV.y - reveal))) * step(0.001, 1.0 - open); // while unfolding
		vec3 base = col.rgb * 0.07;
		float glow_in = (1.0 - UV.y) * 0.04 + 0.03 * scan + 0.035 * sweep; // faint light in the glass
		vec3 c = base + col.rgb * glow_in;
		float a = glass + glow_in * 0.5;
		float lines = clamp(edge + bracket + inner + front, 0.0, 1.0) * flick;
		c = mix(c, col.rgb * 1.25, lines);
		a = max(a, lines * 0.95);
		COLOR = vec4(c, a * col.a);
	}
}
