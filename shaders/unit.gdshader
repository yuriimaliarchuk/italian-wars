shader_type spatial;
render_mode unshaded, cull_disabled, skip_vertex_transform, shadows_disabled;
// Боєць — пласка картинка, повернута до камери. Позиція попереднього й теперішнього тику
// їде в матриці екземпляра, тому рух плавний, хоч симуляція рахує лише 20 разів на секунду.
#include "motion.gdshaderinc"
uniform sampler2D atlas : source_color, filter_linear_mipmap;
uniform sampler2D hmap : filter_linear, repeat_disable;
uniform vec2 grid = vec2(4.0, 15.0);
uniform float kinds = 5.0;      // скільки рядів у атласі на один ракурс (збоку, зі спини, в обличчя)
uniform vec2 quad = vec2(2.1, 2.65);
uniform float row = 0.0;
uniform vec3 tint : source_color = vec3(0.7, 0.2, 0.2);
global uniform float war_alpha;
#define alpha war_alpha      // частка тику
global uniform float war_now;
#define now war_now
uniform float aim = 0.0;        // стрільці цілять
uniform float act_ranks = 0.0;  // скільки рядів б'ються
uniform float gait = 5.0;
varying float frame;
varying float flip;
varying float view;
void vertex() {
	vec2 p = m_pos(MODEL_MATRIX, alpha);
	p += (fract(vec2(INSTANCE_CUSTOM.w * 7.3, INSTANCE_CUSTOM.w * 13.7)) - 0.5) * 0.20;    // живий стрій, не шахівниця
	float h = textureLod(hmap, (p + 450.0) / 900.0, 0.0).r;
	vec4 cd = INSTANCE_CUSTOM; cd.x = m_ang(MODEL_MATRIX, cd.x, alpha);
	vec3 r = normalize(vec3(INV_VIEW_MATRIX[0].x, 0.0, INV_VIEW_MATRIX[0].z));
	vec3 up = normalize(mix(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[1].xyz, 0.55));
	vec3 fwd = vec3(cos(cd.x), 0.0, sin(cd.x));
	flip = dot(fwd, r) < 0.0 ? 1.0 : 0.0;
	// ракурс: куди боєць дивиться відносно камери
	float away = dot(fwd, normalize(vec3(-INV_VIEW_MATRIX[2].x, 0.0, -INV_VIEW_MATRIX[2].z)));
	view = away > 0.62 ? 1.0 : (away < -0.62 ? 2.0 : 0.0);
	if (view > 0.5) flip = 0.0;
	float ph = m_gait(MODEL_MATRIX, alpha) / 3.14159 + cd.w * 0.3;
	frame = 0.0;
	float bob = 0.0;
	// ціла частина cd.y — дія, дробова — скільки її минуло (див. soldier_pose.gdshaderinc)
	float ck = floor(cd.y + 0.004), cf = cd.y - ck, tip = 0.0;
	if (ck == 3.0 || ck == 4.0) {
		frame = cf > 0.4 ? 3.0 : 0.0;            // замах і удар
		tip = 0.25 * smoothstep(0.4, 0.6, cf) * (1.0 - smoothstep(0.7, 1.0, cf));
	} else if (ck >= 5.0) {
		frame = 0.0;
		tip = ck == 11.0 ? 0.35 * sin(3.14159 * cf) : ck == 7.0 ? -1.45 * smoothstep(0.0, 0.16, cf) * (1.0 - smoothstep(0.62, 0.98, cf)) : (ck == 8.0 ? -0.6 : -0.22) * sin(3.14159 * cf);
	} else if (ck == 2.0) {
		frame = 0.0;            // стійка
	} else if (cd.y > 0.5) {
		frame = mod(floor(ph), 2.0) + 1.0;
		bob = abs(sin(ph * 3.1416)) * 0.07;
	} else if (cd.z < act_ranks) {
		frame = sin(now * 5.0 + cd.w * 40.0) > -0.2 ? 3.0 : 0.0;
	} else if (aim > 0.5 && cd.z < 0.5) {
		frame = 3.0;
	}
	up = normalize(up * cos(tip) + fwd * sin(tip));
	vec3 w = vec3(p.x, h + bob, p.y) + r * VERTEX.x * quad.x + up * (VERTEX.y + 0.5) * quad.y * (0.94 + cd.w * 0.12);
	// тіло хилиться туди, куди його несе або штовхає
	vec2 mvd = m_vel(MODEL_MATRIX, alpha);
	w += vec3(mvd.x, 0.0, mvd.y) * clamp(0.9 - length(mvd) * 0.5, 0.2, 0.9) * (VERTEX.y + 0.5) * 1.3;
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}
void fragment() {
	vec2 uv = UV;
	if (flip > 0.5) uv.x = 1.0 - uv.x;
	uv = clamp(uv, vec2(0.01), vec2(0.99));
	vec4 t = texture(atlas, (vec2(floor(frame + 0.5), row + floor(view + 0.5) * kinds) + uv) / grid, -0.6);
	if (t.a < 0.42) discard;
	vec3 c = t.rgb;
	float key = smoothstep(0.08, 0.3, min(c.r, c.b) - c.g);
	c = mix(c, tint * (0.35 + c.r * 1.0), key);
	ALBEDO = c * mix(1.03, 0.72, UV.y);
}
