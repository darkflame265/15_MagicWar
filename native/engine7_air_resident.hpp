#pragma once
#include "engine7_air_weapon.hpp"
#include "engine7_projectile_resident.hpp"
namespace Engine7 {
// Ordered tick-resident air geometry, with exact original native commands
// only for the remaining authored weapon and support subset. No roster
// traversal on interpolation frames. Fail closed on an over-budget layer.
struct AirResident {
 using V=Vector2;
 struct NativeCandidate {size_t slot;bool weapon,live,long_effect;};
 struct NativeRun {RID item;size_t begin=0,end=0;int order=0;};
 ProjectileResident gpu;
 RID parent,root,atlas,paths_texture;
 V source_size;
 int path_height=0,active_native=0;
 int64_t epoch=-1,tick=-1;
 float clock=0;
 bool valid=false,frame_valid=false,circle_batch=true,circle_stroke=true,skip_pose=true;
 double last_fraction=-1;
 Rect2 last_view;
 std::vector<NativeCandidate> native;
 std::vector<NativeRun> native_runs;
 uint64_t scans=0,native_visits=0,native_builds=0,path_uploads=0,frame_hits=0;
 int stun_rows=0,slow_rows=0,heal_rows=0,fall_rows=0,sweep_rows=0,ward_rows=0,mage_rows=0,escape_rows=0;
 String error;
 void hide(RenderingServer* rs){gpu.hide(rs);if(rs&&root.is_valid())rs->canvas_item_set_visible(root,false);}
 void release(RenderingServer* rs){
  gpu.release(rs);
  if(rs){
   if(paths_texture.is_valid())rs->free_rid(paths_texture);
   for(auto& run:native_runs)if(run.item.is_valid())rs->free_rid(run.item);
   if(root.is_valid())rs->free_rid(root);
  }
  *this=AirResident{};
 }
 bool reject(RenderingServer* rs,const char* why){hide(rs);valid=frame_valid=false;error=why;return false;}
 bool publish(RenderingServer* rs,const IndependentBattle::Snapshot& s,int64_t stage,RID owner,RID source,V size){
  using namespace CampaignUnitFx;
  std::vector<ProjectileResident::Row> rows;
  std::vector<ProjectileResident::Span> spans;
  std::vector<std::array<V,32>> paths;
  std::vector<int> gpu_orders;
  native.clear();active_native=0;stun_rows=slow_rows=heal_rows=fall_rows=sweep_rows=ward_rows=mage_rows=escape_rows=0;
  int order=0,last_kind=-1,last_mesh=-1;V lo,hi;bool first=true;
  auto append=[&](const ProjectileResident::Row& row,int mesh,V a,V b){
   if(rows.size()>=ProjectileResident::MAX_ROWS)return false;
   if(last_kind!=0||last_mesh!=mesh){
    if(order>=ProjectileResident::MAX_RUNS)return false;
    spans.push_back({int(rows.size()),0,mesh});gpu_orders.push_back(order++);last_kind=0;last_mesh=mesh;
   }
   rows.push_back(row);++spans.back().count;
   if(first){lo=a.min(b);hi=a.max(b);first=false;}else{lo=lo.min(a).min(b);hi=hi.max(a).max(b);}
   return true;
  };
  auto append_native=[&](NativeCandidate c){
   if(last_kind!=1){
    if(order>=ProjectileResident::MAX_RUNS)return false;
    if(size_t(active_native)==native_runs.size())native_runs.emplace_back();
    auto& run=native_runs[active_native++];run.begin=run.end=native.size();run.order=order++;last_kind=1;
   }
   native.push_back(c);native_runs[active_native-1].end=native.size();return true;
  };
  for(size_t slot=0;slot<s.units.size();++slot){
   const auto& u=s.units[slot];
   if(u.role==IndependentBattle::Traveler||u.role==IndependentBattle::BossProxy)continue;
   const int phase=CampaignBodyPose::visual_phase(u,s.clock,true);
   if(phase!=1&&phase!=2)continue;
   const V a=v(u.previous),b=v(u.position);
   if(!a.is_finite()||!b.is_finite()||!std::isfinite(u.radius))return false;
   const float long_effect=phase==1&&(u.visual_patient>=0||u.healing_active||u.special_action!=0||s.clock-u.priest_escape_at<.35f)?1.f:0.f;
   const V hit=v(u.hit_direction)*float(std::clamp(1.0-(s.clock-u.hit)/.12,0.0,1.0)*(u.guarded?2.0:5.0));
   if(!hit.is_finite())return false;
   auto path=[&](const std::array<V,32>& offsets,int n,int mesh,bool loop,V hit_offset,V anchor,Color ink,float width){
    if(paths.size()>=20000)return false;
    const int index=int(paths.size());paths.push_back(offsets);
    return append({a.x,a.y,b.x,b.y,ink.r,ink.g,ink.b,ink.a,hit_offset.x,hit_offset.y,anchor.x,anchor.y,
      ProjectileResident::width_aa(width),float(index),float(n),loop?1.f:0.f,16,1,long_effect,0},mesh,a,b);
   };
   auto arc_row=[&](int n,int mesh,bool loop,V hit_offset,V anchor,float radius,float start,float end,Color ink,float width){
    std::array<V,32> offsets{};
    for(int k=0;k<n;++k)offsets[k]=axis(start+(end-start)*float(k)/float(n-1))*radius;
    return path(offsets,n,mesh,loop,hit_offset,anchor,ink,width);
   };
   auto fixed_line=[&](V p,V q,Color ink,float width){
    return append({a.x,a.y,b.x,b.y,ink.r,ink.g,ink.b,ink.a,p.x,p.y,q.x,q.y,ProjectileResident::width_aa(width),0,0,0,18,1,long_effect,0},3,p,q);
   };
   if(phase==2){
    const bool giant=u.role==IndependentBattle::Giant;
    const float progress=std::clamp((s.clock-u.hit)/.44f,0.f,1.f);
    const float fall=ease_out(progress,giant?.58f:.55f),scale=giant?1.f:41.f/51.f;
    for(int i=0;i<(giant?7:5);++i){
     const V direction=axis(i*TAU/(giant?7:5)+(giant?.4f:.7f));
     const V p=b+(direction*((giant?10:5)+(giant?19:17)*fall)-V(0,std::sin(progress*PI)*(giant?9:12)))*scale;
     if(!fixed_line(p,p+direction.orthogonal()*((5-2*(giant?fall:progress))*scale),rgb(227,198,146,1-progress),(giant?1.8f:2.1f)*scale))return false;
     ++fall_rows;
    }
    continue;
   }
   if(u.role==IndependentBattle::Giant&&!std::isfinite(u.swing)&&s.clock<u.strike){
    const float elapsed=std::max(0.f,.32f-(u.strike-s.clock));
    if(elapsed<.19f){
     const float swing=clamp01(elapsed/.19f),half=std::acos(.56f),facing=v(u.facing).angle();
     const float end=facing+(-.8f*half+1.8f*half*swing),start=std::max(facing-half,end-half),fade=1-smooth((swing-.38f)/.62f);
     const V offset=v(u.hit_direction)*(std::clamp(1.f-(s.clock-u.hit)/.12f,0.f,1.f)*5.f);
     if(!arc_row(16,16,false,offset,V(),u.radius+22,start,end,rgb(184,133,80,.45f*fade),4.5f)||
        !arc_row(14,17,false,offset,V(),u.radius+23,start+.10f,end,rgb(255,240,209,.78f*fade),2.2f))return false;
     sweep_rows+=2;
    }
   }
   const bool weapon=has_air_weapon(u);
   if(weapon&&!append_native({slot,true,false,long_effect>0}))return false;
   const Color gold=rgb(255,223,145),jade=rgb(147,245,205);
   // Each AA circle has the original core/feather radius, not an
   // approximate texture. Keep the authored world-space addition chain.
   auto circle_radii=[](float radius){
    const float r=std::max(0.f,radius-1.25f*.25f),size=2.f*r,border=size<1.f?1.25f*size*.5f:1.25f;
    return V(r,r+border);
   };
   if(u.role==IndependentBattle::Cleric){
    const float escape_age=s.clock-u.priest_escape_at;
    if(escape_age>=0&&escape_age<.35f){
     const float progress=escape_age/.35f,fade=1-progress;
     const Color ink=u.undead?jade:gold;
     for(V center:{v(u.priest_escape_origin),v(u.priest_escape_end)}){
      const V r=circle_radii(13.f+18.f*progress);
      const Color fill=alpha(ink,.15f*fade);
      if(!append({a.x,a.y,b.x,b.y,fill.r,fill.g,fill.b,fill.a,center.x,center.y,0,0,r.x,r.y,0,0,21,1,long_effect,0},4,center,center))return false;
      if(paths.size()>=20000)return false;
      std::array<V,32> offsets{};
      for(int k=0;k<24;++k)offsets[k]=axis(TAU*float(k)/23.f)*(12.f+22.f*progress);
      const int index=int(paths.size());paths.push_back(offsets);
      const Color edge=alpha(ink,fade);
      if(!append({a.x,a.y,b.x,b.y,edge.r,edge.g,edge.b,edge.a,center.x,center.y,0,0,ProjectileResident::width_aa(2.f),float(index),24,1,22,1,long_effect,0},11,center,center)||
       !fixed_line(center-V(0,28.f*fade),center+V(0,12.f),alpha(ink,.8f*fade),2.f))return false;
      escape_rows+=3;
     }
    }
    // Remaining support prefix (staff, beam, resurrection flight) only.
    // Status and completion effects below remain GPU even on a healer.
    if(u.visual_patient>=0){
     if(size_t(u.visual_patient)>=s.units.size())return false;
     if(!append_native({slot,false,true,long_effect>0}))return false;
    }
   }
   if(u.role==IndependentBattle::Mage&&u.mage_barrage&&s.clock>=u.stun_until&&s.clock>=u.ward){
    const auto d=CampaignBodyPose::input(s,u,1,true);
    TroopPoseKernel::PositionTerms<V> terms;
    const auto f=TroopPoseKernel::evaluate<V>(d,s.clock,s.clock,0.0,&terms,false,u.walk_distance,skip_pose);
    if(f.row==3||f.row==4){
     static const V royal[2][5]={{V(45.3,66.3),V(65.1,72.9),V(91.3,62.7),V(98.6,54.6),V(94.1,49.9)},{V(50.5,91.6),V(80.6,88.9),V(100.9,68.6),V(105,48),V(95,40.6)}};
     static const V undead[2][5]={{V(49.2,52.6),V(65.3,59.8),V(97.1,50),V(98.9,45.8),V(94.4,38.8)},{V(66,84.8),V(105.5,68.4),V(109.9,65.4),V(108.2,57.8),V(104.6,51.4)}};
     if(f.column<0||f.column>=5||!terms.subtract)return false;
     const float charge=f.row==4?clamp01((u.flash-s.clock)/.12f):clamp01(1-(u.fire-s.clock)/.80f);
     const Transform2D basis(f.rotation,V(f.mirror,1),0,V());
     const V cell=(u.undead?undead:royal)[f.row-3][f.column],socket_offset=basis.basis_xform(V(-27,-27)+cell*(54.f/128.f));
     auto glow=[&](float radius,Color ink){
      const V r=circle_radii(radius);
      return append({a.x,a.y,b.x,b.y,ink.r,ink.g,ink.b,ink.a,terms.hit.x,terms.hit.y,terms.pose.x,terms.pose.y,
       r.x,r.y,socket_offset.x,socket_offset.y,19,1,long_effect,0},4,a,b);
     };
     const V center=v(u.facing)*29.f;
     if(!glow(2.5f+2.4f*charge,Color(.72,.44,1,.18f+charge*.36f))||
      !glow(1.2f+charge,Color(.95,.8,1,.25f+charge*.66f))||
      !arc_row(22,15,true,hit,center,14+4*charge,0,TAU,rgb(224,179,255),3)||
      !arc_row(14,17,false,hit,center,9,s.clock*5,s.clock*5+TAU*.72f,Color(1,1,1),1.6f))return false;
     const Color ink=rgb(244,217,255);
     if(!append({a.x,a.y,b.x,b.y,ink.r,ink.g,ink.b,ink.a,hit.x,hit.y,center.x,center.y,(2+6*charge)*1.35f,0,0,0,20,1,long_effect,0},8,a,b))return false;
     mage_rows+=5;
    }
   }
   const float age=s.clock-u.support.heal_completed;
   if(age>=0&&age<.48f){
    const float fade=1-age/.48f;const Color ink=rgb(255,234,185,fade);
    if(!arc_row(22,15,true,hit,V(),8+age*62,0,TAU,ink,2.3f))return false;
    ++heal_rows;
    for(int i=0;i<8;++i){
     const V direction=axis(i*TAU/8),offset=direction*(10+age*(40+i%3*10)),tail=-direction*(5*fade);
     if(!append({a.x,a.y,b.x,b.y,ink.r,ink.g,ink.b,ink.a,offset.x,offset.y,tail.x,tail.y,ProjectileResident::width_aa(2.2f),hit.x,hit.y,-age*28,17,1,long_effect,0},3,a,b))return false;
     ++heal_rows;
    }
   }
   if(s.clock<u.stun_until){
    const float turn=std::floor(s.clock*12)*.37f;
    const std::array<V,32> offsets={V(-4,-9),V(3,-3),V(-2,0),V(5,7)};
    for(int i=0;i<2;++i){
     if(!path(offsets,4,14,false,hit,axis(turn+i*PI)*18,i?rgb(255,203,88,.84f):rgb(255,245,201,.84f),1.8f))return false;
     ++stun_rows;
    }
   }
   if(s.clock<u.slow_until){
    if(!arc_row(15,6,false,hit,V(),u.radius+4,PI*.16f,PI*.84f,rgb(168,220,255,std::min(1.f,(u.slow_until-s.clock)/.12f)*.9f),2))return false;
    ++slow_rows;
   }
  }
  for(const auto& w:s.wards){
   Color color=w.team==0?Color(.3,.85,1,.8):Color(.76,.52,1,.8);
   color.a=w.pending?.28f:.35f+.5f*w.hp/19.2f;
   for(int n=1;n<9;++n){
    const V a=v(w.points[n-1]),b=v(w.points[n]);
    if(!a.is_finite()||!b.is_finite()||!append({a.x,a.y,a.x,a.y,color.r,color.g,color.b,color.a,a.x,a.y,b.x,b.y,ProjectileResident::width_aa(w.pending?2:5),0,0,0,18,1,0,1},3,a,b))return false;
    ++ward_rows;
   }
  }
  if(!root.is_valid()){
   root=rs->canvas_item_create();if(!root.is_valid())return false;
   rs->canvas_item_set_parent(root,owner);rs->canvas_item_set_z_as_relative_to_parent(root,false);
   rs->canvas_item_set_z_index(root,20);rs->canvas_item_set_draw_index(root,100000);rs->canvas_item_set_interpolated(root,false);
  }
  if(!gpu.submit_rows(rs,stage,int64_t(s.tick),s.clock,root,source,size,rows,spans,lo,hi,20))return false;
  if(!paths.empty()){
   const int need=(int(paths.size())+127)/128,old=path_height;
   if(path_height<need){path_height=1;while(path_height<need)path_height*=2;}
   PackedByteArray bytes;if(bytes.resize(int64_t(4096)*path_height*16)!=OK)return false;bytes.fill(0);
   auto* out=reinterpret_cast<float*>(bytes.ptrw());
   for(size_t j=0;j<paths.size();++j)for(int k=0;k<32;++k){const size_t i=(j*32+k)*4;out[i]=paths[j][k].x;out[i+1]=paths[j][k].y;}
   Ref<Image> image=Image::create_from_data(4096,path_height,false,Image::FORMAT_RGBAF,bytes);
   if(image.is_null()||image->is_empty())return false;
   if(!paths_texture.is_valid()||old!=path_height){
    RID next=rs->texture_2d_create(image);if(!next.is_valid())return false;
    rs->material_set_param(gpu.material,StringName("custom_paths"),next);
    if(paths_texture.is_valid())rs->free_rid(paths_texture);paths_texture=next;
   }else rs->texture_2d_update(paths_texture,image,0);
   ++path_uploads;
  }
  for(size_t j=0;j<gpu_orders.size();++j){
   const RID item=gpu.runs[j].item;rs->canvas_item_set_z_as_relative_to_parent(item,true);rs->canvas_item_set_z_index(item,0);rs->canvas_item_set_draw_index(item,gpu_orders[j]);
  }
  for(size_t j=0;j<native_runs.size();++j){
   auto& run=native_runs[j];
   if(j>=size_t(active_native)){if(run.item.is_valid())rs->canvas_item_set_visible(run.item,false);continue;}
   if(!run.item.is_valid()){
    run.item=rs->canvas_item_create();if(!run.item.is_valid())return false;
    rs->canvas_item_set_parent(run.item,root);rs->canvas_item_set_z_as_relative_to_parent(run.item,true);rs->canvas_item_set_z_index(run.item,0);rs->canvas_item_set_interpolated(run.item,false);
   }
   rs->canvas_item_set_draw_index(run.item,run.order);rs->canvas_item_set_visible(run.item,true);
  }
  ++scans;return true;
 }
 bool present_native(RenderingServer* rs,const IndependentBattle::Snapshot& s,double fraction,Rect2 view){
  if(!active_native)return true;
  if(frame_valid&&last_fraction==fraction&&last_view==view){++frame_hits;return true;}
  const auto body_view=view.grow(160.f),effect_view=view.grow(460.f);
  RenderWork::Server server{rs,nullptr};
  const bool old_circles=CampaignUnitFx::batch_live_circles,old_runs=CampaignUnitFx::batch_air_runs,old_combine=CampaignUnitFx::batch_air_circle_stroke;
  CampaignUnitFx::batch_live_circles=circle_batch;CampaignUnitFx::batch_air_runs=true;CampaignUnitFx::batch_air_circle_stroke=circle_stroke;
  for(int j=0;j<active_native;++j){
   auto& run=native_runs[j];rs->canvas_item_clear(run.item);
   for(size_t k=run.begin;k<run.end;++k){
    ++native_visits;
    const auto& c=native[k];const auto& u=s.units[c.slot];
    const V p=CampaignBodyPose::vec(u.previous).lerp(CampaignBodyPose::vec(u.position),float(fraction));
    if(view.has_area()&&!(c.long_effect?effect_view:body_view).has_point(p))continue;
    const auto d=CampaignBodyPose::input(s,u,1,true);
    auto f=TroopPoseKernel::evaluate<V>(d,s.clock,s.clock,fraction,nullptr,u.role==IndependentBattle::Warrior&&u.undead,u.walk_distance,skip_pose);
    Rect2 body,region;CampaignBodyPose::layout(u,true,1,p,f,body,region);
    Transform2D t(f.rotation,V(f.mirror,1),0,f.point);Color ink(f.brightness,f.brightness,f.brightness);
    CampaignBodyPose::Extras extras;
    if(CampaignBodyPose::authored(u,true))extras=CampaignBodyPose::apply_authored(s,u,d,1,p,f,body,region,t,ink,skip_pose);
    CampaignBodyPose::apply_phase(s,u,d,1,p,f,body,region,t,ink);
    if(c.weapon){int ignored=0;draw_air_weapon(&server,run.item,s,u,p,t,extras,ignored);}
    if(c.live){
     CampaignUnitFx::Counts ignored;
     const V hit=p+d.hit_direction*float(std::clamp(1.0-(s.clock-d.hit_at)/.12,0.0,1.0)*(u.guarded?2.0:5.0));
     auto support=u;
     support.priest_escape_at=-IndependentBattle::INF;support.support.heal_completed=-IndependentBattle::INF;
     support.stun_until=support.slow_until=-IndependentBattle::INF;
     CampaignUnitFx::draw_live(&server,run.item,RID(),support,s,f,t,hit,float(fraction),view,ignored,false);
    }
   }
   ++native_builds;
  }
  CampaignUnitFx::batch_live_circles=old_circles;CampaignUnitFx::batch_air_runs=old_runs;CampaignUnitFx::batch_air_circle_stroke=old_combine;
  last_fraction=fraction;last_view=view;frame_valid=true;return true;
 }
 bool present(RenderingServer* rs,const IndependentBattle::Snapshot& s,int64_t stage,RID owner,RID source,V size,double fraction,Rect2 view,bool air_batch,bool circles,bool combine,bool skip){
  if(!rs||!s.campaign||stage<=0||s.units.size()>StateStream::MAX_UNITS||!owner.is_valid()||!source.is_valid()||!size.is_finite()||size.x<=0||size.y<=0||!std::isfinite(s.clock)||!std::isfinite(fraction)||!view.is_finite())return reject(rs,"input");
  if(!air_batch||!circles)return reject(rs,"unbatched_diagnostic");
  if(parent.is_valid()&&(parent!=owner||atlas!=source||source_size!=size||epoch!=stage||int64_t(s.tick)<tick))return reject(rs,"owner_or_stale");
  if(!valid||tick!=int64_t(s.tick)||clock!=s.clock||circle_batch!=circles||circle_stroke!=combine||skip_pose!=skip){
   circle_batch=circles;circle_stroke=combine;skip_pose=skip;
   if(!publish(rs,s,stage,owner,source,size))return reject(rs,"publication");
   tick=int64_t(s.tick);clock=s.clock;epoch=stage;parent=owner;atlas=source;source_size=size;valid=true;frame_valid=false;
  }
  fraction=std::clamp(fraction,0.0,1.0);
  if(!gpu.update_frame(rs,fraction,view)||!present_native(rs,s,fraction,view))return reject(rs,"frame");
  rs->canvas_item_set_visible(root,true);error="";return true;
 }
 Dictionary statistics()const{
  auto d=gpu.statistics();d["snapshot_tick"]=tick;d["scans"]=int64_t(scans);d["path_uploads"]=int64_t(path_uploads);
  d["native_candidates"]=int64_t(native.size());d["native_runs"]=active_native;d["native_visits"]=int64_t(native_visits);d["native_builds"]=int64_t(native_builds);d["frame_hits"]=int64_t(frame_hits);
  d["stun_rows"]=stun_rows;d["slow_rows"]=slow_rows;d["heal_rows"]=heal_rows;d["fall_rows"]=fall_rows;d["sweep_rows"]=sweep_rows;d["ward_rows"]=ward_rows;d["mage_rows"]=mage_rows;d["escape_rows"]=escape_rows;d["error"]=error;return d;
 }
};
}
