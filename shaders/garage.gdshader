shader_type spatial;
// Superficies del taller del menú, en metros de mundo: 0 suelo de hormigón pulido, 1 chapa
// grecada pintada, 2 ladrillo pintado.

uniform int kind = 0;
uniform vec3 tint : source_color = vec3(0.5);
uniform sampler2D noise : filter_linear_mipmap_anisotropic, repeat_enable;

varying vec3 wp;
varying vec3 wn;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	vec2 uv = abs(wn.y) > 0.5 ? wp.xz : (abs(wn.x) > 0.5 ? vec2(wp.z, wp.y) : wp.xy);
	float n1 = texture(noise, uv * 0.11).r;
	float n2 = texture(noise, uv * 0.43 + 0.3).r;
	float n3 = texture(noise, uv * 2.1 + 0.7).r;
	vec3 col = tint;
	float rough = 0.6;
	vec3 bump = vec3(0.0);
	if (kind == 0) {
		col *= 0.75 + 0.35 * n1 + 0.25 * (n2 - 0.5) + 0.16 * (n3 - 0.5);
		float oil = smoothstep(0.66, 0.78, texture(noise, uv * 0.07 + 0.45).r * 0.6 + n2 * 0.4);
		col *= 1.0 - 0.6 * oil;
		vec2 j = abs(fract(uv / 3.0 + 0.37) - 0.5) * 3.0;
		float joint = smoothstep(0.012, 0.005, 1.5 - max(j.x, j.y));
		col *= 1.0 - 0.75 * joint;
		// Rodadas de neumático.
		float tx = uv.x - 0.35 * uv.y + (n1 - 0.5) * 0.2;
		float tread = smoothstep(0.07, 0.03, abs(tx - 1.9)) * step(0.35, fract(uv.y * 14.0)) * smoothstep(0.35, 0.6, n2);
		col *= 1.0 - 0.45 * tread;
		rough = clamp(0.2 + 0.3 * n2 + 0.16 * (n3 - 0.5) - oil * 0.14 + joint * 0.4, 0.06, 1.0);
		bump.xy = (vec2(n3, texture(noise, uv * 2.1 + 0.2).r) - 0.5) * 0.05;
	} else if (kind == 1) {
		float p = fract(uv.x / 0.22);
		float e = fwidth(uv.x / 0.22);
		float up = smoothstep(0.1 - e, 0.2 + e, p) * (1.0 - smoothstep(0.55 - e, 0.65 + e, p));
		float slope = smoothstep(0.08 - e, 0.12, p) * (1.0 - smoothstep(0.18, 0.22 + e, p)) - smoothstep(0.53 - e, 0.57, p) * (1.0 - smoothstep(0.63, 0.67 + e, p));
		bump.x = -slope * 0.75;
		col *= 0.8 + 0.2 * up;
		col *= 0.85 + 0.3 * n2;
		float grime = smoothstep(1.1, 0.0, wp.y) * (0.4 + 0.6 * n1);
		col = mix(col, vec3(0.06, 0.045, 0.035), grime * 0.55);
		rough = 0.45 + 0.2 * n2 + 0.2 * grime;
	} else {
		float row = floor(uv.y / 0.075);
		vec2 b = vec2(fract(uv.x / 0.23 + 0.5 * mod(row, 2.0)), fract(uv.y / 0.075));
		vec2 d = min(b, 1.0 - b) * vec2(0.23, 0.075);
		float mortar = smoothstep(0.008, 0.003, min(d.x, d.y));
		float id = fract(sin(dot(vec2(floor(uv.x / 0.23 + 0.5 * mod(row, 2.0)), row), vec2(12.9, 78.2))) * 43758.5);
		col *= 0.72 + 0.4 * id + 0.2 * (n3 - 0.5);
		col = mix(col, vec3(0.12, 0.115, 0.11), mortar * 0.8);
		col = mix(col, vec3(0.05, 0.04, 0.035), smoothstep(1.2, 0.0, wp.y) * 0.5 * n1);
		rough = 0.85;
		bump.xy = (vec2(n3, n2) - 0.5) * 0.3;
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	METALLIC = kind == 1 ? 0.25 : 0.0;
	SPECULAR = 0.5;
	vec3 u_dir = abs(wn.y) > 0.5 ? vec3(1, 0, 0) : (abs(wn.x) > 0.5 ? vec3(0, 0, 1) : vec3(1, 0, 0));
	vec3 v_dir = abs(wn.y) > 0.5 ? vec3(0, 0, 1) : vec3(0, 1, 0);
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(u_dir * bump.x + v_dir * bump.y, 0.0)).xyz);
}
