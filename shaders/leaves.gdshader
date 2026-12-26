shader_type spatial;
render_mode cull_disabled, depth_prepass_alpha;
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic;
#include "air.gdshaderinc"
#define now war_now
uniform vec3 tone : source_color = vec3(0.5, 0.6, 0.3);
varying float sh;
void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float s = fract(sin(dot(MODEL_MATRIX[3].xz, vec2(12.9, 78.2))) * 43758.5);
	VERTEX.xz += vec2(sin(now * 1.1 + w.x * 0.4 + w.y * 0.3), cos(now * 0.9 + w.z * 0.5)) * 0.05 * smoothstep(1.0, 6.0, VERTEX.y);
	sh = COLOR.r * (0.8 + s * 0.4) * sunlit(MODEL_MATRIX[3].xz);
}
void fragment() {
	vec4 t = texture(tex, UV, -0.7);
	ALPHA = t.a; ALPHA_SCISSOR_THRESHOLD = 0.42;
	ALBEDO = t.rgb * tone * sh; ROUGHNESS = 0.8; SPECULAR = 0.2; BACKLIGHT = tone * 0.25 * sh;
	if (!FRONT_FACING) NORMAL = -NORMAL;
}
