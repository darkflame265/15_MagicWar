#pragma once
#include <cmath>
#include <limits>
#include <vector>
#include <cstdint>
#include <algorithm>
#include <unordered_map>

namespace BattleWorldKernel {
// Numeric-only SoA. Roster slots persist while membership/order are unchanged.
// flags: bit 0 player, bit 1 targetable. Melee uses the tick's original
// candidate membership even if a body died since that list was collected.
template<class V> struct Team {
 std::vector<int64_t> ids;
 std::vector<V> position, velocity;
 std::vector<double> radius, hp;
 std::vector<int32_t> role, flags;
 uint64_t revision=0;
 struct Bucket {
  std::vector<int> members;
  double min_x=0,min_y=0,max_x=0,max_y=0,max_radius=0;
 };
 std::vector<Bucket> buckets;
 std::unordered_map<uint64_t,int> cells;
 int bucket_count=0;
 static uint64_t cell_key(int32_t x,int32_t y){return (uint64_t(uint32_t(x))<<32)|uint32_t(y);}
 void build_index(){
  bucket_count=0;cells.clear();
  if(ids.size()<128)return;
  cells.reserve(ids.size()/4+1);
  for(int i=0;i<int(ids.size());++i){
   const auto p=position[i];
   const auto key=cell_key(int32_t(std::floor(p.x/128.0)),int32_t(std::floor(p.y/128.0)));
   auto [it,inserted]=cells.emplace(key,bucket_count);
   if(inserted){
    if(bucket_count==int(buckets.size()))buckets.emplace_back();
    auto &b=buckets[bucket_count++];
    b.members.clear();b.min_x=b.max_x=p.x;b.min_y=b.max_y=p.y;b.max_radius=radius[i];
   }
   auto &b=buckets[it->second];
   b.members.push_back(i);
   b.min_x=std::min(b.min_x,double(p.x));b.max_x=std::max(b.max_x,double(p.x));
   b.min_y=std::min(b.min_y,double(p.y));b.max_y=std::max(b.max_y,double(p.y));
   b.max_radius=std::max(b.max_radius,radius[i]);
  }
 }
 void resize(size_t n) {
  ids.resize(n);position.resize(n);velocity.resize(n);radius.resize(n);
  hp.resize(n);role.resize(n);flags.resize(n);
 }
 int choose(V origin,int mode,double reach) const {
  double best=std::numeric_limits<double>::infinity();
  int choice=-1;
  auto evaluate=[&](int i){
   if(mode!=0 && !(flags[i]&2))return;
   double score;
   if(mode==0)score=origin.distance_to(position[i])-radius[i];
   else {
    const double gap=origin.distance_squared_to(position[i]);
    const bool ranged=mode==2;
    const double player_range=ranged?540.0:220.0;
    if((flags[i]&1)&&gap>player_range*player_range)return;
    score=gap+((flags[i]&1)?14400.0:0.0);
    if(ranged&&gap>reach*reach)score+=reach*reach;
   }
   if(score<best||(choice>=0&&score==best&&i<choice)){best=score;choice=i;}
  };
  if(bucket_count==0){
   for(int i=0;i<int(ids.size());++i)evaluate(i);
   return choice;
  }
  // AABB lower bound is exact geometrically; a conservative tolerance
  // avoids excluding candidates due to engine float rounding. Original
  // roster order is used for ties even if cells are traversed differently.
  const auto local=cells.find(cell_key(int32_t(std::floor(origin.x/128.0)),int32_t(std::floor(origin.y/128.0))));
  const int local_index=local==cells.end()?-1:local->second;
  if(local_index>=0)for(int i:buckets[local_index].members)evaluate(i);
  for(int c=0;c<bucket_count;++c){
   if(c==local_index)continue;
   const auto &b=buckets[c];
   const double dx=std::max({0.0,b.min_x-double(origin.x),double(origin.x)-b.max_x});
   const double dy=std::max({0.0,b.min_y-double(origin.y),double(origin.y)-b.max_y});
   const double dist=dx*dx+dy*dy;
   const double lower=mode==0?std::sqrt(dist)-b.max_radius:dist;
   const double tolerance=0.001+std::abs(lower)*0.00001;
   if(lower>best+tolerance)continue;
   for(int i:b.members)evaluate(i);
  }
  return choice;
 }
};
}
