shader_type spatial;
// Стіни, дахи, каміння, дерево хат. Фактура в метрах (UV), висота — у її альфі, з неї рахується рельєф. UV2.x — скільки метрів до землі: внизу мокро й брудно.
#include "air.gdshaderinc"
uniform sampler2D tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform float bump = 0.03;
uniform float rough = 0.92;
uniform float grime = 1.0;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec4 t = texture(tex, UV * 0.5);
	float spot = air_n(vec2(wp.x + wp.z, wp.y) * 0.8) * 0.6 + air_n(vec2(wp.x - wp.z, wp.y) * 2.7) * 0.4;
	vec3 c = t.rgb * COLOR.rgb * mix(0.82, 1.10, spot);
	float low = smoothstep(1.3, 0.0, UV2.x + spot * 0.7 - 0.2) * grime;
	c = mix(c, c * vec3(0.52, 0.47, 0.38), low * 0.75);
	// патьоки під стріхою
	c *= 1.0 - 0.16 * grime * smoothstep(0.55, 0.80, air_n(vec2((wp.x + wp.z) * 3.1, wp.y * 0.35)));
	ALBEDO = c * sunlit(wp.xz);
	ROUGHNESS = rough; SPECULAR = 0.25;
	float near = 1.0 - smoothstep(14.0, 40.0, length(VERTEX));
	vec3 dx = dFdx(VERTEX), dy = dFdy(VERTEX);
	vec3 r1 = cross(dy, NORMAL), r2 = cross(NORMAL, dx);
	float det = dot(dx, r1);
	NORMAL = normalize(abs(det) * NORMAL - sign(det) * (dFdx(t.a) * r1 + dFdy(t.a) * r2) * bump * near);
}
