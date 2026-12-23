shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Гравюра: туш поверх об'ємної сцени. Контури — з глибини й нормалей, тіні — штрихом, прив'язаним до світу, щоб він не плив за камерою.
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D normal_tex : hint_normal_roughness_texture, filter_nearest, repeat_disable;
uniform sampler2D scr : hint_screen_texture, filter_linear, repeat_disable;
uniform vec3 ink : source_color = vec3(0.055, 0.035, 0.022);
uniform float night = 0.0;
void vertex() { POSITION = vec4(VERTEX.xy, 1.0, 1.0); }
float lin(vec2 uv, mat4 ip) { float z = textureLod(depth_tex, uv, 0.0).r; vec4 v = ip * vec4(uv * 2.0 - 1.0, z, 1.0); return -v.z / v.w; }
vec3 nrm(vec2 uv) { return textureLod(normal_tex, uv, 0.0).xyz * 2.0 - 1.0; }
// Штрихи: крок завжди кілька пікселів, а зі зміною віддалі густішає вдвічі плавно.
float strokes(float c, float fw, float dark, float gap) {
	float o = log2(max(fw * gap, 1e-5)), k = fract(o), f0 = exp2(-floor(o)), f1 = f0 * 0.5;
	float a = abs(fract(c * f0) - 0.5) * 2.0, b = abs(fract(c * f1) - 0.5) * 2.0;
	float aa0 = clamp(fw * f0 * 2.2, 0.02, 0.9), aa1 = clamp(fw * f1 * 2.2, 0.02, 0.9);
	float la = smoothstep(1.0 - dark - aa0, 1.0 - dark + aa0, a), lb = smoothstep(1.0 - dark * 0.8 - aa1, 1.0 - dark * 0.8 + aa1, b);
	return mix(la, max(lb, la * (1.0 - k)), k);
}
float wn_up(vec3 n, mat4 iv) { return normalize((iv * vec4(n, 0.0)).xyz).y; }
float tone(vec3 c) { float l = dot(c, vec3(0.30, 0.59, 0.11)); return l / (l + 0.235); }
void fragment() {
	vec2 px = 1.0 / VIEWPORT_SIZE; vec2 uv = SCREEN_UV;
	float raw = textureLod(depth_tex, uv, 0.0).r; vec3 col = textureLod(scr, uv, 0.0).rgb;
	float a = 0.0;
	if (raw <= 0.000001) {
		// небо: довгі рівні штрихи, де воно синє; хмари — чистий папір
		float blue = clamp((col.b - col.r) * 1.7, 0.0, 1.0);
		float y = uv.y * VIEWPORT_SIZE.y / 5.0 + sin(uv.x * 23.0) * 0.35 + sin(uv.x * 7.0 + uv.y * 30.0) * 0.6;
		a = smoothstep(0.62, 0.80, abs(fract(y) - 0.5) * 2.0 * (0.72 + 0.35 * blue)) * smoothstep(0.10, 0.45, blue) * mix(0.42, 0.75, night);
	} else {
		float d = lin(uv, INV_PROJECTION_MATRIX);
		float w = mix(1.35, 0.8, smoothstep(15.0, 90.0, d));
		vec2 ox = vec2(px.x * w, 0.0), oy = vec2(0.0, px.y * w);
		float l = lin(uv - ox, INV_PROJECTION_MATRIX), r = lin(uv + ox, INV_PROJECTION_MATRIX), u = lin(uv - oy, INV_PROJECTION_MATRIX), b = lin(uv + oy, INV_PROJECTION_MATRIX);
		// лінія лягає лише зовні силуету, інакше натовп зливається в пляму; нахилену землю віднімаємо
		float e = max(0.0, d - min(min(l, r), min(u, b)) - max(0.0, max(max(l, r), max(u, b)) - d) * 1.4);
		vec3 n = nrm(uv);
		float ne = (1.0 - dot(n, nrm(uv + ox))) + (1.0 - dot(n, nrm(uv + oy)));
		float far = smoothstep(50.0, 220.0, d);
		float edge = max(smoothstep(0.07 + d * 0.002, 0.18 + d * 0.006, e) * mix(mix(1.0, 0.85, smoothstep(12.0, 45.0, d)), 0.95, far), smoothstep(0.22, 0.75, ne) * mix(0.9, 0.0, smoothstep(25.0, 80.0, d)));
		if (wn_up(n, INV_VIEW_MATRIX) > 0.55 && e < 0.9) edge *= 0.30;       // трава — тоненько
		vec4 v = INV_PROJECTION_MATRIX * vec4(uv * 2.0 - 1.0, raw, 1.0); vec3 p = (INV_VIEW_MATRIX * vec4(v.xyz / v.w, 1.0)).xyz;
		vec3 wn = normalize((INV_VIEW_MATRIX * vec4(n, 0.0)).xyz);
		float t = tone(col * mix(1.0, 2.6, night));
		bool flat_ = wn.y > 0.72;
		p += vec3(sin(p.z * 1.3 + p.y * 2.0), 0.0, sin(p.x * 1.1)) * 0.05;      // рука не лінійка
		float c1 = flat_ ? p.z * 0.94 + p.x * 0.34 : p.y + (p.x + p.z) * 0.30;
		float c2 = flat_ ? p.x * 0.90 - p.z * 0.44 : p.y - (p.x - p.z) * 0.75;
		float f1 = length(vec2(dFdx(c1), dFdy(c1))), f2 = length(vec2(dFdx(c2), dFdy(c2)));
		float lim = flat_ ? 0.455 : 0.46;
		float h = strokes(c1, f1, clamp((lim - t) * 2.2 + 0.08, 0.0, 0.60), 5.0) * smoothstep(lim, lim - 0.10, t);
		h = max(h, strokes(c2, f2, clamp((lim - 0.17 - t) * 2.4 + 0.06, 0.0, 0.55), 5.0) * smoothstep(lim - 0.17, lim - 0.27, t));
		h *= mix(mix(0.80, 0.70, smoothstep(18.0, 60.0, d)), 0.66, smoothstep(100.0, 380.0, d)) * mix(1.0, 0.65, night);
		if (!flat_ && d < 200.0) h *= mix(0.55, 0.85, smoothstep(40.0, 200.0, d));      // одяг лише притінюємо: чорне — контурам і тіням на землі
		a = max(edge, h);
	}
	ALBEDO = ink; ALPHA = a;
}
