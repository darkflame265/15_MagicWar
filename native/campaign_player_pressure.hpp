#pragma once
#include <algorithm>
#include <cmath>

// Pure policy, no Godot or separate AI owner. Distances are world pixels.
namespace PlayerPressure {
constexpr float Close=250.f,Notice=500.f,Observation=1000.f,RecruitReach=850.f,HardLeash=1100.f;
constexpr float LocalHold=1.5f,HoldSeconds=3.f,RecruitInterval=3.f;
constexpr int MaxHunters=18,MaxTotal=24;
inline int classify(float enemy_sq,float ally_sq,float rear_sq,bool behind){
 if(enemy_sq>Notice*Notice)return 0;
 if(rear_sq<=Close*Close&&(behind||ally_sq>400.f*400.f))return 3;
 if(enemy_sq<=Close*Close&&(behind||ally_sq>220.f*220.f))return 2;
 return 1;
}
inline int hunter_quota(int count,int level){
 if(level<=0||count<6)return 0;
 return std::min(MaxHunters,count*3/10);
}
inline int local_quota(int count,int level){
 return level>0?std::min(8,std::max(1,int(std::floor(count*.15f)))):0;
}
inline int role_cap(int count){
 // Preserve at least half of each multi-body eligible role.
 return count<=1?count:std::min(count-1,std::max(1,int(std::floor(count*.5f))));
}
inline bool hunter_role(int role){return role>=0&&role<=3;}
inline bool local_role(int role){return (role>=0&&role<=2)||role==6||role==7||role==10;}
inline int role_priority(int role){
 switch(role){case 1:return 0;case 2:return 1;case 0:return 2;case 3:return 3;default:return 4;}
}
struct State {
 int level=0;
 float hold_until=0,next_recruit=0;
 void observe(int observed,float now){
  if(observed>0){
   // Escalation may accelerate the initial response, but repeatedly crossing
   // a threshold cannot reset the recruitment lockout.
   level=observed;hold_until=now+HoldSeconds;
  }else if(now>=hold_until)level=0;
 }
};
}
