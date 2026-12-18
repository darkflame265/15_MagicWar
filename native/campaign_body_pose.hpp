#pragma once
// Shared presentation-only body rules. No simulation or RenderingServer calls.
#include "independent_battle_core.hpp"
#include "troop_pose_kernel.hpp"
#include "campaign_unit_fx.hpp"
#include <godot_cpp/variant/transform2d.hpp>
#include <godot_cpp/variant/rect2.hpp>
namespace CampaignBodyPose {
using V=godot::Vector2;using godot::Rect2;using godot::Transform2D;using godot::Color;
using Input=TroopPoseKernel::Input<V>;
using Frame=TroopPoseKernel::Frame<V>;
inline V vec(IndependentBattle::Vec p){return V(p.x,p.y);}
 inline int visual_phase(const IndependentBattle::Pose& u,float clock,bool campaign){
  if(u.deployment_pending)return 0;
  if(u.hp>0&&u.active)return 1;
  if(!campaign)return 0;
  if(u.hp>0&&u.undead&&std::isfinite(u.rise_until))return 4;
  if(u.hp<=0&&std::isfinite(u.hit)){
   if(clock<u.hit+.44f)return 2;
   // A reserved grave is still visible until a successful landing changes its state.
   if(u.team==0&&u.undead)return 3;
  }
  return 0;
 }

inline Input input(const IndependentBattle::Snapshot& s,const IndependentBattle::Pose& u,int phase,bool campaign){
 Input d;
   d.previous=vec(u.previous);d.current=vec(u.position);d.velocity=vec(u.velocity);d.front=vec(u.facing);d.locked=d.front;
   d.target=vec(u.aim);d.hit_direction=vec(u.hit_direction);d.role=u.role==IndependentBattle::Warrior?IndependentBattle::Skeleton:u.role;d.team=u.team;d.formation=u.formation;d.squad=u.squad;
   d.flags=(u.undead?1:0)|(u.guarded?2:0);
   if(s.clock<u.stun_until)d.flags|=TroopPoseKernel::STUNNED;
    if(u.fire!=-IndependentBattle::INF)d.flags|=TroopPoseKernel::AIMING;
   if(s.clock<u.ward){d.flags|=TroopPoseKernel::WARD;d.target=d.current+d.front*85;}
   if(u.role==3&&u.heal!=-IndependentBattle::INF&&(!campaign||u.visual_patient>=0)){
    d.flags|=u.undead?TroopPoseKernel::CASTING:TroopPoseKernel::TREATING;
    if(s.clock>=u.heal-(u.undead&&campaign?.6f*(1.f-.58f):0.f))d.flags|=TroopPoseKernel::HEAL;
    d.target=d.front;
    if(campaign&&u.visual_patient>=0){const auto& patient=s.units[size_t(u.visual_patient)];d.target=vec(patient.position-u.position).normalized();}
   }
   d.hit_at=u.hit;d.swing=u.swing;d.strike=u.strike;d.pull=std::clamp(1.0-(u.fire-s.clock)/(u.role==IndependentBattle::Mage?.60:.32),0.0,1.0);d.recoil=std::clamp(double(u.flash-s.clock)/.12,0.0,1.0);
    if(phase==1&&std::isfinite(u.reaction.at)){
     d.hit_direction=V(); // apply_phase owns the offset, including authored knight frames.
     d.hit_at=u.reaction.at;
     d.flags=(d.flags&~2)|(u.reaction.guarded?2:0);
    }
    if(phase!=1){d.velocity=V();d.swing=d.strike=-IndependentBattle::INF;d.hit_at=-IndependentBattle::INF;d.flags&=TroopPoseKernel::UNDEAD;d.recoil=0;}
 return d;
}
// Retain translation operation order for GPU interpolation. No combined
// offset: regrouping float additions changes rasterization.
struct PositionChain {
 V previous,current,hit,pose,extra;
 bool subtract_pose=false,subtract_extra=false;
 void clear_offsets(){hit=pose=extra=V();subtract_pose=subtract_extra=false;}
 void fixed(V p){previous=current=p;clear_offsets();}
};
inline bool authored(const IndependentBattle::Pose& u,bool campaign){
 return campaign&&(u.role==4||u.role==7||((u.role==IndependentBattle::Skeleton||u.role==IndependentBattle::Warrior)&&!u.undead));
}
inline void layout(const IndependentBattle::Pose& u,bool campaign,int phase,V render_point,Frame& f,Rect2& body,Rect2& region,PositionChain* chain=nullptr){
 body=f.atlas==0?Rect2(-20.5,-25,41,41):Rect2(-27,-27,54,54);
 region=Rect2(f.column*128,f.row*128,128,128);
 if(f.atlas==11){
  body=Rect2(-30,-39,60,60);
  int row=f.row;
  if(campaign&&phase==1){
   if(u.special_action==6)row=3;
   else if(u.special_action==7)row=4;
   else if(u.sword_charge_recover)row=5;
   if(u.special_action==7||u.sword_charge_recover){f.point=render_point;f.rotation=0;if(chain)chain->clear_offsets();}
  }
  region=Rect2(f.column*192,row*192,192,192);
 }
}
// Geometry and effect intent are shared; the existing renderer remains
// the owner of actual FX submission and counters.
struct Extras {
 V blade_axis,at;
 int knight_row=-1,knight_column=0;
 float giant_sweep=-1;
 bool giant_walk=false,ghosts=false;
 double ghost_rotation=0,ghost_flip=1;
};
inline Extras apply_authored(const IndependentBattle::Snapshot& s,const IndependentBattle::Pose& u,const Input& d,int phase,V render_point,Frame& f,Rect2& body,Rect2& region,Transform2D& t,Color& color,bool skip_overwritten_pose,PositionChain* chain=nullptr){
 Extras e;
 constexpr double pi=3.14159265358979323846;
 int sector=0;double flip=1.;
 if(!skip_overwritten_pose||u.role==7){sector=(int(std::round(d.front.angle()*4/pi))%8+8)%8;flip=sector>=3&&sector<=5?-1.:1.;}
 if(u.role==7){
  constexpr int columns[]={1,3,0,3,1,2,2,2};
  int row=0;
  const V hit=d.hit_direction*(phase==1?std::clamp(1.f-(s.clock-u.hit)/.12f,0.f,1.f)*5.f:0.f);
  const V at=render_point+hit;
  V feet=at+V(0,33);float rotation=0,scale=1;
  if(chain){chain->clear_offsets();chain->hit=hit;chain->pose=V(0,33);}
  if(phase==1&&std::isfinite(u.swing)){
   const float load=CampaignUnitFx::clamp01(1-(u.swing-s.clock)/.43f);
   const V extra=d.front*(4*load);
   feet-=extra;rotation=-d.front.x*load*.13f;scale-=.045f*load;
   if(chain){chain->extra=extra;chain->subtract_extra=true;}
  }else if(phase==1&&s.clock<u.strike){
   const float elapsed=std::max(0.f,.32f-(u.strike-s.clock));
   if(elapsed<.19f){row=1;e.giant_sweep=elapsed;e.at=at;}
   const float follow=1-CampaignUnitFx::clamp01(elapsed/.32f);
   const V extra=d.front*(5.5f*follow);
   feet+=extra;rotation=d.front.x*.13f*follow;
   if(chain)chain->extra=extra;
  }else if(phase==1&&d.previous.distance_to(d.current)>.05f){
   row=2+std::min(3,int(u.walk_distance/20.f));e.giant_walk=true;
  }
  f.atlas=9;body=Rect2(-70,-119.22,140,140);region=Rect2(columns[sector]*640,row*640,640,640);
  const float slant=sector==5?-.16f:sector==7?.16f:0.f;
  t=Transform2D(rotation+slant,V(flip,scale),0,feet);
  color=Color(1+(f.brightness-1)*(.5/.55),1+(f.brightness-1)*(.5/.55),1+(f.brightness-1)*(.5/.55));
 }else{
  constexpr int columns[]={2,1,0,1,2,3,3,3};
  int row=phase==1&&(u.swing!=-IndependentBattle::INF||s.clock<u.strike)?2:d.velocity.length_squared()>25?int(s.clock*5)%2:0;
  V front=d.front;
  if(phase==1&&u.special_action==8)row=0;
  e.blade_axis=front.rotated(.42);
  if(phase==1&&u.special_action!=0){
   V axis=vec(u.special_axis);
   if(axis.length_squared()<.001)axis=front;
   if(u.special_action==1){
    e.blade_axis=axis.rotated(.42*(1-u.special_progress));row=2;
   }else if(u.special_action==3){
    e.blade_axis=axis.rotated(u.special_progress*2*pi);front=e.blade_axis;row=2;
   }else if(u.special_action==2||u.special_action==4||u.special_action==5||u.special_action==6||u.special_action==7){
    e.blade_axis=axis;front=axis;row=(u.special_action==2||u.special_action==6)?2:3;
   }
  }
  sector=(int(std::round(front.angle()*4/pi))%8+8)%8;flip=sector>=3&&sector<=5?-1.:1.;
  f.mirror=flip;
  e.knight_row=row;e.knight_column=columns[sector];
  f.atlas=10;body=Rect2(-34,-51,68,68);region=Rect2(e.knight_column*192,(row+(u.team==0?4:0))*192,192,192);
  const V hit=d.hit_direction*(phase==1?std::clamp(1.f-(s.clock-u.hit)/.12f,0.f,1.f)*5.f:0.f);
  const V at=render_point+hit;
  if(chain){chain->clear_offsets();chain->hit=hit;}
  const float lean=sector==5?-.14f:sector==7?.14f:0.f;
  const float rotation=(phase==1&&(u.special_action==4||u.special_action==5))?front.x*.15f:0.f;
  t=Transform2D(rotation+lean,V(flip,1)*(u.role==IndependentBattle::Knight?1.f:.73f),0,at);
  if(phase==1&&(u.special_action==4||u.special_action==5)){
   e.ghosts=true;e.at=at;e.ghost_rotation=rotation+lean;e.ghost_flip=flip;
  }
 }
 return e;
}
inline void apply_phase(const IndependentBattle::Snapshot& s,const IndependentBattle::Pose& u,const Input& d,int phase,V render_point,Frame& f,Rect2& body,Rect2& region,Transform2D& t,Color& color,PositionChain* chain=nullptr){
 const auto& reaction=u.reaction;
 const float age=s.clock-reaction.at;
 if(phase==1&&age>=0.f&&age<.16f){
  const float life=reaction.guarded?.10f:(reaction.heavy?.16f:.13f);
  const float release=std::clamp((life-age)/(life-.024f),0.f,1.f);
  const float weight=std::min(1.f,age/.024f)*release*release;
  const V axis=vec(reaction.axis).normalized();
  const V offset=axis*(weight*(reaction.guarded?1.6f:(reaction.heavy?4.6f:3.f)));
  const float tilt=axis.x*weight*(reaction.guarded?.025f:(reaction.heavy?.10f:.065f));
  t.columns[0]=t.columns[0].rotated(tilt);
  t.columns[1]=t.columns[1].rotated(tilt);
  t.set_origin(t.get_origin()+offset);
  if(chain)chain->hit=offset;
 }
 if(phase==3){
  f.atlas=0;body=Rect2(-25.5,-36,51,51);region=Rect2(0,1152,128,128);
  color=Color(1,1,1);t=Transform2D(0,vec(u.position));
  if(chain)chain->fixed(t.get_origin());
 }else if(phase==2){
  const float p=std::clamp((s.clock-u.hit)/.44f,0.f,1.f);
  const auto style=CampaignUnitFx::fall_style(u);
  if(style.landing>0){
   // Recoil follows the fatal hit, then weight settles onto the ground.
   V axis=vec(u.hit_direction).normalized();
   if(axis.length_squared()<.01f)axis=-d.front.normalized();
   const float side=std::abs(axis.x)>.08f?axis.x:(u.id%2?.36f:-.36f);
   const float q=std::min(p/style.landing,1.f);
   const float drop=q*q;
   const float push=q*(2-q);
   const float settle=std::clamp((p-style.landing)/.18f,0.f,1.f);
   const float bounce=4*settle*(1-settle);
   const float fade=(p-style.landing)/(1-style.landing);
   const float opacity=1-std::max(0.f,fade)*std::max(0.f,fade);
   const V at=vec(u.position)+axis*(style.travel*push)+V(0,9*drop-1.5f*bounce);
   t=Transform2D(f.rotation+side*style.roll*(push*.32f+drop*.68f-.06f*bounce),
                 V(f.mirror,1-style.compress*drop+.055f*bounce),0,at);
   color=Color(1-.25f*drop,1-.28f*drop,1-.31f*drop,opacity);
   if(chain)chain->fixed(at);
   return;
  }
  const bool giant=u.role==IndependentBattle::Giant;
  const float fall=CampaignUnitFx::ease_out(p,giant?.58f:.55f);
  const float scale=giant?1.f:41.f/51.f;
  const V point=vec(u.position)+(-vec(u.facing)*fall*(giant?10.f:13.f)+V(0,giant?33.f:fall*7))*scale;
  const int sector=(int(std::round(d.front.angle()*4/CampaignUnitFx::PI))%8+8)%8;
  const float slant=giant?(sector==5?-.16f:sector==7?.16f:0.f):float(f.rotation);
  t=Transform2D(slant-(d.front.x>0?1.f:d.front.x<0?-1.f:0.f)*fall*(giant?.65f:1.f),V(f.mirror,1.f-fall*(giant?.76f:.72f)),0,point);
  color=giant?CampaignUnitFx::rgb(226,209,188,1-p*p):Color(.84,.78,.69,1-p*p);
  if(chain)chain->fixed(t.get_origin());
 }else if(phase==4){
  const float p=std::clamp(1.f-(u.rise_until-s.clock)/.4f,0.f,1.f);
  const float rise=std::max(.01f,p*p*(3.f-2.f*p));
  if(f.atlas==11){
   region.position.y=(p<.38f?6:p<.75f?7:0)*192;
   color.a=std::min(1.f,p/.24f);
  }else if(u.role==IndependentBattle::Skeleton){
   region.position.y=(6+std::min(2,int(p*3)))*128;
  }else if(u.role==IndependentBattle::Giant){
   const float expansion=CampaignUnitFx::ease_out(p,.48f);
   const int sector=(int(std::round(d.front.angle()*4/CampaignUnitFx::PI))%8+8)%8;
   t=Transform2D(sector==5?-.16f:sector==7?.16f:0.f,V(f.mirror,.3f+.7f*expansion),0,render_point+V(0,33));
   color=Color(1,1,1,expansion);
   if(chain){chain->clear_offsets();chain->hit=V(0,33);}
  }else{
   const float base=body.get_end().y;
   body.size.y*=rise;body.position.y=9+(base-9)*rise*rise-body.size.y;
   region.size.y*=rise;color=Color(1,1,1,std::min(1.f,p/.55f));
  }
  if(u.player_raised){
   const float reveal=std::clamp((p-.24f)/.30f,0.f,1.f);
   color.a*=reveal*reveal*(3.f-2.f*reveal);
  }
 }
}
}
