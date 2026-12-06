#include "legion_movement.hpp"
#include "legion_sprite_buffer.hpp"

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/godot.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/packed_int64_array.hpp>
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
constexpr float default_body_radius = 14.0f;
constexpr float infinity = std::numeric_limits<float>::infinity();
constexpr int columns = 60;
constexpr int rows = 40;
constexpr float cell_size = 64.0f;
constexpr int player_shield_impact = 10;
constexpr int boss_shield_impact = 11;
constexpr float guided_turn_speed = 8.73f;
constexpr int arcane_bolt = 5;
constexpr int arcane_chain_source = 6;
constexpr int arcane_chain_bolt = 7;
constexpr int arcane_shell = 11;
constexpr int arcane_shell_relay = 19;
constexpr int arcane_shell_end = 23;
constexpr int boss_rain = 24;
constexpr int boss_orb = 25;
constexpr int boss_crystal = 26;
constexpr int boss_blade = 27;
constexpr int boss_sanctuary = 28;
constexpr int boss_ring = 29;
constexpr int boss_wall = 30;

bool is_boss_projectile(int team, int kind) {
	return team == 1 && kind >= boss_rain && kind <= boss_wall;
}

bool is_arcane_shell(int kind) {
	return kind >= arcane_shell && kind < arcane_shell_end;
}

struct Bullet {
	Vector2 position;
	Vector2 previous;
	Vector2 velocity;
	float life;
	float damage;
	int team;
	uint64_t serial;
	int kind;
	int64_t guidance_target = 0;
	bool retarget_available = false;
	int64_t excluded_body = 0;
	bool player_owned = false;
	Vector3 range_circle;
	int army_contribution = 0;
	int target = -1;
	float hit_fraction = 0.0f;
	float stop_time = infinity;
	bool blocked = false;
	std::vector<int64_t> pierced_bodies;
};

float range_limited_duration(const Bullet &bullet, float duration) {
	if (bullet.range_circle.z <= 0.0) {
		return duration;
	}
	const Vector2 center(bullet.range_circle.x, bullet.range_circle.y);
	const Vector2 offset = bullet.position - center;
	const Vector2 step = bullet.velocity * duration;
	const double radius_squared = bullet.range_circle.z * bullet.range_circle.z;
	if ((offset + step).length_squared() <= radius_squared) {
		return duration;
	}
	const double a = step.length_squared();
	const double b = offset.dot(step);
	const double c = offset.length_squared() - radius_squared;
	const double exit = a > 0.0 && c <= 0.0 ? (std::sqrt(std::max(0.0, b * b - a * c)) - b) / a : 0.0;
	return duration * std::clamp(exit, 0.0, 1.0);
}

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
	PackedVector4Array chain_hits;
	PackedVector2Array chain_velocities;
	PackedVector4Array chain_trails;
	PackedVector2Array chain_arrivals;
	PackedFloat32Array player_damage;
	PackedFloat32Array arcane_direct_damage;
	PackedVector4Array shell_hits;
	PackedVector4Array shell_profiles;

	void record_shell_hit(const Bullet &bullet, Vector2 point, int body) {
		shell_hits.append(Vector4(point.x, point.y, body, bullet.damage));
		shell_profiles.append(Vector4(bullet.velocity.x, bullet.velocity.y, bullet.kind, 0.0f));
	}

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
	float largest_player_hit = 0.0f;
	std::array<std::vector<int>, columns * rows * 2> grid;
	uint64_t next_serial = 0;
	uint64_t stress_sequence = 0;

protected:
	static void _bind_methods() {
		ClassDB::bind_static_method("BulletSimulation", D_METHOD("screen_contact", "from", "to", "a", "b", "radius"), &BulletSimulation::screen_contact);
		ClassDB::bind_static_method("BulletSimulation", D_METHOD("body_contact", "from", "to", "center", "radius"), &BulletSimulation::body_contact);
		ClassDB::bind_static_method("BulletSimulation", D_METHOD("shield_contact", "from", "to", "center", "facing"), &BulletSimulation::shield_contact);
		ClassDB::bind_method(D_METHOD("clear"), &BulletSimulation::clear);
		ClassDB::bind_method(D_METHOD("get_count"), &BulletSimulation::get_count);
		ClassDB::bind_method(D_METHOD("spawn", "position", "velocity", "team", "damage", "life", "kind", "guidance_target", "retarget", "excluded_body", "player_owned", "range_circle", "army_contribution"), &BulletSimulation::spawn, DEFVAL(0), DEFVAL(false), DEFVAL(0), DEFVAL(false), DEFVAL(Vector3()), DEFVAL(0));
		ClassDB::bind_method(D_METHOD("get_army_participation"), &BulletSimulation::get_army_participation);
		ClassDB::bind_method(D_METHOD("advance", "delta", "bodies", "endpoints", "wall_data", "wall_half_width", "bounds", "units", "collect_impacts", "body_radii", "moving_shield", "guidance", "retargets", "body_ids", "defensive_contributions", "player_dash_time", "boss_shield"), &BulletSimulation::advance, DEFVAL(PackedVector4Array()), DEFVAL(Dictionary()), DEFVAL(Dictionary()), DEFVAL(PackedInt64Array()), DEFVAL(PackedInt32Array()), DEFVAL(0.0f), DEFVAL(PackedVector4Array()));
		ClassDB::bind_method(D_METHOD("guidance_requests", "lost"), &BulletSimulation::guidance_requests);
		ClassDB::bind_method(D_METHOD("get_arcane_direct_damage"), &BulletSimulation::get_arcane_direct_damage);
		ClassDB::bind_method(D_METHOD("get_shell_hits"), &BulletSimulation::get_shell_hits);
		ClassDB::bind_method(D_METHOD("get_shell_profiles"), &BulletSimulation::get_shell_profiles);
		ClassDB::bind_method(D_METHOD("get_player_damage"), &BulletSimulation::get_player_damage);
		ClassDB::bind_method(D_METHOD("get_largest_player_hit"), &BulletSimulation::get_largest_player_hit);
		ClassDB::bind_method(D_METHOD("get_impacts"), &BulletSimulation::get_impacts);
		ClassDB::bind_method(D_METHOD("get_chain_hits"), &BulletSimulation::get_chain_hits);
		ClassDB::bind_method(D_METHOD("get_chain_velocities"), &BulletSimulation::get_chain_velocities);
		ClassDB::bind_method(D_METHOD("get_chain_trails"), &BulletSimulation::get_chain_trails);
		ClassDB::bind_method(D_METHOD("get_chain_arrivals"), &BulletSimulation::get_chain_arrivals);
		ClassDB::bind_method(D_METHOD("count_incoming", "center", "radius", "team", "seconds", "body_id", "limit", "prioritize_player"), &BulletSimulation::count_incoming, DEFVAL(false));
		ClassDB::bind_method(D_METHOD("incoming_direction", "center", "team"), &BulletSimulation::incoming_direction);
		ClassDB::bind_method(D_METHOD("nearby_projectile_tracks", "center", "radius", "team", "seconds", "body_id"), &BulletSimulation::nearby_projectile_tracks);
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

	int army_participation = 0;
	int get_army_participation() const { return army_participation; }

	void clear() {
		bullets.clear();
		impact_count = 0;
		chain_hits.clear();
		chain_velocities.clear();
		chain_trails.clear();
		chain_arrivals.clear();
		player_damage.clear();
		arcane_direct_damage.clear();
		shell_hits.clear();
		shell_profiles.clear();
		next_serial = 0;
		stress_sequence = 0;
	}

	int get_count() const {
		return static_cast<int>(bullets.size());
	}

	void spawn(Vector2 position, Vector2 velocity, int team, float damage, float life, int kind = 0, int64_t guidance_target = 0, bool retarget = false, int64_t excluded_body = 0, bool player_owned = false, Vector3 range_circle = Vector3(), int army_contribution = 0) {
		if (bullets.size() < capacity) {
			bullets.push_back({position, position, velocity, life, std::max(0.0f, std::round(damage)), team, next_serial++, kind, guidance_target, retarget, excluded_body, player_owned, range_circle, army_contribution});
		}
	}

	Dictionary guidance_requests(const Dictionary &lost) const {
		Dictionary requests;
		for (const Bullet &bullet : bullets) {
			if (bullet.retarget_available && lost.has(bullet.guidance_target)) {
				const Vector4 flight(bullet.position.x, bullet.position.y, bullet.velocity.length(), bullet.life);
				if (bullet.range_circle.z > 0.0) {
					Array bounded;
					bounded.push_back(flight);
					bounded.push_back(bullet.range_circle);
					requests[bullet.serial] = bounded;
				} else {
					requests[bullet.serial] = flight;
				}
			}
		}
		return requests;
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

	static float body_contact(Vector2 from, Vector2 to, Vector2 center, float radius) {
		return circle_contact(from, to - from, center, radius + bullet_radius);
	}

	PackedFloat32Array advance(float delta, const PackedVector2Array &bodies, const PackedVector4Array &endpoints,
			const PackedVector4Array &wall_data, float wall_half_width, Rect2 bounds, const PackedVector4Array &units, bool collect_impacts, const PackedFloat32Array &body_radii,
			const PackedVector4Array &moving_shield, const Dictionary &guidance, const Dictionary &retargets, const PackedInt64Array &body_ids, const PackedInt32Array &defensive_contributions, float player_dash_time, const PackedVector4Array &boss_shield) {
		army_participation = 0;
		largest_player_hit = 0.0f;
		walls.clear();
		segments.clear();
		contacts.clear();
		impact_count = 0;
		chain_hits.clear();
		chain_velocities.clear();
		chain_trails.clear();
		chain_arrivals.clear();
		player_damage.clear();
		arcane_direct_damage.clear();
		shell_hits.clear();
		shell_profiles.clear();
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
		const bool has_shield = moving_shield.size() == 2;
		const Vector4 sweep = has_shield ? moving_shield[0] : Vector4();
		const Vector4 shield = has_shield ? moving_shield[1] : Vector4();
		const Vector2 shield_start(sweep.x, sweep.y);
		const Vector2 shield_end(sweep.z, sweep.w);
		const Vector2 shield_motion = shield_end - shield_start;
		const float shield_radius = shield.x + bullet_radius;
		float shield_mana = shield.y;
		const int shield_index = static_cast<int>(walls.size());
		const bool has_boss_shield = boss_shield.size() == 2;
		const Vector4 boss_sweep = has_boss_shield ? boss_shield[0] : Vector4();
		const Vector4 boss_config = has_boss_shield ? boss_shield[1] : Vector4();
		const Vector2 boss_start(boss_sweep.x, boss_sweep.y);
		const Vector2 boss_motion = Vector2(boss_sweep.z, boss_sweep.w) - boss_start;
		const float boss_radius = boss_config.x + bullet_radius;
		float boss_mana = boss_config.y;
		const int boss_shield_index = shield_index + 1;
		const auto *body_positions = bodies.ptr();
		const auto *shield_contributions = defensive_contributions.size() == bodies.size() ? defensive_contributions.ptr() : nullptr;
		const auto *body_keys = body_ids.size() == bodies.size() ? body_ids.ptr() : nullptr;
		const bool mixed_teams = !units.is_empty();
		const auto *unit_data = units.ptr();
		const auto *radii = body_radii.size() == bodies.size() && !body_radii.is_empty() ? body_radii.ptr() : nullptr;
		const auto radius_for = [&](int body) {
			return radii == nullptr ? default_body_radius : radii[body];
		};
		float reach = 32.0f; // Also covers the directional shield's projected segment.
		if (radii != nullptr) {
			for (int i = 0; i < bodies.size(); ++i) {
				reach = std::max(reach, radii[i] + bullet_radius);
			}
		}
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
			if (bullet.guidance_target != 0) {
				Variant aim = guidance.get(bullet.guidance_target, Variant());
				if (aim.get_type() != Variant::VECTOR2) {
					if (bullet.kind == arcane_chain_bolt || (bullet.kind >= arcane_shell_relay && is_arcane_shell(bullet.kind))) {
						bullet.target = -1;
						bullet.life = 0.0f;
						continue;
					}
					bullet.guidance_target = 0;
					if (bullet.retarget_available) {
						bullet.retarget_available = false;
						const Variant replacement = retargets.get(bullet.serial, Variant());
						if (replacement.get_type() == Variant::ARRAY) {
							const Array next = replacement;
							bullet.guidance_target = static_cast<int64_t>(next[0]);
							if (bullet.range_circle.z <= 0.0 && !is_arcane_shell(bullet.kind)) {
								bullet.life = std::max(bullet.life, static_cast<float>(next[1]));
							}
							aim = guidance.get(bullet.guidance_target, Variant());
						}
					}
				}
				if (aim.get_type() == Variant::VECTOR2) {
					const Vector2 offset = static_cast<Vector2>(aim) - bullet.position;
					const float limit = guided_turn_speed * std::min(delta, bullet.life);
					const float turn = std::clamp(static_cast<float>(bullet.velocity.angle_to(offset)), -limit, limit);
					bullet.velocity = bullet.velocity.rotated(turn);
				}
			}
			const float available_time = std::min(delta, bullet.life);
			const float duration = range_limited_duration(bullet, available_time);
			if (duration < available_time) {
				bullet.life = 0.0f;
			}
			const Vector2 travel = bullet.velocity * duration;
			bullet.position += travel;
			bullet.life -= delta;
			bullet.target = -1;
			bullet.blocked = false;
			const Vector2 low = bullet.previous.min(bullet.position) - Vector2(reach, reach);
			const Vector2 high = bullet.previous.max(bullet.position) + Vector2(reach, reach);
			float body_time = infinity;
			const bool boss_piercing = is_boss_projectile(bullet.team, bullet.kind) && mixed_teams && body_keys != nullptr;
			const auto try_body = [&](int target) {
				if (bullet.excluded_body != 0 && body_keys != nullptr && body_keys[target] == bullet.excluded_body) {
					return;
				}
				const Vector2 center = body_positions[target];
				if (center.x < low.x || center.x > high.x || center.y < low.y || center.y > high.y) {
					return;
				}
				float hit = infinity;
				// Only the player body is intangible. Allied bodies, terrain and shields still resolve normally.
				if (target == 0 && bullet.team == 1 && player_dash_time > 0.0f) {
					if (player_dash_time >= duration) return;
					const float fraction = player_dash_time / duration;
					const Vector2 after_dash = bullet.previous.lerp(bullet.position, fraction);
					const float tail_hit = body_contact(after_dash, bullet.position, center, radius_for(target));
					if (tail_hit < infinity) hit = fraction + tail_hit * (1.0f - fraction);
				} else {
					hit = body_contact(bullet.previous, bullet.position, center, radius_for(target));
				}
				if (mixed_teams && unit_data[target].w > 0.0f) {
					const Vector2 facing(unit_data[target].y, unit_data[target].z);
					hit = std::min(hit, shield_contact(bullet.previous, bullet.position, center, facing));
				}

				if (boss_piercing && target > 0 && unit_data[target].x == 0.0f) {
					const Vector2 facing(unit_data[target].y, unit_data[target].z);
					const bool guarded = unit_data[target].w > 0.0f && -bullet.velocity.normalized().dot(facing) > 0.58f;
					if (!guarded) {
						if (hit < infinity && std::find(bullet.pierced_bodies.begin(), bullet.pierced_bodies.end(), body_keys[target]) == bullet.pierced_bodies.end()) {
							contacts.push_back({hit * duration, i, -2, target});
						}
						return;
					}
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
			bullet.stop_time = body_time == infinity ? infinity : body_time * duration;
			for (int wall_index = 0; wall_index < static_cast<int>(walls.size()); ++wall_index) {
				const Wall &wall = walls[wall_index];
				if (wall.team == bullet.team || (is_boss_projectile(bullet.team, bullet.kind) && wall.team < 0) || (bullet.team == 0 && bullet.player_owned && wall.team == -2)) {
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
			if (has_boss_shield && bullet.team == 0) {
				const Vector2 relative_start = bullet.previous - boss_start;
				const Vector2 relative_travel = travel - boss_motion * (delta > 0.0f ? duration / delta : 0.0f);
				if (relative_start.length_squared() <= boss_radius * boss_radius) {
					contacts.push_back({0.0f, i, boss_shield_index, -1});
				} else if (relative_start.dot(relative_travel) < 0.0f) {
					const float hit = circle_contact(relative_start, relative_travel, Vector2(), boss_radius);
					if (hit < infinity && hit <= body_time + 1e-6f)
						contacts.push_back({hit * duration, i, boss_shield_index, -1});
				}
			}
			if (has_shield && bullet.team != 0) {
				const Vector2 relative_start = bullet.previous - shield_start;
				const Vector2 relative_travel = travel - shield_motion * (delta > 0.0f ? duration / delta : 0.0f);
				// Filled shield: existing and newly spawned interior hostile shots
				// are contacts at time zero, before occupant damage is resolved.
				if (relative_start.length_squared() <= shield_radius * shield_radius) {
					contacts.push_back({0.0f, i, shield_index, -1});
				} else if (relative_start.dot(relative_travel) < 0.0f) {
					const float hit = circle_contact(relative_start, relative_travel, Vector2(), shield_radius);
					if (hit < infinity && hit <= body_time + 1e-6f) {
						contacts.push_back({hit * duration, i, shield_index, -1});
					}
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
			if ((a.wall == -2) != (b.wall == -2)) return b.wall == -2;
			return a.wall < b.wall;
		});
		float friendly_absorbed = 0;
		std::vector<float> pierced_damage(bodies.size(), 0.0f);
		for (const Contact &contact : contacts) {
			Bullet &bullet = bullets[contact.bullet];
			if (contact.wall == -2) {
				if (!bullet.blocked && contact.time <= bullet.stop_time + 1e-6f) {
					const int target = contact.segment;
					const int64_t key = body_keys[target];
					if (std::find(bullet.pierced_bodies.begin(), bullet.pierced_bodies.end(), key) == bullet.pierced_bodies.end()) {
						bullet.pierced_bodies.push_back(key);
						pierced_damage[target] += bullet.damage;
						if (collect_impacts) record_impact(body_positions[target], bullet.velocity.normalized(), 0, target);
					}
				}
				continue;
			}
			if (contact.wall == boss_shield_index) {
				if (bullet.blocked || boss_mana <= 0.0f) continue;
				const float cost = std::clamp(bullet.damage, 1.0f, 3.0f);
				if (boss_mana < cost) { boss_mana = 0.0f; continue; }
				boss_mana -= cost;
				bullet.blocked = true;
				if (collect_impacts) {
					const Vector2 center = boss_start + boss_motion * (delta > 0.0f ? contact.time / delta : 0.0f);
					const Vector2 projectile = bullet.previous + bullet.velocity * contact.time;
					Vector2 outward = (projectile - center).normalized();
					if (outward.length_squared() < 1e-6f) outward = bullet.velocity.length_squared() > 1e-6f ? -bullet.velocity.normalized() : Vector2(0, -1);
					const bool interior = contact.time == 0.0f && projectile.distance_squared_to(center) < boss_config.x * boss_config.x;
					record_impact(interior ? projectile : center + outward * boss_config.x, outward, boss_shield_impact, interior ? -2 : -1);
				}
				continue;
			}
			if (contact.wall == shield_index) {
				if (bullet.blocked || shield_mana <= 0.0f) {
					continue;
				}
				const float cost = std::clamp(bullet.damage, 1.0f, 3.0f);
				if (shield_mana < cost) {
					shield_mana = 0.0f;
					continue;
				}
				shield_mana -= cost;
				bullet.blocked = true;
				if (collect_impacts) {
					const Vector2 center = shield_start + shield_motion * (delta > 0.0f ? contact.time / delta : 0.0f);
					const Vector2 projectile = bullet.previous + bullet.velocity * contact.time;
					Vector2 outward = (projectile - center).normalized();
					if (outward.length_squared() < 1e-6f) {
						outward = bullet.velocity.length_squared() > 1e-6f ? -bullet.velocity.normalized() : Vector2(0, -1);
					}
					const bool interior = contact.time == 0.0f && projectile.distance_squared_to(center) < shield.x * shield.x;
					record_impact(interior ? projectile : center + outward * shield.x, outward, player_shield_impact, interior ? -2 : -1);
				}
				continue;
			}
			Wall &wall = walls[contact.wall];
			if (!bullet.blocked && wall.hp > 0) {
				bullet.blocked = true;
				if (collect_impacts) {
					const auto &segment = segments[contact.segment];
					const Vector2 contact_center = bullet.previous + bullet.velocity * contact.time;
					if (is_arcane_shell(bullet.kind)) {
						record_shell_hit(bullet, contact_center, -1);
					}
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
				if (wall.hp <= 0.0001f) wall.hp = 0.0f;
			}
		}
		PackedFloat32Array result;
		const int hit_count = mixed_teams ? static_cast<int>(bodies.size()) : 2;
		const int shield_result = hit_count + static_cast<int>(walls.size()) * 2;
		result.resize(shield_result + (has_shield ? 1 : 0) + (has_boss_shield ? 1 : 0) + 1);
		float *values = result.ptrw();
		std::fill_n(values, hit_count, 0.0f);
		if (mixed_teams) for (int i = 0; i < hit_count; ++i) values[i] += pierced_damage[i];
		if (has_shield) {
			values[shield_result] = shield_mana;
		}
		if (has_boss_shield) values[shield_result + (has_shield ? 1 : 0)] = boss_mana;
		values[shield_result + (has_shield ? 1 : 0) + (has_boss_shield ? 1 : 0)] = friendly_absorbed;
		for (size_t i = 0; i < walls.size(); ++i) {
			values[hit_count + i] = walls[i].hp;
			values[hit_count + walls.size() + i] = walls[i].marked_absorbed;
		}
		float *player_values = nullptr;
		float *direct_values = nullptr;
		if (collect_impacts) {
			player_damage.resize(hit_count);
			player_damage.fill(0.0f);
			player_values = player_damage.ptrw();
			arcane_direct_damage.resize(hit_count);
			arcane_direct_damage.fill(0.0f);
			direct_values = arcane_direct_damage.ptrw();
		}
		size_t slot = 0;
		while (slot < bullets.size()) {
			const Bullet &bullet = bullets[slot];
			if (!bullet.blocked && bullet.target >= 0 && bullet.target < hit_count) {
				float damage = bullet.damage;
				bool shielded = false;
				if (mixed_teams) {
					const Vector4 unit = unit_data[bullet.target];
					const Vector2 facing(unit.y, unit.z);
					if (unit.w > 0.0f && -bullet.velocity.normalized().dot(facing) > 0.58f) {
						shielded = true;
						damage = damage > 0.0f ? std::max(1.0f, std::round(damage * (1.0f - unit.w))) : 0.0f;
						if (shield_contributions != nullptr && bullet.damage > 0.0f) {
							army_participation |= shield_contributions[bullet.target];
						}
					}
				}
				if (damage > 0.0f) army_participation |= bullet.army_contribution;
				values[bullet.target] += damage;
				if (bullet.target == 0) largest_player_hit = std::max(largest_player_hit, damage);
				if (collect_impacts) {
					if (bullet.player_owned) player_values[bullet.target] += damage;
					const Vector2 center = body_positions[bullet.target];
					const Vector2 projectile = bullet.previous.lerp(bullet.position, bullet.hit_fraction);
					const Vector2 point = shielded ? projectile : center + (projectile - center).normalized() * radius_for(bullet.target);
					int kind = bullet.kind == 4 ? 7 : bullet.target == 0 ? 4 : (shielded ? 5 : (bullet.kind == 2 ? 2 : 0));
					// Arcane Volley focus needs to identify its own landed shots.
					if (bullet.kind == arcane_bolt || bullet.kind == arcane_chain_source) {
						kind = shielded ? 9 : 8;
					}
					const bool shell = is_arcane_shell(bullet.kind);
					if (shell) {
						record_shell_hit(bullet, point, bullet.target);
						if (bullet.kind >= arcane_shell_relay && damage > 0.0f) chain_arrivals.append(point);
					}
					if (bullet.player_owned && (bullet.kind == arcane_bolt || bullet.kind == arcane_chain_source || (shell && bullet.kind < arcane_shell_relay))) {
						direct_values[bullet.target] += damage;
					}
					if (bullet.kind == arcane_chain_source && damage > 0.0f) {
						chain_hits.append(Vector4(point.x, point.y, bullet.target, bullet.damage));
						chain_velocities.append(bullet.velocity);
					}
					if (bullet.kind == arcane_chain_bolt && damage > 0.0f) {
						chain_arrivals.append(point);
					}
					record_impact(point, bullet.velocity.normalized(), kind, bullet.target);
				}
			}
			const Vector2 point = bullet.position;
			if (collect_impacts && bullet.kind == arcane_chain_bolt && !bullet.blocked) {
				const Vector2 tip = bullet.target >= 0 ? bullet.previous.lerp(point, bullet.hit_fraction) : point;
				if (bullet.previous.distance_squared_to(tip) > 0.01f) {
					chain_trails.append(Vector4(bullet.previous.x, bullet.previous.y, tip.x, tip.y));
				}
			}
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

	PackedVector4Array get_chain_hits() const {
		return chain_hits;
	}

	PackedVector2Array get_chain_velocities() const { return chain_velocities; }
	PackedVector4Array get_chain_trails() const { return chain_trails; }
	PackedVector2Array get_chain_arrivals() const { return chain_arrivals; }
	float get_largest_player_hit() const { return largest_player_hit; }
	PackedFloat32Array get_player_damage() const { return player_damage; }
	PackedFloat32Array get_arcane_direct_damage() const { return arcane_direct_damage; }
	PackedVector4Array get_shell_hits() const { return shell_hits; }
	PackedVector4Array get_shell_profiles() const { return shell_profiles; }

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

	// Copies only hostile trajectories that can reach the tested neighborhood.
	PackedFloat32Array nearby_projectile_tracks(Vector2 center, float radius, int team, float seconds, int64_t body_id) const {
		PackedFloat32Array tracks;
		for (const Bullet &bullet : bullets) {
			if (bullet.team == team || bullet.damage <= 0.0f || bullet.blocked || bullet.life <= 0.0f || bullet.excluded_body == body_id) {
				continue;
			}
			const float duration = range_limited_duration(bullet, std::min(seconds, bullet.life));
			const Vector2 travel = bullet.velocity * duration;
			const Vector2 offset = bullet.position - center;
			const float reach = radius + bullet_radius;
			const float broad_radius = reach + travel.length();
			if (offset.length_squared() > broad_radius * broad_radius ||
					(offset.length_squared() > reach * reach && circle_contact(bullet.position, travel, center, reach) == infinity)) {
				continue;
			}
			tracks.append(bullet.position.x);
			tracks.append(bullet.position.y);
			tracks.append(bullet.velocity.x);
			tracks.append(bullet.velocity.y);
			tracks.append(duration);
		}
		return tracks;
	}

	int count_incoming(Vector2 center, float radius, int team, float seconds, int64_t body_id, int limit, bool prioritize_player) const {
		if (limit <= 0) return 0;
		int count = 0;
		const float reach = radius + bullet_radius;
		for (const Bullet &bullet : bullets) {
			if (bullet.team == team || bullet.damage <= 0.0f || bullet.blocked || bullet.life <= 0.0f ||
					(body_id != 0 && bullet.excluded_body == body_id)) continue;
			const Vector2 offset = bullet.position - center;
			const float duration = range_limited_duration(bullet, std::min(seconds, bullet.life));
			const Vector2 travel = bullet.velocity * duration;
			const float broad = reach + travel.length();
			if (offset.length_squared() > broad * broad) continue;
			if (offset.length_squared() <= reach * reach || (offset.dot(travel) < 0.0f &&
					circle_contact(bullet.position, travel, center, reach) < infinity)) {
				if (prioritize_player && bullet.player_owned) return limit;
				if (++count >= limit) return count;
			}
		}
		return count;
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
			const bool arcane = kind == arcane_bolt || kind == arcane_chain_source || kind == arcane_chain_bolt;
			const float red = friendly && kind != 2 ? 0.28f : 1.0f;
			const float blue = friendly ? 1.0f : 0.40f;
			const float size = kind == 2 ? 1.7f : (kind == 1 ? 1.3f : 1.0f);
			const bool streak = kind == 3 || kind == 4;
			const bool shell = is_arcane_shell(kind);
			const float shell_rank = shell ? static_cast<float>((kind - arcane_shell) % 4) : 0.0f;
			const bool blade = !friendly && kind == boss_blade;
			const Vector2 axis = (streak || arcane || shell || blade) ? bullets[i].velocity.normalized() : Vector2(1, 0);
			const float length = blade ? 4.6f : shell ? 3.0f + 0.44f * shell_rank : (arcane ? 2.65f : (streak ? 1.8f : size));
			const float width = blade ? 3.1f : shell ? 1.72f + 0.39f * shell_rank : (arcane ? 1.02f : (streak ? 0.38f : size));
			const bool crystal = kind == boss_crystal || kind == boss_sanctuary || kind == boss_wall;
			const bool boss_bullet = !friendly && ((kind >= boss_rain && kind <= boss_crystal) || kind == boss_sanctuary || kind == boss_ring || kind == boss_wall);
			const float atlas_tile = boss_bullet ? (crystal ? 7.0f : 6.0f) : (shell ? 2.0f + shell_rank : (arcane ? 1.0f : 0.0f));
			const float values[stride] = {axis.x * length, -axis.y * width, 0, point.x, axis.y * length, axis.x * width, 0, point.y,
				boss_bullet ? (kind == boss_wall ? 0.075f : kind == boss_sanctuary ? 0.627f : kind == boss_crystal ? 0.196f : kind == boss_rain ? 0.76f : 1.0f) : (shell ? 1.0f : (arcane ? 0.94f : (kind == 4 ? 1.0f : red))),
				boss_bullet ? (kind == boss_wall ? 0.851f : kind == boss_sanctuary ? 0.267f : kind == boss_crystal ? 0.541f : kind == boss_ring ? 0.514f : kind == boss_orb ? 0.090f : 0.26f) : (shell ? 1.0f : (arcane ? 0.82f : (kind == 1 ? 0.50f : 0.85f))),
				boss_bullet ? (kind == boss_wall ? 0.694f : kind == boss_sanctuary ? 0.961f : kind == boss_ring ? 0.110f : kind == boss_orb ? 0.235f : 1.0f) : (shell ? 1.0f : (kind == 4 ? 0.18f : blue)), blade ? 0.0625f : 1.0f - atlas_tile * 0.125f};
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
		GDREGISTER_CLASS(LegionMovement);
		GDREGISTER_CLASS(LegionSpriteBuffer);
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
