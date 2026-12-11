shader_type spatial;
render_mode specular_disabled;

varying vec2 ground;
uniform sampler2D grass_detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D terrain_detail : filter_linear_mipmap, repeat_enable;

float hash(vec2 p) {
	vec3 h = fract(p.xyx * 0.1031);
	h += dot(h, h.yzx + 33.33);
	return fract((h.x + h.y) * h.z);
}

void vertex() {
	ground = VERTEX.xz;
}

void fragment() {
	float grass = texture(grass_detail, ground * 0.37).r;
	float mottling = texture(terrain_detail, ground * 0.0028).r;
	float hills = texture(terrain_detail, ground * 0.00073 + vec2(0.32, 0.60)).r;
	float mowing = smoothstep(-0.22, 0.27, cos(ground.x * 0.34 + 0.10 * sin(ground.y * 0.029)));
	float airfield = (1.0 - smoothstep(180.0, 285.0, abs(ground.x)))
		* (1.0 - smoothstep(575.0, 730.0, abs(ground.y + 520.0)));
	vec2 fields = mat2(vec2(0.96, 0.27), vec2(-0.27, 0.96)) * ground;
	float row = floor(fields.y / 217.0);
	fields.x += row * 63.0;
	float parcel = hash(vec2(floor(fields.x / 196.0), row));
	vec2 borders = abs(fract(fields / vec2(196.0, 217.0)) - 0.5);
	float ditch = smoothstep(0.477, 0.492, max(borders.x, borders.y));
	float crop = cos((fields.x + 0.27 * fields.y) * 0.8)
		* (1.0 - smoothstep(0.27, 1.9, length(fwidth(fields))));
	vec3 meadow = mix(vec3(0.18, 0.24, 0.10), vec3(0.38, 0.40, 0.19),
		0.13 + mottling * 0.56 + hills * 0.32);
	vec3 pasture = mix(vec3(0.15, 0.225, 0.115), vec3(0.40, 0.34, 0.175), parcel);
	pasture = mix(pasture * (0.82 + 0.25 * hills + 0.11 * mottling + 0.06 * crop),
		vec3(0.15, 0.19, 0.105), ditch * 0.48);
	ALBEDO = mix(pasture, meadow, airfield)
		* (0.93 + 0.054 * mowing * airfield + 0.49 * (grass - 0.5));
	ROUGHNESS = 0.97;
}
