#pragma once

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/packed_vector2_array.hpp>
#include <godot_cpp/variant/packed_vector4_array.hpp>
#include <godot_cpp/variant/packed_color_array.hpp>

class LegionSpriteBuffer : public godot::RefCounted {
	GDCLASS(LegionSpriteBuffer, godot::RefCounted)

	static constexpr int directions = 8;
	static constexpr int poses = 2;
	static constexpr int stride = 12;
	godot::PackedFloat32Array instances;

protected:
	static void _bind_methods() {
		godot::ClassDB::bind_method(godot::D_METHOD("pack_triangles","axes","origins","colors","regions","texture_size"), &LegionSpriteBuffer::pack_triangles);
		godot::ClassDB::bind_method(godot::D_METHOD("pack_atlas", "axes", "origins", "colors", "regions", "capacity"), &LegionSpriteBuffer::pack_atlas);
		godot::ClassDB::bind_method(godot::D_METHOD("pack_live", "axes", "origins", "colors", "capacity"), &LegionSpriteBuffer::pack_live);
		godot::ClassDB::bind_method(godot::D_METHOD("build", "positions", "basis", "cells", "body", "phase"),
				&LegionSpriteBuffer::build);
	}

public:
	// Four transformed vertices per sprite in original submission order.
	// The caller draws a single indexed triangle array per contiguous atlas run.
	godot::Dictionary pack_triangles(const godot::PackedVector4Array &axes,
			const godot::PackedVector2Array &origins,const godot::PackedColorArray &colors,
			const godot::PackedVector4Array &regions,godot::Vector2 size) {
		using namespace godot;
		const int n=origins.size();
		if(axes.size()!=n||colors.size()!=n||regions.size()!=n||size.x<=0||size.y<=0)return {};
		PackedVector2Array points,uvs; PackedColorArray ink; PackedInt32Array indices;
		points.resize(n*4);uvs.resize(n*4);ink.resize(n*4);indices.resize(n*6);
		auto *v=points.ptrw(),*uv=uvs.ptrw();auto *c=ink.ptrw();auto *idx=indices.ptrw();
		for(int i=0;i<n;++i) {
			const auto a=axes[i],r=regions[i]; const auto o=origins[i];
			const Vector2 x(a.x,a.y),y(a.z,a.w);
			const Vector2 p=o-(x+y)*0.5f;
			const int k=i*4,j=i*6;
			v[k]=p;v[k+1]=p+x;v[k+2]=p+x+y;v[k+3]=p+y;
			const float u0=(r.x+0.5f)/size.x,v0=(r.y+0.5f)/size.y;
			const float u1=(r.x+r.z-0.5f)/size.x,v1=(r.y+r.w-0.5f)/size.y;
			uv[k]=Vector2(u0,v0);uv[k+1]=Vector2(u1,v0);uv[k+2]=Vector2(u1,v1);uv[k+3]=Vector2(u0,v1);
			for(int q=0;q<4;++q)c[k+q]=colors[i];
			idx[j]=k;idx[j+1]=k+1;idx[j+2]=k+2;idx[j+3]=k;idx[j+4]=k+2;idx[j+5]=k+3;
		}
		Dictionary result;result["points"]=points;result["uvs"]=uvs;result["colors"]=ink;result["indices"]=indices;
		return result;
	}

	godot::PackedFloat32Array pack_atlas(const godot::PackedVector4Array &axes,
			const godot::PackedVector2Array &origins, const godot::PackedColorArray &colors,
			const godot::PackedVector4Array &regions, int capacity) {
		const int count = origins.size();
		if (axes.size()!=count || colors.size()!=count || regions.size()!=count || capacity<count || capacity<0) return {};
		godot::PackedFloat32Array result;
		result.resize(capacity*16);
		float *out=result.ptrw();
		for(int i=0;i<count;++i) {
			const auto a=axes[i]; const auto p=origins[i]; const auto c=colors[i]; const auto r=regions[i];
			*out++=a.x; *out++=a.z; *out++=0; *out++=p.x;
			*out++=a.y; *out++=a.w; *out++=0; *out++=p.y;
			*out++=c.r; *out++=c.g; *out++=c.b; *out++=c.a;
			*out++=r.x; *out++=r.y; *out++=r.z; *out++=r.w;
		}
		for(int i=count*16;i<capacity*16;++i) *out++=0;
		return result;
	}

	// 2D transform rows, then optional RGBA instance color.
	godot::PackedFloat32Array pack_live(const godot::PackedVector4Array &axes,
			const godot::PackedVector2Array &origins, const godot::PackedColorArray &colors, int capacity) {
		const int count = origins.size();
		const bool colored = !colors.is_empty();
		if (axes.size() != count || (colored && colors.size() != count) || capacity < count || capacity < 0)
			return {};
		const int width = colored ? 12 : 8;
		godot::PackedFloat32Array result;
		result.resize(capacity * width);
		float *out = result.ptrw();
		for (int i = 0; i < count; ++i) {
			const auto a = axes[i];
			const auto p = origins[i];
			*out++ = a.x; *out++ = a.z; *out++ = 0; *out++ = p.x;
			*out++ = a.y; *out++ = a.w; *out++ = 0; *out++ = p.y;
			if (colored) {
				const auto c = colors[i];
				*out++ = c.r; *out++ = c.g; *out++ = c.b; *out++ = c.a;
			}
		}
		for (int i = count * width; i < capacity * width; ++i) *out++ = 0;
		return result;
	}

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
