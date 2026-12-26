shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never, fog_disabled, shadows_disabled;
// Велике полотнище над загоном. Сітка 1×1 паралельна екрану (battle_signs.gd), тож гойдаємо її тут, у частках ширини й висоти.
uniform vec3 tint : source_color = vec3(0.2, 0.28, 0.6);
uniform vec3 field : source_color = vec3(0.96, 0.93, 0.85);
uniform vec3 edge : source_color = vec3(0.2, 0.45, 0.18);
uniform float edge_w = 0.05;
uniform float kind = 0.0;      // 0 прямий хрест, 1 бургундський, 2 швейцарський, 3 трибарва, 4 біле полотнище втікачів, 9 древко
uniform float phase = 0.0;
uniform float lum = 1.0;
uniform float aspect = 1.5;    // ширина до висоти
uniform float alpha = 1.0;
varying float slope;

void vertex() {
	slope = 0.0;
	if (kind < 8.5) {
		float x = UV.x;
		float t = TIME * 3.1 + phase;
		float a = x * 6.6 - t + UV.y * 0.9;
		float b = x * 11.0 - t * 1.7 + UV.y * 2.0;
		float hold = smoothstep(0.0, 0.35, x);      // біля древка тканина натягнута
		VERTEX.y += (sin(a) * 0.055 + sin(b) * 0.018) * hold - x * x * 0.10;
		VERTEX.x -= x * 0.05 * (1.0 + sin(t * 0.6)) + cos(a) * 0.02 * hold;
		slope = (cos(a) * 0.75 + cos(b) * 0.35) * hold;
	}
}

void fragment() {
	if (kind > 8.5) {
		// древко: світло з одного боку, донизу тоне в натовпі
		ALBEDO = mix(vec3(0.05, 0.03, 0.018), vec3(0.30, 0.19, 0.10), smoothstep(1.0, 0.1, UV.x)) * lum;
		ALPHA = alpha * (1.0 - smoothstep(0.55, 1.0, UV.y) * 0.75);
	} else {
		vec2 p = UV - 0.5;
		vec2 q = vec2(p.x * aspect, p.y);
		float aa = fwidth(q.y) * 1.2;
		vec3 col = tint;
		if (kind < 0.5) col = mix(tint, field, 1.0 - smoothstep(0.085, 0.085 + aa, min(abs(q.x), abs(q.y))));
		else if (kind < 1.5) {
			float d = min(abs(p.x - p.y), abs(p.x + p.y));
			float knots = 0.022 * step(0.62, fract(p.x * 7.0));      // сучки на обрубаних гілках
			col = mix(tint, field, 1.0 - smoothstep(0.06 + knots, 0.06 + knots + aa, d));
		} else if (kind < 2.5) {
			float k = (1.0 - smoothstep(0.09, 0.09 + aa, min(abs(q.x), abs(q.y)))) * (1.0 - smoothstep(0.31, 0.31 + aa, max(abs(q.x), abs(q.y))));
			col = mix(tint, field, k);
		} else if (kind < 3.5) col = UV.y < 0.333 ? tint : (UV.y < 0.667 ? field : vec3(0.03, 0.08, 0.24));
		else col = vec3(0.86, 0.83, 0.76);
		// облямівка: свої, чужі чи вибрані
		vec2 e = min(UV, 1.0 - UV) * vec2(aspect, 1.0);
		float rim = 1.0 - smoothstep(edge_w, edge_w + aa, min(e.x, e.y));
		if (kind < 3.5) col = mix(col, edge, rim);
		float light = 0.80 + slope * 0.26 - UV.y * 0.10;
		ALBEDO = col * light * lum;
		ALPHA = alpha * 0.98;
	}
}
