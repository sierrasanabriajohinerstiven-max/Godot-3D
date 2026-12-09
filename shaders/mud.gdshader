shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled;
// Barro: una zona más oscura y húmeda con borde irregular que se funde con la tierra, algo de
// brillo de humedad y unos pocos charquitos pequeños. Sin reflejos fuertes.
// UV: x = metros laterales, y = metros desde el inicio de la zona.

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float half_w = 6.0;
uniform float len = 30.0;

void fragment() {
	vec2 uv = UV;
	float n_big = texture(noise, uv * 0.06).r;
	float n_mid = texture(noise, uv * 0.25 + vec2(0.3, 0.6)).r;
	float n_fine = texture(noise, uv * 1.1).r;
	float edge = min(half_w - abs(uv.x), min(uv.y, len - uv.y));
	edge += (n_big - 0.5) * 3.0 + (n_mid - 0.5) * 0.8;
	float alpha = smoothstep(-0.3, 2.0, edge) * 0.92;
	float puddle = smoothstep(0.7, 0.74, n_big * 0.6 + n_mid * 0.4) * smoothstep(1.0, 3.0, edge);
	vec3 mud = mix(vec3(0.33, 0.23, 0.15), vec3(0.4, 0.29, 0.19), n_fine);
	mud *= 0.92 + 0.12 * n_mid;
	vec3 water = vec3(0.27, 0.2, 0.14);
	ALBEDO = mix(mud, water, puddle);
	ROUGHNESS = mix(0.8, 0.45, puddle);
	SPECULAR = 0.3;
	ALPHA = alpha;
}
