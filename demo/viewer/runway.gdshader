shader_type spatial;
render_mode specular_disabled;

varying vec2 runway;
uniform sampler2D aggregate : filter_linear_mipmap_anisotropic, repeat_enable;

void vertex() {
	runway = vec2(VERTEX.x, 520.0 - VERTEX.z);
}

float stripe(float distance, float half_width, float pixel) {
	return 1.0 - smoothstep(half_width, half_width + pixel, distance);
}

float grain_hash(vec2 p) {
	vec3 h = fract(p.xyx * 0.1031);
	h += dot(h, h.yzx + 33.33);
	return fract((h.x + h.y) * h.z) - 0.5;
}

void fragment() {
	float x = abs(runway.x);
	float d = runway.y;
	vec2 px = max(fwidth(runway), vec2(0.001));
	float edge = stripe(abs(x - 14.25), 0.115, px.x);
	float dash = stripe(x, 0.24, px.x)
		* stripe(abs(mod(d - 15.0, 53.0) - 26.5), 13.0, px.y)
		* step(10.0, d) * step(d, 1030.0);
	float threshold = min(abs(d + 29.0), abs(d - 1069.0));
	float bars = stripe(abs(mod(x - 3.0, 2.72) - 1.36), 0.62, px.x)
		* step(3.0, x) * step(x, 14.0) * stripe(threshold, 10.0, px.y);
	float aim = stripe(abs(x - 7.2), 1.0, px.x)
		* stripe(min(abs(d - 255.0), abs(d - 785.0)), 17.0, px.y);
	float paint = max(max(edge, dash), max(bars, aim));

	float near_detail = 1.0 - smoothstep(0.065, 0.21, length(px));
	float grain = texture(aggregate, runway * 0.56).r - 0.5;
	float stain = texture(aggregate, runway * 0.038 + vec2(0.3, 0.7)).r - 0.5;
	float patch = cos(d * 0.12 + x * 0.7) * sin(x * 0.46 - d * 0.16);
	float tire = (1.0 - smoothstep(0.11, 1.45, abs(x - 1.4)))
		* max(1.0 - smoothstep(35.0, 245.0, abs(d - 217.0)),
			1.0 - smoothstep(35.0, 245.0, abs(d - 823.0)));
	float joint = stripe(abs(mod(d + sin(x * 0.4) * 0.08, 29.0) - 0.5), 0.02, px.y);
	float flecks = grain_hash(floor(runway * 46.0)) * near_detail;
	vec3 asphalt = vec3(0.32, 0.327, 0.326) * (0.85 + 0.52 * grain + 0.18 * stain
		+ 0.027 * patch - 0.20 * tire - 0.13 * joint * near_detail + 0.07 * flecks);
	vec3 white = vec3(0.78, 0.78, 0.73) * (0.95 + 0.19 * grain - 0.16 * tire + 0.10 * flecks);
	ALBEDO = mix(asphalt, white, paint);
	ROUGHNESS = 0.92;
}
