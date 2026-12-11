// Color y relieve del prado, compartidos por el campo y los taludes de la pista: así el pasto
// que sube por el borde de la pista es exactamente el mismo que el del campo y no hay costura.

float meadow_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// base = color del vértice (pasto, zonas secas, tierra cerca de la pista); far_field = 0..1 campos de cultivo.
vec3 meadow_albedo(vec3 wpos, vec3 base, float far_field, vec3 cam, sampler2D grain, sampler2D patches) {
	vec2 p = wpos.xz;
	float fine = texture(grain, p * 0.7).r;
	float mid = texture(grain, p * 0.13 + vec2(0.3, 0.7)).r;
	float big = texture(patches, p * 0.012).r;
	vec3 lush = base * vec3(0.84, 0.88, 0.7);
	vec3 dry = base * vec3(1.18, 1.08, 0.78);
	vec3 col = mix(lush, dry, smoothstep(0.45, 0.75, big));
	col *= 0.92 + 0.1 * fine + 0.1 * (mid - 0.5);
	col = mix(col, col * vec3(1.06, 1.04, 0.9), smoothstep(0.55, 0.85, mid) * 0.5);
	// Orilla pisada: donde el vértice ya es tierra, el pasto se rompe en manchas.
	float dirtiness = clamp((base.r - base.g + 0.12) * 4.0, 0.0, 1.0);
	col = mix(col, vec3(0.2, 0.12, 0.062), dirtiness * 0.6 * smoothstep(0.4, 0.6, fine * 0.5 + mid * 0.5));
	// Parcelas lejanas: cuadrícula girada con un tipo de cultivo por parcela.
	if (far_field > 0.001) {
		float ang = 0.35;
		vec2 q = mat2(vec2(cos(ang), sin(ang)), vec2(-sin(ang), cos(ang))) * p;
		q += (texture(patches, p * 0.004).rg - 0.5) * 30.0;
		vec2 size = vec2(70.0, 45.0);
		vec2 f = fract(q / size);
		float h = meadow_hash(floor(q / size));
		vec3 crop;
		if (h < 0.3) {
			crop = vec3(0.42, 0.38, 0.15) * (0.96 + 0.04 * sin(q.y * 2.2));   // trigo con surcos
		} else if (h < 0.5) {
			crop = vec3(0.24, 0.25, 0.11) * (0.96 + 0.04 * sin(q.x * 3.0));   // tierra arada
		} else if (h < 0.75) {
			crop = vec3(0.17, 0.27, 0.08) * (0.92 + 0.08 * sin(q.y * 1.6));   // pasto cortado
		} else {
			crop = vec3(0.13, 0.22, 0.065);                                     // pradera
		}
		crop *= 0.9 + 0.2 * mid;
		float hedge = 1.0 - smoothstep(0.0, 0.025, min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y)));
		crop = mix(crop, vec3(0.08, 0.14, 0.05), hedge * 0.6);
		col = mix(col, crop, far_field * 0.55);
	}
	// Alfombra de pasto cercana: briznas finas, tréboles y puntas secas; se funde a lo lejos.
	float dist = length(wpos - cam);
	float near_k = 1.0 - smoothstep(18.0, 55.0, dist);
	float blades = texture(grain, p * vec2(5.3, 1.1)).r * 0.4 + texture(grain, p.yx * vec2(4.7, 1.3) + 0.3).r * 0.35 + texture(grain, p * 0.37 + 0.6).r * 0.25;
	float clover = smoothstep(0.62, 0.7, texture(grain, p * 0.45 + 0.7).r);
	vec3 carpet = col * (0.86 + 0.28 * blades);
	carpet = mix(carpet, carpet * vec3(1.25, 1.12, 0.7), smoothstep(0.62, 0.8, blades) * 0.45);
	carpet = mix(carpet, col * vec3(0.7, 0.85, 0.65), clover * 0.22);
	col = mix(col, carpet, near_k * (1.0 - far_field));
	float far_k = smoothstep(40.0, 140.0, dist);
	return mix(col, mix(col, base * (0.9 + 0.1 * big), 0.4), far_k * (1.0 - far_field));
}

// Inclinación del relieve del pasto (matas y huecos) en el plano XZ del mundo.
vec2 meadow_slope(vec3 wpos, vec3 cam, float far_field, sampler2D grain) {
	vec2 p = wpos.xz;
	float e = 0.05;
	float h0 = texture(grain, p * 0.22).r;
	float hx = texture(grain, (p + vec2(e, 0.0)) * 0.22).r - h0;
	float hz = texture(grain, (p + vec2(0.0, e)) * 0.22).r - h0;
	float k = (1.0 - smoothstep(20.0, 70.0, length(wpos - cam))) * (1.0 - far_field);
	return vec2(-hx, -hz) * 0.9 * k;
}
