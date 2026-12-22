shader_type sky;
render_mode use_half_res_pass;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
void sky() {
	vec3 d = EYEDIR; float up = max(d.y, 0.0), mu = max(dot(d, LIGHT0_DIRECTION), 0.0);
	vec3 zen = vec3(0.075, 0.20, 0.46), hor = vec3(0.60, 0.66, 0.69);
	vec3 c = mix(hor, zen, 1.0 - exp(-up * 3.4));
	c = mix(c, vec3(0.86, 0.75, 0.56), exp(-up * 7.0) * (0.35 + 0.65 * pow(mu, 2.0)) * 0.7);
	c += vec3(1.0, 0.82, 0.55) * (pow(mu, 9.0) * 0.14 + pow(mu, 90.0) * 0.35);
	if (d.y > 0.01) {
		vec2 uv = d.xz / (d.y + 0.16) * 0.17 + vec2(0.2, 0.1);
		float a = texture(noise, uv).r * 0.6 + texture(noise, uv * 2.7 + 0.3).r * 0.28 + texture(noise, uv * 7.1).r * 0.12;
		float lit = texture(noise, uv + LIGHT0_DIRECTION.xz * 0.02).r;
		float k = smoothstep(0.50, 0.74, a) * smoothstep(0.01, 0.16, d.y);
		vec3 cl = mix(vec3(0.60, 0.63, 0.69), vec3(1.05, 1.0, 0.93), clamp(0.55 + (a - lit) * 2.4 + 0.3, 0.0, 1.0));
		c = mix(c, cl + pow(mu, 8.0) * 0.25, k * 0.88);
	}
	if (!AT_CUBEMAP_PASS) c += vec3(1.0, 0.9, 0.72) * smoothstep(0.99972, 0.99986, dot(d, LIGHT0_DIRECTION)) * 12.0;
	if (d.y < 0.0) c = mix(c, vec3(0.30, 0.30, 0.22), smoothstep(0.0, -0.12, d.y));
	COLOR = c;
}
