shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
uniform sampler2D atlas : source_color, filter_linear_mipmap;
varying vec3 tint;
varying float col;
void vertex() { tint = COLOR.rgb; col = INSTANCE_CUSTOM.x; }
void fragment() {
	vec4 t = texture(atlas, vec2((col + UV.x) / 4.0, UV.y), -0.5);
	if (t.a < 0.4) discard;
	float key = smoothstep(0.08, 0.3, min(t.r, t.b) - t.g);
	ALBEDO = mix(t.rgb, tint * (0.35 + t.r), key) * 0.68;
}
