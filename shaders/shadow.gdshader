shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, skip_vertex_transform, shadows_disabled;
#include "motion.gdshaderinc"
uniform sampler2D hmap : filter_linear, repeat_disable;
global uniform float war_alpha;
#define alpha war_alpha
uniform vec2 quad = vec2(1.5, 1.0);
uniform vec4 sel : source_color = vec4(0.0);     // позначка під ногами: вибраний, ціль, місце в майбутньому строю
uniform bool ring = false;             // повна картинка: м'яке світло на траві, що зливається в одну пляму під усім загоном
uniform float dot_size = 1.15;
uniform float blob = 9999.0;             // з якої віддалі замість справжньої тіні пляма
varying flat float v_far;
void vertex() {
	vec2 p = m_pos(MODEL_MATRIX, alpha);
	p += (fract(vec2(INSTANCE_CUSTOM.w * 7.3, INSTANCE_CUSTOM.w * 13.7)) - 0.5) * 0.20;    // живий стрій, не шахівниця
	float h = textureLod(hmap, (p + 450.0) / 900.0, 0.0).r;
	{ float fr = fract(INSTANCE_CUSTOM.w * 61.7); v_far = length(CAMERA_POSITION_WORLD - vec3(p.x, h + 1.0, p.y)) * (0.94 + 0.12 * fr); }
	vec2 q = sel.a > 0.0 && ring ? vec2(dot_size) : sel.a > 0.0 ? vec2(max(dot_size, length(CAMERA_POSITION_WORLD - vec3(p.x, h, p.y)) * 0.006)) : quad;
	vec2 o = sel.a > 0.0 ? vec2(0.0) : vec2(0.3, 0.15);
	vec3 w = vec3(p.x + o.x + VERTEX.x * q.x, h + 0.09, p.y + o.y + VERTEX.y * q.y);
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}
void fragment() {
	float d = length(UV - 0.5);
	ALBEDO = sel.a > 0.0 ? sel.rgb * (d < 0.3 ? 1.0 : 0.35) : vec3(0.10, 0.08, 0.05);
	if (ring && sel.a <= 0.0) { if (v_far < blob) discard; ALBEDO = vec3(0.05, 0.05, 0.03); ALPHA = smoothstep(0.5, 0.12, d) * 0.5; }
	else if (ring) { ALBEDO = sel.rgb; float s = smoothstep(0.5, 0.0, d); ALPHA = sel.a * 0.19 * s; }
	else ALPHA = sel.a > 0.0 ? sel.a * smoothstep(0.46, 0.38, d) : smoothstep(0.5, 0.1, length(UV - 0.5)) * 0.42;
}
