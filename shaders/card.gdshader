shader_type canvas_item;
// Силует на картці: овал барви війська позаду, тонкий темний контур, щоб біла зброя не губилась на світлому папері.
uniform vec3 side_c : source_color = vec3(0.7, 0.15, 0.11);
uniform vec2 oval_c = vec2(0.5, 0.5);
uniform vec2 oval_r = vec2(0.2, 0.47);
uniform float oval_a = 0.62;
uniform float rim = 0.011;            // товщина контуру, частка висоти холста

void fragment() {
	vec4 t = texture(TEXTURE, UV);
	vec2 e = vec2(rim * TEXTURE_PIXEL_SIZE.x / TEXTURE_PIXEL_SIZE.y, rim);
	float edge = t.a;
	for (int i = 0; i < 8; i++) { float a = float(i) * 0.7854; edge = max(edge, texture(TEXTURE, UV + vec2(cos(a), sin(a)) * e).a); }
	float d = length((UV - oval_c) / oval_r), w = fwidth(d);
	vec4 o = vec4(side_c * mix(1.12, 0.80, smoothstep(0.2, 1.0, d)), oval_a * (1.0 - smoothstep(1.0 - w, 1.0 + w, d)));
	vec3 ink = vec3(0.07, 0.045, 0.03);
	float a = edge + o.a * (1.0 - edge);
	vec3 c = mix(o.rgb, ink, edge / max(a, 0.001));
	c = mix(c, t.rgb, t.a);
	COLOR = vec4(c, max(a, t.a));
}
