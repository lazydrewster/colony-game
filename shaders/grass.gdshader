shader_type spatial;
render_mode diffuse_toon, specular_disabled, cull_disabled;

// Grass tufts on revealed land only: they shrink to nothing under the parchment fog.
uniform sampler2D fog_tex : filter_linear;
uniform sampler2D noise : repeat_enable, filter_linear;
uniform sampler2D path_tex : filter_linear;
uniform float world_size = 256.0;
uniform vec3 base : source_color = vec3(0.22, 0.34, 0.14);
uniform vec3 tip : source_color = vec3(0.42, 0.52, 0.22);

varying vec3 wpos;

void vertex() {
	vec3 origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float reveal = smoothstep(0.55, 0.9, texture(fog_tex, origin.xz / world_size).r);
	float worn = smoothstep(0.2, 0.55, texture(path_tex, origin.xz / world_size).r);
	VERTEX *= reveal * (1.0 - worn);
	float k = UV.y;
	VERTEX.x += sin(TIME * 1.6 + origin.x * 0.4 + origin.z * 0.3) * 0.06 * k;
	VERTEX.z += cos(TIME * 1.3 + origin.x * 0.3) * 0.04 * k;
	wpos = origin;
}

void fragment() {
	float n = texture(noise, wpos.xz * 0.05).r;
	vec3 c = mix(base, tip, UV.y) * (0.75 + 0.35 * n);
	ALBEDO = c * COLOR.rgb;
	ROUGHNESS = 1.0;
}
