shader_type spatial;
// Materiales de construcciones rurales, procedurales en espacio del objeto (metros):
// 0 tablas verticales, 1 chapa ondulada, 2 troncos, 3 revoque, 4 piedra, 5 vidrio,
// 6 madera pintada (marcos), 7 tejas, 8 paja.

uniform int kind = 0;
uniform vec3 tint : source_color = vec3(0.6, 0.5, 0.4);
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;

varying vec3 lp;
varying vec3 ln;

float n(vec2 p) { return texture(noise, p).r; }

void vertex() {
	lp = VERTEX;
	ln = NORMAL;
}

void fragment() {
	float u = abs(ln.x) > abs(ln.z) ? lp.z : lp.x;
	float v = lp.y;
	if (abs(ln.y) > 0.6) { u = lp.x; v = lp.z; }
	vec3 col = tint;
	float rough = 0.85;
	float metal = 0.0;
	vec2 bump = vec2(0.0);
	float grime = 1.0 - 0.35 * (1.0 - smoothstep(0.0, 1.2, lp.y + 0.3));   // suciedad abajo
	if (kind == 0) {
		float b = fract(u / 0.24);
		float gap = smoothstep(0.0, 0.05, b) * smoothstep(1.0, 0.95, b);
		float board = floor(u / 0.24);
		float g = n(vec2(u * 0.6 + board * 0.37, v * 0.05)) * 0.6 + n(vec2(u * 4.0, v * 0.4)) * 0.4;
		col *= (0.7 + 0.45 * g) * mix(0.3, 1.0, gap) * (0.9 + 0.2 * fract(sin(board * 12.9) * 43758.5));
		bump.x = (gap - 1.0) * sign(b - 0.5) * 0.6;
		rough = 0.9;
	} else if (kind == 1) {
		float w = sin(u * 26.0);
		float rust = smoothstep(0.55, 0.75, n(lp.xz * 0.15 + lp.y * 0.1)) ;
		col = mix(col * (0.85 + 0.15 * w), vec3(0.42, 0.24, 0.12), rust * 0.8);
		metal = mix(0.7, 0.1, rust);
		rough = mix(0.45, 0.9, rust);
		bump.x = cos(u * 26.0) * 0.5;
	} else if (kind == 2) {
		float r = fract(v / 0.3);
		float shade = pow(sin(r * 3.14159), 0.5);
		col *= (0.55 + 0.45 * shade) * (0.8 + 0.35 * n(vec2(u * 0.3, floor(v / 0.3) * 0.21)));
		bump.y = cos(r * 3.14159) * 0.8;
		rough = 0.9;
	} else if (kind == 3) {
		col *= 0.88 + 0.18 * n(lp.xy * 0.3 + lp.zy * 0.3) + 0.05 * n(vec2(u, v) * 3.0);
		rough = 0.92;
	} else if (kind == 4) {
		float rowh = 0.28;
		float row = floor(v / rowh);
		float s = fract(u / 0.45 + row * 0.5 + n(vec2(row * 0.3, 0.1)) * 0.3);
		float r = fract(v / rowh);
		float mortar = smoothstep(0.0, 0.08, s) * smoothstep(1.0, 0.92, s) * smoothstep(0.0, 0.1, r) * smoothstep(1.0, 0.9, r);
		float id = fract(sin(floor(u / 0.45 + row * 0.5) * 7.1 + row * 3.3) * 4375.5);
		col *= mix(0.55, (0.75 + 0.4 * id) * (0.85 + 0.3 * n(vec2(u, v) * 2.0)), mortar);
		bump = vec2(s - 0.5, r - 0.5) * (1.0 - mortar) * 1.2;
		rough = 0.95;
	} else if (kind == 5) {
		col = vec3(0.04, 0.05, 0.06);
		rough = 0.05;
	} else if (kind == 6) {
		col *= 0.85 + 0.15 * n(vec2(u, v) * 2.0);
		rough = 0.6;
	} else if (kind == 8) {
		// Paja: fibras finas y la espiral del rollo en las caras.
		float r = length(lp.xz);
		float face = step(0.55, abs(ln.y));
		float fib = mix(n(vec2(atan(lp.z, lp.x) * 3.0, lp.y * 6.0)), n(vec2(r * 9.0 + atan(lp.z, lp.x) * 0.3, 0.3)), face);
		float spiral = face * (0.85 + 0.15 * sin(r * 60.0 + atan(lp.z, lp.x)));
		col *= (0.65 + 0.55 * fib) * mix(1.0, spiral, face);
		rough = 0.95;
		bump = vec2(fib - 0.5) * 0.8;
	} else {
		float rowh = 0.22;
		float row = floor(v / rowh + u * 0.0);
		float r = fract(v / rowh);
		float s = fract(u / 0.3 + row * 0.5);
		float edge = smoothstep(0.0, 0.12, r) * smoothstep(0.0, 0.05, s) * smoothstep(1.0, 0.95, s);
		float id = fract(sin((floor(u / 0.3 + row * 0.5)) * 9.7 + row * 1.7) * 2375.5);
		col *= (0.6 + 0.4 * edge) * (0.8 + 0.35 * id) * (0.85 + 0.3 * n(lp.xz * 0.2));
		bump.y = (1.0 - r) * 0.8;
		rough = 0.85;
	}
	ALBEDO = col * grime;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = kind == 5 ? 0.6 : 0.35;
	NORMAL_MAP = vec3(0.5 + bump * 0.5, 1.0);
	NORMAL_MAP_DEPTH = 1.0;
}
