shader_type spatial;
render_mode skip_vertex_transform, cull_disabled, shadows_disabled, specular_disabled;
global uniform vec3 war_sun_c;
global uniform float war_now;
// Далекий боєць — картинка справжньої моделі, знята з восьми боків і під двома кутами (tools/bake_sprites.gd), як у Medieval II.
#include "motion.gdshaderinc"
uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D hmap : filter_linear, repeat_disable;
uniform vec3 tint : source_color = vec3(0.7, 0.2, 0.2);
uniform vec2 size = vec2(2.4, 2.8);      // метрів на клітинку
uniform int kind = 0;
global uniform float war_alpha;
#define alpha war_alpha
uniform float aim = 0.0;
uniform float couch = 0.0;
uniform vec3 aim_rank = vec3(0.0, 0.0, 1.0);
uniform float gain = 1.0;
uniform vec3 side_c : source_color = vec3(0.6, 0.15, 0.12);          // барва війська
varying flat vec3 dye;
vec3 own_cloth(float s) {
	float k = fract(s * 19.0);
	return k < 0.28 ? vec3(0.105, 0.068, 0.040) : (k < 0.50 ? vec3(0.170, 0.132, 0.082) : (k < 0.68 ? vec3(0.050, 0.050, 0.055) : (k < 0.84 ? vec3(0.090, 0.092, 0.060) : vec3(0.200, 0.185, 0.150))));
}
varying flat vec2 cell;
varying flat float shade;
varying flat float seed;
void vertex() {
	vec4 cd = INSTANCE_CUSTOM; float a = m_ang(MODEL_MATRIX, cd.x, alpha);
	vec2 p = m_pos(MODEL_MATRIX, alpha) + (fract(vec2(cd.w * 7.3, cd.w * 13.7)) - 0.5) * 0.20;
	float h = textureLod(hmap, (p + 450.0) / 900.0, 0.0).r, ck = floor(cd.y + 0.004), cf = cd.y - ck, sp = length(m_vel(MODEL_MATRIX, alpha)) * 20.0;
	vec3 mid = vec3(p.x, h + size.y * 0.40, p.y), to = mid - CAMERA_POSITION_WORLD; float d = length(to); to /= d;
	float side = mod(floor((a - atan(to.z, to.x)) / 0.7853982 + 0.5), 8.0), high = step(0.62, -asin(clamp(to.y, -1.0, 1.0)));
	float f = 0.0;
	if (ck == 3.0 || ck == 4.0 || ck == 5.0) f = cf > 0.5 ? 6.0 : 5.0;
	else if (sp > 0.5 && ck < 2.0) { f = kind == 5 && couch > 0.5 ? 7.0 : 1.0 + mod(floor((m_gait(MODEL_MATRIX, alpha) / 6.2832 + (kind < 4 ? fract(cd.w * 61.7) : 0.0)) * 4.0), 4.0); }
	else if (aim > 0.5 && (kind == 6 || abs(cd.z - aim_rank.y) < 0.5)) f = 7.0;
	cell = vec2(f, high * 8.0 + side);
	dye = mix(mix(vec3(dot(tint, vec3(0.30, 0.55, 0.15))), tint, 0.68) * 0.78, mix(own_cloth(cd.w), tint, 0.16), fract(cd.w * 7.7) < 0.46 ? 0.10 : 0.86);
	dye = mix(dye, side_c * 1.2, kind == 5 ? 0.72 : 0.62);
	seed = cd.w; shade = 0.86 + 0.30 * fract(cd.w * 31.0);
	float tl = kind < 5 ? 0.94 + 0.17 * fract(cd.w * 41.3) : 1.0;
	// лежачий чи збитий із ніг — картинка хилиться
	float lay = ck == 7.0 ? 1.35 * smoothstep(0.0, 0.16, cf) * (1.0 - smoothstep(0.62, 0.98, cf)) * (fract(cd.w * 3.1) < 0.5 ? 1.0 : -1.0) : 0.0;
	vec2 q = VERTEX.xy * size * tl; q.y += 0.4 * size.y; q = vec2(q.x * cos(lay) - q.y * sin(lay), q.x * sin(lay) + q.y * cos(lay)); q.y -= 0.4 * size.y;
	vec3 c = (VIEW_MATRIX * vec4(mid, 1.0)).xyz;
	// трохи ближче до камери, щоб ноги не тонули в землі, але того самого розміру
	float k = 1.0 - 1.3 / max(d, 2.0);
	VERTEX = (c + vec3(q, 0.0)) * k;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}
void fragment() {
	vec2 uv = clamp(UV, vec2(0.012), vec2(0.988)), st = vec2(16.0, 16.0);
	vec2 at = (cell + uv) / st;
	vec4 t = texture(atlas, at, -0.5); float m = texture(atlas, at + vec2(0.5, 0.0), -0.5).r;
	// на віддалі дрібне зникає з мипмап: поріг трохи нижчий, щоб бійці не худнули
	if (t.a < 0.36) discard;
	ALBEDO = (t.rgb * 0.60 + dye * m * 0.80) * shade * gain; ROUGHNESS = 1.0;
	NORMAL = normalize(vec3((UV.x - 0.5) * 2.2, 0.62 - 0.5 * UV.y, 0.75)); BACKLIGHT = ALBEDO * 0.35;
	float hi = max(t.r, max(t.g, t.b)), lo = min(t.r, min(t.g, t.b)), steel = smoothstep(0.18, 0.40, hi) * smoothstep(0.30, 0.10, (hi - lo) / max(hi, 0.01)) * (1.0 - m);
	float wink = pow(max(0.0, sin(war_now * (0.35 + 0.5 * fract(seed * 17.0)) + seed * 91.0)), 30.0);
	EMISSION = war_sun_c * steel * (0.03 + 0.55 * wink);
}
