#pragma once
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/packed_vector2_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <unordered_map>
#include <vector>

// Dense indices are stable for one simulation tick. Gameplay ownership remains
// in GDScript; this is a read-side SoA spatial index, not a second HP authority.
class ArmySpatialGrid : public godot::RefCounted {
 GDCLASS(ArmySpatialGrid, godot::RefCounted)
 using Cell = uint64_t;
 std::vector<godot::Vector2> positions;
 std::vector<int> teams;
 std::unordered_map<Cell, std::vector<int>> buckets[2];
 static int axis(float v) { return int(std::floor(v / 160.0f)); }
 static Cell key(int x,int y) { return (uint64_t(uint32_t(x)) << 32) | uint32_t(y); }
 static Cell cell(godot::Vector2 p) { return key(axis(p.x),axis(p.y)); }
protected:
 static void _bind_methods() {
  using namespace godot;
  ClassDB::bind_method(D_METHOD("rebuild","points","team_ids"), &ArmySpatialGrid::rebuild);
  ClassDB::bind_method(D_METHOD("move_index","index","point"), &ArmySpatialGrid::move_index);
  ClassDB::bind_method(D_METHOD("within","team","point","radius"), &ArmySpatialGrid::within);
 }
public:
 void rebuild(const godot::PackedVector2Array &points,const godot::PackedInt32Array &team_ids) {
  positions.clear(); teams.clear(); buckets[0].clear(); buckets[1].clear();
  if(points.size()!=team_ids.size()) return;
  positions.reserve(points.size()); teams.reserve(points.size());
  for(int i=0;i<points.size();++i) {
   const int team=team_ids[i];
   positions.push_back(points[i]); teams.push_back(team);
   if(team>=0 && team<2) buckets[team][cell(points[i])].push_back(i);
  }
 }
 void move_index(int i,godot::Vector2 point) {
  if(i<0 || i>=int(positions.size())) return;
  const int team=teams[i];
  if(team<0 || team>1) return;
  const Cell old=cell(positions[i]), next=cell(point);
  positions[i]=point;
  if(old==next) return;
  auto it=buckets[team].find(old);
  if(it!=buckets[team].end()) {
   auto &v=it->second; v.erase(std::remove(v.begin(),v.end(),i),v.end());
   if(v.empty()) buckets[team].erase(it);
  }
  buckets[team][next].push_back(i);
 }
 godot::PackedInt32Array within(int team,godot::Vector2 point,float radius) const {
  godot::PackedInt32Array result;
  if(team<0 || team>1 || radius<0 || !std::isfinite(radius)) return result;
  std::vector<int> found;
  for(int y=axis(point.y-radius);y<=axis(point.y+radius);++y)
   for(int x=axis(point.x-radius);x<=axis(point.x+radius);++x) {
    auto it=buckets[team].find(key(x,y));
    if(it==buckets[team].end()) continue;
    for(int i:it->second)
     if(positions[i].distance_squared_to(point)<=radius*radius) found.push_back(i);
   }
  // Preserve original target tie-breaking order, independent of bucket order.
  std::sort(found.begin(),found.end());
  result.resize(found.size());
  for(int i=0;i<int(found.size());++i) result.set(i,found[i]);
  return result;
 }
};
