shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, skip_vertex_transform, shadows_disabled;
// Клуб диму: народжується, росте, його зносить вітром, тане. Усе рахує відеокарта.
// Клуб знято з об'ємної хмари з шести боків (tools/gen_smoke.py): складаємо їх за напрямком сонця, тож дим має світлий і темний бік,
// а проти сонця світиться по краю.
uniform sampler2D tex : filter_linear_mipmap;
uniform sampler2D hmap : filter_linear, repeat_disable;
global uniform vec3 war_sun;             // куди до сонця
global uniform vec3 war_sun_c;           // яке воно: колір на силу
global uniform vec3 war_sky_c;           // світло неба
global uniform vec4 war_boom;            // найдужчий постріл цієї миті: де (xyz) і яка сила
global uniform float war_now;
#define now war_now
uniform float lit = 1.0;       // уночі дим не світиться сам
uniform vec2 wind = vec2(1.1, 0.35);
varying float a;
varying vec3 col;
varying float low;
varying flat vec3 sunv;      // сонце в осях клубу: вправо, вгору, до глядача
varying flat float pick;
varying vec3 at;
varying flat float thick;
varying flat float glow;   // наскільки постріл підсвітив цей клуб зсередини
varying float hot;       // спалах пострілу: гаряча серцевина й язики, а не пляма
void vertex() {
	float birth = MODEL_MATRIX[0].x;
	vec4 cd = INSTANCE_CUSTOM;            // розмір, життя, вид (0 дим, 1 спалах, 2 пил, 3 чорний дим), випадковість
	float u = (now - birth) / max(0.01, cd.y);
	vec3 r = INV_VIEW_MATRIX[0].xyz;
	vec3 up = INV_VIEW_MATRIX[1].xyz;
	vec3 c = MODEL_MATRIX[3].xyz;
	float size = cd.x; pick = floor(fract(cd.w * 43.7) * 4.0);
	col = vec3(0.60, 0.585, 0.555); low = 0.0; hot = 0.0;
	if (cd.z > 3.5 && cd.z < 4.5) {
		// грудка дерну: вилітає й падає
		float t = now - birth, an0 = cd.w * 97.0, v0 = 1.2 + 2.6 * fract(cd.w * 31.0), up0 = 3.0 + 3.4 * fract(cd.w * 57.0);
		c.xz += vec2(cos(an0), sin(an0)) * v0 * t; c.y += up0 * t - 4.9 * t * t;
		a = t >= 0.0 && t < cd.y ? 1.0 : 0.0; col = mix(vec3(0.20, 0.14, 0.08), vec3(0.24, 0.27, 0.11), step(0.6, fract(cd.w * 13.0)));
	} else if (cd.z > 0.5 && cd.z < 1.5) {
		a = u < 1.0 && u >= 0.0 ? 1.0 - u * 0.4 : 0.0;
		col = vec3(1.0, 0.78, 0.45); hot = 1.0 + cd.w; size *= 1.15 - 0.3 * u;
	} else if (cd.z > 5.5) {
		// фонтан землі від ядра: злітає стовпом і осідає
		float t = now - birth, v0 = 5.0 + 5.0 * fract(cd.w * 31.0);
		c.y += max(-0.3, v0 * t - 5.5 * t * t); c.xz += vec2(cos(cd.w * 97.0), sin(cd.w * 97.0)) * t * 1.1;
		size *= 0.5 + 1.3 * u; a = u >= 0.0 && u < 1.0 ? 0.95 * pow(1.0 - u, 0.8) : 0.0; col = vec3(0.135, 0.095, 0.055);
	} else {
		float g = 1.0 - exp(-u * 4.5);
		size *= 0.35 + g * 1.0 + u * 0.7;
		c.xz += wind * (now - birth) * (0.7 + cd.w * 0.6);
		c.y += g * cd.x * 0.35 + u * cd.x * 0.35;
		a = u >= 0.0 && u < 1.0 ? pow(1.0 - u, 1.35) * 0.50 * smoothstep(0.0, 0.05, u) : 0.0;
		if (cd.z < 0.5) {
			// пороховий дим важкий: стелиться вздовж ряду, шириться вбік і поволі рветься
			low = 1.0; c.y -= u * cd.x * 0.22; a *= 0.95 - 0.40 * smoothstep(0.1, 0.6, u); size *= 1.0 + 0.9 * u;
		}
		if (cd.z > 4.5) { low = 1.0; c.y -= u * cd.x * 0.30 + cd.x * 0.12; a = u >= 0.0 && u < 1.0 ? 0.24 * smoothstep(0.0, 0.12, u) * pow(1.0 - u, 0.8) : 0.0; }
		else if (cd.z > 2.5) col = vec3(0.12, 0.105, 0.095);
		else if (cd.z > 1.5) { col = vec3(0.50, 0.40, 0.26); a *= 0.55; }
		col *= 0.9 + cd.w * 0.1; size *= 1.45;      // хмара займає не всю картинку
	}
	if (hot < 0.5) a *= smoothstep(size * 0.35 + 0.5, size * 1.3 + 4.0, length(CAMERA_POSITION_WORLD - c));          // крізь дим біля самого ока видно
	if (a <= 0.0) size = 0.0;
	float an = low > 0.5 ? (cd.w - 0.5) * 0.8 + u * 0.3 : cd.w * 6.28 + u * 0.4;
	vec2 vx = low > 0.5 ? VERTEX.xy * vec2(cd.w < 0.5 ? -1.25 : 1.25, 0.78 + 0.2 * u) : VERTEX.xy;
	vec2 q = mat2(vec2(cos(an), sin(an)), vec2(-sin(an), cos(an))) * vx * size;
	at = c + r * q.x + up * q.y; thick = size;
	vec3 ax = r * cos(an) + up * sin(an), ay = up * cos(an) - r * sin(an);
	sunv = vec3(dot(war_sun, ax), dot(war_sun, ay), dot(war_sun, INV_VIEW_MATRIX[2].xyz));
	if (low > 0.5 && cd.w < 0.5) sunv.x = -sunv.x;         // картинку віддзеркалено
	vec3 bd = c - war_boom.xyz; glow = war_boom.w * exp(-dot(bd, bd) / 60.0);
	VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}
void fragment() {
	vec2 uv = (vec2(mod(pick, 2.0), floor(pick * 0.5)) + clamp(UV, 0.004, 0.996)) * vec2(0.25, 0.5);
	vec4 t = texture(tex, uv), k6 = texture(tex, uv + vec2(0.5, 0.0));
	vec3 w = sunv * sunv, sg = step(0.0, sunv);
	float key = w.x * mix(t.g, t.r, sg.x) + w.y * mix(k6.r, t.b, sg.y) + w.z * mix(k6.b * 1.35, k6.g, sg.z);
	float up_l = mix(t.b, k6.g, 0.35);
	ALBEDO = col * (war_sun_c * key * 0.74 + war_sky_c * (0.45 + 0.75 * up_l)) * mix(0.35, 1.0, lit) + col * vec3(0.10, 0.075, 0.05) * (1.0 - lit)
		+ col * vec3(1.9, 1.02, 0.42) * glow * (0.35 + 0.65 * t.a);
	ALPHA = pow(t.a, 1.45) * a * smoothstep(-0.05, clamp(thick * 0.22, 0.12, 1.4), at.y - textureLod(hmap, (at.xz + 450.0) / 900.0, 0.0).r);
	if (hot > 0.5) {
		vec2 q = UV * 2.0 - 1.0; float d = length(q), an = atan(q.y, q.x), s = hot * 31.0;
		float edge = 0.66 + 0.11 * sin(an * 3.0 + s) + 0.07 * sin(an * 7.0 - s * 1.7), k = clamp(1.0 - d / edge, 0.0, 1.0) * 1.2;
		ALBEDO = mix(vec3(0.95, 0.20, 0.03), vec3(1.0, 0.58, 0.16), smoothstep(0.05, 0.50, k)) * 1.25 + vec3(0.5, 0.5, 0.35) * smoothstep(0.55, 0.95, k);
		ALPHA = a * smoothstep(0.0, 0.55, k);
	}
}
