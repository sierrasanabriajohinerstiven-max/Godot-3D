shader_type spatial;
// Carretera del campo. UV.x = metros desde el centro, UV.y = metros a lo largo.
// Asfalto: grano, desgaste de las ruedas, parches, grietas, borde blanco continuo, centro
// amarillo discontinuo y orilla desmoronada. Grava: piedras sueltas, rodadas, hierba en el medio
// y bordes irregulares que se meten en el pasto.

uniform bool gravel = false;
uniform float half_w = 3.5;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;

float n(vec2 p) { return texture(noise, p).r; }

void fragment() {
	float u = UV.x;
	float v = UV.y;
	float au = abs(u);
	float n1 = n(vec2(u, v) * 0.35);
	float n2 = n(vec2(u, v) * 2.3);
	float n3 = n(vec2(u, v) * 7.0);
	vec3 col;
	float rough;
	if (gravel) {
		col = vec3(0.3, 0.27, 0.23) * (0.62 + 0.6 * n3) * (0.85 + 0.25 * n1);
		float ruts = exp(-pow((au - 0.85) / 0.35, 2.0));
		col *= 1.0 - 0.15 * ruts;
		float mid = (1.0 - smoothstep(0.0, 0.4, au)) * smoothstep(0.42, 0.62, n1);
		col = mix(col, vec3(0.2, 0.27, 0.11) * (0.8 + 0.4 * n3), mid * 0.85);
		rough = 0.96;
		float edge = smoothstep(half_w - 0.7, half_w, au + (n2 - 0.5) * 0.8);
		ALPHA = 1.0 - edge;
		ALPHA_SCISSOR_THRESHOLD = 0.5;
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
		col = mix(col, vec3(0.3, 0.27, 0.23) * (0.7 + 0.5 * n3), crumble);
		rough = mix(0.84, 0.62, max(edge_line, center) * wear);
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	NORMAL_MAP = vec3(0.5 + (n3 - 0.5) * 0.35, 0.5 + (n(vec2(u, v) * 7.0 + 0.5) - 0.5) * 0.35, 1.0);
}
