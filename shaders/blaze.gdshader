shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, skip_vertex_transform, shadows_disabled;
// Полум'я пожежі: великий язик, лицем до ока. Розмір — у CUSTOM.y, вдача — у CUSTOM.x.
global uniform float war_now;
varying float sd;
varying float on;
float n2(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); vec4 h = fract(sin(vec4(dot(i, vec2(127.1, 311.7)), dot(i + vec2(1.0, 0.0), vec2(127.1, 311.7)), dot(i + vec2(0.0, 1.0), vec2(127.1, 311.7)), dot(i + vec2(1.0, 1.0), vec2(127.1, 311.7)))) * 43758.5); return mix(mix(h.x, h.y, f.x), mix(h.z, h.w, f.x), f.y); }
void vertex() {
	sd = INSTANCE_CUSTOM.x; on = step(0.05, INSTANCE_CUSTOM.y);
	vec3 c = MODEL_MATRIX[3].xyz; float s = INSTANCE_CUSTOM.y * (0.85 + 0.25 * sin(war_now * (2.0 + sd * 2.0) + sd * 40.0));
	vec3 r = normalize(vec3(INV_VIEW_MATRIX[0].x, 0.0, INV_VIEW_MATRIX[0].z));
	vec3 w = c + r * VERTEX.x * s * 0.9 + vec3(0.0, 1.0, 0.0) * (VERTEX.y + 0.42) * s * 1.5 + vec3(0.5, 0.0, 0.16) * (VERTEX.y + 0.5) * s * 0.5;
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz; NORMAL = vec3(0.0, 0.0, 1.0);
}
void fragment() {
	vec2 p = vec2((UV.x - 0.5) * 2.0, 1.0 - UV.y);      // p.y: 0 знизу, 1 вгорі
	float t = war_now * 1.7 + sd * 30.0;
	float n = n2(vec2(p.x * 2.6 + sd * 20.0, p.y * 3.0 - t * 1.6)) * 0.62 + n2(vec2(p.x * 6.0, p.y * 7.0 - t * 3.1)) * 0.38;
	float body = (1.0 - abs(p.x + (n - 0.5) * 0.7 * p.y) * (1.15 + p.y * 1.1)) * smoothstep(0.0, 0.14, p.y) * (1.0 - p.y);
	float f = smoothstep(0.16, 0.62, body + (n - 0.5) * 0.85);
	ALBEDO = (vec3(1.0, 0.24, 0.04) * f + vec3(1.0, 0.72, 0.28) * smoothstep(0.45, 1.0, f) * 0.9) * 0.62 * on; ALPHA = 1.0;
}
