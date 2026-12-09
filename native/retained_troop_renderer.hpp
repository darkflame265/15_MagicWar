#pragma once
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/classes/rendering_server.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_int64_array.hpp>
#include <godot_cpp/variant/packed_vector2_array.hpp>
#include <godot_cpp/variant/packed_vector4_array.hpp>
#include <godot_cpp/variant/packed_color_array.hpp>
#include <unordered_map>
#include <cstdint>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include "skeleton_render_kernel.hpp"

class RetainedTroopRenderer : public godot::RefCounted {
 GDCLASS(RetainedTroopRenderer,godot::RefCounted)
 using RID=godot::RID;
 struct Entry {
  RID item,parent,texture;
  godot::Rect2 body,region;
  godot::Transform2D transform;
  godot::Color ink;
  int draw_index=-1;
  uint64_t touched=0;
  bool visible=false, initialized=false;
  double pose_clock=-std::numeric_limits<double>::infinity(),swing=0,strike=0;
  godot::Vector2 facing;
  int formation=-1;
  bool moving=false,pose_valid=false;
  godot::Transform2D local_pose;
  godot::Rect2 local_region;
  godot::Vector2 previous,current,local_origin;
  godot::Transform2D interpolation_pose;
 };
 std::unordered_map<int64_t,Entry> entries;
 uint64_t frame=0;
 int64_t creates=0,command_updates=0,transforms=0,reparents=0,visible=0,submits=0,hide_count=0,native_pose_updates=0,native_pose_reuses=0,interpolation_frames=0;
protected:
 static void _bind_methods(){
  using namespace godot;
  ClassDB::bind_method(D_METHOD("submit","ids","parents","textures","rects","regions","axes","origins","colors","facings","animation","clock","previous","current","fraction"),&RetainedTroopRenderer::submit);
  ClassDB::bind_method(D_METHOD("interpolate","fraction"),&RetainedTroopRenderer::interpolate);
  ClassDB::bind_method(D_METHOD("skeleton_pose_packet","facing","moving","formation","swing","strike","clock"),&RetainedTroopRenderer::skeleton_pose_packet);
  ClassDB::bind_method(D_METHOD("clear"),&RetainedTroopRenderer::clear);
  ClassDB::bind_method(D_METHOD("statistics"),&RetainedTroopRenderer::statistics);
 }
public:
 ~RetainedTroopRenderer(){clear();}
 void clear(){
  auto *rs=godot::RenderingServer::get_singleton();
  if(rs)for(auto &pair:entries)if(pair.second.item.is_valid())rs->free_rid(pair.second.item);
  entries.clear();frame=0;creates=command_updates=transforms=reparents=visible=submits=hide_count=native_pose_updates=native_pose_reuses=interpolation_frames=0;
 }
 // Main-thread only. Parent RIDs represent ordered GDScript fallback runs.
 // Draw commands are retained until a source cell/texture/body/tint changes.
 // Every packet uses the exact original texture, clip_uv and transform.
 bool submit(const godot::PackedInt64Array &ids,const godot::Array &parents,const godot::Array &textures,
  const godot::PackedVector4Array &rects,const godot::PackedVector4Array &regions,
  const godot::PackedVector4Array &axes,const godot::PackedVector2Array &origins,const godot::PackedColorArray &colors,
  const godot::PackedVector2Array &facings,const godot::PackedFloat64Array &animation,double clock,
  const godot::PackedVector2Array &previous,const godot::PackedVector2Array &current,double fraction){
  using namespace godot;
  auto *rs=RenderingServer::get_singleton();const int n=ids.size();
  if(!rs||parents.size()!=n||textures.size()!=n||rects.size()!=n||regions.size()!=n||axes.size()!=n||origins.size()!=n||colors.size()!=n||facings.size()!=n||animation.size()!=n*5||previous.size()!=n||current.size()!=n)return false;
  for(int i=0;i<n;++i){const RID parent=parents[i],texture=textures[i];if(!parent.is_valid()||!texture.is_valid())return false;}
  ++frame;++submits;visible=0;
  const auto *key=ids.ptr();const auto *body_data=rects.ptr();const auto *cell_data=regions.ptr();
  const auto *axis=axes.ptr();const auto *origin=origins.ptr();const auto *ink=colors.ptr();
  const auto *face=facings.ptr();const auto *anim=animation.ptr();
  for(int i=0;i<n;++i){
   const RID parent=parents[i],texture=textures[i];
   if(!parent.is_valid()||!texture.is_valid())continue;
   auto &e=entries[key[i]];
   if(!e.item.is_valid()){e.item=rs->canvas_item_create();++creates;}
   if(e.parent!=parent){rs->canvas_item_set_parent(e.item,parent);e.parent=parent;++reparents;}
   if(e.draw_index!=i){rs->canvas_item_set_draw_index(e.item,i);e.draw_index=i;}
   const auto b=body_data[i],c=cell_data[i],a=axis[i];
   const Rect2 body(b.x,b.y,b.z,b.w);
   Rect2 region(c.x,c.y,c.z,c.w);
   Transform2D pose(Vector2(a.x,a.y),Vector2(a.z,a.w),origin[i]);
   if(anim[i*5]>0){
    const auto facing=face[i];const double swing=anim[i*5+1],strike=anim[i*5+2];
    const int formation=int(anim[i*5+3]);const bool moving=anim[i*5+4]>0;
    if(!e.pose_valid||e.pose_clock!=clock||e.facing!=facing||e.swing!=swing||e.strike!=strike||e.formation!=formation||e.moving!=moving){
     const auto p=SkeletonRenderKernel::pose(facing,moving,formation,swing,strike,clock);
     e.local_pose=Transform2D(p.rotation,Vector2(p.mirror,1),0,p.offset);
     e.local_region=Rect2(p.column*128,p.row*128,128,128);
     e.pose_valid=true;e.pose_clock=clock;e.facing=facing;e.swing=swing;e.strike=strike;e.formation=formation;e.moving=moving;
     ++native_pose_updates;
    }else ++native_pose_reuses;
    pose=e.local_pose;pose.set_origin(origin[i]+pose.get_origin());region=e.local_region;
   }
   e.previous=previous[i];e.current=current[i];
   const auto base=e.previous.lerp(e.current,fraction);
   e.interpolation_pose=pose;
   e.local_origin=anim[i*5]>0?e.local_pose.get_origin():pose.get_origin()-base;
   if(!e.initialized||e.texture!=texture||e.body!=body||e.region!=region||e.ink!=ink[i]){
    rs->canvas_item_clear(e.item);
    rs->canvas_item_add_texture_rect_region(e.item,body,texture,region,ink[i],false,true);
    e.texture=texture;e.body=body;e.region=region;e.ink=ink[i];++command_updates;
   }
   if(!e.initialized||e.transform!=pose){rs->canvas_item_set_transform(e.item,pose);e.transform=pose;++transforms;}
   if(!e.visible){rs->canvas_item_set_visible(e.item,true);e.visible=true;}
   e.initialized=true;e.touched=frame;++visible;
  }
  for(auto it=entries.begin();it!=entries.end();){
   auto &e=it->second;
   if(e.touched!=frame&&e.visible){rs->canvas_item_set_visible(e.item,false);e.visible=false;++hide_count;}
   // Replenished/dead IDs and offscreen entries cannot leak indefinitely.
   if(frame-e.touched>120){rs->free_rid(e.item);it=entries.erase(it);}else ++it;
  }
  return true;
 }
 // Between physics ticks, the entire retained layer can interpolate in
 // one native call, without repacking sprite commands or animation state.
 bool interpolate(double fraction){
  auto *rs=godot::RenderingServer::get_singleton();if(!rs||frame==0)return false;
  ++interpolation_frames;
  for(auto &pair:entries){
   auto &e=pair.second;if(!e.visible||e.touched!=frame)continue;
   auto pose=e.interpolation_pose;
   pose.set_origin(e.previous.lerp(e.current,fraction)+e.local_origin);
   if(e.transform!=pose){rs->canvas_item_set_transform(e.item,pose);e.transform=pose;++transforms;}
  }
  return true;
 }
 godot::Array skeleton_pose_packet(godot::Vector2 facing,bool moving,int formation,double swing,double strike,double clock) const{
  using namespace godot;
  const auto p=SkeletonRenderKernel::pose(facing,moving,formation,swing,strike,clock);
  Array result;result.append(Transform2D(p.rotation,Vector2(p.mirror,1),0,p.offset));
  result.append(Rect2(p.column*128,p.row*128,128,128));return result;
 }
 godot::Dictionary statistics() const {
  godot::Dictionary d;d["created"]=creates;d["command_updates"]=command_updates;d["transforms"]=transforms;
  d["reparents"]=reparents;d["visible"]=visible;d["submits"]=submits;d["hidden"]=hide_count;
  d["resident"]=int64_t(entries.size());d["native_pose_updates"]=native_pose_updates;d["native_pose_reuses"]=native_pose_reuses;d["interpolation_frames"]=interpolation_frames;return d;
 }
};
