// The galaxy, and the ship's wake through it (the user, 2026-12-20: "The jump drive shouldnt be a tunnel but a wake
// like the boats in gulp", then "The wake should be left in like the galaxy soup medium"). The one shader for the
// effect: the galaxy's stars and its haze layers (scripts/galaxy.gd, two MultiMeshes, two materials of this shader)
// draw with it instead of StandardMaterials, so the medium itself parts behind the ship like water behind a boat.
//
// Galaxy.stir() keeps a trail of the ship's recent places. Each place sends out a ring at `wave_speed` and leaves a
// trough where the ship passed. When the ship outruns its rings (folding) their envelope is a V, as a boat outruns
// its waves; going slower they spread as plain rings. Near the top of the cloud (falling off with depth):
// Since the user's "the wake needs to look more like a distortion in space time rather than white stuff" (2026-12-22)
// the wake gives no light of its own: it BENDS what is there, as a lens.
//   stars (mode 0): billboards as before, pushed out of the trough and outward by passing rings, and stretched
//     into short streaks along the push (barely brightened);
//   haze (mode 1): flat layers whose picture is read displaced by the same push, so the arms and clouds seen
//     through the wake slide and ripple aside (no glow, no thinning);
//   ribbon (mode 2): the wake as the play camera sees it coming off the ship: a strip laid along the trail from
//     just under the engines down into the soup (Galaxy._build_ribbon), widening into a V behind. It is a bow wave's
//     height field (a trough down the middle, a ridge along each crest, small ripples between), and its slope
//     shifts what the ribbon draws: faint dust and filaments of the medium, laid in the world, so over dark space
//     there is still something to see bent (dragged, stretched and bunched along the ridges), plus a thin glint on
//     each crest split blue on its inner side and warm on its outer. UV.x across, UV.y world units behind the ship,
//     COLOR.a its fade, COLOR.r the edge fade, COLOR.gb the across direction in the world (0..1 for -1..1).
//     (Why not read the drawn screen and shift it: Godot copies the screen before transparent things are drawn, and
//     the whole galaxy is additive, so a screen read would bend only the sky and blank the haze under the wake;
//     it would also cost a full-screen copy each frame while folding. Bending in the galaxy's own shader costs
//     nothing extra. The bright foam look is retired in scripts/fx/retired/wake_foam_v1.gdshader.txt.)
// It all settles back as the trail ages. Places outside the trail's box skip the loop, so only the part of the galaxy
// near the ship pays for it. Colour is the baked textures' and the instance colours'.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, fog_disabled, shadows_disabled;

const int MAX_TRAIL = 64;

uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform int mode = 0;                 // 0 the star billboards, 1 the flat haze layers, 2 the wake ribbon
uniform float bright = 1.0;           // 0 gone, 1 as baked (dev panel "galaxy brightness")
uniform int trail_count = 0;
uniform vec4 trail[MAX_TRAIL];        // x, z of a place the ship passed; its age (s); its strength (speed share)
uniform vec4 box = vec4(0.0);         // min x, min z, max x, max z of the trail and its rings
uniform float top_y = 0.0;            // the galaxy's top surface in the world
uniform float reach_depth = 260.0;    // nothing deeper than this below the top is stirred
uniform float depth_fall = 90.0;      // the stir falls to a third about this deep (the cloud is squashed to ~150)
uniform float wave_speed = 140.0;     // how fast the rings spread (world units a second)
uniform float ring_width = 50.0;
uniform float trough_width = 110.0;   // half-width of the churned lane right behind the engines
uniform float settle = 5.0;           // seconds for the disturbance to fall to a third
uniform float push = 70.0;            // how far the stars are pushed (world units, at full strength)
uniform float glow_gain = 0.35;       // stirred stars brighten this much (was 2.5 with the foam look)
uniform float stretch_k = 2.2;        // stirred stars are drawn this many times longer along the push, per unit of it
uniform float haze_bend = 1.0;        // how far the haze picture is shifted, as a share of the stars' push
uniform float haze_size = 10200.0;    // the haze plane's side in its own units (Galaxy: HAZE_HALF x 2)
uniform float clear = 0.4;            // retired with the foam look (unused)
uniform vec3 tint = vec3(0.45, 0.8, 1.0); // retired with the foam look (unused)
uniform float lens = 9.0;             // the ribbon: how far its slope shifts the medium (world units at slope 1)
uniform float dust_gain = 1.0;        // the ribbon: brightness of the medium's dust and filaments
uniform float glint_gain = 1.0;       // the ribbon: brightness of the crests' thin split glint
uniform vec3 dust_col = vec3(0.55, 0.62, 0.95); // the medium's dust: a cool dim violet-blue, never white
uniform float ribbon_base = 8.0;      // the ribbon's half-width at the stern, its growth per unit behind and its
uniform float ribbon_spread = 180.0;  // widest: Galaxy sets these from its RIBBON_ numbers
uniform float ribbon_wide = 230.0;
uniform float ribbon_strength = 1.0; // the ribbon's brightness (the dev panel's wake strength)
uniform float foam = 0.025;           // how bright the churned lane and the crests glow in the haze
uniform vec2 near_fade = vec2(30.0, 160.0); // bulge stars above the galaxy top closer to the camera than x are gone, full past y (they rise round the ships)

varying float v_stir;
varying vec3 v_world;
varying float v_tw; // stars: this frame's twinkle (a brightness factor near 1)
varying vec4 v_axes; // haze: the plane's own x and z axes in the world (xz), to turn a world shift into a picture shift

float hash1(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

vec2 hash2(vec2 p) {
	return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453);
}

// One layer of the medium's dust: a point in some cells (`fill` of them), radius r, drawn longer by `st` along `dir`.
// Kept at least a pixel wide (px: world units a pixel), dimmed to match, and gone where the cells shrink under a few
// pixels, so it never shimmers far back.
float dust(vec2 p, float cell, float r, float fill, vec2 dir, float st, float px) {
	vec2 c = floor(p / cell);
	float pick = hash1(c + 17.0);
	if (pick > fill) {
		return 0.0;
	}
	vec2 d = p - (c + 0.15 + 0.7 * hash2(c)) * cell;
	float par = dot(d, dir) / (1.0 + st);
	vec2 perp = d - dir * dot(d, dir);
	float dist = sqrt(dot(perp, perp) + par * par);
	float rr = max(r, px * 1.5);
	float b = 1.0 - smoothstep(rr * 0.3, rr, dist);
	b *= 0.4 + 0.6 * hash1(c + 3.0);
	return b * (1.0 - smoothstep(cell * 0.12, cell * 0.3, px));
}

// The trail's pull on a point: shove (away from the trough and the rings), and how much trough and ring are there.
void stir_at(vec2 p, float k, out vec2 shove, out float trough_sum, out float ring_sum) {
	shove = vec2(0.0);
	trough_sum = 0.0;
	ring_sum = 0.0;
	for (int i = 0; i < MAX_TRAIL; i++) {
		if (i >= trail_count) {
			break;
		}
		vec4 t = trail[i];
		vec2 d = p - t.xy;
		float r = length(d) + 0.001;
		float fade = t.w * exp(-t.z / settle) * k;
		float ring = exp(-pow((r - wave_speed * t.z) / ring_width, 2.0)) * 0.6 * fade;
		float trough = exp(-pow(r / trough_width, 2.0)) * exp(-t.z / (settle * 0.5)) * fade;
		shove += d / r * (ring + trough);
		trough_sum += trough;
		ring_sum += ring;
	}
}

bool in_box(vec3 w) {
	return trail_count > 0 && top_y - w.y < reach_depth && w.x > box.x && w.x < box.z && w.z > box.y && w.z < box.w;
}

void vertex() {
	v_stir = 0.0;
	v_tw = 1.0;
	v_axes = vec4(MODEL_MATRIX[0].xz, MODEL_MATRIX[2].xz);
	if (mode != 0) {
		v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	} else {
		// a billboard, as the StandardMaterial drew it (keep scale: the instance's size)
		vec3 wp = MODEL_MATRIX[3].xyz;
		float s = length(MODEL_MATRIX[0].xyz);
		vec3 off = vec3(0.0);
		vec3 br = INV_VIEW_MATRIX[0].xyz;
		vec3 bu = INV_VIEW_MATRIX[1].xyz;
		if (in_box(wp)) {
			vec2 shove;
			float tr;
			float rg;
			stir_at(wp.xz, min(exp(-(top_y - wp.y) / depth_fall), 1.0), shove, tr, rg); // the bulge above the top: full stir, no more
			// a little sideways swirl, so the soup looks stirred rather than just shoved
			vec2 swirl = vec2(-shove.y, shove.x) * 0.25;
			off = vec3(shove.x + swirl.x, -length(shove) * 0.4, shove.y + swirl.y) * push;
			v_stir = min(tr * 0.6 + rg, 3.0);
			// stretched along the push, as a lens draws a point it bends: the quad's sides lengthened along that way
			float st = min(length(shove) * stretch_k, 4.0);
			if (st > 0.01) {
				vec3 sd = normalize(vec3(shove.x + swirl.x, 0.0, shove.y + swirl.y));
				br += sd * dot(br, sd) * st;
				bu += sd * dot(bu, sd) * st;
			}
		}
		v_world = wp;
		// twinkle (the user, 2026-12-22: "the ambient stars that make up the milky way should sublty twinkle"): each
		// star breathes on its own clock and speed from a hash of its place (so neighbours never change together); one
		// in about twenty-five also sparkles now and then. Rates are whole cycles an hour, so Godot's hourly TIME wrap
		// lands on the same frame. Big stars and puffs, near stars and the far map view (many stars to a pixel) change
		// least.
		vec2 hs = hash2(wp.xz * 0.37 + wp.y * 0.11);
		float h3 = hash1(wp.xz * 0.53 - wp.y * 0.07);
		float cyc = floor(240.0 + hs.x * 600.0) * 6.2832 / 3600.0; // 240-840 cycles an hour: a breath every 4-15 s
		float breath = 0.07 * sin(TIME * cyc + hs.y * 6.2832) + 0.04 * sin(TIME * cyc * 2.0 + h3 * 6.2832);
		float spark = 0.0;
		if (h3 < 0.04) {
			float sc = floor(40.0 + hs.y * 80.0) * 6.2832 / 3600.0; // a sparkle every 30-90 s
			spark = 0.55 * pow(max(sin(TIME * sc + hs.x * 6.2832), 0.0), 40.0);
		}
		float cam_d = length(wp - CAMERA_POSITION_WORLD);
		float calm = (1.0 - smoothstep(12.0, 32.0, s)) * smoothstep(40.0, 200.0, cam_d) * (1.0 - smoothstep(5000.0, 10000.0, cam_d));
		v_tw = 1.0 + (breath + spark) * calm;
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(br, 0.0), vec4(bu, 0.0), INV_VIEW_MATRIX[2], vec4(wp + off, 1.0));
		MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(s, 0.0, 0.0, 0.0), vec4(0.0, s, 0.0, 0.0), vec4(0.0, 0.0, s, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
		MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	}
}

void fragment() {
	if (mode == 2) {
		float x = UV.x * 2.0 - 1.0; // -1 .. 1 across, + toward COLOR.gb's side
		float back = UV.y;
		vec2 w = v_world.xz; // world place: the medium stays where it is; the wake only bends it
		vec2 side = normalize(COLOR.gb * 2.0 - 1.0 + vec2(0.0001));
		vec2 along = vec2(side.y, -side.x); // the ship's heading where this section was laid
		// widths in world units, growing behind (Galaxy._build_ribbon's own sum)
		float hw = ribbon_base + ribbon_wide * (1.0 - exp(-back / ribbon_spread));
		float ax = abs(x) * hw;
		float crest = 0.74 * hw;
		// the bow wave's height and its slope across (per world unit): a ridge on each crest, a trough down the middle,
		// and feathered ripples between that run back at an angle, as behind a boat
		float rw = 3.0 + back * 0.06;
		float q = (ax - crest) / rw;
		float ridge = exp(-q * q);
		float d_ridge = -2.0 * q / rw * ridge;
		float tw = 0.3 * hw + 3.0;
		float tq = ax / tw;
		float d_trough = 0.5 * 2.0 * tq / tw * exp(-tq * tq);
		float kr = 6.2832 / (7.0 + back * 0.05);
		float env = smoothstep(0.1 * crest, 0.45 * crest, ax) * (1.0 - smoothstep(crest - 2.0 * rw, crest - 0.5 * rw, ax));
		float d_rip = -0.45 * kr * cos(kr * (crest - ax) - back * 0.09) * env;
		float slope = (d_ridge + d_trough + d_rip) * sign(x);
		float start = smoothstep(0.0, 10.0, back); // from just behind the engines
		float edge = smoothstep(0.0, 1.0, COLOR.r); // fades to where the side really ends (Galaxy: 0 there, 1 well inside)
		float a = COLOR.a * start * edge * ribbon_strength;
		float amp = a * (0.35 + 0.65 * exp(-back / 350.0)); // strongest by the ship, settling back to flat behind
		// the medium seen through it: read from where the wave pushed it from (across by the slope, and dragged back
		// a little along the ridges)
		vec2 shift = side * slope * lens * amp + along * ridge * amp * 4.0;
		vec2 pw = w - shift;
		float px = max(length(fwidth(w)) * 0.7, 0.0001);
		float st = clamp(abs(slope) * lens * amp * 0.7, 0.0, 4.0); // stretched across where it bends hardest
		float dst = dust(pw, 2.6, 0.1, 0.85, side, st, px) + 0.8 * dust(pw + vec2(31.0, 17.0), 6.0, 0.2, 0.6, side, st, px)
			+ 0.6 * dust(pw + vec2(-13.0, 57.0), 15.0, 0.38, 0.6, side, st, px);
		// (contour filaments of the wisp texture were tried here: they read as cracked ice, so the dust carries it)
		// seen most where space is strained: along the ridges and where the slope is steep; past the crests space is
		// barely disturbed, so it fades out softly toward the ribbon's outer edge (no rim where the dust stops)
		float strain = 0.45 + 2.0 * ridge + min(abs(slope) * lens * 0.5, 1.6);
		float outer = 1.0 - smoothstep(crest - rw, mix(crest, hw, 0.8), ax);
		vec3 medium = dust_col * min(dst * strain, 1.6) * 0.65 * outer * amp * dust_gain;
		// the crests' glint: thin (at least about a pixel), broken, split blue inside and warm outside
		float th = max(0.35 + back * 0.01, px * 1.3);
		float gb = exp(-pow((ax - (crest - th * 0.9)) / th, 2.0));
		float gw = exp(-pow((ax - (crest + th * 0.9)) / th, 2.0));
		float brk = smoothstep(0.25, 0.7, texture(tex, w * 0.035).r);
		float gl = 0.6 * amp * glint_gain * brk / (1.0 + back * 0.004);
		ALBEDO = medium + (vec3(0.3, 0.5, 1.0) * gb + vec3(1.0, 0.62, 0.32) * gw) * gl;
	} else {
		vec2 uv = UV;
		if (mode == 1 && in_box(v_world)) {
			vec2 shove;
			float tr;
			float rg;
			stir_at(v_world.xz, exp(-(top_y - v_world.y) / depth_fall), shove, tr, rg);
			// the picture read from where the wake pushed it from (the stars' push and swirl, turned into the plane's
			// own picture units), so the haze slides and ripples aside rather than glowing
			vec2 o = (shove + vec2(-shove.y, shove.x) * 0.25) * push * haze_bend;
			uv -= inverse(mat2(v_axes.xy, v_axes.zw)) * o / haze_size;
		}
		vec3 g = texture(tex, uv).rgb;
		vec3 c = COLOR.rgb * g;
		if (mode == 0) {
			c = c * (1.0 + v_stir * glow_gain) * v_tw;
			if (v_world.y > top_y) { // only the bulge above the top: the disc under the ships stays as it was
				c *= smoothstep(near_fade.x, near_fade.y, length(v_world - CAMERA_POSITION_WORLD));
			}
		}
		ALBEDO = c * bright;
	}
}
