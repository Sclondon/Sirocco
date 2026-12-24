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
// The wake as the play camera sees it coming off the ship is WakeLens (scripts/fx/wake_lens.gd), which bends the
// finished picture. (Its ribbon drew here as mode 2, dust and a blue and warm line on each crest, until 2026-12-23.
// The bright foam look before that is retired in scripts/fx/retired/wake_foam_v1.gdshader.txt.)
// It all settles back as the trail ages. Places outside the trail's box skip the loop, so only the part of the galaxy
// near the ship pays for it. Colour is the baked textures' and the instance colours'.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, fog_disabled, shadows_disabled;

const int MAX_TRAIL = 64;

uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform int mode = 0;                 // 0 the star billboards, 1 the flat haze layers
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
		// each one turned by a hash of its place (not mirrored: that would flip the quad's winding and cull it): the
		// destinations' nebula puffs and the galaxy's clumps share one puff picture, and drawn all the same way up a
		// column of them read as a chain of identical rings (the Eagle's pillars); round stars look the same either way
		float ang = hash1(wp.xz * 0.71 + wp.y * 0.29) * 6.2832;
		vec3 r0 = br * cos(ang) + bu * sin(ang);
		bu = -br * sin(ang) + bu * cos(ang);
		br = r0;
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
