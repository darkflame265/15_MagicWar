#pragma once
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/packed_vector2_array.hpp>
#include <godot_cpp/variant/packed_vector4_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <godot_cpp/variant/packed_int64_array.hpp>
#include <algorithm>
#include <cmath>
#include <vector>
#include <unordered_map>
#include <limits>
#include <thread>
#include <mutex>
#include <condition_variable>
#include <functional>
#include <memory>

#include "army_workers.hpp"

// Read-side native SoA. HP and side effects still have a single authoritative
// gameplay owner; the snapshot is refreshed once per tick and position writes
// are synchronized explicitly. No Godot Object is accessed by workers.
class ArmySimulation : public godot::RefCounted {
 GDCLASS(ArmySimulation,godot::RefCounted)
 using V=godot::Vector2;
 std::vector<V> positions, velocities;
 std::vector<double> hp, max_hp, radii;
 std::vector<int> teams, roles, flags;
 std::vector<int64_t> ids;
 std::unordered_map<int64_t,int> index;
 std::vector<int> per_team[2];
 struct Ranked {int i; double score,gap;};
 std::vector<Ranked> ranks;
protected:
 static void _bind_methods() {
  using namespace godot;
  ClassDB::bind_method(D_METHOD("sync","ids","points","motions","state","kinds","radii"),&ArmySimulation::sync);
  ClassDB::bind_method(D_METHOD("move","id","point"),&ArmySimulation::move);
  ClassDB::bind_method(D_METHOD("rank_targets","team","origin","ranged","reach","taunting"),&ArmySimulation::rank_targets);
  ClassDB::bind_method(D_METHOD("melee_target","origin","candidate_ids"),&ArmySimulation::melee_target);
  ClassDB::bind_method(D_METHOD("melee_separation","origin","spacing","others"),&ArmySimulation::melee_separation);
  ClassDB::bind_method(D_METHOD("update_motion","id","position","velocity"),&ArmySimulation::update_motion);
  ClassDB::bind_method(D_METHOD("apply_damage","id","amount"),&ArmySimulation::apply_damage);
  ClassDB::bind_method(D_METHOD("set_health","id","health","maximum"),&ArmySimulation::set_health);
  ClassDB::bind_method(D_METHOD("motion","id"),&ArmySimulation::motion);
  ClassDB::bind_method(D_METHOD("parallel_nearest","origins","enemy_teams","workers"),&ArmySimulation::parallel_nearest);
  ClassDB::bind_method(D_METHOD("size"),&ArmySimulation::size);
 }
public:
 int size() const {return int(ids.size());}
 void sync(const godot::PackedInt64Array &keys,const godot::PackedVector2Array &points,
           const godot::PackedVector2Array &motions,const godot::PackedVector4Array &state,
           const godot::PackedInt32Array &kinds,const godot::PackedFloat64Array &hit_radii) {
  const int n=keys.size();
  if(points.size()!=n||motions.size()!=n||state.size()!=n||kinds.size()!=n||hit_radii.size()!=n) {
   ids.clear(); positions.clear(); velocities.clear(); hp.clear(); max_hp.clear(); radii.clear();
   teams.clear();roles.clear();flags.clear();index.clear();per_team[0].clear();per_team[1].clear();
   return;
  }
  const auto *key_data=keys.ptr(); const auto *point_data=points.ptr();
  const auto *motion_data=motions.ptr(); const auto *state_data=state.ptr();
  const auto *kind_data=kinds.ptr(); const auto *radius_data=hit_radii.ptr();
  // Keep the same id-to-slot map while membership/order/teams are stable.
  // HP, position and flags must still be refreshed every tick.
  bool rebuild=ids.size()!=size_t(n);
  if(!rebuild)for(int i=0;i<n;++i)if(ids[i]!=key_data[i]||teams[i]!=int(state_data[i].z)){rebuild=true;break;}
  ids.resize(n);positions.resize(n);velocities.resize(n);hp.resize(n);max_hp.resize(n);
  teams.resize(n);roles.resize(n);flags.resize(n);radii.resize(n);
  if(rebuild){index.clear();index.reserve(n);per_team[0].clear();per_team[1].clear();}
  for(int i=0;i<n;++i) {
   const auto s=state_data[i];
   ids[i]=key_data[i];positions[i]=point_data[i];velocities[i]=motion_data[i];
   hp[i]=s.x;max_hp[i]=s.y;teams[i]=int(s.z);flags[i]=int(s.w);roles[i]=kind_data[i];radii[i]=radius_data[i];
   if(rebuild){index[ids[i]]=i;if(teams[i]>=0&&teams[i]<2)per_team[teams[i]].push_back(i);}
  }
 }
 void move(int64_t id,V point) {
  auto it=index.find(id);if(it!=index.end())positions[it->second]=point;
 }
 void update_motion(int64_t id,V point,V velocity) {
  auto it=index.find(id);if(it==index.end())return;
  positions[it->second]=point;velocities[it->second]=velocity;
 }
 double set_health(int64_t id,double value,double maximum) {
  auto it=index.find(id);if(it==index.end())return value;
  hp[it->second]=value;max_hp[it->second]=maximum;return value;
 }
 double apply_damage(int64_t id,double amount) {
  auto it=index.find(id);if(it==index.end())return -1;
  auto &value=hp[it->second];
  if(amount>0&&value>0)value=std::max(0.0,std::round(value)-std::max(0.0,std::round(amount)));
  return value;
 }
 godot::PackedVector2Array motion(int64_t id) const {
  godot::PackedVector2Array out;auto it=index.find(id);if(it==index.end())return out;
  out.append(positions[it->second]);out.append(velocities[it->second]);return out;
 }
 // Independent snapshot queries. Results are advisory; live gameplay
 // must validate candidates again before committing side effects.
 godot::PackedInt64Array parallel_nearest(const godot::PackedVector2Array &origins,
   const godot::PackedInt32Array &enemy_teams,int workers) const {
  godot::PackedInt64Array out;const int n=origins.size();if(enemy_teams.size()!=n)return out;
  out.resize(n);auto *dst=out.ptrw();const auto *o=origins.ptr();const auto *teams_in=enemy_teams.ptr();
  auto job=[&](int start,int end){
   for(int j=start;j<end;++j){double best=std::numeric_limits<double>::infinity();int64_t choice=-1;
    const int team=teams_in[j];if(team>=0&&team<2)for(int i:per_team[team]){
     if(hp[i]<=0)continue;const double gap=o[j].distance_to(positions[i])-radii[i];
     if(gap<best){best=gap;choice=ids[i];}}
    dst[j]=choice;}
  };
  if(workers>1&&n>=32)ArmyWorkers::instance().parallel(n,workers,job);else job(0,n);
  return out;
 }
 V melee_separation(V origin,double spacing,const godot::PackedInt64Array &others) const {
  V push;
  for(int64_t j=0;j<others.size();++j) {
   auto it=index.find(others[j]);if(it==index.end())return V(std::numeric_limits<float>::infinity(),std::numeric_limits<float>::infinity());
   const V offset=origin-positions[it->second];const double gap_sq=offset.length_squared();
   if(gap_sq>0&&gap_sq<spacing*spacing&&spacing>0){const double gap=std::sqrt(gap_sq);push+=(offset/gap)*((spacing-gap)*5.0);}
  }
  return push.limit_length(62.0);
 }
 // Preserve original candidate order and radius-adjusted distance.
 // -2 requests fallback when a candidate is not in this snapshot.
 int melee_target(V origin,const godot::PackedInt64Array &candidate_ids) const {
  double best=std::numeric_limits<double>::infinity();int result=-1;
  for(int j=0;j<candidate_ids.size();++j) {
   auto it=index.find(candidate_ids[j]);if(it==index.end())return -2;
   const int i=it->second;
   const double gap=origin.distance_to(positions[i])-radii[i];
   if(gap<best){best=gap;result=j;}
  }
  return result;
 }
 // Lower bound only. Actual liveness, cover and damage remain live checks.
 godot::PackedFloat64Array rank_targets(int team,V origin,bool ranged,double reach,bool taunting) {
  godot::PackedFloat64Array out;
  if(team<0||team>1)return out;
  ranks.clear();
  const double r2=reach*reach, player_r=ranged?540.0:220.0;
  for(int i:per_team[team]) {
   const double gap=origin.distance_squared_to(positions[i]);
   double score=gap;
   if((flags[i]&2)&&taunting)score*=0.55;
   if(flags[i]&1) {if(gap>player_r*player_r)continue;score+=14400.0;}
   if(ranged&&gap>r2)score+=r2;
   ranks.push_back({i,score,gap});
  }
  std::sort(ranks.begin(),ranks.end(),[](const Ranked&a,const Ranked&b){
   return a.score<b.score||(a.score==b.score&&a.i<b.i);
  });
  out.resize(ranks.size()*3);
  double *dst=out.ptrw();
  for(const auto &r:ranks){*dst++=r.i;*dst++=r.score;*dst++=r.gap;}
  return out;
 }
};
