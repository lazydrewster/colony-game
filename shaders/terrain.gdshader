shader_type spatial;
render_mode diffuse_toon, specular_disabled;

// Fog of war: unrevealed land is shown as the navigator's parchment chart, flattened,
// with ink contour lines. Revealed land rises into the painted 3D diorama.
uniform sampler2D fog_tex : filter_linear;
uniform float world_size = 192.0;
uniform float paper_height = 0.6;
uniform vec3 paper_color : source_color = vec3(0.9, 0.84, 0.68);
uniform vec3 ink_color : source_color = vec3(0.3, 0.21, 0.12);
uniform sampler2D brush_noise : repeat_enable, filter_linear;
uniform sampler2D fert_tex : source_color, filter_nearest;
uniform float fert_show = 0.0;
uniform sampler2D path_tex : filter_linear;
uniform sampler2D zone_tex : filter_linear;
uniform vec4 zone_show = vec4(0.0);
uniform vec3 path_color : source_color = vec3(0.47, 0.38, 0.27);

varying float true_h;
varying float reveal;
varying vec2 wpos;

void vertex() {
	wpos = VERTEX.xz;
	true_h = VERTEX.y;
	reveal = texture(fog_tex, VERTEX.xz / world_size).r;
	float r = smoothstep(0.15, 0.85, reveal);
	VERTEX.y = mix(paper_height, VERTEX.y, r);
}

void fragment() {
	float r = texture(fog_tex, wpos / world_size).r;
	// painterly breakup: two scales of brush noise tint the vertex colour
	float n1 = texture(brush_noise, wpos * 0.05).r;
	float n2 = texture(brush_noise, wpos * 0.21 + vec2(0.3, 0.7)).r;
	vec3 land = pow(COLOR.rgb, vec3(2.2)) * (0.82 + 0.28 * n1) + (n2 - 0.5) * 0.06;
	// sand: fine grain and wind ripples so beaches don't read as bare soil
	float sandy = COLOR.a;
	float grain = texture(brush_noise, wpos * 1.9).r;
	float ripple = sin(wpos.x * 2.2 + wpos.y * 0.6 + n1 * 9.0) * 0.5 + 0.5;
	land *= mix(1.0, 0.9 + 0.16 * grain - 0.07 * smoothstep(0.6, 0.95, ripple), sandy);
	// parchment with contour lines from the real height
	float contour = abs(fract(true_h / 1.5) - 0.5);
	float line = smoothstep(0.45, 0.49, contour);
	line *= step(0.4, true_h);
	vec3 paper = paper_color * (0.9 + 0.12 * n1);
	paper = mix(paper, ink_color, line * 0.35);
	// coast drawn in ink on the paper
	float coastline = 1.0 - smoothstep(0.0, 0.25, abs(true_h - 0.45));
	paper = mix(paper, ink_color, coastline * 0.6);
	// ragged ink edge where the paper meets the painted world
	float edge_n = (n2 - 0.5) * 0.25;
	float rv = smoothstep(0.42, 0.58, r + edge_n);
	float border = (1.0 - smoothstep(0.0, 0.08, abs(r + edge_n - 0.5)));
	// wet sand along the waterline
	land *= mix(0.78, 1.0, smoothstep(0.15, 0.9, true_h));
	// worn footpaths: packed earth where people walk often, ragged at the edges
	float worn = texture(path_tex, wpos / world_size).r + (n2 - 0.5) * 0.25;
	float pth = smoothstep(0.25, 0.7, worn) * (1.0 - sandy);
	land = mix(land, path_color * (0.8 + 0.35 * n1), pth * 0.9);
	vec3 fert = texture(fert_tex, wpos / world_size).rgb;
	land = mix(land, fert * (0.85 + 0.25 * n1), fert_show * 0.85);
	// painted zones, shown while that zone tool is in hand: a soft wash with a brushed edge
	vec4 zs = texture(zone_tex, wpos / world_size) * zone_show;
	vec3 zc = vec3(0.0);
	float za = 0.0;
	if (zs.r > 0.01) { zc += vec3(0.85, 0.25, 0.15) * zs.r; za = max(za, zs.r); }
	if (zs.g > 0.01) { zc += vec3(0.75, 0.2, 0.55) * zs.g; za = max(za, zs.g); }
	if (zs.b > 0.01) { zc += vec3(0.25, 0.7, 0.3) * zs.b; za = max(za, zs.b); }
	if (zs.a > 0.01) { zc += vec3(0.85, 0.6, 0.15) * zs.a; za = max(za, zs.a); }
	float zedge = smoothstep(0.35, 0.6, za + (n2 - 0.5) * 0.3);
	land = mix(land, zc / max(za, 0.001) * (0.85 + 0.3 * n1), zedge * 0.45);
	vec3 col = mix(paper, land, rv);
	col = mix(col, ink_color, border * 0.55);
	ALBEDO = col;
	ROUGHNESS = 1.0;
}
