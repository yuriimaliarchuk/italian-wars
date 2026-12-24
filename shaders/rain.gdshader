shader_type spatial;
render_mode unshaded, cull_disabled, skip_vertex_transform, shadows_disabled, depth_draw_never;
// Дощ: риски довкола камери. Місце кожної — з номера, падіння — з часу, тож симулювати нічого не треба.
global uniform float war_now;
#define now war_now
uniform float power = 0.0;
varying float a;
void vertex() {
	vec3 h = fract(vec3(float(INSTANCE_ID) * 0.7548777, float(INSTANCE_ID) * 0.5698403, float(INSTANCE_ID) * 0.3819660));
	vec3 box = vec3(46.0, 26.0, 46.0), cam = INV_VIEW_MATRIX[3].xyz;
	vec3 p = h * box; p.y -= now * (21.0 + h.x * 6.0); p.x += now * 2.4;
	p = mod(p - cam, box) - box * 0.5 + cam;
	vec3 d = normalize(vec3(0.11, -1.0, 0.0)), s = normalize(cross(d, cam - p) + vec3(1e-4));
	vec3 w = p + d * VERTEX.y * 0.95 + s * VERTEX.x * 0.016;
	a = step(h.z * 0.999 + 0.0005 * float(INSTANCE_ID % 2), power) * 0.34 * smoothstep(2.5, 9.0, distance(cam, p));
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
}
void fragment() { ALBEDO = vec3(0.80, 0.85, 0.92); ALPHA = a; }
