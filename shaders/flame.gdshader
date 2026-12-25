shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, skip_vertex_transform, shadows_disabled, fog_disabled;
// Полум'я смолоскипа: завжди лицем до ока, здалеку не зникає.
global uniform float war_now;
#define now war_now
uniform float power = 1.0;
varying float sd;
void vertex() {
	sd = INSTANCE_CUSTOM.x;
	vec3 c = MODEL_MATRIX[3].xyz; float d = distance(c, INV_VIEW_MATRIX[3].xyz);
	float fl = 0.85 + 0.15 * sin(now * 11.0 + sd * 40.0) + 0.10 * sin(now * 23.0 + sd * 90.0);
	float s = max(0.52, d * 0.0060) * power * fl * step(0.5, INSTANCE_CUSTOM.y);
	vec3 r = normalize(vec3(INV_VIEW_MATRIX[0].x, 0.0, INV_VIEW_MATRIX[0].z));
	vec3 w = c + r * (VERTEX.x + sin(now * 5.0 + sd * 30.0) * 0.12 * (VERTEX.y + 0.5)) * s + vec3(0.0, 1.0, 0.0) * (VERTEX.y + 0.36) * s * 1.35;
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz; NORMAL = vec3(0.0, 0.0, 1.0);
}
void fragment() {
	vec2 p = (UV - vec2(0.5, 0.62)) * 2.0; p.x += sin(UV.y * 9.0 - now * 13.0 + sd * 50.0) * 0.10 * (1.0 - UV.y);
	float taper = mix(0.12, 0.62, smoothstep(0.0, 0.75, UV.y)) * (1.0 - smoothstep(0.80, 1.0, UV.y) * 0.5);
	float core = smoothstep(taper, taper * 0.2, abs(p.x)) * smoothstep(0.0, 0.25, UV.y) * smoothstep(1.0, 0.86, UV.y);
	float halo = exp(-dot(p, p) * 3.2) * 0.22;
	ALBEDO = vec3(1.0, 0.42, 0.10) * (core * 2.2 + halo) + vec3(1.0, 0.85, 0.45) * pow(core, 3.0) * 2.0; ALPHA = 1.0;
}
