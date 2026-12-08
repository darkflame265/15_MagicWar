#pragma once
#include "troop_pose_kernel.hpp"
#include "skeleton_runtime.hpp"
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/classes/rendering_server.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_int64_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_vector2_array.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <godot_cpp/variant/packed_color_array.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <unordered_map>
#include <vector>

class UnifiedTroopRenderer : public godot::RefCounted {
 GDCLASS(UnifiedTroopRenderer,godot::RefCounted)
 using V=godot::Vector2;using RID=godot::RID;using Input=TroopPoseKernel::Input<V>;
 using Frame=TroopPoseKernel::Frame<V>;
 struct Slot{
  RID item,parent,texture;
  godot::Rect2 body,region;godot::Transform2D pose;godot::Color color;
  Input data;Frame frame;int order_index=0;bool touched=false,visible=false,initialized=false,batched=false;
 };
 std::unordered_map<int64_t,Slot> slots;
 std::vector<Slot*> ordered;
 RID textures[9];V sizes[9];double clock=0;
 godot::Ref<SkeletonRuntime> skeleton_source;
 int64_t direct_pose_reads=0,direct_pose_fallbacks=0,direct_body_reads=0;
 int64_t syncs=0,frames=0,created=0,reparents=0,commands=0,transforms=0,pose_updates=0,batches=0,batch_sprites=0,visible=0,failures=0;
 static godot::Rect2 body(const Frame&f){return f.atlas==0?godot::Rect2(-20.5,-25,41,41):godot::Rect2(-27,-27,54,54);}
 static godot::Rect2 cell(const Frame&f){return godot::Rect2(f.column*128,f.row*128,128,128);}
 static godot::Transform2D transform(const Frame&f){return godot::Transform2D(f.rotation,V(f.mirror,1),0,f.point);}
 static godot::Color ink(const Frame&f){return godot::Color(f.brightness,f.brightness,f.brightness);}
 void show(Slot&s,bool value){if(s.visible!=value){godot::RenderingServer::get_singleton()->canvas_item_set_visible(s.item,value);s.visible=value;}}
 void draw_one(Slot&s){
  using namespace godot;auto *rs=RenderingServer::get_singleton();
  const auto &f=s.frame;const auto b=body(f),c=cell(f);const auto t=transform(f);const auto col=ink(f);const auto texture=textures[f.atlas];
  if(!s.initialized||s.batched||s.texture!=texture||s.body!=b||s.region!=c||s.color!=col){
   rs->canvas_item_clear(s.item);rs->canvas_item_add_texture_rect_region(s.item,b,texture,c,col,false,true);
   s.texture=texture;s.body=b;s.region=c;s.color=col;++commands;
  }
  if(!s.initialized||s.batched||s.pose!=t){rs->canvas_item_set_transform(s.item,t);s.pose=t;++transforms;}
  s.initialized=true;s.batched=false;show(s,true);
 }
 bool can_batch(const Slot&s)const{return (s.data.flags&TroopPoseKernel::BATCHABLE)&&s.frame.brightness<=1.0;}
 void draw_batch(size_t first,size_t end){
  using namespace godot;auto*rs=RenderingServer::get_singleton();auto &s=*ordered[first];const int n=int(end-first);
  const int atlas=s.frame.atlas;const V size=sizes[atlas];PackedVector2Array vertices,uv;PackedInt32Array indices;PackedColorArray colors;
  vertices.resize(n*4);uv.resize(n*4);indices.resize(n*6);colors.resize(n*4);for(int i=0;i<n*4;++i)colors.set(i,Color(1,1,1,1));
  auto *v=vertices.ptrw(),*u=uv.ptrw();auto *ix=indices.ptrw();
  for(int i=0;i<n;++i){
   auto &q=*ordered[first+i];const auto b=body(q.frame),r=cell(q.frame);const auto t=transform(q.frame);
   const int k=i*4,j=i*6;v[k]=t.xform(b.position);v[k+1]=t.xform(V(b.get_end().x,b.position.y));v[k+2]=t.xform(b.get_end());v[k+3]=t.xform(V(b.position.x,b.get_end().y));
   const V lo=(r.position+V(.5,.5))/size,hi=(r.get_end()-V(.5,.5))/size;
   u[k]=lo;u[k+1]=V(hi.x,lo.y);u[k+2]=hi;u[k+3]=V(lo.x,hi.y);
   ix[j]=k;ix[j+1]=k+1;ix[j+2]=k+2;ix[j+3]=k;ix[j+4]=k+2;ix[j+5]=k+3;
   if(i>0)show(q,false);
  }
  rs->canvas_item_clear(s.item);rs->canvas_item_set_transform(s.item,Transform2D());
  rs->canvas_item_add_triangle_array(s.item,indices,vertices,colors,uv,PackedInt32Array(),PackedFloat32Array(),textures[atlas]);
  s.batched=true;s.initialized=false;show(s,true);++commands;++batches;batch_sprites+=n;
 }
protected:
 static void _bind_methods(){
  using namespace godot;
  ClassDB::bind_method(D_METHOD("configure","textures","sizes"),&UnifiedTroopRenderer::configure);
  ClassDB::bind_method(D_METHOD("set_skeleton_source","source"),&UnifiedTroopRenderer::set_skeleton_source);
  ClassDB::bind_method(D_METHOD("sync","ids","parents","previous","current","velocity","front","locked","target","hit_direction","meta","flags","clock"),&UnifiedTroopRenderer::sync);
  ClassDB::bind_method(D_METHOD("render","fraction","now","batch"),&UnifiedTroopRenderer::render);
  ClassDB::bind_method(D_METHOD("pose_packet","index"),&UnifiedTroopRenderer::pose_packet);
  ClassDB::bind_method(D_METHOD("statistics"),&UnifiedTroopRenderer::statistics);
  ClassDB::bind_method(D_METHOD("clear"),&UnifiedTroopRenderer::clear);
 }
public:
 ~UnifiedTroopRenderer(){clear();}
 void set_skeleton_source(const godot::Ref<SkeletonRuntime>&source){skeleton_source=source;}
 bool configure(const godot::Array& rid,const godot::PackedVector2Array&size){
  if(rid.size()!=9||size.size()!=9)return false;
  for(int i=0;i<9;++i){RID r=rid[i];if(!r.is_valid()||size[i].x<=0||size[i].y<=0)return false;textures[i]=r;sizes[i]=size[i];}return true;
 }
 void clear(){
  auto*rs=godot::RenderingServer::get_singleton();if(rs)for(auto&it:slots)if(it.second.item.is_valid())rs->free_rid(it.second.item);
  ordered.clear();slots.clear();
 }
 bool sync(const godot::PackedInt64Array& ids,const godot::Array& parents,
  const godot::PackedVector2Array& previous,const godot::PackedVector2Array& current,const godot::PackedVector2Array& velocity,
  const godot::PackedVector2Array& front,const godot::PackedVector2Array& locked,const godot::PackedVector2Array& target,
  const godot::PackedVector2Array& hit_direction,const godot::PackedFloat64Array& meta,const godot::PackedInt32Array& flags,double tick){
  auto*rs=godot::RenderingServer::get_singleton();const int n=ids.size();
  if(!rs||parents.size()!=n||previous.size()!=n||current.size()!=n||velocity.size()!=n||front.size()!=n||locked.size()!=n||target.size()!=n||hit_direction.size()!=n||meta.size()!=n*10||flags.size()!=n){++failures;return false;}
  for(int i=0;i<n;++i){RID parent=parents[i];const int role=int(meta[i*10]);if(!parent.is_valid()||!(role==0||role==1||role==2||role==3||role==6)){++failures;return false;}}
  clock=tick;++syncs;ordered.clear();ordered.reserve(n);
  for(auto&it:slots)it.second.touched=false;
  for(int i=0;i<n;++i){
   auto&s=slots[ids[i]];const RID parent=parents[i];
   if(!s.item.is_valid()){s.item=rs->canvas_item_create();rs->canvas_item_set_visible(s.item,false);++created;}
   if(s.parent!=parent){if(s.parent.is_valid())++reparents;rs->canvas_item_set_parent(s.item,parent);s.parent=parent;}
   auto &d=s.data;d.previous=previous[i];d.current=current[i];d.velocity=velocity[i];d.front=front[i];d.locked=locked[i];d.target=target[i];d.hit_direction=hit_direction[i];
   const double*m=meta.ptr()+i*10;d.role=int(m[0]);d.team=int(m[1]);d.formation=int(m[2]);d.squad=int(m[3]);d.hit_at=m[4];d.swing=m[5];d.strike=m[6];d.pull=m[7];d.recoil=m[8];d.flags=flags[i];s.order_index=int(m[9]);
   if(d.role==6&&skeleton_source.is_valid()){
    if(d.flags&512){
     V prev,cur,vel,face;double swing,strike;
     // The script has validated the brain revision. The live body fields
     // remain an independent guard against post-AI external movement.
     if(!skeleton_source->pose(ids[i],tick,prev,cur,vel,face,swing,strike)){++failures;return false;}
     d.front=face;d.swing=swing;d.strike=strike;++direct_pose_reads;
     if(prev==d.previous&&cur==d.current&&vel==d.velocity){d.previous=prev;d.current=cur;d.velocity=vel;++direct_body_reads;}
    }else ++direct_pose_fallbacks;
   }
   s.touched=true;ordered.push_back(&s);
  }
  for(auto&it:slots)if(!it.second.touched)show(it.second,false);
  return true;
 }
 bool render(double fraction,double now,bool batch){
  if(!godot::RenderingServer::get_singleton())return false;
  ++frames;visible=ordered.size();pose_updates+=ordered.size();
  for(auto*s:ordered)s->frame=TroopPoseKernel::evaluate(s->data,clock,now,fraction);
  for(size_t i=0;i<ordered.size();){
   size_t end=i+1;
   if(batch&&can_batch(*ordered[i]))while(end<ordered.size()&&can_batch(*ordered[end])&&ordered[end]->frame.atlas==ordered[i]->frame.atlas&&ordered[end]->order_index==ordered[end-1]->order_index+1)++end;
   if(end-i>=4){draw_batch(i,end);i=end;}else{draw_one(*ordered[i]);++i;}
  }
  return true;
 }
 godot::Array pose_packet(int index)const{
  godot::Array r;if(index<0||size_t(index)>=ordered.size())return r;const auto&f=ordered[index]->frame;
  r.append(f.atlas);r.append(body(f));r.append(cell(f));r.append(transform(f));r.append(ink(f));return r;
 }
 godot::Dictionary statistics()const{
  godot::Dictionary d;d["submits"]=syncs;d["render_frames"]=frames;d["created"]=created;d["resident"]=int64_t(slots.size());d["reparents"]=reparents;
  d["command_updates"]=commands;d["transforms"]=transforms;d["native_pose_updates"]=pose_updates;d["visible"]=visible;d["batch_draws"]=batches;d["batch_sprites"]=batch_sprites;d["submit_failures"]=failures;d["direct_pose_reads"]=direct_pose_reads;d["direct_pose_fallbacks"]=direct_pose_fallbacks;d["direct_body_reads"]=direct_body_reads;return d;
 }
};
