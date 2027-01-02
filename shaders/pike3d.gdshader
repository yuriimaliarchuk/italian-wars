shader_type spatial;
render_mode cull_disabled, skip_vertex_transform;
// Піка: жердина на два трикутники, завжди повернута до ока, але освітлена як кругла. Руки бійця тримають саме її.
#include "motion.gdshaderinc"
#include "soldier_pose.gdshaderinc"
uniform sampler2D hmap : filter_linear, repeat_disable;
global uniform float war_alpha;
#define alpha war_alpha
global uniform float war_now;
#define now war_now
uniform float fear = 0.0;
uniform float len = 5.4;

varying float along;
void vertex() {
	vec4 cd = INSTANCE_CUSTOM; cd.x = m_ang(MODEL_MATRIX, cd.x, alpha);
	vec2 p = m_pos(MODEL_MATRIX, alpha) + (fract(vec2(cd.w * 7.3, cd.w * 13.7)) - 0.5) * 0.20;
	float h = textureLod(hmap, (p + 450.0) / 900.0, 0.0).r;
	cd = smooth_act(cd, alpha);
	vec3 b, d, hr, hl; float raw = MODEL_MATRIX[1].y, mo = mo_now(raw), fade = mo_fade(raw, alpha); pike_line(cd, now, mo, b, d, hr, hl);
	Pose q = body(0, cd, now, 0.0, fear, mo); b = q.r * b + q.o; d = q.r * d;
	if (fade > 0.0) { vec2 was = mo_was(raw); vec4 c0 = cd; c0.y = was.x; vec3 b0, d0; pike_line(c0, now, was.y, b0, d0, hr, hl); q = body(0, c0, now, 0.0, fear, was.y); b = mix(b, q.r * b0 + q.o, fade); d = normalize(mix(d, q.r * d0, fade)); }
	if (floor(cd.y + 0.004) == 15.0) { float df = cd.y - 15.0; b.y -= 0.19 * smoothstep(0.0, 0.14, df) * (1.0 - smoothstep(0.55, 0.96, df)); }
	// уся людина хилиться з пікою, а вістря ще й відстає: рушили — назад, стали — вперед; на ходу погойдується
	float lean = m_lean(MODEL_MATRIX, alpha), sp = length(m_vel(MODEL_MATRIX, alpha)) * 20.0, st = min(sp, 5.0) * 0.007;
	float turn = -m_roll(MODEL_MATRIX, alpha), g = m_gait(MODEL_MATRIX, alpha) + cd.w * 6.0;
	Pose hv = heft(0, 0, cd, lean, turn, now); b = hv.r * b + hv.o; d = hv.r * d;
	hv = blown(p, vec2(cos(cd.x), sin(cd.x)), cd.w, now); b = hv.r * b + hv.o; d = hv.r * d;
	d = normalize(d + vec3(st * sin(g), st * 0.6 * abs(cos(g)), 0.0) - vec3(0.0, 0.0, 0.10 * lean) * max(0.0, d.y));
	vec3 f = vec3(cos(cd.x), 0.0, sin(cd.x)), r = vec3(-f.z, 0.0, f.x);
	float size = tall(cd.w, 0);
	vec3 wb = vec3(p.x, h, p.y) + (r * b.x + vec3(0.0, b.y, 0.0) + f * b.z) * size, wd = r * d.x + vec3(0.0, d.y, 0.0) + f * d.z;
	along = VERTEX.y + 0.5;
	vec3 w = wb + wd * along * len;
	vec3 v = INV_VIEW_MATRIX[3].xyz - w;
	vec3 s = normalize(cross(wd, v));
	// тонша за півтора пікселя жердина рветься, а світлий і темний бік у два пікселі дають пунктир: здалеку вона рівна
	float px = length(v) * 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y), width = max(0.036, px * mix(1.4, 0.65, smoothstep(28.0, 85.0, length(v)))), round_k = smoothstep(2.5, 6.0, width / px);
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(v) * 0.7 + s * VERTEX.x * 1.4 * round_k + vec3(0.0, 0.5, 0.0) * (1.0 - round_k), 0.0)).xyz);
	w += s * VERTEX.x * width;
	if (cd.w < tossed || floor(cd.y + 0.004) == 14.0) w.y = -50.0;      // кинув, утікаючи, або лишив, щоб гнатись
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
}
void fragment() {
	// наконечник звужується листком, під ним залізні смуги вздовж жердини; сталь матова, а не біла
	float t = (along - 0.953) / 0.047, half_w = t < 0.0 ? 1.0 : (t < 0.25 ? mix(0.75, 1.0, t / 0.25) : (1.0 - t) / 0.75);
	if (abs(UV.x - 0.5) * 2.0 > max(half_w, 0.12)) discard;
	bool tip = t > 0.0 || along > 0.905 && abs(UV.x - 0.5) < 0.22;
	ALBEDO = tip ? vec3(0.30, 0.31, 0.33) * (0.85 + 0.3 * UV.x) : mix(vec3(0.085, 0.052, 0.028), vec3(0.17, 0.110, 0.058), along);
	METALLIC = tip ? 0.55 : 0.0; ROUGHNESS = tip ? 0.42 : 0.75;
}
