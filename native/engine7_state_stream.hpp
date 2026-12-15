#pragma once
// Experimental read-only presentation stream, no Core/Runner changes.
// Native source candidate: build and GPU parity pending. Not production.
#include "campaign_unit_fx.hpp"
#include <godot_cpp/variant/dictionary.hpp>
#include <unordered_set>
#include <cstring>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/packed_int64_array.hpp>

namespace Engine7 {
using namespace godot;
struct StateStream {
 // Floats per row: body 4 texels, pose 6, info 4, bullet 4, trace 2.
 // Layout is documented alongside the schema-2 consumer. ID arrays are
 // int64 metadata and excluded from payload_bytes (float payload only).
 static constexpr int SCHEMA=2, BODY=16, POSE=24, INFO=16, BULLET=16, TRACE=8;
 static constexpr size_t MAX_UNITS=5000, MAX_BULLETS=20000, MAX_TRACES=20000;
 int64_t tick=-1;
 Dictionary packet;
 uint64_t builds=0,hits=0;
 int64_t epoch=0;
 float clock=0;
 void reset(){++epoch;tick=-1;clock=0;packet=Dictionary();builds=hits=0;}
 static void xy(float*& p,IndependentBattle::Vec v){*p++=v.x;*p++=v.y;}
 static void rgba(float*& p,Color c){*p++=c.r;*p++=c.g;*p++=c.b;*p++=c.a;}
 static bool valid(const PackedFloat32Array& a,int stride=0,int timer_first=0,int timer_last=-1){
  const auto* p=a.ptr();
  for(int64_t i=0;i<a.size();++i){
   const bool timer=stride>0&&i%stride>=timer_first&&i%stride<=timer_last;
   if(std::isnan(p[i])||(!timer&&!std::isfinite(p[i])))return false;
  }
  return true;
 }
 // Dictionary::duplicate alone shares packed-array Variants. Copy each
 // packed buffer at the API boundary so external mutation cannot corrupt
 // the cache. The consumer requests buffers only for a distinct tick.
 template<class Packed> static bool copy_field(const Dictionary& source,Dictionary& target,const char* key){
  const Packed original=source[key];Packed copy;
  if(copy.resize(original.size())!=OK)return false;
  if(original.size()>0)std::memcpy(copy.ptrw(),original.ptr(),size_t(original.size())*sizeof(*original.ptr()));
  target[key]=copy;return true;
 }
 Dictionary copy_packet()const{
  Dictionary out=packet.duplicate();
  for(const char* key:{"ids","bullet_ids"})if(!copy_field<PackedInt64Array>(packet,out,key))return {};
  for(const char* key:{"body","pose","info","bullets","traces"})if(!copy_field<PackedFloat32Array>(packet,out,key))return {};
  return out;
 }
 Dictionary publish(const IndependentBattle::Snapshot& s){
  if(!s.campaign||s.tick>uint64_t(std::numeric_limits<int64_t>::max())||!std::isfinite(s.clock))return {};
  const auto next=int64_t(s.tick);
  if(next==tick){if(s.clock!=clock)return {}; ++hits;return copy_packet();}
  if(next<tick||s.units.size()>MAX_UNITS||s.bullets.size()>MAX_BULLETS||s.traces.size()>MAX_TRACES)return {};
  PackedInt64Array ids,bullet_ids;
  PackedFloat32Array body,pose,info,bullets,traces;
  const auto n=int64_t(s.units.size()),b=int64_t(s.bullets.size()),t=int64_t(s.traces.size());
  if(ids.resize(n)!=OK||bullet_ids.resize(b)!=OK||body.resize(n*BODY)!=OK||pose.resize(n*POSE)!=OK||info.resize(n*INFO)!=OK||bullets.resize(b*BULLET)!=OK||traces.resize(t*TRACE)!=OK)return {};
  auto* id=ids.ptrw();auto* body_out=body.ptrw();auto* pose_out=pose.ptrw();auto* info_out=info.ptrw();
  bool plain=n>0;
  std::unordered_set<int64_t> seen;seen.reserve(size_t(n));
  for(const auto& u:s.units){
   if(u.id<=0||!seen.insert(u.id).second||u.team<0||u.team>1||u.role<0||u.role>10||u.role==IndependentBattle::RetiredSlot5||u.max_hp<=0||u.radius<=0||
      std::abs(int64_t(u.formation))>16777215||std::abs(int64_t(u.squad))>16777215)return {};
   *id++=u.id;
   const int flags=(u.active&&u.hp>0?1:0)|(u.undead?2:0)|(s.clock<u.stun_until?4:0)|(u.deployment_pending?8:0);
   xy(body_out,u.previous);xy(body_out,u.position);xy(body_out,u.velocity);xy(body_out,u.facing);
   for(float x:{u.hp,u.max_hp,float(flags),float(u.role),float(u.team),float(u.formation),float(u.squad),0.f})*body_out++=x;
   const int effects=(u.guarded?1:0)|(u.healing_active?2:0)|(u.special_locked?4:0)|(u.sword_charge_recover?8:0)|(u.mage_barrage?16:0)|(u.mage_locked?32:0)|(u.raise_reserved?64:0)|(u.player_raised?128:0);
   xy(pose_out,u.aim);xy(pose_out,u.hit_direction);
   for(float x:{u.hit,u.swing,u.strike,u.fire,u.flash,u.heal,u.ward,u.ready,u.rise_until,u.stun_until,u.walk_distance,float(effects),float(u.special_action),u.special_progress,u.radius,float(u.visual_patient)})*pose_out++=x;
   xy(pose_out,u.special_axis);xy(pose_out,u.special_origin);
   // Health/cooldown semantics are authoritative existing style rules,
   // not tessellation. No generated geometry in the stream.
   const auto h=CampaignUnitFx::prepare_health(u,s.clock);
   const auto c=CampaignUnitFx::prepare_cooldown(u,s.clock);
   for(float x:{h.visible?1.f:0.f,float(h.size.x),float(h.size.y),h.offset,h.fill_width,h.danger,float(c.kind),c.value})*info_out++=x;
   rgba(info_out,h.ink);rgba(info_out,c.ink);
   plain=plain&&u.role==IndependentBattle::Shield&&!u.undead&&u.active&&!u.deployment_pending&&u.hp==u.max_hp&&(u.facing.x!=0||u.facing.y!=0)&&double(s.clock)-double(u.hit)>=.12;
  }
  auto* bid=bullet_ids.ptrw();auto* bp=bullets.ptrw();
  for(const auto& x:s.bullets){
   // Serial is optional native metadata (ordinary bullets have zero).
   // Preserve source order; it is NOT a unique persistent instance ID.
   if(x.serial>uint64_t(std::numeric_limits<int64_t>::max())||!(x.life>0)||
      (!std::isfinite(x.life)&&!(x.life==IndependentBattle::INF&&x.role==IndependentBattle::Archer&&x.source!=0)))return {};
   *bid++=int64_t(x.serial);
   xy(bp,x.previous);xy(bp,x.position);xy(bp,x.velocity);
   for(float v:{float(x.team),float(x.role),float(x.shell_rank),float(x.mage_kind),x.mage_undead?1.f:0.f,x.source==0?1.f:0.f,x.life,x.sigil?1.f:0.f,0.f,0.f})*bp++=v;
  }
  auto* tp=traces.ptrw();
  for(const auto& x:s.traces){
   xy(tp,x.start);xy(tp,x.end);
   for(float v:{x.until,x.width,float(x.type),0.f})*tp++=v;
  }
  if(!valid(body)||!valid(pose,POSE,4,13)||!valid(info)||!valid(bullets,BULLET,12,12)||!valid(traces))return {};
  Dictionary fresh;
  fresh["schema"]=SCHEMA;fresh["epoch"]=epoch;fresh["tick"]=next;fresh["clock"]=s.clock;fresh["ids"]=ids;fresh["body"]=body;
  fresh["pose"]=pose;fresh["info"]=info;fresh["bullet_ids"]=bullet_ids;fresh["bullets"]=bullets;fresh["traces"]=traces;
  fresh["plain_shields"]=plain;
  fresh["payload_bytes"]=int64_t((body.size()+pose.size()+info.size()+bullets.size()+traces.size())*4);
  packet=fresh;tick=next;clock=s.clock;++builds;return copy_packet();
 }
 Dictionary statistics()const{
  Dictionary d;d["schema"]=SCHEMA;d["builds"]=int64_t(builds);d["hits"]=int64_t(hits);d["tick"]=tick;d["epoch"]=epoch;return d;
 }
};
}
