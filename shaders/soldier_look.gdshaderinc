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
uniform float gore = 0.0;          // яку частку загону вже забризкало кров'ю
uniform float soot = 0.0;          // скільки пороху вже спалили: чорні руки й щоки стрільців
uniform float mire = 0.0;          // наскільки розкисла земля: багно до колін і вище
float h31(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }
float blot(vec3 p) {
	vec3 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h31(i), h31(i + vec3(1, 0, 0)), f.x), mix(h31(i + vec3(0, 1, 0)), h31(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(h31(i + vec3(0, 0, 1)), h31(i + vec3(1, 0, 1)), f.x), mix(h31(i + vec3(0, 1, 1)), h31(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
vec3 own_cloth(float s) {
	float k = fract(s * 19.0);
	return k < 0.28 ? vec3(0.105, 0.068, 0.040) : (k < 0.50 ? vec3(0.170, 0.132, 0.082) : (k < 0.68 ? vec3(0.050, 0.050, 0.055) : (k < 0.84 ? vec3(0.090, 0.092, 0.060) : vec3(0.200, 0.185, 0.150))));
}
float own_share(float s) { return fract(s * 7.7) < 0.46 ? 0.10 : 0.86; }
// рослинна фарба: темніша й не така чиста, як на прапорі
vec3 muted(vec3 t) { return mix(vec3(dot(t, vec3(0.30, 0.55, 0.15))), t, 0.70) * 0.84; }
vec3 look(out float rough, out float metal) {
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
		float k = fract(v_seed * 61.0);
		c = k < 0.5 ? vec3(0.045, 0.024, 0.012) : (k < 0.75 ? vec3(0.13, 0.065, 0.025) : (k < 0.9 ? vec3(0.012, 0.010, 0.009) : vec3(0.22, 0.20, 0.17)));
	}
	else if (pat < 4 && v_metal < 0.5 && high < 0.62) {
		// панчохи: небілена вовна, у кожного своя, внизу багно
		float lum = dot(c, vec3(0.333)); vec3 hose = fract(v_seed * 13.0) < 0.4 ? vec3(0.20, 0.175, 0.135) : (fract(v_seed * 13.0) < 0.7 ? vec3(0.095, 0.075, 0.052) : own * 0.9);
		c = mix(c, hose, smoothstep(0.22, 0.45, lum)); c = mix(c, vec3(0.080, 0.062, 0.040), 0.55 * (1.0 - smoothstep(0.05, 0.42, v_obj.y)));
	}
	if (v_part > 0.5 && v_part < 1.5 && pat == 0 && v_metal < 0.5 && v_col.a < 0.3) {
		// обличчя: засмага в кожного своя, очниці, очі, брови, ніс у світлі, рум'янець і рот. Лише там, де справді шкіра, а не капелюх.
		vec3 q = (v_obj - vec3(0.0, 1.655, 0.012)) / vec3(0.083, 0.115, 0.098);
		if (length(q) < 1.10 && v_col.r > 0.6 && v_col.r > v_col.b * 1.25) {
			c *= mix(vec3(0.66, 0.55, 0.46), vec3(1.04, 0.98, 0.95), fract(v_seed * 73.0));
			if (q.z > 0.0) {
				float x = abs(v_obj.x), y = v_obj.y - 1.655;
				c *= 1.0 - 0.45 * exp(-(pow((x - 0.034) / 0.021, 2.0) + pow((y - 0.022) / 0.017, 2.0)));          // очниця
				c = mix(c, vec3(0.42, 0.38, 0.34), step(pow((x - 0.034) / 0.0125, 2.0) + pow((y - 0.020) / 0.0058, 2.0), 1.0));
				c = mix(c, vec3(0.020, 0.014, 0.010), step(length(vec2(x - 0.034, y - 0.020)), 0.0060));
				c = mix(c, vec3(0.040, 0.024, 0.014), 0.8 * step(abs(y - 0.040 - (x - 0.034) * (0.5 * fract(v_seed * 41.0) - 0.35)), 0.0050) * step(abs(x - 0.035), 0.018));          // брова
				c *= 1.0 + 0.16 * exp(-pow(x / 0.009, 2.0)) * smoothstep(0.03, 0.0, y) * step(-0.030, y);          // спинка носа
				c *= 1.0 - 0.35 * exp(-(pow(x / 0.017, 2.0) + pow((y + 0.032) / 0.005, 2.0)));          // тінь під носом
				c = mix(c, c * vec3(1.18, 0.78, 0.72), 0.55 * exp(-(pow((x - 0.045) / 0.020, 2.0) + pow((y + 0.018) / 0.018, 2.0))));          // щока
				c = mix(c, vec3(0.17, 0.050, 0.038), 0.75 * step(abs(y + 0.049 + 0.25 * x), 0.0045) * step(x, 0.023));          // рот
			}
		}
	}
	float n = h31(floor(v_obj * 170.0)) * 0.5 + h31(floor(v_obj * 60.0)) * 0.5;
	c *= 0.86 + 0.28 * n;
	c *= mix(0.72, 1.0, smoothstep(0.0, 0.75, high));       // пил і бруд знизу
	rough = clamp(v_rough + (n - 0.5) * 0.25 * v_metal, 0.12, 1.0);
	metal = v_metal * 0.38;          // повний метал без неба над собою чорніє
	if (v_metal > 0.5) { c = mix(c, vec3(dot(c, vec3(0.333))) * vec3(1.03, 1.02, 1.00), 0.8);
		// сталь темна, з полиском; третина лат ворононі, решта потьмяніла в поході, хто як чистив
		float k = fract(v_seed * 47.0); c *= k < 0.34 ? 0.20 : mix(0.42, 0.66, fract(v_seed * 89.0)); c = mix(c, vec3(0.105, 0.060, 0.032), 0.28 * smoothstep(0.62, 0.95, n));
		metal = 0.62; rough = clamp(rough, 0.30, 0.52);
		// шарф пов'язано й поверх лат
		if (v_part < 0.5 && pat < 4 && v_obj.y > 0.92 && v_obj.y < 1.48) { c = mix(c, v_side * (0.55 + 0.35 * n), sash); metal *= 1.0 - sash; rough = mix(rough, 0.9, sash); } }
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
