#pragma once
#include <godot_cpp/classes/rendering_server.hpp>
#include <godot_cpp/classes/object.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/packed_vector2_array.hpp>
#include <godot_cpp/variant/packed_color_array.hpp>
#include <godot_cpp/variant/transform2d.hpp>

namespace ShieldImpactRender {
// Ordered visual command submission only. No combat mutation, no new owner,
// no geometry approximation: keep original per-cell transforms, AA and blend
// order. The supplied geometry and offsets remain authored in BarrierCastFx.
inline void submit(godot::Object *canvas, const godot::RID &item,
        const godot::Array &ripples, godot::Vector2 center, double radius,
        double now, double life, godot::Color ink, bool enhanced,
        const godot::PackedVector2Array &hexagon,
        const godot::PackedVector2Array &edge, const godot::Array &offsets) {
    using namespace godot;
    if (!canvas || !item.is_valid() || life <= 0.0) return;
    RenderingServer *rs = RenderingServer::get_singleton();
    if (!rs) return;
    const Color white(1,1,1,1);
    const Color impact_ink = enhanced ? ink.lerp(white,0.4f) : ink;
    PackedColorArray colors;
    colors.resize(1);
    const StringName arc_method("draw_arc");
    for (int64_t r=0;r<ripples.size();++r) {
        const Vector3 ripple = ripples[r];
        const double age = (now-ripple.z)/life;
        if (age >= 1.0) continue;
        const Vector2 normal(ripple.x,ripple.y);
        const double angle = normal.angle();
        const Vector2 origin = center + normal*radius - normal*12.0;
        for (int64_t index=0;index<offsets.size();++index) {
            const double delay = index==0 ? 0.0 : 0.10+(index-1)*0.04;
            if (age < delay) continue;
            const double fade = (1.0-age)/(1.0-delay);
            const Color tint = index==0 ? impact_ink.lerp(white,fade*0.82) : impact_ink;
            rs->canvas_item_add_set_transform(item, Transform2D(angle,origin+Vector2(offsets[index]).rotated(angle)));
            Color fill=tint; fill.a=fade*(index==0 ? 0.52 : 0.26);
            colors.set(0,fill);
            rs->canvas_item_add_polygon(item,hexagon,colors);
            Color rim=tint; rim.a=fade*(index==0 ? 1.0 : 0.86);
            colors.set(0,rim);
            rs->canvas_item_add_polyline(item,edge,colors,1.7f,true);
        }
        rs->canvas_item_add_set_transform(item,Transform2D());
        // Invoke the actual CanvasItem primitive for the enhanced arc; avoid
        // a second tessellation implementation and preserve its exact AA.
        if (enhanced) canvas->call(arc_method,center,radius,angle-0.12,angle+0.12,8,
            Color(1,1,1,(1.0-age)*0.8),4.0,true);
    }
}
}
