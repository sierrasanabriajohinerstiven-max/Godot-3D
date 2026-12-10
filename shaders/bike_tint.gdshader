shader_type spatial;
// Recolorea la moto importada: los tonos naranjas de la textura pasan al color del equipo,
// conservando su luz y sombra. El resto (negro, blanco, metal) queda igual.

uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic;
uniform vec3 team_hsv = vec3(0.75, 0.8, 1.0);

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
	CLEARCOAT = k * 0.6;
	CLEARCOAT_ROUGHNESS = 0.15;
}
