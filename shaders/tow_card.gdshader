shader_type spatial;
// Towed cards (scripts/card_tow.gd): one MultiMesh of quads for every card hauled behind a ship, each drawn from the
// goods cards' atlas (GoodsCard: the dark card, the scene in its window, the frame for its rank in its suit's metal,
// the engraved numeral and the faction emblem), no names or prices. INSTANCE_CUSTOM: x rank 2-14 (15 the joker; 0 a
// cable piece between cards), y suit 0-4 (+10 dimmed), z scene slot (GoodsCard.SCENES) plus how edge on it is (the
// fraction, 0..0.9), w opacity. Turned past edge on (its quad mirrored, so its back faces you) it shows the card back.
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
		vec4(0.34, 0.1, 0.55, 0.3), vec4(0.0));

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
			int rank = int(card.x + 0.5);
			vec3 metal = METAL[suit];
			vec4 g = tex(vec2(216.0, 0.0), CARD, uv);
			vec3 col = mix(g.rgb, TINT[suit].rgb, TINT[suit].a);
			// the scene in the window, the two top niches left solid
			vec2 px = uv * CARD;
			bool niche = inside(px, vec4(11.0, 11.0, 50.0, 110.0)) || inside(px, vec4(155.0, 11.0, 50.0, 110.0));
			if (inside(uv, WIN) && !niche) {
				int slot = int(slot_f + 0.5);
				vec2 sp = slot < 4 ? vec2(216.0 + float(slot) * 184.0, 360.0)
						: vec2(float((slot - 4) % 5) * 184.0, 720.0 + float((slot - 4) / 5) * 228.0);
				vec4 s = tex(sp, vec2(184.0, 228.0), (uv - WIN.xy) / WIN.zw);
				col = mix(col, s.rgb * mix(vec3(1.0), metal, 0.2), s.a);
			}
			vec2 fp = rank == 14 ? vec2(648.0, 0.0) : (rank >= 11 && rank <= 13 ? vec2(0.0, 360.0)
					: (rank == 10 || rank == 15 ? vec2(432.0, 0.0) : vec2(0.0)));
			vec4 f = tex(fp, CARD, uv);
			col = mix(col, metal * f.rgb, f.a);
			vec2 nu = (px - vec2(12.0, 22.0)) / 48.0;
			if (nu.x >= 0.0 && nu.y >= 0.0 && nu.x <= 1.0 && nu.y <= 1.0) {
				vec4 n = tex(vec2(216.0 + float(rank == 15 ? 13 : rank - 2) * 50.0, 592.0), vec2(48.0), nu);
				col = mix(col, metal * n.rgb, n.a);
			}
			vec2 eu = (px - vec2(160.0, 26.0)) / 40.0;
			if (eu.x >= 0.0 && eu.y >= 0.0 && eu.x <= 1.0 && eu.y <= 1.0) {
				vec4 e = tex(vec2(216.0 + float(suit) * 56.0, 644.0), vec2(52.0), eu);
				col = mix(col, e.rgb, e.a);
			}
			ALBEDO = mix(col * dim, metal * 1.5, edge * 0.85); // (edge on: a thin lit line)
			ALPHA = max(g.a, edge * 0.9) * card.w;
		}
	}
}
