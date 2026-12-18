#pragma once
#include "engine7_air_weapon.hpp"
#include "engine7_projectile_resident.hpp"
namespace Engine7 {
// Ordered tick-resident air geometry. All default air effects use GPU
// motion and geometry; no roster traversal on interpolation frames.
// Fail closed on an over-budget layer.
struct AirResident {
 using V=Vector2;
 ProjectileResident gpu;
 RID parent,root,atlas,paths_texture,fixed_texture;
 static constexpr int FIXED_WIDTH=2048,FIXED_LIMIT=16384,MAX_FIXED_VERTICES=2000000;
 // A single exact-key table serves both the lifetime cache and this
 // publication. Avoid hashing the same path in a second transient map.
 struct FixedHash {
  size_t operator()(const PathPool::Path& p)const{
   static_assert(sizeof(V)==8,"float32 vector required");
   uint64_t h=14695981039346656037ull;
   auto mix=[&](const V& v){for(float f:{v.x,v.y}){uint32_t bits;std::memcpy(&bits,&f,4);h^=bits;h*=1099511628211ull;}};
   mix(p[30]);mix(p[31]);
   const int n=std::clamp(int(p[31].y),0,29);
   for(int i=0;i<n;++i)mix(p[i]);
   h^=h>>33;h*=0xff51afd7ed558ccdull;h^=h>>33;return size_t(h);
  }
 };
 struct FixedEqual {
  bool operator()(const PathPool::Path& a,const PathPool::Path& b)const{
   static_assert(sizeof(PathPool::Path)==32*8,"packed path required");
   return std::memcmp(a.data(),b.data(),sizeof(PathPool::Path))==0;
  }
 };
 struct FixedRow {std::array<V,164> vertices{};int count=0,offset=0;uint64_t generation=0;};
 std::unordered_map<PathPool::Path,FixedRow,FixedHash,FixedEqual> fixed_cache;
 uint64_t fixed_generation=0,fixed_evictions=0;
 int fixed_active_rows=0;
 std::vector<V> fixed_stream,previous_fixed_stream;
 int fixed_height=0;
 uint64_t fixed_builds=0,fixed_hits=0,fixed_uploads=0,fixed_bytes=0,fixed_shared=0;
 V source_size;
 int path_height=0,path_references=0,path_unique=0;
 std::vector<PathPool::Path> previous_paths;
 uint64_t path_bytes=0,path_reuses=0;
 int64_t epoch=-1,tick=-1;
 float clock=0;
 bool root_visible=false,valid=false,circle_batch=true,circle_stroke=true,skip_pose=true;
 uint64_t scans=0,path_uploads=0,frame_hits=0;
 int stun_rows=0,slow_rows=0,heal_rows=0,fall_rows=0,sweep_rows=0,ward_rows=0,mage_rows=0,escape_rows=0,support_rows=0,weapon_rows=0;
 String error;
 const char* publication_error=nullptr;
 void hide(RenderingServer* rs){gpu.hide(rs);if(rs&&root.is_valid()&&root_visible){rs->canvas_item_set_visible(root,false);root_visible=false;}}
 void release(RenderingServer* rs){
  gpu.release(rs);
  if(rs){
   if(paths_texture.is_valid())rs->free_rid(paths_texture);
   if(fixed_texture.is_valid())rs->free_rid(fixed_texture);
   if(root.is_valid())rs->free_rid(root);
  }
  *this=AirResident{};
 }
 bool reject(RenderingServer* rs,const char* why){hide(rs);valid=false;error=why;return false;}
 // Exact translation reuse on a uniform float32 lattice. All path
 // points and intermediate AA vertices must stay inside one exponent
 // bin per axis. Matching anchor parity preserves round-to-even ties.
 // Otherwise keep absolute world positions. No approximate coordinates.
 static bool canonical_axis(const PathPool::Path& p,int n,int axis,float& representative){
  const float first=p[0][axis];if(!std::isfinite(first)||first==0)return false;
  const int e=std::ilogb(std::abs(first));if(e<5||e>23)return false;
  const double low=std::ldexp(1.0,e),high=low*2;
  const bool negative=first<0;
  for(int i=0;i<n;++i){
   const float x=p[i][axis];const double mag=std::abs(double(x));
   if(!std::isfinite(x)||(x<0)!=negative||mag-16.0<=low||mag+16.0>=high)return false;
  }
  const float parity=float(CampaignUnitFx::float_bits(first)&1u);
  representative=std::ldexp(1.5f,e)+parity*std::ldexp(1.f,e-23);
  if(negative)representative=-representative;
  // The translated path must meet the same strict bounds.
  for(int i=0;i<n;++i){
   const float d=p[i][axis]-first,x=representative+d;
   const double mag=std::abs(double(x));
   if((x<0)!=negative||mag-16.0<=low||mag+16.0>=high||x-representative!=d)return false;
  }
  return true;
 }
 int fixed_stroke(const PathPool::Path& points,int n,bool loop,float width,V& anchor){
  if(n<2||n>29){publication_error="fixed_path_length";return -1;}
  PathPool::Path key=points;V representative;
  const bool actual_loop=points[0].is_equal_approx(points[n-1]);
  if(actual_loop!=loop){publication_error="fixed_path_closure";return -1;}
  anchor=V();
  if(canonical_axis(points,n,0,representative.x)&&canonical_axis(points,n,1,representative.y)){
   for(int i=0;i<n;++i)key[i]=representative+(points[i]-points[0]);
   if(key[0].is_equal_approx(key[n-1])==loop)anchor=points[0];
   else key=points;
  }
  const bool canonical=anchor!=V();
  key[31]=V(width,float(n));key[30]=V(loop?1.f:0.f,canonical?1.f:0.f);
  auto found=fixed_cache.find(key);
  if(found!=fixed_cache.end()&&found->second.generation==fixed_generation){
   ++fixed_hits;++fixed_shared;return found->second.offset;
  }
  if(found==fixed_cache.end()){
   if(fixed_cache.size()>=FIXED_LIMIT){publication_error="fixed_cache_budget";return -1;}
   FixedRow row;
   row.count=AaStroke::stroke_positions(key.data(),n,loop,width,row.vertices.data(),int(row.vertices.size()));
   if(!row.count){publication_error="fixed_geometry";return -1;}
   if(canonical)for(int i=0;i<row.count;++i)row.vertices[i]-=representative;
   found=fixed_cache.emplace(key,std::move(row)).first;++fixed_builds;
  }else ++fixed_hits;
  auto& row=found->second;
  if(fixed_stream.size()+row.count>MAX_FIXED_VERTICES){publication_error="fixed_stream_budget";return -1;}
  const int id=int(fixed_stream.size());
  fixed_stream.insert(fixed_stream.end(),row.vertices.begin(),row.vertices.begin()+row.count);
  row.generation=fixed_generation;row.offset=id;++fixed_active_rows;return id;
 }
 bool upload_fixed(RenderingServer* rs){
  if(fixed_stream.empty())return true;
  if(fixed_texture.is_valid()&&fixed_stream==previous_fixed_stream)return true;
  const int needed=(int(fixed_stream.size())+FIXED_WIDTH-1)/FIXED_WIDTH,old=fixed_height;
  if(fixed_height<needed){fixed_height=1;while(fixed_height<needed)fixed_height*=2;}
  PackedByteArray bytes;
  static_assert(sizeof(V)==8,"float32 vector required");
  if(bytes.resize(int64_t(FIXED_WIDTH)*fixed_height*8)!=OK)return false;
  bytes.fill(0);std::memcpy(bytes.ptrw(),fixed_stream.data(),fixed_stream.size()*sizeof(V));
  Ref<Image> image=Image::create_from_data(FIXED_WIDTH,fixed_height,false,Image::FORMAT_RGF,bytes);
  if(image.is_null()||image->is_empty())return false;
  if(!fixed_texture.is_valid()||old!=fixed_height){
   RID next=rs->texture_2d_create(image);if(!next.is_valid())return false;
   rs->material_set_param(gpu.material,StringName("fixed_strokes"),next);
   if(fixed_texture.is_valid())rs->free_rid(fixed_texture);fixed_texture=next;
  }else rs->texture_2d_update(fixed_texture,image,0);
  previous_fixed_stream=fixed_stream;++fixed_uploads;fixed_bytes+=bytes.size();return true;
 }
 bool publish(RenderingServer* rs,const IndependentBattle::Snapshot& s,int64_t stage,RID owner,RID source,V size){
  using namespace CampaignUnitFx;
  // Keep recently used exact geometry instead of dropping the entire
  // cache on a dense tick. Preserve at least half the budget for new
  // entries; eviction never touches rows of the current publication.
  if(fixed_cache.size()>FIXED_LIMIT/2){
   for(auto it=fixed_cache.begin();it!=fixed_cache.end();){
    if(it->second.generation<fixed_generation){it=fixed_cache.erase(it);++fixed_evictions;}
    else ++it;
   }
   while(fixed_cache.size()>FIXED_LIMIT/2){fixed_cache.erase(fixed_cache.begin());++fixed_evictions;}
  }
  ++fixed_generation;fixed_active_rows=0;fixed_stream.clear();
  std::vector<ProjectileResident::Row> rows;
  std::vector<ProjectileResident::Span> spans;
  PathPool pool;auto& paths=pool.values;
  stun_rows=slow_rows=heal_rows=fall_rows=sweep_rows=ward_rows=mage_rows=escape_rows=support_rows=weapon_rows=0;
  int last_mesh=-1;V lo,hi;bool first=true;
  auto append=[&](const ProjectileResident::Row& row,int mesh,V a,V b){
   if(rows.size()>=ProjectileResident::MAX_ROWS)return false;
   if(last_mesh!=mesh){
    if(spans.size()>=ProjectileResident::MAX_ROWS)return false;
    spans.push_back({int(rows.size()),0,mesh});last_mesh=mesh;
   }
   rows.push_back(row);++spans.back().count;
   if(first){lo=a.min(b);hi=a.max(b);first=false;}else{lo=lo.min(a).min(b);hi=hi.max(a).max(b);}
   return true;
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
    const int index=pool.add(offsets);if(index<0)return false;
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
    const auto style=fall_style(u);
    const float progress=fall_debris_time(std::clamp((s.clock-u.hit)/.44f,0.f,1.f),style);
    const float fall=ease_out(progress,giant?.58f:.55f),scale=giant?1.f:41.f/51.f;
    for(int i=0;i<(giant?7:5);++i){
     const V direction=axis(i*TAU/(giant?7:5)+(giant?.4f:.7f));
     const V p=b+(direction*((giant?10:5)+(giant?19:17)*fall)-V(0,std::sin(progress*PI)*(giant?9:style.lift)))*scale;
     if(!fixed_line(p,p+direction.orthogonal()*((5-2*(giant?fall:progress))*scale),Color(style.tint,progress<=0&&style.landing>0?0.f:1-progress),(giant?1.8f:2.1f)*scale))return false;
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
   if(weapon){
    const V axis=v(u.special_axis),side=axis.orthogonal(),origin=v(u.special_origin),end=v(u.special_end);
    const Color jade(.44,.86,.66);
    const Color team_color=u.team==0?jade:Color(1,.45,.48);
    const Color warning=u.special_locked?Color(1,.61,.52):team_color;
    auto line=[&](V p,V q,Color ink,float width){++weapon_rows;return fixed_line(p,q,ink,width);};
    auto trail=[&](float d1,float d2,float spacing,Color ink,float width){
     for(int n=-1;n<=1;++n){
      const V p=axis*d1,q=axis*d2,shift=side*(n*spacing);
      if(!append({a.x,a.y,b.x,b.y,ink.r,ink.g,ink.b,ink.a,p.x,p.y,q.x,q.y,ProjectileResident::width_aa(width),shift.x,shift.y,0,30,1,long_effect,0},3,a,b))return false;
      ++weapon_rows;
     }
     return true;
    };
    auto poly=[&](const std::array<V,32>& offsets,int n,int mesh,bool loop,bool moving,Color ink,float width){
     V fixed_anchor;
     // The authored path's actual closure determines Godot's AA strips.
     // At spin entry all eleven points may coincide (closed even though
     // the action is a partial arc). Do not reject or change its geometry.
     if(!moving){
      const bool actual=offsets[0].is_equal_approx(offsets[n-1]);
      if(actual!=loop){
       if(mesh==20&&actual)mesh=ProjectileResident::FIXED_SHORT_CLOSED;
       else if(mesh==19&&!actual)mesh=ProjectileResident::FIXED_RING_OPEN;
       else{publication_error="fixed_path_topology";return false;}
       loop=actual;
      }
     }
     const int index=moving?pool.add(offsets):fixed_stroke(offsets,n,loop,width,fixed_anchor);
     if(index<0)return false;++weapon_rows;
     return append({a.x,a.y,b.x,b.y,ink.r,ink.g,ink.b,ink.a,fixed_anchor.x,fixed_anchor.y,0,0,ProjectileResident::width_aa(width),float(index),float(n),loop?1.f:0.f,moving?32.f:31.f,1,long_effect,0},mesh,a,b);
    };
    auto slash=[&](Color ink,float width){
     std::array<V,32> offsets{};
     for(int n=0;n<=8;++n)offsets[n]=axis.rotated(-.9f+1.8f*float(n)/8.f)*28.f;
     return poly(offsets,9,22,false,true,ink,width);
    };
    if(u.role==IndependentBattle::Warrior&&u.team==0&&u.undead){
     if(u.special_action==6){
      if(origin.distance_squared_to(end)>.01f){
       if(!line(origin,end,Color(jade.r,jade.g,jade.b,.22f+.15f*u.special_progress),1.4f)||
          !line(end,end-axis*12+side*7,Color(jade.r,jade.g,jade.b,.4f),1.4f)||
          !line(end,end-axis*12-side*7,Color(jade.r,jade.g,jade.b,.4f),1.4f))return false;
      }
     }else if(u.special_action==7){
      if(!trail(8,34,7,Color(jade.r,jade.g,jade.b,.40f),1.5f)||!slash(Color(jade.r,jade.g,jade.b,.65f),2.4f))return false;
     }
    }else{
     const auto d=CampaignBodyPose::input(s,u,1,true);
     auto f=TroopPoseKernel::evaluate<V>(d,s.clock,s.clock,0.0,nullptr,false,u.walk_distance,skip_pose);
     Rect2 body,region;CampaignBodyPose::layout(u,true,1,a,f,body,region);
     Transform2D t;Color color(f.brightness,f.brightness,f.brightness);
     CampaignBodyPose::PositionChain chain;chain.previous=a;chain.current=b;
     auto extras=CampaignBodyPose::apply_authored(s,u,d,1,a,f,body,region,t,color,skip_pose,&chain);
     if(extras.knight_row<0||extras.knight_row>=4||extras.knight_column<0||extras.knight_column>=4){publication_error="weapon_pose";return false;}
     static const V grip[4][4]={{V(1.1,-10.4),V(9.6,-12.4),V(14.9,-13.1),V(5.6,-12)},
      {V(1.6,-15.6),V(11.4,-15.6),V(15.6,-14.7),V(6,-16.2)},
      {V(-12.3,-30),V(-8.9,-29),V(-3.3,-27),V(12.5,-30)},
      {V(-8.9,-10.2),V(-2.5,-12.2),V(15.4,-14.9),V(12.3,-16.2)}};
     const V hand=t.basis_xform(grip[extras.knight_row][extras.knight_column]);
     const bool swordsman=u.role!=IndependentBattle::Knight;
     V blade=extras.blade_axis;
     if(swordsman)blade=v(u.facing).rotated(u.special_action==6?-.95f:u.special_action==7?(-.9f+1.8f*u.special_progress):u.swing!=-IndependentBattle::INF?-.8f:s.clock<u.strike?.85f:.42f);
     const bool fixed=u.special_action==3;
     const V tip=fixed?origin+blade*95.f:blade*(swordsman?24.f:u.special_action==2||u.special_action==4?48.f:38.f);
     const Color inks[4]={Color(.49,.31,.25),Color(.88,.90,.94),Color(1,.98,.90),Color(1,.78,.42)};
     const float widths[4]={4.5f,4.f,1.5f,2.5f};
     for(int part=0;part<4;++part){
      const auto ink=inks[part];
      if(!append({a.x,a.y,b.x,b.y,ink.r,ink.g,ink.b,ink.a,chain.hit.x,chain.hit.y,hand.x,hand.y,
       ProjectileResident::width_aa(widths[part]),tip.x,tip.y,float(part),29,1,long_effect,fixed?1.f:0.f},3,a,b))return false;
      ++weapon_rows;
     }
     if(u.special_action==1||u.special_action==3){
      const int steps=u.special_action==1?24:10;
      std::array<V,32> points{};
      for(int n=0;n<=steps;++n){
       const float p=float(n)/steps,progress=u.special_action==1?p:std::max(0.f,u.special_progress-.30f)+p*std::min(.30f,u.special_progress);
       points[n]=origin+axis.rotated(progress*6.2831853f)*95.f;
      }
      if(u.special_action==1){
       if(!poly(points,25,19,true,false,Color(.07,.05,.08,.68),4.f)||
          !poly(points,25,19,true,false,Color(team_color.r,team_color.g,team_color.b,.42f+.26f*u.special_progress),2.f))return false;
      }else if(!poly(points,11,20,false,false,Color(1,.85,.65,.65),4.5f))return false;
     }
     if(u.special_action==2||u.special_action==6){
      const V edge=side*(u.special_action==6?28.f:35.f);
      if(origin.distance_squared_to(end)>.01f){
       std::array<V,32> outline{};outline[0]=origin+edge;outline[1]=end+edge;outline[2]=end-edge;outline[3]=origin-edge;outline[4]=outline[0];
       const int index=pool.add(outline);if(index<0)return false;
       const Color fill(warning.r,warning.g,warning.b,.10f+.12f*u.special_progress);
       if(!append({a.x,a.y,b.x,b.y,fill.r,fill.g,fill.b,fill.a,0,0,0,0,0,float(index),0,0,33,1,long_effect,0},23,a,b))return false;
       ++weapon_rows;
       if(!poly(outline,5,21,true,false,Color(.07,.05,.08,.68),4.f)||
          !poly(outline,5,21,true,false,Color(warning.r,warning.g,warning.b,.56f+.30f*u.special_progress),2.f)||
          !line(origin,end,Color(.07,.05,.08,.55),3.5f)||
          !line(origin,end,Color(warning.r,warning.g,warning.b,.75f),1.8f))return false;
      }
     }
     if(u.special_action==7){
      if(!trail(8,34,7,Color(1,.85,.62,.58),1.6f)||!slash(Color(1,.9,.72,.80),3.f))return false;
     }
     if((u.special_action==4||u.special_action==5)&&!trail(15,45,11,Color(1,.84,.59,.48),1.5f))return false;
    }
   }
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
      std::array<V,32> offsets{};
      for(int k=0;k<24;++k)offsets[k]=axis(TAU*float(k)/23.f)*(12.f+22.f*progress);
      const int index=pool.add(offsets);if(index<0)return false;
      const Color edge=alpha(ink,fade);
      if(!append({a.x,a.y,b.x,b.y,edge.r,edge.g,edge.b,edge.a,center.x,center.y,0,0,ProjectileResident::width_aa(2.f),float(index),24,1,22,1,long_effect,0},11,center,center)||
       !fixed_line(center-V(0,28.f*fade),center+V(0,12.f),alpha(ink,.8f*fade),2.f))return false;
      escape_rows+=3;
     }
    }
    if(u.visual_patient>=0){
     if(size_t(u.visual_patient)>=s.units.size())return false;
     const auto d=CampaignBodyPose::input(s,u,1,true);
     TroopPoseKernel::PositionTerms<V> terms;
     const auto f=TroopPoseKernel::evaluate<V>(d,s.clock,s.clock,0.0,&terms,false,u.walk_distance,skip_pose);
     if(f.row>=3&&f.row<=4){
      static const V lantern[2][5]={{V(96,32.4),V(97.5,33),V(101.6,33),V(92.5,28.5),V(36.9,29.3)},{V(95.8,61.5),V(104.9,60),V(106.4,56.3),V(109.2,49.5),V(30.9,48.1)}};
      static const V staff[2][5]={{V(96.6,53),V(95.9,45.8),V(103.5,41.2),V(90.5,33.1),V(29.8,23.8)},{V(100.7,70.9),V(107.2,57),V(110.7,54.9),V(104.7,33.6),V(46.7,18.4)}};
      if(f.column<0||f.column>=5||!terms.subtract){publication_error="socket_pose";return false;}
      const Transform2D basis(f.rotation,V(f.mirror,1),0,V());
      const V cell=(u.undead?lantern:staff)[f.row-3][f.column];
      const V socket_offset=basis.basis_xform(V(-27,-27)+cell*(54.f/128.f));
      const auto& patient=s.units[size_t(u.visual_patient)];
      const V previous=v(patient.previous),current=v(patient.position);
      if(!previous.is_finite()||!current.is_finite()||!socket_offset.is_finite())return false;
      std::array<V,32> chain{};chain[0]=terms.hit;chain[1]=terms.pose;chain[2]=socket_offset;chain[3]=previous;chain[4]=current;const int support=pool.add(chain);if(support<0)return false;
      auto row=[&](int kind,int mesh,Color ink,float x,float y,float z,float w){
       ++support_rows;
       return append({a.x,a.y,b.x,b.y,ink.r,ink.g,ink.b,ink.a,float(support),0,0,0,x,y,z,w,float(kind),1,long_effect,0},mesh,a.min(previous),b.max(current));
      };
      auto circle=[&](int kind,float radius,Color ink,float travel=0,float offset=0,bool aa=true){
       const V r=aa?circle_radii(radius):V(radius,radius);
       return row(kind,aa?4:8,ink,r.x,r.y,travel,offset);
      };
      auto arc=[&](int kind,int n,int mesh,bool loop,float radius,float start,float end,float flatten,Color ink,float width){
        std::array<V,32> offsets{};
       for(int k=0;k<n;++k){V p=axis(start+(end-start)*float(k)/float(n-1))*radius;p.y*=flatten;offsets[k]=p;}
       const int index=pool.add(offsets);if(index<0)return false;
       return row(kind,mesh,ink,ProjectileResident::width_aa(width),float(index),float(n),loop?1.f:0.f);
      };
      const float progress=clamp01(1-(u.heal-s.clock)/.6f);
      if(u.undead){
       if(!circle(23,3.5f+progress*2,alpha(jade,.18f+progress*.28f))||
          !circle(23,1.7f+progress,alpha(jade,.55f+progress*.40f)))return false;
       if(progress>=.58f){
        const float flight=(progress-.58f)/.42f;
        for(int i=6;i>=0;--i){
         const float tail=std::max(0.f,flight-i*.053f);
         if(!circle(27,3.f-i*.33f,alpha(jade,.95f-i*.115f),tail,-std::sin(tail*PI)*19))return false;
        }
        const float x=clamp01((flight-.48f)/.52f),fill=x*x*(3-2*x);
        if(!arc(28,20,fill==1.f?13:18,fill==1.f,14,-PI*.5f,-PI*.5f+TAU*std::max(.02f,fill),.48f,alpha(jade,fill*.86f),2))return false;
       }
      }else{
       const float strength=u.heal_reconnecting?.18f:progress;
       if(!circle(23,2.4f+strength*2.5f,alpha(gold,strength*.40f))||
          !circle(23,1.2f+strength*1.5f,rgb(255,247,212,.30f+strength*.66f)))return false;
       if(u.healing_active&&patient.active&&patient.hp>0){
        const Color beam=rgb(255,221,142);
        if(!row(24,3,alpha(beam,.28f),ProjectileResident::width_aa(6),0,0,0)||
           !row(24,3,beam,ProjectileResident::width_aa(1.6f),0,0,0)||
           !arc(25,22,15,true,17,0,TAU,1.f,beam,2))return false;
        const float flow=(s.clock-u.heal)*2.2f;
        for(int i=0;i<5;++i){const float x=flow+i*.2f;if(!circle(26,2.4f,beam,x-std::floor(x),-(i%3)*2,false))return false;}
       }
      }
     }
    }
   }
   if(u.role==IndependentBattle::Mage&&u.mage_barrage&&s.clock>=u.stun_until&&s.clock>=u.ward){
    const auto d=CampaignBodyPose::input(s,u,1,true);
    TroopPoseKernel::PositionTerms<V> terms;
    const auto f=TroopPoseKernel::evaluate<V>(d,s.clock,s.clock,0.0,&terms,false,u.walk_distance,skip_pose);
    if(f.row==3||f.row==4){
     static const V royal[2][5]={{V(45.3,66.3),V(65.1,72.9),V(91.3,62.7),V(98.6,54.6),V(94.1,49.9)},{V(50.5,91.6),V(80.6,88.9),V(100.9,68.6),V(105,48),V(95,40.6)}};
     static const V undead[2][5]={{V(49.2,52.6),V(65.3,59.8),V(97.1,50),V(98.9,45.8),V(94.4,38.8)},{V(66,84.8),V(105.5,68.4),V(109.9,65.4),V(108.2,57.8),V(104.6,51.4)}};
     if(f.column<0||f.column>=5||!terms.subtract){publication_error="socket_pose";return false;}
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
   root=rs->canvas_item_create();if(!root.is_valid())return false;root_visible=true;
   rs->canvas_item_set_parent(root,owner);rs->canvas_item_set_z_as_relative_to_parent(root,false);
   rs->canvas_item_set_z_index(root,20);rs->canvas_item_set_draw_index(root,100000);rs->canvas_item_set_interpolated(root,false);
  }
  gpu.triangle_pages_enabled=true;
  if(!gpu.submit_rows(rs,stage,int64_t(s.tick),s.clock,root,source,size,rows,spans,lo,hi,0,true,true)){publication_error="gpu_submission";return false;}
  if(!upload_fixed(rs)){publication_error="fixed_upload";return false;}
  path_references=pool.references;path_unique=int(paths.size());
  if(!paths.empty()&&paths_texture.is_valid()&&pool.same(previous_paths)){++path_reuses;}
  else if(!paths.empty()){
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
   ++path_uploads;path_bytes+=bytes.size();previous_paths=std::move(paths);
  }
  ++scans;return true;
 }
 bool present(RenderingServer* rs,const IndependentBattle::Snapshot& s,int64_t stage,RID owner,RID source,V size,double fraction,Rect2 view,bool air_batch,bool circles,bool combine,bool skip){
  if(!rs||!s.campaign||stage<=0||s.units.size()>StateStream::MAX_UNITS||!owner.is_valid()||!source.is_valid()||!size.is_finite()||size.x<=0||size.y<=0||!std::isfinite(s.clock)||!std::isfinite(fraction)||!view.is_finite())return reject(rs,"input");
  if(!air_batch||!circles)return reject(rs,"unbatched_diagnostic");
  if(parent.is_valid()&&(parent!=owner||atlas!=source||source_size!=size||epoch!=stage||int64_t(s.tick)<tick))return reject(rs,"owner_or_stale");
  if(!valid||tick!=int64_t(s.tick)||clock!=s.clock||circle_batch!=circles||circle_stroke!=combine||skip_pose!=skip){
   circle_batch=circles;circle_stroke=combine;skip_pose=skip;
   publication_error=nullptr;
   if(!publish(rs,s,stage,owner,source,size))return reject(rs,publication_error?publication_error:"publication");
   tick=int64_t(s.tick);clock=s.clock;epoch=stage;parent=owner;atlas=source;source_size=size;valid=true;
  }else ++frame_hits;
  fraction=std::clamp(fraction,0.0,1.0);
  if(!gpu.update_frame(rs,fraction,view))return reject(rs,"frame");
  if(!root_visible){rs->canvas_item_set_visible(root,true);root_visible=true;}error="";return true;
 }
 Dictionary statistics()const{
  auto d=gpu.statistics();d["snapshot_tick"]=tick;d["scans"]=int64_t(scans);d["path_uploads"]=int64_t(path_uploads);d["path_bytes"]=int64_t(path_bytes+fixed_bytes);d["fixed_bytes"]=int64_t(fixed_bytes);d["fixed_builds"]=int64_t(fixed_builds);d["fixed_hits"]=int64_t(fixed_hits);d["fixed_uploads"]=int64_t(fixed_uploads);d["fixed_rows"]=fixed_active_rows;d["fixed_cache_entries"]=int64_t(fixed_cache.size());d["fixed_evictions"]=int64_t(fixed_evictions);d["fixed_shared"]=int64_t(fixed_shared);d["fixed_vertices"]=int64_t(fixed_stream.size());d["path_reuses"]=int64_t(path_reuses);d["path_references"]=path_references;d["path_unique"]=path_unique;
  d["native_candidates"]=0;d["native_runs"]=0;d["native_visits"]=0;d["native_builds"]=0;d["frame_hits"]=int64_t(frame_hits);
  d["stun_rows"]=stun_rows;d["slow_rows"]=slow_rows;d["heal_rows"]=heal_rows;d["fall_rows"]=fall_rows;d["sweep_rows"]=sweep_rows;d["ward_rows"]=ward_rows;d["mage_rows"]=mage_rows;d["escape_rows"]=escape_rows;d["support_rows"]=support_rows;d["weapon_rows"]=weapon_rows;d["error"]=error;return d;
 }
};
}
