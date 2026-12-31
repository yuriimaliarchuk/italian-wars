shader_type spatial;
// Кора: поздовжні борозни дуба чи біла береста з чорними рисками; з північного боку й унизу — мох.
#include "air.gdshaderinc"
uniform vec3 tone : source_color = vec3(0.35, 0.29, 0.22);
uniform float birch = 0.0;
varying vec3 vp;
varying vec3 vn;
varying float sun;
void vertex() {
	vp = VERTEX; vn = NORMAL;
	// сучок перед самою камерою згортається до своєї осі (CUSTOM0); у стовбура w = 0
	if (CUSTOM0.w > 0.5) VERTEX = mix(CUSTOM0.xyz, VERTEX, smoothstep(5.0, 8.0, distance((MODEL_MATRIX * vec4(CUSTOM0.xyz, 1.0)).xyz, MAIN_CAM_INV_VIEW_MATRIX[3].xyz)));
	sun = 0.85 + 0.25 * fract(sin(dot(MODEL_MATRIX[3].xz, vec2(12.9, 78.2))) * 43758.5);
	sun *= sunlit(MODEL_MATRIX[3].xz);
}
float ridge(vec3 p, vec3 n) {
	float a = air_n(vec2(n.x * 7.0 + p.x * 3.0, p.y * 1.7)) + air_n(vec2(n.z * 7.0 + p.z * 3.0 + 31.0, p.y * 1.9));
	float b = air_n(vec2(n.x * 17.0 + 5.0, p.y * 5.0)) + air_n(vec2(n.z * 17.0, p.y * 5.5 + 9.0));
	return a * 0.34 + b * 0.16;
}
void fragment() {
	float h = ridge(vp, vn);
	vec3 c = tone * mix(0.45, 1.45, smoothstep(0.25, 0.72, h));
	float line = smoothstep(0.62, 0.74, air_n(vec2((vn.x + vn.z) * 2.5, vp.y * 14.0)));
	c = mix(c, mix(tone * (0.85 + 0.3 * h), vec3(0.05), line * 0.85), birch * smoothstep(0.3, 1.6, vp.y));
	float moss = smoothstep(0.45, 0.85, h + 0.35 * smoothstep(1.6, 0.0, vp.y) + 0.12 * vn.z) * (1.0 - birch);
	c = mix(c, vec3(0.085, 0.105, 0.035), moss * 0.55);
	ALBEDO = c * sun * mix(0.55, 1.0, smoothstep(-0.1, 0.7, vp.y));
	ROUGHNESS = 0.95; SPECULAR = 0.2;
	vec3 dx = dFdx(VERTEX), dy = dFdy(VERTEX);
	float near = 1.0 - smoothstep(12.0, 30.0, length(VERTEX));
	vec3 g = cross(dy, NORMAL) * dFdx(h) + cross(NORMAL, dx) * dFdy(h);
	NORMAL = normalize(NORMAL - g / max(abs(dot(dx, cross(dy, NORMAL))), 1e-6) * sign(dot(dx, cross(dy, NORMAL))) * 0.05 * near);
}
