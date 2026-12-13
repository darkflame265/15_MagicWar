#pragma once
#include <godot_cpp/classes/rendering_server.hpp>
#include <utility>
#include <cstdint>
#include <vector>
namespace RenderWork {
using namespace godot;
// These counters measure submitted API commands and input geometry, NOT
// hardware draw calls, rasterized pixels, memory bandwidth or GPU time.
struct Counts {
 uint64_t frames=0,clears=0,creates=0,property_sets=0,transforms=0,
 draw_commands=0,lines=0,polylines=0,polyline_points=0,circles=0,rects=0,
 texture_rects=0,polygons=0,polygon_points=0,triangle_arrays=0,
 triangle_vertices=0,triangle_indices=0,uploads=0,upload_bytes=0;
};
struct Server {
 RenderingServer* rs;Counts* c;
 // Only contiguous overlay rectangles; never sort or cross another draw
 // command/transform. Preserve source rectangle order, including alpha.
 struct Quad {Rect2 rect;Color color;};
 RID rect_target;
 std::vector<Quad>* pending=nullptr;
 RID trace_rect_target;
 std::vector<Quad>* trace_rects=nullptr;
 void flush(){
  if(!pending||pending->empty())return;
  const int n=int(pending->size());
  if(n<3){
   for(const auto& q:*pending){if(c){++c->draw_commands;++c->rects;}rs->canvas_item_add_rect(rect_target,q.rect,q.color);}
  }else{
   PackedVector2Array vertices;PackedInt32Array indices;PackedColorArray colors;
   vertices.resize(n*4);indices.resize(n*6);colors.resize(n*4);
   auto* v=vertices.ptrw();auto* ix=indices.ptrw();auto* col=colors.ptrw();
   for(int i=0;i<n;++i){
    const auto& q=(*pending)[i];const auto lo=q.rect.position,hi=q.rect.get_end();
    const int k=i*4,j=i*6;
    v[k]=lo;v[k+1]=Vector2(hi.x,lo.y);v[k+2]=hi;v[k+3]=Vector2(lo.x,hi.y);
    for(int k2=0;k2<4;++k2)col[k+k2]=q.color;
    ix[j]=k;ix[j+1]=k+1;ix[j+2]=k+2;ix[j+3]=k;ix[j+4]=k+2;ix[j+5]=k+3;
   }
   if(c){++c->draw_commands;++c->triangle_arrays;c->triangle_vertices+=n*4;c->triangle_indices+=n*6;}
   rs->canvas_item_add_triangle_array(rect_target,indices,vertices,colors);
  }
  pending->clear();
 }
 void canvas_item_add_rect(RID id,const Rect2& rect,const Color& color){
  if(trace_rects&&id==trace_rect_target)trace_rects->push_back({rect,color});
  if(pending&&id==rect_target&&rect.size.x>0&&rect.size.y>0){pending->push_back({rect,color});return;}
  flush();if(c){++c->draw_commands;++c->rects;}rs->canvas_item_add_rect(id,rect,color);
 }

#define MW_FORWARD(name,expr) template<class... A> auto name(A&&... a){flush();if(c){expr;}return rs->name(std::forward<A>(a)...);}
 MW_FORWARD(canvas_item_clear,++c->clears)
 MW_FORWARD(canvas_item_create,++c->creates)
 MW_FORWARD(canvas_item_set_draw_index,++c->property_sets)
 MW_FORWARD(canvas_item_set_z_index,++c->property_sets)
 MW_FORWARD(canvas_item_set_z_as_relative_to_parent,++c->property_sets)
 MW_FORWARD(canvas_item_set_interpolated,++c->property_sets)
 MW_FORWARD(canvas_item_set_parent,++c->property_sets)
 MW_FORWARD(canvas_item_set_visible,++c->property_sets)
 MW_FORWARD(multimesh_set_visible_instances,++c->property_sets)
 MW_FORWARD(canvas_item_set_transform,++c->transforms)
 MW_FORWARD(canvas_item_add_set_transform,++c->transforms)
 MW_FORWARD(canvas_item_add_line,++c->draw_commands;++c->lines)
 MW_FORWARD(canvas_item_add_circle,++c->draw_commands;++c->circles)
 MW_FORWARD(canvas_item_add_texture_rect_region,++c->draw_commands;++c->texture_rects)
#undef MW_FORWARD
 template<class... A> void canvas_item_add_multiline(RID id,const PackedVector2Array& points,A&&... a){
  flush();if(c){++c->draw_commands;c->lines+=points.size()/2;}
  rs->canvas_item_add_multiline(id,points,std::forward<A>(a)...);
 }
 template<class... A> void canvas_item_add_polyline(RID id,const PackedVector2Array& points,A&&... a){
  flush();if(c){++c->draw_commands;++c->polylines;c->polyline_points+=points.size();}
  rs->canvas_item_add_polyline(id,points,std::forward<A>(a)...);
 }
 template<class... A> void canvas_item_add_polygon(RID id,const PackedVector2Array& points,A&&... a){
  flush();if(c){++c->draw_commands;++c->polygons;c->polygon_points+=points.size();}
  rs->canvas_item_add_polygon(id,points,std::forward<A>(a)...);
 }
 template<class... A> void canvas_item_add_triangle_array(RID id,const PackedInt32Array& indices,const PackedVector2Array& vertices,A&&... a){
  flush();if(c){++c->draw_commands;++c->triangle_arrays;c->triangle_vertices+=vertices.size();c->triangle_indices+=indices.size();}
  rs->canvas_item_add_triangle_array(id,indices,vertices,std::forward<A>(a)...);
 }
 void multimesh_set_buffer(RID id,const PackedFloat32Array& buffer){
  flush();if(c){++c->uploads;c->upload_bytes+=uint64_t(buffer.size())*sizeof(float);}
  rs->multimesh_set_buffer(id,buffer);
 }
};
}
