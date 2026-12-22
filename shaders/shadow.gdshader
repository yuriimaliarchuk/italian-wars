shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, skip_vertex_transform, shadows_disabled;
uniform sampler2D hmap : filter_linear, repeat_disable;
uniform float alpha = 1.0;
uniform vec2 quad = vec2(1.5, 1.0);
void vertex() {
	vec2 p = mix(vec2(MODEL_MATRIX[0].x, MODEL_MATRIX[0].z), vec2(MODEL_MATRIX[3].x, MODEL_MATRIX[3].z), alpha);
	p += (fract(vec2(INSTANCE_CUSTOM.w * 7.3, INSTANCE_CUSTOM.w * 13.7)) - 0.5) * 0.38;    // живий стрій, не шахівниця
	float h = textureLod(hmap, (p + 450.0) / 900.0, 0.0).r;
	vec3 w = vec3(p.x + 0.3 + VERTEX.x * quad.x, h + 0.07, p.y + 0.15 + VERTEX.y * quad.y);
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}
void fragment() {
	ALBEDO = vec3(0.10, 0.08, 0.05);
	ALPHA = smoothstep(0.5, 0.1, length(UV - 0.5)) * 0.42;
}
