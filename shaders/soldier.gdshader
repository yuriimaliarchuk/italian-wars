shader_type spatial;
render_mode skip_vertex_transform, cull_front;
// Об'ємний боєць. Екземпляр — ті самі дані, що й у спрайтів: де був, де є, куди дивиться, що робить.
#include "soldier_pose.gdshaderinc"
#include "soldier_look.gdshaderinc"
uniform sampler2D hmap : filter_linear, repeat_disable;
uniform vec3 tint : source_color = vec3(0.7, 0.2, 0.2);
uniform int kind = 0;
uniform float alpha = 1.0;
uniform float now = 0.0;
uniform float aim = 0.0;
uniform float couch = 0.0;
uniform float fear = 0.0;
uniform float rank = 0.0;          // котрий ряд зараз цілиться
void vertex() {
	vec4 cd = INSTANCE_CUSTOM;
	vec2 a = vec2(MODEL_MATRIX[0].x, MODEL_MATRIX[0].z), b = vec2(MODEL_MATRIX[3].x, MODEL_MATRIX[3].z);
	vec2 p = mix(a, b, alpha) + (fract(vec2(cd.w * 7.3, cd.w * 13.7)) - 0.5) * 0.38;
	float speed = length(b - a) / 0.05;
	int id = int(UV.x + 0.5), va = int(UV.y + 0.5);
	cd = smooth_act(cd, alpha);
	vec4 pc = cd;
	if (kind == 1) pc.z = abs(cd.z - rank);
	Pose q = bone_pose(id, kind, pc, now, speed, aim, couch, 0.0, fear);
	q = mul(body(kind, cd, now, speed, fear), q);
	vec3 w = q.r * VERTEX + q.o, n = q.r * NORMAL;
	float size = 0.95 + cd.w * 0.10;
	w *= size;
	if (!wears(va, cd.w, cd.z)) w = vec3(0.0, -5.0, 0.0);
	vec3 f = vec3(cos(cd.x), 0.0, sin(cd.x)), r = vec3(-f.z, 0.0, f.x);
	float h = textureLod(hmap, (p + 450.0) / 900.0, 0.0).r;
	v_obj = VERTEX; v_col = COLOR; v_pat = floor(UV2.x * 0.5 + 0.01); v_metal = UV2.x - v_pat * 2.0; v_rough = UV2.y; v_seed = cd.w; v_tint = tint;
	vec3 wp = vec3(p.x, h, p.y) + r * w.x + vec3(0.0, w.y, 0.0) + f * w.z;
	VERTEX = (VIEW_MATRIX * vec4(wp, 1.0)).xyz;
	NORMAL = normalize((VIEW_MATRIX * vec4(r * n.x + vec3(0.0, n.y, 0.0) + f * n.z, 0.0)).xyz);
}
void fragment() {
	float ro, me; ALBEDO = look(ro, me); ROUGHNESS = ro; METALLIC = me; SPECULAR = 0.4;
}
