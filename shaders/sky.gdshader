shader_type sky;
render_mode use_half_res_pass;
uniform float night = 0.0;
uniform float over = 0.0;          // 0 — хмари купами, 1 — суцільне олив'яне небо
uniform vec3 tint = vec3(1.0);     // відтінок усього неба (ранок, вечір)
uniform vec3 low = vec3(0.74, 0.69, 0.58);      // світло біля обрію
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
void sky() {
	vec3 d = EYEDIR; float up = max(d.y, 0.0), mu = max(dot(d, LIGHT0_DIRECTION), 0.0);
	vec3 zen = vec3(0.13, 0.21, 0.34), hor = vec3(0.56, 0.60, 0.62);
	vec3 c = mix(hor, zen, 1.0 - exp(-up * 3.4));
	c = mix(c, low, exp(-up * 7.0) * (0.35 + 0.65 * pow(mu, 2.0)) * 0.7);
	c += vec3(1.0, 0.82, 0.55) * (pow(mu, 9.0) * 0.14 + pow(mu, 90.0) * 0.35);
	if (d.y > 0.01) {
		vec2 uv = d.xz / (d.y + 0.16) * 0.17 + vec2(0.2, 0.1);
		float a = texture(noise, uv).r * 0.6 + texture(noise, uv * 2.7 + 0.3).r * 0.28 + texture(noise, uv * 7.1).r * 0.12;
		float lit = texture(noise, uv + LIGHT0_DIRECTION.xz * 0.02).r;
		float k = smoothstep(0.36, 0.60, a) * smoothstep(0.01, 0.16, d.y);
		vec3 cl = mix(vec3(0.36, 0.39, 0.43), vec3(0.88, 0.86, 0.82), clamp(0.55 + (a - lit) * 2.4 + 0.3, 0.0, 1.0));
		c = mix(c, cl + pow(mu, 8.0) * 0.25, k * 0.94);
		// суцільна пелена: темні пасма, світліше до обрію, сонце лише вгадується
		vec2 uw = d.xz / (d.y + 0.22) * 0.10;
		float s1 = texture(noise, uw + 0.13).r, s2 = texture(noise, uw * 3.1 - 0.2).r, s3 = texture(noise, uw * 8.0).r;
		float str = s1 * 0.55 + s2 * 0.30 + s3 * 0.15;
		vec3 ov = mix(vec3(0.27, 0.295, 0.325), vec3(0.54, 0.555, 0.565), smoothstep(0.30, 0.68, str));
		ov = mix(ov, low * 0.92, exp(-up * 9.0) * 0.75) + pow(mu, 5.0) * vec3(0.16, 0.14, 0.10);
		c = mix(c, ov, over * smoothstep(0.0, 0.05, d.y));
	}
	if (!AT_CUBEMAP_PASS) c += vec3(1.0, 0.9, 0.72) * smoothstep(0.99972, 0.99986, dot(d, LIGHT0_DIRECTION)) * 12.0 * (1.0 - over);
	c *= tint;
	if (d.y < 0.0) c = mix(c, vec3(0.30, 0.30, 0.22), smoothstep(0.0, -0.12, d.y));
	if (night > 0.0) {
		// захід, тоді ніч: темна синява, зорі, місяць там, де було сонце
		float dusk = smoothstep(0.0, 0.35, night) * (1.0 - smoothstep(0.55, 0.95, night));
		c = mix(c, c * vec3(0.95, 0.60, 0.50) + vec3(0.55, 0.20, 0.06) * exp(-up * 6.0) * (0.3 + 0.7 * mu), dusk * 0.8);
		vec3 nc = mix(vec3(0.020, 0.030, 0.062), vec3(0.006, 0.010, 0.028), 1.0 - exp(-up * 3.0)) + dot(c, vec3(0.012, 0.014, 0.022));
		if (!AT_CUBEMAP_PASS && d.y > 0.0) {
			vec3 g = floor(d * 210.0); float h = fract(sin(dot(g, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
			nc += vec3(0.75, 0.80, 0.95) * smoothstep(0.9965, 1.0, h) * smoothstep(0.02, 0.3, d.y) * 0.9;
			nc += vec3(0.95, 0.95, 0.85) * smoothstep(0.99930, 0.99945, dot(d, LIGHT0_DIRECTION)) * 1.6 + vec3(0.10, 0.12, 0.17) * pow(mu, 60.0);
		}
		c = mix(c, nc, smoothstep(0.25, 1.0, night));
	}
	COLOR = c;
}
