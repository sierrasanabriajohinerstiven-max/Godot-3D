shader_type sky;
render_mode use_half_res_pass;
// Cielo realista: dispersión atmosférica aproximada (azul profundo arriba, horizonte claro y
// cálido hacia el sol), disco solar con halo y nubes cúmulo volumétricas en 2D (fbm con
// iluminación por el lado del sol). Se usa también para la luz ambiental y los reflejos.

uniform sampler2D cloud_noise : filter_linear_mipmap, repeat_enable;
uniform float cloud_cover = 0.48;
uniform float cloud_speed = 0.004;
uniform vec3 zenith = vec3(0.11, 0.3, 0.68);
uniform vec3 horizon = vec3(0.62, 0.74, 0.86);
uniform vec3 ground = vec3(0.26, 0.27, 0.24);

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) {
		v += a * texture(cloud_noise, p).r;
		p = p * 2.03 + vec2(0.17, 0.31);
		a *= 0.5;
	}
	return v;
}

void sky() {
	vec3 d = EYEDIR;
	vec3 sun = LIGHT0_DIRECTION;
	float cos_s = dot(d, sun);
	float up = max(d.y, 0.0);
	// Atmósfera.
	vec3 col = mix(horizon, zenith, pow(up, 0.45));
	float mie = pow(max(cos_s, 0.0), 6.0);
	col += vec3(1.0, 0.85, 0.65) * mie * 0.35 * (1.0 - up * 0.6);
	col += vec3(1.0, 0.95, 0.85) * pow(max(cos_s, 0.0), 120.0) * 0.8;
	if (d.y < 0.0) {
		col = mix(horizon * 0.9, ground, smoothstep(0.0, 0.25, -d.y));
	}
	// Sol.
	float disk = smoothstep(0.99975, 0.99988, cos_s);
	if (!AT_CUBEMAP_PASS) {
		col += vec3(30.0, 27.0, 22.0) * disk * step(0.0, d.y);
	}
	// Nubes en una capa plana proyectada.
	if (d.y > 0.01) {
		vec2 uv = d.xz / (d.y + 0.08) * 0.18 + vec2(TIME * cloud_speed, TIME * cloud_speed * 0.4);
		float n = fbm(uv);
		float dens = smoothstep(1.0 - cloud_cover, 1.0 - cloud_cover + 0.28, n);
		// Luz: muestra desplazada hacia el sol; si hay más nube ahí, este lado queda en sombra.
		float n2 = fbm(uv + sun.xz * 0.025);
		float shade = clamp(0.62 + (n - n2) * 4.0, 0.35, 1.0);
		vec3 lit = mix(vec3(0.58, 0.62, 0.7), vec3(1.0, 0.98, 0.95), shade);
		lit += vec3(1.0, 0.8, 0.6) * mie * 0.4 * (1.0 - dens);
		float fade = smoothstep(0.01, 0.2, d.y);
		col = mix(col, lit * 1.15, dens * fade * 0.95);
	}
	COLOR = col;
}
