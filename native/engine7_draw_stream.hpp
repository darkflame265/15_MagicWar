#pragma once
// Tick-published body style. Uses the same pure rules as Engine 6.
// Separate from gameplay, semantic state and all FX submission.
#include "campaign_body_pose.hpp"
#include "engine7_state_stream.hpp"
#include <godot_cpp/variant/packed_vector2_array.hpp>
#include <algorithm>
#include <unordered_map>
namespace Engine7 {
struct BodyDrawStream {
 using V=godot::Vector2;using Rect2=godot::Rect2;using Transform2D=godot::Transform2D;
 static constexpr int SCHEMA=2, RESIDENT_SCHEMA=3, STRIDE=28, RESIDENT_STRIDE=36, ATLASES=12;
 static constexpr size_t MAX_DEPTH_EVENTS=32768,MAX_ORDER_HISTORY=131072;
 // HUD hit testing needs the original interpolated anchor and body
 // basis, not readback from the GPU. Publish a swept spatial index once
 // per tick; query only intersecting cells and then the exact body rect.
 struct HudRow {
  V raw0,raw1;
  V a,b,hit,pose,extra;
  Transform2D basis;
  Rect2 body,swept;
  bool sub_pose=false,sub_extra=false,external=false,long_effect=false;
 };
 static constexpr float HUD_CELL=128.f;
 static constexpr size_t HUD_MAX_CELLS=262144;
 std::vector<HudRow> hud_rows;
 std::unordered_map<uint64_t,std::vector<int>> hud_grid;
 std::vector<uint32_t> hud_seen;
 uint32_t hud_query_id=0;
 uint64_t hud_queries=0,hud_tests=0,hud_builds=0;
 bool hud_valid=false;
 static uint64_t cell_key(int x,int y){return (uint64_t(uint32_t(x))<<32)|uint32_t(y);}
 static bool cell_range(Rect2 r,int& x0,int& y0,int& x1,int& y1){
  if(!r.is_finite()||std::abs(r.position.x)>1e7f||std::abs(r.position.y)>1e7f||std::abs(r.get_end().x)>1e7f||std::abs(r.get_end().y)>1e7f)return false;
  x0=int(std::floor(r.position.x/HUD_CELL));y0=int(std::floor(r.position.y/HUD_CELL));
  x1=int(std::floor(r.get_end().x/HUD_CELL));y1=int(std::floor(r.get_end().y/HUD_CELL));return x1>=x0&&y1>=y0&&uint64_t(x1-x0+1)*uint64_t(y1-y0+1)<=HUD_MAX_CELLS;
 }
 static V anchor(const HudRow& r,float f){
  V p=r.a.lerp(r.b,f)+r.hit;
  p=r.sub_pose?p-r.pose:p+r.pose;
  return r.sub_extra?p-r.extra:p+r.extra;
 }
 static Rect2 hud_rect(const HudRow& r,float f){
  if(r.external)return Rect2(r.raw0.lerp(r.raw1,f)+V(-24,-30),V(64,48));
  Transform2D t=r.basis;t.columns[2]=anchor(r,f);
  return t.xform(r.body);
 }
 bool build_hud(std::vector<HudRow>&& rows){
  hud_rows=std::move(rows);hud_grid.clear();hud_seen.assign(hud_rows.size(),0);hud_query_id=0;
  size_t entries=0;
  for(size_t i=0;i<hud_rows.size();++i){
   auto& r=hud_rows[i];
   // Swept bounding box: interpolation is monotone per coordinate;
   // the fixed pose's additions/subtractions are monotone too. Margin
   // only affects index selection, never the exact intersection test.
   r.swept=hud_rect(r,0).merge(hud_rect(r,1)).grow(.125f);
   int x0,y0,x1,y1;
   if(!cell_range(r.swept,x0,y0,x1,y1))return hud_valid=false;
   entries+=size_t(x1-x0+1)*size_t(y1-y0+1);
   if(entries>HUD_MAX_CELLS)return hud_valid=false;
   for(int y=y0;y<=y1;++y)for(int x=x0;x<=x1;++x)hud_grid[cell_key(x,y)].push_back(int(i));
  }
  ++hud_builds;return hud_valid=true;
 }
 bool query_hud(Rect2 rect,Rect2 view,float f,bool& result){
  result=false;if(!rect.has_area())return true;
  if(!hud_valid||!rect.is_finite()||!view.is_finite()||!std::isfinite(f))return false;
  ++hud_queries;
  int x0,y0,x1,y1;if(!cell_range(rect,x0,y0,x1,y1))return false;
  if(++hud_query_id==0){std::fill(hud_seen.begin(),hud_seen.end(),0);hud_query_id=1;}
  const auto body_view=view.grow(160.f),effect_view=view.grow(460.f);
  for(int y=y0;y<=y1;++y)for(int x=x0;x<=x1;++x){
   auto found=hud_grid.find(cell_key(x,y));if(found==hud_grid.end())continue;
   for(int i:found->second){
    if(hud_seen[i]==hud_query_id)continue;hud_seen[i]=hud_query_id;++hud_tests;
    const auto& r=hud_rows[i];
    if(!r.external&&view.has_area()&&!(r.long_effect?effect_view:body_view).has_point(r.raw0.lerp(r.raw1,f)))continue;
    if(rect.intersects(hud_rect(r,f))){result=true;return true;}
   }
  }
  return true;
 }
 struct Row {
  int64_t id=0,start=0,low=0,high=0;
  int slot=0;float y0=0,y1=0,foot=0;
  std::array<float,STRIDE> data{};
  std::array<float,8> cull{};
 };
 int64_t tick=-1,epoch=-1;
 uint64_t builds=0,hits=0;
 float clock=0;bool individual=false,resident_packet=false;
 PackedVector2Array sizes;
 Dictionary packet;
 godot::String error;
 void reset(){tick=epoch=-1;builds=hits=0;clock=0;packet=Dictionary();sizes.clear();error="";hud_rows.clear();hud_grid.clear();hud_seen.clear();hud_valid=false;hud_queries=hud_tests=hud_builds=0;hud_query_id=0;}
 Dictionary fail(const char* why){error=why;return {};}
 Dictionary copy()const{
  Dictionary out=packet.duplicate();
  for(const char* key:{"live_order","grave_order"})if(!StateStream::copy_field<PackedFloat32Array>(packet,out,key))return {};
  if(resident_packet){
   for(const char* key:{"live_state","grave_state"})if(!StateStream::copy_field<PackedByteArray>(packet,out,key))return {};
  }else for(const char* key:{"live","graves","live_cull","grave_cull"})if(!StateStream::copy_field<PackedFloat32Array>(packet,out,key))return {};
  for(const char* key:{"live_ids","grave_ids"})if(!StateStream::copy_field<PackedInt64Array>(packet,out,key))return {};
  return out;
 }
 // Exact quantized depth schedule for all representable float32
 // interpolation fractions. A stable initial order is the packet row
 // order. Histories record only changed draw ranks, not N*events copies.
 static uint32_t bits(float f){uint32_t b;std::memcpy(&b,&f,sizeof(b));return b;}
 static float fraction(uint32_t b){float f;std::memcpy(&f,&b,sizeof(f));return f;}
 static int64_t depth_key(const Row& r,float f){
  const float y=V(0,r.y0).lerp(V(0,r.y1),f).y+r.foot;
  return int64_t(int(std::clamp(y,-30000.f,30000.f)))*32768+r.slot;
 }
 struct DepthEvent {uint32_t fraction_bits;int row;int64_t key;};
 struct History {uint32_t fraction_bits;int row;};
 static bool order(std::vector<Row>& rows,bool individual,PackedFloat32Array& schedule){
  if(!individual||rows.size()<2)return true;
  std::sort(rows.begin(),rows.end(),[](const Row&a,const Row&b){return a.start<b.start;});
  bool fixed=true;
  for(size_t i=1;i<rows.size();++i){
   const auto&a=rows[i-1];const auto&b=rows[i];
   if(a.high>b.low&&!(a.slot<b.slot&&a.y0==b.y0&&a.y1==b.y1&&a.foot==b.foot)){fixed=false;break;}
  }
  if(fixed)return true;
  const auto last=bits(1.f);const int n=int(rows.size());
  std::vector<DepthEvent> events;events.reserve(rows.size()*2);
  for(int i=0;i<n;++i){
   const auto&r=rows[i];uint32_t previous=0;
   auto key=depth_key(r,0.f);const auto end=depth_key(r,1.f);
   while(key!=end){
    if(previous>=last||events.size()>=MAX_DEPTH_EVENTS)return false;
    uint32_t lo=previous+1,hi=last;
    while(lo<hi){
     const auto mid=lo+(hi-lo)/2;
     if(depth_key(r,fraction(mid))==key)lo=mid+1;else hi=mid;
    }
    const auto next=depth_key(r,fraction(lo));
    if(next==key)return false;
    events.push_back({lo,i,next});previous=lo;key=next;
   }
  }
  std::sort(events.begin(),events.end(),[](const DepthEvent&a,const DepthEvent&b){
   return a.fraction_bits!=b.fraction_bits?a.fraction_bits<b.fraction_bits:a.row<b.row;
  });
  std::vector<int> ranks(n),where(n),dirty;
  std::vector<int64_t> keys(n);
  std::vector<uint8_t> marked(n,0);
  std::vector<std::vector<History>> histories(n);
  size_t count=size_t(n);
  for(int i=0;i<n;++i){ranks[i]=where[i]=i;keys[i]=depth_key(rows[i],0.f);histories[i].push_back({0,i});}
  auto mark=[&](int i){if(!marked[i]){dirty.push_back(i);marked[i]=1;}};
  auto swap_rank=[&](int a,int b){
   std::swap(ranks[a],ranks[b]);where[ranks[a]]=a;where[ranks[b]]=b;mark(a);mark(b);
  };
  // Bounded adjacent rank movements. Never hide a body or approximate an
  // order if pathological teleports exceed the tick's work budget.
  size_t swaps=0;
  for(size_t first=0;first<events.size();){
   size_t end=first+1;while(end<events.size()&&events[end].fraction_bits==events[first].fraction_bits)++end;
   for(size_t j=first;j<end;++j){
    const auto&e=events[j];keys[e.row]=e.key;int at=where[e.row];
    while(at>0&&keys[ranks[at-1]]>e.key){if(++swaps>MAX_ORDER_HISTORY*4)return false;swap_rank(at-1,at);--at;}
    while(at+1<n&&keys[ranks[at+1]]<e.key){if(++swaps>MAX_ORDER_HISTORY*4)return false;swap_rank(at,at+1);++at;}
   }
   for(int rank:dirty){
    if(histories[rank].back().row!=ranks[rank]){
     if(++count>MAX_ORDER_HISTORY)return false;
     histories[rank].push_back({events[first].fraction_bits,ranks[rank]});
    }
    marked[rank]=0;
   }
   dirty.clear();first=end;
  }
  if(count==size_t(n))return true;
  if(schedule.resize(int64_t((count+size_t(n))*4))!=OK)return false;
  auto* dst=schedule.ptrw();size_t cursor=size_t(n);
  for(int rank=0;rank<n;++rank){
   dst[rank*4]=float(cursor);dst[rank*4+1]=float(histories[rank].size());dst[rank*4+2]=dst[rank*4+3]=0;
   for(const auto& e:histories[rank]){
    auto* at=dst+cursor++*4;at[0]=fraction(e.fraction_bits);at[1]=float(e.row);at[2]=at[3]=0;
   }
  }
  return cursor==count+size_t(n);
 }
 static bool pack(const std::vector<Row>& rows,PackedFloat32Array& data,PackedInt64Array& ids,PackedFloat32Array& cull){
  if(data.resize(int64_t(rows.size())*STRIDE)!=OK||ids.resize(int64_t(rows.size()))!=OK||cull.resize(int64_t(rows.size())*8)!=OK)return false;
  auto* dst=data.ptrw();auto* ip=ids.ptrw();auto* cp=cull.ptrw();
  for(const auto& r:rows){*ip++=r.id;std::copy(r.data.begin(),r.data.end(),dst);dst+=STRIDE;std::copy(r.cull.begin(),r.cull.end(),cp);cp+=8;}
  return true;
 }
 static bool pack_resident(const std::vector<Row>& rows,PackedByteArray& data,PackedInt64Array& ids){
  if(data.resize(int64_t(rows.size())*RESIDENT_STRIDE*4)!=OK||ids.resize(int64_t(rows.size()))!=OK)return false;
  auto* dst=data.ptrw();auto* ip=ids.ptrw();
  for(const auto& r:rows){*ip++=r.id;std::memcpy(dst,r.data.data(),STRIDE*4);std::memcpy(dst+STRIDE*4,r.cull.data(),8*4);dst+=RESIDENT_STRIDE*4;}
  return true;
 }
 Dictionary publish(const IndependentBattle::Snapshot& s,int64_t stage_epoch,const PackedVector2Array& atlas_sizes,bool use_individual,bool use_resident=false){
  using namespace CampaignBodyPose;
  if(!s.campaign||stage_epoch<=0||s.units.size()>StateStream::MAX_UNITS||atlas_sizes.size()!=ATLASES||!std::isfinite(s.clock))return fail("input");
  for(int i=0;i<ATLASES;++i){
   const V size=atlas_sizes[i];
   if(!size.is_finite()||size.x<=0||size.y<=0)return fail("atlas_size");
  }
  const int64_t next=int64_t(s.tick);
  if(stage_epoch==epoch&&next==tick&&clock==s.clock&&individual==use_individual&&resident_packet==use_resident&&sizes==atlas_sizes){
   ++hits;error="";return copy();
  }
  if(stage_epoch==epoch&&next<tick)return fail("stale_tick");
  std::vector<Row> live,graves;live.reserve(s.units.size());graves.reserve(s.units.size()/8);
  std::vector<HudRow> hud;hud.reserve(s.units.size());
  int slot=0,external=0,hidden=0;
  for(const auto& u:s.units){
   if(u.role==IndependentBattle::Traveler||u.role==IndependentBattle::BossProxy){
    ++external;
    if(u.role==IndependentBattle::Traveler&&u.hp>0.f&&u.active&&!u.deployment_pending){
     HudRow r;r.raw0=vec(u.previous);r.raw1=vec(u.position);r.external=true;hud.push_back(r);
    }
    continue;
   }
   ++slot;
   const int phase=visual_phase(u,s.clock,true);
   if(phase==0){++hidden;continue;}
   if(u.visual_patient>=0&&size_t(u.visual_patient)>=s.units.size())return fail("patient");
   const auto d=input(s,u,phase,true);
   // Ward facing depends on interpolated origin. Never draw a frozen or
   // approximate direction. General dynamic ward support is a later gate.
   if(d.role==IndependentBattle::Mage&&(d.flags&TroopPoseKernel::WARD)&&d.previous!=d.current)return fail("fraction_dependent_ward");
   TroopPoseKernel::PositionTerms<V> terms;
   auto f=TroopPoseKernel::evaluate(d,s.clock,s.clock,0.0,&terms,u.role==IndependentBattle::Warrior&&u.undead,phase==1?u.walk_distance:-1.0,false);
   PositionChain chain{d.previous,d.current,terms.hit,terms.pose,V(),terms.subtract,false};
   const V point=d.previous.lerp(d.current,0.0);
   Rect2 body,region;layout(u,true,phase,point,f,body,region,&chain);
   Transform2D t(f.rotation,V(f.mirror,1),0,f.point);
   godot::Color color(f.brightness,f.brightness,f.brightness);
   if(authored(u,true))apply_authored(s,u,d,phase,point,f,body,region,t,color,false,&chain);
   apply_phase(s,u,d,phase,point,f,body,region,t,color,&chain);
   if(f.atlas<0||f.atlas>=ATLASES)return fail("atlas_index");
   const V size=atlas_sizes[f.atlas],inset=use_individual?V():V(.5,.5);
   if(region.position.x<0||region.position.y<0||region.get_end().x>size.x||region.get_end().y>size.y)return fail("atlas_region");
   // Canvas rect normalization uses reciprocal scale and adds the
   // normalized extent; triangle-array UVs use endpoint division.
   const V pixel=V(1,1)/size;
   const V lo=use_individual?region.position*pixel:(region.position+inset)/size;
   const V hi=use_individual?lo+region.size*pixel:(region.get_end()-inset)/size;
   Row row;row.id=u.id;row.slot=slot;row.y0=u.previous.y;row.y1=u.position.y;
   row.foot=u.role==IndependentBattle::Giant?33.f:u.role==IndependentBattle::Skeleton?10.f:12.f;
   if(use_individual){
    if(!std::isfinite(row.y0)||!std::isfinite(row.y1)||std::abs(row.y0)>30000||std::abs(row.y1)>30000)return fail("depth_range");
    auto key=[&](float y){return int64_t(int(std::clamp(y,-30000.f,30000.f)))*32768+slot;};
    const float margin=row.y0==row.y1?0.f:.02f;
    row.start=depth_key(row,0.f);
    row.low=key(std::min(row.y0,row.y1)+row.foot-margin);row.high=key(std::max(row.y0,row.y1)+row.foot+margin);
   }
   const V end=body.get_end();
   const auto& x=t.columns[0];const auto& y=t.columns[1];
   row.data={chain.previous.x,chain.previous.y,chain.current.x,chain.current.y,
    x.x,x.y,y.x,y.y,lo.x,lo.y,hi.x,hi.y,body.position.x,body.position.y,end.x,end.y,
    chain.hit.x,chain.hit.y,chain.pose.x,chain.pose.y,chain.extra.x,chain.extra.y,float(f.atlas),
    float((chain.subtract_pose?1:0)|(chain.subtract_extra?2:0)),color.r,color.g,color.b,color.a};
   row.cull={d.previous.x,d.previous.y,d.current.x,d.current.y,
    phase==1&&(u.visual_patient>=0||u.healing_active||u.special_action!=0||s.clock-u.priest_escape_at<.35f)?1.f:0.f,0,0,0};
   if((phase==1||phase==4)&&color.a>.05f){
    HudRow r;r.raw0=d.previous;r.raw1=d.current;r.a=chain.previous;r.b=chain.current;
    r.hit=chain.hit;r.pose=chain.pose;r.extra=chain.extra;r.sub_pose=chain.subtract_pose;r.sub_extra=chain.subtract_extra;
    r.basis=t;r.body=body;r.long_effect=row.cull[4]>0.f;hud.push_back(r);
   }
   for(float v:row.data)if(!std::isfinite(v))return fail("nonfinite");
   for(float v:row.cull)if(!std::isfinite(v))return fail("nonfinite_cull");
   (phase==3?graves:live).push_back(row);
  }
  PackedFloat32Array live_order,grave_order;
  if(!order(live,use_individual,live_order)||!order(graves,use_individual,grave_order))return fail("depth_schedule_budget");
  PackedFloat32Array live_data,grave_data,live_cull,grave_cull;PackedInt64Array live_ids,grave_ids;
  PackedByteArray live_state,grave_state;
  if(use_resident){
   if(!pack_resident(live,live_state,live_ids)||!pack_resident(graves,grave_state,grave_ids))return fail("allocation");
  }else if(!pack(live,live_data,live_ids,live_cull)||!pack(graves,grave_data,grave_ids,grave_cull))return fail("allocation");
  Dictionary fresh;
  fresh["schema"]=use_resident?RESIDENT_SCHEMA:SCHEMA;fresh["epoch"]=stage_epoch;fresh["tick"]=next;fresh["clock"]=s.clock;
  fresh["individual"]=use_individual;fresh["capacity"]=int64_t(s.units.size());
  fresh["external"]=external;fresh["hidden"]=hidden;
  fresh["live_ids"]=live_ids;fresh["grave_ids"]=grave_ids;
  fresh["live_order"]=live_order;fresh["grave_order"]=grave_order;
  if(use_resident){
   fresh["live_state"]=live_state;fresh["grave_state"]=grave_state;
   fresh["payload_bytes"]=int64_t(live_state.size()+grave_state.size()+(live_order.size()+grave_order.size())*4);
  }else{
   fresh["live"]=live_data;fresh["graves"]=grave_data;
   fresh["live_cull"]=live_cull;fresh["grave_cull"]=grave_cull;fresh["cull_bytes"]=int64_t((live_cull.size()+grave_cull.size())*4);
   fresh["payload_bytes"]=int64_t((live_data.size()+grave_data.size()+live_order.size()+grave_order.size())*4);
  }
  PackedVector2Array cached_sizes;if(cached_sizes.resize(ATLASES)!=OK)return fail("allocation");
  std::copy_n(atlas_sizes.ptr(),ATLASES,cached_sizes.ptrw());
  build_hud(std::move(hud));
  packet=fresh;tick=next;epoch=stage_epoch;clock=s.clock;individual=use_individual;resident_packet=use_resident;sizes=cached_sizes;++builds;error="";
  return copy();
 }
 Dictionary statistics()const{
  Dictionary d;d["schema"]=SCHEMA;d["epoch"]=epoch;d["tick"]=tick;d["builds"]=int64_t(builds);d["hits"]=int64_t(hits);d["hud_valid"]=hud_valid;d["hud_builds"]=int64_t(hud_builds);d["hud_queries"]=int64_t(hud_queries);d["hud_tests"]=int64_t(hud_tests);d["hud_cells"]=int64_t(hud_grid.size());d["error"]=error;return d;
 }
};
}
