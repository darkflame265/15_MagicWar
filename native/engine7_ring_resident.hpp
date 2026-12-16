#pragma once
// Isolated resident team rings. Borrow existing quad and approved textures;
// snapshot rows are uploaded only on distinct ticks. No render-frame roster
// traversal. Preserve reference capacities and reject ambiguous overflow.
#include "engine7_state_stream.hpp"
#include <godot_cpp/classes/image.hpp>
namespace Engine7 {
using namespace godot;
struct RingResident {
 using V=Vector2;
 struct Layer {
  RID item,mm,material,texture,state;
  int capacity=0,height=0,rows=0;
  bool visible=false,view_valid=false,fraction_valid=false;
  Rect2 last_view;double last_fraction=0;
  std::vector<std::array<float,8>> previous;
 };
 std::array<Layer,2> layers;
 RID shader,mesh,parent;
 Rect2 field;
 int64_t epoch=-1,tick=-1,rejected_tick=-1;
 float clock=0;
 bool ready=false;
 uint64_t builds=0,uploads=0,bytes=0,frames=0,rejections=0,reuses=0;
 String error;
 void hide(RenderingServer* rs){if(rs)for(auto& l:layers)if(l.item.is_valid()&&l.visible){rs->canvas_item_set_visible(l.item,false);l.visible=false;}}
 bool reject(RenderingServer* rs,const char* why){hide(rs);error=why;++rejections;return false;}
 void release(RenderingServer* rs){
  if(rs){
   for(auto& l:layers){
    if(l.item.is_valid()){rs->canvas_item_clear(l.item);rs->free_rid(l.item);}
    for(RID r:{l.mm,l.material,l.state})if(r.is_valid())rs->free_rid(r);
   }
   if(shader.is_valid())rs->free_rid(shader);
  }
  *this=RingResident{};
 }
 bool initialize(RenderingServer* rs,RID root,const Array& assets,const int* caps,Rect2 bounds,int64_t stage){
  if(!root.is_valid()||assets.size()!=3||!bounds.is_finite()||!bounds.has_area()||caps[0]<0||caps[1]<0||caps[0]+caps[1]>int(StateStream::MAX_UNITS))return false;
  RID quad=assets[0],tex[2]={RID(assets[1]),RID(assets[2])};
  if(!quad.is_valid()||!tex[0].is_valid()||!tex[1].is_valid())return false;
  if(ready)return parent==root&&mesh==quad&&layers[0].texture==tex[0]&&layers[1].texture==tex[1]&&layers[0].capacity==caps[0]&&layers[1].capacity==caps[1]&&field==bounds&&epoch==stage;
  shader=rs->shader_create();
  rs->shader_set_code(shader,R"SHADER(shader_type canvas_item;
render_mode unshaded, skip_vertex_transform;
uniform sampler2D state_rows : filter_nearest, repeat_disable;
uniform uint rounding_mask=4294967295u;
uniform float fraction=0.0;
uniform bool cull_view=false;
uniform vec4 body_bounds;
uniform vec4 effect_bounds;
void vertex(){
 vec4 motion=texelFetch(state_rows,ivec2(0,INSTANCE_ID),0);
 vec4 pose=texelFetch(state_rows,ivec2(1,INSTANCE_ID),0);
 vec2 delta=uintBitsToFloat(floatBitsToUint((motion.zw-motion.xy)*fraction)&uvec2(rounding_mask));
 vec2 point=motion.xy+delta;
 vec4 bounds=pose.w>0.5?effect_bounds:body_bounds;
 bool culled=cull_view&&(any(lessThan(point,bounds.xy))||any(greaterThanEqual(point,bounds.zw)));
 vec2 foot=point+vec2(0.0,pose.z);
 // The reference MultiMesh composes parent and instance transforms
 // before evaluating its local quad. Keep that operation order at zoom.
 vec2 bx=MODEL_MATRIX[0].xy*pose.x;
 vec2 by=MODEL_MATRIX[1].xy*pose.y;
 vec2 anchor=(MODEL_MATRIX*vec4(foot,0.0,1.0)).xy;
 VERTEX=bx*VERTEX.x+by*VERTEX.y+anchor;
 if(culled){VERTEX=vec2(0.0);COLOR=vec4(0.0);}
}
)SHADER");
  for(int team=0;team<2;++team){
   auto& l=layers[team];l.capacity=caps[team];l.texture=tex[team];
   if(!l.capacity)continue;
   l.item=rs->canvas_item_create();l.mm=rs->multimesh_create();l.material=rs->material_create();
   rs->material_set_shader(l.material,shader);
   rs->canvas_item_set_parent(l.item,root);rs->canvas_item_set_material(l.item,l.material);
   rs->canvas_item_set_z_as_relative_to_parent(l.item,false);rs->canvas_item_set_z_index(l.item,-30);rs->canvas_item_set_draw_index(l.item,-2+team);
   rs->canvas_item_set_interpolated(l.item,false);rs->canvas_item_set_visible(l.item,false);
   rs->multimesh_allocate_data(l.mm,l.capacity,RenderingServer::MULTIMESH_TRANSFORM_2D);
   rs->multimesh_set_mesh(l.mm,quad);
   PackedFloat32Array transforms;if(transforms.resize(l.capacity*8)!=OK){release(rs);return false;}
   transforms.fill(0);auto* out=transforms.ptrw();
   for(int i=0;i<l.capacity;++i){out[i*8]=out[i*8+5]=1;}
   rs->multimesh_set_buffer(l.mm,transforms);
   rs->multimesh_set_visible_instances(l.mm,0);
   rs->multimesh_set_custom_aabb(l.mm,AABB(Vector3(bounds.position.x-64,bounds.position.y-64,-1),Vector3(bounds.size.x+128,bounds.size.y+128,2)));
   rs->canvas_item_add_multimesh(l.item,l.mm,l.texture);
  }
  ready=true;parent=root;mesh=quad;field=bounds;epoch=stage;return true;
 }
 bool publish(RenderingServer* rs,const IndependentBattle::Snapshot& s){
  if(!s.campaign||s.units.size()>StateStream::MAX_UNITS||!std::isfinite(s.clock))return reject(rs,"snapshot");
  const int64_t next=int64_t(s.tick);
  if(next==rejected_tick){hide(rs);return false;}
  if(next==tick&&clock==s.clock)return true;
  if(next<=tick)return reject(rs,"stale");
  std::array<std::vector<std::array<float,8>>,2> rows;
  for(const auto& u:s.units){
   if(!u.active||u.hp<=0||u.deployment_pending||u.role==IndependentBattle::Traveler||u.role==IndependentBattle::BossProxy)continue;
   if(u.team<0||u.team>1||!std::isfinite(u.radius)||u.radius<=0){rejected_tick=next;return reject(rs,"role");}
   auto& l=layers[u.team];auto& data=rows[u.team];
   if(!l.capacity)continue; // reference has no batch for this team
   if(data.size()>=size_t(l.capacity)){rejected_tick=next;return reject(rs,"capacity");}
   const V p(u.previous.x,u.previous.y),q(u.position.x,u.position.y);
   if(!p.is_finite()||!q.is_finite()){rejected_tick=next;return reject(rs,"motion");}
   const float scale=(u.radius+1.5f)/18.f,foot=u.role==IndependentBattle::Giant?33.f:u.role==IndependentBattle::Skeleton?10.f:12.f;
   const bool long_effect=u.visual_patient>=0||u.healing_active||u.special_action!=0||s.clock-u.priest_escape_at<.35f;
   data.push_back({p.x,p.y,q.x,q.y,scale,scale*.49f,foot,long_effect?1.f:0.f});
  }
  for(int team=0;team<2;++team){
   auto& l=layers[team];const auto& data=rows[team];
   const int previous_count=l.rows;l.rows=int(data.size());if(!l.item.is_valid())continue;
   if(previous_count!=l.rows)rs->multimesh_set_visible_instances(l.mm,l.rows);
   if(!l.rows){if(l.visible){rs->canvas_item_set_visible(l.item,false);l.visible=false;}continue;}
   if(l.state.is_valid()&&l.rows<=256&&l.previous.size()==data.size()&&std::memcmp(l.previous.data(),data.data(),data.size()*sizeof(data[0]))==0){++reuses;continue;}
   const int old=l.height;
   if(l.height<l.rows){l.height=1;while(l.height<l.rows)l.height*=2;}
   PackedByteArray packed;
   if(packed.resize(int64_t(l.height)*32)!=OK){rejected_tick=next;return reject(rs,"allocation");}
   auto* dst=packed.ptrw();std::memset(dst,0,packed.size());std::memcpy(dst,data.data(),data.size()*sizeof(data[0]));
   Ref<Image> image=Image::create_from_data(2,l.height,false,Image::FORMAT_RGBAF,packed);
   if(image.is_null()||image->is_empty()){rejected_tick=next;return reject(rs,"image");}
   if(!l.state.is_valid()||old!=l.height){
    RID next_state=rs->texture_2d_create(image);if(!next_state.is_valid()){rejected_tick=next;return reject(rs,"texture");}
    rs->material_set_param(l.material,StringName("state_rows"),next_state);
    if(l.state.is_valid())rs->free_rid(l.state);l.state=next_state;
   }else rs->texture_2d_update(l.state,image,0);
   if(l.rows<=256)l.previous=data;else l.previous.clear();
   ++uploads;bytes+=packed.size();
  }
  tick=next;clock=s.clock;++builds;error="";return true;
 }
 bool present(RenderingServer* rs,const IndependentBattle::Snapshot& s,int64_t stage,RID root,const Array& assets,const int* caps,Rect2 bounds,double fraction,Rect2 view){
  if(!std::isfinite(fraction)||!view.is_finite()||stage<=0)return reject(rs,"frame");
  if(!initialize(rs,root,assets,caps,bounds,stage))return reject(rs,"owner");
  if(!publish(rs,s))return false;
  auto pack=[](Rect2 r){const auto e=r.get_end();return Vector4(r.position.x,r.position.y,e.x,e.y);};
  for(auto& l:layers)if(l.rows>0){
   static const StringName fraction_key("fraction"),cull_key("cull_view"),body_key("body_bounds"),effect_key("effect_bounds");
   const double f=std::clamp(fraction,0.0,1.0);
   if(!l.fraction_valid||l.last_fraction!=f){rs->material_set_param(l.material,fraction_key,f);l.last_fraction=f;l.fraction_valid=true;}
   if(!l.view_valid||l.last_view!=view){
    rs->material_set_param(l.material,cull_key,view.has_area());
    rs->material_set_param(l.material,body_key,pack(view.grow(160.f)));
    rs->material_set_param(l.material,effect_key,pack(view.grow(460.f)));
    l.last_view=view;l.view_valid=true;
   }
   if(!l.visible){rs->canvas_item_set_visible(l.item,true);l.visible=true;}
  }
  ++frames;error="";return true;
 }
 Dictionary statistics()const{
  Dictionary d;d["tick"]=tick;d["epoch"]=epoch;d["rows"]=layers[0].rows+layers[1].rows;
  d["allies"]=layers[0].rows;d["enemies"]=layers[1].rows;d["builds"]=int64_t(builds);d["uploads"]=int64_t(uploads);d["bytes"]=int64_t(bytes);d["reuses"]=int64_t(reuses);d["frames"]=int64_t(frames);d["rejections"]=int64_t(rejections);d["error"]=error;return d;
 }
};
}
