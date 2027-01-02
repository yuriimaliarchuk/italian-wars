// Матеріали бійця: сукно, розрізи на рукавах, лати, шкіра, кінська шерсть.
varying vec4 v_col;
varying vec3 v_obj;
varying float v_pat;
varying float v_metal;
varying float v_rough;
varying float v_seed;
varying vec3 v_tint;
varying vec3 v_side;        // барва війська: шарф, перо, попона
varying float v_part;       // котра кістка: 0 тулуб, 1 голова
varying vec3 v_on;          // нормаль у спокої: за нею фактура лягає з трьох боків
global uniform sampler2D war_cloth : filter_linear_mipmap_anisotropic, repeat_enable;      // r сукно, g сталь, b шкіра, a плями (tools/gen_cloth.py)
uniform float gore = 0.0;          // яку частку загону вже забризкало кров'ю
uniform float soot = 0.0;          // скільки пороху вже спалили: чорні руки й щоки стрільців
uniform float mire = 0.0;          // наскільки розкисла земля: багно до колін і вище
float sq(float a) { return a * a; }          // pow від від'ємного у шейдері — «не число»: замість ока виходила чорна пляма
float h31(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }
float blot(vec3 p) {
	vec3 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h31(i), h31(i + vec3(1, 0, 0)), f.x), mix(h31(i + vec3(0, 1, 0)), h31(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(h31(i + vec3(0, 0, 1)), h31(i + vec3(1, 0, 1)), f.x), mix(h31(i + vec3(0, 1, 1)), h31(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
// фактура з трьох боків: розгорток у ліплених тіл нема. Плитка — пів метра, у кожного бійця зсунута
vec4 stuff(vec3 p, float k) {
	vec3 w = v_on * v_on; w *= w; w /= w.x + w.y + w.z + 1e-4;
	p = p * k + vec3(fract(v_seed * 17.0), fract(v_seed * 29.0), fract(v_seed * 43.0)) + v_part * 0.37;
	return texture(war_cloth, p.zy) * w.x + texture(war_cloth, p.xz) * w.y + texture(war_cloth, p.xy) * w.z;
}
// рельєф без дотичних: нахил із того, як висота міняється між сусідніми точками екрана
vec3 dent(vec3 n, vec3 at, float h, float k) {
	vec3 dx = dFdx(at), dy = dFdy(at), a = cross(dy, n), b = cross(n, dx); float d = dot(dx, a);
	vec3 g = sign(d) * (dFdx(h) * a + dFdy(h) * b);
	return normalize(max(abs(d), 1e-12) * n - g * k);
}
vec3 own_cloth(float s) {
	float k = fract(s * 19.0);
	return k < 0.28 ? vec3(0.105, 0.068, 0.040) : (k < 0.50 ? vec3(0.170, 0.132, 0.082) : (k < 0.68 ? vec3(0.050, 0.050, 0.055) : (k < 0.84 ? vec3(0.090, 0.092, 0.060) : vec3(0.200, 0.185, 0.150))));
}
float own_share(float s) { return fract(s * 7.7) < 0.46 ? 0.10 : 0.86; }
// рослинна фарба: темніша й не така чиста, як на прапорі
vec3 muted(vec3 t) { return mix(vec3(dot(t, vec3(0.30, 0.55, 0.15))) * vec3(1.08, 1.0, 0.88), t, 0.62) * 0.80; }
// волосся, борода й брови одного кольору; у старших сиве
vec3 mane(float s) {
	float k = fract(s * 61.0);
	vec3 c = k < 0.42 ? vec3(0.045, 0.024, 0.012) : (k < 0.62 ? vec3(0.090, 0.048, 0.020) : (k < 0.76 ? vec3(0.012, 0.010, 0.009) : (k < 0.86 ? vec3(0.190, 0.120, 0.050) : (k < 0.92 ? vec3(0.150, 0.050, 0.014) : vec3(0.22, 0.20, 0.17)))));
	return c;
}
float years(float s) { return fract(s * 61.0) >= 0.92 ? 1.0 : pow(fract(s * 227.0), 1.6); }      // 0 — хлопець, 1 — старий вояк
vec3 look(out float rough, out float metal, out float bump) {
	vec4 tx = stuff(v_obj, 2.0), wide = stuff(v_obj, 0.61);      // дрібне й велике
	int pat = int(v_pat + 0.5);
	bool own_made = pat == 8;      // тіло зліплене руками: кольори автора лишаємо, додаємо тільки барви
	// руки й зброя лічать висоту від плеча, а не від землі: багно й панчохи — не для них
	float high = v_part > 5.5 && v_part < 11.5 ? 1.2 : v_obj.y;
	vec3 c = pow(v_col.rgb, vec3(2.2));
	// армії ще без одностроїв: кольори загону видно, але кожен убраний по-своєму
	// половина вдягнена в барви полку, решта — у своє сукно; спільне в усіх — шарф через плече, як тоді й розрізняли своїх
	vec3 own = own_cloth(v_seed);
	vec3 team = muted(v_tint);
	vec3 dye = mix(team, own, own_share(v_seed)) * (0.80 + 0.45 * fract(v_seed * 31.0));
	// у пішого війська частина рукавів і штанів — теж у барві сторони: здалеку саме її й видно
	if ((pat == 1 || pat == 3 || own_made) && fract(v_seed * 23.0) < 0.55) dye = mix(dye, v_side * 0.72, 0.70);
	if (pat == 1) {
		float st = smoothstep(0.35, 0.65, abs(fract((atan(v_obj.z, v_obj.x) * 1.9) + v_obj.y * 0.6) - 0.5) * 2.0);
		dye = mix(dye, mix(vec3(0.52, 0.42, 0.24), dye * 0.30, step(0.5, fract(v_seed * 11.0))), st * 0.75);
	} else if (pat == 5) {
		// більшість попон у барві війська, решта строкаті: одностроїв ще нема
		if (fract(v_seed * 57.0) < 0.72) dye = v_side * (0.62 + 0.30 * fract(v_seed * 31.0));
// попона: ромби, тонка сітка між ними й облямівка по подолу
		vec2 g = vec2(v_obj.z * 3.2 + v_obj.y * 2.6, v_obj.z * 3.2 - v_obj.y * 2.6), f = abs(fract(g) - 0.5);
		float line = smoothstep(0.43, 0.47, max(f.x, f.y)), hem = 1.0 - smoothstep(0.735, 0.745, v_obj.y), chk = mod(floor(g.x) + floor(g.y), 2.0);
		dye = mix(dye * mix(1.0, 0.80, chk), dye * 0.42, max(line * 0.7, hem));
		dye = mix(dye, vec3(0.42, 0.31, 0.10), smoothstep(0.735, 0.74, v_obj.y) * (1.0 - smoothstep(0.765, 0.77, v_obj.y)));
	}
	if (v_part > 9.5 && v_part < 10.5 && v_col.a > 0.5) dye = (step(0.5, fract(v_obj.y * 1.6 + atan(v_obj.z, v_obj.x) / 6.2832)) > 0.5 ? v_side * 0.85 : vec3(0.40, 0.36, 0.28)) * (fract(v_seed * 29.0) < 0.45 ? 1.0 : 0.0) + vec3(0.17, 0.105, 0.052) * (fract(v_seed * 29.0) < 0.45 ? 0.0 : 1.0);      // спис: у кого смугастий, у кого просто дерев'яний
	float sash = 1.0 - smoothstep(0.080, 0.100, abs(v_obj.y - 1.20 - v_obj.x * 1.15));
	if (pat < 4 && v_col.a > 0.3 && v_part < 5.5 && v_obj.y > 0.92 && v_obj.y < 1.52 && abs(v_obj.x) < 0.30) dye = mix(dye, v_side * 1.25, sash);
	if (v_part > 0.5 && v_part < 1.5 && pat == 0 && v_col.a > 0.5 && v_obj.y > 1.70) dye = v_side * 0.62;      // перо
	c = mix(c, dye * c * 2.6, v_col.a);
	if (own_made && v_part < 0.5 && abs(v_obj.x) < 0.17 && v_obj.y > 0.92 && v_obj.y < 1.48) c = mix(c, v_side * 0.8, sash);
	if (pat == 4 || pat == 7) {
		// масть: гніді з чорними ногами, вороні, руді, буланий і сірі в яблуках; грива до масті
		float k = fract(v_seed * 5.3), leg = 1.0 - smoothstep(0.42, 0.72, v_obj.y), w = fract(v_seed * 37.0);
		vec3 coat = k < 0.38 ? vec3(0.125, 0.050, 0.020) : (k < 0.56 ? vec3(0.026, 0.019, 0.016) : (k < 0.80 ? vec3(0.200, 0.078, 0.028) : (k < 0.90 ? vec3(0.300, 0.190, 0.085) : vec3(0.40, 0.385, 0.35))));
		coat *= 0.80 + 0.45 * fract(v_seed * 71.0);
		vec3 dark = vec3(0.016, 0.012, 0.010);
		if (pat == 7) { c = (k < 0.56 || (k >= 0.80 && k < 0.90) ? dark : (k < 0.80 ? coat * 0.75 : vec3(0.26, 0.25, 0.235))) * (0.75 + 0.5 * h31(floor(v_obj * vec3(60.0, 5.0, 60.0)))); }
		else {
			float sh = v_col.r / 0.55;
			if (k >= 0.90) coat *= 0.72 + 0.42 * smoothstep(0.25, 0.6, length(fract(v_obj.zy * 7.0 + sin(v_obj.yz * 9.0) * 0.3) - 0.5) * 1.3);
			coat = mix(coat, dark, leg * (k < 0.56 || k >= 0.80 ? 0.9 : 0.25));
			// білі панчохи й лисина
			float foot = fract(w * 7.0 + (v_obj.x > 0.0 ? 0.37 : 0.0) + (v_obj.z > 0.0 ? 0.61 : 0.0));
			coat = mix(coat, vec3(0.46, 0.43, 0.38), (foot < 0.28 ? 1.0 - smoothstep(0.26, 0.32, v_obj.y) : 0.0));
			if (v_obj.z > 0.98 && v_obj.y > 1.45) { float fr = v_obj.y - (1.925 - (v_obj.z - 0.955) * 1.05); coat = mix(coat, vec3(0.50, 0.47, 0.42), step(w, 0.5) * step(0.03, fr) * (1.0 - smoothstep(0.012, 0.030, abs(v_obj.x)))); coat = mix(coat, dark * 1.6, 0.7 * smoothstep(1.24, 1.36, v_obj.z)); }
			c = coat * sh * sh;
		}
	}
	if (pat == 6) {
		c = mane(v_seed);
	}
	else if (pat < 4 && v_metal < 0.5 && high < 0.62) {
		// панчохи: небілена вовна, у кожного своя, внизу багно
		float lum = dot(c, vec3(0.333)); vec3 hose = fract(v_seed * 13.0) < 0.4 ? vec3(0.20, 0.175, 0.135) : (fract(v_seed * 13.0) < 0.7 ? vec3(0.095, 0.075, 0.052) : own * 0.9);
		c = mix(c, hose, smoothstep(0.22, 0.45, lum)); c = mix(c, vec3(0.080, 0.062, 0.040), 0.55 * (1.0 - smoothstep(0.05, 0.42, v_obj.y)));
	}
	if (v_part > 0.5 && v_part < 1.5 && pat == 0 && v_metal < 0.5 && v_col.a < 0.3) {
		// обличчя: засмага в кожного своя, очниці, очі, брови, ніс у світлі, рум'янець і рот. Лише там, де справді шкіра, а не капелюх.
		vec3 q = (v_obj - vec3(0.0, 1.655, 0.012)) / vec3(0.083, 0.115, 0.098);
		if (v_col.r > 0.6 && v_col.r > v_col.b * 1.25) c *= mix(vec3(0.66, 0.55, 0.46), vec3(1.04, 0.98, 0.95), fract(v_seed * 73.0));
		if (length(q) < 1.34 && v_col.r > 0.6 && v_col.r > v_col.b * 1.25) {
			if (q.z > 0.0) {
				float x = abs(v_obj.x), y = v_obj.y - 1.655, sg = sign(v_obj.x), old = years(v_seed), px = max(fwidth(v_obj.y), 0.0004);
				vec3 hair = mane(v_seed);
				float tilt = (fract(v_seed * 41.0) - 0.5) * 0.35, open = mix(0.0044, 0.0070, fract(v_seed * 233.0)) * mix(1.0, 0.82, old), ex = x - 0.034, ey = y - 0.020 - ex * tilt * 0.6;
				c *= 1.0 - mix(0.36, 0.56, old) * exp(-(sq(ex / 0.021) + sq((y - 0.022) / 0.017)));          // очниця
				// око: мигдаль, райдужка, зіниця, блиск, верхня повіка
				float lid = open * (1.0 - sq(clamp(abs(ex) / 0.0135, 0.0, 1.0))), eye = (1.0 - smoothstep(-px, px, abs(ey) - lid)) * step(abs(ex), 0.0132), iris = length(vec2(ex - 0.0012 * sg * (fract(v_seed * 239.0) - 0.5), ey));
				float hue = fract(v_seed * 241.0); vec3 ic = hue < 0.5 ? vec3(0.055, 0.026, 0.010) : (hue < 0.74 ? vec3(0.060, 0.095, 0.130) : (hue < 0.88 ? vec3(0.070, 0.080, 0.040) : vec3(0.110, 0.110, 0.100)));
				vec3 ec = mix(vec3(0.40, 0.355, 0.31), ic, 1.0 - smoothstep(0.0058, 0.0066, iris)); ec = mix(ec, vec3(0.008), 1.0 - smoothstep(0.0024, 0.0030, iris));
				ec += 0.5 * (1.0 - smoothstep(0.0008, 0.0014, length(vec2(ex - 0.0020, ey - 0.0022)))); c = mix(c, ec * smoothstep(-0.2, 0.7, (lid - ey) / (2.0 * open)), eye);
				c *= 1.0 - 0.62 * (1.0 - smoothstep(0.0008, 0.0022 + px, abs(ey - lid))) * step(abs(ex), 0.0145);          // повіка
				c *= 1.0 - 0.30 * old * (1.0 - smoothstep(0.001, 0.0045, abs(ey + open + 0.006 + abs(ex) * 0.10))) * step(abs(ex), 0.015);          // мішки
				// брова: тонка чи кошлата, рівна чи зламана, з волосинами
				float bw = mix(0.0028, 0.0066, fract(v_seed * 251.0)), by = y - 0.0415 - ex * tilt + 0.10 * abs(ex - 0.006);
				c = mix(c, hair * 0.9 + 0.004, 0.85 * (1.0 - smoothstep(bw * 0.6, bw + px, abs(by))) * (1.0 - smoothstep(0.016, 0.022, abs(ex))));
				c *= 1.0 + 0.16 * exp(-sq(x / 0.009)) * smoothstep(0.03, 0.0, y) * step(-0.030, y);          // спинка носа
				c *= 1.0 - 0.22 * exp(-sq((x - 0.014) / 0.005)) * smoothstep(0.012, -0.018, y) * smoothstep(-0.034, -0.024, y);          // крила носа
				c *= 1.0 - 0.40 * exp(-(sq(x / 0.017) + sq((y + 0.032) / 0.005)));          // тінь під носом
				float ruddy = 0.35 + 0.65 * fract(v_seed * 257.0);
				c = mix(c, c * vec3(1.22, 0.76, 0.70), ruddy * (0.60 * exp(-(sq((x - 0.045) / 0.020) + sq((y + 0.018) / 0.018))) + 0.55 * exp(-(sq(x / 0.012) + sq((y + 0.018) / 0.012)))));          // щоки й ніс, обвітрені
				// рот: губи різної товщини, кутики вгору чи вниз
				float mw = mix(0.019, 0.027, fract(v_seed * 263.0)), lip = mix(0.0030, 0.0062, fract(v_seed * 269.0)), my = y + 0.049 + (fract(v_seed * 271.0) - 0.35) * 0.35 * x * x / 0.02, mk = 1.0 - smoothstep(mw - 0.004, mw, x);
				c = mix(c, c * vec3(0.90, 0.52, 0.48), 0.75 * mk * (1.0 - smoothstep(lip * 0.7, lip + px, abs(my + 0.0012))));
				c = mix(c, vec3(0.055, 0.018, 0.014), 0.85 * mk * (1.0 - smoothstep(0.0006, 0.0014 + px, abs(my))));
				c *= 1.0 - 0.18 * exp(-(sq(x / 0.016) + sq((y + 0.060) / 0.004)));
				// роки: зморшки на чолі, гусячі лапки, складки від носа до рота
				float fold = (1.0 - smoothstep(0.0006, 0.0022 + px, abs(x - 0.021 - (-0.022 - y) * 0.50))) * smoothstep(-0.056, -0.046, y) * smoothstep(-0.018, -0.026, y);
				float brow = (1.0 - smoothstep(0.05, 0.40, abs(fract((y + 0.0015 * sin(v_obj.x * 90.0 + v_seed * 60.0)) * 105.0) - 0.5))) * smoothstep(0.050, 0.056, y) * smoothstep(0.045, 0.030, x);
				float crow = (1.0 - smoothstep(0.05, 0.35, abs(fract((y - 0.020) / (0.004 + (x - 0.050) * 0.25)) - 0.5))) * smoothstep(0.049, 0.053, x) * smoothstep(0.066, 0.058, x) * step(abs(y - 0.020), 0.011);
				c *= 1.0 - smoothstep(0.25, 0.8, old) * (0.42 * fold + 0.30 * brow + 0.28 * crow);
				// щетина в кожного, хто не голився: темніє щелепа й під носом
				float bristle = smoothstep(-0.018, -0.045, y - 0.35 * max(0.0, x - 0.035)) * (1.0 - 0.75 * mk * step(abs(my), 0.007)), when = fract(v_seed * 277.0);
				c = mix(c, hair * 1.3 + c * 0.25, bristle * smoothstep(0.25, 1.0, when) * 0.55 * (0.75 + 0.25 * blot(v_obj * 620.0)));
				// шрам навскоси через щоку чи брову в одного з семи, у ветеранів частіше
				float cut = fract(v_seed * 281.0);
				if (cut < 0.10 + 0.10 * old) { float sl = mix(-0.9, 0.9, fract(v_seed * 283.0)), side = fract(v_seed * 293.0) < 0.5 ? -1.0 : 1.0, at = (y - 0.004) + (v_obj.x * side - 0.040) * sl * 2.0 + 0.0012 * sin(y * 400.0);
					c = mix(c, c * vec3(1.30, 0.86, 0.80) + 0.02, 0.8 * (1.0 - smoothstep(0.0008, 0.0024 + px, abs(at))) * step(abs(v_obj.x * side - 0.044), 0.016)); }
				if (fract(v_seed * 307.0) < 0.14) c *= 1.0 - 0.30 * smoothstep(0.66, 0.76, blot(vec3(v_obj.xy * 330.0, v_seed * 90.0))) * exp(-sq((y + 0.005) / 0.022));          // ластовиння
			}
		}
	}
	bool skin = v_col.a < 0.3 && v_metal < 0.5 && v_col.r > 0.6 && v_col.r > v_col.b * 1.25 && pat == 0;
	float n = mix(tx.a, wide.a, 0.5), low = 1.0 - smoothstep(0.0, 0.85, high);
	bump = 0.0;
	if (skin && (v_part < 0.5 || v_part > 1.5)) c *= mix(vec3(0.66, 0.55, 0.46), vec3(1.04, 0.98, 0.95), fract(v_seed * 73.0)) * 0.86;          // руки того ж кольору, що й обличчя
	if (v_metal > 0.5) bump = tx.g * 0.0009 + wide.g * 0.0022;
	else if (pat == 9 || (v_part > 9.5 && v_part < 11.5)) { bump = tx.b * 0.0022; c *= 0.62 + 0.62 * tx.b; }
	else if (pat == 6 || pat == 7) { float st = sin(atan(v_obj.x, v_obj.z + 0.02) * 46.0 + tx.r * 9.0); bump = st * 0.0003; c *= 0.82 + 0.24 * st; }
	else if (skin) { bump = tx.b * 0.00010; c *= vec3(0.80, 0.74, 0.70) * (0.95 + 0.10 * tx.a); }
	else if (pat == 4) { bump = wide.r * 0.0020; c *= 0.90 + 0.20 * wide.a; }
	else { bump = tx.r * 0.0012 + wide.r * 0.0060; c *= mix(0.62, 1.06, tx.r) * mix(0.90, 1.08, wide.r); }
	// виношене вигоріло плямами, знизу пил і бруд: у кожного по-своєму
	if (!skin && v_metal < 0.5) { c = mix(c, vec3(dot(c, vec3(0.34))) * vec3(1.10, 1.0, 0.86), 0.34 * smoothstep(0.35, 0.8, n) * fract(v_seed * 97.0)); c = mix(c, vec3(0.110, 0.088, 0.058), clamp(low * (0.10 + 0.95 * smoothstep(0.40, 0.75, wide.a)), 0.0, 1.0) * 0.55); }
	c *= mix(0.74, 1.0, smoothstep(0.0, 0.75, high));
	rough = skin ? 0.58 : clamp(v_rough + (n - 0.5) * 0.25 * v_metal, 0.12, 1.0);
	metal = v_metal * 0.38;
	if (v_metal > 0.5) { c = mix(c, vec3(dot(c, vec3(0.333))) * vec3(1.03, 1.02, 1.00), 0.8);
		// сталь відбиває небо; третина лат ворононі, решта потьмяніла в поході, хто як чистив. У складках і знизу — іржа
		float k = fract(v_seed * 47.0), dull = fract(v_seed * 89.0); bool black = k < 0.30;
		c *= black ? 0.34 : mix(0.95, 1.35, dull);
		c *= 0.80 + 0.34 * tx.g; float rust = smoothstep(0.52, 0.80, wide.a * 0.6 + tx.a * 0.4 + 0.22 * low) * (0.10 + 0.42 * (1.0 - dull));
		c = mix(c, vec3(0.120, 0.060, 0.028) * (0.6 + 0.8 * tx.a), rust);
		metal = mix(black ? 0.70 : 0.88, 0.15, rust); rough = clamp((black ? 0.36 : mix(0.44, 0.27, dull)) + 0.30 * (tx.a - 0.4) + 0.35 * rust, 0.20, 0.85);
		// шарф пов'язано й поверх лат
		if (v_part < 0.5 && pat < 4 && v_obj.y > 0.92 && v_obj.y < 1.48) { c = mix(c, v_side * mix(0.50, 0.92, tx.r), sash); metal *= 1.0 - sash; rough = mix(rough, 0.9, sash); bump = mix(bump, tx.r * 0.005, sash); } }
	c *= v_metal > 0.5 ? 0.40 : (skin ? 0.78 : 0.56);          // сонце тепер світить у лице, а не знизу: фарба темніша
	// сліди бою: хто рубався — у крові, хто стріляв — у сажі, хто ходив розкислим полем — у багні
	if (mire > 0.01 && high < 1.0) c = mix(c, vec3(0.060, 0.043, 0.026), mire * 0.85 * (1.0 - smoothstep(0.12, 0.42 + 0.45 * fract(v_seed * 67.0), high + 0.16 * (blot(v_obj * 11.0) - 0.5))));
	if (soot > 0.01 && pat < 4 && v_metal < 0.5 && v_col.r > v_col.b * 1.25 && v_col.r > 0.6 && v_col.a < 0.3) c *= 1.0 - 0.72 * soot * smoothstep(0.18, 0.50, blot(v_obj * 26.0 + v_seed * 31.0));
	float hurt = clamp((gore - fract(v_seed * 83.0)) * 3.0, 0.0, 1.0);
	if (hurt > 0.0 && pat != 8) {
		float bl = smoothstep(0.62 - 0.15 * hurt, 0.67 - 0.13 * hurt, blot(v_obj * vec3(8.0, 6.0, 8.0) + v_seed * 47.0) * 0.72 + blot(v_obj * 27.0) * 0.28);
		bl *= mix(0.15, 1.0, smoothstep(0.35, 0.95, high));          // чоботи — в багні, а не в крові
		c = mix(c, vec3(0.088, 0.007, 0.005), bl * 0.88); metal *= 1.0 - 0.7 * bl; rough = mix(rough, 0.45, bl);
	}
	return c;
}

// Сталь видно за тим, що в ній відбивається: унизу темна земля, на обрії ясна смуга, вгорі небо. Без цього лати були мов гіпс.
// r — відбитий промінь у світі.
vec3 mirror(vec3 c, float metal, vec3 r) {
	float sky = smoothstep(-0.16, 0.06, r.y);
	vec3 see = mix(vec3(0.20, 0.19, 0.13), mix(vec3(1.45, 1.42, 1.34), vec3(0.62, 0.70, 0.82), smoothstep(0.02, 0.75, r.y)), sky);
	return c * mix(vec3(1.0), see, smoothstep(0.30, 0.70, metal));
}
