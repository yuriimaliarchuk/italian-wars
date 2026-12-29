// Рух бійця між тиками симуляції. У вільних клітинках матриці екземпляра їдуть: де був два тики тому, кут, крок, стійка (block.emit).
// Місце — квадратичний сплайн крізь три точки: швидкість не має зламів, хоч симуляція рахує рідко.
vec2 m_pos(mat4 m, float a) {
	vec2 p0 = vec2(m[1].x, m[1].z), p1 = vec2(m[0].x, m[0].z), p2 = vec2(m[3].x, m[3].z);
	return p0 * 0.5 * (1.0 - a) * (1.0 - a) + p1 * (0.5 + a - a * a) + p2 * 0.5 * a * a;
}
vec2 m_vel(mat4 m, float a) {          // метрів за тик
	vec2 p0 = vec2(m[1].x, m[1].z), p1 = vec2(m[0].x, m[0].z), p2 = vec2(m[3].x, m[3].z);
	return mix(p1 - p0, p2 - p1, a);
}
float m_ang(mat4 m, float now_ang, float a) { return mix(m[0].y, now_ang, a); }
// У кроці три числа: приріст фази + 8·(хода зараз + 64·хода тик тому); хода — наскільки боєць уже йде, 0…1 у тридцять других.
float m_step(mat4 m) { return m[3].y - 8.0 * floor(m[3].y / 8.0 + 0.5); }
float m_go(mat4 m, float a) { float k = floor(m[3].y / 8.0 + 0.5), k0 = floor(k / 64.0); return mix(k0, k - 64.0 * k0, a) / 32.0; }
float m_gait(mat4 m, float a) { return m[2].y - m_step(m) * (1.0 - a); }
// У стійці три числа: 2·(вперед у сотих + 256·(у поворот у сотих)) + стійка 0…1. Нахили рахує модуль: вперед + розганяється, − гальмує.
float un_guard(float v) { return v - 2.0 * floor(v * 0.5); }
float m_guard(mat4 m, float a) { return mix(un_guard(m[2].z), un_guard(m[2].x), a); }
float un_roll(float v) { return floor((floor(v * 0.5) + 128.0) / 256.0); }
float un_lean(float v) { return floor(v * 0.5) - 256.0 * un_roll(v); }
float m_lean(mat4 m, float a) { return mix(un_lean(m[2].z), un_lean(m[2].x), a) * 0.01; }
float m_roll(mat4 m, float a) { return mix(un_roll(m[2].z), un_roll(m[2].x), a) * 0.01; }
