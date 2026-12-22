shader_type spatial;
// Every planet's surface (one shared program; each planet has its own baked maps and numbers, from its "look"
// in Data.PLANETS). Colour comes from the baked map; only what moves or answers the sun is worked out here:
// the cloud shadows, the shine or glow of liquid, and the atmosphere's haze toward the lit limb. The clouds
// themselves float above, a shell of their own (clouds.gdshader); here only their shadows, a little offset.

// The scene's ambient light is off for planets (it is warm, for the ships, and turned pale ice tan and grey on the
// night side): a dim fill in the planet's own colours, a little toward its star's, stands in for it.
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_lambert, specular_schlick_ggx, ambient_light_disabled;

uniform sampler2D surface : source_color, filter_linear_mipmap, repeat_enable; // rgb colour, a = 1 - 0.9 x liquid
uniform sampler2D clouds : hint_default_black, filter_linear_mipmap, repeat_enable; // cloud density
uniform float cloud_cover = 0.0; // 0 none .. 1 overcast
uniform float cloud_speed = 0.004; // turns of the map a second
uniform float land_rough = 0.95;
uniform float liquid_rough = 0.3;
uniform float liquid_shine = 1.0; // the sun's glint on liquid (0 for lava)
uniform vec3 liquid_glow : source_color = vec3(0.0); // lava: glows by itself
uniform float glow_power = 0.0;
uniform vec3 atmo_color : source_color = vec3(0.0);
uniform float atmo_strength = 0.0;
uniform vec3 sun_pos; // the star, in world space
uniform vec3 sun_color : source_color = vec3(1.0);
uniform float night_fill = 0.4; // how much of its own colour the dark side keeps
uniform float night_air = 0.3; // how much of the air's rim the dark side keeps

void fragment() {
	vec4 s = texture(surface, UV);
	float liquid = clamp((1.0 - s.a) / 0.9, 0.0, 1.0); // baked as alpha 1 dry .. 0.1 all liquid (never 0: see the bake)
	// the cloud layer's shadow: the same two drifting copies of the cloud map the shell draws, a little off
	float shadow = 0.0;
	if (cloud_cover > 0.0) {
		float t = TIME * cloud_speed;
		float e1 = texture(clouds, UV + vec2(t - 0.006, 0.006)).r;
		float e2 = texture(clouds, UV + vec2(-t * 0.6 + 0.364, 0.006)).r;
		float lo = 1.0 - cloud_cover;
		shadow = smoothstep(lo, lo + 0.3, mix(e1, e2, 0.4));
	}
	vec3 ground = s.rgb * (1.0 - 0.5 * shadow);
	vec3 V = VIEW;
	vec3 L = normalize((VIEW_MATRIX * vec4(sun_pos, 1.0)).xyz - VERTEX);
	float ndl = dot(NORMAL, L);
	float day = smoothstep(-0.25, 0.4, ndl);
	float rim = pow(1.0 - clamp(dot(NORMAL, V), 0.0, 1.0), 2.5);
	float wet = liquid * (1.0 - 0.7 * shadow); // no glint under a cloud
	ALBEDO = ground;
	ALBEDO = mix(ALBEDO, atmo_color, clamp(atmo_strength * 0.12, 0.0, 0.3));
	ROUGHNESS = mix(land_rough, liquid_rough, wet);
	SPECULAR = mix(0.2, 0.6, wet);
	// the sun's glint on seas and glass, and lava glowing through the clouds
	vec3 H = normalize(L + V);
	float glint = pow(max(dot(NORMAL, H), 0.0), 260.0) * step(0.0, ndl); // a small sharp sun glint
	EMISSION = sun_color * glint * wet * liquid_shine * 2.2;
	EMISSION += liquid_glow * glow_power * liquid * (1.0 - 0.5 * shadow);
	// the air: a haze toward the limb on the lit side
	EMISSION += atmo_color * atmo_strength * rim * mix(night_air, 1.0, day);
	EMISSION += ALBEDO * night_fill * mix(vec3(1.0), sun_color, 0.35) * (1.0 - day * 0.7);
}
