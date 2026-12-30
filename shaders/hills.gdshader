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
	// лани й межі між ними: видно на пологому й не надто далеко
	vec2 q = mat2(vec2(0.91, 0.41), vec2(-0.41, 0.91)) * wp.xz + (b - 0.5) * 26.0, cl = floor(q / vec2(96.0, 68.0)), in_c = fract(q / vec2(96.0, 68.0));
	float hs = fract(sin(dot(cl, vec2(12.9898, 78.233))) * 43758.5), flat_l = smoothstep(0.93, 0.985, wn.y) * smoothstep(1700.0, 700.0, length(wp.xz));
	vec3 crop = hs < 0.28 ? vec3(0.235, 0.190, 0.075) : (hs < 0.52 ? vec3(0.090, 0.115, 0.036) : (hs < 0.72 ? vec3(0.125, 0.088, 0.048) : vec3(0.145, 0.150, 0.058)));
	g = mix(g, crop * (0.75 + c * 0.5), flat_l * 0.80);
	vec2 rim = min(in_c, 1.0 - in_c) * vec2(96.0, 68.0);
	g = mix(g, vec3(0.030, 0.045, 0.016), smoothstep(4.5, 1.8, min(rim.x, rim.y)) * flat_l * step(0.35, fract(hs * 7.0)) * 0.85);
	float wood = smoothstep(0.50, 0.58, a * 0.6 + b * 0.4 + (c - 0.5) * 0.10);
	g = mix(g, vec3(0.030, 0.052, 0.018) * (0.7 + c * 0.7), wood * 0.9);
	g = mix(g, vec3(0.22, 0.21, 0.19) * (0.6 + c * 0.8), smoothstep(0.80, 0.62, wn.y) * 0.9);
	ALBEDO = g * sunny; ROUGHNESS = 1.0; SPECULAR = 0.05;
}
