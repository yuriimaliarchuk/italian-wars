#pragma once
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_vector2_array.hpp>
#include <godot_cpp/variant/array.hpp>
#include <vector>
#include <cstdint>

// Бійці й кулі. Дані частин лишаються в block.gd; тут — лише важкі цикли.
// Усе в одному потоці: так швидше, ніж GDScript у восьми, і нема чому змагатись за пам'ять.
class BattleNative : public godot::RefCounted {
	GDCLASS(BattleNative, godot::RefCounted)
	static constexpr float HALF = 300.f;
	struct Man { float x, y; int blk, idx; uint8_t side, cav; };
	struct Shot { float x, y, z, vx, vy, vz, r, power, age; int by, blk, kind, uid; uint8_t side, dead, bounced; };
	uint64_t rs = 0x9E3779B97F4A7C15ull;
	inline uint32_t ru() { rs ^= rs << 13; rs ^= rs >> 7; rs ^= rs << 17; return uint32_t(rs >> 32); }
	inline float rf() { return (ru() >> 8) * (1.f / 16777216.f); }
	inline float rr(float a, float b) { return a + (b - a) * rf(); }
	struct Mid; Mid *mid = nullptr;
	std::vector<Shot> shots;
	std::vector<float> hts; int hn = 0; float hsize = 0; float hrel = 0;
	struct Rock { float x, y, r; }; std::vector<Rock> rocks;
	struct Seg { float ax, ay, bx, by; }; std::vector<Seg> segs;      // мури
	struct Gate { float x, y, tx, ty, w; }; std::vector<Gate> gates;      // проломи й брами: середина, напрям уздовж муру, пів ширини
	struct Tree { float x, y, r, h; }; std::vector<Tree> trees; std::vector<int> thead, tnext;
	std::vector<Man> men; std::vector<int> mhead, mnext;
	float ground(float x, float y) const;
	void fly(float dt, godot::PackedFloat32Array &out);
protected:
	static void _bind_methods();
public:
	BattleNative();
	~BattleNative();
	void seed(int64_t s) { rs = uint64_t(s) * 0x9E3779B97F4A7C15ull | 1; }
	godot::Array bands(const godot::PackedFloat32Array &buf, int n, const godot::Vector3 &eye, const godot::PackedFloat32Array &lim) const;
	godot::PackedInt32Array assign(const godot::PackedVector2Array &men, const godot::PackedVector2Array &slots) const;
	int nearest(const godot::PackedVector2Array &pos, const godot::PackedByteArray &pk, int n, const godot::Vector2 &p, float r) const;
	void set_heights(const godot::PackedFloat32Array &h, int n, float size);
	void set_trees(const godot::PackedFloat32Array &t);       // x, y, радіус, висота
	void set_rocks(const godot::PackedFloat32Array &t);       // x, y, радіус: хати
	void set_walls(const godot::PackedFloat32Array &w, const godot::PackedFloat32Array &g);      // відрізки по 4 числа; проходи по 5
	void step(const godot::Array &blocks, const godot::Array &near_blocks, int tick, int uids, const godot::PackedByteArray &bodies);
	void think(const godot::Array &blocks, const godot::Array &near_blocks, int tick, int uids, const godot::PackedByteArray &bodies);      // лише читає частини
	void settle();                                            // кладе пораховане назад
	void fire(const godot::PackedFloat32Array &s);            // по 12 чисел на снаряд
	godot::PackedFloat32Array fly_all(const godot::Array &blocks, float dt);  // влучання, по 9 чисел
	godot::PackedFloat32Array shots_buffer() const;           // для малювання: де й куди летить
	godot::PackedByteArray pack(const godot::Array &blocks);   // кадр повтору
	void unpack(const godot::Array &blocks, const godot::PackedInt32Array &counts, const godot::PackedByteArray &data, bool half);
	int shots_alive() const { return int(shots.size()); }
};
