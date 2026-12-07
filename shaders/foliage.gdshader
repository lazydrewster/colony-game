shader_type spatial;
render_mode diffuse_toon, specular_disabled, cull_disabled;

// Painterly leaves: vertex colour per clump, broken up by two scales of noise so each clump
// reads as many small leaves, with a gentle sway that grows with height.
uniform sampler2D noise : repeat_enable, filter_linear;
uniform float sway = 1.0;

varying vec3 wpos;
varying float hgt;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	hgt = VERTEX.y;
	float k = max(VERTEX.y - 1.0, 0.0) * sway;
	float w = sin(TIME * 1.2 + wp.x * 0.25 + wp.z * 0.18) * 0.035 * k
		+ sin(TIME * 3.3 + wp.x * 1.9 + wp.y) * 0.012 * k;
	VERTEX.x += w;
	VERTEX.z += w * 0.6;
	wpos = wp;
}

void fragment() {
	float n1 = texture(noise, wpos.xz * 0.45 + wpos.y * 0.31).r;
	float n2 = texture(noise, wpos.xz * 1.3 + vec2(wpos.y * 0.73, -wpos.y * 0.41)).r;
	vec3 c = pow(COLOR.rgb, vec3(2.2)) * (0.72 + 0.5 * n1);
	// little lit leaf tips and dark gaps between leaves
	c = mix(c, c * 1.3 + vec3(0.02, 0.03, 0.0), smoothstep(0.64, 0.72, n2));
	c = mix(c, c * 0.55, smoothstep(0.36, 0.28, n2));
	ALBEDO = c;
	ROUGHNESS = 1.0;
	BACKLIGHT = vec3(0.25, 0.3, 0.1);
}
