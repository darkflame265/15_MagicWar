#pragma once
#include "campaign_director.hpp"
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <queue>

class CampaignResidentWorld : public godot::RefCounted {
 GDCLASS(CampaignResidentWorld,godot::RefCounted)
 using V=godot::Vector2;
 using P2=godot::PackedVector2Array;
 using P4=godot::PackedVector4Array;
 using I=godot::PackedInt32Array;
 // Stable slots for the lifetime of one battle. Kinematics are native
 // between ordinary steps; authoritative campaign contact may patch them.
 std::vector<V> positions,velocities;
 std::vector<uint8_t> initialized;
 std::vector<double> deadlines;
 std::vector<uint32_t> versions;
 std::vector<uint8_t> ready;
 struct Event{double at;int slot;uint32_t version;bool operator>(const Event&b)const{return at>b.at;}};
 std::priority_queue<Event,std::vector<Event>,std::greater<Event>> events;
 int64_t steps=0,members=0,patches=0,stationary=0,timer_updates=0,timer_wakes=0,plans=0,plan_members=0;
 void grow(int n){
  if(n<=int(positions.size()))return;
  positions.resize(n);velocities.resize(n);initialized.resize(n,0);
  deadlines.resize(n,-std::numeric_limits<double>::infinity());versions.resize(n,0);ready.resize(n,1);
 }
protected:
 static void _bind_methods(){
  using namespace godot;
  ClassDB::bind_method(D_METHOD("step","slots","patch_slots","patch_pose","requests","separation","timer_slots","timer_values","delta","clock"),&CampaignResidentWorld::step);
  ClassDB::bind_method(D_METHOD("plan_snapshot","positions","meta","bounds"),&CampaignResidentWorld::plan_snapshot);
  ClassDB::bind_method(D_METHOD("statistics"),&CampaignResidentWorld::statistics);
  ClassDB::bind_method(D_METHOD("clear"),&CampaignResidentWorld::clear);
 }
public:
 void clear(){positions.clear();velocities.clear();initialized.clear();deadlines.clear();versions.clear();ready.clear();events={};steps=members=patches=stationary=timer_updates=timer_wakes=plans=plan_members=0;}
 I plan_snapshot(const P2&p,const P4&m,godot::Rect2 bounds){
  ++plans;plan_members+=p.size();return CampaignDirector::plan(p,m,bounds);
 }
 // Validate everything before mutating. Invalid input leaves the previous
 // state intact, so the caller can fall back without losing a movement tick.
 godot::Array step(const I&slots,const I&patch_slots,const P4&patch_pose,const P4&requests,const P2&separation,
                  const I&timer_slots,const godot::PackedFloat64Array&timer_values,double dt,double clock){
  using namespace godot;
  Array ret;int n=slots.size(),limit=positions.size();
  if(requests.size()!=n||separation.size()!=n||patch_slots.size()!=patch_pose.size()||timer_slots.size()!=timer_values.size()||!std::isfinite(dt)||dt<=0||dt>.1||!std::isfinite(clock))return ret;
  for(int i:patch_slots){if(i<0||i>=20000)return ret;limit=std::max(limit,i+1);}
  for(int i:slots)if(i<0||i>=limit)return ret;
  for(int i:timer_slots)if(i<0||i>=limit)return ret;
  // Reject missing initialization, duplicate requests and nonfinite poses.
  std::vector<uint8_t> seen(limit,0);
  for(int i=0;i<patch_slots.size();++i){if(!patch_pose[i].is_finite())return ret;seen[patch_slots[i]]=1;}
  for(int i=0;i<n;++i){int k=slots[i];if(seen[k]&2)return ret;if(!(seen[k]&1)&&(k>=int(initialized.size())||!initialized[k]))return ret;seen[k]|=2;if(!requests[i].is_finite()||!separation[i].is_finite())return ret;}
  for(double value:timer_values)if(std::isnan(value))return ret;
  grow(limit);
  for(int i=0;i<patch_slots.size();++i){int k=patch_slots[i];auto v=patch_pose[i];positions[k]={v.x,v.y};velocities[k]={v.z,v.w};initialized[k]=1;}
  patches+=patch_slots.size();
  for(int i=0;i<timer_slots.size();++i){
   int k=timer_slots[i];double t=timer_values[i];deadlines[k]=t;auto v=++versions[k];ready[k]=t<=clock;
   if(!ready[k]&&std::isfinite(t))events.push({t,k,v});
   ++timer_updates;
  }
  while(!events.empty()&&events.top().at<=clock){
   auto ev=events.top();events.pop();
   if(versions[ev.slot]==ev.version){ready[ev.slot]=1;++timer_wakes;}
  }
  P4 result;I flags;result.resize(n);flags.resize(n);
  auto*out=result.ptrw();auto*bits=flags.ptrw();
  for(int i=0;i<n;++i){
   int k=slots[i];auto r=requests[i];const auto s=separation[i];
   V& p=positions[k];V& v=velocities[k];V offset=V(r.x,r.y)-p;
   if(offset==V()&&s==V()&&v==V()){++stationary;}
   else{
    double speed=std::max(0.0,double(r.z));V desired=offset.normalized()*speed*std::clamp(double(offset.length())/21.,0.,1.);
    if(r.w>0&&s.length_squared()>1600.f){double inward=desired.dot(s);if(inward<0)desired-=s*(inward/s.length_squared());}
    desired+=s;v=v.move_toward(desired.limit_length(speed+25.),1150.*dt);p+=v*dt;
   }
   out[i]=Vector4(v.x,v.y,p.x,p.y);bits[i]=ready[k]?1:0;
  }
  ++steps;members+=n;
  ret.push_back(result);ret.push_back(flags);return ret;
 }
 godot::Dictionary statistics()const{
  godot::Dictionary d;d["slots"]=int64_t(positions.size());d["steps"]=steps;d["members"]=members;d["pose_patches"]=patches;d["stationary_skips"]=stationary;d["timer_updates"]=timer_updates;d["timer_wakes"]=timer_wakes;d["pending_timers"]=int64_t(events.size());d["plans"]=plans;d["plan_members"]=plan_members;return d;
 }
};
