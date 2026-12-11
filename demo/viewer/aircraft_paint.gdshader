shader_type spatial;

varying vec3 body;

void vertex() {
	body = VERTEX;
}

void fragment() {
	float sweep = 0.04 + 0.10 * smoothstep(0.2, 3.7, body.z)
		- 0.14 * smoothstep(-2.85, -0.80, body.z);
	float relative_y = body.y - sweep;
	float aa = max(fwidth(relative_y), 0.001);
	float band = smoothstep(-0.13 - aa, -0.13 + aa, relative_y)
		* (1.0 - smoothstep(-aa, aa, relative_y));
	float pinstripe = 1.0 - smoothstep(0.008, 0.008 + aa, abs(relative_y + 0.158));
	float cowling = smoothstep(-0.018, 0.018, body.y - 0.16) * (1.0 - smoothstep(-1.48, -1.25, body.z));
	float join = 1.0 - smoothstep(0.002, 0.002 + max(fwidth(body.z), 0.006), abs(body.z + 1.48));
	float vent = smoothstep(0.20, 0.26, abs(body.x)) * smoothstep(-0.22, -0.17, body.y)
		* (1.0 - smoothstep(-0.13, -0.08, body.y)) * smoothstep(-2.16, -1.97, body.z)
		* (1.0 - smoothstep(-1.66, -1.52, body.z));
	vent *= 1.0 - smoothstep(0.22, 0.5, fract((body.z + 2.1) * 21.0));
	vec3 white = vec3(0.73, 0.71, 0.64);
	vec3 teal = vec3(0.06, 0.24, 0.27);
	vec3 gold = vec3(0.61, 0.40, 0.16);
	ALBEDO = mix(mix(white, teal, max(band, cowling)), gold, pinstripe)
		* (1.0 - 0.24 * join - 0.52 * vent);
	ROUGHNESS = 0.37;
	SPECULAR = 0.36;
}
