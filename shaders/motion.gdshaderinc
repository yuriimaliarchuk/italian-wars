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
float m_guard(mat4 m, float a) { return mix(m[2].z, m[2].x, a); }
