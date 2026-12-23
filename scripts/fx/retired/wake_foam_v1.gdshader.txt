// The galaxy, and the ship's wake through it (the user, 2026-12-20: "The jump drive shouldnt be a tunnel but a wake
// like the boats in gulp", then "The wake should be left in like the galaxy soup medium"). The one shader for the
// effect: the galaxy's stars and its haze layers (scripts/galaxy.gd, two MultiMeshes, two materials of this shader)
// draw with it instead of StandardMaterials, so the medium itself parts behind the ship like water behind a boat.
//
// Galaxy.stir() keeps a trail of the ship's recent places. Each place sends out a ring at `wave_speed` and leaves a
// trough where the ship passed. When the ship outruns its rings (folding) their envelope is a V, as a boat outruns
// its waves; going slower they spread as plain rings. Near the top of the cloud (falling off with depth):
//   stars (mode 0): billboards as before, pushed out of the trough and outward by passing rings, brightened
//     and tinted while stirred;
//   haze (mode 1): flat layers, thinned in the trough (a dark lane where the soup was pushed aside, with stars
//     below showing through), lit along the rings' crests and the trough's edges.
//   ribbon (mode 2): the wake as the play camera sees it coming off the ship (the user: "its just a glow on the
//     bottom of the screen, should be coming off the ship"): a strip laid along the trail from just under the
//     engines down into the soup (Galaxy._build_ribbon), widening into a V behind; a white-hot churn down the middle
//     and two bright crests at its edges. UV.x across, UV.y world units behind the ship, COLOR.a its fade.
// It all settles back as the trail ages. Places outside the trail's box skip the loop, so only the part of the galaxy
// near the ship pays for it. Colour is the baked textures' and the instance colours'; `tint` is the stirred light.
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
uniform float glow_gain = 2.5;        // stirred stars and ring crests brighten this much
uniform float clear = 0.4;            // how much of the haze the trough pushes aside (0 none, 1 all)
uniform vec3 tint = vec3(0.45, 0.8, 1.0); // the light of stirred soup (the wake's colour)
uniform float ribbon_base = 8.0;      // the ribbon's half-width at the stern, its growth per unit behind and its
uniform float ribbon_spread = 180.0;  // widest: Galaxy sets these from its RIBBON_ numbers
uniform float ribbon_wide = 230.0;
uniform float ribbon_strength = 1.0; // the ribbon's brightness (the dev panel's wake strength)
uniform float foam = 0.025;           // how bright the churned lane and the crests glow in the haze
uniform vec2 near_fade = vec2(30.0, 160.0); // bulge stars above the galaxy top closer to the camera than x are gone, full past y (they rise round the ships)

varying float v_stir;
varying vec3 v_world;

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
	if (mode != 0) {
		v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	} else {
		// a billboard, as the StandardMaterial drew it (keep scale: the instance's size)
		vec3 wp = MODEL_MATRIX[3].xyz;
		float s = length(MODEL_MATRIX[0].xyz);
		vec3 off = vec3(0.0);
		if (in_box(wp)) {
			vec2 shove;
			float tr;
			float rg;
			stir_at(wp.xz, min(exp(-(top_y - wp.y) / depth_fall), 1.0), shove, tr, rg); // the bulge above the top: full stir, no more
			// a little sideways swirl, so the soup looks stirred rather than just shoved
			vec2 swirl = vec2(-shove.y, shove.x) * 0.25;
			off = vec3(shove.x + swirl.x, -length(shove) * 0.4, shove.y + swirl.y) * push;
			v_stir = min(tr * 0.6 + rg, 3.0);
		}
		v_world = wp;
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], vec4(wp + off, 1.0));
		MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(s, 0.0, 0.0, 0.0), vec4(0.0, s, 0.0, 0.0), vec4(0.0, 0.0, s, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
		MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	}
}

void fragment() {
	if (mode == 2) {
		float ax = abs(UV.x * 2.0 - 1.0); // 0 down the middle, 1 at the outer edge
		float back = UV.y;
		vec2 w = v_world.xz; // world place: the foam's pattern stays where it was left, as foam does
		// foam: the shared cloud wisp texture (tex, set by Galaxy) read at two sizes drifting apart, so it swirls
		// slowly in place; no pattern tied to the strip (that drew kinked chevrons)
		float f1 = texture(tex, w * 0.0045 + vec2(TIME * 0.011, -TIME * 0.007)).r;
		float f2 = texture(tex, w * 0.011 + vec2(-TIME * 0.019, TIME * 0.013)).r;
		float foam_n = smoothstep(0.12, 0.55, f1 * f2 * 2.2);
		// widths in world units, growing behind: thin and sharp near the ship, broad and soft far back. The
		// half-width is Galaxy._build_ribbon's own sum.
		float hw = ribbon_base + ribbon_wide * (1.0 - exp(-back / ribbon_spread));
		float across = ax * hw;
		float crest = 0.74 * hw;
		float arm_w = 3.0 + back * 0.07; // spreading behind...
		float arm = exp(-pow((across - crest) / arm_w, 2.0)) * 3.0 / (3.0 + back * 0.012); // ...and dimming as it does, so the arms dissolve instead of narrowing to blades
		float arm_wide = exp(-pow((across - crest) / (arm_w * 1.8), 2.0)); // the foam spilling off each crest
		float churn_w = 2.5 + back * 0.1;
		float churn = exp(-pow(across / churn_w, 2.0)) * (0.4 + 0.6 * exp(-back / 450.0));
		float churn_wide = exp(-pow(across / (churn_w * 2.0), 2.0));
		float inside = 1.0 - smoothstep(0.6, 0.95, ax); // the stirred soup between the arms
		float foam_amt = (arm_wide * 0.35 + churn_wide * 0.3 + inside * 0.05) * foam_n;
		float start = smoothstep(0.0, 10.0, back); // from just behind the engines
		float edge = smoothstep(0.0, 1.0, COLOR.r); // fades to where the side really ends (Galaxy: 0 there, 1 well inside)
		// where it is fading (low COLOR.a: old, or the ends of a fold) the foam breaks the fade up, so it ends unevenly
		float strength = COLOR.a * mix(1.0, 0.35 + 1.3 * foam_n, 1.0 - COLOR.a);
		float a = strength * start * edge * ribbon_strength;
		ALBEDO = (tint * (arm * (0.9 + 0.6 * foam_n) + churn * 0.45 + foam_amt * 0.5)
			+ vec3(0.9, 0.97, 1.0) * churn * 0.18) * a;
	} else {
		vec3 g = texture(tex, UV).rgb;
		vec3 c = COLOR.rgb * g;
		if (mode == 1) {
			if (in_box(v_world)) {
				vec2 shove;
				float tr;
				float rg;
				stir_at(v_world.xz, exp(-(top_y - v_world.y) / depth_fall), shove, tr, rg);
				float lane = clamp(tr * 0.5, 0.0, 1.0);
				// the lane's edges, where the pushed soup piles up, and the ring crests light up
				float rim = clamp(length(shove) - tr * 0.5, 0.0, 2.0);
				// the soup thins where it was pushed aside, and the churn glows in the wake's light: brightest right
				// behind the engines, along the lane's edges and the rings' crests
				c = c * (1.0 - lane * clear) * (1.0 + rim * glow_gain * 0.3) + tint * foam * (min(tr, 2.0) * 0.7 + rim + rg);
			}
		} else {
			c = c * (1.0 + v_stir * glow_gain) + tint * g * v_stir * 0.35;
			if (v_world.y > top_y) { // only the bulge above the top: the disc under the ships stays as it was
				c *= smoothstep(near_fade.x, near_fade.y, length(v_world - CAMERA_POSITION_WORLD));
			}
		}
		ALBEDO = c * bright;
	}
}
