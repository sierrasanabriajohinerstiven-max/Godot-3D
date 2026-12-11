shader_type spatial;
// Moto y piloto importados en una sola malla. Los naranjas de la textura pasan al color del
// equipo y el resto se reparte en materiales reales por zona (ejes del modelo: x adelante, y
// arriba, z derecha): plásticos, metal, goma, tela del traje. Encima, polvo y barro.

uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic;
uniform vec3 team_hsv = vec3(0.75, 0.8, 1.0);
uniform sampler2D splat : filter_linear_mipmap, repeat_enable;
uniform vec2 dirt_y = vec2(0.0, 0.6);
uniform float dirt = 0.15;
// Desplazamiento del torso del piloto (m): adelante, arriba, derecha. Las manos y los pies no se mueven.
uniform vec3 rider_shift = vec3(0.0);

varying vec3 lpos;

void vertex() {
	lpos = VERTEX;
	float w = smoothstep(0.12, 0.5, VERTEX.y) * (1.0 - smoothstep(-0.02, 0.27, VERTEX.x));
	VERTEX += rider_shift * w;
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

float box(vec3 p, vec3 lo, vec3 hi, float s) {
	vec3 a = smoothstep(lo - s, lo + s, p) * (1.0 - smoothstep(hi - s, hi + s, p));
	return a.x * a.y * a.z;
}

void fragment() {
	vec3 c = texture(tex, UV).rgb;
	vec3 h = rgb2hsv(c);
	float hd = min(abs(h.x - 0.05), 1.0 - abs(h.x - 0.05));
	float k = smoothstep(0.1, 0.04, hd) * smoothstep(0.25, 0.45, h.y);
	float lum = dot(c, vec3(0.299, 0.587, 0.114));
	float az = abs(lpos.z);

	// Zonas.
	float helmet = box(lpos, vec3(-0.4, 0.53, -0.3), vec3(0.16, 1.0, 0.3), 0.015) * (1.0 - smoothstep(0.17, 0.2, az));
	float torso = box(lpos, vec3(-0.62, 0.21, -0.5), vec3(0.17, 0.6, 0.5), 0.02) * (1.0 - helmet);
	float sleeve = torso * smoothstep(-0.22, -0.16, lpos.x);
	float hands = box(lpos, vec3(0.16, 0.27, -0.5), vec3(0.5, 0.6, 0.5), 0.015);
	float legs = box(lpos, vec3(-0.52, -0.06, -0.5), vec3(0.05, 0.22, 0.5), 0.02) * smoothstep(0.1, 0.13, az + max(lpos.y - 0.06, 0.0) * 0.4);
	float boots = box(lpos, vec3(-0.29, -0.56, -0.5), vec3(0.005, -0.06, 0.5), 0.012) * smoothstep(0.115, 0.13, az);
	float header = box(lpos, vec3(0.0, -0.42, -0.4), vec3(0.3, -0.17, 0.4), 0.015) * (1.0 - smoothstep(-0.19, -0.14, lpos.y - 0.25 * (lpos.x - 0.1)));
	float suit = max(torso, max(legs, boots));

	// Color del equipo con la luz y la sombra de la textura.
	vec3 team = hsv2rgb(vec3(team_hsv.x, clamp(team_hsv.y * mix(1.0, h.y, 0.4), 0.0, 1.0), team_hsv.z));
	float lit = h.z * h.z;
	vec3 col = mix(c, team * lit * 0.85, k);

	// Traje: negro carbón con mangas y bandas del color del equipo; botas negras con hebillas claras.
	vec3 cloth = vec3(0.042, 0.043, 0.048) * (0.5 + lit * 1.3);
	float back_panel = torso * (1.0 - sleeve) * smoothstep(0.36, 0.4, lpos.y);
	float knee = legs * smoothstep(-0.12, -0.06, lpos.x);
	float accent = clamp(sleeve * step(0.1, fract(lpos.x * 4.6 + 0.2)) + back_panel * smoothstep(0.1, 0.12, az), 0.0, 1.0);
	col = mix(col, cloth, max(torso, legs) * k * (1.0 - accent));
	col = mix(col, team * lit * 0.45, knee * k * 0.5);
	col = mix(col, mix(vec3(0.028), vec3(0.42), smoothstep(0.75, 0.95, h.z)) * (0.5 + lit * 0.7), boots * k);
	col = mix(col, vec3(0.02) * (0.5 + lit), hands * k);
	// Colector de escape: titanio quemado por el calor.
	vec3 burnt = mix(vec3(0.42, 0.36, 0.3), vec3(0.22, 0.2, 0.3), smoothstep(0.35, 0.65, texture(splat, lpos.xy * 2.0).r));
	col = mix(col, burnt * (0.35 + lit * 0.8), header * k);

	float paint = k * (1.0 - suit) * (1.0 - hands) * (1.0 - header);
	float metal = smoothstep(0.35, 0.5, lum) * (1.0 - smoothstep(0.72, 0.88, lum)) * (1.0 - smoothstep(0.08, 0.2, h.y)) * (1.0 - k) * (1.0 - suit) * (1.0 - helmet);
	metal = max(metal, header * k);
	float rubber = (1.0 - smoothstep(0.06, 0.16, lum)) * (1.0 - k);
	float rough = mix(mix(0.42, 0.3, paint), 0.85, rubber);
	rough = mix(rough, 0.3, metal);
	rough = mix(rough, 0.82, suit);
	rough = mix(rough, 0.18, helmet);
	rough = mix(rough, 0.85, hands);

	// Rayas y desgaste del plástico; trama y pliegues de la tela.
	float wear = texture(splat, lpos.xz * 14.0 + lpos.yy * 9.0).r;
	float folds = texture(splat, lpos.xy * 6.0 + lpos.zz * 3.0).r;
	rough += (wear - 0.5) * 0.16 * paint;
	float scratch = smoothstep(0.72, 0.76, texture(splat, vec2(lpos.x * 1.5 + lpos.y * 20.0, lpos.y * 2.0 + lpos.z)).r) * paint;
	col = mix(col, col * 1.25 + 0.015, scratch * 0.35);

	// Suciedad: polvo abajo y salpicaduras de barro.
	float low = 1.0 - smoothstep(dirt_y.x, dirt_y.y, lpos.y);
	float sp = texture(splat, lpos.xz * 1.6 + lpos.yy * 0.9).r * 0.7 + texture(splat, lpos.zy * 5.0).r * 0.3;
	float mud_k = smoothstep(1.0 - dirt * (0.4 + low * 0.9), 1.05 - dirt * (0.4 + low * 0.9), sp + 0.1) * clamp(dirt * 1.5, 0.0, 1.0);
	float dust_k = low * dirt * 0.5;
	col = mix(col, vec3(0.2, 0.13, 0.08) * (0.5 + lit * 0.5), dust_k * 0.5);
	col = mix(col, vec3(0.1, 0.058, 0.032) * (0.8 + 0.5 * sp), mud_k);

	ALBEDO = col;
	METALLIC = metal * 0.9 * (1.0 - mud_k);
	ROUGHNESS = clamp(mix(rough, 0.92, max(mud_k, dust_k)), 0.05, 1.0);
	SPECULAR = mix(0.5, 0.25, max(rubber, suit));
	CLEARCOAT = max(paint * 0.5, helmet * 0.8) * (1.0 - mud_k);
	CLEARCOAT_ROUGHNESS = 0.12;
	vec2 nm = vec2(folds - 0.5, texture(splat, lpos.zy * 6.0).r - 0.5) * 0.5 * suit + vec2(wear - 0.5) * 0.12 * rubber;
	NORMAL_MAP = vec3(0.5 + nm * 0.5, 1.0);
	AO = mix(1.0, 0.75 + 0.25 * folds, suit);
	AO_LIGHT_AFFECT = 0.2;
}
