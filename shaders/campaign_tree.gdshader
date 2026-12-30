shader_type spatial;
render_mode cull_back, diffuse_burley, specular_disabled;
// Дерева об'ємної карти: крони й ялини, восени рудіють, узимку в снігу, у невідомому — папір.
#include "campaign_see.gdshaderinc"
varying float see;
varying vec3 dye;
varying float top;

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	vec2 at = o.xz * 10.0;
	see = seen(at) * rim(at);
	float r = hash(at * 3.7), fir = INSTANCE_CUSTOM.x;
	vec3 leaf = mix(vec3(0.115, 0.165, 0.050), vec3(0.165, 0.200, 0.065), r);
	leaf = mix(leaf, mix(vec3(0.34, 0.16, 0.035), vec3(0.42, 0.27, 0.06), r), autumn * (0.55 + 0.45 * hash(at)));
	leaf = mix(leaf, vec3(0.13, 0.095, 0.065), winter * 0.8);
	dye = mix(leaf, mix(vec3(0.045, 0.085, 0.040), vec3(0.065, 0.11, 0.05), r), fir);
	top = clamp(VERTEX.y / 1.6, 0.0, 1.0);
	dye = mix(dye, vec3(0.75, 0.79, 0.85), winter * smoothstep(0.35, 0.9, top) * 0.75);
	dye *= 0.55 + 0.6 * top;
	for (int i = 0; i < hurts; i++) {        // довкола обложеного міста дерева зрубано, довкола спаленого — обвуглено
		float r = distance(at, hurt[i].xy) / max(big[i], 0.1);
		if (hurt[i].z > 0.0 && r < 30.0 + 34.0 * hurt[i].z) VERTEX *= 0.0;
		dye = mix(dye, vec3(0.035, 0.028, 0.024), hurt[i].w * smoothstep(88.0, 50.0, r + (hash(at) - 0.5) * 30.0));
	}
	dye = mix(PAPER * PAPER * (0.62 + 0.3 * top), dye, see);
}

void fragment() {
	ALBEDO = dye;
	ROUGHNESS = 1.0;
}
