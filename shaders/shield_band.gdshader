shader_type canvas_item;
// The shield band over the radar (scripts/ui/shield_band.gd; the user, 2026-12-23: "have the shield gauge wrap above
// the radar screen", "The shield gauge design needs some juicing up"). One quad over the band's box. Per pixel: its
// place in the glass's own plane (to_glass_*), so the band is a ring segment there (radius, half_w) seen at the glass's
// slant. Along it s runs -1 .. 1 from cap to cap (0 at the top's middle); across it w runs -1 .. 1.
// The glass tube: dark, rounded by its thickness, a highlight along its upper side, a pale rim each edge, its back
// wall seen where it is empty. The energy fills |s| <= level: a bright plasma core down the middle, a field in the
// shield's blue-white with deeper blue toward the glass, slow waves and a faint hex shimmer, thin arcs crawling along
// it, a bright front edge at each end. Events from the script: hit (flash, ripple from the fronts, the ghost of what
// was lost), low (stutter, red-orange), burst and dead (dark, dying flicker, red at the caps), rising (a pulse runs
// out), full_k (one glint along it).
// Quiet at rest (the user, 2026-12-23: "too saturated / bright it draws the eye way too much, and its animated too
// slowly"): pale steel-blue in smoked glass, no white core, fine low-contrast arcs flicking quickly; brightness only
// for events, brief.
// Between the two (the user, 2026-12-24: "The shield gauge is a little too dull doesn't really read as a shield
// gauge"): contained energy in glass, a brighter blue core fading to dark glass at the edges, a crisp highlight, a
// quick fine stream inside, ticks every tenth so the level reads as a gauge, the empty part plain dark glass. The
// loud version (5085278) had CORE 0.85/0.97/1.0 at 1.1x, FIELD 0.35/0.72/1.0, DEEP 0.05/0.2/0.75; the quiet one
// (4631f04) CORE 0.5/0.58/0.66 at 0.35x, FIELD 0.3/0.38/0.48, DEEP 0.1/0.13/0.19.

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec3 to_glass_x;
uniform vec3 to_glass_y;
uniform vec2 quad;
uniform float mid;
uniform float span;
uniform float radius;
uniform float half_w;
uniform float level = 1.0;
uniform float ghost = 1.0;
uniform float hit = 0.0;
uniform float burst = 0.0;
uniform float full_k = 0.0;
uniform float rising = 0.0;
uniform float low = 0.0;
uniform float beat = 0.0; // low's beat, 0 bright to 1 brighter (from the script, so the badge beats with it)
uniform float dead = 0.0;

const vec3 CORE = vec3(0.7, 0.85, 0.98);
const vec3 FIELD = vec3(0.26, 0.5, 0.82);
const vec3 DEEP = vec3(0.04, 0.09, 0.22);
const vec3 WARN = vec3(0.78, 0.42, 0.26);
// low (the coordinator, 2026-12-24: the one state that may draw the eye): opaque hot red-orange, a bright core
const vec3 HOT = vec3(1.0, 0.3, 0.05);
const vec3 HOT_CORE = vec3(1.0, 0.8, 0.42);

float hash(float x) {
	return fract(sin(x * 91.345) * 47453.5453);
}

void fragment() {
	vec2 p = UV * quad;
	vec2 g = vec2(dot(to_glass_x.xy, p) + to_glass_x.z, dot(to_glass_y.xy, p) + to_glass_y.z);
	float r = length(g);
	float ang = atan(g.y, g.x);
	float s = (mod(ang - mid + PI, TAU) - PI) / span; // -1 .. 1 cap to cap
	float w = (r - radius) / half_w;                    // -1 .. 1 across (outer side +)
	float aw = abs(w);
	// px per glass unit across, for soft edges a pixel wide
	float px = length(vec2(dFdx(r), dFdy(r))) / half_w;
	float inside = (1.0 - smoothstep(1.0 - px * 1.5, 1.0, aw)) * (1.0 - smoothstep(1.0 - 0.02, 1.02, abs(s)));
	if (inside <= 0.0) {
		discard;
	}
	float t = TIME;
	float along = s * span * radius; // glass units along the band from the top
	// the glass: dark, rounded, its back wall a touch lighter low down, a highlight along the upper side, pale rims
	float round_k = sqrt(max(0.0, 1.0 - aw * aw));
	vec3 c = vec3(0.02, 0.035, 0.06) * (0.6 + 0.5 * round_k) + vec3(0.03, 0.045, 0.08) * smoothstep(0.2, -0.8, w);
	// the energy
	float lv = level;
	float as = abs(s);
	float on = (1.0 - smoothstep(lv - 0.015, lv + 0.015, as)) * step(0.001, lv);
	vec4 n1 = textureLod(noise, vec2(along * 0.35 - t * 0.13, w * 0.18 + t * 0.035), 2.0);
	vec4 n2 = textureLod(noise, vec2(along * 0.9 + t * 1.1, w * 0.4 - t * 0.3), 1.0);
	float core = exp(-pow(w / (0.24 + 0.08 * n1.r), 2.0)) * (0.8 + 0.2 * n2.g);
	// a quick fine stream running along inside (both ways out from the top, as the energy fills)
	float stream = 0.5 + 0.5 * sin(abs(along) * 16.0 - t * 9.0 + n2.r * 3.0);
	float wave = 0.5 + 0.5 * sin(along * 7.0 - t * 5.5 + n1.g * 4.0);
	vec2 hx = vec2(along * 9.0, w * 3.2 + along * 4.5);
	float hex = smoothstep(0.42, 0.5, abs(fract(hx.x) - 0.5) + abs(fract(hx.y) - 0.5) * 0.6) * 0.05;
	vec3 field = mix(DEEP, FIELD, pow(round_k, 1.6) * (0.72 + 0.1 * wave + 0.12 * stream)) + FIELD * hex;
	// arcs: thin bright lines wandering across the tube, each lit for a moment
	float arcs = 0.0;
	for (int k = 0; k < 3; k++) {
		float fk = float(k);
		float cell = floor(t * (2.4 + 0.7 * fk) + fk * 3.1);
		float lit = step(0.55, hash(cell + fk * 17.0));
		float y = 0.7 * sin(along * (11.0 + 5.0 * fk) + t * (8.0 + 2.5 * fk) + hash(cell) * 6.28);
		arcs += lit * smoothstep(0.06, 0.0, abs(w - y)) * (0.6 + 0.4 * n2.b);
	}
	vec3 energy = field * (0.85 + 0.15 * n1.b) + CORE * core * 0.62 + vec3(0.65, 0.8, 0.95) * arcs * 0.26;
	// the front edges: a bright crest at |s| = level
	float front = exp(-pow((as - lv) * span * radius / 0.06, 2.0)) * step(0.001, lv);
	energy += CORE * front * 0.75 * round_k;
	// ticks every tenth of the way out from the top: thin dark lines across, so the level reads as a gauge
	float tq = as * 10.0;
	float tick = (1.0 - smoothstep(0.0, fwidth(tq) * 1.3, abs(fract(tq + 0.5) - 0.5))) * step(0.05, as) * step(as, 0.97);
	energy *= 1.0 - 0.45 * tick * round_k;
	// refilling: a pulse running out from the top to the fronts
	float pulse = fract(t * 1.8);
	energy += FIELD * rising * exp(-pow((as - pulse * lv) * 8.0, 2.0)) * 0.9;
	// low: solid hot red-orange with a bright core, beating 1.75 times a second between bright and brighter, never dull
	vec3 hot = mix(HOT * (0.8 + 0.2 * round_k), HOT_CORE, clamp(core * 1.1, 0.0, 1.0)) * (1.0 + 0.35 * beat);
	energy = mix(energy, hot, clamp(low, 0.0, 1.0));
	c = mix(c, energy, on * mix(0.85 + 0.15 * round_k, 1.0, low));
	// a hit: a flash, a ripple running back from each front, and the ghost of what was lost
	float lost = step(lv, as) * (1.0 - step(ghost, as));
	c += vec3(0.55, 0.62, 0.7) * lost * 0.16 * round_k;
	float rip = exp(-pow((as - (lv - (1.0 - hit) * 0.5)) * 10.0, 2.0)) * hit;
	c += vec3(0.6, 0.68, 0.76) * (hit * 0.12 * on + rip * 0.45 * on);
	// full: one soft blue-white glint running along the arc, cap to cap
	float gpos = mix(-1.15, 1.15, 1.0 - full_k);
	c += vec3(0.7, 0.78, 0.86) * full_k * 1.3 * round_k * exp(-pow((s - gpos) * span * radius / 0.16, 2.0));
	// broken: a jagged burst, torn into shards along the tube, white turning red as it goes out; then dark glass, a
	// dying flicker and red glowing at the caps
	float shard = step(0.45, textureLod(noise, vec2(along * 0.7 + floor(burst * 6.0) * 0.23, w * 0.12), 0.0).r);
	c += mix(vec3(0.75, 0.22, 0.14), vec3(0.85, 0.82, 0.78), burst * burst) * burst * (0.25 + 0.8 * shard) * round_k;
	float flick = step(0.82, hash(floor(t * 18.0))) * 0.3 * (1.0 - burst);
	c += FIELD * dead * flick * core * exp(-as * 2.0);
	c += vec3(0.7, 0.18, 0.1) * dead * smoothstep(0.55, 1.0, as) * (0.4 + 0.15 * sin(t * 7.0)) * round_k;
	// the front glass: a highlight along the upper side, pale rims
	c += vec3(0.7, 0.76, 0.82) * exp(-pow((w - 0.5) / 0.12, 2.0)) * 0.06;
	c += vec3(0.88, 0.93, 1.0) * exp(-pow((w - 0.56) / 0.05, 2.0)) * 0.2; // a crisp specular line
	c += vec3(0.04, 0.05, 0.07) * tick * (1.0 - on); // (the ticks faintly on the empty glass too)
	c = mix(c, vec3(0.45, 0.5, 0.56), smoothstep(0.78, 0.97, aw) * 0.3 * (1.0 - 0.7 * low * on));
	COLOR = vec4(c, inside);
}
