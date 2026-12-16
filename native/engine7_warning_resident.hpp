#pragma once
// Tick-published ranged warning candidates, ordered by original arrival/id.
// Selection is by attack (not individual ray); all rays of selected attacks
// are emitted. Camera updates inspect only cached warning candidates, not
// the unit roster, and only changed selections rebuild the GPU rows.
#include "engine7_projectile_resident.hpp"
namespace Engine7 {
struct WarningStyle {
 using V=Vector2;
 static bool append_ray(V start,V end,PackedVector2Array& lines,int max_points=131072){
  const V delta=end-start;const float length=delta.length();
  if(!std::isfinite(length))return false;
  if(length<=.01f)return true;
  if(double(length)/24.0>max_points/2||lines.size()+2*std::ceil(double(length)/24.0)>max_points)return false;
  const V axis=delta/length;
  for(float d=0;d<length;d+=24.f){lines.append(start+axis*d);lines.append(start+axis*std::min(d+12.f,length));}
  return true;
 }
};
struct WarningResident {
 using V=Vector2;
 struct Candidate {
  int64_t id;float arrival;bool locked;int count;
  V origin;std::array<V,5> ends;
 };
 // Unbatched diagnostic mode retains the original canvas path.
 struct CastKey {
  size_t slot;V point,target;bool target_visible;
  bool operator==(const CastKey& b)const{return slot==b.slot&&point==b.point&&target==b.target&&target_visible==b.target_visible;}
 };
 ProjectileResident lines,cast_gpu;
 RID cast_paths;
 int path_height=0,path_references=0,path_unique=0;
 std::vector<PathPool::Path> previous_paths;
 uint64_t path_bytes=0,path_reuses=0;
 bool gpu_cast_mode=false;
 uint64_t cast_uploads=0;
 int gpu_cast_count=0;
 RID cast_item;
 std::vector<size_t> cast_candidates;
 std::vector<CastKey> cast_keys;
 bool cast_valid=false,cast_batch=true;
 int64_t cast_tick=-1;
 double cast_fraction=-1;
 Rect2 cast_view;
 uint64_t cast_builds=0,cast_hits=0,cast_visits=0;
 std::vector<Candidate> candidates;
 std::vector<int64_t> selected;
 int64_t tick=-1,epoch=-1,rejected_tick=-1;
 RID parent,atlas;
 V source_size;
 Rect2 last_view;
 int last_limit=-1;
 bool selection_valid=false;
 uint64_t scans=0,selections=0,selection_hits=0,selected_reuses=0;
 int locked_count=0;
 String error;
 void hide(RenderingServer* rs){
  lines.hide(rs);cast_gpu.hide(rs);if(rs&&cast_item.is_valid())rs->canvas_item_set_visible(cast_item,false);
 }
 void release(RenderingServer* rs){
  lines.release(rs);cast_gpu.release(rs);if(rs&&cast_paths.is_valid())rs->free_rid(cast_paths);if(rs&&cast_item.is_valid()){rs->canvas_item_clear(cast_item);rs->free_rid(cast_item);}
  *this=WarningResident{};
 }
 bool reject(RenderingServer* rs,const char* why){hide(rs);selection_valid=false;cast_valid=false;error=why;return false;}
 bool publish_cast_gpu(RenderingServer* rs,const IndependentBattle::Snapshot& s,int64_t stage,RID root,RID source,V size){
  std::vector<ProjectileResident::Row> rows;
  std::vector<ProjectileResident::Span> spans;
  PathPool pool;auto& paths=pool.values;
  V lo,hi;bool first=true;
  auto append=[&](const ProjectileResident::Row& row,int mesh,V a,V b){
   if(rows.size()>=ProjectileResident::MAX_ROWS)return false;
   if(spans.empty()||spans.back().kind!=mesh){
    if(spans.size()>=ProjectileResident::MAX_ROWS)return false;
    spans.push_back({int(rows.size()),0,mesh});
   }
   rows.push_back(row);++spans.back().count;
   if(first){lo=a.min(b);hi=a.max(b);first=false;}else{lo=lo.min(a).min(b);hi=hi.max(a).max(b);}
   return true;
  };
  for(size_t i:cast_candidates){
   const auto& u=s.units[i];
   const bool priest=u.role==IndependentBattle::Cleric;
   const float progress=CampaignUnitFx::clamp01(1-(priest?(u.heal-s.clock)/.6f:(u.fire-s.clock)/.8f));
   const float opacity=.35f+.55f*progress;
   const Color ink=u.undead?CampaignUnitFx::rgb(147,245,205):priest?CampaignUnitFx::rgb(255,211,115):CampaignUnitFx::rgb(190,105,255);
   const V a=CampaignUnitFx::v(u.previous),b=CampaignUnitFx::v(u.position);
   const bool long_effect=u.visual_patient>=0||u.healing_active||u.special_action!=0||s.clock-u.priest_escape_at<.35f;
   if(!a.is_finite()||!b.is_finite())return false;
   V p=a,q=b;
   bool target=false;
   auto arc=[&](int n,int mesh,float radius,float start,float end,float flatten,Color color,float width,bool triangle=false){
    PathPool::Path offsets{};
    for(int k=0;k<n;++k){
     const float angle=triangle?-CampaignUnitFx::PI*.5f+CampaignUnitFx::TAU*k/3.f:start+(end-start)*float(k)/float(n-1);
     V offset=CampaignUnitFx::axis(angle)*radius;offset.y*=flatten;offsets[k]=offset;
    }
    // Match the world-space loop test, not a rounded progress threshold.
    const int path=pool.add(offsets);if(path<0)return false;
    const bool loop=mesh!=10;
    if(mesh==10&&progress==1.f)return false; // open topology cannot represent closed stroke
    return append({p.x,p.y,q.x,q.y,color.r,color.g,color.b,color.a,a.x,a.y,b.x,b.y,ProjectileResident::width_aa(width),float(path),float(n),loop?1.f:0.f,target?14.f:12.f,1,long_effect?1.f:0.f,0},mesh,p,q);
   };
   auto line=[&](V half,Color color,float width){
    return append({p.x,p.y,q.x,q.y,color.r,color.g,color.b,color.a,a.x,a.y,b.x,b.y,ProjectileResident::width_aa(width),half.x,half.y,0,target?15.f:13.f,1,long_effect?1.f:0.f,0},3,p,q);
   };
   using namespace CampaignUnitFx;
   if(!arc(32,9,31,0,TAU,.52f,alpha(ink,opacity),2.3f)||
      !arc(24,11,24,0,TAU,.52f,alpha(ink,opacity*.65f),1.2f)||
      !arc(32,10,34,-PI*.5f,-PI*.5f+TAU*std::max(.02f,progress),.52f,alpha(ink,opacity),2.8f))return false;
   if(!priest){
    if(!arc(4,12,23,0,TAU,.52f,alpha(ink,opacity),1.5f,true))return false;
   }else{
    if(!line(V(8,0),alpha(ink,opacity),2)||!line(V(0,5),alpha(ink,opacity),2))return false;
    const auto& patient=s.units[size_t(u.visual_patient)];p=v(patient.previous);q=v(patient.position);target=true;
    if(!p.is_finite()||!q.is_finite())return false;
    if(!arc(20,13,16,0,TAU,.55f,alpha(ink,.65f),1.6f)||!line(V(6,0),ink,1.8f)||!line(V(0,6),ink,1.8f))return false;
   }
  }
  if(!cast_gpu.submit_rows(rs,stage,int64_t(s.tick),s.clock,root,source,size,rows,spans,lo,hi,-10))return false;
  path_references=pool.references;path_unique=int(paths.size());
  if(!paths.empty()&&cast_paths.is_valid()&&pool.same(previous_paths)){++path_reuses;}
  else if(!paths.empty()){
   const int need=(int(paths.size())+127)/128,old=path_height;
   if(path_height<need){path_height=1;while(path_height<need)path_height*=2;}
   PackedByteArray data;if(data.resize(int64_t(4096)*path_height*16)!=OK)return false;data.fill(0);
   auto* out=reinterpret_cast<float*>(data.ptrw());
   for(size_t j=0;j<paths.size();++j)for(int k=0;k<32;++k){
    const size_t index=(j*32+k)*4;out[index]=paths[j][k].x;out[index+1]=paths[j][k].y;
   }
   Ref<Image> image=Image::create_from_data(4096,path_height,false,Image::FORMAT_RGBAF,data);
   if(image.is_null()||image->is_empty())return false;
   if(!cast_paths.is_valid()||path_height!=old){
    RID next=rs->texture_2d_create(image);if(!next.is_valid())return false;
    rs->material_set_param(cast_gpu.material,StringName("custom_paths"),next);
    if(cast_paths.is_valid())rs->free_rid(cast_paths);cast_paths=next;
   }else rs->texture_2d_update(cast_paths,image,0);
   ++cast_uploads;path_bytes+=data.size();previous_paths=std::move(paths);
  }
  for(int j=0;j<cast_gpu.active_runs;++j)rs->canvas_item_set_draw_index(cast_gpu.runs[j].item,-ProjectileResident::MAX_RUNS+j);
  gpu_cast_count=int(cast_candidates.size());++cast_builds;return true;
 }
 bool present_gpu_casts(RenderingServer* rs,const IndependentBattle::Snapshot& s,int64_t stage,RID root,RID source,V size,double fraction,Rect2 view){
  if(cast_item.is_valid())rs->canvas_item_set_visible(cast_item,false);
  if(!cast_valid||cast_tick!=int64_t(s.tick)||!gpu_cast_mode){
   if(!publish_cast_gpu(rs,s,stage,root,source,size))return false;
   cast_valid=true;cast_tick=int64_t(s.tick);gpu_cast_mode=true;
  }else ++cast_hits;
  return cast_gpu.update_frame(rs,fraction,view);
 }
 bool present_casts(RenderingServer* rs,const IndependentBattle::Snapshot& s,RID root,double fraction,Rect2 view,bool batch_sigils){
  if(gpu_cast_mode){cast_gpu.hide(rs);gpu_cast_mode=false;cast_valid=false;}
  if(cast_valid&&cast_tick==int64_t(s.tick)&&cast_fraction==fraction&&cast_view==view&&cast_batch==batch_sigils){++cast_hits;return true;}
  std::vector<CastKey> keys;
  keys.reserve(cast_candidates.size());
  const bool use_view=view.has_area();
  const auto body=view.grow(160.f),effect=view.grow(460.f),patient_view=view.grow(20.f);
  for(size_t i:cast_candidates){
   ++cast_visits;
   const auto& u=s.units[i];
   const V point=V(u.previous.x,u.previous.y).lerp(V(u.position.x,u.position.y),fraction);
   const bool long_effect=u.visual_patient>=0||u.healing_active||u.special_action!=0||s.clock-u.priest_escape_at<.35f;
   if(!point.is_finite())return false;
   if(use_view&&!(long_effect?effect:body).has_point(point))continue;
   CastKey key{i,point,V(),false};
   if(u.role==IndependentBattle::Cleric){
    if(u.visual_patient<0||size_t(u.visual_patient)>=s.units.size())return false;
    const auto& patient=s.units[size_t(u.visual_patient)];
    const V target=V(patient.previous.x,patient.previous.y).lerp(V(patient.position.x,patient.position.y),float(fraction))+V(0,11);
    if(!target.is_finite())return false;
    key.target_visible=!use_view||patient_view.has_point(target);
    if(key.target_visible)key.target=target;
   }
   keys.push_back(key);
  }
  if(!cast_valid||cast_tick!=int64_t(s.tick)||cast_batch!=batch_sigils||keys!=cast_keys){
   if(!keys.empty()&&!cast_item.is_valid()){
    cast_item=rs->canvas_item_create();if(!cast_item.is_valid())return false;
    rs->canvas_item_set_parent(cast_item,root);rs->canvas_item_set_z_as_relative_to_parent(cast_item,false);
    rs->canvas_item_set_z_index(cast_item,-10);rs->canvas_item_set_draw_index(cast_item,-1);
    rs->canvas_item_set_interpolated(cast_item,false);
   }
   if(cast_item.is_valid()){
    rs->canvas_item_clear(cast_item);
    RenderWork::Server server{rs,nullptr};
    const bool previous=CampaignUnitFx::batch_cast_sigils;
    CampaignUnitFx::batch_cast_sigils=batch_sigils;
    for(const auto& key:keys)CampaignUnitFx::draw_cast_warning(&server,cast_item,s.units[key.slot],s,key.point,float(fraction),view);
    CampaignUnitFx::batch_cast_sigils=previous;
   }
   cast_keys=std::move(keys);++cast_builds;
  }else ++cast_hits;
  if(cast_item.is_valid())rs->canvas_item_set_visible(cast_item,!cast_keys.empty());
  cast_tick=int64_t(s.tick);cast_fraction=fraction;cast_view=view;cast_batch=batch_sigils;cast_valid=true;return true;
 }
 bool present(RenderingServer* rs,const IndependentBattle::Snapshot& s,int64_t stage,RID root,RID source,V size,double fraction,Rect2 view,int limit,bool batch_sigils){
  if(!s.campaign||!std::isfinite(s.clock)||!std::isfinite(fraction)||!view.is_finite()||!root.is_valid()||!source.is_valid()||!size.is_finite()||size.x<=0||size.y<=0||stage<=0||s.units.size()>StateStream::MAX_UNITS||limit<0||limit>4)return reject(rs,"input");
  if(parent.is_valid()&&(parent!=root||atlas!=source||source_size!=size||epoch!=stage))return reject(rs,"owner");
  const int64_t next=int64_t(s.tick);
  if(next<tick)return reject(rs,"stale_tick");
  if(rejected_tick==next)return reject(rs,"invalid_snapshot");
  if(next!=tick){
   candidates.clear();cast_candidates.clear();
   for(const auto& u:s.units){
    if(u.active&&u.hp>0&&!u.deployment_pending&&s.clock>=u.stun_until){
     const bool mage=u.role==IndependentBattle::Mage&&u.mage_barrage&&std::isfinite(u.fire)&&u.fire>s.clock;
     const bool priest=u.role==IndependentBattle::Cleric&&u.visual_patient>=0&&size_t(u.visual_patient)<s.units.size()&&!u.heal_reconnecting&&std::isfinite(u.heal)&&s.clock<u.heal;
     if(mage||priest)cast_candidates.push_back(size_t(&u-s.units.data()));
    }
    if(!u.aim_ray_count||u.role==IndependentBattle::Traveler||u.role==IndependentBattle::BossProxy)continue;
    Candidate c{u.id,u.aim_arrival,u.mage_locked,int(u.aim_ray_count),V(u.aim_origin.x,u.aim_origin.y),{}};
    if(c.count>5||!std::isfinite(c.arrival)||!c.origin.is_finite()){rejected_tick=next;return reject(rs,"warning_input");}
    for(int k=0;k<c.count;++k){
     c.ends[k]=V(u.aim_ends[k].x,u.aim_ends[k].y);
     if(!c.ends[k].is_finite()){rejected_tick=next;return reject(rs,"warning_endpoint");}
    }
    candidates.push_back(c);
   }
   std::sort(candidates.begin(),candidates.end(),[](const Candidate&a,const Candidate&b){return a.arrival!=b.arrival?a.arrival<b.arrival:a.id<b.id;});
   tick=next;epoch=stage;parent=root;atlas=source;source_size=size;++scans;selection_valid=false;
  }
  fraction=std::clamp(fraction,0.0,1.0);
  if(batch_sigils){
   if(!present_gpu_casts(rs,s,stage,root,source,size,fraction,view))return reject(rs,"cast_gpu");
  }else if(!present_casts(rs,s,root,fraction,view,batch_sigils))return reject(rs,"cast_adapter");
  if(selection_valid&&last_view==view&&last_limit==limit){++selection_hits;return lines.update_frame(rs,fraction,Rect2());}
  std::vector<const Candidate*> chosen;
  std::vector<int64_t> ids;
  for(const auto& c:candidates){
   if(int(chosen.size())>=limit)break;
   bool visible=!view.has_area();
   for(int k=0;k<c.count&&!visible;++k)visible=view.intersects(Rect2(c.origin,V()).expand(c.ends[k]).grow(2.f),true);
   if(visible){chosen.push_back(&c);ids.push_back(c.id);}
  }
  ++selections;
  if(selection_valid&&ids==selected){last_view=view;last_limit=limit;++selected_reuses;return lines.update_frame(rs,fraction,Rect2());}
  PackedVector2Array segments,locked;
  int locks=0;
  for(const auto* c:chosen){
   locks+=c->locked;
   auto& out=c->locked?locked:segments;
   for(int k=0;k<c->count;++k)if(!WarningStyle::append_ray(c->origin,c->ends[k],out))return reject(rs,"segment_budget");
  }
  if((segments.size()+locked.size())/2>ProjectileResident::MAX_ROWS)return reject(rs,"row_budget");
  std::vector<ProjectileResident::Row> rows;
  rows.reserve((segments.size()+locked.size())/2);
  V lo,hi;bool first=true;
  auto append=[&](const PackedVector2Array& points,Color color,float width){
   for(int i=0;i<points.size();i+=2){
    const V a=points[i],b=points[i+1];const Rect2 bounds=Rect2(a,V()).expand(b);
    rows.push_back(ProjectileResident::static_line(a,b,color,width,bounds));
    if(first){lo=a.min(b);hi=a.max(b);first=false;}else{lo=lo.min(a).min(b);hi=hi.max(a).max(b);}
   }
  };
  append(segments,Color(1.f,208.f/255.f,151.f/255.f,200.f/255.f),2.f);
  append(locked,Color(1.f,.84f,.95f,1.f),2.8f);
  std::vector<ProjectileResident::Span> spans;
  if(!rows.empty())spans.push_back({0,int(rows.size()),3});
  if(!lines.submit_rows(rs,stage,next,s.clock,root,source,size,rows,spans,lo,hi,-10))return reject(rs,"line_submit");
  selected=std::move(ids);locked_count=locks;last_view=view;last_limit=limit;selection_valid=true;error="";
  return lines.update_frame(rs,fraction,Rect2());
 }
 Dictionary statistics()const{
  auto d=lines.statistics();d["snapshot_tick"]=tick;d["scans"]=int64_t(scans);d["selections"]=int64_t(selections);d["selection_hits"]=int64_t(selection_hits);d["selected_reuses"]=int64_t(selected_reuses);
  d["casts"]=gpu_cast_mode?gpu_cast_count:int64_t(cast_keys.size());d["cast_builds"]=int64_t(cast_builds);d["cast_hits"]=int64_t(cast_hits);d["cast_visits"]=int64_t(cast_visits);d["cast_gpu_resident"]=gpu_cast_mode;d["cast_gpu_rows"]=gpu_cast_mode?cast_gpu.rows:0;d["cast_uploads"]=int64_t(cast_uploads);d["path_bytes"]=int64_t(path_bytes);d["path_reuses"]=int64_t(path_reuses);d["path_references"]=path_references;d["path_unique"]=path_unique;d["cast_source_runs"]=cast_gpu.source_runs;d["cast_runs"]=cast_gpu.active_runs;d["cast_packed_pages"]=cast_gpu.packed_pages;d["cast_page_builds"]=int64_t(cast_gpu.page_builds);d["cast_page_reuses"]=int64_t(cast_gpu.page_reuses);
  d["selected"]=int64_t(selected.size());d["locked"]=locked_count;d["candidates"]=int64_t(candidates.size());d["error"]=error;return d;
 }
};
}
