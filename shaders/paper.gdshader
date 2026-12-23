shader_type canvas_item;
// Папір і фарба: гравюру підфарбовано аквареллю. Кольорів мало й вони бліді, туш тепла, а не чорна: око має відпочивати на полі й чіплятись за людей.
uniform sampler2D scr : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform sampler2D grain : filter_linear, repeat_enable;
uniform vec3 paper : source_color = vec3(0.935, 0.885, 0.785);
uniform float night = 0.0;
const vec3 W = vec3(0.30, 0.59, 0.11);
void fragment() {
	vec3 c = texture(scr, SCREEN_UV).rgb;
	float l0 = dot(c, W), l = l0;
	float g = texture(grain, FRAGCOORD.xy / 420.0).r, g2 = texture(grain, FRAGCOORD.xy / vec2(1300.0, 1100.0)).r;
	// місцевий контраст: світле на темнішому трохи висвітлюємо, щоб бійці відділялись від трави
	float lc = l - dot(textureLod(scr, SCREEN_UV, 5.0).rgb, W);
	l = max(l + lc * (lc > 0.0 ? 0.55 : 0.10) * (1.0 - night * 0.5), 0.0);
	float t = mix(1.0 - exp(-l * 2.35), clamp(pow(l * 2.9, 0.95), 0.0, 1.0), night), q = t * 5.0;      // крива, що ніколи не вибілює: і пісок, і дим лишаються фарбою
	t = mix(t, (floor(q) + smoothstep(0.20, 0.80, fract(q))) / 5.0, 0.28);      // ледь помітні шари фарби
	t = smoothstep(-0.04, 0.96, t);
	// фарба: відтінок відносно власної яскравості. Земля й трава — ледь підфарбований папір, сукно — виразніше
	vec3 ch = clamp(c / (l0 + 0.03) - 1.0, -0.9, 1.2);
	float sat = max(ch.r, max(ch.g, ch.b)) - min(ch.r, min(ch.g, ch.b));
	float earth = smoothstep(0.55, 0.10, abs(ch.r - ch.g)) * step(ch.b, min(ch.r, ch.g));
	vec3 wash = 1.0 + ch * mix(0.52, 0.24, earth) * smoothstep(0.05, 0.40, sat);
	vec3 dark = mix(vec3(0.150, 0.115, 0.090), vec3(0.055, 0.065, 0.11), night);
	float cloth = smoothstep(0.45, 1.2, sat) * (1.0 - earth) * smoothstep(0.004, 0.03, l0) * (1.0 - night * 0.6);
	dark = mix(dark, (1.0 + ch * 0.62) * 0.23, cloth);
	vec3 pp = mix(paper, paper * vec3(0.62, 0.66, 0.80), night * 0.75);
	vec3 o = mix(dark, pp * wash, t);
	o *= 0.965 + (g - 0.5) * 0.045 + (g2 - 0.5) * 0.04;
	vec2 v = SCREEN_UV - 0.5; o *= 1.0 - dot(v, v) * 0.22;
	COLOR = vec4(o, 1.0);
}
