#pragma once
#include "skeleton_render_kernel.hpp"
#include <cmath>
#include <algorithm>

namespace TroopPoseKernel {
enum Flags { UNDEAD=1, SHIELD_HIT=2, STUNNED=4, AIMING=8, WARD=16, TREATING=32, HEAL=64, CASTING=128, BATCHABLE=256 };
template<class V> struct Input {
 V previous,current,velocity,front,locked,target,hit_direction;
 int role=0,team=0,formation=0,squad=0,flags=0;
 double hit_at=0,swing=0,strike=0,pull=0,recoil=0;
};
template<class V> struct Frame {
 V point; double rotation=0,mirror=1,brightness=1;
 int atlas=0,column=0,row=0;
};
// Record the two translation operands separately. Combining them first
// would change float addition order and can move subpixel rasterization.
template<class V> struct PositionTerms {V hit{},pose{};bool subtract=false;};
template<class V> V place(const Input<V>&s,const PositionTerms<V>&t,double fraction){
 const V point=s.previous+(s.current-s.previous)*fraction+t.hit;
 return t.subtract?point-t.pose:point+t.pose;
}
template<class V> Frame<V> evaluate(const Input<V>&s,double clock,double now,double fraction,PositionTerms<V>* terms=nullptr,bool warrior=false,double walk_distance=0,bool skip_idle_wave=false){
 constexpr double pi=3.14159265358979323846;
 const auto has=[&](int bit){return (s.flags&bit)!=0;};
 const double hit=std::clamp(1.0-(now-s.hit_at)/0.12,0.0,1.0);
 const V hit_offset=s.hit_direction*(hit*(has(SHIELD_HIT)?2.0:5.0));
 auto point=s.previous+(s.current-s.previous)*fraction+hit_offset;
 if(terms){terms->hit=hit_offset;terms->subtract=false;}
 Frame<V> f;f.point=point;f.brightness=1.0+hit*0.55;
 if(s.role==6){
  const bool moving=warrior?(walk_distance>=0&&(s.current-s.previous).length_squared()>0.05*0.05):s.velocity.length_squared()>38.0*38.0;
  const auto p=SkeletonRenderKernel::pose(s.front,moving,s.formation,s.swing,s.strike,clock,warrior,walk_distance);
  if(terms)terms->pose=p.offset;
  if(warrior)f.atlas=11;
  f.point=point+p.offset;f.rotation=p.rotation;f.mirror=p.mirror;f.column=p.column;f.row=p.row;return f;
 }
 V front=s.front;
 const bool moving=!has(STUNNED)&&s.velocity.length_squared()>256.0;
 const double wave=skip_idle_wave&&!moving?0.0:std::sin(clock*18.0+s.formation*1.7+s.squad);
 double phase=wave,stride=0;
 if(s.role==0){
  f.atlas=has(UNDEAD)?2:1;
  if(moving){if(s.velocity.dot(front)<0)phase=-phase;f.row=phase>0.35?1:(phase< -0.35?2:0);stride=std::abs(phase)*1.1;}
  if(has(SHIELD_HIT)&&hit>0.30){f.row=3;stride=0;}
  if(!has(UNDEAD))f.row+=s.team*4;
  f.brightness=1.0+hit*(has(SHIELD_HIT)?0.22:0.48);
 }else if(s.role==1){
  f.atlas=has(UNDEAD)?4:3;
  if(moving){if(s.velocity.dot(front)<0)phase=-phase;f.row=phase>0.35?1:(phase< -0.35?2:0);stride=std::abs(phase)*1.1;}
  if(!has(STUNNED)){if(s.recoil>0)f.row=5;else if(has(AIMING))f.row=s.pull>=0.66?4:3;}
 }else if(s.role==2){
  f.atlas=has(UNDEAD)?6:5;
  if(moving){if(s.velocity.dot(front)<0)phase=-phase;f.row=phase>0?1:2;stride=std::abs(phase);}
  if(has(WARD)){f.row=5;front=(s.target-point).normalized();}
  else if(!has(STUNNED)&&(has(AIMING)||s.recoil>0)){f.row=s.recoil>0?4:3;front=s.locked;}
 }else if(s.role==3){
  f.atlas=has(UNDEAD)?8:7;
  if(has(UNDEAD)){
   if(has(CASTING)){front=s.target;f.row=has(HEAL)?4:3;}
   else if(moving){front=s.velocity.normalized();f.row=wave>0?1:2;}
  }else{
   if(moving){front=s.velocity.normalized();f.row=wave>0?1:2;stride=std::abs(wave);}
   if(has(TREATING)){if(s.target.length_squared()>0)front=s.target;f.row=has(HEAL)?4:3;}
  }
 }
 const double angle=front.angle();
 const int sector=(int(std::round(angle*4.0/pi))%8+8)%8;
 constexpr int columns[]={2,1,0,1,2,3,4,3};
 f.column=columns[sector];f.mirror=sector>=3&&sector<=5?-1.0:1.0;
 // Godot angle_difference, wrapping the shortest difference.
 double diff=std::fmod(angle-sector*pi/4.0,2*pi);
 if(diff>pi)diff-=2*pi;else if(diff< -pi)diff+=2*pi;
 if(terms){terms->pose=V(0,stride);terms->subtract=true;}
 f.rotation=diff*0.40;f.point=point-V(0,stride);return f;
}
}
