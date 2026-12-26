// The archive's planet: its surface map in full colour, lit from the upper left, with the
// terminal's touches only: a warm rim, faint wide scan bands, the cyan scan line and the build-up
// (form 0..1 rises from the bottom; unform 0..1 clears from the top).
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_opaque;

uniform sampler2D surface : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 light_dir = vec3(-0.55, 0.5, 0.67);
uniform vec4 rim_col : source_color = vec4(1.0, 0.6, 0.26, 1.0);
uniform vec3 center = vec3(0.0);
uniform float radius = 1.0;
uniform float form = 1.0;
uniform float unform = 0.0;
uniform float scan_px = -100.0;       // the scan line's x on screen, in pixels
uniform float scan_on = 0.0;
uniform vec4 scan_col : source_color = vec4(0.42, 0.9, 1.0, 1.0);
uniform float breath = 1.0;
uniform vec4 glow_col : source_color = vec4(0.0); // lava (a: how strong); the map keeps liquid in its alpha, 1 dry .. 0.1 all liquid

varying vec3 lnrm;
varying vec3 wnrm;
varying vec3 wpos;

void vertex() {
	lnrm = normalize(VERTEX);
	wnrm = normalize((MODEL_MATRIX * vec4(VERTEX, 0.0)).xyz);
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec4 equi(sampler2D tex, vec3 n, float shift) {
	float a = atan(n.z, n.x);
	float u = 0.5 - a / 6.2831853 + shift;
	float v = acos(clamp(n.y, -1.0, 1.0)) / 3.1415927;
	// derivatives from whichever of u, u+0.5 is continuous here, so no seam line
	float u2 = fract(u + 0.5) - 0.5;
	vec2 dx = vec2(dFdx(u), dFdx(v));
	vec2 dy = vec2(dFdy(u), dFdy(v));
	vec2 dx2 = vec2(dFdx(u2), dx.y);
	vec2 dy2 = vec2(dFdy(u2), dy.y);
	if (abs(dx2.x) + abs(dy2.x) < abs(dx.x) + abs(dy.x)) { dx = dx2; dy = dy2; }
	return textureGrad(tex, vec2(u, v), dx * 1.15, dy * 1.15);
}

void fragment() {
	float h = (wpos.y - center.y) / radius;
	float edge_in = mix(-1.08, 1.08, form);
	float edge_out = mix(1.08, -1.08, unform);
	if (h > edge_in || h > edge_out) discard;
	float band = max(smoothstep(0.07, 0.0, edge_in - h) * step(form, 0.999),
			smoothstep(0.07, 0.0, edge_out - h) * step(0.001, unform));

	float ndl = dot(wnrm, normalize(light_dir));
	float lit = 0.1 + 0.78 * smoothstep(-0.35, 0.85, ndl);
	float fres = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec3 col;
	{
		vec4 s = equi(surface, lnrm, 0.0);
		vec3 tex = s.rgb;
		// darker toward the limb, so it reads as a ball rather than a disc
		float limb = mix(0.62, 1.0, pow(clamp(dot(NORMAL, VIEW), 0.0, 1.0), 0.45));
		col = tex * lit * limb + glow_col.rgb * glow_col.a * clamp((1.0 - s.a) / 0.9, 0.0, 1.0);
		col += rim_col.rgb * pow(fres, 2.6) * 0.75 * breath;
		// faint wide bands, never fine enough to shimmer in a video
		// the scan line, with latitude dashes just behind it so it reads as wrapping the globe
		float dx = FRAGCOORD.x - scan_px;
		float line = smoothstep(2.4, 0.6, abs(dx)) + exp(-abs(dx) / 14.0) * 0.28;
		float lat = acos(clamp(lnrm.y, -1.0, 1.0)) * 57.29578;
		float dash = smoothstep(0.9, 0.0, abs(fract(lat / 15.0 + 0.5) - 0.5) * 15.0) * smoothstep(-70.0, 0.0, dx) * step(dx, 0.0);
		col += scan_col.rgb * (line + dash * 0.5) * scan_on;
	}
	col += rim_col.rgb * band * 1.6;
	ALBEDO = col;
}
