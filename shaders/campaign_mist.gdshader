shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled;
// Хмари над невідомим і край світу. Над тим, що видно, — лише рідкі клоччя, і зблизька вони тануть.
#include "campaign_see.gdshaderinc"
uniform float close = 0.0;
varying vec2 at;

void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz * 10.0; }

void fragment() {
	vec2 p = at + vec2(TIME * 3.0, TIME * 1.1);
	float n = noise(p / 190.0) * 0.50 + noise(p / 83.0) * 0.27 + noise(p / 37.0) * 0.15 + noise(p / 15.0) * 0.08;
	float dark = 1.0 - seen(at) * rim(at);
	float a = smoothstep(0.50, 0.80, n) * mix(0.05, 0.34, dark) * (1.0 - close * 0.9);
	ALBEDO = mix(vec3(0.86, 0.84, 0.80), vec3(0.70, 0.64, 0.53), dark * 0.7);
	ALPHA = a;
}
