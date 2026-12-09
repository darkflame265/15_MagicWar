#pragma once
#include <cmath>
#include <algorithm>
#include <limits>

namespace BattleMotionKernel {
// Travel state matches FormationCover.Travel.advance on ordinary open ground.
template<class V> struct Travel {
 V waypoint,blocked;
 double best_gap,progress_at,retry_at;
 bool advance(V origin,V destination,double clock) {
  const double gap=origin.distance_to(destination);
  if(gap<=11.0){progress_at=-std::numeric_limits<double>::infinity();return false;}
  if(progress_at==-std::numeric_limits<double>::infinity()||waypoint.distance_squared_to(destination)>576.0||gap<=best_gap-8.0){
   waypoint=destination;best_gap=gap;progress_at=clock;return false;
  }
  if(clock-progress_at<0.40)return false;
  blocked=destination;retry_at=clock+0.95;
  progress_at=-std::numeric_limits<double>::infinity();return true;
 }
};
template<class V> struct Step {
 V position,velocity,facing,destination;
 bool navigation_updated=false,contact=false,stalled=false;
};
template<class V> Step<V> advance(V origin,V velocity,V facing,V goal,V low,V high,
 V push,double speed,double delta,double clock,Travel<V> &travel){
 Step<V> result;
 result.navigation_updated=!goal.is_equal_approx(origin);
 result.destination=result.navigation_updated?goal.clamp(low+V(1,1),high-V(1,1)):goal;
 result.stalled=travel.advance(origin,result.destination,clock);
 const auto offset=result.destination-origin;
 const auto desired=offset.normalized()*speed*std::clamp(double(offset.length())/21.0,0.0,1.0)+push;
 result.velocity=velocity.move_toward(desired.limit_length(speed+25.0),1150.0*delta);
 const auto proposed=origin+result.velocity*delta;
 result.position=proposed.clamp(low,high);
 result.contact=!result.position.is_equal_approx(proposed);
 if(result.contact){
  const auto normal=proposed.direction_to(result.position);
  result.velocity-=normal*std::min(0.0,double(result.velocity.dot(normal)));
 }
 result.facing=result.velocity.length_squared()>900.0?result.velocity.normalized():facing;
 return result;
}
}
