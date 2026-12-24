shader_type spatial;
render_mode unshaded, cull_disabled, skip_vertex_transform, shadows_disabled;
// Полеглий: падає або летить по дузі, крутиться, лягає й лишається на полі. Матриця екземпляра — це дані:
// стовпець 0 — час смерті й горизонтальна швидкість, 1 — швидкість угору, кут, розмір, 2 — картинка; початок — де ляже.
uniform sampler2D atlas : source_color, filter_linear_mipmap;
global uniform float war_now;
#define now war_now
varying vec3 tint;
varying float col;
void vertex() {
	tint = COLOR.rgb;
	vec3 a = MODEL_MATRIX[0].xyz;
	vec3 b = MODEL_MATRIX[1].xyz;
	col = MODEL_MATRIX[2].x;
	float g = 9.8;
	float T = max(0.5, 2.0 * b.x / g);
	float t = clamp(now - a.x, 0.0, T);
	float u = t / T;
	vec3 p = MODEL_MATRIX[3].xyz - vec3(a.y, 0.0, a.z) * (T - t);
	p.y += max(0.0, b.x * t - 0.5 * g * t * t);
	float fly = step(1.0, b.x);
	// від «стоїть» до «лежить»; у польоті ще й перекидається
	float ang = mix(1.5708, 0.0, u * u) + fly * (1.0 - u) * 6.2832 * floor(1.0 + b.x * 0.2);
	vec3 h = vec3(cos(b.y), 0.0, sin(b.y));
	vec3 ax = h * cos(ang) + vec3(0.0, 1.0, 0.0) * sin(ang);
	vec3 cr = normalize(vec3(INV_VIEW_MATRIX[0].x, 0.0, INV_VIEW_MATRIX[0].z));
	vec3 side = normalize(mix(cr, vec3(-h.z, 0.0, h.x), smoothstep(0.3, 1.0, u)) + vec3(0.0001));
	p.y += (1.0 - u) * 0.9;
	vec3 w = p + ax * VERTEX.x * 2.3 * b.z + side * VERTEX.z * 1.4 * b.z;
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}
void fragment() {
	vec4 t = texture(atlas, vec2((col + UV.x) / 4.0, UV.y), -0.5);
	if (t.a < 0.4) discard;
	float key = smoothstep(0.08, 0.3, min(t.r, t.b) - t.g);
	ALBEDO = mix(t.rgb, tint * (0.35 + t.r), key) * 0.72;
}
