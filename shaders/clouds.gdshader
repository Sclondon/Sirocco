shader_type spatial;
// Every planet's cloud layer (one shared program): a shell floating above the ground, drawn twice per planet (the
// deck and, a little higher, its thicker tops) so the clouds have height you can fly through. After Atlas's weather
// (globe.gdshader): drifting cloud cover, and storms that wind round a clear eye, turning anticlockwise north of
// the equator and clockwise south, drifting west. Colour and shapes are baked (the planet's _clouds.png density,
// the shared storm.png); only the drift, the storms' turning and the sunlight are worked out here.
// cull_disabled: from under the deck you see its underside. Unshaded: lit by hand from the planet's own star.
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

uniform sampler2D clouds : hint_default_black, filter_linear_mipmap, repeat_enable; // the planet's cloud density
uniform sampler2D storm : hint_default_black, filter_linear_mipmap; // one storm from above; the middle is the eye
uniform sampler2D detail : hint_default_white, filter_linear_mipmap, repeat_enable; // small tiling wisps, shared
uniform float detail_scale = 28.0; // how many times the wisps repeat round the planet
uniform float grain = 1.0; // how much the wisps break the cover up (low for smooth decks: Venus, Titan)
uniform float softness = 0.34; // how gradual the cloud edges are (wider = softer, more see-through)
uniform float cover = 0.3; // 0 clear .. 1 overcast
uniform float layer = 0.0; // 0 the deck .. 1 the tops (only the thickest cloud reaches up there)
uniform vec3 color : source_color = vec3(1.0);
uniform float opacity = 0.9;
uniform float speed = 0.004; // turns of the map a second (the same drift the ground's cloud shadows use)
uniform vec3 sun_pos; // the star, in world space
uniform vec3 sun_color : source_color = vec3(1.0);
uniform float night = 0.35; // how much light the dark side keeps
// each storm: latitude and longitude (radians), size (radians of arc), how fast it drifts west (radians a second)
uniform int storm_count = 0;
uniform vec4 storms[4];
uniform float storm_spin = 0.15; // how fast the storms turn, radians a second

varying vec3 dir; // from the planet's centre, in its own space
varying vec3 world_n;
varying vec3 wpos;

void vertex() {
	dir = normalize(VERTEX);
	world_n = normalize((MODEL_MATRIX * vec4(VERTEX, 0.0)).xyz);
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// x: the storm's cloud here, y: how far its clear ring reaches here (1 inside .. 0 beyond it)
vec2 storm_at(vec3 p, vec4 s, float i) {
	float lon = s.y - TIME * s.w;
	vec3 c = vec3(cos(s.x) * sin(lon), sin(s.x), cos(s.x) * cos(lon));
	float d = acos(clamp(dot(p, c), -1.0, 1.0)) / s.z;
	if (d > 1.3) {
		return vec2(0.0);
	}
	vec3 east = normalize(cross(vec3(0.0, 1.0, 0.0), c) + vec3(0.0001, 0.0, 0.0));
	vec3 north = cross(c, east);
	float spin = s.x >= 0.0 ? 1.0 : -1.0;
	float a = atan(dot(p, north), dot(p, east)) * spin + TIME * storm_spin * (1.0 + 0.3 * i);
	vec2 uv = vec2(cos(a), sin(a)) * d * 0.5 + 0.5;
	float v = d < 1.0 ? texture(storm, uv).r : 0.0;
	// the storm sweeps the sky round it clear, so it stands out as one system
	return vec2(v, smoothstep(1.3, 0.8, d));
}

void fragment() {
	// from outside the shell, its far side (the underside, unlit) only showed as a dark rim past the planet's limb
	if (!FRONT_FACING && length(CAMERA_POSITION_WORLD - NODE_POSITION_WORLD) > length(wpos - NODE_POSITION_WORLD)) {
		discard;
	}
	float t = TIME * speed;
	float d1 = texture(clouds, UV + vec2(t, 0.0)).r;
	float d2 = texture(clouds, UV + vec2(-t * 0.6 + 0.37, 0.0)).r;
	float base = mix(d1, d2, 0.4);
	// wisps: the shared detail tile at two sizes, drifting with the clouds, fray the edges and break up the middles
	vec2 duv = (UV + vec2(t * 1.3, 0.0)) * vec2(detail_scale, detail_scale * 0.5);
	float w = texture(detail, duv).r * 0.6 + texture(detail, duv * 2.7 + vec2(0.31, 0.17)).r * 0.4;
	// near the poles the map's columns pinch together and the wisps would streak: read them flat from above there
	float polar = smoothstep(0.72, 0.9, abs(dir.y));
	if (polar > 0.0) {
		float wp = texture(detail, dir.xz * detail_scale * 0.16 + 0.5).r;
		w = mix(w, wp, polar);
	}
	w = mix(0.5, w, grain);
	float lo = 1.0 - cover + layer * 0.18 * grain;
	float f = base + (w - 0.5) * 0.45;
	// centred on the old hard edge, so softening keeps the same amount of cloud
	float c = smoothstep(lo - softness * 0.5, lo + softness * 0.5, f);
	float thick = smoothstep(lo - softness * 0.2, lo + softness * 1.6, f); // how deep into a cloud: shades its body
	for (int i = 0; i < 4; i++) {
		if (i >= storm_count) {
			break;
		}
		vec2 s = storm_at(dir, storms[i], float(i));
		float sf = s.x + (w - 0.5) * 0.3;
		float sc = smoothstep(0.12 + layer * 0.3, 0.12 + layer * 0.3 + softness * 1.4, sf);
		c = max(c * (1.0 - s.y), sc);
		thick = max(thick * (1.0 - s.y), sc * smoothstep(0.2, 0.9, sf));
	}
	// sunlit side bright, the far side dim
	vec3 sun_dir = normalize(sun_pos - NODE_POSITION_WORLD);
	float ndl = dot(world_n, sun_dir);
	float day = smoothstep(-0.2, 0.35, ndl);
	vec3 lit = mix(vec3(night), sun_color * mix(0.85, 1.05, layer), day);
	// thin wisps greyer and see-through, deep bodies bright with puffs in them: reads as weather with depth
	float shade = mix(0.62, 1.08, thick) * (0.88 + 0.24 * w);
	ALBEDO = color * lit * shade;
	// fade out right by the camera, so flying through doesn't put a blurred wall over the view
	float near = smoothstep(2.0, 14.0, length(VERTEX));
	ALPHA = clamp(c * opacity * near, 0.0, 1.0);
}
