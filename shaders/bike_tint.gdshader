shader_type spatial;
// Recolorea la moto importada: los tonos naranjas de la textura pasan al color del equipo,
// conservando su luz y sombra. El resto (negro, blanco, metal) queda igual.

uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic;
uniform vec3 team_hsv = vec3(0.75, 0.8, 1.0);
// Suciedad: tierra seca y salpicaduras de barro, más abajo (ruedas, motor, guardabarros).
uniform sampler2D splat : filter_linear_mipmap, repeat_enable;
uniform vec2 dirt_y = vec2(0.0, 0.6);
uniform float dirt = 0.15;
// Altura (modelo) del piloto: el traje es tela mate; el casco y la moto, plástico brillante.
uniform vec2 suit_y = vec2(10.0, 11.0);

varying vec3 lpos;

void vertex() {
	lpos = VERTEX;
}

vec3 rgb2hsv(vec3 c) {
	vec4 K = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, K.wz), vec4(c.gb, K.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + 1e-10)), d / (q.x + 1e-10), q.x);
}

vec3 hsv2rgb(vec3 c) {
	vec3 p = abs(fract(c.xxx + vec3(1.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0);
	return c.z * mix(vec3(1.0), clamp(p - 1.0, 0.0, 1.0), c.y);
}

void fragment() {
	vec3 c = texture(tex, UV).rgb;
	vec3 h = rgb2hsv(c);
	float hd = min(abs(h.x - 0.05), 1.0 - abs(h.x - 0.05));
	float k = smoothstep(0.1, 0.04, hd) * smoothstep(0.25, 0.45, h.y);
	vec3 t = hsv2rgb(vec3(team_hsv.x, h.y * team_hsv.y, h.z * team_hsv.z));
	vec3 col = mix(c, t, k);
	// Barro: máscara por altura (más abajo, más) con borde de salpicadura irregular.
	float low = 1.0 - smoothstep(dirt_y.x, dirt_y.y, lpos.y);
	float sp = texture(splat, lpos.xz * 1.6 + lpos.yy * 0.9).r * 0.7 + texture(splat, lpos.zy * 5.0).r * 0.3;
	float mud_k = smoothstep(1.0 - dirt * (0.4 + low * 0.9), 1.05 - dirt * (0.4 + low * 0.9), sp + 0.1) * clamp(dirt * 1.5, 0.0, 1.0);
	float dust_k = low * dirt * 0.45;
	col = mix(col, col * vec3(0.85, 0.78, 0.68) + vec3(0.06, 0.045, 0.03), dust_k);
	vec3 mud_c = vec3(0.24, 0.17, 0.11) * (0.8 + 0.4 * sp);
	col = mix(col, mud_c, mud_k);
	ALBEDO = col;
	// Materiales por tipo de píxel: plástico de color brillante, metal (gris claro y poco
	// saturado: horquilla, escape, radios), goma negra mate (neumáticos y asiento).
	float lum = dot(c, vec3(0.299, 0.587, 0.114));
	float metal = smoothstep(0.35, 0.5, lum) * (1.0 - smoothstep(0.7, 0.85, lum)) * (1.0 - smoothstep(0.08, 0.2, h.y)) * (1.0 - k);
	float rubber = 1.0 - smoothstep(0.06, 0.16, lum);
	METALLIC = metal * 0.85;
	ROUGHNESS = mix(mix(0.32, 0.25, k), 0.85, rubber);
	ROUGHNESS = mix(ROUGHNESS, 0.3, metal);
	SPECULAR = mix(0.5, 0.25, rubber);
	METALLIC *= 1.0 - mud_k;
	ROUGHNESS = mix(ROUGHNESS, 0.88, max(mud_k, dust_k));
	float suit = smoothstep(suit_y.x - 0.04, suit_y.x + 0.04, lpos.y) * (1.0 - smoothstep(suit_y.y - 0.03, suit_y.y + 0.03, lpos.y)) * (1.0 - metal);
	ROUGHNESS = mix(ROUGHNESS, 0.78 + 0.1 * sp, suit);
	SPECULAR = mix(SPECULAR, 0.3, suit);
	BACKLIGHT = vec3(0.04) * suit;
	CLEARCOAT = k * 0.6 * (1.0 - mud_k) * (1.0 - suit);
	CLEARCOAT_ROUGHNESS = 0.15;
	// Tela del traje: algo menos saturada, pliegues suaves y trama fina. Plástico: rayas y
	// desgaste (más rugoso a parches). Goma: grano.
	ALBEDO = mix(ALBEDO, vec3(dot(ALBEDO, vec3(0.333))), 0.12 * suit);
	float folds = texture(splat, lpos.xy * 6.0 + lpos.zz * 3.0).r;
	float weave = sin(UV.x * 5200.0) * sin(UV.y * 5200.0);
	float wear = texture(splat, lpos.xz * 14.0 + lpos.yy * 9.0).r;
	ROUGHNESS = clamp(ROUGHNESS + (wear - 0.5) * 0.18 * k * (1.0 - suit), 0.05, 1.0);
	vec2 nm = vec2(folds - 0.5, texture(splat, lpos.zy * 6.0).r - 0.5) * 0.35 * suit + vec2(weave) * 0.05 * suit + vec2(wear - 0.5) * 0.12 * rubber;
	NORMAL_MAP = vec3(0.5 + nm * 0.5, 1.0);
	AO = mix(1.0, 0.75 + 0.25 * folds, suit);
	AO_LIGHT_AFFECT = 0.2;
}
