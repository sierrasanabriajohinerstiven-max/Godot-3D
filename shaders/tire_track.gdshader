shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// Huella de neumático de tacos sobre tierra: surco más oscuro y compacto, con la marca de
// los tacos en diagonal y bordes de tierra levantada. UV: x = través (0..1), y = metros.

uniform sampler2D grain : filter_linear_mipmap, repeat_enable;

void fragment() {
	float x = UV.x * 2.0 - 1.0;
	float edge = 1.0 - smoothstep(0.65, 1.0, abs(x));
	float g = texture(grain, vec2(UV.x * 0.4, UV.y * 0.8)).r;
	// Tacos: bloques alternados en "V".
	float lug = step(0.5, fract(UV.y * 5.5 + abs(x) * 0.6));
	float lip = smoothstep(0.55, 0.85, abs(x)) * (1.0 - smoothstep(0.85, 1.0, abs(x)));
	vec3 groove = vec3(0.06, 0.033, 0.017) * (0.85 + 0.3 * g);
	ALBEDO = mix(groove * (0.9 + 0.15 * lug), vec3(0.19, 0.11, 0.06), lip * 0.7);
	ROUGHNESS = 0.8 - lug * 0.1;
	ALPHA = edge * (0.42 + 0.12 * lug) * (0.7 + 0.5 * g) * clamp(1.0 - lip * 0.3, 0.0, 1.0);
	float dr = 1.0 - (1.0 - lug) * 0.4;
	NORMAL_MAP = vec3(0.5 + x * lip * 0.25, 0.5 + (lug - 0.5) * 0.12, 1.0);
	AO = dr;
}
