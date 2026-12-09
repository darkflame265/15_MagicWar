#pragma once

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/packed_vector2_array.hpp>
#include <godot_cpp/variant/packed_vector4_array.hpp>

class LegionSpriteBuffer : public godot::RefCounted {
	GDCLASS(LegionSpriteBuffer, godot::RefCounted)

	static constexpr int directions = 8;
	static constexpr int poses = 2;
	static constexpr int stride = 12;
	godot::PackedFloat32Array instances;

protected:
	static void _bind_methods() {
		godot::ClassDB::bind_method(godot::D_METHOD("build", "positions", "basis", "cells", "body", "phase"),
				&LegionSpriteBuffer::build);
	}

public:
	godot::PackedFloat32Array build(const godot::PackedVector2Array &positions,
			const godot::PackedVector4Array &basis, const godot::PackedVector4Array &cells,
			godot::Rect2 body, int phase) {
		if (basis.size() != directions || cells.size() != directions * poses) {
			return {};
		}
		instances.resize(positions.size() * stride);
		float *output = instances.ptrw();
		const auto pivot = body.get_center();
		for (int i = 0; i < positions.size(); ++i) {
			const int direction = i % directions;
			const auto &axis = basis[direction];
			const auto &cell = cells[direction * poses + (((i + phase) & 3) >= 2)];
			const auto &point = positions[i];
			// The 2D MultiMesh buffer stores rows of the instance transform, then custom data.
			*output++ = axis.x * body.size.x;
			*output++ = axis.z * body.size.y;
			*output++ = 0.0f;
			*output++ = point.x + axis.x * pivot.x + axis.z * pivot.y;
			*output++ = axis.y * body.size.x;
			*output++ = axis.w * body.size.y;
			*output++ = 0.0f;
			*output++ = point.y + axis.y * pivot.x + axis.w * pivot.y;
			*output++ = cell.x;
			*output++ = cell.y;
			*output++ = cell.z;
			*output++ = cell.w;
		}
		return instances;
	}
};
