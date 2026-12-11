shader_type spatial;
// Carretera del campo. UV.x = metros desde el centro, UV.y = metros a lo largo.
// Asfalto: grano, desgaste de las ruedas, parches, grietas, borde blanco continuo, centro
// amarillo discontinuo y orilla desmoronada. Grava: piedras sueltas, rodadas, hierba en el medio
// y bordes irregulares: el pasto del campo (mismo color y relieve) va ganando terreno a la grava,
// así el camino parece llevar años ahí.

#include "res://shaders/meadow_inc.gdshaderinc"

uniform bool gravel = false;
uniform float half_w = 3.5;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D m_grain : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D m_patches : filter_linear_mipmap_anisotropic, repeat_enable;

varying vec3 wpos;

float n(vec2 p) { return texture(noise, p).r; }

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float u = UV.x;
	float v = UV.y;
	float au = abs(u);
	float n1 = n(vec2(u, v) * 0.35);
	float n2 = n(vec2(u, v) * 2.3);
	float n3 = n(vec2(u, v) * 7.0);
	vec3 col;
	float rough;
	float grass = 0.0;
	if (gravel) {
		col = vec3(0.235, 0.21, 0.175) * (0.62 + 0.6 * n3) * (0.85 + 0.25 * n1);
		float ruts = exp(-pow((au - 0.85) / 0.35, 2.0));
		col *= 1.0 - 0.15 * ruts;
		float mid = (1.0 - smoothstep(0.0, 0.4, au)) * smoothstep(0.42, 0.62, n1);
		col = mix(col, vec3(0.2, 0.27, 0.11) * (0.8 + 0.4 * n3), mid * 0.85);
		rough = 0.96;
		// Orilla: entrantes de metros, matas de palmo y briznas; fuera de la grava solo hay prado.
		float edge_n = (n(vec2(u, v) * 0.09) - 0.5) * 2.0 + (texture(m_grain, wpos.xz * 0.31).r - 0.5) * 1.8 + (n2 - 0.5) * 0.7;
		grass = smoothstep(half_w - 0.45, half_w + 0.35, au + edge_n);
		grass = max(grass, smoothstep(half_w + 1.3, half_w + 1.9, au));
		float tuft = smoothstep(0.66, 0.74, texture(m_grain, wpos.xz * 0.9 + 0.17).r) * smoothstep(half_w - 1.4, half_w - 0.4, au);
		grass = max(grass, tuft * 0.8);
		col *= 1.0 - 0.2 * smoothstep(0.0, 0.5, grass) * (1.0 - grass);
		col = mix(col, meadow_albedo(wpos, COLOR.rgb, COLOR.a, CAMERA_POSITION_WORLD, m_grain, m_patches), grass);
		rough = mix(rough, 0.95, grass);
	} else {
		col = vec3(0.085, 0.085, 0.088) * (0.75 + 0.5 * n3) * (0.9 + 0.2 * n1);
		float wheel = exp(-pow((au - 1.75) / 0.45, 2.0));
		col *= 1.0 - 0.14 * wheel;
		float patch = smoothstep(0.7, 0.72, n(vec2(u * 0.11, v * 0.05) + 0.3)) * step(abs(u), half_w - 0.4);
		col = mix(col, vec3(0.06, 0.06, 0.063) * (0.8 + 0.4 * n3), patch * 0.7);
		float crack = smoothstep(0.012, 0.0, abs(n(vec2(u * 0.25, v * 0.07)) - 0.5)) * smoothstep(0.45, 0.7, n(vec2(u, v) * 0.05));
		col *= 1.0 - 0.55 * crack;
		float wear = 0.6 + 0.4 * smoothstep(0.3, 0.7, n2);
		float edge_line = smoothstep(0.075, 0.055, abs(au - (half_w - 0.3)));
		float dash = step(fract(v / 9.0), 0.36);
		float center = smoothstep(0.075, 0.055, au) * dash;
		col = mix(col, vec3(0.78, 0.78, 0.74), edge_line * wear);
		col = mix(col, vec3(0.8, 0.62, 0.16), center * wear);
		float crumble = smoothstep(half_w - 0.15, half_w, au + (n2 - 0.5) * 0.3);
		col = mix(col, vec3(0.235, 0.21, 0.175) * (0.7 + 0.5 * n3), crumble);
		rough = mix(0.84, 0.62, max(edge_line, center) * wear);
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	NORMAL_MAP = mix(vec3(0.5 + (n3 - 0.5) * 0.35, 0.5 + (n(vec2(u, v) * 7.0 + 0.5) - 0.5) * 0.35, 1.0), vec3(0.5, 0.5, 1.0), grass);
	vec2 ms = meadow_slope(wpos, CAMERA_POSITION_WORLD, COLOR.a, m_grain) * grass;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(ms.x, 0.0, ms.y, 0.0)).xyz);
	SPECULAR = mix(0.5, 0.15, grass);
}
