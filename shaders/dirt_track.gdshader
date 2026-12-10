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
// Charcos: (distancia del centro, desplazamiento lateral, medio largo, medio ancho) en metros.
uniform vec4 puddles[8];
uniform int puddle_count = 0;
uniform vec2 mud_range = vec2(-100.0, -100.0);   // metros de la vuelta con lodo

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
	// Tierra de motocross: humedad en manchas grandes (más oscura), terrones sueltos con borde
	// en sombra y costra seca más clara, y grietas finas en lo seco.
	float damp = smoothstep(0.35, 0.75, big * 0.7 + mid * 0.3);
	col *= mix(1.08, 0.82, damp);
	float cl = texture(stones, uv * 1.3 + vec2(0.31, 0.77)).r;
	float clod = smoothstep(0.3, 0.12, cl) * smoothstep(0.4, 0.65, texture(grain, uv * 0.5 + 0.2).r) * (0.4 + 0.6 * loose + 0.4 * (1.0 - line));
	float clod_edge = smoothstep(0.34, 0.26, cl) - smoothstep(0.26, 0.16, cl);
	col = mix(col, base * vec3(1.18, 1.12, 1.04) * (0.9 + 0.2 * fine), clod * 0.7);
	col *= 1.0 - clod_edge * 0.35 * smoothstep(0.4, 0.65, texture(grain, uv * 0.5 + 0.2).r);
	float crack = smoothstep(0.03, 0.0, abs(texture(stones, uv * 0.8).r - 0.42)) * (1.0 - damp) * (1.0 - line) * 0.6;
	col *= 1.0 - crack * 0.45;
	vec3 stone_col = vec3(0.52, 0.5, 0.47) * (0.8 + 0.4 * texture(grain, uv * 3.0).r);
	col = mix(col, stone_col, stone * 0.85);
	// Charcos: agua turbia casi espejo (refleja cielo y entorno), orilla de barro mojado más
	// oscura y brillante, borde irregular y ondas finas que se mueven.
	float sdf = 9.0;
	for (int i = 0; i < puddle_count; i++) {
		vec4 p = puddles[i];
		vec2 q = vec2((uv.x - p.y) / p.w, (uv.y - p.x) / p.z);
		sdf = min(sdf, (length(q) - 1.0) * min(p.z, p.w));
	}
	sdf += (big - 0.5) * 2.2 + (mid - 0.5) * 0.9 + (fine - 0.5) * 0.25;
	// Lodo: tramo empapado de borde irregular, con charcos entre roderas y brillo húmedo.
	float jag = (big - 0.5) * 7.0 + (mid - 0.5) * 2.0;
	float mud_k = smoothstep(mud_range.x - 2.0, mud_range.x + 2.0, uv.y + jag) * (1.0 - smoothstep(mud_range.y - 2.0, mud_range.y + 2.0, uv.y - jag)) * on_track;
	float ruts = smoothstep(0.45, 0.0, abs(abs(x) - 2.0)) + smoothstep(0.4, 0.0, abs(abs(x) - 4.6)) * 0.7;
	sdf = min(sdf, mix(9.0, (0.6 - ruts) * 1.2 - (mid - 0.5) * 1.6, mud_k));
	float water = smoothstep(0.06, -0.06, sdf);
	float wet = smoothstep(0.9, 0.0, sdf);
	vec3 mud_col = vec3(0.2, 0.14, 0.09) * (0.8 + 0.35 * fine) * (0.9 + 0.2 * mid);
	col = mix(col, mud_col, mud_k);
	wet = max(wet, mud_k * 0.8);
	col = mix(col, col * vec3(0.55, 0.52, 0.5), wet * 0.85);             // tierra empapada
	vec3 murk = vec3(0.13, 0.1, 0.07) * (0.85 + 0.3 * mid);
	col = mix(col, murk, water);
	stone *= 1.0 - wet;
	ALBEDO = col;
	ROUGHNESS = mix(mix(clamp(0.96 - line * 0.22 - stone * 0.25, 0.5, 1.0), 0.35, wet), 0.02, water);
	SPECULAR = mix(0.25, 0.5, wet);
	// Relieve: grano fino + piedras + surcos, atenuado a lo lejos para evitar parpadeo.
	vec3 nf = texture(n_fine, uv * 0.9).xyz;
	vec3 ns = texture(n_stones, uv * 0.55).xyz;
	vec3 nc = texture(n_stones, uv * 1.3 + vec2(0.31, 0.77)).xyz;
	vec3 n = normalize(vec3((nf.xy - 0.5) * (1.0 - line * 0.5) * 1.3 + (ns.xy - 0.5) * stone * 1.5 + (nc.xy - 0.5) * clod * 2.2, 1.0));
	float fade = 1.0 - smoothstep(25.0, 90.0, cam_dist);
	vec2 rp = uv * 0.7;
	vec3 r1 = texture(n_fine, rp + vec2(TIME * 0.03, TIME * 0.02)).xyz;
	vec3 r2 = texture(n_fine, rp * 1.7 - vec2(TIME * 0.025, -TIME * 0.035)).xyz;
	vec3 ripple = normalize(vec3((r1.xy + r2.xy - 1.0) * 0.06, 1.0));
	n = normalize(mix(n, ripple, water));
	NORMAL_MAP = mix(vec3(0.5, 0.5, 1.0), n * 0.5 + 0.5, max(fade, water));
	NORMAL_MAP_DEPTH = 1.4;
	AO = 1.0 - tracks * 0.3;
	AO_LIGHT_AFFECT = 0.3;
}
