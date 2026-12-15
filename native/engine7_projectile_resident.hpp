#pragma once
// Isolated tick-resident projectile path. One state texture, one shared
// material, ordered contiguous mesh runs. Reject unsupported primitives
// rather than dropping them; trace and line integration is a later gate.
#include "engine7_state_stream.hpp"
#include "aa_circle_geometry.hpp"
#include <godot_cpp/classes/image.hpp>
namespace Engine7 {
using namespace godot;
struct ProjectileStyle {
 Rect2 body,region;
 static bool textured(const IndependentBattle::Bullet& b,ProjectileStyle& out,bool campaign=true){
  if(campaign&&b.source!=0&&b.role==IndependentBattle::Archer){
   const Vector2 size(34.f,10.f);
   out={Rect2(Vector2(-size.x*.94f,-size.y*.5f),size),Rect2(Vector2(1.f+64.f*float(b.team==0?8:9),1),Vector2(62,62))};return true;
  }
  if(b.shell_rank>0){
   const float rank=float(b.shell_rank-1);
   const Vector2 size=Vector2(3.f+.44f*rank,1.72f+.39f*rank)*10.5f;
   out={Rect2(-size*.5f,size),Rect2(Vector2(1.f+64.f*float(b.shell_rank+1),1),Vector2(62,62))};return true;
  }
  return false;
 }
};
struct ProjectileResident {
 using V=Vector2;
 static constexpr int WIDTH=5,MAX_RUNS=512;
 struct Run {RID item,mm;int capacity=0,kind=-1;};
 struct Span {int begin,count,kind;};
 RID material,shader,state,atlas,parent;
 std::array<RID,3> meshes;
 std::vector<Run> runs;
 int height=0,active_runs=0,rows=0;
 int64_t tick=-1,epoch=-1,rejected_tick=-1,rejected_epoch=-1;
 RID rejected_parent,rejected_atlas;
 V rejected_size,source_size;
 String rejected_error;
 bool hidden=true;
 float clock=0;
 uint64_t builds=0,uploads=0,bytes=0,fractions=0,rejections=0;
 String error;
 void hide(RenderingServer* rs){
  if(!rs||hidden)return;
  for(int i=0;i<active_runs;++i)if(runs[i].item.is_valid())rs->canvas_item_set_visible(runs[i].item,false);
  hidden=true;
 }
 bool reject(RenderingServer* rs,const char* reason){hide(rs);error=reason;++rejections;return false;}
 void release(RenderingServer* rs){
  if(rs){
   for(auto& r:runs){if(r.item.is_valid()){rs->canvas_item_clear(r.item);rs->free_rid(r.item);}if(r.mm.is_valid())rs->free_rid(r.mm);}
   for(auto m:meshes)if(m.is_valid())rs->free_rid(m);
   for(RID r:{material,shader,state})if(r.is_valid())rs->free_rid(r);
  }
  *this=ProjectileResident{};
 }
 bool initialize(RenderingServer* rs,RID root,RID source){
  if(material.is_valid())return true;
  for(int kind=0;kind<3;++kind){
   PackedVector2Array v,uv;PackedInt32Array ix;PackedColorArray colors;
   if(kind==0){
    for(V p:{V(-1,-1),V(1,-1),V(1,1),V(-1,1)})v.append(p);
    for(V p:{V(0,0),V(1,0),V(1,1),V(0,1)})uv.append(p);
    for(int i:{0,1,2,0,2,3})ix.append(i);
   }else{
    const float radius=kind==1?6.f:5.25f;
    AaCircle::append({{V(),radius,Color(1,1,1)},{V(),radius*.46f,Color(1,1,1)}},v,colors,ix);
    uv.resize(v.size());auto* data=uv.ptrw();
    for(int i=0;i<v.size();++i)data[i]=V(i>=196?1:0,0);
   }
   Array a;a.resize(RenderingServer::ARRAY_MAX);a[RenderingServer::ARRAY_VERTEX]=v;a[RenderingServer::ARRAY_TEX_UV]=uv;a[RenderingServer::ARRAY_INDEX]=ix;
   if(kind)a[RenderingServer::ARRAY_COLOR]=colors;
   meshes[kind]=rs->mesh_create();if(!meshes[kind].is_valid())return false;
   rs->mesh_add_surface_from_arrays(meshes[kind],RenderingServer::PRIMITIVE_TRIANGLES,a);
  }
  shader=rs->shader_create();rs->shader_set_code(shader,R"SHADER(shader_type canvas_item;
render_mode unshaded;
uniform sampler2D state_rows : filter_nearest, repeat_disable;
uniform sampler2D projectile_atlas : filter_linear, repeat_disable;
uniform uint rounding_mask = 4294967295u;
uniform float fraction=0.0;
uniform bool cull_view=false;
uniform vec4 view_bounds;
varying flat int kind;
varying flat vec4 uv_region;
void vertex(){
 int row=int(INSTANCE_CUSTOM.x+0.5);
 // Flatten rows to keep texture height bounded even at 20k projectiles.
 int x=(row%256)*5;
 int y=row/256;
 vec4 motion=texelFetch(state_rows,ivec2(x,y),0);
 vec4 basis=texelFetch(state_rows,ivec2(x+1,y),0);
 vec4 region=texelFetch(state_rows,ivec2(x+2,y),0);
 vec4 shape=texelFetch(state_rows,ivec2(x+3,y),0);
 vec4 meta=texelFetch(state_rows,ivec2(x+4,y),0);
 vec2 delta=uintBitsToFloat(floatBitsToUint((motion.zw-motion.xy)*fraction)&uvec2(rounding_mask));
 vec2 point=motion.xy+delta;
 kind=int(meta.x);
 uv_region=region;
 bool culled=cull_view && meta.y>0.5 && (any(lessThan(point,view_bounds.xy))||any(greaterThanEqual(point,view_bounds.zw)));
 if(kind==0){
  vec2 local=vec2(UV.x<0.5?shape.x:shape.z,UV.y<0.5?shape.y:shape.w);
  VERTEX=basis.xy*local.x+basis.zw*local.y+point;
  UV=vec2(UV.x<0.5?region.x:region.z,UV.y<0.5?region.y:region.w);
 }else{
  VERTEX+=point;
  vec4 ink=UV.x<0.5?basis:region;
  COLOR=vec4(ink.rgb,ink.a*COLOR.a);
 }
 if(culled){VERTEX=vec2(0.0);COLOR=vec4(0.0);}
}
void fragment(){
 if(kind==0){
  vec2 half_texel=0.5/vec2(textureSize(projectile_atlas,0));
  COLOR=texture(projectile_atlas,clamp(UV,uv_region.xy+half_texel,uv_region.zw-half_texel))*COLOR;
 }
 else COLOR=COLOR;
}
)SHADER");
  material=rs->material_create();rs->material_set_shader(material,shader);
  rs->material_set_param(material,StringName("projectile_atlas"),source);return true;
 }
 bool publish_impl(RenderingServer* rs,const IndependentBattle::Snapshot& s,int64_t stage,RID root,RID source,V atlas_size){
  if(!s.campaign||stage<=0||s.bullets.size()>StateStream::MAX_BULLETS||!root.is_valid()||!source.is_valid()||!atlas_size.is_finite()||atlas_size.x<=0||atlas_size.y<=0)return reject(rs,"input");
  if(parent.is_valid()&&(parent!=root||atlas!=source||epoch!=stage||source_size!=atlas_size))return reject(rs,"owner");
  if(tick==int64_t(s.tick)&&epoch==stage&&clock==s.clock)return true;
  if(tick>int64_t(s.tick))return reject(rs,"stale_tick");
  if(!s.traces.empty())return reject(rs,"trace_not_migrated");
  const int count=int(s.bullets.size());std::vector<Span> spans;
  std::vector<std::array<float,20>> data;data.reserve(count);
  V lo,hi;bool first=true;
  for(const auto& b:s.bullets){
   const V p(b.previous.x,b.previous.y),q(b.position.x,b.position.y),axis=V(b.velocity.x,b.velocity.y).normalized();
   if(!p.is_finite()||!q.is_finite()||!axis.is_finite())return reject(rs,"motion");
   std::array<float,20> r{};r[0]=p.x;r[1]=p.y;r[2]=q.x;r[3]=q.y;
   ProjectileStyle tex;int kind;
   if(ProjectileStyle::textured(b,tex)){
    kind=0;
    if(tex.region.get_end().x>atlas_size.x||tex.region.get_end().y>atlas_size.y)return reject(rs,"atlas_region");
    const V pixel=V(1,1)/atlas_size,uv0=tex.region.position*pixel,uv1=uv0+tex.region.size*pixel;
    const Transform2D t(axis.angle(),V());
    const V x=t.columns[0],y=t.columns[1],end=tex.body.get_end();
    r[4]=x.x;r[5]=x.y;r[6]=y.x;r[7]=y.y;
    r[8]=uv0.x;r[9]=uv0.y;r[10]=uv1.x;r[11]=uv1.y;
    r[12]=tex.body.position.x;r[13]=tex.body.position.y;r[14]=end.x;r[15]=end.y;
   }else if(b.mage_kind){
    kind=b.mage_kind==1?1:2;
    const Color ink=b.mage_undead?Color(.25,.82,.65):Color(.72,.48,.96),core=ink.lerp(Color(1,1,1),.72f);
    r[4]=ink.r;r[5]=ink.g;r[6]=ink.b;r[7]=ink.a;r[8]=core.r;r[9]=core.g;r[10]=core.b;r[11]=core.a;
   }else return reject(rs,"line_not_migrated");
   r[16]=float(kind);r[17]=b.shell_rank<=4?1.f:0.f;
   if(spans.empty()||spans.back().kind!=kind){if(spans.size()>=MAX_RUNS)return reject(rs,"run_budget");spans.push_back({int(data.size()),0,kind});}
   ++spans.back().count;data.push_back(r);
   if(first){lo=p.min(q);hi=p.max(q);first=false;}else{lo=lo.min(p).min(q);hi=hi.max(p).max(q);}
  }
  if(!count){hide(rs);active_runs=rows=0;parent=root;atlas=source;source_size=atlas_size;epoch=stage;tick=int64_t(s.tick);clock=s.clock;++builds;error="";return true;}
  if(!initialize(rs,root,source))return reject(rs,"initialize");
  const int needed=(count+255)/256,old_height=height;
  if(height<needed){height=1;while(height<needed)height*=2;}
  PackedByteArray packed;if(packed.resize(int64_t(256)*WIDTH*height*16)!=OK)return reject(rs,"allocation");
  auto* dst=packed.ptrw();std::memset(dst,0,packed.size());
  std::memcpy(dst,data.data(),data.size()*sizeof(data[0]));
  Ref<Image> img=Image::create_from_data(256*WIDTH,height,false,Image::FORMAT_RGBAF,packed);
  if(img.is_null()||img->is_empty())return reject(rs,"image");
  if(!state.is_valid()||old_height!=height){
   RID next=rs->texture_2d_create(img);if(!next.is_valid())return reject(rs,"texture");
   rs->material_set_param(material,StringName("state_rows"),next);if(state.is_valid())rs->free_rid(state);state=next;
  }else rs->texture_2d_update(state,img,0);
  const AABB bounds(Vector3(lo.x-100,lo.y-100,-1),Vector3(hi.x-lo.x+200,hi.y-lo.y+200,2));
  while(runs.size()<spans.size()){
   Run r;r.item=rs->canvas_item_create();r.mm=rs->multimesh_create();
   rs->canvas_item_set_parent(r.item,root);rs->canvas_item_set_material(r.item,material);
   rs->canvas_item_set_z_as_relative_to_parent(r.item,false);rs->canvas_item_set_z_index(r.item,30);
   rs->canvas_item_set_interpolated(r.item,false);rs->canvas_item_set_draw_index(r.item,int(runs.size()));
   runs.push_back(r);
  }
  active_runs=int(runs.size());hidden=false;
  for(size_t i=0;i<spans.size();++i){
   const auto& span=spans[i];auto& run=runs[i];
   if(run.capacity<span.count){
    run.capacity=1;while(run.capacity<span.count)run.capacity*=2;
    rs->multimesh_allocate_data(run.mm,run.capacity,RenderingServer::MULTIMESH_TRANSFORM_2D,false,true);
    run.kind=-1;
   }
   if(run.kind!=span.kind){
    rs->multimesh_set_mesh(run.mm,meshes[span.kind]);
    rs->canvas_item_clear(run.item);rs->canvas_item_add_multimesh(run.item,run.mm,RID());run.kind=span.kind;
   }
   PackedFloat32Array transforms;if(transforms.resize(run.capacity*12)!=OK)return reject(rs,"instance_allocation");
   transforms.fill(0);auto* out=transforms.ptrw();
   for(int j=0;j<span.count;++j){out[j*12]=out[j*12+5]=1;out[j*12+8]=float(span.begin+j);}
   rs->multimesh_set_buffer(run.mm,transforms);rs->multimesh_set_visible_instances(run.mm,span.count);rs->multimesh_set_custom_aabb(run.mm,bounds);
   rs->canvas_item_set_visible(run.item,true);
  }
  for(size_t i=spans.size();i<runs.size();++i)rs->canvas_item_set_visible(runs[i].item,false);
  active_runs=int(spans.size());rows=count;parent=root;atlas=source;source_size=atlas_size;epoch=stage;hidden=false;tick=int64_t(s.tick);clock=s.clock;++builds;++uploads;bytes+=packed.size();error="";return true;
 }
 bool publish(RenderingServer* rs,const IndependentBattle::Snapshot& s,int64_t stage,RID root,RID source,V size){
  if(rejected_epoch==stage&&rejected_tick==int64_t(s.tick)&&rejected_parent==root&&rejected_atlas==source&&rejected_size==size){
   error=rejected_error;hide(rs);return false;
  }
  if(publish_impl(rs,s,stage,root,source,size)){rejected_tick=-1;rejected_error="";return true;}
  rejected_epoch=stage;rejected_tick=int64_t(s.tick);rejected_parent=root;rejected_atlas=source;rejected_size=size;rejected_error=error;return false;
 }
 bool present(RenderingServer* rs,const IndependentBattle::Snapshot& s,int64_t stage,RID root,RID source,V atlas_size,double f,Rect2 view){
  if(!std::isfinite(f)||!view.is_finite())return reject(rs,"frame");
  if(!publish(rs,s,stage,root,source,atlas_size))return false;
  if(rows){
   if(hidden){for(int i=0;i<active_runs;++i)rs->canvas_item_set_visible(runs[i].item,true);hidden=false;}
   const auto v=view.grow(64.f);const auto end=v.get_end();
   rs->material_set_param(material,StringName("fraction"),std::clamp(f,0.0,1.0));
   rs->material_set_param(material,StringName("cull_view"),view.has_area());
   rs->material_set_param(material,StringName("view_bounds"),Vector4(v.position.x,v.position.y,end.x,end.y));
  }
  ++fractions;error="";return true;
 }
 Dictionary statistics()const{
  Dictionary d;d["tick"]=tick;d["epoch"]=epoch;d["builds"]=int64_t(builds);d["uploads"]=int64_t(uploads);d["bytes"]=int64_t(bytes);
  d["fractions"]=int64_t(fractions);d["runs"]=active_runs;d["rows"]=rows;d["rejections"]=int64_t(rejections);d["error"]=error;return d;
 }
};
}
