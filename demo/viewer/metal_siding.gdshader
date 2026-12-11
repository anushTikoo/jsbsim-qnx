shader_type spatial;

uniform vec4 tint : source_color = vec4(0.62, 0.66, 0.62, 1.0);
varying vec3 local_position;
varying vec3 local_normal;

void vertex() {
	local_position = VERTEX;
	local_normal = NORMAL;
}

void fragment() {
	float along = abs(local_normal.x) > 0.55 ? local_position.z : local_position.x;
	float span = 0.26;
	float phase = fract(along / span);
	float rib = smoothstep(0.02, 0.10, phase) * (1.0 - smoothstep(0.14, 0.26, phase));
	float detail = 1.0 - smoothstep(0.075, 0.23, abs(fwidth(along)));
	float shade = 0.82 + 0.17 * smoothstep(-2.4, -1.25, local_position.y);
	float panel = 1.0 + 0.046 * sin(floor(along / (span * 4.0)) * 17.11);
	ALBEDO = tint.rgb * (shade * panel + detail * (0.10 * rib - 0.07 * smoothstep(0.58, 0.98, phase)));
	ROUGHNESS = 0.59 + 0.22 * (1.0 - rib * detail);
	METALLIC = 0.22;
}
