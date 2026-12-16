#pragma once
// Resident HP/cooldown layer; reuses exact approved InfoGpu style geometry.
// Snapshot traversal, style tessellation and motion upload only on new ticks.
// No combat or RenderWork reference-path changes.
#include "info_gpu_batch.hpp"
#include "engine7_state_stream.hpp"
namespace Engine7 {
struct InfoResident {
 using V=godot::Vector2;
 InfoGpu::Batch batch;
 godot::RID motion_texture,parent;
 int64_t tick=-1,epoch=-1,rejected_tick=-1,rejected_epoch=-1;
 godot::RID rejected_parent;
 godot::String rejected_error;
 float clock=0;
 int height=0;
 uint64_t builds=0,anchor_uploads=0,anchor_bytes=0,fractions=0,rejections=0;
 godot::String error;
 void release(RenderingServer* rs){
  batch.release(rs);
  if(rs&&motion_texture.is_valid())rs->free_rid(motion_texture);
  *this=InfoResident{};
 }
 void hide(RenderingServer* rs){if(rs&&batch.item.is_valid())rs->canvas_item_set_visible(batch.item,false);}
 bool reject(RenderingServer* rs,const char* why){hide(rs);error=why;++rejections;return false;}
 // Prove that the native rounded offset is invariant over the whole
 // interpolation interval. Same exponent bin => uniform float grid.
 // If the rounded sum grid is no coarser, translation commutes with
 // rounding, except halfway ties on an equal grid.
 static bool stable_offset(float a,float b,float hit){
  if(a==b||hit==0)return true;
  const double lo=std::min(a,b),hi=std::max(a,b);
  const double x=lo+double(hit),y=hi+double(hit);
  if(lo==0||hi==0||x==0||y==0||std::signbit(lo)!=std::signbit(hi)||std::signbit(x)!=std::signbit(y))return false;
  const int e=std::ilogb(std::abs(lo)),f=std::ilogb(std::abs(x));
  if(e<-126||f<-126||std::ilogb(std::abs(hi))!=e||std::ilogb(std::abs(y))!=f||
     std::ilogb(std::abs(double(float(x))))!=f||std::ilogb(std::abs(double(float(y))))!=f||f>e)return false;
  const double grid=std::ldexp(1.0,f-23);
  if(e==f&&std::abs(std::remainder(double(hit),grid))==grid*.5)return false;
  return (float(a+hit)-a)==(float(b+hit)-b);
 }
 bool publish_impl(RenderingServer* rs,const IndependentBattle::Snapshot& s,int64_t stage,godot::RID root){
  if(!s.campaign||stage<=0||s.units.size()>StateStream::MAX_UNITS||!root.is_valid()||!std::isfinite(s.clock))return reject(rs,"input");
  if(parent.is_valid()&&(parent!=root||epoch!=stage))return reject(rs,"owner");
  if(tick==int64_t(s.tick)&&clock==s.clock&&epoch==stage&&parent==root)return true;
  if(tick>int64_t(s.tick))return reject(rs,"stale_tick");
  struct Motion {V previous,current,hit;bool long_effect;};
  std::vector<Motion> rows;rows.reserve(s.units.size());
  batch.resident_shader=true;batch.begin();
  V lo,hi;bool first=true;
  for(size_t i=0;i<s.units.size();++i){
   const auto& u=s.units[i];
   if(!u.active||u.hp<=0||u.deployment_pending||u.role==IndependentBattle::Traveler||u.role==IndependentBattle::BossProxy)continue;
   const auto health=CampaignUnitFx::prepare_health(u,s.clock);
   const auto cooldown=CampaignUnitFx::prepare_cooldown(u,s.clock);
   if(!health.visible&&!cooldown.kind)continue;
   const V previous(u.previous.x,u.previous.y),current(u.position.x,u.position.y);
   const V hit=V(u.hit_direction.x,u.hit_direction.y)*float(std::clamp(1.0-(s.clock-u.hit)/.12,0.0,1.0)*(u.guarded?2.0:5.0));
   if(!previous.is_finite()||!current.is_finite()||!hit.is_finite())return reject(rs,"motion");
   // Native local geometry uses (point+hit)-point. If both layers are
   // visible and a moving hit changes this rounded offset, a single
   // pre-tessellated style cannot represent all fractions. Fail closed.
   if(health.visible&&cooldown.kind&&(!stable_offset(previous.x,current.x,hit.x)||!stable_offset(previous.y,current.y,hit.y)))return reject(rs,"moving_combined_hit_offset");
   const V offset=health.visible&&cooldown.kind?(previous+hit)-previous:V();
   batch.add(health,cooldown,offset,V(),i);
   rows.push_back({previous,current,health.visible?V():hit,u.visual_patient>=0||u.healing_active||u.special_action!=0||s.clock-u.priest_escape_at<.35f});
   if(first){lo=previous.min(current);hi=previous.max(current);first=false;}
   else{lo=lo.min(previous).min(current);hi=hi.max(previous).max(current);}
  }
  // Empty tick hides existing layer but retains allocations.
  if(rows.empty()){
   hide(rs);batch.hide(rs);parent=root;epoch=stage;tick=int64_t(s.tick);clock=s.clock;++builds;error="";return true;
  }
  if(batch.styles.size()>InfoGpu::Batch::MAX_STYLES)return reject(rs,"style_budget");
  RenderWork::Server server{rs,nullptr};
  if(!batch.submit(&server,root))return reject(rs,"geometry");
  if(height<int(rows.size())){height=1;while(height<int(rows.size()))height*=2;}
  godot::PackedByteArray bytes;
  if(bytes.resize(int64_t(height)*32)!=OK)return reject(rs,"allocation");
  auto* dst=bytes.ptrw();std::memset(dst,0,bytes.size());
  auto* out=reinterpret_cast<float*>(dst);
  for(size_t i=0;i<rows.size();++i){
   const auto& m=rows[i];
   for(float v:{m.previous.x,m.previous.y,m.current.x,m.current.y,m.hit.x,m.hit.y,m.long_effect?1.f:0.f,float(batch.entries[i].style)})*out++=v;
  }
  godot::Ref<godot::Image> image=godot::Image::create_from_data(2,height,false,godot::Image::FORMAT_RGBAF,bytes);
  if(image.is_null()||image->is_empty())return reject(rs,"image");
  // Fixed-height updates; only allocate on growth.
  if(!motion_texture.is_valid()||motion_height!=height){
   const auto next=rs->texture_2d_create(image);if(!next.is_valid())return reject(rs,"texture");
   rs->material_set_param(batch.material,godot::StringName("motion_rows"),next);
   if(motion_texture.is_valid())rs->free_rid(motion_texture);
   motion_texture=next;motion_height=height;
  }else rs->texture_2d_update(motion_texture,image,0);
  rs->material_set_param(batch.material,godot::StringName("resident_mode"),true);
  rs->canvas_item_set_z_as_relative_to_parent(batch.item,false);
  rs->canvas_item_set_z_index(batch.item,50);
  rs->canvas_item_set_interpolated(batch.item,false);
  const godot::AABB bounds(godot::Vector3(lo.x-100,lo.y-100,-1),godot::Vector3(hi.x-lo.x+200,hi.y-lo.y+200,2));
  rs->multimesh_set_custom_aabb(batch.instances,bounds);
  parent=root;epoch=stage;tick=int64_t(s.tick);clock=s.clock;++builds;++anchor_uploads;anchor_bytes+=bytes.size();error="";return true;
 }
 bool publish(RenderingServer* rs,const IndependentBattle::Snapshot& s,int64_t stage,godot::RID root){
  if(rejected_epoch==stage&&rejected_tick==int64_t(s.tick)&&rejected_parent==root){error=rejected_error;hide(rs);return false;}
  if(publish_impl(rs,s,stage,root)){rejected_tick=-1;rejected_error="";return true;}
  rejected_epoch=stage;rejected_tick=int64_t(s.tick);rejected_parent=root;rejected_error=error;return false;
 }
 int motion_height=0;
 bool present(RenderingServer* rs,const IndependentBattle::Snapshot& s,int64_t stage,godot::RID root,double f,godot::Rect2 view){
  if(!std::isfinite(f)||!view.is_finite())return reject(rs,"frame");
  if(!publish(rs,s,stage,root))return false;
  if(batch.entries.empty()){hide(rs);++fractions;return true;}
  const auto body=view.grow(160.f),effect=view.grow(460.f);
  auto bounds=[](godot::Rect2 r){const auto end=r.get_end();return godot::Vector4(r.position.x,r.position.y,end.x,end.y);};
  rs->material_set_param(batch.material,godot::StringName("fraction"),std::clamp(f,0.0,1.0));
  rs->material_set_param(batch.material,godot::StringName("cull_view"),view.has_area());
  rs->material_set_param(batch.material,godot::StringName("body_bounds"),bounds(body));
  rs->material_set_param(batch.material,godot::StringName("effect_bounds"),bounds(effect));
  rs->canvas_item_set_visible(batch.item,true);++fractions;error="";return true;
 }
 godot::Dictionary statistics()const{
  godot::Dictionary d;d["tick"]=tick;d["epoch"]=epoch;d["builds"]=int64_t(builds);d["anchor_uploads"]=int64_t(anchor_uploads);
  d["anchor_bytes"]=int64_t(anchor_bytes);d["style_uploads"]=int64_t(batch.uploads+batch.background_uploads+batch.arc_uploads);
  d["style_bytes"]=int64_t(batch.texture_bytes+batch.background_bytes+batch.arc_bytes);d["arc_unique"]=batch.arc_unique;d["arc_bytes"]=int64_t(batch.arc_bytes);d["arc_uploads"]=int64_t(batch.arc_uploads);d["arc_reuses"]=int64_t(batch.arc_reuses);d["style_unique"]=batch.unique_styles;d["instance_uploads"]=int64_t(batch.instance_uploads);d["instance_bytes"]=int64_t(batch.instance_bytes);d["fractions"]=int64_t(fractions);d["rows"]=int64_t(batch.entries.size());
  d["rejections"]=int64_t(rejections);d["error"]=error;return d;
 }
};
}
