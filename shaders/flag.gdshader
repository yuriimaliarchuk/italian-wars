shader_type spatial;
render_mode cull_disabled;
uniform vec3 tint : source_color = vec3(0.7, 0.2, 0.2);
uniform vec3 field : source_color = vec3(0.93, 0.87, 0.72);
uniform float phase = 0.0;
uniform float kind = 1.0;      // 0 прямий хрест, 1 бургундський, 2 швейцарський
varying float wv;
void vertex() {
	float x = UV.x;
	wv = sin(x * 7.0 - TIME * 4.0 + phase) * x;
	VERTEX.z += wv * 0.35;
	VERTEX.y += cos(x * 5.0 - TIME * 3.0 + phase) * x * 0.12 - x * x * 0.25;
}
void fragment() {
	// бургундський хрест навскоси або прямий хрест
	vec2 p = UV - 0.5;
	float d = min(abs(p.x - p.y), abs(p.x + p.y));
	float knots = 0.02 * step(0.6, fract((p.x) * 7.0));
	vec2 q = vec2(p.x * 1.25, p.y);
	float k = step(d, 0.055 + knots);
	if (kind < 0.5) k = step(min(abs(q.x), abs(q.y)), 0.085);
	else if (kind > 1.5) k = step(min(abs(q.x), abs(q.y)), 0.09) * step(max(abs(q.x), abs(q.y)), 0.3);
	ALBEDO = mix(tint, field, k) * (0.85 + wv * 0.22);
	ROUGHNESS = 0.95; SPECULAR = 0.1; BACKLIGHT = ALBEDO * 0.4;
}
