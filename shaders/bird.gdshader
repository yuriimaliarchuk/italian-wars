shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// Вороння над полем: кружляє, махає крилами й ширяє. Усе рахує відеокарта. INSTANCE_CUSTOM: зграя, радіус, висота, випадковість.
global uniform float war_now;
void vertex() {
	vec4 k = INSTANCE_CUSTOM; float s = k.w, t = war_now * (0.10 + 0.05 * s) + s * 6.28;
	vec2 mid = vec2(sin(war_now * 0.013 + k.x * 2.1), cos(war_now * 0.017 + k.x * 4.7)) * 150.0;
	float r = k.y * (1.0 + 0.25 * sin(t * 1.7 + s * 9.0));
	vec3 c = vec3(mid.x + cos(t) * r, k.z + sin(t * 2.3 + s * 20.0) * 4.0, mid.y + sin(t) * r);
	vec3 f = normalize(vec3(-sin(t), 0.0, cos(t))), side = vec3(f.z, 0.0, -f.x);
	float glide = smoothstep(-0.2, 0.5, sin(war_now * 0.6 + s * 30.0)), flap = sin(war_now * (9.0 + 4.0 * s) + s * 40.0) * (1.0 - glide * 0.9) * 0.75 + 0.15;
	vec3 w = c + side * VERTEX.x * cos(flap * abs(VERTEX.x)) + f * VERTEX.z + vec3(0.0, abs(VERTEX.x) * sin(flap), 0.0);
	// зграя літає на висоті камери: ворона за кілька метрів від неї заступала чорним пів екрана
	VERTEX = mix(c, w, smoothstep(14.0, 38.0, distance(CAMERA_POSITION_WORLD, c)));
}
void fragment() { ALBEDO = vec3(0.028, 0.030, 0.034); }
