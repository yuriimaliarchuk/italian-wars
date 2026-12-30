shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, skip_vertex_transform, shadows_disabled;
#include "motion.gdshaderinc"
uniform sampler2D hmap : filter_linear, repeat_disable;
global uniform float war_alpha;
#define alpha war_alpha
global uniform vec3 war_sun;             // куди світить: від землі до сонця
uniform vec2 quad = vec2(1.5, 1.0);
uniform vec4 sel : source_color = vec4(0.0);     // позначка під ногами: вибраний, ціль, місце в майбутньому строю
uniform bool ring = false;             // повна картинка: м'яке світло на траві, що зливається в одну пляму під усім загоном
uniform float dot_size = 1.15;
uniform vec2 kite = vec2(0.84, 1.25);     // ромб під вибраним бійцем: ширина й довжина, гострим кутом уперед
uniform float blob = 9999.0;             // з якої віддалі замість справжньої тіні пляма
varying flat float v_far;
varying flat float v_kite;
void vertex() {
	vec2 p = m_pos(MODEL_MATRIX, alpha);
	p += (fract(vec2(INSTANCE_CUSTOM.w * 7.3, INSTANCE_CUSTOM.w * 13.7)) - 0.5) * 0.20;    // живий стрій, не шахівниця
	float h = textureLod(hmap, (p + 450.0) / 900.0, 0.0).r;
	{ float fr = fract(INSTANCE_CUSTOM.w * 61.7); v_far = length(CAMERA_POSITION_WORLD - vec3(p.x, h + 1.0, p.y)) * (0.94 + 0.12 * fr); }
	vec2 q = sel.a > 0.0 && ring ? vec2(dot_size) : sel.a > 0.0 ? vec2(max(dot_size, length(CAMERA_POSITION_WORLD - vec3(p.x, h, p.y)) * 0.006)) : quad;
	vec2 o = sel.a > 0.0 ? vec2(0.0) : vec2(0.3, 0.15);
	vec2 at = VERTEX.xy * q;
	// свій вибраний — зелений ромб, повернутий туди, куди дивиться боєць; ворожа ціль лишається плямою
	v_kite = ring && sel.a > 0.0 && sel.g > sel.r ? 1.0 : 0.0;
	if (v_kite > 0.5) {
		float a = m_ang(MODEL_MATRIX, INSTANCE_CUSTOM.x, alpha), big = max(1.0, length(CAMERA_POSITION_WORLD - vec3(p.x, h, p.y)) * 0.0085);
		vec2 f = vec2(cos(a), sin(a)); at = (vec2(-f.y, f.x) * VERTEX.x * kite.x + f * VERTEX.y * kite.y) * min(big, 1.7);
	}
	if (ring && sel.a <= 0.0) {
		// тінь здалеку: смуга від ніг геть від сонця, завдовжки як справжня; кожен кут лежить на своїй землі
		vec2 aw = -normalize(war_sun.xz + vec2(1e-4)); float len = min(quad.y * 1.75 * length(war_sun.xz) / max(war_sun.y, 0.08), 9.0);
		vec2 c = p + aw * len * 0.46 + vec2(-aw.y, aw.x) * VERTEX.x * quad.x * 0.72 + aw * VERTEX.y * len;
		vec3 g = vec3(c.x, textureLod(hmap, (c + 450.0) / 900.0, 0.0).r + 0.10, c.y);
		VERTEX = (VIEW_MATRIX * vec4(g, 1.0)).xyz; NORMAL = vec3(0.0, 0.0, 1.0);
	} else {
	vec3 w = vec3(p.x + o.x + at.x, h + 0.09, p.y + o.y + at.y);
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
	}
}
void fragment() {
	float d = length(UV - 0.5);
	ALBEDO = sel.a > 0.0 ? sel.rgb * (d < 0.3 ? 1.0 : 0.35) : vec3(0.10, 0.08, 0.05);
	if (v_kite > 0.5) {
		// передній кут довший за задній, тож видно, де перед
		vec2 k = vec2(abs(UV.x - 0.5) * 2.0, (0.5 - UV.y) * 2.0); k.y = k.y + 0.24;
		float e = k.x + (k.y > 0.0 ? k.y / 1.24 : -k.y / 0.76), aa = fwidth(e) * 1.2;
		float rim = smoothstep(1.0, 1.0 - aa, e) * smoothstep(0.80 - aa, 0.80, e);
		ALBEDO = sel.rgb * mix(0.45, mix(0.62, 1.05, smoothstep(35.0, 110.0, v_far)), rim); ALPHA = sel.a * max(rim * 0.95, mix(0.16, 0.38, smoothstep(50.0, 130.0, v_far)) * step(e, 0.85));
	}
	else if (ring && sel.a <= 0.0) { if (v_far < blob) discard; vec2 e = abs(UV - 0.5) * 2.0; ALBEDO = vec3(0.022, 0.030, 0.040); ALPHA = smoothstep(1.0, 0.25, e.x) * smoothstep(1.0, 0.55, e.y) * 0.50; }
	else if (ring) { ALBEDO = sel.rgb; float s = smoothstep(0.5, 0.0, d); ALPHA = sel.a * 0.19 * s; }
	else ALPHA = sel.a > 0.0 ? sel.a * smoothstep(0.46, 0.38, d) : smoothstep(0.5, 0.1, length(UV - 0.5)) * 0.42;
}
