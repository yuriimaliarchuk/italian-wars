shader_type spatial;
render_mode specular_schlick_ggx, diffuse_burley;
// Об'ємна карта кампанії: рельєф, вода, сніг, дороги, володіння, пергамент невідомого. Дані — tools/campaign_relief.py.
#include "campaign_see.gdshaderinc"
uniform sampler2D relief : filter_nearest, repeat_disable;       // висота у двох байтах
uniform sampler2D slope : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D ground : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D cover : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D zones : filter_nearest, repeat_disable;
uniform float pitch = 4.0;                       // на що помножено номер міста в zones.png
uniform vec4 owner[128] : source_color;
uniform float tall = 9.5;
uniform float near = 1.0;                    // наближення: тонші межі зблизька
varying vec2 at;
varying float high;

float height(vec2 uv) {
	ivec2 size = textureSize(relief, 0);
	vec2 q = texelFetch(relief, clamp(ivec2(uv * vec2(size) + 0.01), ivec2(0), size - 1), 0).rg * 255.0;
	return (q.x * 256.0 + q.y) / 65535.0;
}

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	at = w.xz * 10.0;
	high = height((at - FROM) / WIDE);
	VERTEX.y = high * tall;
}

vec4 who(vec2 uv) { return owner[int(texture(zones, uv).r * 255.0 / pitch + 0.5)]; }

void fragment() {
	vec2 uv = (at - FROM) / WIDE;
	vec3 s = texture(slope, uv).rgb;
	vec3 cov = texture(cover, uv).rgb;
	float water = smoothstep(0.12, 0.62, s.b);
	vec2 tilt = s.rg * 2.0 - 1.0;
	float n = noise(at / 9.0), n2 = noise(at / 2.1);
	vec3 c = texture(ground, uv).rgb;
	float l = dot(c, vec3(0.3, 0.59, 0.11));
	float flatness = 1.0 - clamp(dot(tilt, tilt) * 1.3, 0.0, 1.0);
	// зелене восени рудіє, взимку жухне
	float green = smoothstep(0.0, 0.10, c.g - c.b);
	c = mix(c, c * vec3(1.22, 0.92, 0.62), autumn * green * (0.45 + 0.4 * noise(at / 26.0)));
	// ліс
	vec3 leaf = mix(vec3(0.085, 0.125, 0.045), vec3(0.24, 0.115, 0.03), autumn * 0.75 * (1.0 - smoothstep(0.10, 0.26, high)));
	c = mix(c, leaf * (0.7 + 0.7 * n2), cov.r * 0.75);
	// дороги
	float road = smoothstep(0.15, 0.45, cov.g + (n2 - 0.5) * 0.12);
	c = mix(c, vec3(0.47, 0.36, 0.21) * (0.9 + 0.2 * n2), road * 0.88);
	// сніг: на вершинах завжди, узимку сходить нижче
	float line = mix(0.26, 0.09, winter) + (n - 0.5) * 0.09 + (noise(at / 34.0) - 0.5) * 0.08;
	float snow = smoothstep(line, line + 0.10, high) * smoothstep(-0.05, 0.40, flatness);
	snow = max(snow, winter * smoothstep(0.52, 0.72, n) * 0.35);
	// узимку перевал замітає: гірську дорогу в cover.png намальовано тьмяніше
	float buried = winter * (1.0 - smoothstep(0.42, 0.52, texture(cover, uv, 1.0).g)) * step(0.05, cov.g);
	snow = max(snow, buried * road);
	snow *= 1.0 - road * 0.5 * (1.0 - buried);
	c = mix(c, vec3(0.80, 0.83, 0.88), snow * 0.94);
	c = mix(c, vec3(l) * vec3(0.95, 0.98, 1.05), winter * 0.25);
	// володіння: на межі барва густа, далі тане
	vec4 me = who(uv);
	float edge = 0.0, seam = 0.0;
	if (water < 0.9 || s.b < 0.95) {
		for (int i = 0; i < 8; i++) {
			float a = float(i) * 0.7854 + 0.3;
			vec2 d = vec2(cos(a), sin(a)) / WIDE;
			for (int k = 1; k <= 3; k++) {
				vec3 q = texture(zones, uv + d * (float(k) * 6.0 + n * 2.0)).rgb;
				if (q.b > 0.5 && distance(owner[int(q.r * 255.0 / pitch + 0.5)], me) > 0.02) { edge += (4.0 - float(k)) / 5.3; break; }
			}
			if (distance(who(uv + d * 1.5 / near), me) > 0.02) seam = 1.0;
		}
		float lum = dot(c, vec3(0.3, 0.59, 0.11));
		vec3 dye = me.rgb * (0.30 + lum * 2.2);
		c = mix(c, dye, me.a * (0.10 + 0.62 * clamp(edge / 2.2, 0.0, 1.0)));
		c = mix(c, vec3(0.05, 0.03, 0.02), seam * 0.6 * step(texture(zones, uv).b * -1.0, -0.5));
	}
	float rough = 0.95, spec = 0.15;
	vec3 nn = vec3(tilt.x, sqrt(max(0.05, 1.0 - dot(tilt, tilt))), tilt.y);
	// вода
	float sea = step(texture(zones, uv).b, 0.5);      // за краєм світу море триває
	if (water > 0.0) {
		float deep = 1.0 - cov.b;
		vec3 w = mix(vec3(0.085, 0.185, 0.19), vec3(0.020, 0.070, 0.105), smoothstep(0.1, 0.95, deep) * sea + (1.0 - sea) * 0.35);
		vec2 p1 = at / vec2(7.0, 5.0) + vec2(TIME * 0.25, TIME * 0.12), p2 = at / vec2(3.1, 2.6) - vec2(TIME * 0.3, TIME * 0.17);
		vec2 wave = vec2(noise(p1) - noise(p1 + vec2(0.35, 0.0)), noise(p1) - noise(p1 + vec2(0.0, 0.35))) * 0.55
			+ vec2(noise(p2) - noise(p2 + vec2(0.35, 0.0)), noise(p2) - noise(p2 + vec2(0.0, 0.35))) * 0.30;
		wave += (noise(at / 60.0 + TIME * 0.02) - 0.5) * 0.05;
		// прибій: дві смуги накочуються на берег
		float run = cov.b * 5.0 - TIME * 0.22 + n * 1.3;
		float foam = sea * smoothstep(0.62, 1.0, cov.b) * smoothstep(0.55, 0.95, sin(run * 6.283) * 0.5 + 0.5) * (0.35 + 0.65 * n2);
		foam = max(foam, sea * smoothstep(0.90, 1.0, cov.b) * 0.5);
		w = mix(w, vec3(0.62, 0.68, 0.66), foam * 0.75);
		c = mix(c, w, water);
		nn = mix(nn, normalize(vec3(wave.x, 1.0, wave.y)), water);
		rough = mix(rough, mix(0.22, 0.8, foam), water);
		spec = mix(spec, 0.5, water);
	}
	// де бились: витоптана земля
	for (int i = 0; i < 8; i++) if (fields[i].z > 0.0) {
		float r = distance(at, fields[i].xy) + (n - 0.5) * 16.0;
		float mud = smoothstep(27.0, 12.0, r) * fields[i].z * (1.0 - water);
		c = mix(c, vec3(0.135, 0.095, 0.055) * (0.6 + 0.8 * n2), mud * 0.88);
		c = mix(c, vec3(0.055, 0.018, 0.012), mud * smoothstep(0.62, 0.80, noise(at / 3.1 + 5.0)) * 0.7);
	}
	// згарища й облогові рови
	float glow = 0.0;
	for (int i = 0; i < hurts; i++) {
		vec2 d = (at - hurt[i].xy) / max(big[i], 0.1);
		float r = length(d);
		if (r > 90.0) continue;
		float dry = 1.0 - water;
		if (hurt[i].w > 0.0) {
			float patch_n = noise(at / 11.0 + 7.0) * 0.65 + noise(at / 4.0) * 0.35;
			float black = smoothstep(82.0, 34.0, r + (n - 0.5) * 30.0) * smoothstep(0.68, 0.50, patch_n) * hurt[i].w * dry;
			c = mix(c, vec3(0.030, 0.024, 0.020) * (0.6 + 0.9 * n2), black * 0.88);
			glow += black * smoothstep(44.0, 26.0, r) * smoothstep(0.88, 0.95, noise(at / 1.7 + 3.0)) * (0.6 + 0.4 * sin(TIME * 3.0 + at.x)) * hurt[i].w;
		}
		if (hurt[i].z > 0.0) {
			float part = hurt[i].z, wide = mix(3.0, 2.0, clamp((near - 0.8) / 2.0, 0.0, 1.0));
			float turn = fract(atan(d.y, d.x) / 6.28318 + 0.62);              // копати починають від табору
			float zig = abs(fract(turn * 18.0) - 0.5) * 2.0;
			float off = r - 46.0 - (zig - 0.5) * 5.0;
			float dug = smoothstep(part + 0.01, part - 0.01, turn);
			float ditch = smoothstep(wide, wide * 0.45, abs(off)) * dug;
			float bank = smoothstep(wide * 0.9, wide * 0.3, abs(off + wide * 1.25)) * dug;
			for (int k = 0; k < 3; k++) {                                         // підступи: ламаною до мурів
				float a = float(k) * 0.9 + 0.75;
				vec2 way = vec2(cos(a), sin(a));
				float along = dot(d, way), side = dot(d, vec2(-way.y, way.x));
				float go = step(46.0 - 24.0 * part, along) * step(along, 46.0);
				float o = side - (abs(fract(along / 9.0) - 0.5) * 2.0 - 0.5) * 9.0;
				ditch = max(ditch, go * smoothstep(wide * 1.3, wide * 0.6, abs(o)));
				bank = max(bank, go * smoothstep(wide * 0.9, wide * 0.3, abs(o - wide * 1.4)));
			}
			float tramp = smoothstep(62.0, 40.0, r + (n - 0.5) * 22.0) * smoothstep(0.35, 0.6, n) * part;
			c = mix(c, vec3(0.20, 0.145, 0.08), tramp * 0.7 * dry);
			c = mix(c, vec3(0.50, 0.38, 0.22), bank * 0.85 * dry);
			c = mix(c, vec3(0.045, 0.030, 0.018), ditch * 0.92 * dry);
		}
	}
	// тіні хмар
	float cloud = noise(at / 210.0 + vec2(TIME * 0.018, TIME * 0.006)) * 0.65 + noise(at / 80.0 + vec2(TIME * 0.026, 0.0)) * 0.35;
	c *= 1.0 - 0.30 * smoothstep(0.50, 0.72, cloud);
	float rainy = sky(at).x;                  // під дощем земля темна й лискуча
	c *= 1.0 - 0.34 * rainy;
	rough = mix(rough, 0.55, rainy * (1.0 - water) * 0.7);
	// невідоме: пергамент, на якому гори лише рельєфом
	float shown = rim(at);
	vec2 past = max(max(FROM - at, at - FROM - WIDE), vec2(0.0));      // далеко за краєм — просто аркуш, без моря
	sea *= 1.0 - smoothstep(20.0, 240.0, length(past) + (noise(at / 70.0) - 0.5) * 120.0);
	float see = seen(at) * shown;
	if (see < 1.0) {
		vec3 paper = PAPER * PAPER * (0.92 + 0.10 * noise(at / 60.0) + 0.05 * n2);
		paper = mix(paper, mix(vec3(0.25, 0.32, 0.29), vec3(0.17, 0.235, 0.23), 1.0 - cov.b), sea * 0.85);
		paper = mix(paper, vec3(0.20, 0.13, 0.07), (road * 0.45 + (water - sea) * 0.35 + smoothstep(0.80, 0.96, cov.b) * sea * 0.7 + sea * 0.35 * smoothstep(0.75, 0.95, sin(cov.b * 26.0)) * cov.b) * shown);
		paper = mix(paper, me.rgb * 0.7, me.a * (0.08 + 0.35 * clamp(edge / 2.2, 0.0, 1.0)) * (1.0 - sea) * shown);
		c = mix(paper, c, see);
		c = mix(c, vec3(0.16, 0.09, 0.04), smoothstep(0.0, 0.5, see) * smoothstep(1.0, 0.5, see) * 0.35);
		rough = mix(0.95, rough, see); spec = mix(0.1, spec, see);
		nn = normalize(mix(vec3(nn.x * 0.6 * shown, nn.y, nn.z * 0.6 * shown), nn, see));
	}
	ALBEDO = c;
	EMISSION = vec3(1.0, 0.28, 0.05) * glow * see * 1.6;
	ROUGHNESS = rough;
	SPECULAR = spec;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(nn), 0.0)).xyz);
}
