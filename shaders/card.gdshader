shader_type canvas_item;
// Силует на картці: овал барви війська позаду, фігура — як намалював автор, без жодного контуру.
uniform vec3 side_c : source_color = vec3(0.7, 0.15, 0.11);
uniform vec2 oval_c = vec2(0.5, 0.5);
uniform vec2 oval_r = vec2(0.2, 0.47);
uniform float oval_a = 0.62;

void fragment() {
	vec4 t = texture(TEXTURE, UV);
	float d = length((UV - oval_c) / oval_r), w = fwidth(d);
	vec4 o = vec4(side_c * mix(1.12, 0.80, smoothstep(0.2, 1.0, d)), oval_a * (1.0 - smoothstep(1.0 - w, 1.0 + w, d)));
	float a = t.a + o.a * (1.0 - t.a);
	COLOR = vec4(mix(o.rgb, t.rgb, t.a / max(a, 0.001)), a);
}
