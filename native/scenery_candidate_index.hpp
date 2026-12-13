#pragma once
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_vector2_array.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <unordered_map>
#include <vector>
#include <cmath>
#include <cstdint>

// Immutable authored scenery broad phase. Exact per-point predicates and
// original input order are retained. No sampled alpha or depth approximation.
class SceneryCandidateIndex : public godot::RefCounted {
 GDCLASS(SceneryCandidateIndex,godot::RefCounted)
 using V=godot::Vector2;using R=godot::Rect2;
 static constexpr double CELL=256.0;
 struct Prop{R bounds;double depth;};
 std::vector<Prop> props;
 std::unordered_map<uint64_t,std::vector<int>> grid;
 std::vector<godot::PackedVector2Array> output;
 bool valid=false;
 uint64_t queries=0,reference_checks=0,grid_checks=0,matches=0;
 static bool coord(double value,int32_t& out){
  double x=std::floor(value/CELL);
  if(!std::isfinite(x)||x<-1000000||x>1000000)return false;
  out=int32_t(x);return true;
 }
 static uint64_t key(int32_t x,int32_t y){return (uint64_t(uint32_t(x))<<32)|uint32_t(y);}
protected:
 static void _bind_methods(){
  using namespace godot;
  ClassDB::bind_method(D_METHOD("configure","bounds","depths"),&SceneryCandidateIndex::configure);
  ClassDB::bind_method(D_METHOD("query","points","visible"),&SceneryCandidateIndex::query);
  ClassDB::bind_method(D_METHOD("statistics"),&SceneryCandidateIndex::statistics);
 }
public:
 bool configure(const godot::Array& bounds,const godot::PackedFloat64Array& depths){
  valid=false;props.clear();grid.clear();output.clear();queries=reference_checks=grid_checks=matches=0;
  if(bounds.size()!=depths.size()||bounds.size()>10000)return false;
  uint64_t entries=0;
  for(int i=0;i<bounds.size();++i){
   if(bounds[i].get_type()!=godot::Variant::RECT2)return false;
   R r=bounds[i];int32_t x0,y0,x1,y1;
   if(r.size.x<0||r.size.y<0||!std::isfinite(depths[i])||
      !coord(r.position.x,x0)||!coord(r.position.y,y0)||!coord(r.get_end().x,x1)||!coord(r.get_end().y,y1))return false;
   entries+=uint64_t(x1-x0+1)*uint64_t(y1-y0+1);
   if(entries>100000)return false;
   props.push_back({r,depths[i]});
   for(int y=y0;y<=y1;++y)for(int x=x0;x<=x1;++x)grid[key(x,y)].push_back(i);
  }
  output.resize(props.size());valid=true;return true;
 }
 godot::Array query(const godot::PackedVector2Array& points,const godot::PackedByteArray& visible){
  godot::Array result;
  if(!valid||visible.size()!=int64_t(props.size()))return result;
  ++queries;uint64_t shown=0;
  for(size_t i=0;i<props.size();++i){output[i].clear();shown+=visible[i]!=0;}
  reference_checks+=shown*points.size();
  const auto* point_data=points.ptr();const auto* mask=visible.ptr();
  for(int64_t i=0;i<points.size();++i){
   V p=point_data[i];int32_t x,y;
   if(!coord(p.x,x)||!coord(p.y,y))continue;
   auto cell=grid.find(key(x,y));if(cell==grid.end())continue;
   for(int id:cell->second){
    if(!mask[id])continue;
    ++grid_checks;const auto& prop=props[id];
    if(p.y<prop.depth&&prop.bounds.has_point(p)){output[id].append(p);++matches;}
   }
  }
  result.resize(props.size());
  for(size_t i=0;i<props.size();++i)result[i]=output[i];
  return result;
 }
 godot::Dictionary statistics()const{
  godot::Dictionary d;d["queries"]=int64_t(queries);d["reference_checks"]=int64_t(reference_checks);
  d["grid_checks"]=int64_t(grid_checks);d["matches"]=int64_t(matches);d["cells"]=int64_t(grid.size());return d;
 }
};
