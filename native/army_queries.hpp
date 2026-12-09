#pragma once
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/packed_vector2_array.hpp>
#include <godot_cpp/variant/packed_vector4_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <algorithm>
#include <limits>
#include <cmath>
#include <vector>
#include "melee_batch.hpp"

class ArmyQueries : public godot::RefCounted {
 GDCLASS(ArmyQueries, godot::RefCounted)
 std::vector<godot::Vector2> melee_positions;
 std::vector<int32_t> melee_eligible;
protected:
 static void _bind_methods() {
  using namespace godot;
  ClassDB::bind_method(D_METHOD("begin_melee_motion","points","eligible"), &ArmyQueries::begin_melee_motion);
  ClassDB::bind_method(D_METHOD("update_melee_member","slot","point","eligible"), &ArmyQueries::update_melee_member);
  ClassDB::bind_method(D_METHOD("melee_motion_velocity","slot","velocity","waypoint","speed","delta","spacing"), &ArmyQueries::melee_motion_velocity);
  ClassDB::bind_method(D_METHOD("melee_targets_batch","origins","points","radii"), &ArmyQueries::melee_targets_batch);
  ClassDB::bind_method(D_METHOD("approach_scores","origin","candidates","reserved","spacing"), &ArmyQueries::approach_scores);
  ClassDB::bind_method(D_METHOD("target_scores","origin","points","flags","ranged","reach"), &ArmyQueries::target_scores);
  ClassDB::bind_method(D_METHOD("path_pressure","from","to","starts","ends","params","escaping","imminent_only","partial_exit"), &ArmyQueries::path_pressure);
  ClassDB::bind_method(D_METHOD("steer","position","velocity","waypoint","speed","delta","separation"), &ArmyQueries::steer);
  ClassDB::bind_method(D_METHOD("campaign_steer_step","position","velocity","waypoint","speed","delta","separation","prevent_compression"), &ArmyQueries::campaign_steer_step);
  ClassDB::bind_method(D_METHOD("separation","position","neighbors"), &ArmyQueries::separation);
  ClassDB::bind_method(D_METHOD("point_pressure","point","starts","ends","params"), &ArmyQueries::point_pressure);
 }
 static godot::Vector2 closest(godot::Vector2 p,godot::Vector2 a,godot::Vector2 b) {
  const auto axis=b-a;
  const double len=axis.length_squared();
  return len>0?a+axis*std::clamp(double((p-a).dot(axis))/len,0.0,1.0):a;
 }
 static bool crosses(godot::Vector2 a,godot::Vector2 b,godot::Vector2 c,godot::Vector2 d) {
  const auto u=b-a,v=d-c,w=c-a;
  const double den=u.cross(v);
  if(std::abs(den)<1e-8) return false;
  const double s=w.cross(v)/den,t=w.cross(u)/den;
  return s>=0&&s<=1&&t>=0&&t<=1;
 }
public:
 bool begin_melee_motion(const godot::PackedVector2Array &points,const godot::PackedInt32Array &eligible) {
  if(points.size()!=eligible.size()){melee_positions.clear();melee_eligible.clear();return false;}
  melee_positions.resize(points.size());melee_eligible.resize(points.size());
  for(int i=0;i<points.size();++i){melee_positions[i]=points[i];melee_eligible[i]=eligible[i];}
  return true;
 }
 void update_melee_member(int slot,godot::Vector2 point,bool eligible) {
  if(slot<0||slot>=int(melee_positions.size()))return;
  melee_positions[slot]=point;melee_eligible[slot]=eligible?1:0;
 }
 godot::Vector2 melee_motion_velocity(int slot,godot::Vector2 velocity,godot::Vector2 waypoint,float speed,float delta,double spacing) const {
  if(slot<0||slot>=int(melee_positions.size())||!melee_eligible[slot]){
   const float inf=std::numeric_limits<float>::infinity();return godot::Vector2(inf,inf);
  }
  const auto push=MeleeBatch::separation(slot,melee_positions.data(),melee_eligible.data(),int(melee_positions.size()),spacing);
  return steer(melee_positions[slot],velocity,waypoint,speed,delta,push);
 }
 // Original radius-adjusted distance and first-candidate tie order.
 godot::PackedInt32Array melee_targets_batch(const godot::PackedVector2Array &origins,const godot::PackedVector2Array &points,const godot::PackedFloat64Array &radii) const {
  godot::PackedInt32Array out;
  if(points.size()!=radii.size())return out;
  out.resize(origins.size());auto *dst=out.ptrw();
  const auto *p=points.ptr(), *o=origins.ptr();const auto *r=radii.ptr();
  for(int j=0;j<origins.size();++j)
   dst[j]=MeleeBatch::nearest(o[j],p,r,int(points.size()));
  return out;
 }
 godot::PackedFloat64Array approach_scores(godot::Vector2 origin,const godot::PackedVector2Array &candidates,const godot::PackedVector2Array &reserved,double spacing) const {
  godot::PackedFloat64Array out;out.resize(candidates.size());auto *dst=out.ptrw();
  const auto *p=candidates.ptr(), *r=reserved.ptr();
  for(int i=0;i<candidates.size();++i)
   dst[i]=MeleeBatch::approach_cost(origin,p[i],r,int(reserved.size()),spacing);
  return out;
 }
 godot::Vector2 path_pressure(godot::Vector2 from,godot::Vector2 to,const godot::PackedVector2Array &starts,const godot::PackedVector2Array &ends,const godot::PackedVector2Array &params,bool escaping,bool imminent_only,bool partial_exit) const {
  using godot::Vector2;
  const double inf=std::numeric_limits<double>::infinity();
  Vector2 result(inf,inf);
  double best=inf;
  if(starts.size()!=ends.size()||starts.size()!=params.size()) return result;
  for(int i=0;i<starts.size();++i) {
   const bool imminent=params[i].y>0;
   if(imminent_only&&!imminent) continue;
   const double radius=params[i].x,r2=radius*radius;
   if(radius<=0) continue;
   const auto a=starts[i],b=ends[i],near=closest(from,a,b);
   const double initial=from.distance_squared_to(near),end_gap=to.distance_squared_to(closest(to,a,b));
   if(escaping&&initial<r2) {
    if(partial_exit&&!imminent&&end_gap>=r2) continue;
    if(end_gap>initial&&(to-from).dot(from-near)>=0) continue;
   }
   double distance=initial;
   if(from!=to) {
    distance=std::min(distance,end_gap);
    distance=std::min(distance,double(a.distance_squared_to(closest(a,from,to))));
    if(a!=b) {
     if(crosses(from,to,a,b)) distance=0;
     else distance=std::min(distance,double(b.distance_squared_to(closest(b,from,to))));
    }
   }
   if(distance>=r2) continue;
   const double urgency=initial/r2;
   if(urgency<best) {best=urgency;result=near;}
  }
  return result;
 }
 godot::Vector2 steer(godot::Vector2 position,godot::Vector2 velocity,godot::Vector2 waypoint,float speed,float delta,godot::Vector2 separation) const {
  const auto offset=waypoint-position;
  const auto desired=offset.normalized()*speed*std::clamp(float(offset.length()/21.0f),0.0f,1.0f)+separation;
  return velocity.move_toward(desired.limit_length(speed+25.0f),1150.0f*delta);
 }
 // Fuse ordinary seek, compression handling, acceleration and integration.
 // Geometry and live AI state are deliberately owned by the caller.
 godot::Vector4 campaign_steer_step(godot::Vector2 position,godot::Vector2 velocity,godot::Vector2 waypoint,double speed,double delta,godot::Vector2 separation,bool prevent_compression) const {
  const auto offset=waypoint-position;
  auto desired=offset.normalized()*speed*std::clamp(double(offset.length())/21.0,0.0,1.0);
  if(prevent_compression && separation.length_squared()>1600.0){
   const double inward=desired.dot(separation);
   if(inward<0.0)desired-=separation*(inward/separation.length_squared());
  }
  desired+=separation;
  const auto v=velocity.move_toward(desired.limit_length(speed+25.0),1150.0*delta);
  const auto p=position+v*delta;
  return godot::Vector4(v.x,v.y,p.x,p.y);
 }
 godot::Vector2 separation(godot::Vector2 position,const godot::PackedVector2Array &neighbors) const {
  godot::Vector2 push;
  for(int i=0;i<neighbors.size();++i) {
   const auto gap=position-neighbors[i];
   const float d=gap.length_squared();
   if(d>0.01f&&d<29.0f*29.0f) {
    const float length=std::sqrt(d);
    push+=gap/length*(29.0f-length);
   }
  }
  return push.limit_length(36.0f);
 }
 // flags: 1=player, 2=taunting golem, 4=invalid. Negative score is invalid.
 // Return lower-bound scores; live obstacle checks remain in gameplay code.
 godot::PackedFloat64Array target_scores(godot::Vector2 origin,const godot::PackedVector2Array &points,const godot::PackedInt32Array &flags,bool ranged,double reach) const {
  godot::PackedFloat64Array out;
  if(points.size()!=flags.size()) return out;
  out.resize(points.size()*2);
  const double r2=reach*reach;
  const double player_range=ranged?540.0:220.0;
  for(int i=0;i<points.size();++i) {
   const double gap=origin.distance_squared_to(points[i]);
   double score=gap;
   const int f=flags[i];
   if(f&2) score*=0.55;
   if(f&1) score+=14400.0;
   if((f&4)||((f&1)&&gap>player_range*player_range)) score=-1.0;
   else if(ranged&&gap>r2) score+=r2;
   out.set(i*2,score);
   out.set(i*2+1,gap);
  }
  return out;
 }
 // params.x = radius, params.y = imminent. Invalid sources are filtered by caller.
 godot::Vector3 point_pressure(godot::Vector2 point,const godot::PackedVector2Array &starts,const godot::PackedVector2Array &ends,const godot::PackedVector2Array &params) const {
  using namespace godot;
  const double inf=std::numeric_limits<double>::infinity();
  Vector2 closest(inf,inf);
  double best=inf;
  bool imminent=false;
  if(starts.size()!=ends.size()||starts.size()!=params.size()) return Vector3(inf,inf,0);
  for(int i=0;i<starts.size();++i) {
   const Vector2 axis=ends[i]-starts[i];
   const double length2=axis.length_squared();
   const Vector2 near=length2>0?starts[i]+axis*std::clamp(double((point-starts[i]).dot(axis))/length2,0.0,1.0):starts[i];
   const double radius=params[i].x;
   const double distance=point.distance_squared_to(near);
   if(radius<=0||distance>=radius*radius) continue;
   imminent=imminent||params[i].y>0;
   const double urgency=distance/(radius*radius);
   if(urgency<best) {best=urgency;closest=near;}
  }
  return Vector3(closest.x,closest.y,imminent?1:0);
 }
};
