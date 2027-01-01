shader_type canvas_item;
// Стратегічна карта: намальована земля + барви володінь уздовж меж, зимовий сніг, тіні хмар, бліки на морі, темніші краї листа.
uniform sampler2D zones : filter_nearest, repeat_disable;      // r — номер міста × 8, g — висота, b — суходіл
uniform float pitch = 4.0;                       // на що помножено номер міста в zones.png
uniform vec4 owner[128] : source_color;                          // барва господаря; a = 0 — нічия земля
uniform vec3 eyes[96];                                       // де видно: x, y у точках світу, z — радіус
uniform float winter = 0.0;
uniform float autumn = 0.0;
uniform float zoom = 1.0;
uniform vec2 WIDE = vec2(2040.0, 1000.0);
uniform vec2 FROM = vec2(-330.0, -80.0);

vec4 who(vec2 uv) { return owner[int(texture(zones, uv).r * 255.0 / pitch + 0.5)]; }
float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec3 c = texture(TEXTURE, UV).rgb;
	vec3 z = texture(zones, UV).rgb;
	float land = step(0.5, z.b);
	vec2 w = UV * WIDE;                          // у точках світу
	float n = noise(w / 9.0);
	// сніг спускається з гір на передгір'я, рівнину лише припорошує
	float h = z.g + (n - 0.5) * 0.10 + (noise(w / 34.0) - 0.5) * 0.10;
	float snow = winter * land * (smoothstep(0.10, 0.34, h) * 0.80 + smoothstep(0.55, 0.75, n) * 0.16);
	float l = dot(c, vec3(0.3, 0.59, 0.11));
	vec3 raw = c;
	c = mix(c, c * vec3(1.09, 0.95, 0.74), autumn * land * smoothstep(-0.02, 0.10, c.g - c.b) * (0.45 + 0.4 * noise(w / 26.0)));
	c = mix(c, vec3(0.93, 0.93, 0.92) * (0.42 + l * 0.85), clamp(snow, 0.0, 1.0));
	c = mix(c, vec3(l) * vec3(1.0, 1.01, 1.05), winter * 0.22 * land);
	// володіння: на межі барва густа, до середини тане
	vec4 me = who(UV);
	if (land > 0.5) {
		float near = 0.0, line = 0.0;
		for (int i = 0; i < 8; i++) {
			float a = float(i) * 0.7854 + 0.3;
			vec2 d = vec2(cos(a), sin(a)) / WIDE;
			for (int k = 1; k <= 3; k++) {
				vec3 q = texture(zones, UV + d * (float(k) * 6.0 + n * 2.0)).rgb;
				if (q.b > 0.5 && distance(owner[int(q.r * 255.0 / pitch + 0.5)], me) > 0.02) { near += (4.0 - float(k)) / 5.3; break; }
			}
			if (distance(who(UV + d / zoom), me) > 0.02) line = 1.0;
		}
		vec3 dye = mix(c, me.rgb * (0.35 + l * 1.15), 0.75);
		c = mix(c, dye, me.a * (0.17 + 0.62 * clamp(near / 2.2, 0.0, 1.0)));
		c = mix(c, vec3(0.20, 0.13, 0.08), line * 0.55);
	} else {
		float s = noise(w / vec2(15.0, 4.0) + vec2(TIME * 0.35, TIME * 0.12)) * noise(w / vec2(9.0, 3.0) - vec2(TIME * 0.22, 0.0));
		c += smoothstep(0.52, 0.74, s) * 0.10;
	}
	float cloud = noise(w / 210.0 + vec2(TIME * 0.018, TIME * 0.006)) * 0.65 + noise(w / 80.0 + vec2(TIME * 0.026, 0.0)) * 0.35;
	c *= 1.0 - 0.16 * smoothstep(0.52, 0.74, cloud);
	// куди не сягає око — ненамальований папір: лишився тільки пером накреслений обрис
	float see = 0.0;
	float wob = (noise(w / 38.0) - 0.5) * 46.0 + (n - 0.5) * 14.0;
	vec2 at = w + FROM;
	for (int i = 0; i < 96; i++) if (eyes[i].z > 0.0) see = max(see, smoothstep(eyes[i].z + 26.0, eyes[i].z - 26.0, distance(at, eyes[i].xy) + wob));
	if (see < 1.0) {
		vec2 e = vec2(1.6) / WIDE;
		float a = dot(texture(TEXTURE, UV + vec2(e.x, 0.0)).rgb, vec3(0.333)), b = dot(texture(TEXTURE, UV + vec2(0.0, e.y)).rgb, vec3(0.333));
		float o = dot(raw, vec3(0.333));
		float ink = clamp((abs(a - o) + abs(b - o)) * 2.6 - 0.08, 0.0, 0.75);
		vec3 paper = vec3(0.86, 0.785, 0.61) * (0.93 + 0.09 * noise(w / 60.0) + 0.05 * hash(floor(w * 1.5)));
		paper = mix(paper, vec3(0.70, 0.72, 0.64), (1.0 - land) * 0.45);
		paper = mix(paper, vec3(0.30, 0.20, 0.12), ink * 0.62);
		paper = mix(paper, me.rgb, me.a * 0.12 * land);
		c = mix(paper, c, see);
		c = mix(c, vec3(0.42, 0.30, 0.18), smoothstep(0.0, 0.5, see) * smoothstep(1.0, 0.5, see) * 0.35);
	}
	COLOR = vec4(c, 1.0);
}
