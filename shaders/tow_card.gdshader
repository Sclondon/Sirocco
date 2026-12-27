shader_type spatial;
// Towed cards (scripts/card_tow.gd): one MultiMesh of quads for every card hauled behind a ship, each drawn from the
// goods cards' atlas (GoodsCard: the dark card, the scene in its window, the frame for its rank in its suit's metal,
// the engraved numeral and the faction emblem), no names or prices. INSTANCE_CUSTOM: x rank 2-14 (15 the joker; 0 a
// cable piece between cards) + 16 x its treatment (1 gilded, 2 wild, 3 volatile: GoodsCard's finishes), y suit 0-4 (+10 dimmed), z scene slot (GoodsCard.SCENES) plus how edge on it is (the
// fraction, 0..0.9), w opacity. House cards (suits 0-3) wear GoodsCard's one look (a190's, the user's pick,
// 2026-12-23): ivory numeral, aged gold frame (court gold for J-A), the suit's wash fading to near black in the middle,
// both niche heads filled with the suit's deep colour, the scene plain white. Turned past edge on (its quad mirrored, so its back faces you) it shows the card back.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform sampler2D atlas : source_color, filter_linear_mipmap;
uniform sampler2D back_tex : source_color, filter_linear_mipmap; // the card back (GoodsCard.back_tex)

varying flat vec4 card;

const vec2 ATL = vec2(1024.0, 1176.0);
const vec2 CARD = vec2(216.0, 360.0);
const vec4 WIN = vec4(0.08, 0.07, 0.84, 0.63);
const vec3 METAL[5] = vec3[5](vec3(0.95, 0.75, 0.36), vec3(0.32, 0.48, 0.98), vec3(0.78, 0.3, 0.33),
		vec3(0.88, 0.7, 1.0), vec3(1.0, 0.76, 0.66));
const vec4 TINT[5] = vec4[5](vec4(0.62, 0.43, 0.1, 0.16), vec4(0.06, 0.15, 0.6, 0.3), vec4(0.36, 0.03, 0.07, 0.36),
		vec4(0.34, 0.1, 0.55, 0.3), vec4(0.0)); // (rgb is also the suit's deep colour)
const vec3 AGED_GOLD = vec3(0.86, 0.69, 0.42);
const vec3 COURT_GOLD = vec3(1.0, 0.82, 0.5);
const vec3 IVORY = vec3(0.97, 0.92, 0.82);

const vec3 LEAF = vec3(1.0, 0.84, 0.42);
const vec4 CRACK[16] = vec4[16](vec4(9.0, 150.0, 40.0, 172.0), vec4(40.0, 172.0, 62.0, 156.0), vec4(62.0, 156.0, 95.0, 198.0),
		vec4(95.0, 198.0, 122.0, 186.0), vec4(122.0, 186.0, 152.0, 230.0), vec4(152.0, 230.0, 207.0, 212.0),
		vec4(62.0, 156.0, 72.0, 126.0), vec4(72.0, 126.0, 104.0, 104.0), vec4(104.0, 104.0, 98.0, 66.0), vec4(98.0, 66.0, 124.0, 9.0),
		vec4(40.0, 172.0, 26.0, 214.0), vec4(26.0, 214.0, 46.0, 262.0), vec4(46.0, 262.0, 30.0, 351.0),
		vec4(152.0, 230.0, 170.0, 268.0), vec4(170.0, 268.0, 150.0, 306.0), vec4(150.0, 306.0, 172.0, 351.0)); // (GoodsCard.CRACKS)

// The finish over the art, under the frame's lines (GoodsCard._leaf, _harlequin, _cracks).
vec3 finish(vec3 col, vec2 px, int treat) {
	if (treat == 1) {
		col = mix(col, LEAF, 0.3);
		float v = px.y + px.x * 0.4646;
		col = mix(col, LEAF, 0.5 * clamp(1.0 - abs(v - 96.0) / 46.0, 0.0, 1.0));
		col = mix(col, LEAF, 0.4 * clamp(1.0 - abs(v - 208.0) / 22.0, 0.0, 1.0));
		col = mix(col, LEAF, 0.4 * clamp(1.0 - abs(v - 330.0) / 34.0, 0.0, 1.0));
	} else if (treat == 2) {
		ivec2 cell = ivec2(px / vec2(54.0, 72.0));
		vec2 q = abs(fract(px / vec2(54.0, 72.0)) - 0.5) * 2.0;
		vec3 m = METAL[(cell.x + cell.y * 2 + cell.y / 2) % 4];
		float d = q.x + q.y;
		col = mix(col, m, d < 0.94 ? (d > 0.84 ? 0.7 : 0.3) : 0.0);
	} else if (treat == 3) {
		float d = 100.0;
		for (int i = 0; i < 16; i++) {
			vec2 a = CRACK[i].xy;
			vec2 b = CRACK[i].zw - a;
			d = min(d, length(px - a - b * clamp(dot(px - a, b) / dot(b, b), 0.0, 1.0)));
		}
		col = mix(col, vec3(0.02, 0.0, 0.0), 0.85 * step(d, 6.5));
		col = mix(col, vec3(1.0, 0.3, 0.06), step(d, 4.0));
		col = mix(col, vec3(1.3, 1.0, 0.55), step(d, 1.6));
	}
	return col;
}

// The head of a corner niche (GoodsCard._niches): the top 62% of the niche inset by 2, ending in a point at 78% down it.
bool niche_head(vec2 px, vec4 n) {
	vec4 r = vec4(n.x + 2.0, n.y + 2.0, n.z - 4.0, n.w * 0.62);
	if (px.x < r.x || px.x > r.x + r.z || px.y < r.y || px.y > r.y + r.w) {
		return false;
	}
	float foot = r.y + r.w * 0.78;
	float side = 1.0 - abs(px.x - (r.x + r.z * 0.5)) / (r.z * 0.5);
	return px.y <= foot + (r.y + r.w - foot) * side;
}

void vertex() {
	card = INSTANCE_CUSTOM;
}

vec4 tex(vec2 pos, vec2 size, vec2 uv) {
	return texture(atlas, (pos + clamp(uv, 0.0, 1.0) * size) / ATL);
}

bool inside(vec2 uv, vec4 r) {
	return uv.x >= r.x && uv.y >= r.y && uv.x <= r.x + r.z && uv.y <= r.y + r.w;
}

void fragment() {
	if (card.x < 1.0) { // a cable: a thin line of light, soft across
		float a = 1.0 - abs(UV.y - 0.5) * 2.0;
		ALBEDO = vec3(1.0, 0.85, 0.55) * 1.4;
		ALPHA = a * a * card.w * 0.55;
	} else {
		vec2 uv = UV;
		int suit = int(mod(card.y, 10.0) + 0.5);
		float dim = card.y >= 9.5 ? 0.55 : 1.0;
		float slot_f = floor(card.z + 0.001);
		float edge = (card.z - slot_f) / 0.9; // (1 edge on)
		if (!FRONT_FACING) { // turned past edge on: the back
			vec4 bk = texture(back_tex, vec2(1.0 - uv.x, uv.y));
			ALBEDO = mix(bk.rgb * dim, METAL[suit] * 1.5, edge * 0.85);
			ALPHA = max(bk.a, edge * 0.9) * card.w;
		} else { // the face
			int treat = int(card.x + 0.5) / 16;
			int rank = int(card.x + 0.5) % 16;
			vec3 metal = METAL[suit];
			bool housed = suit < 4;
			vec4 g = tex(vec2(216.0, 0.0), CARD, uv);
			vec2 px = uv * CARD;
			bool niche = inside(px, vec4(11.0, 11.0, 50.0, 110.0)) || inside(px, vec4(155.0, 11.0, 50.0, 110.0));
			vec3 col = mix(g.rgb, TINT[suit].rgb, TINT[suit].a);
			if (housed && !niche) { // the suit's ground stronger at the edges, fading to near black in the middle
				col = mix(g.rgb, TINT[suit].rgb, min(TINT[suit].a * 1.4, 0.45));
				float d = length((uv - vec2(0.5, 0.46)) / vec2(0.46, 0.44));
				col = mix(col, vec3(0.01, 0.01, 0.02), 0.85 * clamp(1.0 - d, 0.0, 1.0));
			}
			// the scene in the window, the two top niches left solid
			if (inside(uv, WIN) && !niche) {
				int slot = int(slot_f + 0.5);
				vec2 sp = slot < 4 ? vec2(216.0 + float(slot) * 184.0, 360.0)
						: vec2(float((slot - 4) % 5) * 184.0, 720.0 + float((slot - 4) / 5) * 228.0);
				vec4 s = tex(sp, vec2(184.0, 228.0), (uv - WIN.xy) / WIN.zw);
				col = mix(col, s.rgb * (housed ? vec3(1.0) : mix(vec3(1.0), metal, 0.2)), s.a);
			}
			if (housed && (niche_head(px, vec4(11.0, 11.0, 50.0, 110.0)) || niche_head(px, vec4(155.0, 11.0, 50.0, 110.0)))) {
				col = mix(col, TINT[suit].rgb, 0.6);
			}
			if (treat > 0) {
				col = finish(col, px, treat);
			}
			vec3 fm = treat == 1 ? LEAF : housed ? (rank >= 11 ? COURT_GOLD : AGED_GOLD) : metal;
			vec2 fp = rank == 14 ? vec2(648.0, 0.0) : (rank >= 11 && rank <= 13 ? vec2(0.0, 360.0)
					: (rank == 10 || rank == 15 ? vec2(432.0, 0.0) : vec2(0.0)));
			vec4 f = tex(fp, CARD, uv);
			col = mix(col, fm * f.rgb, f.a);
			if (treat > 0) { // the rim just inside the edge
				float e = min(min(px.x, CARD.x - px.x), min(px.y, CARD.y - px.y));
				float bite = treat == 3 ? 5.0 * step(0.5, fract((px.x + px.y) / 40.0)) : 0.0;
				vec3 rc = treat == 1 ? mix(vec3(0.72, 0.48, 0.16), vec3(1.35, 1.22, 0.86), pow(0.5 + 0.5 * cos((uv.x + uv.y) * 6.2832 + 0.5), 2.0))
						: (treat == 2 ? METAL[(uv.x < 0.5 ? 0 : 1) + (uv.y < 0.5 ? 0 : 2)] : vec3(1.1, 0.4, 0.12));
				col = mix(col, rc, step(1.0 + bite, e) * step(e, 9.0 + bite));
			}
			vec2 nu = (px - vec2(12.0, 22.0)) / 48.0;
			if (nu.x >= 0.0 && nu.y >= 0.0 && nu.x <= 1.0 && nu.y <= 1.0) {
				vec4 n = tex(vec2(216.0 + float(rank == 15 ? 13 : rank - 2) * 50.0, 592.0), vec2(48.0), nu);
				col = mix(col, (treat == 1 ? LEAF : housed ? IVORY : fm) * n.rgb, n.a);
			}
			vec2 eu = (px - vec2(160.0, 26.0)) / 40.0;
			if (eu.x >= 0.0 && eu.y >= 0.0 && eu.x <= 1.0 && eu.y <= 1.0) {
				int es = suit;
				if (treat == 2 && housed) { // (wild: all four houses' emblems)
					ivec2 qd = ivec2(eu * 1.999);
					es = (suit + qd.x + qd.y * 2) % 4;
					eu = fract(eu * 1.999);
				}
				vec4 e = tex(vec2(216.0 + float(es) * 56.0, 644.0), vec2(52.0), eu);
				col = mix(col, e.rgb, e.a);
			}
			ALBEDO = mix(col * dim, metal * 1.5, edge * 0.85); // (edge on: a thin lit line)
			ALPHA = max(g.a, edge * 0.9) * card.w;
		}
	}
}
