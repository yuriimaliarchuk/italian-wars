shader_type spatial;
render_mode skip_vertex_transform, cull_front;
// Полеглий: падає або летить по дузі, лягає й лишається на полі. Матриця екземпляра — дані, як у corpse.gdshader.
#include "soldier_pose.gdshaderinc"
#include "soldier_look.gdshaderinc"
uniform int kind = 0;
uniform float now = 0.0;
void vertex() {
	vec3 a = MODEL_MATRIX[0].xyz, b = MODEL_MATRIX[1].xyz;
	float s = MODEL_MATRIX[2].y;
	float T = max(0.5, 2.0 * b.x / 9.8), t = clamp(now - a.x, 0.0, T), u = t / T;
	vec3 p = MODEL_MATRIX[3].xyz - vec3(a.y, 0.0, a.z) * (T - t);
	p.y += max(0.0, b.x * t - 4.9 * t * t);
	int id = int(UV.x + 0.5), va = int(UV.y + 0.5);
	vec4 cd = vec4(0.0, 0.0, 9.0, s);
	bool kneel = MODEL_MATRIX[2].z > 0.5;      // здався: на колінах, без зброї
	if (kneel) cd.y = 0.0;
	Pose q = bone_pose(id, kind, cd, 0.0, 0.0, 0.0, 0.0, kneel ? 0.0 : 1.0, 0.0);
	vec3 w = q.r * VERTEX + q.o, n = q.r * NORMAL;
	bool cav = kind >= 5, horse = id >= 20;
	mat3 lay; vec3 mv;
	if (cav && horse) { lay = rz(-1.45 * u * u); mv = vec3(0.0, 0.25 * u, 0.0); }
	else {
		// горілиць або долілиць, у польоті ще й перекидається
		float face = fract(s * 41.0) < 0.5 ? 1.0 : -1.0;
		lay = rx(face * 1.5 * u * u + step(1.0, b.x) * (1.0 - u) * 6.2832 * floor(1.0 + b.x * 0.2));
		mv = vec3(cav ? 1.1 * u : 0.0, 0.14 * u, 0.0);
		if (cav) w.y -= 0.66;
	}
	if (kneel) { float d = smoothstep(0.0, 1.0, u); lay = rx(0.28 * d); mv = vec3(0.0, -0.44 * d, 0.0); }
	w = lay * w + mv; n = lay * n;
	if (!wears(va, s, 9.0) || ((cav || kneel) && (id == 10 || (kneel && id == 11)))) w = vec3(0.0, -5.0, 0.0);
	vec3 f = vec3(cos(b.y), 0.0, sin(b.y)), r = vec3(-f.z, 0.0, f.x);
	v_obj = VERTEX; v_col = COLOR; v_pat = floor(UV2.x * 0.5 + 0.01); v_metal = UV2.x - v_pat * 2.0; v_rough = UV2.y; v_seed = s; v_tint = INSTANCE_CUSTOM.rgb;
	VERTEX = (VIEW_MATRIX * vec4(p - vec3(0.0, 0.08, 0.0) + r * w.x + vec3(0.0, w.y, 0.0) + f * w.z, 1.0)).xyz;
	NORMAL = normalize((VIEW_MATRIX * vec4(r * n.x + vec3(0.0, n.y, 0.0) + f * n.z, 0.0)).xyz);
}
void fragment() {
	float ro, me; ALBEDO = look(ro, me) * 0.8; ROUGHNESS = ro; METALLIC = me; SPECULAR = 0.3;
}
