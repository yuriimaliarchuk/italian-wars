shader_type spatial;
render_mode cull_disabled;
// Далекі пагорби: ліси плямами, луки й скелі, щоб обрій не був гладким.
#include "air.gdshaderinc"
uniform sampler2D detail : filter_linear_mipmap, repeat_enable;
varying vec3 wp;
varying float sunny;
void vertex() { wp = VERTEX; sunny = sunlit(wp.xz); }
void fragment() {
	float a = texture(detail, wp.xz / 900.0).b, b = texture(detail, wp.xz / 170.0).b, c = texture(detail, wp.xz / 45.0).g;
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 g = COLOR.rgb * COLOR.rgb * (0.7 + b * 0.7);
	float wood = smoothstep(0.50, 0.58, a * 0.6 + b * 0.4 + (c - 0.5) * 0.10);
	g = mix(g, vec3(0.030, 0.052, 0.018) * (0.7 + c * 0.7), wood * 0.9);
	g = mix(g, vec3(0.22, 0.21, 0.19) * (0.6 + c * 0.8), smoothstep(0.80, 0.62, wn.y) * 0.9);
	ALBEDO = g * sunny; ROUGHNESS = 1.0; SPECULAR = 0.05;
}
