shader_type spatial;
render_mode cull_disabled;
uniform vec3 tint : source_color = vec3(0.7, 0.2, 0.2);
uniform vec3 field : source_color = vec3(0.93, 0.87, 0.72);
uniform float phase = 0.0;
uniform float kind = 1.0;      // 0 прямий хрест, 1 бургундський, 2 швейцарський, 3 нідерландська трибарва
varying float wv;
varying float furl;
void vertex() {
	float x = UV.x;
	wv = sin(x * 7.0 - TIME * 4.0 + phase) * x;
	// ближче 18 м полотнища нема, далі за 22 — ціле; між ними згортається до древка: ні сітки, ні прозорості, крізь яку проступав би дим
	furl = smoothstep(18.0, 22.0, length((VIEW_MATRIX * MODEL_MATRIX[3]).xyz));
	VERTEX.x *= furl;
	VERTEX.z += wv * 0.35;
	VERTEX.y += cos(x * 5.0 - TIME * 3.0 + phase) * x * 0.12 - x * x * 0.25;
}
void fragment() {
	if (furl < 0.02) discard;
	// бургундський хрест навскоси або прямий хрест
	vec2 p = UV - 0.5;
	float d = min(abs(p.x - p.y), abs(p.x + p.y));
	float knots = 0.02 * step(0.6, fract((p.x) * 7.0));
	vec2 q = vec2(p.x * 1.25, p.y);
	// краї малюнка згладжено на ширину пікселя: різкий поріг давав драбинку
	float w = max(fwidth(UV.x), fwidth(UV.y)) * 0.8 + 0.0015;
	float k = 1.0 - smoothstep(-w, w, d - 0.055 - knots);
	float bar = min(abs(q.x), abs(q.y));
	if (kind < 0.5) k = 1.0 - smoothstep(-w, w, bar - 0.085);
	else if (kind > 1.5) k = (1.0 - smoothstep(-w, w, bar - 0.09)) * (1.0 - smoothstep(-w, w, max(abs(q.x), abs(q.y)) - 0.3));
	vec3 col = mix(tint, field, k);
	if (kind > 2.5) col = mix(mix(tint, field, smoothstep(-w, w, UV.y - 0.333)), vec3(0.045, 0.10, 0.27), smoothstep(-w, w, UV.y - 0.667));
	// підшитий край темніший, полотно з ниток, складки йдуть від древка
	float hem = min(min(UV.y, 1.0 - UV.y), 1.0 - UV.x);
	col *= 1.0 - 0.22 * (1.0 - smoothstep(0.012, 0.03, hem));
	col *= 0.95 + 0.05 * sin(UV.x * 230.0) * sin(UV.y * 230.0) * (1.0 - smoothstep(0.004, 0.012, w));
	float lum = dot(col, vec3(0.3, 0.55, 0.15)); col = mix(vec3(lum), col, 0.80) * 0.82;          // полотно вигоріле
	float fold = sin(UV.x * 15.0 - TIME * 5.1 + phase + UV.y * 3.0) * 0.5 + sin(UV.x * 27.0 - TIME * 7.3 + phase * 1.7 - UV.y * 5.0) * 0.28;
	ALBEDO = col * (0.85 + wv * 0.22 + fold * 0.13 * smoothstep(0.0, 0.4, UV.x));
	ROUGHNESS = 0.95; SPECULAR = 0.1; BACKLIGHT = ALBEDO * 0.4;
}
