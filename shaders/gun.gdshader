shader_type spatial;
render_mode unshaded, cull_disabled, skip_vertex_transform, shadows_disabled;
// Аркебуза — 3D, як і піка: перший ряд цілиться точно туди, куди стріляє, решта тримає на плечі.
#include "motion.gdshaderinc"
uniform sampler2D hmap : filter_linear, repeat_disable;
global uniform float war_alpha;
#define alpha war_alpha
global uniform float war_now;
#define now war_now
uniform float aim = 0.0;
uniform float show = 1.0;
varying float along;
void vertex() {
	vec2 p = m_pos(MODEL_MATRIX, alpha);
	vec4 cd = INSTANCE_CUSTOM; cd.x = m_ang(MODEL_MATRIX, cd.x, alpha);
	p += (fract(vec2(cd.w * 7.3, cd.w * 13.7)) - 0.5) * 0.38;
	float h = textureLod(hmap, (p + 450.0) / 900.0, 0.0).r;
	vec3 f = vec3(cos(cd.x), 0.0, sin(cd.x));
	vec3 r = vec3(-f.z, 0.0, f.x);
	float k = aim * step(cd.z, 0.5) * step(cd.y, 0.5);
	// на плечі: дулом угору й назад; заряджають: прикладом до землі
	float load = aim * step(0.5, cd.z) * step(0.5, fract(cd.w * 5.0 + now * 0.05));
	vec3 rest = normalize(-f * 0.45 + vec3(0.0, 1.0, 0.0));
	vec3 d = normalize(mix(mix(rest, vec3(f.x * 0.12, 1.0, f.z * 0.12), load), f + vec3(0.0, 0.03 + (cd.w - 0.5) * 0.06, 0.0), k));
	vec3 b = vec3(p.x, h, p.y) + r * 0.22 + mix(mix(f * 0.25 + vec3(0.0, 1.05, 0.0), f * 0.45 + vec3(0.0, 0.1, 0.0), load), f * 0.12 + vec3(0.0, 1.72, 0.0), k);
	along = VERTEX.y + 0.5;
	vec3 w = b + d * along * 1.75 * show;
	vec3 v = CAMERA_POSITION_WORLD - w;
	vec3 s = normalize(cross(d, v));
	w += s * VERTEX.x * max(0.11 - along * 0.04, length(v) * 0.0009) * show;
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}
void fragment() {
	ALBEDO = (along < 0.45 ? vec3(0.42, 0.27, 0.16) : vec3(0.36, 0.37, 0.41)) * (0.75 + UV.x * 0.5);
}
