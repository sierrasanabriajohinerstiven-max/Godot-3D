shader_type spatial;
// Tierra de la pista: tono cálido y limpio con grano fino, variación suave de color y trazadas
// apenas más oscuras donde pasan las ruedas. Discreta a propósito: el detalle se nota al moverse
// sin ensuciar la imagen. UV: x = metros desde el centro, y = metros recorridos.

uniform sampler2D grain : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D clods : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float half_w = 7.0;

void fragment() {
	vec2 uv = UV;
	float fine = texture(grain, uv * 0.8).r;
	float mid = texture(grain, uv * 0.18 + vec2(0.37, 0.11)).r;
	float big = texture(clods, uv * 0.04).r;
	// Trazada: una banda ancha y suave en el centro de cada carril, que serpentea despacio.
	float wob = (texture(clods, vec2(uv.y * 0.004, 0.5)).r - 0.5) * 1.2;
	float lat = abs(uv.x + wob);
	float line = smoothstep(1.6, 0.0, abs(lat - 2.2)) * 0.6 + smoothstep(1.2, 0.0, lat) * 0.3;
	// Marcas de neumático muy finas y tenues dentro de la trazada.
	float marks = smoothstep(0.66, 0.8, texture(grain, vec2(uv.x * 2.5, uv.y * 0.015)).r) * line;
	float on_track = 1.0 - smoothstep(half_w - 0.4, half_w + 0.4, abs(uv.x));
	vec3 base = COLOR.rgb;
	vec3 warm = base * vec3(1.04, 1.0, 0.95);
	vec3 col = mix(warm, base * vec3(0.95, 0.92, 0.9), smoothstep(0.35, 0.7, big));
	col *= 0.9 + 0.1 * fine + 0.08 * (mid - 0.5);
	col *= 1.0 - (line * 0.07 + marks * 0.06) * on_track;
	ALBEDO = col;
	ROUGHNESS = 0.95 - line * 0.08 * on_track;
}
