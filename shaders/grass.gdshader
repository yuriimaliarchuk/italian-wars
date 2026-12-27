shader_type spatial;
render_mode cull_disabled, skip_vertex_transform;
// Трава росте довкола камери: сітка кущиків їде за нею, а місце кожного рахується зі світової клітинки, тож нічого не пливе.
uniform sampler2D hmap : filter_linear, repeat_disable;
uniform sampler2D macro : source_color, filter_linear, repeat_disable;
uniform sampler2D wear : filter_linear, repeat_disable;
#include "air.gdshaderinc"
#define now war_now
uniform vec2 centre = vec2(0.0);
uniform float cell = 0.8;
uniform float radius = 40.0;
uniform float inner = 0.0;
uniform float tall = 0.42;
varying vec3 col;
float h21(vec2 p) { p = fract(p * vec2(0.1031, 0.1030)); p += dot(p, p.yx + 33.33); return fract((p.x + p.y) * p.x * 7.13); }
void vertex() {
	vec2 g = floor(centre / cell) + MODEL_MATRIX[3].xz;
	float s = h21(g), s2 = h21(g + 17.3), s3 = h21(g - 41.7);
	vec2 p = (g + vec2(s, s2)) * cell;
	vec2 uv = (p + 450.0) / 900.0;
	vec4 m = textureLod(macro, uv, 0.0);
	float d = length(p - centre);
	float k = (1.0 - smoothstep(radius * 0.72, radius, d)) * smoothstep(inner * 0.72, max(inner, 0.001), d + 0.001);
	k *= step(0.30 + s3 * 0.45, m.a) * (0.45 + s * 0.85);
	vec2 wr = textureLod(wear, (p + 300.0) / 600.0, 0.0).rg;
	k *= 1.0 - 0.85 * smoothstep(0.10 + s3 * 0.25, 0.75, wr.r);
	float an = s2 * 6.28; mat2 r = mat2(vec2(cos(an), sin(an)), vec2(-sin(an), cos(an)));
	vec2 o = r * VERTEX.xz * (cell / 0.8);
	float up = VERTEX.y;
	vec2 wind = vec2(sin(now * 1.7 + p.x * 0.23 + p.y * 0.11), cos(now * 1.3 + p.y * 0.19)) * 0.10 + vec2(0.07, 0.02);
	vec3 w = vec3(p.x + o.x * (0.4 + k * 0.6), textureLod(hmap, uv, 0.0).r - 0.02 + up * tall * k, p.y + o.y * (0.4 + k * 0.6));
	w.xz += wind * up * up * k;
	if (k < 0.04) w.y -= 3.0;
	col = m.rgb * mix(0.90, 1.50, up) * mix(vec3(0.95, 1.0, 0.85), vec3(1.30, 1.15, 0.72), s3 * s3) * (0.88 + s * 0.28);
	col = mix(col, vec3(0.13, 0.018, 0.012), 0.65 * smoothstep(0.12 + s * 0.2, 0.7, wr.g));
	col = lit_field(col) * sunlit(p);      // так само, як земля
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	NORMAL = normalize((VIEW_MATRIX * vec4(o.x * 0.25, 1.0, o.y * 0.25, 0.0)).xyz);
}
void fragment() {
	ALBEDO = col; ROUGHNESS = 0.9; SPECULAR = 0.1;
	BACKLIGHT = col * 0.3;
}
