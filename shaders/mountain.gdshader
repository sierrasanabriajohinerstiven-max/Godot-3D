shader_type spatial;
// Montañas: bosque abajo, roca en las laderas empinadas y nieve arriba con borde irregular.
// Se decide por altura y pendiente reales (no por color de vértice) y la neblina lejana
// la pone la niebla del entorno.

uniform sampler2D detail : filter_linear_mipmap, repeat_enable;
uniform float snow_line = 70.0;

varying vec3 wpos;
varying vec3 wnorm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float n1 = texture(detail, wpos.xz * 0.004).r;
	float n2 = texture(detail, wpos.xz * 0.03 + vec2(0.4, 0.1)).r;
	float n3 = texture(detail, vec2(wpos.x + wpos.z, wpos.y * 3.0) * 0.02).r;
	float slope = 1.0 - clamp(wnorm.y, 0.0, 1.0);
	vec3 forest = mix(vec3(0.13, 0.27, 0.13), vec3(0.22, 0.34, 0.17), n2);
	vec3 meadow = vec3(0.36, 0.48, 0.22);
	vec3 rock = mix(vec3(0.36, 0.34, 0.36), vec3(0.55, 0.52, 0.5), n3);
	rock *= 0.85 + 0.3 * n2;
	vec3 snow = vec3(0.93, 0.95, 1.0) * (0.92 + 0.08 * n2);
	float h = wpos.y;
	vec3 col = mix(forest, meadow, smoothstep(0.4, 0.7, n1) * (1.0 - smoothstep(10.0, 30.0, h)));
	float tree_line = 38.0 + n1 * 25.0;
	col = mix(col, rock, max(smoothstep(tree_line - 8.0, tree_line + 8.0, h), smoothstep(0.45, 0.7, slope)));
	float snow_k = smoothstep(snow_line - 10.0 + n2 * 22.0, snow_line + n2 * 22.0, h) * (1.0 - smoothstep(0.55, 0.8, slope));
	col = mix(col, snow, snow_k);
	ALBEDO = col;
	ROUGHNESS = mix(0.95, 0.6, snow_k);
}
