shader_type canvas_item;
// Multiplied over the chart: paper grain, fibres, tea stains, foxing and darkened, worn edges.
render_mode blend_mul;

uniform vec2 screen_size = vec2(1600.0, 900.0);
uniform float seed = 0.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7)) + seed) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}
float fbm(vec2 p) {
	float v = 0.0; float a = 0.5;
	for (int k = 0; k < 5; k++) { v += a * noise(p); p *= 2.03; a *= 0.5; }
	return v;
}

void fragment() {
	vec2 px = UV * screen_size;
	float m = 1.0;
	// broad mottling and tea stains
	m -= (fbm(px / 260.0) - 0.5) * 0.16;
	float stain = smoothstep(0.62, 0.7, fbm(px / 180.0 + 7.0));
	m -= stain * 0.07;
	m -= smoothstep(0.68, 0.7, fbm(px / 180.0 + 7.0)) * 0.05 - smoothstep(0.7, 0.72, fbm(px / 180.0 + 7.0)) * 0.05; // stain rim
	// fibres: stretched noise
	m -= (noise(vec2(px.x / 1.5, px.y / 22.0)) - 0.5) * 0.05;
	// fine grain
	m -= (hash(floor(px)) - 0.5) * 0.06;
	// foxing spots
	float fox = noise(px / 9.0);
	m -= smoothstep(0.93, 0.98, fox) * smoothstep(0.55, 0.75, fbm(px / 400.0 + 3.0)) * 0.25;
	// worn edges and vignette
	vec2 d = min(UV, 1.0 - UV) * screen_size;
	float edge = min(d.x, d.y) + (fbm(px / 40.0) - 0.5) * 40.0;
	m -= (1.0 - smoothstep(0.0, 70.0, edge)) * 0.3;
	vec2 c = UV - 0.5;
	m -= dot(c, c) * 0.35;
	vec3 tint = mix(vec3(0.86, 0.72, 0.5), vec3(1.0), clamp(m, 0.0, 1.0));
	COLOR = vec4(tint * clamp(m + 0.12, 0.0, 1.0), 1.0);
}
