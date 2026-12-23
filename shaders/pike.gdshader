shader_type spatial;
render_mode unshaded, cull_disabled, skip_vertex_transform, shadows_disabled;
// Піка — окрема 3D-жердина. Перші ряди опускають її вперед, задні тримають дедалі вище.
uniform sampler2D hmap : filter_linear, repeat_disable;
uniform float alpha = 1.0;
uniform float now = 0.0;
uniform float lowered = 0.0;
uniform vec4 pike_st = vec4(1.40, 0.10, 0.02, 0.10);
uniform vec4 pike_mo = vec4(4.0, 1.0, 0.0, 1.9);
uniform float brace = 0.0;
uniform float carry = 0.0;
uniform float len = 5.4;
varying float along;
void vertex() {
	vec2 p = mix(vec2(MODEL_MATRIX[0].x, MODEL_MATRIX[0].z), vec2(MODEL_MATRIX[3].x, MODEL_MATRIX[3].z), alpha);
	p += (fract(vec2(INSTANCE_CUSTOM.w * 7.3, INSTANCE_CUSTOM.w * 13.7)) - 0.5) * 0.38;    // живий стрій, не шахівниця
	vec4 cd = INSTANCE_CUSTOM;
	float h = textureLod(hmap, (p + 450.0) / 900.0, 0.0).r;
	float up = mix(0.0, pike_mo.w - 1.52, carry) + 1.52 + (cd.w - 0.5) * 0.10 + sin(now * 2.2 + cd.w * 30.0) * 0.02 * (1.0 + (cd.y > 0.5 && cd.y < 2.0 ? 2.0 : 0.0));
	float low = cd.z < pike_mo.x ? pike_st.z + cd.z * pike_st.w : min(1.30, 0.62 + (cd.z - pike_mo.x) * 0.16);
	float br = brace * step(cd.z, 2.5);
	low = mix(low, 0.72 + cd.z * 0.13, br) + (cd.w - 0.5) * 0.07;
	float jab = sin(now * 4.0 + cd.w * 50.0) * 0.35 * lowered * step(cd.z, 2.5);
	float k = smoothstep(0.0, 1.0, clamp(lowered * 1.9 - min(cd.z * 0.10, 0.6) - cd.w * 0.3, 0.0, 1.0));
	float pitch = mix(up, low, k);
	vec3 f = vec3(cos(cd.x), 0.0, sin(cd.x));
	vec3 d = f * cos(pitch) + vec3(0.0, 1.0, 0.0) * sin(pitch);
	vec2 mvd = vec2(MODEL_MATRIX[3].x - MODEL_MATRIX[0].x, MODEL_MATRIX[3].z - MODEL_MATRIX[0].z);
	d = normalize(d - vec3(mvd.x, 0.0, mvd.y) * 0.35);     // древко відстає від руки
	along = VERTEX.y + 0.5;
	vec3 b = vec3(p.x, h, p.y) + f * 0.35 + vec3(0.0, mix(mix(0.15, 0.62, carry), mix(pike_st.x, 0.02, br), k), 0.0) + d * (jab * (1.0 - br) - pike_st.y * k * (1.0 - br));
	vec3 w = b + d * along * len;
	vec3 v = CAMERA_POSITION_WORLD - w;
	vec3 s = normalize(cross(d, v));
	float width = max(0.055, length(v) * 0.0011);
	w += s * VERTEX.x * width;
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}
void fragment() {
	vec3 c = mix(vec3(0.30, 0.20, 0.12), vec3(0.62, 0.47, 0.30), along);
	ALBEDO = along > 0.955 ? vec3(0.88, 0.90, 0.93) : c * (0.8 + UV.x * 0.4);
}
