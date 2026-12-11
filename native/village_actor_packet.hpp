#pragma once
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/classes/node2d.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <algorithm>
#include <vector>

 // Stage-local, main-thread only. Retains the existing Node2D drawing
 // callbacks; never owns nodes or changes their compositing order.
class VillageActorPacket : public godot::RefCounted {
 GDCLASS(VillageActorPacket,godot::RefCounted)
 using Node2D=godot::Node2D;
 using Vector2=godot::Vector2;
 using Array=godot::Array;
 struct Entry {
  Node2D *node=nullptr;
  Vector2 previous,current;
  Array key;
  double hit_at=0;
  bool alive=false,valid=false,dirty=true,hit=false;
 };
 std::vector<Entry> entries;
 std::vector<Node2D*> groups;
 std::vector<int> orders;
 godot::PackedFloat64Array depths;
 Node2D *player=nullptr;
 int64_t snapshots=0,frames=0,redraws=0;
 int slice(Vector2 point,double foot) const {
  const double y=double(point.y)+foot;
  // Same lower-bound (before=true is not used by the reference).
  // Godot Array.bsearch(value,false) inserts AFTER equal values.
  const auto *begin=depths.ptr();
  if(depths.is_empty())return 0;
  return int(std::upper_bound(begin,begin+depths.size(),y)-begin);
 }
protected:
 static void _bind_methods(){
  using namespace godot;
  ClassDB::bind_method(D_METHOD("configure","nodes","groups","depths","player"),&VillageActorPacket::configure);
  ClassDB::bind_method(D_METHOD("snapshot","rows"),&VillageActorPacket::snapshot);
  ClassDB::bind_method(D_METHOD("prepare","fraction","player_point","foot_offset","now"),&VillageActorPacket::prepare);
  ClassDB::bind_method(D_METHOD("statistics"),&VillageActorPacket::statistics);
 }
public:
 bool configure(const Array &nodes,const Array &parents,const godot::PackedFloat64Array &d,Node2D *p){
  if(!p||parents.size()!=d.size()+1)return false;
  entries.clear();groups.clear();orders.clear();player=p;depths=d;
  for(int i=0;i<parents.size();++i){
   auto *g=godot::Object::cast_to<Node2D>(static_cast<godot::Object*>(parents[i]));
   if(!g)return false;
   groups.push_back(g);
  }
  for(int i=0;i<nodes.size();++i){
   auto *n=godot::Object::cast_to<Node2D>(static_cast<godot::Object*>(nodes[i]));
   if(!n)return false;
   Entry e;e.node=n;entries.push_back(e);
  }
  orders.resize(groups.size());return true;
 }
 bool snapshot(const Array &rows){
  if(rows.size()!=int64_t(entries.size()))return false;
  for(int i=0;i<rows.size();++i){const Array r=rows[i];if(r.size()!=5)return false;}
  ++snapshots;
  for(int i=0;i<rows.size();++i){
   const Array r=rows[i];auto &e=entries[i];
   const bool live=r[0];const Array key=r[3];
   e.dirty=e.dirty||!e.valid||e.alive!=live||e.key!=key;
   e.alive=live;e.previous=r[1];e.current=r[2];e.key=key;e.hit_at=r[4];e.valid=true;
  }
  return true;
 }
 godot::PackedByteArray prepare(double fraction,Vector2 point,double foot,double now){
  godot::PackedByteArray occupied;
  if(!player||groups.empty())return occupied;
  occupied.resize(groups.size());occupied.fill(0);
  std::fill(orders.begin(),orders.end(),0);
  ++frames;
  const int p_slice=slice(point,foot);occupied.set(p_slice,1);
  for(auto &e:entries){
   auto *n=e.node;
   if(!e.alive){if(n->is_visible())n->hide();continue;}
   const Vector2 pos=e.previous.lerp(e.current,fraction);
   const int index=slice(pos,foot);
   auto *g=groups[index];const int order=orders[index]++;
   occupied.set(index,1);
   if(n->get_parent()!=g)n->reparent(g,false);
   if(n->get_index()!=order)g->move_child(n,order);
   if(n->get_position()!=pos)n->set_position(pos);
   if(!n->is_visible())n->show();
   const bool hit=now-e.hit_at<0.12;
   if(e.dirty||hit!=e.hit){n->queue_redraw();++redraws;e.dirty=false;e.hit=hit;}
  }
  auto *g=groups[p_slice];
  if(player->get_parent()!=g)player->reparent(g,false);
  if(player->get_index()!=orders[p_slice])g->move_child(player,orders[p_slice]);
  return occupied;
 }
 godot::Dictionary statistics() const {
  godot::Dictionary d;d["snapshots"]=snapshots;d["frames"]=frames;d["redraws"]=redraws;return d;
 }
};
