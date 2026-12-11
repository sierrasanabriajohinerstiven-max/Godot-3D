shader_type spatial;
// Prado y campo: color de vértice (pasto, zonas secas, tierra junto a la pista) con detalle en
// varias escalas. Junto a la pista la orilla está pisada (tierra que se cuela entre el pasto);
// lejos (alfa del vértice) aparecen parcelas de cultivo con surcos, trigo y setos.

#include "res://shaders/meadow_inc.gdshaderinc"

uniform sampler2D grain : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D patches : filter_linear_mipmap_anisotropic, repeat_enable;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	ALBEDO = meadow_albedo(wpos, COLOR.rgb, COLOR.a, CAMERA_POSITION_WORLD, grain, patches);
	ROUGHNESS = 0.95;
	SPECULAR = 0.15;
	vec2 s = meadow_slope(wpos, CAMERA_POSITION_WORLD, COLOR.a, grain);
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(s.x, 0.0, s.y, 0.0)).xyz);
}
