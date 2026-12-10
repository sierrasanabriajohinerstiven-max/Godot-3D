shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// Partícula suave (polvo, barro): mira siempre a la cámara, color y transparencia de la
// partícula y borde redondo difuminado calculado aquí (sin textura).

uniform float lit = 1.0;   // 1 = color tal cual; < 1 = algo más oscuro en sombra aproximada

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
}

void fragment() {
	float d = length(UV - 0.5) * 2.0;
	float soft = clamp(1.0 - d, 0.0, 1.0);
	ALBEDO = COLOR.rgb * lit;
	ALPHA = clamp(COLOR.a, 0.0, 1.0) * soft * soft;
}
