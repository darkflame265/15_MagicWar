#pragma once

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/packed_vector2_array.hpp>
#include <godot_cpp/variant/packed_vector4_array.hpp>

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <unordered_map>
#include <vector>

class LegionMovement : public godot::RefCounted {
	GDCLASS(LegionMovement, godot::RefCounted)

	static constexpr float cell_size = 64.0f;
	using Cell = std::uint64_t;
	std::unordered_map<Cell, std::vector<int>> occupants;

	static int cell_axis(float coordinate) {
		return static_cast<int>(std::floor(coordinate / cell_size));
	}

	static Cell cell(int x, int y) {
		return (Cell(static_cast<std::uint32_t>(x)) << 32) | static_cast<std::uint32_t>(y);
	}

protected:
	static void _bind_methods() {
		godot::ClassDB::bind_method(godot::D_METHOD("solve", "positions", "velocities", "requests", "delta"),
				&LegionMovement::solve);
	}

public:
	// One squad snapshot. A request packs waypoint x/y, effective speed and separation distance.
	// A zero separation distance marks a unit that occupies space without moving through this batch.
	godot::PackedVector2Array solve(const godot::PackedVector2Array &positions,
			const godot::PackedVector2Array &velocities, const godot::PackedVector4Array &requests, float delta) {
		using godot::Vector2;
		const int count = positions.size();
		if (velocities.size() != count || requests.size() != count || delta < 0.0f) {
			return {};
		}
		occupants.clear();
		for (int index = 0; index < count; ++index) {
			const Vector2 &point = positions[index];
			occupants[cell(cell_axis(point.x), cell_axis(point.y))].push_back(index);
		}
		godot::PackedVector2Array result;
		result.resize(count);
		for (int index = 0; index < count; ++index) {
			const auto &request = requests[index];
			const float spacing = request.w;
			if (spacing <= 0.0f) {
				result.set(index, velocities[index]);
				continue;
			}
			const Vector2 &point = positions[index];
			const int start_x = cell_axis(point.x - spacing);
			const int end_x = cell_axis(point.x + spacing);
			const int start_y = cell_axis(point.y - spacing);
			const int end_y = cell_axis(point.y + spacing);
			Vector2 separation;
			for (int y = start_y; y <= end_y; ++y) {
				for (int x = start_x; x <= end_x; ++x) {
					const auto bucket = occupants.find(cell(x, y));
					if (bucket == occupants.end()) {
						continue;
					}
					for (int other : bucket->second) {
						const Vector2 offset = point - positions[other];
						const float gap_squared = offset.length_squared();
						if (gap_squared > 0.0f && gap_squared < spacing * spacing) {
							const float gap = std::sqrt(gap_squared);
							separation += offset / gap * ((spacing - gap) * 5.0f);
						}
					}
				}
			}
			const float speed = request.z;
			const Vector2 offset = Vector2(request.x, request.y) - point;
			const Vector2 seek = offset.normalized() * speed * std::clamp(offset.length() / 21.0f, 0.0f, 1.0f);
			const Vector2 desired = (seek + separation.limit_length(62.0f)).limit_length(speed + 25.0f);
			result.set(index, velocities[index].move_toward(desired, 1150.0f * delta));
		}
		return result;
	}
};
