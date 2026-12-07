shader_type spatial;
render_mode diffuse_toon, specular_toon, cull_disabled;

// Painterly water: two drifting noise layers, glints, and (for the sea) a shoreline built
// from the terrain heightmap: turquoise shallows, a foam line and foam bands rolling in.
uniform vec3 shallow : source_color = vec3(0.42, 0.66, 0.64);
uniform vec3 deep : source_color = vec3(0.14, 0.3, 0.42);
uniform sampler2D brush_noise : repeat_enable, filter_linear;
uniform sampler2D height_tex : filter_linear;
uniform float world_size = 256.0;
uniform float use_shore = 0.0;
uniform float flow = 0.0;
uniform float fade_at_sea = 0.0;   // rivers: melt into the sea where the ground drops below sea level

varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += (sin(TIME * 0.8 + wp.x * 0.15 + wp.z * 0.1) * 0.05 + sin(TIME * 1.7 + wp.z * 0.4) * 0.02) * (1.0 - flow);
}

void fragment() {
	vec2 uv = wp.xz * 0.04 + vec2(TIME * 0.01 + flow * TIME * 0.12, TIME * 0.007);
	float n = texture(brush_noise, uv).r;
	float n2 = texture(brush_noise, wp.xz * 0.11 + vec2(TIME * 0.02 + flow * TIME * 0.2, 0.0)).r;
	float depth = 6.0;
	if (use_shore > 0.5) {
		vec2 huv = wp.xz / world_size;
		if (huv.x > 0.0 && huv.y > 0.0 && huv.x < 1.0 && huv.y < 1.0) {
			depth = -texture(height_tex, huv).r;
		}
	}
	float d01 = clamp(depth / 4.0, 0.0, 1.0);
	vec3 c = mix(shallow * 1.15, deep, d01);
	c = mix(c, c * (0.85 + 0.3 * n), 0.8);
	c += smoothstep(0.72, 0.8, n2) * 0.15;
	float alpha = mix(0.55, 0.9, d01);
	if (use_shore > 0.5) {
		float edge = 1.0 - smoothstep(0.0, 0.35 + n * 0.25, depth);
		float bands = smoothstep(0.82, 0.97, sin(depth * 7.0 - TIME * 1.4 + n * 3.0) * 0.5 + 0.5) * (1.0 - smoothstep(0.2, 1.8, depth));
		float foam = clamp(edge + bands * 0.8, 0.0, 1.0) * smoothstep(0.3, 0.6, n2 + 0.3);
		c = mix(c, vec3(0.95, 0.95, 0.9), foam);
		alpha = max(alpha, foam);
	}
	if (fade_at_sea > 0.5) {
		vec2 huv = wp.xz / world_size;
		float g = texture(height_tex, huv).r;
		float keep = smoothstep(-0.7, 0.15, g + (n - 0.5) * 0.3);
		c = mix(shallow * 1.15, c, keep);
		alpha *= keep;
	}
	ALBEDO = c;
	ROUGHNESS = 0.3;
	ALPHA = alpha;
}
