#pragma once
#include <algorithm>
#include <cmath>
#include <limits>
namespace SkeletonRenderKernel {
// The same atlas rows, timing, bob, mirroring and lean as SkeletonPose.live_frame.
// Generic numeric kernel is independently testable without starting Godot.
template<class V> struct Pose {V offset;double rotation,mirror;int column,row;};
template<class V> Pose<V> pose(V facing,bool moving,int formation,double swing,double strike,double clock,bool warrior=false,double walk_distance=0){
 constexpr double pi=3.1415926535897932384626433832795;
 constexpr double neginf=-std::numeric_limits<double>::infinity();
 int row=0;V lean{};double rotation=0,bob=0;
 const double phase=clock*8.5+formation*0.67;
 if(swing!=neginf){
  row=warrior?3:2;const double windup=std::clamp(1.0-(swing-clock)/(warrior?0.30:0.23),0.0,1.0);
  lean=-facing*(2.0*windup);bob=-1.5*windup;
 }else if(clock<strike){
  const double elapsed=0.18-(strike-clock);
  if(elapsed<0.06){row=warrior?4:3;lean=facing*(3.5+(5.0-3.5)*elapsed/0.06);}
  else if(elapsed<0.12){row=4;lean=facing*4.5;}
  else{row=5;const double recovery=(elapsed-0.12)/(0.18-0.12);
   lean=facing*(3.0+(0.0-3.0)*recovery);rotation=-facing.x*std::sin(recovery*pi)*0.11;}
 }else if(warrior&&moving){
  constexpr int rows[]={1,8,2,9}; // Contact, pass, opposite contact, pass.
  const double step=walk_distance/20.0+(formation&7)*0.5;
  row=rows[int(step)%4];
  bob=(1.0-std::cos((step-0.5)*pi))*0.60;
 }else if(moving){
  const double wave=std::sin(phase);row=wave>0.06?1:0;bob=std::abs(wave)*2.4;
 }
 const int sector=(int(std::round(double(facing.angle())*4.0/pi))%8+8)%8;
 constexpr int columns[]={2,1,0,1,2,3,3,3};
 const double flip=sector>=3&&sector<=5?-1.0:1.0;
 if(warrior){
  constexpr int sword_columns[]={2,1,0,1,2,3,4,3};
  return {(lean-V(0,bob))*(41.0/51.0),rotation,flip,sword_columns[sector],row};
 }
 const double tilt=sector==5?-0.19:(sector==7?0.19:0.0);
 return {(lean-V(0,bob))*(41.0/51.0),rotation+tilt,flip,columns[sector],row};
}
}
