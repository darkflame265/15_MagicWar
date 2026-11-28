#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/godot.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/packed_vector2_array.hpp>
#include <godot_cpp/variant/packed_vector4_array.hpp>

#include <algorithm>
#include <array>
#include <cmath>
#include <limits>
#include <vector>

using namespace godot;

namespace {
constexpr int capacity = 24000;
constexpr int stride = 12;
constexpr float bullet_radius = 3.5f;
constexpr float body_radius = 14.0f;
constexpr float infinity = std::numeric_limits<float>::infinity();
constexpr int columns = 60;
constexpr int rows = 40;
constexpr float cell_size = 64.0f;

struct Bullet {
	Vector2 position;
	Vector2 previous;
	Vector2 velocity;
	float life;
	float damage;
	int team;
	uint64_t serial;
	float troop_multiplier;
	float boss_multiplier;
	int kind;
	int target = -1;
	float hit_fraction = 0.0f;
	bool blocked = false;
};

struct WallSegment {
	Vector2 start;
	Vector2 end;
	Vector2 axis;
	Vector2 normal;
	float length;
};

struct Wall {
	Vector2 low;
	Vector2 high;
	int first;
	int end;
	float hp;
	float marked_absorbed;
	int team;
};

struct Contact {
	float time;
	int bullet;
	int wall;
	int segment;
};

struct Impact {
	Vector2 point;
	Vector2 axis;
	int kind;
	int target;
};

int cell_x(float x) {
	return std::clamp(static_cast<int>(std::floor(x / cell_size)) + 4, 0, columns - 1);
}

int cell_y(float y) {
	return std::clamp(static_cast<int>(std::floor(y / cell_size)) + 4, 0, rows - 1);
}

float circle_contact(Vector2 from, Vector2 travel, Vector2 center, float radius) {
	const Vector2 offset = from - center;
	const float c = offset.length_squared() - radius * radius;
	if (c <= 0) {
		return 0;
	}
	const float a = travel.length_squared();
	const float b = offset.dot(travel);
	if (a == 0 || b >= 0) {
		return infinity;
	}
	const float discriminant = b * b - a * c;
	if (discriminant < 0) {
		return infinity;
	}
	const float t = (-b - std::sqrt(discriminant)) / a;
	return t <= 1 ? t : infinity;
}

float wall_contact(Vector2 from, Vector2 travel, const WallSegment &wall, float radius) {
	const Vector2 to = from + travel;
	if (std::max(from.x, to.x) < std::min(wall.start.x, wall.end.x) - radius ||
			std::min(from.x, to.x) > std::max(wall.start.x, wall.end.x) + radius ||
			std::max(from.y, to.y) < std::min(wall.start.y, wall.end.y) - radius ||
			std::min(from.y, to.y) > std::max(wall.start.y, wall.end.y) + radius) {
		return infinity;
	}
	const Vector2 local = from - wall.start;
	const float x = local.dot(wall.axis);
	const float y = local.dot(wall.normal);
	const float separation = x - std::clamp(x, 0.0f, wall.length);
	if (separation * separation + y * y <= radius * radius) {
		return 0;
	}
	float t = std::min(circle_contact(from, travel, wall.start, radius), circle_contact(from, travel, wall.end, radius));
	const float dy = travel.dot(wall.normal);
	if (dy != 0.0f) {
		const float side = dy < 0.0f ? radius : -radius;
		const float edge = (side - y) / dy;
		const float hit_x = x + travel.dot(wall.axis) * edge;
		if (edge >= 0.0f && edge <= 1.0f && hit_x >= 0.0f && hit_x <= wall.length) {
			t = std::min(t, edge);
		}
	}
	return t;
}
}

class BulletSimulation : public RefCounted {
	GDCLASS(BulletSimulation, RefCounted)

	std::vector<Bullet> bullets;
	std::vector<Wall> walls;
	std::vector<WallSegment> segments;
	std::vector<Contact> contacts;
	std::array<Impact, 64> impacts;
	size_t impact_count = 0;

	void record_impact(Vector2 point, Vector2 axis, int kind, int target) {
		if (impact_count < impacts.size()) {
			impacts[impact_count++] = {point, axis, kind, target};
		} else if ((kind >= 2 && kind <= 4) || kind == 7) {
			for (auto &impact : impacts) {
				if (impact.kind < kind || impact.kind == 5) {
					impact = {point, axis, kind, target};
					break;
				}
			}
		}
	}
	std::array<std::vector<int>, columns * rows * 2> grid;
	uint64_t next_serial = 0;
	uint64_t stress_sequence = 0;

protected:
	static void _bind_methods() {
		ClassDB::bind_static_method("BulletSimulation", D_METHOD("screen_contact", "from", "to", "a", "b", "radius"), &BulletSimulation::screen_contact);
		ClassDB::bind_static_method("BulletSimulation", D_METHOD("shield_contact", "from", "to", "center", "facing"), &BulletSimulation::shield_contact);
		ClassDB::bind_method(D_METHOD("clear"), &BulletSimulation::clear);
		ClassDB::bind_method(D_METHOD("get_count"), &BulletSimulation::get_count);
		ClassDB::bind_method(D_METHOD("spawn", "position", "velocity", "team", "damage", "life", "troop_multiplier", "boss_multiplier", "kind"), &BulletSimulation::spawn);
		ClassDB::bind_method(D_METHOD("advance", "delta", "bodies", "endpoints", "wall_data", "wall_half_width", "bounds", "units", "boss_body", "collect_impacts"), &BulletSimulation::advance);
		ClassDB::bind_method(D_METHOD("get_impacts"), &BulletSimulation::get_impacts);
		ClassDB::bind_method(D_METHOD("incoming_direction", "center", "team"), &BulletSimulation::incoming_direction);
		ClassDB::bind_method(D_METHOD("replenish_stress", "visible"), &BulletSimulation::replenish_stress);
		ClassDB::bind_method(D_METHOD("render_buffers", "instance_capacity"), &BulletSimulation::render_buffers);
	}

public:
	BulletSimulation() {
		bullets.reserve(capacity);
		walls.reserve(4);
		segments.reserve(32);
		contacts.reserve(capacity);
	}

	void clear() {
		bullets.clear();
		impact_count = 0;
		next_serial = 0;
		stress_sequence = 0;
	}

	int get_count() const {
		return static_cast<int>(bullets.size());
	}

	void spawn(Vector2 position, Vector2 velocity, int team, float damage, float life, float troop_multiplier = 1.0f, float boss_multiplier = 1.0f, int kind = 0) {
		if (bullets.size() < capacity) {
			bullets.push_back({position, position, velocity, life, damage, team, next_serial++, troop_multiplier, boss_multiplier, kind});
		}
	}

	static float screen_contact(Vector2 from, Vector2 to, Vector2 a, Vector2 b, float radius) {
		const float length = a.distance_to(b);
		if (length <= 0.0001f) return circle_contact(from, to - from, a, radius);
		const Vector2 axis = (b - a) / length;
		return wall_contact(from, to - from, {a, b, axis, axis.orthogonal(), length}, radius);
	}

	static float shield_contact(Vector2 from, Vector2 to, Vector2 center, Vector2 facing) {
		if ((from - to).normalized().dot(facing) <= 0.58f) return infinity;
		const Vector2 front = center + facing * 13.0f;
		const Vector2 side = facing.orthogonal() * 17.0f;
		return screen_contact(from, to, front - side, front + side, 2.0f + bullet_radius);
	}

	PackedFloat32Array advance(float delta, const PackedVector2Array &bodies, const PackedVector4Array &endpoints,
			const PackedVector4Array &wall_data, float wall_half_width, Rect2 bounds, const PackedVector4Array &units, int boss_body, bool collect_impacts) {
		walls.clear();
		segments.clear();
		contacts.clear();
		impact_count = 0;
		for (int i = 0; i < endpoints.size(); ++i) {
			const Vector4 edge = endpoints[i];
			const Vector2 start(edge.x, edge.y);
			const Vector2 end(edge.z, edge.w);
			const float length = start.distance_to(end);
			const Vector2 axis = (end - start) / length;
			segments.push_back({start, end, axis, axis.orthogonal(), length});
		}
		for (int i = 0; i < wall_data.size(); ++i) {
			const Vector4 data = wall_data[i];
			const int first = static_cast<int>(data.z);
			const int end = static_cast<int>(data.w);
			Vector2 low = segments[first].start;
			Vector2 high = low;
			for (int j = first; j < end; ++j) {
				low = low.min(segments[j].end);
				high = high.max(segments[j].end);
			}
			walls.push_back({low, high, first, end, data.y, 0.0f, static_cast<int>(data.x)});
		}
		const auto *body_positions = bodies.ptr();
		const bool mixed_teams = !units.is_empty();
		const auto *unit_data = units.ptr();
		if (bodies.size() > 2 || mixed_teams) {
			for (auto &cell : grid) {
				cell.clear();
			}
			for (int i = mixed_teams ? 0 : 1; i < bodies.size(); ++i) {
				const Vector2 position = body_positions[i];
				const int team = mixed_teams ? static_cast<int>(unit_data[i].x) : 1;
				grid[team * columns * rows + cell_y(position.y) * columns + cell_x(position.x)].push_back(i);
			}
		}
		for (int i = 0; i < get_count(); ++i) {
			Bullet &bullet = bullets[i];
			bullet.previous = bullet.position;
			const float duration = std::min(delta, bullet.life);
			const Vector2 travel = bullet.velocity * duration;
			bullet.position += travel;
			bullet.life -= delta;
			bullet.target = -1;
			bullet.blocked = false;
			constexpr float reach = 32.0f;
			const Vector2 low = bullet.previous.min(bullet.position) - Vector2(reach, reach);
			const Vector2 high = bullet.previous.max(bullet.position) + Vector2(reach, reach);
			float body_time = infinity;
			const auto try_body = [&](int target) {
				const Vector2 center = body_positions[target];
				if (center.x < low.x || center.x > high.x || center.y < low.y || center.y > high.y) {
					return;
				}
				float hit = circle_contact(bullet.previous, travel, center, body_radius + bullet_radius);
				if (mixed_teams && unit_data[target].w > 0) {
					const Vector2 facing(unit_data[target].y, unit_data[target].z);
					hit = std::min(hit, shield_contact(bullet.previous, bullet.position, center, facing));
				}

				if (hit < body_time) {
					body_time = hit;
					bullet.target = target;
					bullet.hit_fraction = hit;
				}
			};
			if (!mixed_teams && (bullet.team == 1 || bodies.size() == 2)) {
				try_body(1 - bullet.team);
			} else {
				const int x_min = cell_x(low.x);
				const int x_max = cell_x(high.x);
				const int y_max = cell_y(high.y);
				const int team_offset = (1 - bullet.team) * columns * rows;
				for (int y = cell_y(low.y); y <= y_max; ++y) {
					for (int x = x_min; x <= x_max; ++x) {
						for (const int candidate : grid[team_offset + y * columns + x]) {
							try_body(candidate);
						}
					}
				}
			}
			for (int wall_index = 0; wall_index < static_cast<int>(walls.size()); ++wall_index) {
				const Wall &wall = walls[wall_index];
				if (wall.team == bullet.team) {
					continue;
				}
				const float width = wall_half_width + bullet_radius;
				const Vector2 from = bullet.previous;
				const Vector2 to = bullet.position;
				if (std::max(from.x, to.x) < wall.low.x - width || std::min(from.x, to.x) > wall.high.x + width ||
						std::max(from.y, to.y) < wall.low.y - width || std::min(from.y, to.y) > wall.high.y + width) {
					continue;
				}
				float hit = infinity;
				int segment = wall.first;
				for (int j = wall.first; j < wall.end; ++j) {
					const float candidate = wall_contact(bullet.previous, travel, segments[j], width);
					if (candidate < hit) {
						hit = candidate;
						segment = j;
					}
				}
				if (hit < infinity && hit <= body_time + 1e-6f) {
					contacts.push_back({hit * duration, i, wall_index, segment});
				}
			}
		}
		std::sort(contacts.begin(), contacts.end(), [&](const Contact &a, const Contact &b) {
			if (a.time != b.time) {
				return a.time < b.time;
			}
			if (a.bullet != b.bullet) {
				return bullets[a.bullet].serial < bullets[b.bullet].serial;
			}
			return a.wall < b.wall;
		});
		float friendly_absorbed = 0;
		for (const Contact &contact : contacts) {
			Bullet &bullet = bullets[contact.bullet];
			Wall &wall = walls[contact.wall];
			if (!bullet.blocked && wall.hp > 0) {
				bullet.blocked = true;
				if (collect_impacts) {
					const auto &segment = segments[contact.segment];
					const Vector2 contact_center = bullet.previous + bullet.velocity * contact.time;
					const float offset = std::clamp((contact_center - segment.start).dot(segment.axis), 0.0f, segment.length);
					record_impact(segment.start + segment.axis * offset, segment.axis, bullet.kind == 4 ? 7 : (bullet.kind == 1 ? 3 : 1), -1);
				}
				if (wall.team == 0) {
					friendly_absorbed += std::min(wall.hp, bullet.damage);
					if (bullet.kind == 1) {
						wall.marked_absorbed += bullet.damage;
					}
				}
				wall.hp -= bullet.damage;
			}
		}
		PackedFloat32Array result;
		const int hit_count = mixed_teams ? static_cast<int>(bodies.size()) : 2;
		result.resize(hit_count + walls.size() * 2 + 1);
		float *values = result.ptrw();
		std::fill_n(values, hit_count, 0.0f);
		values[hit_count + walls.size() * 2] = friendly_absorbed;
		for (size_t i = 0; i < walls.size(); ++i) {
			values[hit_count + i] = walls[i].hp;
			values[hit_count + walls.size() + i] = walls[i].marked_absorbed;
		}
		size_t slot = 0;
		while (slot < bullets.size()) {
			const Bullet &bullet = bullets[slot];
			if (!bullet.blocked && bullet.target >= 0 && bullet.target < hit_count) {
				float damage = bullet.damage;
				bool shielded = false;
				const bool hits_troop = mixed_teams && bullet.target > 0 && bullet.target != boss_body;
				if (hits_troop) {
					damage *= bullet.troop_multiplier;
				} else if (bullet.target == boss_body) {
					damage *= bullet.boss_multiplier;
				}
				if (mixed_teams) {
					const Vector4 unit = unit_data[bullet.target];
					const Vector2 facing(unit.y, unit.z);
					if (unit.w > 0 && -bullet.velocity.normalized().dot(facing) > 0.58f) {
						shielded = true;
						damage *= 1.0f - unit.w * (bullet.troop_multiplier >= 3.0f ? 0.28f : 1.0f);
					}
				}
				values[bullet.target] += damage;
				if (collect_impacts) {
					const Vector2 center = body_positions[bullet.target];
					const Vector2 projectile = bullet.previous.lerp(bullet.position, bullet.hit_fraction);
					const Vector2 point = shielded ? projectile : center + (projectile - center).normalized() * body_radius;
					const int kind = bullet.kind == 4 ? 7 : bullet.target == 0 ? 4 : (shielded ? 5 : (bullet.kind == 2 ? 2 : 0));
					record_impact(point, bullet.velocity.normalized(), kind, bullet.target);
				}
			}
			const Vector2 point = bullet.position;
			if (bullet.blocked || bullet.target >= 0 || bullet.life <= 0.0f ||
					!bounds.has_point(point)) {
				bullets[slot] = bullets.back();
				bullets.pop_back();
			} else {
				++slot;
			}
		}
		return result;
	}

	PackedFloat32Array get_impacts() const {
		PackedFloat32Array result;
		result.resize(impact_count * 6);
		float *data = result.ptrw();
		for (size_t i = 0; i < impact_count; ++i) {
			const auto &impact = impacts[i];
			data[0] = impact.point.x;
			data[1] = impact.point.y;
			data[2] = impact.axis.x;
			data[3] = impact.axis.y;
			data[4] = static_cast<float>(impact.kind);
			data[5] = static_cast<float>(impact.target);
			data += 6;
		}
		return result;
	}

	Vector2 incoming_direction(Vector2 center, int team) const {
		Vector2 threat;
		for (const Bullet &bullet : bullets) {
			if (bullet.team == team || bullet.position.distance_squared_to(center) > 600.0f * 600.0f) {
				continue;
			}
			const Vector2 offset = bullet.position - center;
			const Vector2 travel = bullet.velocity * std::min(0.6f, bullet.life);
			const float time = circle_contact(bullet.position, travel, center, 25.0f);
			if (offset.length_squared() > 100.0f * 100.0f && time < infinity) {
				threat += offset.normalized();
			}
		}
		return threat;
	}

	void replenish_stress(Rect2 visible) {
		while (bullets.size() < 20000) {
			const uint64_t i = stress_sequence++;
			const Vector2 point = visible.position + Vector2((i * 397) % static_cast<int>(visible.size.x), (i * 683) % static_cast<int>(visible.size.y));
			const float angle = static_cast<float>(i % 360) * 0.01745329252f;
			const Vector2 direction(std::cos(angle), std::sin(angle));
			spawn(point, direction * (180 + i % 280), i % 2, 3, 1.0f + (i % 200) * 0.01f);
		}
	}

	Array render_buffers(int instance_capacity) const {
		PackedFloat32Array current;
		PackedFloat32Array previous;
		current.resize(instance_capacity * stride);
		previous.resize(instance_capacity * stride);
		float *out = current.ptrw();
		float *old = previous.ptrw();
		for (int i = 0; i < instance_capacity; ++i) {
			const bool visible = i < get_count();
			const bool friendly = !visible || bullets[i].team == 0;
			const Vector2 point = visible ? bullets[i].position : Vector2();
			const Vector2 before = visible ? bullets[i].previous : Vector2();
			const int kind = visible ? bullets[i].kind : 0;
			const float red = friendly && kind != 2 ? 0.28f : 1.0f;
			const float blue = friendly ? 1.0f : 0.40f;
			const float size = kind == 2 ? 1.7f : (kind == 1 ? 1.3f : 1.0f);
			const Vector2 axis = (kind == 3 || kind == 4) ? bullets[i].velocity.normalized() : Vector2(1, 0);
			const float length = (kind == 3 || kind == 4) ? 1.8f : size;
			const float width = (kind == 3 || kind == 4) ? 0.38f : size;
			const float values[stride] = {axis.x * length, -axis.y * width, 0, point.x, axis.y * length, axis.x * width, 0, point.y, kind == 4 ? 1.0f : red, kind == 1 ? 0.50f : 0.85f, kind == 4 ? 0.18f : blue, 1};
			std::copy_n(values, stride, out);
			std::copy_n(values, stride, old);
			old[3] = before.x;
			old[7] = before.y;
			out += stride;
			old += stride;
		}
		Array buffers;
		buffers.push_back(current);
		buffers.push_back(previous);
		return buffers;
	}
};

void initialize_magicwar(ModuleInitializationLevel level) {
	if (level == MODULE_INITIALIZATION_LEVEL_SCENE) {
		GDREGISTER_CLASS(BulletSimulation);
	}
}

void uninitialize_magicwar(ModuleInitializationLevel) {}

extern "C" GDExtensionBool GDE_EXPORT magicwar_init(GDExtensionInterfaceGetProcAddress address,
		GDExtensionClassLibraryPtr library, GDExtensionInitialization *initialization) {
	GDExtensionBinding::InitObject init(address, library, initialization);
	init.register_initializer(initialize_magicwar);
	init.register_terminator(uninitialize_magicwar);
	init.set_minimum_library_initialization_level(MODULE_INITIALIZATION_LEVEL_SCENE);
	return init.init();
}
