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

// The frames (the user, 2026-12-23: "I dont like the sharp corners on those popups, can we make it more curved and
// Indian looking design"): `shape` 0 is the old cut-cornered rect with brackets (kept for anyone not moved over);
// 1 restrained, 2 richer, after the outlines of Mughal and Rajasthani arches drawn in light. The screen (mode 0): a
// pointed ogee arch rising `arch` px over flat shoulders toward the middle (2: cusped into lobes), each corner scooped
// in a quarter circle `notch` px (2: with a small scallop either side), a fine line inside following it all (2: a
// second, fainter), and on 2 buds where the arch springs and over its point and a faint lattice in the arch's room
// (above any text). The cartouche (mode 2): pointed ends (2: ogee ends, an inner line, a bud past each tip).
uniform float shape = 0.0;
uniform float arch = 0.0;      // mode 0: px the arch's point stands over the shoulders (the glass's top `arch` px)
uniform float arch_w = 0.3;    // mode 0: the arch's half width, as a share of the glass's width
uniform float notch = 10.0;    // mode 0: px radius of the scooped corners
uniform float ends = 0.55;     // mode 2: each pointed end's length, as a share of the plate's height
uniform float plate = 0.12;    // mode 2: the plate's own light (pressed brighter)

// the screen's top edge at x (px from the glass's top): the shoulders at `arch`, the arch up to 0 at the middle
float top_at(float x, vec2 g) {
	float hw = max(g.x * arch_w, 1.0);
	float d = abs(x - g.x * 0.5) / hw;
	if (d >= 1.0) {
		return arch;
	}
	float u = 1.0 - d;
	float t = arch * (1.0 - u * u * (2.0 - u)); // (an ogee: leaves the shoulder level, turns, meets the other in a point)
	if (shape > 1.5) {
		t -= arch * 0.1 * abs(cos(3.14159265 * d * 2.5)) * smoothstep(0.0, 0.15, u); // (lobes, cusps pointing in)
	}
	return t;
}

// inside distance to the screen's outline, px (negative outside)
float frame_d(vec2 q, vec2 g) {
	float t0 = top_at(q.x, g);
	float t1 = top_at(q.x + 1.0, g);
	float dt = (q.y - t0) / sqrt(1.0 + (t1 - t0) * (t1 - t0));
	float d = min(min(q.x, g.x - q.x), min(g.y - q.y, dt));
	float r = notch;
	vec2 cs[4] = vec2[4](vec2(0.0, arch), vec2(g.x, arch), vec2(0.0, g.y), g);
	vec2 ins[4] = vec2[4](vec2(1.0, 1.0), vec2(-1.0, 1.0), vec2(1.0, -1.0), vec2(-1.0, -1.0));
	for (int i = 0; i < 4; i++) {
		d = min(d, length(q - cs[i]) - r);
		if (shape > 1.5) {
			float rs = r * 0.42;
			d = min(d, length(q - cs[i] - vec2(ins[i].x * r * 1.75, 0.0)) - rs);
			d = min(d, length(q - cs[i] - vec2(0.0, ins[i].y * r * 1.75)) - rs);
		}
	}
	return d;
}

// inside distance to a cartouche's outline, px
float cart_h(float x, vec2 g) {
	float hh = g.y * 0.5;
	float len = min(g.y * ends, g.x * 0.3);
	float s = clamp(min(x, g.x - x) / max(len, 1.0), 0.0, 1.0);
	if (shape > 1.5) {
		return hh * pow(s * s * (3.0 - 2.0 * s), 0.7); // (ogee: a fine point swelling into the body)
	}
	return hh * (1.0 - (1.0 - s) * (1.0 - s)); // (a pointed arc)
}

float cart_d(vec2 q, vec2 g) {
	float h0 = cart_h(q.x, g);
	float h1 = cart_h(q.x + 1.0, g);
	float dy = (h0 - abs(q.y - g.y * 0.5)) / sqrt(1.0 + (h1 - h0) * (h1 - h0));
	return min(dy, min(q.x, g.x - q.x));
}

float hash(float n) {
	return fract(sin(n) * 43758.5453);
}

void fragment() {
	float flick = 1.0 - 0.1 * step(0.88, hash(floor(TIME * 13.0)));
	vec3 lit = mix(col.rgb, vec3(1.0), 0.3) * 1.3 * bright;
	if (mode > 0.5 && mode < 1.5) {
		float y = UV.y;
		float x = abs(UV.x - 0.5) * 2.0;
		// soft sides fading out, no hard edge; brightest at the glass, thinning upward
		// (a bright root, then the very end fades into the lamp behind it: no straight edge where it starts)
		float fill = (1.0 - smoothstep(side, 1.0, x)) * (0.55 + 0.45 * y + 0.5 * smoothstep(0.7, 0.88, y)) * (1.0 - smoothstep(0.86, 1.0, y));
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
	} else if (mode > 1.5) {
		// mode 2, a cartouche (the event box's choice keys): a long plate with pointed ends, like the name plates on a
		// miniature painting. shape 1: plain pointed ends; 2: ogee ends with a fine inner line and a bud past each tip.
		vec2 p = UV * px;
		vec2 g = px - vec2(pad * 2.0);
		vec2 q = p - vec2(pad);
		float hh = g.y * 0.5;
		float d = cart_d(q, g);
		float bud = 0.0;
		if (shape > 1.5) {
			float br = max(2.2, g.y * 0.04);
			bud = max(1.0 - smoothstep(br - 0.8, br + 0.8, length(q - vec2(-br * 2.6, hh))),
				1.0 - smoothstep(br - 0.8, br + 0.8, length(q - vec2(g.x + br * 2.6, hh))));
		}
		if (d < 0.0) {
			float halo = exp(d / max(min(pad, 4.0) * 0.5, 0.5)) * 0.3 * bright; // (d is negative out here; pad past 4 px is room for the buds)
			COLOR = vec4(lit, max(halo, bud * 0.9 * bright) * col.a);
		} else {
			float edge = 1.0 - smoothstep(1.0, 2.6, d);
			float inner = shape > 1.5 ? (1.0 - smoothstep(5.0, 6.2, d)) * smoothstep(3.8, 5.0, d) * 0.45 : 0.0;
			float rim_glow = exp(-d / 8.0) * 0.12;
			vec3 c = col.rgb * plate + col.rgb * rim_glow;
			float a = glass;
			float lines = clamp(edge + inner, 0.0, 1.0) * bright;
			c = mix(c, lit, clamp(lines, 0.0, 1.0));
			a = max(a, lines * 0.95);
			COLOR = vec4(c, a * col.a);
		}
	} else {
		vec2 p = UV * px;
		vec2 g = px - vec2(pad * 2.0); // the glass's own size
		vec2 q = p - vec2(pad);        // in the glass's pixels
		float reveal = 1.0 - open;
		float vy = q.y / max(g.y, 1.0);
		if (vy < reveal - pad / max(g.y, 1.0)) {
			discard;
		}
		bool shaped = shape > 0.5;
		float d = shaped ? frame_d(q, g) : min(min(q.x, g.x - q.x), min(q.y, g.y - q.y)); // to the edge, inside
		bool inside = shaped ? d >= 0.0 : (q.x >= 0.0 && q.y >= 0.0 && q.x <= g.x && q.y <= g.y);
		// richer: lotus buds where the arch springs from the shoulders and one over its point
		float bud = 0.0;
		if (shape > 1.5) {
			float br = 2.4;
			float hw = g.x * arch_w;
			bud = max(bud, 1.0 - smoothstep(br - 0.8, br + 0.8, length(q - vec2(g.x * 0.5 - hw, arch - br * 1.6))));
			bud = max(bud, 1.0 - smoothstep(br - 0.8, br + 0.8, length(q - vec2(g.x * 0.5 + hw, arch - br * 1.6))));
			vec2 tq = q - vec2(g.x * 0.5, top_at(g.x * 0.5, g) - br * 2.4);
			tq.y *= 0.7; // (a drop, taller than wide)
			bud = max(bud, 1.0 - smoothstep(br - 0.8, br + 0.8, length(tq)));
		}
		if (!inside) {
			// outside: the edge's soft glow only
			float out_d;
			if (shaped) {
				out_d = -d;
			} else {
				vec2 o = max(max(-q, q - g), vec2(0.0));
				out_d = length(o);
			}
			float halo = exp(-out_d / max(pad * 0.35, 0.5)) * 0.55 * flick * bright;
			COLOR = vec4(lit, max(halo, bud * 0.9 * flick * bright) * step(reveal, max(vy, 0.0)) * col.a);
		} else {
			float edge = 1.0 - smoothstep(1.0, 3.0, d);
			float bracket = 0.0;
			if (!shaped) {
				float c_len = 30.0;
				bool corner = (q.x < c_len || q.x > g.x - c_len) && (q.y < c_len || q.y > g.y - c_len);
				bracket = corner ? 1.0 - smoothstep(3.0, 6.0, d) : 0.0;
			}
			// a fine second line following the outline (shaped: nearer the edge, the richer a third, fainter)
			float inner = shaped
				? (1.0 - smoothstep(6.0, 7.2, d)) * smoothstep(4.8, 6.0, d) * 0.5
				: (1.0 - smoothstep(8.5, 10.0, d)) * smoothstep(7.0, 8.5, d) * 0.4;
			if (shape > 1.5) {
				inner += (1.0 - smoothstep(11.0, 11.9, d)) * smoothstep(10.1, 11.0, d) * 0.22;
			}
			// richer: a faint lattice (jali) in the arch's room only, above where any text sits
			float jali = 0.0;
			if (shape > 1.5 && q.y < arch - 3.0 && d > 13.0) {
				float s = 9.0;
				float la = abs(fract((q.x + q.y) / s) - 0.5) * s;
				float lb = abs(fract((q.x - q.y) / s) - 0.5) * s;
				jali = (1.0 - smoothstep(0.35, 1.0, min(la, lb))) * 0.16 * smoothstep(13.0, 18.0, d);
			}
			float rim_glow = exp(-d / 10.0) * 0.18; // light bleeding in from the edge
			float scan = 0.5 + 0.5 * sin(q.y * 2.1 - TIME * 7.0);
			float sweep = smoothstep(0.92, 1.0, fract(vy * 0.8 + TIME * 0.35));
			float front = (1.0 - smoothstep(0.0, 6.0 / g.y, abs(vy - reveal))) * step(0.001, 1.0 - open);
			float glow_in = (1.0 - vy) * 0.05 + 0.035 * scan + 0.04 * sweep + rim_glow;
			vec3 c = col.rgb * 0.06 + col.rgb * glow_in;
			float a = glass + glow_in * 0.4;
			float lines = clamp(edge + bracket + inner + front + jali + bud, 0.0, 1.0) * flick * bright;
			c = mix(c, lit, clamp(lines, 0.0, 1.0));
			a = max(a, lines * 0.95);
			COLOR = vec4(c, a * col.a);
		}
	}
}
