shader_type spatial;
render_mode cull_disabled;
// Follaje con recorte alfa (alpha-to-coverage con MSAA: bordes suaves sin ordenar), viento
// suave, tinte por instancia (color de la MultiMesh), translucidez al contraluz y desvanecido
// del pasto a lo lejos.

uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic;
uniform float translucency = 0.35;
uniform float wind_strength = 0.05;
uniform float fade_dist = 0.0;
uniform float mip_boost = 0.45;

varying float dist;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float sway = sin(TIME * 1.6 + w.x * 0.35 + w.z * 0.27) + 0.5 * sin(TIME * 2.9 + w.x * 0.9);
	float h = max(VERTEX.y, 0.0);
	VERTEX.xz += vec2(sway, sway * 0.6) * wind_strength * h * 0.12 / max(length(MODEL_MATRIX[0].xyz), 0.01);
	dist = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

void fragment() {
	// Las normales son las de la copa, no las de la tarjeta: valen igual por detrás (sin esto, media
	// copa queda a oscuras).
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	vec4 c = texture(tex, UV);
	// Las mipmaps promedian el alfa y el follaje lejano "se deshoja": se compensa con la derivada.
	vec2 px = UV * vec2(textureSize(tex, 0));
	float mip = max(0.0, 0.5 * log2(max(dot(dFdx(px), dFdx(px)), dot(dFdy(px), dFdy(px)))));
	c.a = clamp(c.a * (1.0 + mip * mip_boost), 0.0, 1.0);
	vec3 tint = COLOR.rgb * 2.0;     // color de instancia: 0.5 = sin cambio
	ALBEDO = c.rgb * tint;
	float a = c.a;
	if (fade_dist > 0.0) {
		a *= 1.0 - smoothstep(fade_dist * 0.7, fade_dist, dist);
	}
	ALPHA = a;
	ALPHA_SCISSOR_THRESHOLD = 0.4;
	ALPHA_ANTIALIASING_EDGE = 0.3;
	ROUGHNESS = 0.8;
	SPECULAR = 0.25;
	BACKLIGHT = vec3(translucency) * ALBEDO * vec3(1.6, 1.8, 0.8);
}
