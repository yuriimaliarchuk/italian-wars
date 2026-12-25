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
float m_gait(mat4 m, float a) { return m[2].y - m[3].y * (1.0 - a); }
// У стійці два числа: 2·(нахил у сотих) + стійка 0…1. Нахил рахує модуль: + розганяється, − гальмує.
float un_guard(float v) { return v - 2.0 * floor(v * 0.5); }
float m_guard(mat4 m, float a) { return mix(un_guard(m[2].z), un_guard(m[2].x), a); }
float m_lean(mat4 m, float a) { return mix(floor(m[2].z * 0.5), floor(m[2].x * 0.5), a) * 0.01; }
