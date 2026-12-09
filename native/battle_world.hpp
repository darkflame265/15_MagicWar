#pragma once
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_int64_array.hpp>
#include <godot_cpp/variant/packed_vector2_array.hpp>
#include <godot_cpp/variant/packed_vector4_array.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include "battle_world_kernel.hpp"
#include "battle_motion_kernel.hpp"
#include "melee_batch.hpp"
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/rect2.hpp>
#include "army_workers.hpp"
#include "battle_phase_worker.hpp"
#include <chrono>
#include <memory>

class BattleWorld : public godot::RefCounted {
 GDCLASS(BattleWorld,godot::RefCounted)
 using V=godot::Vector2;
 BattleWorldKernel::Team<V> teams[2];
 int64_t phases=0,queries=0,pairs=0,parallel_phases=0,roster_rebuilds=0;
 std::vector<V> motion_positions;
 std::vector<int32_t> motion_eligible;
 int64_t motion_runs=0,motion_members=0;
 int64_t motion_squad_syncs=0,motion_patches=0,async_phases=0,async_wait_usec=0;
 std::unique_ptr<BattlePhaseWorker> phase_worker;
 std::vector<V> async_origins,async_requests;
 std::vector<int32_t> async_result;
 bool async_pending=false;
 void wait_phase(){
  if(!async_pending)return;
  const auto start=std::chrono::steady_clock::now();
  phase_worker->finish();
  async_wait_usec+=std::chrono::duration_cast<std::chrono::microseconds>(std::chrono::steady_clock::now()-start).count();
  async_pending=false;
 }
protected:
 static void _bind_methods(){
  using namespace godot;
  ClassDB::bind_method(D_METHOD("sync_team","team","ids","positions","velocities","state","roles"),&BattleWorld::sync_team);
  ClassDB::bind_method(D_METHOD("plan_targets","enemy_team","origins","requests","workers"),&BattleWorld::plan_targets);
  ClassDB::bind_method(D_METHOD("step_open_run","positions","eligible","origins_velocity","facing","goals","params","travel","first","field","delta","clock"),&BattleWorld::step_open_run);
  ClassDB::bind_method(D_METHOD("begin_plan_targets","enemy_team","origins","requests"),&BattleWorld::begin_plan_targets);
  ClassDB::bind_method(D_METHOD("finish_plan_targets"),&BattleWorld::finish_plan_targets);
  ClassDB::bind_method(D_METHOD("begin_motion_squad","positions","eligible"),&BattleWorld::begin_motion_squad);
  ClassDB::bind_method(D_METHOD("patch_motion_squad","slots","points","eligible"),&BattleWorld::patch_motion_squad);
  ClassDB::bind_method(D_METHOD("step_open_run_cached","velocities","facing","goals","params","travel","first","field","delta","clock"),&BattleWorld::step_open_run_cached);
  ClassDB::bind_method(D_METHOD("statistics"),&BattleWorld::statistics);
  ClassDB::bind_method(D_METHOD("clear"),&BattleWorld::clear);
 }
public:
 ~BattleWorld(){wait_phase();phase_worker.reset();}
 void clear(){wait_phase();for(auto &t:teams)t=BattleWorldKernel::Team<V>();phases=queries=pairs=parallel_phases=roster_rebuilds=0;motion_positions.clear();motion_eligible.clear();motion_runs=motion_members=motion_squad_syncs=motion_patches=async_phases=async_wait_usec=0;}
 bool sync_team(int team,const godot::PackedInt64Array &ids,const godot::PackedVector2Array &p,
  const godot::PackedVector2Array &v,const godot::PackedVector4Array &state,const godot::PackedInt32Array &roles){
  wait_phase();
  if(team<0||team>1)return false;
  auto &t=teams[team];const int n=ids.size();
  if(p.size()!=n||v.size()!=n||state.size()!=n||roles.size()!=n){t.resize(0);t.build_index();return false;}
  bool changed=t.ids.size()!=size_t(n);
  if(!changed)for(int i=0;i<n;++i)if(t.ids[i]!=ids[i]){changed=true;break;}
  if(changed){++roster_rebuilds;++t.revision;}
  t.resize(n);
  const auto *keys=ids.ptr();const auto *positions=p.ptr();const auto *velocities=v.ptr();
  const auto *states=state.ptr();const auto *kinds=roles.ptr();
  for(int i=0;i<n;++i){
   t.ids[i]=keys[i];t.position[i]=positions[i];t.velocity[i]=velocities[i];
   t.radius[i]=states[i].x;t.hp[i]=states[i].y;t.flags[i]=int32_t(states[i].z);t.role[i]=kinds[i];
  }
  t.build_index();
  return true;
 }
 // request.x = mode (0 melee, 1 non-ranged, 2 ranged), request.y = reach.
 // One immutable team phase, no engine objects or gameplay writes on workers.
 godot::PackedInt32Array plan_targets(int enemy_team,const godot::PackedVector2Array &origins,
  const godot::PackedVector2Array &requests,int workers){
  wait_phase();
  godot::PackedInt32Array out;
  if(enemy_team<0||enemy_team>1||origins.size()!=requests.size())return out;
  const auto &t=teams[enemy_team];const int n=origins.size();out.resize(n);
  auto *dst=out.ptrw();const auto *o=origins.ptr();const auto *r=requests.ptr();
  auto compute=[&](int begin,int end){for(int i=begin;i<end;++i)dst[i]=t.choose(o[i],int(r[i].x),r[i].y);};
  ++phases;queries+=n;pairs+=int64_t(n)*t.ids.size();
  if(workers>1&&n>=16&&int64_t(n)*t.ids.size()>=8192){
   ++parallel_phases;ArmyWorkers::instance().parallel(n,workers,compute);
  }else compute(0,n);
  return out;
 }
 // Start target planning on a dedicated persistent thread. The main
 // thread can do squad preparation before the first candidate is consumed.
 // Numeric vectors and team snapshot are immutable until finish.
 bool begin_plan_targets(int enemy_team,const godot::PackedVector2Array &origins,const godot::PackedVector2Array &requests){
  wait_phase();if(enemy_team<0||enemy_team>1||origins.size()!=requests.size())return false;
  const int n=origins.size();async_origins.resize(n);async_requests.resize(n);async_result.resize(n);
  for(int i=0;i<n;++i){async_origins[i]=origins[i];async_requests[i]=requests[i];}
  if(!phase_worker)phase_worker=std::make_unique<BattlePhaseWorker>();
  ++phases;++async_phases;queries+=n;pairs+=int64_t(n)*teams[enemy_team].ids.size();
  async_pending=true;
  phase_worker->start([this,enemy_team,n]{
   const auto&t=teams[enemy_team];for(int i=0;i<n;++i)async_result[i]=t.choose(async_origins[i],int(async_requests[i].x),async_requests[i].y);
  });
  return true;
 }
 godot::PackedInt32Array finish_plan_targets(){
  wait_phase();godot::PackedInt32Array result;result.resize(async_result.size());
  auto*out=result.ptrw();for(size_t i=0;i<async_result.size();++i)out[i]=async_result[i];return result;
 }
 bool begin_motion_squad(const godot::PackedVector2Array &positions,const godot::PackedInt32Array &eligible){
  if(positions.size()!=eligible.size()){motion_positions.clear();motion_eligible.clear();return false;}
  const int n=positions.size();motion_positions.resize(n);motion_eligible.resize(n);
  for(int i=0;i<n;++i){motion_positions[i]=positions[i];motion_eligible[i]=eligible[i];}
  ++motion_squad_syncs;return true;
 }
 bool patch_motion_squad(const godot::PackedInt32Array &slots,const godot::PackedVector2Array &points,const godot::PackedInt32Array &eligible){
  if(slots.size()!=points.size()||slots.size()!=eligible.size())return false;
  for(int i=0;i<slots.size();++i)if(slots[i]<0||size_t(slots[i])>=motion_positions.size())return false;
  for(int i=0;i<slots.size();++i){motion_positions[slots[i]]=points[i];motion_eligible[slots[i]]=eligible[i];}
  motion_patches+=slots.size();return true;
 }
 // Sequential authoritative movement for an entire contiguous run.
 // All numeric results are returned in one packet. GDScript applies the
 // packet only when all members meet the exact open-field safety contract.
 godot::Array step_open_run(const godot::PackedVector2Array &positions,const godot::PackedInt32Array &eligible,
  const godot::PackedVector2Array &velocities,const godot::PackedVector2Array &facings,
  const godot::PackedVector2Array &goals,const godot::PackedVector4Array &params,
  const godot::PackedFloat64Array &travel,int first,godot::Rect2 field,double delta,double clock){
  if(positions.size()!=eligible.size())return {};
  const int n=positions.size();motion_positions.resize(n);motion_eligible.resize(n);
  for(int i=0;i<n;++i){motion_positions[i]=positions[i];motion_eligible[i]=eligible[i];}
  return step_open_run_cached(velocities,facings,goals,params,travel,first,field,delta,clock);
 }
 godot::Array step_open_run_cached(const godot::PackedVector2Array &velocities,const godot::PackedVector2Array &facings,
  const godot::PackedVector2Array &goals,const godot::PackedVector4Array &params,const godot::PackedFloat64Array &travel,
  int first,godot::Rect2 field,double delta,double clock){
  using namespace godot;
  Array result;
  const int n=int(motion_positions.size()),count=goals.size();
  if(motion_eligible.size()!=size_t(n)||velocities.size()!=count||facings.size()!=count||params.size()!=count||
    travel.size()!=count*7||first<0||first+count>n||delta<0)return result;
  for(int i=0;i<count;++i){
   const double inset=std::max(24.0,double(params[i].z));
   if(!motion_eligible[first+i]||field.size.x<=2*(inset+1)||field.size.y<=2*(inset+1)||!goals[i].is_finite())return result;
  }
  PackedVector2Array points,vels,directions,destinations;
  PackedFloat64Array state;
  PackedInt32Array flags;
  points.resize(count);vels.resize(count);directions.resize(count);destinations.resize(count);
  state.resize(count*7);flags.resize(count);
  auto *out=points.ptrw(),*vel=vels.ptrw(),*face=directions.ptrw(),*dest=destinations.ptrw();
  auto *ts=state.ptrw();auto *bits=flags.ptrw();
  for(int i=0;i<count;++i){
   const int slot=first+i;
   const double inset=std::max(24.0,double(params[i].z));
   const V margin(inset,inset);
   const auto push=MeleeBatch::separation(slot,motion_positions.data(),motion_eligible.data(),n,params[i].y);
   BattleMotionKernel::Travel<V> tracker{V(travel[i*7],travel[i*7+1]),V(travel[i*7+2],travel[i*7+3]),travel[i*7+4],travel[i*7+5],travel[i*7+6]};
   const auto step=BattleMotionKernel::advance(motion_positions[slot],velocities[i],facings[i],goals[i],
    field.position+margin,field.get_end()-margin,push,params[i].x,delta,clock,tracker);
   motion_positions[slot]=step.position;
   out[i]=step.position;vel[i]=step.velocity;face[i]=step.facing;dest[i]=step.destination;
   ts[i*7]=tracker.waypoint.x;ts[i*7+1]=tracker.waypoint.y;ts[i*7+2]=tracker.blocked.x;ts[i*7+3]=tracker.blocked.y;
   ts[i*7+4]=tracker.best_gap;ts[i*7+5]=tracker.progress_at;ts[i*7+6]=tracker.retry_at;
   bits[i]=(step.navigation_updated?1:0)|(step.contact?2:0)|(step.stalled?4:0);
  }
  result.append(points);result.append(vels);result.append(directions);result.append(destinations);result.append(state);result.append(flags);
  ++motion_runs;motion_members+=count;
  return result;
 }
 godot::Dictionary statistics() const{
  godot::Dictionary d;d["phases"]=phases;d["queries"]=queries;d["pairs"]=pairs;
  d["parallel_phases"]=parallel_phases;d["roster_rebuilds"]=roster_rebuilds;
  d["stored_units"]=int64_t(teams[0].ids.size()+teams[1].ids.size());
  d["motion_runs"]=motion_runs;d["motion_members"]=motion_members;
  d["indexed_cells"]=teams[0].bucket_count+teams[1].bucket_count;
  d["motion_squad_syncs"]=motion_squad_syncs;d["motion_patches"]=motion_patches;
  d["async_phases"]=async_phases;d["async_wait_usec"]=async_wait_usec;return d;
 }
};
