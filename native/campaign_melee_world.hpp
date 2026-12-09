#pragma once
#include "skeleton_state_kernel.hpp"
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_vector2_array.hpp>
#include <godot_cpp/variant/packed_vector4_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <godot_cpp/variant/rect2.hpp>
#include <vector>
#include <array>

class CampaignMeleeWorld : public godot::RefCounted {
 GDCLASS(CampaignMeleeWorld,godot::RefCounted)
 using V=godot::Vector2;using P2=godot::PackedVector2Array;using P4=godot::PackedVector4Array;
 using I=godot::PackedInt32Array;using D=godot::PackedFloat64Array;
 // Stable slot-indexed, contiguous authoritative ordinary melee state.
 // The script projects pose/timers for the existing renderer and receives
 // strike events. External interruptions/reset upload a new brain revision.
 std::vector<V> facing;
 std::vector<double> swing,ready,recovery;
 std::vector<uint8_t> lunging,initialized;
 std::vector<std::array<double,8>> config;
 int64_t steps=0,units=0,uploads=0,impacts=0,stationary=0,moves=0;
 void grow(int n){
  if(n<=int(facing.size()))return;
  facing.resize(n);swing.resize(n,SkeletonStateKernel::neginf);ready.resize(n,0);
  recovery.resize(n,SkeletonStateKernel::neginf);lunging.resize(n,0);initialized.resize(n,0);config.resize(n);
 }
protected:
 static void _bind_methods(){
  using namespace godot;
  ClassDB::bind_method(D_METHOD("step","slots","poses","targets","goals","pushes","dynamic","flags","patch_slots","patch_facing","patch_times","patch_lunge","patch_config","bounds","clock","delta"),&CampaignMeleeWorld::step);
  ClassDB::bind_method(D_METHOD("statistics"),&CampaignMeleeWorld::statistics);
  ClassDB::bind_method(D_METHOD("clear"),&CampaignMeleeWorld::clear);
 }
public:
 void clear(){facing.clear();swing.clear();ready.clear();recovery.clear();lunging.clear();initialized.clear();config.clear();steps=units=uploads=impacts=stationary=moves=0;}
 // Dynamic parameters: radius,target radius,move factor,attack speed.
 // Cached config patch: hand,speed,windup,recovery,interval,contact dot,lunge time,clearance.
 // Flags: target valid=1, stunned=2, screened=4, exact terrain commit=8.
 godot::Array step(const I&slots,const P4&poses,const P4&targets,const P2&goals,const P2&pushes,const P4&dynamic,const I&flags,
  const I&patch_slots,const P2&patch_facing,const D&patch_times,const I&patch_lunge,const D&patch_config,godot::Rect2 bounds,double clock,double dt){
  using namespace godot;using namespace SkeletonStateKernel;
  Array out;int n=slots.size(),limit=int(facing.size());
  if(poses.size()!=n||targets.size()!=n||goals.size()!=n||pushes.size()!=n||dynamic.size()!=n||flags.size()!=n||
     patch_facing.size()!=patch_slots.size()||patch_times.size()!=patch_slots.size()*3||patch_lunge.size()!=patch_slots.size()||patch_config.size()!=patch_slots.size()*8||
     !std::isfinite(clock)||!std::isfinite(dt)||dt<=0||dt>.1||!bounds.has_area())return out;
  for(int k:patch_slots){if(k<0||k>=20000)return out;limit=std::max(limit,k+1);}
  std::vector<uint8_t> seen(limit,0);
  for(int i=0;i<patch_slots.size();++i){int k=patch_slots[i];if(seen[k]||!patch_facing[i].is_finite())return out;seen[k]=1;
   for(int j=0;j<3;++j)if(std::isnan(patch_times[i*3+j]))return out;
   for(int j=0;j<8;++j)if(!std::isfinite(patch_config[i*8+j]))return out;
   if(patch_config[i*8+1]<0||patch_config[i*8+4]<=0||patch_config[i*8+7]<0)return out;
  }
  for(int i=0;i<n;++i){
   int k=slots[i];if(k<0||k>=limit||(seen[k]&2)||(!(seen[k]&1)&&(k>=int(initialized.size())||!initialized[k])))return out;
   seen[k]|=2;if(!poses[i].is_finite()||!targets[i].is_finite()||!goals[i].is_finite()||!pushes[i].is_finite())return out;
   if(!dynamic[i].is_finite()||dynamic[i].w<=0)return out;
  }
  grow(limit);
  for(int i=0;i<patch_slots.size();++i){int k=patch_slots[i];facing[k]=patch_facing[i];swing[k]=patch_times[i*3];ready[k]=patch_times[i*3+1];recovery[k]=patch_times[i*3+2];lunging[k]=patch_lunge[i]!=0;initialized[k]=1;for(int j=0;j<8;++j)config[k][j]=patch_config[i*8+j];}
  uploads+=patch_slots.size();
  P4 motion;P2 dirs;D times;I actions;motion.resize(n);dirs.resize(n);times.resize(n*3);actions.resize(n);
  auto*o=motion.ptrw();auto*d=dirs.ptrw();auto*t=times.ptrw();auto*a=actions.ptrw();
  for(int i=0;i<n;++i){
   int k=slots[i];auto pose=poses[i],target=targets[i];const auto&p=config[k];const auto m=dynamic[i];
   State<V> s{};s.position=V(pose.x,pose.y);s.previous=s.position;s.velocity=V(pose.z,pose.w);s.facing=facing[k];s.goal=goals[i];
   s.swing=swing[k];s.ready=ready[k];s.strike=recovery[k];s.lunging=lunging[k]!=0;
   Input<V> q{};q.target=V(target.x,target.y);q.target_velocity=V(target.z,target.w);q.clock=clock;q.delta=dt;q.radius=m.x;q.target_radius=m.y;q.hand=p[0];q.speed=p[1];q.move_factor=m.z;q.attack_speed=m.w;q.windup=p[2];q.recovery=p[3];q.interval=p[4];q.contact_dot=p[5];q.lunge_time=p[6];q.target_exists=q.target_valid=flags[i]&1;q.stunned=flags[i]&2;q.screened=flags[i]&4;q.after_plan=true;
   const double inset=std::max(24.0,p[7]);q.low=bounds.position+V(inset,inset);q.high=bounds.get_end()-V(inset,inset);
   auto action=classify(s,q);
   auto advance=[&](V goal,V push){
    const double speed=q.speed*q.move_factor;
    const V offset=goal-s.position;const V desired=offset.normalized()*speed*std::clamp(double(offset.length())/21.,0.,1.)+push;
    s.velocity=s.velocity.move_toward(desired.limit_length(speed+25.),1150.*dt);
    const V proposed=s.position+s.velocity*dt;
    // Geometry is applied by the campaign adapter for obstructed maps.
    if(flags[i]&8)s.position=proposed;
    else{ s.position=proposed.clamp(q.low,q.high);
     if(!s.position.is_equal_approx(proposed)){V normal=proposed.direction_to(s.position);s.velocity-=normal*std::min(0.,double(s.velocity.dot(normal)));}
    }
    ++moves;
   };
   switch(action){
    case STUN:s.swing=s.strike=neginf;s.lunging=false;s.velocity=V();break;
    case RECOVERY:break;
    case STOP:s.velocity=V();break;
    case WINDUP_STOP:
     if(s.lunging&&q.target_exists&&q.target_valid&&s.swing-clock>q.windup-q.lunge_time)s.lunging=false;
     s.velocity=V();break;
    case STRIKE:s.velocity=V();s.swing=neginf;s.strike=clock+q.recovery;s.lunging=false;++impacts;break;
    case LUNGE:advance(q.target,V());break;
    case CHASE:{const auto aim=s.position.direction_to(q.target);advance(q.target-aim*(q.radius+q.target_radius-6),V());break;}
    case CONTACT:{
     const auto aim=s.position.direction_to(q.target);
     if(q.target_velocity.dot(aim)>=55)s.lunging=true;else s.velocity=V();
     if(aim.length_squared()>0)s.facing=aim;
     if(clock>=s.ready){s.swing=clock+q.windup;s.ready=clock+q.interval/q.attack_speed;}
     break;
    }
    case APPROACH:{
     V goal=goals[i];if(!(flags[i]&8)&&goal!=s.position)goal=goal.clamp(q.low+V(1,1),q.high-V(1,1));
     advance(goal,pushes[i]);if(s.velocity.length_squared()>900.f)s.facing=s.velocity.normalized();break;
    }
    default:break;
   }
   if(action!=APPROACH&&action!=LUNGE&&action!=CHASE)++stationary;
   facing[k]=s.facing;swing[k]=s.swing;ready[k]=s.ready;recovery[k]=s.strike;lunging[k]=s.lunging;
   o[i]=Vector4(s.position.x,s.position.y,s.velocity.x,s.velocity.y);d[i]=s.facing;
   t[i*3]=s.swing;t[i*3+1]=s.ready;t[i*3+2]=s.strike;a[i]=int(action)|(s.lunging?16:0);
  }
  ++steps;units+=n;out.append(motion);out.append(dirs);out.append(times);out.append(actions);return out;
 }
 godot::Dictionary statistics()const{
  godot::Dictionary d;d["slots"]=int64_t(facing.size());d["steps"]=steps;d["units"]=units;d["brain_uploads"]=uploads;d["strike_events"]=impacts;d["stationary_actions"]=stationary;d["moves"]=moves;return d;
 }
};
