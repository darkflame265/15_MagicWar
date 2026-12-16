#pragma once
#include "campaign_body_pose.hpp"
#include "engine7_projectile_resident.hpp"
#include <map>
namespace Engine7 {
// Preserve original authored underlay packet order and exact native AA
// commands. The reference and isolated candidate share these rules.
struct UnderlayPacket {
 int kind=0;Vector2 point;float progress=0;
 Transform2D transform;Rect2 body,region;Color ink;
 bool operator==(const UnderlayPacket& o)const{
  return kind==o.kind&&point==o.point&&progress==o.progress&&transform==o.transform&&body==o.body&&region==o.region&&ink==o.ink;
 }
};
struct TargetRingState {
 int64_t id=0;
 bool active=false,flash=false,committed=false;
 float acquired=-IndependentBattle::INF,last_clock=-IndependentBattle::INF,alpha=0;
 int level=0;
};
inline void prepare_threat(TargetRingState& state,const IndependentBattle::Pose& u,float clock,int level){
 const float age=std::max(0.f,clock-state.acquired);
 const float pulse=std::round((.5f+.5f*std::cos(age*CampaignUnitFx::TAU/.8f))*7.f)/7.f;
 const float base=u.player_threat_committed?.40f:.28f;
 state.flash=age<.16f;
 state.alpha=base+.06f*pulse+(state.flash?.10f*(1.f-age/.16f):0.f);
 const float gain=level==1?.65f:level==3?1.30f:1.f;
 state.alpha=std::min(.60f,state.alpha*gain);
 state.last_clock=clock;state.level=level;state.committed=u.player_threat_committed;
}
inline int emit_underlay(RenderWork::Server* rs,RID item,RID ghost_atlas,const std::vector<UnderlayPacket>& packets,bool batch_underlay_arcs){
 using V=Vector2;
 AaStroke::Batch arcs;int arc_count=0,batches=0;
 auto flush_arcs=[&](){
  CampaignUnitFx::stroke_collector=nullptr;
  if(arc_count){arcs.draw(rs,item);arcs=AaStroke::Batch{};arc_count=0;++batches;}
 };
 for(const auto& p:packets){
  if(batch_underlay_arcs&&(p.kind==3||p.kind==0)){
   CampaignUnitFx::stroke_collector=&arcs;
   if(p.kind==3)CampaignUnitFx::arc(rs,item,p.point,23,.15f,CampaignUnitFx::PI-.15f,15,CampaignUnitFx::rgb(131,255,242,.75f),2.f);
   else CampaignUnitFx::arc(rs,item,p.point,18,0,CampaignUnitFx::TAU,18,CampaignUnitFx::rgb(217,169,255,128/255.f),1.6f);
   if(++arc_count==32)flush_arcs();
   continue;
  }
  flush_arcs();
  if(p.kind==3)CampaignUnitFx::arc(rs,item,p.point,23,.15f,CampaignUnitFx::PI-.15f,15,CampaignUnitFx::rgb(131,255,242,.75f),2.f);
  else if(p.kind==0)CampaignUnitFx::arc(rs,item,p.point,18,0,CampaignUnitFx::TAU,18,CampaignUnitFx::rgb(217,169,255,128/255.f),1.6f);
  else if(p.kind==1){CampaignUnitFx::Counts ignored;CampaignUnitFx::draw_rise(rs,item,p.point,p.progress,ignored);}
  else if(p.kind==4){
   rs->canvas_item_add_set_transform(item,Transform2D(0,V(1,.49f),0,p.point));
   rs->canvas_item_add_circle(item,V(),p.progress,p.ink,true);
   rs->canvas_item_add_set_transform(item,Transform2D());
  }else{
   rs->canvas_item_add_set_transform(item,p.transform);
   rs->canvas_item_add_texture_rect_region(item,p.body,ghost_atlas,p.region,p.ink,false,true);
   rs->canvas_item_add_set_transform(item,Transform2D());
  }
 }
 flush_arcs();return batches;
}
// Tick-resident exact protected arc offsets. The entire swept anchor
// and AA intermediates must stay on the same signed float32 lattice.
// Four parity variants preserve round-to-even ties.
struct ProtectedArcCache {
 using V=Vector2;
 static constexpr int N=15,VERTICES=104,WIDTH=4*VERTICES,MAX_ROWS=576;
 RID texture;
 std::map<std::pair<int,int>,int> lookup;
 std::vector<V> offsets;
 int height=0,uploaded=0;
 static int axis_bin(float a,float b){
  if(!std::isfinite(a)||!std::isfinite(b)||a==0||b==0||(a<0)!=(b<0))return 0;
  const int e=std::ilogb(std::abs(a));
  if(e<6||e>16||std::ilogb(std::abs(b))!=e)return 0;
  const double lo=std::ldexp(1.0,e),hi=lo*2;
  if(std::min(std::abs(double(a)),std::abs(double(b)))-32<=lo||
     std::max(std::abs(double(a)),std::abs(double(b)))+32>=hi)return 0;
  return a<0?-e:e;
 }
 static float anchor(int bin,int parity){
  const int e=std::abs(bin);
  const float v=std::ldexp(1.5f,e)+float(parity)*std::ldexp(1.f,e-23);
  return bin<0?-v:v;
 }
 static bool build(V center,std::array<V,VERTICES>& out){
  PackedVector2Array path;if(path.resize(N)!=OK)return false;
  const auto* directions=CampaignUnitFx::fixed_basis(.15f,CampaignUnitFx::PI-.15f,N);
  if(!directions)return false;
  for(int i=0;i<N;++i)path.ptrw()[i]=center+directions[i]*23.f;
  if(path[0].is_equal_approx(path[N-1]))return false;
  AaStroke::Batch stroke;stroke.stroke(path,Color(1,1,1,1),2.f);
  if(stroke.vertices.size()!=VERTICES)return false;
  for(int i=0;i<VERTICES;++i){
   const int strip=i<34?0:i<69?1:2,j=strip==0?i:strip==1?i-34:i-69;
   const bool opaque=strip==0?(j>=2&&j<32):(j>=2&&j<=32&&j%2==0);
   if(stroke.colors[i].a!=(opaque?1.f:0.f))return false;
   out[i]=stroke.vertices[i]-center;
  }
  return true;
 }
 int get(V a,V b){
  const int x=axis_bin(a.x,b.x),y=axis_bin(a.y,b.y);
  if(!x||!y)return 0;
  const auto key=std::make_pair(x,y);
  auto found=lookup.find(key);if(found!=lookup.end())return found->second+1;
  if(lookup.size()>=MAX_ROWS)return 0;
  std::array<V,WIDTH> row{};
  for(int parity=0;parity<4;++parity){
   const V center(anchor(x,parity&1),anchor(y,parity>>1));
   std::array<V,VERTICES> v;
   if(!build(center,v))return 0;
   std::copy(v.begin(),v.end(),row.begin()+parity*VERTICES);
  }
  const int id=int(lookup.size());
  offsets.insert(offsets.end(),row.begin(),row.end());lookup.emplace(key,id);
  return id+1;
 }
 bool upload(RenderingServer* rs,RID material){
  if(lookup.empty()||uploaded==int(lookup.size()))return true;
  int next_height=1;while(next_height<int(lookup.size()))next_height*=2;
  PackedByteArray bytes;
  if(bytes.resize(int64_t(WIDTH)*next_height*8)!=OK)return false;
  bytes.fill(0);std::memcpy(bytes.ptrw(),offsets.data(),offsets.size()*sizeof(V));
  Ref<Image> image=Image::create_from_data(WIDTH,next_height,false,Image::FORMAT_RGF,bytes);
  if(image.is_null()||image->is_empty())return false;
  if(!texture.is_valid()||next_height!=height){
   RID next=rs->texture_2d_create(image);if(!next.is_valid())return false;
   rs->material_set_param(material,StringName("protected_arcs"),next);
   if(texture.is_valid())rs->free_rid(texture);texture=next;height=next_height;
  }else rs->texture_2d_update(texture,image,0);
  uploaded=int(lookup.size());return true;
 }
 void release(RenderingServer* rs){if(rs&&texture.is_valid())rs->free_rid(texture);*this=ProtectedArcCache{};}
};
struct UnderlayResident {
 using V=Vector2;
 struct Candidate {
  size_t slot;int phase;bool threat,mage,rise,ghost,ally,long_effect;
 };
 struct History {int64_t id=0;TargetRingState state;};
 struct GhostStyle {
  V hit,origin,axis;
  Rect2 body,region;
  Transform2D basis;
  Color ink;
  bool valid=false;
 };
 // Only authored dash effects use these entries, by immutable roster slot.
 std::vector<GhostStyle> ghost_styles;
 uint64_t ghost_preparations=0;
 std::vector<History> history;
 std::vector<Candidate> candidates,selected;
 struct CpuRun {RID item;size_t begin=0,end=0;int order=0;std::vector<UnderlayPacket> previous;};
 std::vector<Candidate> cpu_candidates;
 std::vector<CpuRun> cpu_runs;
 std::vector<UnderlayPacket> packets;
 int active_cpu_runs=0;
 ProjectileResident threat_gpu;
 ProtectedArcCache protected_cache;
 int exact_protected_rows=0;
 RID parent,layer_root,atlas,ghost_atlas;
 V atlas_size,shield_center,selection_center;
 float shield_radius=-1,selection_radius=-1;
 int64_t tick=-1,epoch=-1;
 float clock=0;
 int level=-1;
 bool gpu_arcs=true,root_visible=false,ghost_bound=false,shield_uniform_valid=false;
 V uniform_center;float uniform_radius=0;
 int mage_rows=0,protected_rows=0,ghost_rows=0,rise_rows=0;
 bool selection_valid=false,gpu_mode=false,cpu_valid=false,last_batch=true;
 double last_fraction=-1;
 Rect2 last_view;
 uint64_t scans=0,selections=0,cpu_visits=0,cpu_builds=0,cpu_hits=0,frames=0,rejections=0;
 int threat_count=0,committed_count=0,flash_count=0;
 std::array<int,5> kinds{};
 String error;
 void hide(RenderingServer* rs){threat_gpu.hide(rs);if(rs&&layer_root.is_valid()&&root_visible){rs->canvas_item_set_visible(layer_root,false);root_visible=false;}}
 void release(RenderingServer* rs){
  threat_gpu.release(rs);protected_cache.release(rs);
  if(rs){for(auto& r:cpu_runs)if(r.item.is_valid()){rs->canvas_item_clear(r.item);rs->free_rid(r.item);}
   if(layer_root.is_valid())rs->free_rid(layer_root);
  }
  *this=UnderlayResident{};
 }
 void clear_history(){history.clear();level=-1;selection_valid=false;cpu_valid=false;}
 bool reject(RenderingServer* rs,const char* why){hide(rs);cpu_valid=false;selection_valid=false;error=why;++rejections;return false;}
 void import_history(const std::vector<TargetRingState>& source){
  history.clear();history.reserve(source.size());
  for(const auto& state:source)history.push_back({state.id,state});
  level=-1;selection_valid=false;cpu_valid=false;
 }
 void export_history(std::vector<TargetRingState>& target)const{
  target.resize(history.size());
  for(size_t i=0;i<history.size();++i){target[i]=history[i].state;target[i].id=history[i].id;}
 }
 bool scan(const IndependentBattle::Snapshot& s,int next_level){
  if(next_level==0)history.clear();
  else if(history.size()<s.units.size())history.resize(s.units.size());
  candidates.clear();ghost_styles.clear();ghost_styles.resize(s.units.size());threat_count=committed_count=flash_count=0;
  for(size_t i=0;i<s.units.size();++i){
   const auto& u=s.units[i];
   if(u.role==IndependentBattle::Traveler||u.role==IndependentBattle::BossProxy)continue;
   const int phase=CampaignBodyPose::visual_phase(u,s.clock,true);
   bool threat=false;
   if(next_level>0){
    auto& h=history[i];if(h.id!=u.id){h={};h.id=u.id;}
    auto& state=h.state;const bool active=phase==1&&u.player_threat;
    if(active&&!state.active){state.acquired=s.clock;state.last_clock=-IndependentBattle::INF;}
    state.active=active;
    if(active){prepare_threat(state,u,s.clock,next_level);threat=true;++threat_count;committed_count+=u.player_threat_committed;flash_count+=state.flash;}
   }
   const bool mage=phase==1&&u.role==IndependentBattle::Mage&&!u.undead;
   const bool rise=phase==4&&!u.player_raised;
   const bool ghost=phase==1&&CampaignBodyPose::authored(u,true)&&u.role!=IndependentBattle::Giant&&(u.special_action==4||u.special_action==5);
   const bool ally=phase==1&&u.team==0;
   const bool long_effect=phase==1&&(u.visual_patient>=0||u.healing_active||u.special_action!=0||s.clock-u.priest_escape_at<.35f);
   if(!threat&&!mage&&!rise&&!ghost&&!ally)continue;
   const V a=CampaignBodyPose::vec(u.previous),b=CampaignBodyPose::vec(u.position);
   if(!a.is_finite()||!b.is_finite()||!std::isfinite(u.radius)||u.radius<=0)return false;
   if(ghost){
    // Prepare the authored dash style once per tick.
    const auto d=CampaignBodyPose::input(s,u,phase,true);
    auto pose=TroopPoseKernel::evaluate<V>(d,s.clock,s.clock,0.0,nullptr,false,u.walk_distance,true);
    Rect2 body,region;CampaignBodyPose::layout(u,true,phase,a,pose,body,region);
    Transform2D t;Color color(pose.brightness,pose.brightness,pose.brightness);
    const auto extras=CampaignBodyPose::apply_authored(s,u,d,phase,a,pose,body,region,t,color,true);
    if(!extras.ghosts)return false;
    auto& g=ghost_styles[i];
    g.hit=d.hit_direction*(std::clamp(1.f-(s.clock-u.hit)/.12f,0.f,1.f)*5.f);
    g.origin=CampaignBodyPose::vec(u.special_origin);g.axis=CampaignBodyPose::vec(u.special_axis);
    if(!g.hit.is_finite()||!g.origin.is_finite()||!g.axis.is_finite())return false;
    g.basis=Transform2D(extras.ghost_rotation,V(extras.ghost_flip,1),0,V());
    g.body=body;g.region=region;g.ink=u.team==0?CampaignUnitFx::rgb(211,228,249):CampaignUnitFx::rgb(255,228,190);
    g.valid=true;++ghost_preparations;
   }
   candidates.push_back({i,phase,threat,mage,rise,ghost,ally,long_effect});
  }
  ++scans;return true;
 }
 bool select(const IndependentBattle::Snapshot& s,V center,float radius){
  selected.clear();bool mixed=false;
  for(auto c:candidates){
   const auto& u=s.units[c.slot];
   // Conservative swept AABB includes every point tested by the original
   // shield-distance predicate. Tiny margin covers float32 interpolation.
   if(c.ally&&radius>0){
    const V a=CampaignBodyPose::vec(u.previous),b=CampaignBodyPose::vec(u.position);
    const Rect2 box(a.min(b),a.max(b)-a.min(b));
    c.ally=box.grow(radius+.02f).has_point(center);
   }else c.ally=false;
   if(c.threat||c.mage||c.rise||c.ghost||c.ally){selected.push_back(c);mixed|=(!gpu_arcs&&(c.rise||c.mage||c.ally));}
  }
  gpu_mode=!mixed;++selections;return true;
 }
 bool submit_layers(RenderingServer* rs,const IndependentBattle::Snapshot& s,int64_t stage){
  // Preserve every original threat -> ghost -> rise -> protected -> mage
  // transition, even when CPU and GPU commands interleave in roster order.
  // No per-frame threat traversal. Cap pathological fragmentation instead
  // of silently reordering translucent effects.
  std::vector<ProjectileResident::Row> rows;rows.reserve(selected.size());
  std::vector<ProjectileResident::Span> spans;
  std::vector<int> gpu_orders;
  cpu_candidates.clear();active_cpu_runs=0;
  int order=0,last_kind=-1,last_mesh=-1;
  mage_rows=protected_rows=ghost_rows=rise_rows=exact_protected_rows=0;
  V lo,hi;bool first=true;
  auto append_gpu=[&](const ProjectileResident::Row& row,int mesh,V a,V b){
   if(rows.size()>=ProjectileResident::MAX_ROWS)return false;
   if(last_kind!=0||last_mesh!=mesh){
    if(order>=(gpu_mode?ProjectileResident::MAX_ROWS:ProjectileResident::MAX_RUNS))return false;
    spans.push_back({int(rows.size()),0,mesh});gpu_orders.push_back(order++);last_kind=0;last_mesh=mesh;
   }
   rows.push_back(row);++spans.back().count;
   if(first){lo=a.min(b);hi=a.max(b);first=false;}else{lo=lo.min(a).min(b);hi=hi.max(a).max(b);}
   return true;
  };
  auto append_cpu=[&](Candidate c){
   if(last_kind!=1){
    if(order>=(gpu_mode?ProjectileResident::MAX_ROWS:ProjectileResident::MAX_RUNS))return false;
    if(size_t(active_cpu_runs)==cpu_runs.size())cpu_runs.emplace_back();
    auto& run=cpu_runs[active_cpu_runs++];
    run.begin=run.end=cpu_candidates.size();run.order=order++;last_kind=1;
   }
   c.threat=false;cpu_candidates.push_back(c);cpu_runs[active_cpu_runs-1].end=cpu_candidates.size();return true;
  };
  for(auto c:selected){
   const auto& u=s.units[c.slot];
   const V a=CampaignBodyPose::vec(u.previous),b=CampaignBodyPose::vec(u.position);
   const float long_effect=c.long_effect?1.f:0.f;
   if(c.threat){
    const auto& state=history[c.slot].state;
    const float radius=std::max(1.f,u.radius+.2f),r=std::max(0.f,radius-1.25f*.25f),border=2*r<1.f?1.25f*(2*r)*.5f:1.25f;
    const float foot=u.role==IndependentBattle::Giant?33.f:u.role==IndependentBattle::Skeleton?10.f:12.f;
    if(!append_gpu({a.x,a.y,b.x,b.y,.93f,.24f,.29f,state.alpha,0,0,0,0,r,r+border,foot,0,5,1,long_effect,0},4,a,b))return false;
   }
   if(c.ghost){
    const auto& g=ghost_styles[c.slot];
    if(!g.valid||g.body!=Rect2(-34,-51,68,68)||g.region.size!=V(192,192))return false;
    for(int i=3;i>=1;--i){
     if(!append_gpu({a.x,a.y,b.x,b.y,g.basis.columns[0].x,g.basis.columns[0].y,g.basis.columns[1].x,g.basis.columns[1].y,
      g.region.position.x,g.region.position.y,g.axis.x,g.axis.y,g.hit.x,g.hit.y,g.origin.x,g.origin.y,8,float(i),long_effect,float(u.team)},0,a,b))return false;
     ++ghost_rows;
    }
   }
   if(c.rise&&gpu_arcs){
    const float progress=std::clamp(1.f-(u.rise_until-s.clock)/.4f,0.f,1.f),fade=1-progress;
    auto ink=CampaignUnitFx::rgb(147,245,205,fade*.82f);
    if(!append_gpu({a.x,a.y,b.x,b.y,ink.r,ink.g,ink.b,ink.a,0,0,0,0,ProjectileResident::width_aa(2.8f),13+progress*11,0,0,9,1,0,0},7,a,b))return false;
    ink=CampaignUnitFx::rgb(183,155,120,fade*.76f);
    for(int i=0;i<7;++i){
     V direction=CampaignUnitFx::axis(i*CampaignUnitFx::TAU/7+.6f);direction.y*=.5f;
     const V offset=direction*(7+progress*(15+i%3*4));
     if(!append_gpu({a.x,a.y,b.x,b.y,ink.r,ink.g,ink.b,ink.a,0,0,0,0,2.7f-progress*1.5f,offset.x,offset.y,std::sin(progress*CampaignUnitFx::PI)*(8+i%4*4),10,1,0,0},8,a,b))return false;
    }
    ink=CampaignUnitFx::rgb(147,245,205,fade*.85f);
    for(int i=0;i<3;++i){
     if(!append_gpu({a.x,a.y,b.x,b.y,ink.r,ink.g,ink.b,ink.a,float(-12+i*12),-progress*(22+i*8),1,-6,ProjectileResident::width_aa(1.75f),0,0,0,11,1,0,0},3,a,b))return false;
    }
    rise_rows+=11;
   }
   if(!gpu_arcs&&(c.rise||c.mage||c.ally)){
    auto native=c;native.ghost=false;
    if(!append_cpu(native))return false;
   }
   if(gpu_arcs){
    if(c.ally){
     const auto ink=CampaignUnitFx::rgb(131,255,242,.75f);
     const int exact=protected_cache.get(a,b);
     if(exact)++exact_protected_rows;
     if(!append_gpu({a.x,a.y,b.x,b.y,ink.r,ink.g,ink.b,ink.a,0,0,0,0,ProjectileResident::width_aa(2.f),float(exact),0,0,7,1,long_effect,0},6,a,b))return false;
     ++protected_rows;
    }
    if(c.mage){
     const auto ink=CampaignUnitFx::rgb(217,169,255,128/255.f);
     if(!append_gpu({a.x,a.y,b.x,b.y,ink.r,ink.g,ink.b,ink.a,0,0,0,0,ProjectileResident::width_aa(1.6f),0,0,0,6,1,long_effect,0},5,a,b))return false;
     ++mage_rows;
    }
   }
  }
  if(!layer_root.is_valid()){
   layer_root=rs->canvas_item_create();if(!layer_root.is_valid())return false;root_visible=true;
   rs->canvas_item_set_parent(layer_root,parent);rs->canvas_item_set_z_as_relative_to_parent(layer_root,false);
   rs->canvas_item_set_z_index(layer_root,-30);rs->canvas_item_set_draw_index(layer_root,-3);rs->canvas_item_set_interpolated(layer_root,false);
  }
  if(!threat_gpu.submit_rows(rs,stage,int64_t(s.tick),s.clock,layer_root,atlas,atlas_size,rows,spans,lo,hi,0,gpu_mode,true,0,gpu_mode?nullptr:&gpu_orders))return false;
  if(!protected_cache.upload(rs,threat_gpu.material))return false;
  if(!ghost_bound&&threat_gpu.material.is_valid()){rs->material_set_param(threat_gpu.material,StringName("ghost_atlas"),ghost_atlas);ghost_bound=true;}
  for(size_t i=0;i<cpu_runs.size();++i){
   auto& run=cpu_runs[i];
   if(i>=size_t(active_cpu_runs)){if(run.item.is_valid())rs->canvas_item_set_visible(run.item,false);continue;}
   if(!run.item.is_valid()){
    run.item=rs->canvas_item_create();if(!run.item.is_valid())return false;
    rs->canvas_item_set_parent(run.item,layer_root);rs->canvas_item_set_z_as_relative_to_parent(run.item,true);rs->canvas_item_set_z_index(run.item,0);
    rs->canvas_item_set_interpolated(run.item,false);
   }
   rs->canvas_item_set_draw_index(run.item,run.order);
  }
  return true;
 }
 bool present_cpu(RenderingServer* rs,const IndependentBattle::Snapshot& s,double f,Rect2 view,bool batch_arcs){
  if(cpu_valid&&last_fraction==f&&last_view==view&&last_batch==batch_arcs){
   ++cpu_hits;return true;
  }
  kinds={};kinds[4]=threat_count;
  const bool use_view=view.has_area();const Rect2 body_view=view.grow(160.f),effect_view=view.grow(460.f);
  for(int i=0;i<active_cpu_runs;++i){
  auto& run=cpu_runs[i];packets.clear();
  auto add=[&](UnderlayPacket p){++kinds[p.kind];packets.push_back(std::move(p));};
  for(size_t index=run.begin;index<run.end;++index){
   const auto& c=cpu_candidates[index];
   ++cpu_visits;
   const auto& u=s.units[c.slot];const V point=CampaignBodyPose::vec(u.previous).lerp(CampaignBodyPose::vec(u.position),float(f));
   if(use_view&&!(c.long_effect?effect_view:body_view).has_point(point))continue;
   if(c.rise){UnderlayPacket p;p.kind=1;p.point=point;p.progress=std::clamp(1.f-(u.rise_until-s.clock)/.4f,0.f,1.f);add(p);}
   if(c.ally&&point.distance_squared_to(shield_center)<=shield_radius*shield_radius){UnderlayPacket p;p.kind=3;p.point=point;add(p);}
   if(c.mage){UnderlayPacket p;p.point=point;add(p);}
  }
  if(packets!=run.previous||last_batch!=batch_arcs||!cpu_valid){
   rs->canvas_item_clear(run.item);RenderWork::Server server{rs,nullptr};emit_underlay(&server,run.item,ghost_atlas,packets,batch_arcs);
   run.previous.swap(packets);++cpu_builds;
  }else ++cpu_hits;
  rs->canvas_item_set_visible(run.item,!run.previous.empty());
  }
  cpu_valid=true;last_fraction=f;last_view=view;last_batch=batch_arcs;return true;
 }
 bool present(RenderingServer* rs,const IndependentBattle::Snapshot& s,int64_t stage,RID root,RID source,V size,RID ghosts,double f,Rect2 view,int next_level,V center,float radius,bool batch_arcs){
  if(!s.campaign||s.units.size()>StateStream::MAX_UNITS||!std::isfinite(s.clock)||!std::isfinite(f)||!view.is_finite()||!center.is_finite()||!std::isfinite(radius)||radius<0||!root.is_valid()||!source.is_valid()||!ghosts.is_valid()||!size.is_finite()||size.x<=0||size.y<=0||stage<=0||next_level<0||next_level>3)return reject(rs,"input");
  if(parent.is_valid()&&(parent!=root||atlas!=source||ghost_atlas!=ghosts||atlas_size!=size||epoch!=stage))return reject(rs,"owner");
  parent=root;atlas=source;ghost_atlas=ghosts;atlas_size=size;epoch=stage;
  if(int64_t(s.tick)<tick)return reject(rs,"stale");
  const bool new_state=int64_t(s.tick)!=tick||s.clock!=clock||next_level!=level;
  if(new_state){
   if(!scan(s,next_level))return reject(rs,"snapshot");
   tick=int64_t(s.tick);clock=s.clock;level=next_level;selection_valid=false;
  }
  // Unbatched diagnostic reference uses Godot polylines; keep its
  // original command path rather than claiming mesh parity for it.
  if(gpu_arcs!=batch_arcs){gpu_arcs=batch_arcs;selection_valid=false;}
  // Conservative retained shield envelope. Small render-interpolated
  // player movements only change shader uniforms. Exact distance remains
  // in the GPU; the expanded selection never excludes an eligible ally.
  constexpr float padding=32.f;
  const bool inside=radius==0.f&&selection_radius==0.f||
   radius>0.f&&selection_radius>0.f&&center.distance_to(selection_center)+radius<=selection_radius-.02f;
  shield_center=center;shield_radius=radius;
  if(!selection_valid||(gpu_arcs?!inside:center!=selection_center||radius!=selection_radius)){
   selection_center=center;selection_radius=gpu_arcs&&radius>0?radius+padding:radius;
   select(s,selection_center,selection_radius);cpu_valid=false;
   if(!submit_layers(rs,s,stage))return reject(rs,"underlay_run_budget_or_submit");
   selection_valid=true;
  }
  f=std::clamp(f,0.0,1.0);
  if(threat_gpu.material.is_valid()&&threat_gpu.rows>0){
   static const StringName center_key("shield_center"),radius_key("shield_radius_squared");
   if(!shield_uniform_valid||uniform_center!=shield_center){rs->material_set_param(threat_gpu.material,center_key,shield_center);uniform_center=shield_center;}
   const float squared=shield_radius*shield_radius;
   if(!shield_uniform_valid||uniform_radius!=squared){rs->material_set_param(threat_gpu.material,radius_key,squared);uniform_radius=squared;}
   shield_uniform_valid=true;
  }
  if(!threat_gpu.update_frame(rs,f,view))return reject(rs,"threat_frame");
  if(active_cpu_runs){
   if(!present_cpu(rs,s,f,view,batch_arcs))return reject(rs,"mixed_underlay");
  }else{kinds={};kinds[4]=threat_count;}
  if(!root_visible){rs->canvas_item_set_visible(layer_root,true);root_visible=true;}
  ++frames;error="";return true;
 }
 Dictionary statistics()const{
  Dictionary d;d["tick"]=tick;d["epoch"]=epoch;d["scans"]=int64_t(scans);d["selections"]=int64_t(selections);
  d["cpu_visits"]=int64_t(cpu_visits);d["cpu_builds"]=int64_t(cpu_builds);d["cpu_hits"]=int64_t(cpu_hits);
  d["gpu_mode"]=gpu_mode;d["gpu_rows"]=threat_gpu.rows;d["gpu_runs"]=threat_gpu.active_runs;d["source_runs"]=threat_gpu.source_runs;d["packed_pages"]=threat_gpu.packed_pages;d["page_builds"]=int64_t(threat_gpu.page_builds);d["page_reuses"]=int64_t(threat_gpu.page_reuses);d["cpu_runs"]=active_cpu_runs;d["cpu_candidates"]=int64_t(cpu_candidates.size());d["gpu_uploads"]=int64_t(threat_gpu.uploads);d["gpu_bytes"]=int64_t(threat_gpu.bytes);
  d["candidates"]=int64_t(selected.size());d["threats"]=threat_count;d["committed"]=committed_count;d["flashes"]=flash_count;
  d["ghost_preparations"]=int64_t(ghost_preparations);d["gpu_ghost_rows"]=ghost_rows;d["gpu_rise_rows"]=rise_rows;d["gpu_mage_rows"]=mage_rows;d["gpu_protected_rows"]=protected_rows;d["exact_protected_rows"]=exact_protected_rows;d["protected_cache_rows"]=int64_t(protected_cache.lookup.size());d["mage"]=kinds[0];d["rise"]=kinds[1];d["ghost"]=kinds[2];d["protected"]=kinds[3];d["threat_rows"]=kinds[4];
  d["frames"]=int64_t(frames);d["rejections"]=int64_t(rejections);d["error"]=error;return d;
 }
};
}
