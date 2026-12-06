shader_type spatial;
render_mode diffuse_toon, specular_toon, cull_disabled;

uniform vec3 shallow : source_color = vec3(0.45, 0.62, 0.6);
uniform vec3 deep : source_color = vec3(0.18, 0.33, 0.42);
uniform sampler2D brush_noise : repeat_enable, filter_linear;
uniform float flow = 0.0;

void vertex() {
	VERTEX.y += sin(TIME * 0.8 + VERTEX.x * 0.15 + VERTEX.z * 0.1) * 0.05;
}

void fragment() {
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 uv = wp.xz * 0.04 + vec2(TIME * 0.01 + flow * TIME * 0.1, TIME * 0.007);
	float n = texture(brush_noise, uv).r;
	float n2 = texture(brush_noise, wp.xz * 0.11 - vec2(TIME * 0.02, 0.0)).r;
	vec3 c = mix(deep, shallow, clamp(n * 1.2 - 0.1, 0.0, 1.0));
	c += smoothstep(0.72, 0.8, n2) * 0.18;
	ALBEDO = c;
	ROUGHNESS = 0.35;
	METALLIC = 0.0;
	ALPHA = 0.85;
}
