shader_type spatial;
// Tierra de motocross realista (PBR): base compactada, tierra suelta más clara en los bordes,
// piedrecitas incrustadas, terrones, huellas de neumático con relieve y la trazada más oscura
// y algo húmeda. Todo procedural. UV: x = metros desde el centro, y = metros recorridos.

uniform sampler2D grain : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D clods : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stones : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D n_fine : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D n_stones : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float half_w = 7.0;

varying float cam_dist;

void vertex() {
	cam_dist = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

void fragment() {
	vec2 uv = UV;
	float fine = texture(grain, uv * 1.6).r;
	float mid = texture(grain, uv * 0.22 + vec2(0.37, 0.11)).r;
	float big = texture(clods, uv * 0.05).r;
	float lat = abs(uv.x);
	float on_track = 1.0 - smoothstep(half_w - 0.6, half_w + 0.3, lat);
	// Trazada: dos bandas que serpentean; ahí la tierra está pulida, oscura y húmeda.
	float wob = (texture(clods, vec2(uv.y * 0.004, 0.5)).r - 0.5) * 1.6;
	float x = uv.x + wob;
	float line = max(smoothstep(1.3, 0.2, abs(abs(x) - 2.0)), smoothstep(0.9, 0.0, abs(x)) * 0.6) * on_track;
	// Huellas: surcos finos longitudinales dentro de la trazada.
	float tr = texture(grain, vec2(x * 3.0, uv.y * 0.02)).r;
	float tracks = smoothstep(0.55, 0.75, tr) * line;
	// Tierra suelta acumulada hacia los bordes (empujada por las ruedas).
	float loose = smoothstep(half_w - 3.0, half_w - 0.5, lat) * smoothstep(0.35, 0.6, mid * 0.6 + fine * 0.4);
	// Piedras: celdas pequeñas con borde, más visibles fuera de la trazada.
	float cell = texture(stones, uv * 0.55).r;
	float stone = smoothstep(0.22, 0.12, cell) * smoothstep(0.55, 0.7, texture(grain, uv * 0.35).r) * (1.0 - line * 0.7);
	vec3 base = COLOR.rgb;
	vec3 col = base * (0.86 + 0.22 * fine) * (0.92 + 0.16 * (mid - 0.5) + 0.1 * (big - 0.5));
	col = mix(col, base * vec3(1.12, 1.1, 1.06), loose * 0.6);              // suelta y seca: más clara
	col = mix(col, base * vec3(0.72, 0.7, 0.68), line * 0.55);             // trazada compactada/húmeda
	col *= 1.0 - tracks * 0.12;
	vec3 stone_col = vec3(0.52, 0.5, 0.47) * (0.8 + 0.4 * texture(grain, uv * 3.0).r);
	col = mix(col, stone_col, stone * 0.85);
	ALBEDO = col;
	ROUGHNESS = clamp(0.96 - line * 0.22 - stone * 0.25, 0.5, 1.0);
	SPECULAR = 0.25;
	// Relieve: grano fino + piedras + surcos, atenuado a lo lejos para evitar parpadeo.
	vec3 nf = texture(n_fine, uv * 0.9).xyz;
	vec3 ns = texture(n_stones, uv * 0.55).xyz;
	vec3 n = normalize(vec3((nf.xy - 0.5) * (1.0 - line * 0.5) + (ns.xy - 0.5) * stone * 1.5, 1.0));
	float fade = 1.0 - smoothstep(25.0, 90.0, cam_dist);
	NORMAL_MAP = mix(vec3(0.5, 0.5, 1.0), n * 0.5 + 0.5, fade);
	NORMAL_MAP_DEPTH = 1.4;
	AO = 1.0 - tracks * 0.3;
	AO_LIGHT_AFFECT = 0.3;
}
