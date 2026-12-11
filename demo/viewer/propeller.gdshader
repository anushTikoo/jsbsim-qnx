shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

uniform float rpm = 0.0;
uniform float opacity : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	vec2 offset = UV * 2.0 - 1.0;
	float radius = length(offset);
	float tips = smoothstep(0.89, 0.97, radius);
	float ring = smoothstep(0.13, 0.33, radius) * (1.0 - smoothstep(0.96, 1.0, radius));
	ALBEDO = mix(vec3(0.14, 0.17, 0.16), vec3(0.81, 0.77, 0.60), tips);
	ALPHA = opacity * ring * mix(0.16, 0.26, tips) * smoothstep(450.0, 850.0, rpm);
}
