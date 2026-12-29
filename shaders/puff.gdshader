shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, skip_vertex_transform, shadows_disabled;
// Клуб диму: народжується, росте, його зносить вітром, тане. Усе рахує відеокарта.
uniform sampler2D tex : source_color, filter_linear_mipmap;
global uniform float war_now;
#define now war_now
uniform float lit = 1.0;       // уночі дим не світиться сам
uniform vec2 wind = vec2(1.1, 0.35);
varying float a;
varying vec3 col;
varying float low;
varying float hot;       // спалах пострілу: гаряча серцевина й язики, а не пляма
void vertex() {
	float birth = MODEL_MATRIX[0].x;
	vec4 cd = INSTANCE_CUSTOM;            // розмір, життя, вид (0 дим, 1 спалах, 2 пил, 3 чорний дим), випадковість
	float u = (now - birth) / max(0.01, cd.y);
	vec3 r = INV_VIEW_MATRIX[0].xyz;
	vec3 up = INV_VIEW_MATRIX[1].xyz;
	vec3 c = MODEL_MATRIX[3].xyz;
	float size = cd.x;
	col = vec3(0.66, 0.655, 0.635); low = 0.0; hot = 0.0;
	if (cd.z > 3.5 && cd.z < 4.5) {
		// грудка дерну: вилітає й падає
		float t = now - birth, an0 = cd.w * 97.0, v0 = 1.2 + 2.6 * fract(cd.w * 31.0), up0 = 3.0 + 3.4 * fract(cd.w * 57.0);
		c.xz += vec2(cos(an0), sin(an0)) * v0 * t; c.y += up0 * t - 4.9 * t * t;
		a = t >= 0.0 && t < cd.y ? 1.0 : 0.0; col = mix(vec3(0.20, 0.14, 0.08), vec3(0.24, 0.27, 0.11), step(0.6, fract(cd.w * 13.0))) * lit;
	} else if (cd.z > 0.5 && cd.z < 1.5) {
		a = u < 1.0 && u >= 0.0 ? 1.0 - u * 0.4 : 0.0;
		col = vec3(1.0, 0.78, 0.45); hot = 1.0 + cd.w; size *= 1.15 - 0.3 * u;
	} else {
		float g = 1.0 - exp(-u * 4.5);
		size *= 0.35 + g * 1.0 + u * 0.7;
		c.xz += wind * (now - birth) * (0.7 + cd.w * 0.6);
		c.y += g * cd.x * 0.35 + u * cd.x * 0.35;
		a = u >= 0.0 && u < 1.0 ? pow(1.0 - u, 1.5) * 0.62 * smoothstep(0.0, 0.03, u) : 0.0;
		if (cd.z < 0.5) {
			// пороховий дим важкий: стелиться вздовж ряду, шириться вбік і поволі рветься
			low = 1.0; c.y -= u * cd.x * 0.22; a *= 0.70 - 0.30 * smoothstep(0.1, 0.6, u); size *= 1.0 + 0.9 * u;
		}
		if (cd.z > 4.5) { low = 1.0; c.y -= u * cd.x * 0.30 + cd.x * 0.12; a = u >= 0.0 && u < 1.0 ? 0.17 * smoothstep(0.0, 0.12, u) * pow(1.0 - u, 0.8) : 0.0; col = vec3(0.60, 0.60, 0.585); }
		else if (cd.z > 2.5) col = vec3(0.24, 0.21, 0.19);
		else if (cd.z > 1.5) { col = vec3(0.74, 0.64, 0.46); a *= 0.45; }
		col *= (0.9 + cd.w * 0.1) * lit;
	}
	if (a <= 0.0) size = 0.0;
	float an = low > 0.5 ? (cd.w - 0.5) * 0.8 + u * 0.3 : cd.w * 6.28 + u * 0.4;
	vec2 vx = low > 0.5 ? VERTEX.xy * vec2(cd.w < 0.5 ? -1.25 : 1.25, 0.78 + 0.2 * u) : VERTEX.xy;
	vec2 q = mat2(vec2(cos(an), sin(an)), vec2(-sin(an), cos(an))) * vx * size;
	VERTEX = (VIEW_MATRIX * vec4(c + r * q.x + up * q.y, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}
void fragment() {
	vec4 t = texture(tex, UV);
	ALBEDO = col * t.rgb * mix(1.0, mix(1.16, 0.60, UV.y), low);
	ALPHA = t.a * a;
	if (hot > 0.5) {
		vec2 q = UV * 2.0 - 1.0; float d = length(q), an = atan(q.y, q.x), s = hot * 31.0;
		float edge = 0.66 + 0.11 * sin(an * 3.0 + s) + 0.07 * sin(an * 7.0 - s * 1.7), k = clamp(1.0 - d / edge, 0.0, 1.0) * (0.55 + 0.75 * t.a);
		ALBEDO = mix(vec3(0.95, 0.20, 0.03), vec3(1.0, 0.58, 0.16), smoothstep(0.05, 0.50, k)) * 1.25 + vec3(0.5, 0.5, 0.35) * smoothstep(0.55, 0.95, k);
		ALPHA = a * smoothstep(0.0, 0.55, k);
	}
}
