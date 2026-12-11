shader_type spatial;
// Tierra de motocross: un solo mapa de alturas (roderas, terrones, grano y tacos) del que salen
// a la vez el relieve y el color: lo hundido está húmedo y oscuro, lo alto seco y claro.
// UV en metros: x = lateral desde el centro, y = recorrido.
// Por los taludes (UV2.x > 0) crece el mismo pasto que en el campo, con un borde irregular.

#include "res://shaders/meadow_inc.gdshaderinc"

uniform sampler2D grain : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D clods : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stones : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D n_fine : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float half_w = 7.0;
uniform vec4 puddles[8];
uniform int puddle_count = 0;
uniform vec2 mud_range = vec2(-100.0, -100.0);
uniform sampler2D m_grain : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D m_patches : filter_linear_mipmap_anisotropic, repeat_enable;

const vec3 DAMP = vec3(0.085, 0.045, 0.023);
const vec3 EARTH = vec3(0.2, 0.112, 0.058);
const vec3 DRY = vec3(0.34, 0.208, 0.115);

varying float cam_dist;
varying vec3 wpos;

void vertex() {
	cam_dist = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec2 rot(vec2 p, float a) {
	return vec2(cos(a) * p.x - sin(a) * p.y, sin(a) * p.x + cos(a) * p.y);
}

// Roderas: surcos a lo largo que serpentean, se juntan y se separan. 0 = fondo, 1 = lomo.
float ruts(vec2 uv) {
	float x = uv.x + (texture(clods, vec2(uv.y * 0.006, 0.5)).r - 0.5) * 4.0;
	x += (texture(clods, uv * 0.09).r - 0.5) * 0.9 + (texture(grain, uv * 0.11).r - 0.5) * 0.3;
	float a = texture(clods, vec2(x * 0.13, uv.y * 0.011)).r;
	float b = texture(clods, vec2(x * 0.31 + 0.4, uv.y * 0.027 + 0.3)).r;
	float r = smoothstep(0.3, 0.62, a) * 0.6 + smoothstep(0.3, 0.6, b) * 0.4;
	float worn = smoothstep(0.3, 0.6, texture(clods, uv * 0.018 + 0.6).r);
	return mix(0.62, r, 0.35 + 0.65 * worn);
}

// Terrones sueltos: celdas deformadas, solo a manchas y lejos de la trazada.
float lumps(vec2 uv, float loose) {
	vec2 w = (vec2(texture(grain, uv * 0.3).r, texture(grain, uv.yx * 0.3 + 0.5).r) - 0.5) * 0.12;
	float c = texture(stones, rot(uv, 0.6) * 0.17 + w).r;
	float c2 = texture(stones, rot(uv, 1.9) * 0.39 - w).r;
	float mask = smoothstep(0.42, 0.66, texture(grain, uv * 0.06 + 0.2).r + loose * 0.25);
	return (smoothstep(0.42, 0.05, c) + 0.5 * smoothstep(0.4, 0.05, c2)) * mask;
}

float height(vec2 uv, float loose, float detail) {
	float r = ruts(uv);
	float g = texture(grain, rot(uv, 0.4) * 0.31).r * 0.6 + texture(grain, rot(uv, 1.3) * 1.1).r * 0.4;
	float h = r * 0.05 + (g - 0.5) * 0.03;
	h += lumps(uv, loose) * 0.013 * detail;
	// Tacos marcados en el fondo de las roderas.
	float lug = sin(uv.y * 52.0 + abs(fract(uv.x * 3.1) - 0.5) * 9.0);
	h += lug * 0.0035 * smoothstep(0.45, 0.15, r) * smoothstep(0.4, 0.6, texture(grain, uv * 0.04).r) * detail;
	h += (texture(grain, rot(uv, 2.1) * 1.9).r - 0.5) * 0.004 * detail;
	return h;
}

void fragment() {
	vec2 uv = UV;
	float lat = abs(uv.x);
	float detail = 1.0 - smoothstep(18.0, 60.0, cam_dist);
	float on_track = 1.0 - smoothstep(half_w - 0.6, half_w + 0.3, lat);
	float loose = smoothstep(half_w - 3.2, half_w - 0.6, lat);

	float h = height(uv, loose, detail);
	float e = max(0.02, 0.8 * max(fwidth(uv.x), fwidth(uv.y)));
	float hu = (height(uv + vec2(e, 0.0), loose, detail) - h) / e;
	float hv = (height(uv + vec2(0.0, e), loose, detail) - h) / e;

	float r = ruts(uv);
	float g = texture(grain, rot(uv, 0.4) * 0.31).r;
	float fine = texture(grain, uv * 2.3).r * 0.55 + texture(grain, rot(uv, 0.9) * 0.83).r * 0.45;
	float big = texture(clods, rot(uv, 0.8) * 0.035).r;
	float mid = texture(grain, uv * 0.07 + vec2(0.37, 0.11)).r;
	float lump = lumps(uv, loose);

	// Humedad: fondo de las roderas, centro de la trazada y manchas regadas.
	float dry = r * 0.26 + g * 0.42 + (big - 0.5) * 0.9 + loose * 0.3 + 0.2;
	dry -= smoothstep(4.0, 1.0, lat) * 0.16;
	vec3 col = mix(DAMP, EARTH, smoothstep(0.08, 0.52, dry));
	col = mix(col, DRY, smoothstep(0.5, 1.05, dry));
	col = mix(col, col * vec3(1.12, 0.93, 0.8), smoothstep(0.5, 0.75, mid) * 0.5);
	col *= 0.8 + 0.4 * fine;
	col = mix(col, mix(col, DRY, 0.45) * (0.85 + 0.35 * fine), clamp(lump, 0.0, 1.0) * 0.6);
	float ao = smoothstep(-0.02, 0.05, h);
	col *= mix(0.72, 1.0, ao);

	// Piedras pequeñas y escasas.
	float cell = texture(stones, rot(uv, 2.4) * 0.23).r;
	float stone = smoothstep(0.1, 0.06, cell) * smoothstep(0.62, 0.7, texture(grain, uv * 0.19 + 0.4).r) * (1.0 - smoothstep(0.3, 0.0, r) * 0.6);
	col = mix(col, vec3(0.24, 0.205, 0.165) * (0.7 + 0.6 * fine), stone * 0.8);

	// Charcos y tramo de lodo.
	float sdf = 9.0;
	for (int i = 0; i < puddle_count; i++) {
		vec4 p = puddles[i];
		vec2 q = vec2((uv.x - p.y) / p.w, (uv.y - p.x) / p.z);
		sdf = min(sdf, (length(q) - 1.0) * min(p.z, p.w));
	}
	sdf += (big - 0.5) * 2.2 + (mid - 0.5) * 0.9 + (g - 0.5) * 0.4;
	float jag = (big - 0.5) * 7.0 + (mid - 0.5) * 2.0;
	float mud_k = smoothstep(mud_range.x - 2.0, mud_range.x + 2.0, uv.y + jag) * (1.0 - smoothstep(mud_range.y - 2.0, mud_range.y + 2.0, uv.y - jag)) * on_track;
	sdf = min(sdf, mix(9.0, (r - 0.22) * 2.2 + (mid - 0.5) * 0.8, mud_k));
	float water = smoothstep(0.06, -0.06, sdf);
	float wet = max(smoothstep(1.1, 0.0, sdf), mud_k * 0.75);
	col = mix(col, DAMP * (0.75 + 0.5 * fine) * (0.8 + 0.5 * r), mud_k * 0.85);
	col = mix(col, col * 0.5, wet * 0.8);
	col = mix(col, vec3(0.06, 0.04, 0.025), water);

	// Pasto: sube por el talud y se mete a ratos en el cordón de tierra suelta del borde.
	// Borde irregular en tres escalas: entrantes de metros, matas de palmo y briznas sueltas.
	vec2 wq = wpos.xz;
	float edge_n = (texture(clods, uv * 0.05 + 0.31).r - 0.5) * 5.0 + (texture(m_grain, wq * 0.31).r - 0.5) * 3.6 + (texture(m_grain, wq * 1.7 + 0.4).r - 0.5) * 1.6;
	float grass = smoothstep(half_w - 0.3, half_w + 0.9, lat + edge_n);
	// Matas sueltas que han ido ganando terreno al cordón de tierra del borde.
	float tuft = smoothstep(0.64, 0.72, texture(m_grain, wq * 0.9 + 0.17).r) * smoothstep(half_w - 2.2, half_w - 0.8, lat);
	grass = max(grass, tuft * 0.85);
	grass = max(grass, smoothstep(0.55, 0.9, UV2.x));
	grass *= 1.0 - water;
	vec3 meadow = meadow_albedo(wpos, COLOR.rgb, 0.0, CAMERA_POSITION_WORLD, m_grain, m_patches);
	// Al pie de la hierba la tierra se oscurece (humedad y raíces).
	col *= 1.0 - 0.25 * smoothstep(0.0, 0.5, grass) * (1.0 - grass);
	col = mix(col, meadow, grass);

	ALBEDO = col;
	float damp_k = 1.0 - smoothstep(0.1, 0.5, dry);
	ROUGHNESS = mix(mix(mix(mix(0.97, 0.8, damp_k), 0.34, wet), 0.02, water), 0.95, grass);
	SPECULAR = mix(mix(mix(0.18, 0.3, damp_k), 0.5, wet), 0.15, grass);

	// Base tangente en metros a partir de las derivadas (no depende de las tangentes de la malla).
	vec3 px = dFdx(VERTEX);
	vec3 py = dFdy(VERTEX);
	vec2 ux = dFdx(uv);
	vec2 uy = dFdy(uv);
	float det = ux.x * uy.y - uy.x * ux.y;
	if (abs(det) > 1e-12) {
		vec3 t = normalize((px * uy.y - py * ux.y) / det);
		vec3 b = normalize((py * ux.x - px * uy.x) / det);
		float k = (1.0 - smoothstep(40.0, 110.0, cam_dist)) * (1.0 - water) * mix(1.0, 0.6, wet);
		vec2 rp = uv * 0.7;
		vec2 w1 = texture(n_fine, rp + vec2(TIME * 0.03, TIME * 0.02)).xy + texture(n_fine, rp * 1.7 - vec2(TIME * 0.025, -TIME * 0.035)).xy - 1.0;
		vec2 gr = vec2(hu, hv) / (1.0 + 0.9 * length(vec2(hu, hv))) * k + w1 * 0.06 * water;
		gr *= 1.0 - grass;
		NORMAL = normalize(NORMAL - t * gr.x - b * gr.y);
		vec2 ms = meadow_slope(wpos, CAMERA_POSITION_WORLD, 0.0, m_grain) * grass;
		NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(ms.x, 0.0, ms.y, 0.0)).xyz);
	}
	AO = mix(0.6, 1.0, max(max(ao, water), grass));
	AO_LIGHT_AFFECT = 0.25;
}
