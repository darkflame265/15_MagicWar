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
// Both sinks receive exactly the same ordered geometry and arguments.
// The production sink has no diagnostic branches or trace allocation.
struct CanvasSink {
    godot::Object *canvas;
    godot::RID item;
    godot::RenderingServer *rs;
    godot::PackedColorArray colors;
    godot::StringName arc_method{"draw_arc"};
    CanvasSink(godot::Object *c,const godot::RID &i,godot::RenderingServer *r):canvas(c),item(i),rs(r){colors.resize(1);}
    void transform(const godot::Transform2D &t){rs->canvas_item_add_set_transform(item,t);}
    void polygon(const godot::PackedVector2Array &p,godot::Color c){colors.set(0,c);rs->canvas_item_add_polygon(item,p,colors);}
    void polyline(const godot::PackedVector2Array &p,godot::Color c,float w,bool aa){colors.set(0,c);rs->canvas_item_add_polyline(item,p,colors,w,aa);}
    void arc(godot::Vector2 center,double radius,double from,double to,int count,godot::Color c,double w,bool aa){
        canvas->call(arc_method,center,radius,from,to,count,c,w,aa);
    }
};
// Experimental mesh path: keep the same cell and arc order, but reuse
// immutable tessellated fill/rim meshes instead of creating polygons.
struct MeshCanvasBackend {
    godot::Object *canvas;
    godot::RID item,fill,rim;
    godot::RenderingServer *rs;
    godot::StringName arc_method{"draw_arc"};
    void begin(){rs->canvas_item_add_set_transform(item,godot::Transform2D());}
    void mesh(bool outline,const godot::Transform2D &t,godot::Color c){rs->canvas_item_add_mesh(item,outline?rim:fill,t,c);}
    void arc(godot::Vector2 center,double radius,double from,double to,int count,godot::Color c,double w,bool aa){
        canvas->call(arc_method,center,radius,from,to,count,c,w,aa);
    }
};
struct MeshTraceBackend {
    godot::Array commands;
    void begin(){commands.append(godot::Array::make("reset",godot::Transform2D()));}
    void mesh(bool outline,const godot::Transform2D &t,godot::Color c){commands.append(godot::Array::make(outline?"rim":"fill",t,c));}
    void arc(godot::Vector2 center,double radius,double from,double to,int count,godot::Color c,double w,bool aa){
        commands.append(godot::Array::make("arc",center,radius,from,to,count,c,w,aa));
    }
};
template<class Backend>
struct MeshSink {
    Backend &backend;
    godot::Transform2D local;
    bool started=false;
    void transform(const godot::Transform2D &t){
        if(!started){backend.begin();started=true;}
        local=t;
    }
    void polygon(const godot::PackedVector2Array &,godot::Color c){backend.mesh(false,local,c);}
    void polyline(const godot::PackedVector2Array &,godot::Color c,float,bool){backend.mesh(true,local,c);}
    void arc(godot::Vector2 center,double radius,double from,double to,int count,godot::Color c,double w,bool aa){
        backend.arc(center,radius,from,to,count,c,w,aa);
    }
};
struct TraceSink {
    godot::Array commands;
    void transform(const godot::Transform2D &t){commands.append(godot::Array::make("transform",t));}
    void polygon(const godot::PackedVector2Array &p,godot::Color c){commands.append(godot::Array::make("polygon",p,c));}
    void polyline(const godot::PackedVector2Array &p,godot::Color c,float w,bool aa){commands.append(godot::Array::make("polyline",p,c,w,aa));}
    void arc(godot::Vector2 center,double radius,double from,double to,int count,godot::Color c,double w,bool aa){
        commands.append(godot::Array::make("arc",center,radius,from,to,count,c,w,aa));
    }
};
template<class Sink>
inline void emit(Sink &sink,
        const godot::Array &ripples, godot::Vector2 center, double radius,
        double now, double life, godot::Color ink, bool enhanced,
        const godot::PackedVector2Array &hexagon,
        const godot::PackedVector2Array &edge, const godot::Array &offsets) {
    using namespace godot;
    if (life <= 0.0) return;
    const Color white(1,1,1,1);
    const Color impact_ink = enhanced ? ink.lerp(white,0.4f) : ink;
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
            sink.transform(Transform2D(angle,origin+Vector2(offsets[index]).rotated(angle)));
            Color fill=tint; fill.a=fade*(index==0 ? 0.52 : 0.26);
            sink.polygon(hexagon,fill);
            Color rim=tint; rim.a=fade*(index==0 ? 1.0 : 0.86);
            sink.polyline(edge,rim,1.7f,true);
        }
        sink.transform(Transform2D());
        // Invoke the actual CanvasItem primitive for the enhanced arc; avoid
        // a second tessellation implementation and preserve its exact AA.
        if (enhanced) sink.arc(center,radius,angle-0.12,angle+0.12,8,
            Color(1,1,1,(1.0-age)*0.8),4.0,true);
    }
}
inline void submit(godot::Object *canvas,const godot::RID &item,
        const godot::Array &ripples,godot::Vector2 center,double radius,double now,double life,
        godot::Color ink,bool enhanced,const godot::PackedVector2Array &hexagon,
        const godot::PackedVector2Array &edge,const godot::Array &offsets){
    if(!canvas || !item.is_valid() || life<=0.0)return;
    auto *rs=godot::RenderingServer::get_singleton();
    if(!rs)return;
    CanvasSink sink(canvas,item,rs);
    emit(sink,ripples,center,radius,now,life,ink,enhanced,hexagon,edge,offsets);
}
inline void submit_mesh(godot::Object *canvas,const godot::RID &item,
        const godot::Array &ripples,godot::Vector2 center,double radius,double now,double life,
        godot::Color ink,bool enhanced,const godot::PackedVector2Array &hexagon,
        const godot::PackedVector2Array &edge,const godot::Array &offsets,
        const godot::RID &fill,const godot::RID &rim){
    if(!canvas || !item.is_valid() || !fill.is_valid() || !rim.is_valid() || life<=0.0)return;
    auto *rs=godot::RenderingServer::get_singleton();
    if(!rs)return;
    MeshCanvasBackend backend{canvas,item,fill,rim,rs};
    MeshSink<MeshCanvasBackend> sink{backend};
    emit(sink,ripples,center,radius,now,life,ink,enhanced,hexagon,edge,offsets);
}
inline godot::Array trace_mesh(const godot::Array &ripples,godot::Vector2 center,double radius,
        double now,double life,godot::Color ink,bool enhanced,
        const godot::PackedVector2Array &hexagon,const godot::PackedVector2Array &edge,const godot::Array &offsets){
    MeshTraceBackend backend;
    MeshSink<MeshTraceBackend> sink{backend};
    emit(sink,ripples,center,radius,now,life,ink,enhanced,hexagon,edge,offsets);
    return backend.commands;
}
inline godot::Array trace(const godot::Array &ripples,godot::Vector2 center,double radius,
        double now,double life,godot::Color ink,bool enhanced,const godot::PackedVector2Array &hexagon,
        const godot::PackedVector2Array &edge,const godot::Array &offsets){
    TraceSink sink;
    emit(sink,ripples,center,radius,now,life,ink,enhanced,hexagon,edge,offsets);
    return sink.commands;
}
}
