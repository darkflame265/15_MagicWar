#pragma once
#include "skeleton_state_kernel.hpp"
#include "melee_batch.hpp"
#include "battle_phase_worker.hpp"
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_int64_array.hpp>
#include <godot_cpp/variant/packed_vector2_array.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <godot_cpp/variant/rect2.hpp>
#include <unordered_map>
#include <vector>
#include <memory>
#include <chrono>
class SkeletonRuntime : public godot::RefCounted {
 GDCLASS(SkeletonRuntime,godot::RefCounted)
 using V=godot::Vector2;using State=SkeletonStateKernel::State<V>;using Input=SkeletonStateKernel::Input<V>;
 using Result=SkeletonStateKernel::Result<V>;
 struct Entry{State state;Input input;Result result;double spacing=34;int slot=-1;bool valid=false;};
 struct Pose{V previous,position,velocity,facing;double swing,strike,clock;};
 std::unordered_map<int64_t,Entry> states;
 std::unordered_map<int64_t,Pose> snapshots[2];
 int read_snapshot=0;
 std::vector<V> positions;
 std::vector<int32_t> eligible;
 std::vector<Entry*> work;
 std::unique_ptr<BattlePhaseWorker> worker;
 int64_t brain_uploads=0,brain_reuses=0;
 int64_t squads=0,runs=0,units=0,worker_runs=0,worker_wait_usec=0,published=0,patches=0,actions[11]={};
protected:
 static void _bind_methods(){
  using namespace godot;
  ClassDB::bind_method(D_METHOD("begin_tick"),&SkeletonRuntime::begin_tick);
  ClassDB::bind_method(D_METHOD("publish_tick"),&SkeletonRuntime::publish_tick);
  ClassDB::bind_method(D_METHOD("begin_squad","positions","eligible"),&SkeletonRuntime::begin_squad);
  ClassDB::bind_method(D_METHOD("patch","slot","position","eligible"),&SkeletonRuntime::patch);
  ClassDB::bind_method(D_METHOD("step","ids","slots","vectors","scalars","brain_vectors","brain_scalars","flags","field","clock","delta","threaded"),&SkeletonRuntime::step);
  ClassDB::bind_method(D_METHOD("statistics"),&SkeletonRuntime::statistics);
 }
public:
 void begin_tick(){snapshots[1-read_snapshot].clear();}
 void publish_tick(){read_snapshot=1-read_snapshot;++published;}
 bool pose(int64_t id,double clock,V&previous,V&position,V&velocity,V&facing,double&swing,double&strike)const{
  const auto &map=snapshots[read_snapshot];const auto it=map.find(id);
  if(it==map.end()||it->second.clock!=clock)return false;
  const auto&p=it->second;previous=p.previous;position=p.position;velocity=p.velocity;facing=p.facing;swing=p.swing;strike=p.strike;return true;
 }
 bool begin_squad(const godot::PackedVector2Array&p,const godot::PackedInt32Array&e){
  if(p.size()!=e.size())return false;positions.resize(p.size());eligible.resize(e.size());
  for(int i=0;i<p.size();++i){positions[i]=p[i];eligible[i]=e[i];}++squads;return true;
 }
 bool patch(int slot,V point,bool active){if(slot<0||size_t(slot)>=positions.size())return false;positions[slot]=point;eligible[slot]=active;++patches;return true;}
 // Per-run packets exclude replans and stop after a strike event. Numeric
 // state is retained in the native store. The script mirrors results for
 // compatibility with damage, navigation reservations and campaign systems.
 godot::Array step(const godot::PackedInt64Array&ids,const godot::PackedInt32Array&slots,
  const godot::PackedVector2Array&vectors,const godot::PackedFloat64Array&scalars,const godot::PackedVector2Array&brain_vectors,const godot::PackedFloat64Array&brain_scalars,const godot::PackedInt32Array&flags,
  godot::Rect2 field,double clock,double delta,bool threaded){
  using namespace godot;using namespace SkeletonStateKernel;
  Array out;const int n=ids.size();
  if(n==0||slots.size()!=n||vectors.size()!=n*3||scalars.size()!=n*15||flags.size()!=n||delta<0)return out;
  int dirty=0;for(int i=0;i<n;++i)if(!(flags[i]&128))++dirty;
  if(brain_vectors.size()!=dirty*5||brain_scalars.size()!=dirty*7)return out;
  work.clear();work.reserve(n);
  int brain_index=0;
  for(int i=0;i<n;++i){
   if(slots[i]<0||size_t(slots[i])>=positions.size()||(i&&slots[i]<=slots[i-1]))return out;
   auto&e=states[ids[i]];e.slot=slots[i];auto&s=e.state;auto&p=e.input;
   const auto*v=vectors.ptr()+i*3;const auto*a=scalars.ptr()+i*15;
   s.position=positions[e.slot];s.previous=v[0];s.velocity=v[1];
   if(flags[i]&128){if(!e.valid)return out;++brain_reuses;}
   else{
    const auto*b=brain_vectors.ptr()+brain_index*5;const auto*t=brain_scalars.ptr()+brain_index*7;++brain_index;
    s.facing=b[0];s.goal=b[1];s.planned=b[2];s.travel={b[3],b[4],t[4],t[5],t[6]};
    s.swing=t[0];s.ready=t[1];s.strike=t[2];s.next_plan=t[3];s.lunging=flags[i]&16;++brain_uploads;
   }
   p.target=v[2];p.target_velocity=V(a[0],a[1]);p.clock=clock;p.delta=delta;p.radius=a[2];p.target_radius=a[3];p.hand=a[4];
   p.speed=a[5];p.move_factor=a[6];p.attack_speed=a[7];p.windup=a[8];p.recovery=a[9];p.interval=a[10];p.contact_dot=a[11];
   p.lunge_time=a[12];
   p.active=flags[i]&1;p.stunned=flags[i]&2;p.target_exists=flags[i]&4;p.target_valid=flags[i]&8;p.screened=flags[i]&32;p.after_plan=flags[i]&64;
   const double inset=std::max(24.0,a[13]);const V margin(inset,inset);p.low=field.position+margin;p.high=field.get_end()-margin;
   e.spacing=a[14];
   const auto action=classify(s,p);
   if(action==REPLAN||(action==STRIKE&&i!=n-1)||(action==APPROACH&&!s.goal.is_finite()))return out;
   work.push_back(&e);
  }
  const auto compute=[&]{
   for(auto*e:work){
    const auto push=classify(e->state,e->input)==APPROACH?MeleeBatch::separation(e->slot,positions.data(),eligible.data(),int(positions.size()),e->spacing):V();
    e->result=SkeletonStateKernel::step(e->state,e->input,push);
    positions[e->slot]=e->state.position;e->valid=true;
   }
  };
  if(threaded&&n>=4){
   if(!worker)worker=std::make_unique<BattlePhaseWorker>();
   worker->start(compute);const auto start=std::chrono::steady_clock::now();worker->finish();
   worker_wait_usec+=std::chrono::duration_cast<std::chrono::microseconds>(std::chrono::steady_clock::now()-start).count();++worker_runs;
  }else compute();
  PackedVector2Array points;PackedFloat64Array times;PackedInt32Array result_flags;
  points.resize(n*8);times.resize(n*7);result_flags.resize(n);
  auto*v=points.ptrw();auto*a=times.ptrw();auto*f=result_flags.ptrw();
  for(int i=0;i<n;++i){
   auto&e=*work[i];const auto&s=e.state;const auto&r=e.result;
   const int k=i*8,j=i*7;
   v[k]=s.previous;v[k+1]=s.position;v[k+2]=s.velocity;v[k+3]=s.facing;v[k+4]=s.goal;v[k+5]=s.planned;v[k+6]=s.travel.waypoint;v[k+7]=s.travel.blocked;
   a[j]=s.swing;a[j+1]=s.ready;a[j+2]=s.strike;a[j+3]=s.next_plan;a[j+4]=s.travel.best_gap;a[j+5]=s.travel.progress_at;a[j+6]=s.travel.retry_at;
   f[i]=int(r.action)|(s.lunging?16:0)|(r.reserve?32:0)|(r.navigation?64:0)|(r.contact?128:0);
   if(r.action!=INACTIVE)snapshots[1-read_snapshot][ids[i]]={s.previous,s.position,s.velocity,s.facing,s.swing,s.strike,clock};
   ++actions[int(r.action)];
  }
  ++runs;units+=n;out.append(points);out.append(times);out.append(result_flags);return out;
 }
 godot::Dictionary statistics()const{
  godot::Dictionary d;d["squads"]=squads;d["runs"]=runs;d["units"]=units;d["patches"]=patches;d["worker_runs"]=worker_runs;d["worker_wait_usec"]=worker_wait_usec;
  d["brain_uploads"]=brain_uploads;d["brain_reuses"]=brain_reuses;d["published"]=published;d["resident"]=int64_t(states.size());d["snapshot_units"]=int64_t(snapshots[read_snapshot].size());
  godot::PackedInt64Array counts;for(auto n:actions)counts.append(n);d["actions"]=counts;return d;
 }
};
