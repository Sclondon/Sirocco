// The event box as a screen of light projected from the radar's glass (the user, 2026-12-23: "The even[t] popups
// need to be hologram screens projected from the radar bubble"). One program, two modes, after the goods holograms'
// look (shaders/hologram.gdshader: scanlines, a soft flicker, a rising sweep, a bright edge):
//   mode 0, the screen: see-through tinted glass, bright edge lines with brighter corner brackets and a soft glow
//     outside them (the rect is `pad` pixels bigger than the glass all round for it), faint scanlines and a slow
//     sweep; `open` reveals it upward from its lower edge with a bright line at the front. The dark behind text and
//     choices is the box's own (outlined text, tinted keys), so the glass itself can be lighter.
//   mode 1, the beam: light from the radar (UV.y 1) up to the screen's whole foot (UV.y 0): soft sides fading out,
//     broad rays of slowly changing strength with finer ones over them, light running up, brightest at the radar.
// The flicker only touches the lines and the beam, never what sits behind the text. Others may use it (the notice
// projector at the top): ask the box's owner before changing a uniform's meaning.
shader_type canvas_item;
render_mode blend_mix;

uniform vec4 col : source_color = vec4(0.35, 0.95, 0.9, 1.0);
uniform float open = 1.0;      // 0..1: how much has unfolded (the screen from the bottom up; the beam from the radar)
uniform vec2 px = vec2(400.0, 300.0); // the rect's size in pixels (edges and scanlines in pixels)
uniform float mode = 0.0;
uniform float glass = 0.6;     // the glass's alpha in its empty parts
uniform float pad = 0.0;       // mode 0: pixels of outer glow round the glass (the rect is this much bigger each side)
uniform float bright = 1.0;    // edges and beam
uniform float tint = 0.0;      // mode 1: a faint dark under the light, so it reads over a bright world (0 none)
uniform float ray_lo = 0.45;   // mode 1: the weakest ray's share of the strongest (lower: rays stand out more)
uniform float side = 0.45;     // mode 1: where the soft sides start fading, as a share of the half width from the middle

float hash(float n) {
	return fract(sin(n) * 43758.5453);
}

void fragment() {
	float flick = 1.0 - 0.1 * step(0.88, hash(floor(TIME * 13.0)));
	vec3 lit = mix(col.rgb, vec3(1.0), 0.3) * 1.3 * bright;
	if (mode > 0.5) {
		float y = UV.y;
		float x = abs(UV.x - 0.5) * 2.0;
		// soft sides fading out, no hard edge; brightest at the glass, thinning upward
		float fill = (1.0 - smoothstep(side, 1.0, x)) * (0.55 + 0.45 * y);
		// rays: a few broad ones of slowly changing strength, finer ones over them, light running up
		float u = UV.x * 9.0;
		float ray = 0.5 + 0.5 * sin(u * 2.3 + 1.7 * sin(TIME * 0.6 + u * 0.8));
		ray = ray_lo + (1.0 - ray_lo) * ray * ray;
		float fine = 0.8 + 0.2 * sin(UV.x * 61.0 + hash(floor(UV.x * 19.0)) * 6.0);
		float run = 0.85 + 0.15 * sin(y * 11.0 + TIME * 7.0);
		float rise = smoothstep(1.0 - open * 1.1, 1.05 - open * 1.1, y); // (rises out of the radar)
		float a = clamp(fill * ray * fine * run * flick * bright * rise, 0.0, 1.0);
		// a faint dark under the rays (as behind the box's text), so the light still reads over a bright planet
		// (thinning toward the radar, where the beam crosses the desk's gauges rather than the sky)
		float d = clamp(fill * tint * (1.0 - 0.75 * y) * rise, 0.0, 1.0);
		float out_a = a + d * (1.0 - a);
		vec3 dark = col.rgb * 0.04;
		vec3 c = (lit * a + dark * d * (1.0 - a)) / max(out_a, 0.0001);
		COLOR = vec4(c, out_a * col.a);
	} else {
		vec2 p = UV * px;
		vec2 g = px - vec2(pad * 2.0); // the glass's own size
		vec2 q = p - vec2(pad);        // in the glass's pixels
		float reveal = 1.0 - open;
		float vy = q.y / max(g.y, 1.0);
		if (vy < reveal - pad / max(g.y, 1.0)) {
			discard;
		}
		bool inside = q.x >= 0.0 && q.y >= 0.0 && q.x <= g.x && q.y <= g.y;
		float d = min(min(q.x, g.x - q.x), min(q.y, g.y - q.y)); // to the edge, inside
		if (!inside) {
			// outside: the edge's soft glow only
			vec2 o = max(max(-q, q - g), vec2(0.0));
			float out_d = length(o);
			float halo = exp(-out_d / max(pad * 0.35, 0.5)) * 0.55 * flick * bright;
			COLOR = vec4(lit, halo * step(reveal, max(vy, 0.0)) * col.a);
		} else {
			float edge = 1.0 - smoothstep(1.0, 3.0, d);
			float c_len = 30.0;
			bool corner = (q.x < c_len || q.x > g.x - c_len) && (q.y < c_len || q.y > g.y - c_len);
			float bracket = corner ? 1.0 - smoothstep(3.0, 6.0, d) : 0.0;
			float inner = (1.0 - smoothstep(8.5, 10.0, d)) * smoothstep(7.0, 8.5, d) * 0.4; // a faint second line
			float rim_glow = exp(-d / 10.0) * 0.18; // light bleeding in from the edge
			float scan = 0.5 + 0.5 * sin(q.y * 2.1 - TIME * 7.0);
			float sweep = smoothstep(0.92, 1.0, fract(vy * 0.8 + TIME * 0.35));
			float front = (1.0 - smoothstep(0.0, 6.0 / g.y, abs(vy - reveal))) * step(0.001, 1.0 - open);
			float glow_in = (1.0 - vy) * 0.05 + 0.035 * scan + 0.04 * sweep + rim_glow;
			vec3 c = col.rgb * 0.06 + col.rgb * glow_in;
			float a = glass + glow_in * 0.4;
			float lines = clamp(edge + bracket + inner + front, 0.0, 1.0) * flick * bright;
			c = mix(c, lit, clamp(lines, 0.0, 1.0));
			a = max(a, lines * 0.95);
			COLOR = vec4(c, a * col.a);
		}
	}
}
