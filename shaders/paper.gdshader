shader_type canvas_item;
// Папір і фарба: гравюру розмальовано вручну, кількома прозорими фарбами. Туш лишається тушшю, дим і пил теж лягають на папір.
uniform sampler2D scr : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform sampler2D grain : filter_linear, repeat_enable;
uniform vec3 paper : source_color = vec3(0.90, 0.82, 0.65);
uniform float night = 0.0;
void fragment() {
	vec3 c = texture(scr, SCREEN_UV).rgb;
	float l = dot(c, vec3(0.30, 0.59, 0.11));
	float g = texture(grain, FRAGCOORD.xy / 420.0).r, g2 = texture(grain, FRAGCOORD.xy / vec2(1300.0, 1100.0)).r;
	// місцевий контраст: порівнюємо з розмитим сусідством, тоді бійці відділяються від трави, а далина не вицвітає
	float bl = dot(textureLod(scr, SCREEN_UV, 5.0).rgb, vec3(0.30, 0.59, 0.11));
	float lc = l - bl; l = max(l + lc * (lc > 0.0 ? 1.1 : 0.12) * (1.0 - night * 0.5), 0.0);      // світле висвітлюємо, темне майже не чіпаємо: бійці не стають плямами
	l = mix(l, smoothstep(0.03, 0.72, l) * 0.70, 0.60 * (1.0 - night));       // чіткіше: туман на папері не малюють
	// тон: кілька сходинок із м'якими краями
	float t = clamp(pow(l * mix(1.55, 2.9, night), mix(0.90, 0.95, night)), 0.0, 1.0), q = t * 5.0, s = (floor(q) + smoothstep(0.30, 0.70, fract(q))) / 5.0;
	t = mix(t, s, 0.6);
	vec3 hue = clamp(c / (l + 0.04), 0.0, 1.9);
	float sat = max(hue.r, max(hue.g, hue.b)) - min(hue.r, min(hue.g, hue.b));
	// зелена фарба тоді була брудна й блякла
	hue = mix(hue, vec3(1.02, 1.0, 0.86), 0.45 * smoothstep(0.0, 0.25, hue.g - max(hue.r * 0.98, hue.b)) + 0.25 * smoothstep(0.35, 0.0, abs(hue.r - hue.g)) * step(hue.b, hue.g));
	vec3 wash = mix(vec3(1.0), hue, clamp(sat * 0.90 - 0.10, 0.10, 0.76));
	vec3 dark = mix(vec3(0.075, 0.048, 0.030), vec3(0.055, 0.065, 0.11), night);
	vec3 pp = mix(paper, paper * vec3(0.62, 0.66, 0.80), night * 0.75);
	// темна тканина лишається синьою чи червоною, а не чорною плямою
	float cloth = smoothstep(0.35, 1.0, sat) * smoothstep(0.004, 0.03, l) * (1.0 - night * 0.6);
	dark = mix(dark, clamp(hue, 0.0, 1.9) * 0.23, cloth);
	t = max(t, 0.08 * smoothstep(0.004, 0.05, l) * (1.0 - night));
	vec3 o = mix(dark, pp * wash, smoothstep(0.0, 0.62, t) * 0.55 + t * 0.45);
	o *= 0.93 + (g - 0.5) * 0.05 + (g2 - 0.5) * 0.045;
	vec2 v = SCREEN_UV - 0.5; o *= 1.0 - dot(v, v) * 0.42;
	COLOR = vec4(o, 1.0);
}
