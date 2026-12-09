#pragma once
#include "battle_motion_kernel.hpp"
#include <limits>
namespace SkeletonStateKernel {
constexpr double neginf=-std::numeric_limits<double>::infinity();
enum Action { INACTIVE, STUN, RECOVERY, WINDUP_STOP, LUNGE, STRIKE, CONTACT, CHASE, APPROACH, REPLAN, STOP };
template<class V> struct State {
 V position,previous,velocity,facing,goal,planned;
 double swing=neginf,ready=0,strike=neginf,next_plan=0;
 bool lunging=false;
 BattleMotionKernel::Travel<V> travel;
};
template<class V> struct Input {
 V target, target_velocity, low,high;
 double clock=0,delta=0,radius=0,target_radius=0,hand=8,speed=150,move_factor=1,attack_speed=1,
  windup=.23,recovery=.18,interval=1.25,contact_dot=.72,lunge_time=.16;
 bool active=true,stunned=false,target_exists=false,target_valid=false,screened=false,after_plan=false;
};
template<class V> struct Result { Action action=INACTIVE; V destination; bool reserve=false,navigation=false,contact=false; };
template<class V> Action classify(const State<V>&s,const Input<V>&p){
 if(!p.active)return INACTIVE;
 if(p.stunned)return STUN;
 if(s.swing!=neginf){
  if(p.clock>=s.swing)return STRIKE;
  if(s.lunging&&p.target_exists&&p.target_valid&&s.swing-p.clock>p.windup-p.lunge_time){
   const auto offset=p.target-s.position;
   if(s.facing.dot(offset.normalized())>=p.contact_dot&&offset.length()>p.radius+p.target_radius-5)return LUNGE;
  }
  return WINDUP_STOP;
 }
 if(p.clock<s.strike)return RECOVERY;
 if(!p.after_plan&&(p.clock>=s.next_plan||!p.target_exists||!p.target_valid))return REPLAN;
 if(!p.target_exists)return STOP;
 const double reach=p.radius+p.target_radius+p.hand;
 if(s.position.distance_squared_to(p.target)<=reach*reach&&!p.screened){
  const auto aim=s.position.direction_to(p.target);
  const double fleeing=p.target_velocity.dot(aim);
  if(fleeing>=55){
   const double closing=std::clamp(double(s.velocity.dot(aim)),0.0,p.speed);
   const double projected=s.position.distance_to(p.target)+fleeing*p.windup-closing*p.lunge_time;
   if(p.clock<s.ready||projected>reach)return CHASE;
  }
  return CONTACT;
 }
 return APPROACH;
}
template<class V> void stop(State<V>&s,Result<V>&r){
 s.velocity=V();s.goal=s.position;s.planned=V(std::numeric_limits<double>::infinity(),std::numeric_limits<double>::infinity());r.reserve=true;
}
template<class V> void steer(State<V>&s,const Input<V>&p,V target,V push,Result<V>&r){
 const double speed=p.speed*p.move_factor;
 const auto offset=target-s.position;
 const auto desired=offset.normalized()*speed*std::clamp(double(offset.length())/21.0,0.0,1.0)+push;
 s.velocity=s.velocity.move_toward(desired.limit_length(speed+25.0),1150.0*p.delta);
 const auto proposed=s.position+s.velocity*p.delta;
 s.position=proposed.clamp(p.low,p.high);
 r.contact=!s.position.is_equal_approx(proposed);
 if(r.contact){const auto normal=proposed.direction_to(s.position);s.velocity-=normal*std::min(0.0,double(s.velocity.dot(normal)));}
}
template<class V> Result<V> step(State<V>&s,const Input<V>&p,V separation){
 Result<V> r;r.action=classify(s,p);
 if(r.action==INACTIVE||r.action==REPLAN)return r;
 s.previous=s.position;
 switch(r.action){
 case STUN:s.swing=s.strike=neginf;s.lunging=false;s.velocity=V();break;
 case RECOVERY:break;
 case STOP:stop(s,r);break;
 case WINDUP_STOP:
  if(s.lunging&&p.target_exists&&p.target_valid&&s.swing-p.clock>p.windup-p.lunge_time)s.lunging=false;
  stop(s,r);break;
 case STRIKE:stop(s,r);s.swing=neginf;s.lunging=false;s.strike=p.clock+p.recovery;break;
 case LUNGE:steer(s,p,p.target,V(),r);break;
 case CHASE:{const auto aim=s.position.direction_to(p.target);steer(s,p,p.target-aim*(p.radius+p.target_radius-6),V(),r);break;}
 case CONTACT:{
  const auto aim=s.position.direction_to(p.target);
  if(p.target_velocity.dot(aim)>=55)s.lunging=true;else stop(s,r);
  if(aim.length_squared()>0)s.facing=aim;
  if(p.clock>=s.ready){s.swing=p.clock+p.windup;s.ready=p.clock+p.interval/p.attack_speed;}
  break;
 }
 case APPROACH:{
  const auto q=BattleMotionKernel::advance(s.position,s.velocity,s.facing,s.goal,p.low,p.high,separation,p.speed*p.move_factor,p.delta,p.clock,s.travel);
  s.position=q.position;s.velocity=q.velocity;s.facing=q.facing;r.destination=q.destination;r.navigation=q.navigation_updated;r.contact=q.contact;
  if(q.stalled)s.next_plan=p.clock;
  break;
 }
 default:break;
 }
 return r;
}
}
