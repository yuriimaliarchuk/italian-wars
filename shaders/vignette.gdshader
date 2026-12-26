shader_type canvas_item;
// Темніші краї кадру й легке зерно: око тримається середини, картинка не пласка.
uniform float power = 0.27;
void fragment() {
	vec2 q = UV - 0.5; float d = dot(q * vec2(1.0, 0.92), q * vec2(1.0, 0.92)) * 2.6;
	float g = fract(sin(dot(floor(FRAGCOORD.xy), vec2(12.9898, 78.233)) + floor(TIME * 12.0) * 3.1) * 43758.5453) - 0.5;
	COLOR = vec4(vec3(0.02, 0.025, 0.03) + max(g, 0.0) * 0.08, clamp(power * smoothstep(0.25, 1.25, d) + abs(g) * 0.018, 0.0, 1.0));
}
