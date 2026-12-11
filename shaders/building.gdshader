shader_type spatial;
// Materiales de construcciones rurales, procedurales en metros del objeto:
// 0 tablas verticales, 1 chapa ondulada, 2 troncos, 3 revoque, 4 piedra, 5 vidrio,
// 6 madera pintada, 7 tejas, 8 paja, 9 tablas horizontales pintadas, 10 tejas asfálticas,
// 11 hormigón, 12 ladrillo, 13 chapa de silo (ondas horizontales).

uniform int kind = 0;
uniform vec3 tint : source_color = vec3(0.6, 0.5, 0.4);
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;

varying vec3 lp;
varying vec3 ln;

float n(vec2 p) { return texture(noise, p).r; }
float hash(float x) { return fract(sin(x * 12.9898) * 43758.5453); }

void vertex() {
	lp = VERTEX;
	ln = NORMAL;
}

void fragment() {
	// Coordenadas sobre la cara: en los tejados, u corre a lo largo de la cumbrera y v sube por
	// la pendiente (en metros), así las hileras de tejas y las ondas de la chapa quedan bien.
	bool roof = (kind == 1 || kind == 7 || kind == 10) && ln.y > 0.3 && ln.y < 0.97;
	float u = abs(ln.x) > abs(ln.z) ? lp.z : lp.x;
	float v = lp.y;
	if (roof) {
		v = lp.y / max(length(ln.xz), 0.2);
	} else if (abs(ln.y) > 0.6) {
		u = lp.x;
		v = lp.z;
	}
	vec3 col = tint;
	float rough = 0.85;
	float metal = 0.0;
	float spec = 0.35;
	vec2 bump = vec2(0.0);
	if (kind == 0) {
		float b = fract(u / 0.24);
		float gap = smoothstep(0.0, 0.05, b) * smoothstep(1.0, 0.95, b);
		float board = floor(u / 0.24);
		float g = n(vec2(u * 0.6 + board * 0.37, v * 0.05)) * 0.6 + n(vec2(u * 4.0, v * 0.4)) * 0.4;
		col *= (0.72 + 0.42 * g) * mix(0.3, 1.0, gap) * (0.9 + 0.2 * hash(board));
		bump.x = (gap - 1.0) * sign(b - 0.5) * 0.6;
		rough = 0.9;
	} else if (kind == 1) {
		// Chapa galvanizada vieja: paneles de 0.92 m con su propio tono y solape, y óxido en
		// chorreones que bajan por las ondas y se juntan abajo (nunca manchas redondas).
		float aa = 1.0 - smoothstep(0.6, 1.6, fwidth(u * 26.0));   // sin parpadeo a distancia
		float w = sin(u * 26.0) * aa;
		float panel = floor(u / 0.92);
		float lap = smoothstep(0.035, 0.0, fract(u / 0.92));
		float streak = n(vec2(u * 0.9, v * 0.05)) * 0.7 + n(vec2(u * 3.1, v * 0.12)) * 0.3;
		float low = roof ? 0.0 : 1.0 - smoothstep(0.0, 1.4, lp.y);
		float rust = smoothstep(0.6, 0.84, streak) * smoothstep(0.35, 0.7, n(vec2(u, v) * 0.07));
		rust = clamp(rust + low * 0.6 * smoothstep(0.3, 0.6, streak), 0.0, 1.0);
		vec3 zinc = col * (0.9 + 0.14 * hash(panel * 3.7)) * (0.86 + 0.14 * w) * (0.93 + 0.1 * n(vec2(u, v) * 0.5));
		col = mix(zinc, vec3(0.34, 0.21, 0.12) * (0.8 + 0.4 * n(vec2(u, v) * 4.0)), rust * 0.7);
		col *= 1.0 - 0.3 * lap;
		metal = mix(0.5, 0.05, rust);
		rough = mix(0.52, 0.9, rust);
		bump.x = cos(u * 26.0) * 0.5 * aa;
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
		float id = hash(floor(u / 0.45 + row * 0.5) * 7.1 + row * 3.3);
		col *= mix(0.55, (0.75 + 0.4 * id) * (0.85 + 0.3 * n(vec2(u, v) * 2.0)), mortar);
		bump = vec2(s - 0.5, r - 0.5) * (1.0 - mortar) * 1.2;
		rough = 0.95;
	} else if (kind == 5) {
		// Vidrio: casi negro de frente, refleja el cielo al mirarlo de lado; algo de polvo.
		col = vec3(0.07, 0.085, 0.095) * (0.8 + 0.4 * n(vec2(u, v) * 0.8));
		rough = 0.05 + 0.1 * n(vec2(u, v) * 3.0);
		metal = 0.35;
		spec = 0.8;
	} else if (kind == 6) {
		col *= 0.88 + 0.12 * n(vec2(u, v) * 2.0);
		rough = 0.55;
	} else if (kind == 8) {
		float r = length(lp.xz);
		float face = step(0.55, abs(ln.y));
		float fib = mix(n(vec2(atan(lp.z, lp.x) * 3.0, lp.y * 6.0)), n(vec2(r * 9.0 + atan(lp.z, lp.x) * 0.3, 0.3)), face);
		float spiral = face * (0.85 + 0.15 * sin(r * 60.0 + atan(lp.z, lp.x)));
		col *= (0.65 + 0.55 * fib) * mix(1.0, spiral, face);
		rough = 0.95;
		bump = vec2(fib - 0.5) * 0.8;
	} else if (kind == 9) {
		// Tablas horizontales solapadas: sombra bajo cada canto y pintura algo descascarada.
		float bh = 0.2;
		float row = floor(v / bh);
		float r = fract(v / bh);
		float lip = smoothstep(0.0, 0.1, r);
		col *= mix(0.6, 1.0, lip) * (0.94 + 0.08 * r);
		col *= 0.93 + 0.1 * n(vec2(u * 0.35 + row * 0.13, row * 0.31));
		float peel = smoothstep(0.74, 0.82, n(vec2(u * 0.8, v * 1.5) + 0.37));
		col = mix(col, vec3(0.42, 0.38, 0.33) * (0.8 + 0.3 * n(vec2(u * 5.0, v * 2.0))), peel * 0.6);
		bump.y = (1.0 - lip) * -0.9 + r * 0.25;
		rough = mix(0.62, 0.9, peel);
	} else if (kind == 10) {
		// Tejas asfálticas: hileras con lengüetas desfasadas, gránulos y algo de musgo.
		float rh = 0.14;
		float row = floor(v / rh);
		float r = fract(v / rh);
		float tab = fract(u / 0.34 + hash(row));
		float slot = smoothstep(0.0, 0.03, tab) * smoothstep(1.0, 0.97, tab);
		float id = hash(floor(u / 0.34 + hash(row)) + row * 7.3);
		float gran = n(vec2(u, v) * 7.0);
		float edge = smoothstep(0.0, 0.18, r);
		col *= (0.8 + 0.28 * id) * (0.85 + 0.25 * gran) * mix(0.55, 1.0, edge) * mix(0.6, 1.0, slot);
		float moss = smoothstep(0.62, 0.8, n(vec2(u, v) * 1.6 + 0.5)) * smoothstep(0.4, 0.7, n(vec2(u, v) * 0.1));
		col = mix(col, vec3(0.22, 0.24, 0.15), moss * 0.22);
		bump.y = -(1.0 - edge) * 0.9 + 0.2;
		bump.x = (slot - 1.0) * 0.5;
		rough = 0.93;
	} else if (kind == 11) {
		float stain = n(vec2(u, v) * 0.35) * 0.6 + n(vec2(u, v) * 2.5) * 0.4;
		col *= 0.8 + 0.3 * stain;
		col *= 1.0 - 0.07 * smoothstep(0.47, 0.5, abs(fract(v / 0.6) - 0.5));
		bump = vec2(n(vec2(u, v) * 9.0) - 0.5) * 0.35;
		rough = 0.95;
	} else if (kind == 12) {
		float rh = 0.075;
		float row = floor(v / rh);
		float s = fract(u / 0.215 + row * 0.5);
		float r = fract(v / rh);
		float mortar = smoothstep(0.0, 0.06, s) * smoothstep(1.0, 0.94, s) * smoothstep(0.0, 0.14, r) * smoothstep(1.0, 0.86, r);
		float id = hash(floor(u / 0.215 + row * 0.5) * 3.1 + row * 17.0);
		vec3 brick = col * (0.75 + 0.45 * id) * (0.85 + 0.3 * n(vec2(u, v) * 3.0));
		col = mix(vec3(0.52, 0.5, 0.47), brick, mortar);
		bump = vec2(s - 0.5, r - 0.5) * (1.0 - mortar) * 1.4;
		rough = 0.93;
	} else if (kind == 13) {
		// Chapa de silo: ondas horizontales finas, uniones de paneles y óxido abajo.
		float aa = 1.0 - smoothstep(0.6, 1.6, fwidth(lp.y * 92.4));
		float w = sin(lp.y * 92.4) * aa;
		float ang = atan(lp.z, lp.x);
		float seam = smoothstep(0.015, 0.0, abs(fract(ang * 5.0) - 0.5) - 0.48);
		float rust = smoothstep(0.6, 0.8, n(vec2(ang * 2.0, lp.y * 0.3))) * smoothstep(2.0, 0.0, lp.y);
		col *= (0.86 + 0.14 * w) * (1.0 - 0.15 * seam) * (0.92 + 0.12 * n(vec2(ang, lp.y * 0.2)));
		col = mix(col, vec3(0.38, 0.27, 0.18), rust * 0.6);
		metal = mix(0.75, 0.15, rust);
		rough = mix(0.32, 0.85, rust);
		bump.y = cos(lp.y * 92.4) * 0.55 * aa;
	} else {
		float rowh = 0.22;
		float row = floor(v / rowh);
		float r = fract(v / rowh);
		float s = fract(u / 0.3 + row * 0.5);
		float edge = smoothstep(0.0, 0.12, r) * smoothstep(0.0, 0.05, s) * smoothstep(1.0, 0.95, s);
		float id = hash(floor(u / 0.3 + row * 0.5) * 9.7 + row * 1.7);
		col *= (0.6 + 0.4 * edge) * (0.8 + 0.35 * id) * (0.85 + 0.3 * n(lp.xz * 0.2));
		bump.y = (1.0 - r) * 0.8;
		rough = 0.85;
	}
	if (kind != 5 && abs(ln.y) < 0.5) {
		// Chorreones de lluvia en las paredes y suciedad que salpica desde el suelo.
		float streak = n(vec2(u * 1.7, lp.y * 0.05));
		col *= 1.0 - 0.16 * smoothstep(0.55, 0.85, streak);
		col *= 1.0 - 0.32 * (1.0 - smoothstep(0.0, 1.1, lp.y + 0.2)) * (0.7 + 0.3 * n(vec2(u * 2.0, 0.5)));
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = spec;
	NORMAL_MAP = vec3(0.5 + bump * 0.5, 1.0);
	NORMAL_MAP_DEPTH = 1.0;
}
