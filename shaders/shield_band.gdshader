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
// out), full_k (one bright ring).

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
uniform float dead = 0.0;

const vec3 CORE = vec3(0.85, 0.97, 1.0);
const vec3 FIELD = vec3(0.35, 0.72, 1.0);
const vec3 DEEP = vec3(0.05, 0.2, 0.75);
const vec3 WARN = vec3(1.0, 0.42, 0.12);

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
	vec3 c = vec3(0.03, 0.05, 0.08) * (0.6 + 0.5 * round_k) + vec3(0.04, 0.06, 0.1) * smoothstep(0.2, -0.8, w);
	// the energy
	float lv = level;
	float as = abs(s);
	float on = (1.0 - smoothstep(lv - 0.015, lv + 0.015, as)) * step(0.001, lv);
	vec4 n1 = textureLod(noise, vec2(along * 0.35 - t * 0.05, w * 0.18 + t * 0.013), 2.0);
	vec4 n2 = textureLod(noise, vec2(along * 0.9 + t * 0.21, w * 0.4 - t * 0.07), 1.0);
	float core = exp(-pow(w / (0.28 + 0.08 * n1.r), 2.0)) * (0.75 + 0.35 * n2.g);
	float wave = 0.5 + 0.5 * sin(along * 7.0 - t * 2.2 + n1.g * 4.0);
	vec2 hx = vec2(along * 9.0, w * 3.2 + along * 4.5);
	float hex = smoothstep(0.42, 0.5, abs(fract(hx.x) - 0.5) + abs(fract(hx.y) - 0.5) * 0.6) * 0.12;
	vec3 field = mix(DEEP, FIELD, round_k * (0.55 + 0.25 * wave)) + FIELD * hex;
	// arcs: thin bright lines wandering across the tube, each lit for a moment
	float arcs = 0.0;
	for (int k = 0; k < 3; k++) {
		float fk = float(k);
		float cell = floor(t * (0.9 + 0.3 * fk) + fk * 3.1);
		float lit = step(0.55, hash(cell + fk * 17.0));
		float y = 0.7 * sin(along * (9.0 + 4.0 * fk) + t * (3.0 + fk) + hash(cell) * 6.28);
		arcs += lit * smoothstep(0.12, 0.0, abs(w - y)) * (0.6 + 0.4 * n2.b);
	}
	vec3 energy = field * (0.75 + 0.25 * n1.b) + CORE * core * 1.1 + vec3(0.7, 0.9, 1.0) * arcs * 0.7;
	// the front edges: a bright crest at |s| = level
	float front = exp(-pow((as - lv) * span * radius / 0.06, 2.0)) * step(0.001, lv);
	energy += CORE * front * 1.3 * round_k;
	// refilling: a pulse running out from the top to the fronts
	float pulse = fract(t * 0.9);
	energy += FIELD * rising * exp(-pow((as - pulse * lv) * 8.0, 2.0)) * 0.8;
	// low: red-orange and a stutter
	float stut = step(0.5, hash(floor(t * 14.0))) * low;
	energy = mix(energy, WARN * (0.55 + 0.9 * core), clamp(low * 1.4, 0.0, 1.0)) * (1.0 - 0.5 * stut);
	c = mix(c, energy, on * (0.85 + 0.15 * round_k));
	// a hit: a flash, a ripple running back from each front, and the ghost of what was lost
	float lost = step(lv, as) * (1.0 - step(ghost, as));
	c += vec3(0.6, 0.75, 0.9) * lost * 0.28 * round_k;
	float rip = exp(-pow((as - (lv - (1.0 - hit) * 0.5)) * 10.0, 2.0)) * hit;
	c += vec3(0.5, 0.75, 1.0) * (hit * 0.1 * on + rip * 0.5 * on);
	// full: one soft blue-white glint running along the arc, cap to cap
	float gpos = mix(-1.15, 1.15, 1.0 - full_k);
	c += vec3(0.7, 0.88, 1.0) * full_k * 3.0 * round_k * exp(-pow((s - gpos) * span * radius / 0.16, 2.0));
	// broken: a jagged burst, torn into shards along the tube, white turning red as it goes out; then dark glass, a
	// dying flicker and red glowing at the caps
	float shard = step(0.45, textureLod(noise, vec2(along * 0.7 + floor(burst * 6.0) * 0.23, w * 0.12), 0.0).r);
	c += mix(vec3(1.0, 0.15, 0.05), vec3(1.0, 0.95, 0.9), burst * burst) * burst * (0.35 + 1.2 * shard) * round_k;
	float flick = step(0.82, hash(floor(t * 11.0))) * 0.35 * (1.0 - burst);
	c += FIELD * dead * flick * core * exp(-as * 2.0);
	c += vec3(1.0, 0.12, 0.04) * dead * smoothstep(0.55, 1.0, as) * (0.6 + 0.3 * sin(t * 5.0)) * round_k;
	// the front glass: a highlight along the upper side, pale rims
	c += vec3(0.75, 0.85, 1.0) * exp(-pow((w - 0.5) / 0.12, 2.0)) * 0.22;
	c = mix(c, vec3(0.75, 0.82, 0.9), smoothstep(0.78, 0.97, aw) * 0.45);
	COLOR = vec4(c, inside);
}
