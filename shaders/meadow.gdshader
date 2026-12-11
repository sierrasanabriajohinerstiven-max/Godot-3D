shader_type spatial;
// Prado y campo: color de vértice (pasto, zonas secas, tierra junto a la pista) con detalle en
// varias escalas. Junto a la pista la orilla está pisada (tierra que se cuela entre el pasto);
// lejos (alfa del vértice) aparecen parcelas de cultivo con surcos, trigo y setos.

uniform sampler2D grain : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D patches : filter_linear_mipmap_anisotropic, repeat_enable;

varying vec3 wpos;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wpos.xz;
	float fine = texture(grain, p * 0.7).r;
	float mid = texture(grain, p * 0.13 + vec2(0.3, 0.7)).r;
	float big = texture(patches, p * 0.012).r;
	vec3 base = COLOR.rgb;
	float far_field = COLOR.a;
	// Prado cercano.
	vec3 lush = base * vec3(0.84, 0.88, 0.7);
	vec3 dry = base * vec3(1.18, 1.08, 0.78);
	vec3 col = mix(lush, dry, smoothstep(0.45, 0.75, big));
	col *= 0.92 + 0.1 * fine + 0.1 * (mid - 0.5);
	// Toque de luz cálida en las lomas y verde más profundo en los bajos: más agradable a la vista.
	col = mix(col, col * vec3(1.06, 1.04, 0.9), smoothstep(0.55, 0.85, mid) * 0.5);
	// Orilla pisada: donde el vértice ya es tierra, el pasto se rompe en manchas.
	float dirtiness = clamp((base.r - base.g + 0.12) * 4.0, 0.0, 1.0);
	col = mix(col, vec3(0.24, 0.155, 0.085), dirtiness * 0.6 * smoothstep(0.4, 0.6, fine * 0.5 + mid * 0.5));
	// Parcelas lejanas: cuadrícula girada con un tipo de cultivo por parcela.
	float ang = 0.35;
	vec2 q = mat2(vec2(cos(ang), sin(ang)), vec2(-sin(ang), cos(ang))) * p;
	q += (texture(patches, p * 0.004).rg - 0.5) * 30.0;
	vec2 size = vec2(70.0, 45.0);
	vec2 cell = floor(q / size);
	vec2 f = fract(q / size);
	float h = hash(cell);
	vec3 crop;
	if (h < 0.3) {
		crop = vec3(0.42, 0.38, 0.15) * (0.96 + 0.04 * sin(q.y * 2.2));                 // trigo con surcos
	} else if (h < 0.5) {
		crop = vec3(0.24, 0.25, 0.11) * (0.96 + 0.04 * sin(q.x * 3.0));               // tierra arada
	} else if (h < 0.75) {
		crop = vec3(0.17, 0.27, 0.08) * (0.92 + 0.08 * sin(q.y * 1.6));               // pasto cortado
	} else {
		crop = vec3(0.13, 0.22, 0.065);                                                 // pradera
	}
	crop *= 0.9 + 0.2 * mid;
	float hedge = 1.0 - smoothstep(0.0, 0.025, min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y)));
	crop = mix(crop, vec3(0.08, 0.14, 0.05), hedge * 0.6);
	col = mix(col, crop, far_field * 0.55);
	// Alfombra de pasto cercana: briznas finas en varias direcciones, tréboles oscuros y
	// puntas secas; se funde a lo lejos para no parpadear.
	float near_k = 1.0 - smoothstep(18.0, 55.0, length(wpos - CAMERA_POSITION_WORLD));
	float blades = texture(grain, p * vec2(5.3, 1.1)).r * 0.4 + texture(grain, p.yx * vec2(4.7, 1.3) + 0.3).r * 0.35 + texture(grain, p * 0.37 + 0.6).r * 0.25;
	float clover = smoothstep(0.62, 0.7, texture(grain, p * 0.45 + 0.7).r);
	vec3 carpet = col * (0.86 + 0.28 * blades);
	carpet = mix(carpet, carpet * vec3(1.25, 1.12, 0.7), smoothstep(0.62, 0.8, blades) * 0.45);
	carpet = mix(carpet, col * vec3(0.7, 0.85, 0.65), clover * 0.22);
	col = mix(col, carpet, near_k * (1.0 - far_field));
	float dist = length(wpos - CAMERA_POSITION_WORLD);
	float far_k = smoothstep(40.0, 140.0, dist);
	ALBEDO = mix(col, mix(col, base * (0.9 + 0.1 * big), 0.4), far_k * (1.0 - far_field));
	ROUGHNESS = 0.95;
	// Relieve: matas y huecos del pasto (normal perturbada en el espacio de vista).
	float e = 0.05;
	float h0 = texture(grain, p * 0.22).r;
	float hx = texture(grain, (p + vec2(e, 0.0)) * 0.22).r - h0;
	float hz = texture(grain, (p + vec2(0.0, e)) * 0.22).r - h0;
	float bump_k = (1.0 - smoothstep(20.0, 70.0, length(wpos - CAMERA_POSITION_WORLD))) * (1.0 - far_field);
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(-hx * 0.9, 0.0, -hz * 0.9, 0.0)).xyz * bump_k);
	SPECULAR = 0.15;
}
