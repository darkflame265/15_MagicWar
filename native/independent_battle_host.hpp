#pragma once
#include "independent_battle_runner.hpp"
#include "troop_pose_kernel.hpp"
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/classes/rendering_server.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_int64_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_vector2_array.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <godot_cpp/variant/rect2.hpp>
#include <unordered_map>

class IndependentBattleHost : public godot::RefCounted {
 GDCLASS(IndependentBattleHost,godot::RefCounted)
 using V=godot::Vector2;using RID=godot::RID;
 IndependentBattle::Runner runner;
 std::vector<IndependentBattle::Command> commands;
 std::shared_ptr<const IndependentBattle::Snapshot> displayed;
 struct Sprite{RID rid,texture;godot::Rect2 region,body;godot::Transform2D pose;godot::Color color;bool initialized=false,visible=false;};
 std::unordered_map<int64_t,Sprite> sprites;
 RID textures[9],parent,overlay;
 uint64_t frames=0,draw_updates=0,transform_updates=0,events_drained=0;
 bool configured=false;
 static V vec(IndependentBattle::Vec p){return V(p.x,p.y);}
 static IndependentBattle::Vec pure(V p){return {float(p.x),float(p.y)};}
 void free_render(){
  auto*rs=godot::RenderingServer::get_singleton();if(rs){for(auto&it:sprites)if(it.second.rid.is_valid())rs->free_rid(it.second.rid);if(overlay.is_valid())rs->free_rid(overlay);}
  sprites.clear();overlay=RID();parent=RID();configured=false;
 }
protected:
 static void _bind_methods(){
  using namespace godot;
  ClassDB::bind_method(D_METHOD("setup","ids","positions","facings","meta","field","refill","threaded","director"),&IndependentBattleHost::setup,DEFVAL(false));
  ClassDB::bind_method(D_METHOD("configure_render","parent","textures"),&IndependentBattleHost::configure_render);
  ClassDB::bind_method(D_METHOD("configure_terrain","edges","detours","block_attacks","tactical_motion"),&IndependentBattleHost::configure_terrain,DEFVAL(false),DEFVAL(false),DEFVAL(false));
  ClassDB::bind_method(D_METHOD("request_tick"),&IndependentBattleHost::request_tick);
  ClassDB::bind_method(D_METHOD("queue_command","kind","id","amount","direction"),&IndependentBattleHost::queue_command);
  ClassDB::bind_method(D_METHOD("queue_player_shot","origin","direction"),&IndependentBattleHost::queue_player_shot);
  ClassDB::bind_method(D_METHOD("queue_player_body","position","radius"),&IndependentBattleHost::queue_player_body);
  ClassDB::bind_method(D_METHOD("present","fraction","draw_troops"),&IndependentBattleHost::present);
  ClassDB::bind_method(D_METHOD("frame_info"),&IndependentBattleHost::frame_info);
  ClassDB::bind_method(D_METHOD("statistics"),&IndependentBattleHost::statistics);
  ClassDB::bind_method(D_METHOD("shutdown"),&IndependentBattleHost::shutdown);
 }
public:
 ~IndependentBattleHost(){shutdown();}
 bool setup(const godot::PackedInt64Array&ids,const godot::PackedVector2Array&positions,const godot::PackedVector2Array&facings,
  const godot::PackedFloat64Array&meta,godot::Rect2 field,bool refill,bool threaded,bool director){
  const int n=ids.size();if(positions.size()!=n||facings.size()!=n||meta.size()!=n*7)return false;
  std::vector<IndependentBattle::UnitInit> units;units.reserve(n);
  for(int i=0;i<n;++i){
   const double*a=meta.ptr()+i*7;
   units.push_back({ids[i],int(a[0]),int(a[1]),int(a[2]),int(a[3]),a[4]!=0,pure(positions[i]),pure(facings[i]),float(a[5]),float(a[6])});
  }
  commands.clear();displayed.reset();frames=draw_updates=transform_updates=events_drained=0;
  return runner.setup(units,pure(field.position),pure(field.get_end()),refill,threaded,director);
 }
 bool configure_render(RID root,const godot::Array&atlases){
  free_render();auto*rs=godot::RenderingServer::get_singleton();if(!rs||!root.is_valid()||atlases.size()!=9)return false;
  for(int i=0;i<9;++i){RID r=atlases[i];if(!r.is_valid())return false;textures[i]=r;}
  parent=root;overlay=rs->canvas_item_create();rs->canvas_item_set_parent(overlay,parent);rs->canvas_item_set_draw_index(overlay,100000);configured=true;return true;
 }
 bool configure_terrain(const godot::PackedVector2Array& edges,bool enable_detours,bool block_attacks,bool improve_motion){
  if(edges.size()%2!=0)return false;
  std::vector<IndependentBattle::Vec> points;points.reserve(edges.size());
  for(int i=0;i<edges.size();++i){
   if(!edges[i].is_finite())return false;
   points.push_back(pure(edges[i]));
  }
  return runner.configure_terrain(points,enable_detours,block_attacks,improve_motion);
 }
 bool queue_command(int kind,int64_t id,double amount,V direction){
  if(kind<1||kind>3||id<=0||!std::isfinite(amount)||amount<0||!direction.is_finite()||commands.size()>=4096)return false;
  commands.push_back({IndependentBattle::CommandKind(kind),id,float(amount),pure(direction)});return true;
 }
 bool request_tick(){if(!runner.submit(commands))return false;commands.clear();return true;}
 bool queue_player_shot(V origin,V direction){
  if(!origin.is_finite()||!direction.is_finite()||direction==V()||commands.size()>=4096)return false;
  commands.push_back({IndependentBattle::PlayerShot,0,3.f,pure(direction.normalized()),pure(origin)});
  return true;
 }
 bool queue_player_body(V position,double radius){
  if(!position.is_finite()||!std::isfinite(radius)||radius<=0||radius>256||commands.size()>=4096)return false;
  commands.push_back({IndependentBattle::PlayerBody,0,float(radius),{},pure(position)});
  return true;
 }
 void present(double fraction,bool draw_troops){
  using namespace godot;
  auto next=runner.read();if(!next)return;
  displayed=std::move(next);events_drained+=runner.take_events().size();++frames;
  if(!configured||!draw_troops)return;
  auto*rs=RenderingServer::get_singleton();if(!rs)return;
  const auto&s=*displayed;fraction=std::clamp(fraction,0.0,1.0);
  rs->canvas_item_clear(overlay);
  int index=0;
  for(const auto&u:s.units){
   auto&slot=sprites[u.id];if(!slot.rid.is_valid()){
    slot.rid=rs->canvas_item_create();rs->canvas_item_set_parent(slot.rid,parent);rs->canvas_item_set_draw_index(slot.rid,index);
    rs->canvas_item_set_visible(slot.rid,false);
   }++index;
   const bool visible=u.hp>0&&u.active;
   if(slot.visible!=visible){rs->canvas_item_set_visible(slot.rid,visible);slot.visible=visible;}
   if(!visible)continue;
   TroopPoseKernel::Input<V> d;
   d.previous=vec(u.previous);d.current=vec(u.position);d.velocity=vec(u.velocity);d.front=vec(u.facing);d.locked=d.front;
   d.target=vec(u.aim);d.hit_direction=vec(u.hit_direction);d.role=u.role;d.team=u.team;d.formation=u.formation;d.squad=u.squad;
   d.flags=(u.undead?1:0)|(u.guarded?2:0);
   if(u.fire!=-IndependentBattle::INF)d.flags|=TroopPoseKernel::AIMING;
   if(s.clock<u.ward){d.flags|=TroopPoseKernel::WARD;d.target=d.current+d.front*85;}
   if(u.role==3&&u.heal!=-IndependentBattle::INF){d.flags|=u.undead?TroopPoseKernel::CASTING:TroopPoseKernel::TREATING;if(s.clock>=u.heal)d.flags|=TroopPoseKernel::HEAL;d.target=d.front;}
   d.hit_at=u.hit;d.swing=u.swing;d.strike=u.strike;d.pull=std::clamp(1.0-(u.fire-s.clock)/.32,0.0,1.0);d.recoil=std::clamp(double(u.flash-s.clock)/.12,0.0,1.0);
   auto f=TroopPoseKernel::evaluate(d,s.clock,s.clock,fraction);
   Rect2 body=f.atlas==0?Rect2(-20.5,-25,41,41):Rect2(-27,-27,54,54);
   Rect2 region(f.column*128,f.row*128,128,128);
   Transform2D t(f.rotation,V(f.mirror,1),0,f.point);Color color(f.brightness,f.brightness,f.brightness);
   RID texture=textures[f.atlas];
   if(!slot.initialized||slot.texture!=texture||slot.body!=body||slot.region!=region||slot.color!=color){
    rs->canvas_item_clear(slot.rid);rs->canvas_item_add_texture_rect_region(slot.rid,body,texture,region,color,false,true);
    slot.texture=texture;slot.body=body;slot.region=region;slot.color=color;++draw_updates;
   }
   if(!slot.initialized||slot.pose!=t){rs->canvas_item_set_transform(slot.rid,t);slot.pose=t;++transform_updates;}slot.initialized=true;
   V point=d.previous.lerp(d.current,fraction);
   if(u.hp<u.max_hp){
    rs->canvas_item_add_rect(overlay,Rect2(point+V(-11.5,-27),V(23,3.5)),Color(.08,.08,.08,.8));
    rs->canvas_item_add_rect(overlay,Rect2(point+V(-11.5,-27),V(23*u.hp/u.max_hp,3.5)),u.team==0?Color(.3,.9,.6):Color(.95,.3,.25));
   }
   if(s.clock<u.ward)rs->canvas_item_add_line(overlay,point+d.front*26+d.front.orthogonal()*35,point+d.front*26-d.front.orthogonal()*35,Color(.3,.7,1,.8),3,true);
  }
  for(const auto&b:s.bullets){V point=vec(b.previous).lerp(vec(b.position),fraction);rs->canvas_item_add_line(overlay,point-vec(b.velocity).normalized()*12,point,b.role==2?Color(.8,.5,1):Color(1,.8,.4),b.role==2?4:2,true);}
 }
 godot::Dictionary frame_info()const{
  godot::Dictionary d;if(!displayed)return d;
  d["clock"]=double(displayed->clock);d["allies"]=displayed->allies;d["enemies"]=displayed->enemies;d["bullets"]=int64_t(displayed->bullets.size());
  d["tick"]=int64_t(displayed->tick);d["player_hp"]=displayed->player_hp;return d;
 }
 godot::Dictionary statistics(){
  auto x=runner.stats();auto s=runner.read();godot::Dictionary d;
  d["accepted"]=int64_t(x.accepted);d["completed"]=int64_t(x.completed);d["backpressure"]=int64_t(x.rejected);d["max_backlog"]=int64_t(x.max_backlog);
  d["compute_us"]=int64_t(x.compute_us);d["compute_max_us"]=int64_t(x.compute_max_us);d["publish_us"]=int64_t(x.publish_us);d["buffer_reallocations"]=int64_t(x.buffer_reallocations);
  d["render_frames"]=int64_t(frames);d["command_updates"]=int64_t(draw_updates);d["transforms"]=int64_t(transform_updates);d["events_drained"]=int64_t(events_drained);
  if(s){d["snapshot_tick"]=int64_t(s->tick);d["checksum"]=godot::String::num_uint64(s->hash);d["candidate_checks"]=int64_t(s->checks);
   d["centralized"]=s->centralized;d["director_updates"]=int64_t(s->director_updates);d["director_cells"]=int64_t(s->director_cells);d["director_commands"]=int64_t(s->director_commands);d["director_us"]=int64_t(s->director_us);
   d["detour_requests"]=int64_t(s->detour_requests);d["detour_found"]=int64_t(s->detour_found);d["detour_us"]=int64_t(s->detour_us);
   d["terrain_projectile_blocks"]=int64_t(s->terrain_projectile_blocks);d["terrain_melee_blocks"]=int64_t(s->terrain_melee_blocks);
   godot::PackedInt64Array counts;for(auto n:s->event_counts)counts.append(int64_t(n));d["event_counts"]=counts;}
  return d;
 }
 void shutdown(){runner.shutdown();displayed.reset();commands.clear();free_render();}
};
