shader_type spatial;
render_mode cull_disabled, depth_prepass_alpha;
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic;
#include "air.gdshaderinc"
#define now war_now
uniform vec3 tone : source_color = vec3(0.5, 0.6, 0.3);
uniform float part = 0.0;            // 1 — у вершині є середина картки (CUSTOM0): гілка перед самою камерою згортається й не заступає поля
varying float sh;
varying float hue;
void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float s = fract(sin(dot(MODEL_MATRIX[3].xz, vec2(12.9, 78.2))) * 43758.5);
	if (part > 0.5) {
		vec3 mid = (MODEL_MATRIX * vec4(CUSTOM0.xyz, 1.0)).xyz;
		VERTEX = mix(CUSTOM0.xyz, VERTEX, smoothstep(6.0, 9.0, distance(mid, MAIN_CAM_INV_VIEW_MATRIX[3].xyz)));
	}
	VERTEX.xz += vec2(sin(now * 1.1 + w.x * 0.4 + w.y * 0.3), cos(now * 0.9 + w.z * 0.5)) * 0.05 * smoothstep(1.0, 6.0, VERTEX.y);
	VERTEX.y += sin(now * 2.3 + w.x * 1.7 + w.z * 1.3) * 0.02 * smoothstep(1.0, 4.0, VERTEX.y);
	sh = COLOR.r * (0.82 + s * 0.36) * sunlit(MODEL_MATRIX[3].xz);
	hue = fract(s * 7.0) - 0.5;
}
void fragment() {
	vec4 t = texture(tex, UV, -0.5);
	// здалеку дрібне листя усереднюється, і крона рідшала б: підтягуємо
	float lod = max(0.0, log2(max(length(dFdx(UV) * vec2(textureSize(tex, 0))), length(dFdy(UV) * vec2(textureSize(tex, 0))))));
	// картка, видна з ребра, — це риска, а не гілка
	float edge = abs(dot(normalize(cross(dFdx(VERTEX), dFdy(VERTEX))), VIEW));
	ALPHA = clamp(t.a * (1.0 + lod * 0.16), 0.0, 1.0) * mix(1.0, smoothstep(0.10, 0.34, edge), part); ALPHA_SCISSOR_THRESHOLD = 0.42;
	vec3 c = t.rgb * tone * (1.0 + hue * vec3(0.38, 0.10, -0.15));
	ALBEDO = c * sh; ROUGHNESS = 0.92; SPECULAR = 0.08; BACKLIGHT = c * vec3(0.75, 0.85, 0.35) * sh * 0.55;
	if (!FRONT_FACING) NORMAL = -NORMAL;
}
