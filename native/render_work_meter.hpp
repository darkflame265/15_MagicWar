#pragma once
#include <godot_cpp/classes/rendering_server.hpp>
#include <utility>
#include <cstdint>
#include <vector>
#include <optional>
#include "aa_circle_geometry.hpp"
namespace RenderWork {
using namespace godot;
// These counters measure submitted API commands and input geometry, NOT
// hardware draw calls, rasterized pixels, memory bandwidth or GPU time.
struct Counts {
 uint64_t frames=0,clears=0,creates=0,property_sets=0,transforms=0,
 draw_commands=0,lines=0,line_segments=0,multiline_commands=0,polylines=0,polyline_points=0,circles=0,rects=0,
 texture_rects=0,polygons=0,polygon_points=0,triangle_arrays=0,
 triangle_vertices=0,triangle_indices=0,uploads=0,upload_bytes=0;
};
// Retain the original ordered commands, not a raster approximation. On the
// first difference replay the matching prefix once, then submit the suffix.
// An unchanged (including empty) layer needs no RenderingServer calls.
struct LayerCommand {
 enum Kind { Rect, Line, Circle, Polyline, Multiline, Polygon, CircleRun, StrokeTriangles } kind=Rect;
 Rect2 rect; Vector2 a,b; Color color; float width=0; bool aa=false;
 struct Geometry { PackedVector2Array points; PackedColorArray colors; std::vector<AaCircle::Entry> circles; PackedInt32Array indices; };
 std::optional<Geometry> geometry;
 bool operator==(const LayerCommand& o)const{
  if(kind!=o.kind)return false;
  switch(kind){
   case Rect:return rect==o.rect&&color==o.color;
   case Line:return a==o.a&&b==o.b&&color==o.color&&width==o.width&&aa==o.aa;
   case Circle:return a==o.a&&color==o.color&&width==o.width&&aa==o.aa;
   case CircleRun:return geometry->circles==o.geometry->circles;
   case StrokeTriangles:return geometry->indices==o.geometry->indices&&geometry->points==o.geometry->points&&geometry->colors==o.geometry->colors;
   default:return width==o.width&&aa==o.aa&&geometry->points==o.geometry->points&&geometry->colors==o.geometry->colors;
  }
 }
 void emit(RenderingServer* rs,Counts* c,RID id)const{
  if(c)++c->draw_commands;
  switch(kind){
   case Rect:if(c)++c->rects;rs->canvas_item_add_rect(id,rect,color);break;
   case Line:if(c){++c->lines;++c->line_segments;}rs->canvas_item_add_line(id,a,b,color,width,aa);break;
   case Circle:if(c)++c->circles;rs->canvas_item_add_circle(id,a,width,color,aa);break;
   case Polyline:if(c){++c->polylines;c->polyline_points+=geometry->points.size();}rs->canvas_item_add_polyline(id,geometry->points,geometry->colors,width,aa);break;
   case Multiline:if(c){++c->lines;++c->multiline_commands;c->line_segments+=geometry->points.size()/2;}rs->canvas_item_add_multiline(id,geometry->points,geometry->colors,width,aa);break;
   case Polygon:if(c){++c->polygons;c->polygon_points+=geometry->points.size();}rs->canvas_item_add_polygon(id,geometry->points,geometry->colors);break;
   case StrokeTriangles:{
    if(c){++c->triangle_arrays;c->triangle_vertices+=geometry->points.size();c->triangle_indices+=geometry->indices.size();}
    rs->canvas_item_add_triangle_array(id,geometry->indices,geometry->points,geometry->colors);break;
   }
   case CircleRun:{
    PackedVector2Array vertices;PackedColorArray colors;PackedInt32Array indices;
    AaCircle::append(geometry->circles,vertices,colors,indices);
    if(c){++c->triangle_arrays;c->triangle_vertices+=vertices.size();c->triangle_indices+=indices.size();}
    rs->canvas_item_add_triangle_array(id,indices,vertices,colors);break;
   }
  }
 }
};
struct RetainedLayer {
 RID id;
 std::vector<LayerCommand> commands;
 size_t cursor=0;
 bool valid=false,changed=false,bypass=false;
 uint64_t rebuilds=0,reuses=0,commands_reused=0;
 void invalidate(){valid=false;commands.clear();}
 void clear(RenderingServer* rs,Counts* c){rs->canvas_item_clear(id);if(c)++c->clears;}
 void rebuild(RenderingServer* rs,Counts* c){
  clear(rs,c);changed=true;
  for(size_t i=0;i<cursor;++i)commands[i].emit(rs,c,id);
 }
 void begin(RenderingServer* rs,Counts* c,RID target){
  if(id!=target){invalidate();id=target;}
  cursor=0;changed=false;bypass=false;
  if(!valid){commands.clear();clear(rs,c);changed=true;valid=true;}
 }
 // Compare generated vertices directly with the retained command. The
 // caller only constructs a PackedArray if this exact prefix differs.
 bool can_reuse_path()const{return !bypass&&!changed&&cursor<commands.size()&&commands[cursor].kind==LayerCommand::Polyline;}
 bool reuse_path(const Vector2* points,int n,Color color,float width,bool aa){
  if(!can_reuse_path())return false;
  const auto& old=commands[cursor];
  if(old.width!=width||old.aa!=aa||!old.geometry||old.geometry->points.size()!=n||old.geometry->colors.size()!=1||old.geometry->colors[0]!=color)return false;
  const auto* before=old.geometry->points.ptr();
  for(int i=0;i<n;++i)if(before[i]!=points[i])return false;
  ++cursor;return true;
 }
 void submit(RenderingServer* rs,Counts* c,LayerCommand cmd){
  if(bypass){cmd.emit(rs,c,id);return;}
  if(!changed&&cursor<commands.size()&&commands[cursor]==cmd){++cursor;return;}
  if(!changed)rebuild(rs,c);
  cmd.emit(rs,c,id);
  if(cursor<commands.size())commands[cursor]=std::move(cmd);
  else commands.push_back(std::move(cmd));
  ++cursor;
 }
 // Unsupported draw operation: preserve all preceding commands and switch
 // to direct emission for this frame. Never retain an incomplete layer.
 void untracked(RenderingServer* rs,Counts* c){
  if(bypass)return;
  if(!changed)rebuild(rs,c);
  bypass=true;invalidate();
 }
 void finish(RenderingServer* rs,Counts* c){
  if(bypass){++rebuilds;return;}
  if(!changed&&cursor!=commands.size())rebuild(rs,c);
  commands.resize(cursor);
  if(changed)++rebuilds;
  else{++reuses;commands_reused+=cursor;}
 }
};
struct Server {
 RenderingServer* rs;Counts* c;
 RetainedLayer* retained=nullptr;
 size_t retained_count=0;
 RetainedLayer* layer(RID id){
  for(size_t i=0;i<retained_count;++i)if(retained[i].id==id)return &retained[i];
  return nullptr;
 }
 void untracked(RID id){if(auto* l=layer(id))l->untracked(rs,c);}
 void finish_layers(){for(size_t i=0;i<retained_count;++i)retained[i].finish(rs,c);}

 // Only contiguous overlay rectangles; never sort or cross another draw
 // command/transform. Preserve source rectangle order, including alpha.
 struct Quad {Rect2 rect;Color color;};
 RID rect_target;
 std::vector<Quad>* pending=nullptr;
 RID trace_rect_target;
 std::vector<Quad>* trace_rects=nullptr;
 bool trace_only=false;
 Vector2 trace_offset;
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
  if(trace_rects&&id==trace_rect_target){Rect2 world=rect;world.position+=trace_offset;trace_rects->push_back({world,color});}
  if(trace_only)return;
  if(auto* l=layer(id)){LayerCommand cmd;cmd.rect=rect;cmd.color=color;l->submit(rs,c,std::move(cmd));return;}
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

#undef MW_FORWARD
 template<class... A> void canvas_item_add_set_transform(RID id,A&&... a){
  flush();untracked(id);if(c)++c->transforms;rs->canvas_item_add_set_transform(id,std::forward<A>(a)...);
 }
 template<class... A> void canvas_item_add_texture_rect_region(RID id,A&&... a){
  flush();untracked(id);if(c){++c->draw_commands;++c->texture_rects;}rs->canvas_item_add_texture_rect_region(id,std::forward<A>(a)...);
 }
 void canvas_item_add_line(RID id,Vector2 a,Vector2 b,Color color,float width,bool aa){
  flush();if(auto* l=layer(id)){LayerCommand cmd;cmd.kind=LayerCommand::Line;cmd.a=a;cmd.b=b;cmd.color=color;cmd.width=width;cmd.aa=aa;l->submit(rs,c,std::move(cmd));return;}
  if(c){++c->draw_commands;++c->lines;++c->line_segments;}rs->canvas_item_add_line(id,a,b,color,width,aa);
 }
 void canvas_item_add_circle(RID id,Vector2 a,float radius,Color color,bool aa){
  flush();if(auto* l=layer(id)){LayerCommand cmd;cmd.kind=LayerCommand::Circle;cmd.a=a;cmd.width=radius;cmd.color=color;cmd.aa=aa;l->submit(rs,c,std::move(cmd));return;}
  if(c){++c->draw_commands;++c->circles;}rs->canvas_item_add_circle(id,a,radius,color,aa);
 }
 // Semantic retained command: compare original circles, not expanded triangles.
 void canvas_item_add_circle_run(RID id,std::vector<AaCircle::Entry> circles){
  if(circles.empty())return;
  flush();LayerCommand cmd;cmd.kind=LayerCommand::CircleRun;
  cmd.geometry.emplace();cmd.geometry->circles=std::move(circles);
  if(auto* l=layer(id)){l->submit(rs,c,std::move(cmd));return;}
  cmd.emit(rs,c,id);
 }
 void canvas_item_add_multiline(RID id,const PackedVector2Array& points,const PackedColorArray& colors,float width,bool aa){
  flush();if(auto* l=layer(id)){LayerCommand cmd;cmd.kind=LayerCommand::Multiline;cmd.geometry.emplace(LayerCommand::Geometry{points,colors});cmd.width=width;cmd.aa=aa;l->submit(rs,c,std::move(cmd));return;}
  if(c){++c->draw_commands;++c->lines;++c->multiline_commands;c->line_segments+=points.size()/2;}rs->canvas_item_add_multiline(id,points,colors,width,aa);
 }
 void canvas_item_add_polyline(RID id,const PackedVector2Array& points,const PackedColorArray& colors,float width,bool aa){
  flush();if(auto* l=layer(id)){LayerCommand cmd;cmd.kind=LayerCommand::Polyline;cmd.geometry.emplace(LayerCommand::Geometry{points,colors});cmd.width=width;cmd.aa=aa;l->submit(rs,c,std::move(cmd));return;}
  if(c){++c->draw_commands;++c->polylines;c->polyline_points+=points.size();}rs->canvas_item_add_polyline(id,points,colors,width,aa);
 }
 void canvas_item_add_polygon(RID id,const PackedVector2Array& points,const PackedColorArray& colors){
  flush();if(auto* l=layer(id)){LayerCommand cmd;cmd.kind=LayerCommand::Polygon;cmd.geometry.emplace(LayerCommand::Geometry{points,colors});l->submit(rs,c,std::move(cmd));return;}
  if(c){++c->draw_commands;++c->polygons;c->polygon_points+=points.size();}rs->canvas_item_add_polygon(id,points,colors);
 }
 void canvas_item_add_stroke_triangles(RID id,const PackedInt32Array& indices,const PackedVector2Array& points,const PackedColorArray& colors){
  if(indices.is_empty())return;
  flush();LayerCommand cmd;cmd.kind=LayerCommand::StrokeTriangles;cmd.geometry.emplace();cmd.geometry->indices=indices;cmd.geometry->points=points;cmd.geometry->colors=colors;
  if(auto* l=layer(id)){l->submit(rs,c,std::move(cmd));return;}
  cmd.emit(rs,c,id);
 }
 template<class... A> void canvas_item_add_triangle_array(RID id,const PackedInt32Array& indices,const PackedVector2Array& vertices,A&&... a){
  flush();untracked(id);if(c){++c->draw_commands;++c->triangle_arrays;c->triangle_vertices+=vertices.size();c->triangle_indices+=indices.size();}
  rs->canvas_item_add_triangle_array(id,indices,vertices,std::forward<A>(a)...);
 }
 void multimesh_set_buffer(RID id,const PackedFloat32Array& buffer){
  flush();if(c){++c->uploads;c->upload_bytes+=uint64_t(buffer.size())*sizeof(float);}
  rs->multimesh_set_buffer(id,buffer);
 }
};
}
