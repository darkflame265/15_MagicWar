#pragma once
#include <algorithm>
#include <cmath>
#include <limits>
// Shared swept circle contact: identical algebra and early exits to
// BulletSimulation. No scene or engine objects are required.
namespace ProjectileContact {
constexpr float bullet_radius = 3.5f;
template<class V,class T> T circle(V from,V travel,V center,T radius){
 const V offset=from-center;
 const T c=offset.length_squared()-radius*radius;
 if(c<=0)return 0;
 const T a=travel.length_squared(),b=offset.dot(travel);
 const T inf=std::numeric_limits<T>::infinity();
 if(a==0||b>=0)return inf;
 const T discriminant=b*b-a*c;
 if(discriminant<0)return inf;
 const T t=(-b-std::sqrt(discriminant))/a;
 return t<=1?t:inf;
}

template<class V> float capsule(V from,V travel,V start,V end,V axis,V normal,float length,float radius){
 const V to=from+travel;
 const float inf=std::numeric_limits<float>::infinity();
 if(std::max(from.x,to.x)<std::min(start.x,end.x)-radius ||
    std::min(from.x,to.x)>std::max(start.x,end.x)+radius ||
    std::max(from.y,to.y)<std::min(start.y,end.y)-radius ||
    std::min(from.y,to.y)>std::max(start.y,end.y)+radius)return inf;
 const V local=from-start;
 const float x=local.dot(axis),y=local.dot(normal);
 const float separation=x-std::clamp(x,0.f,length);
 if(separation*separation+y*y<=radius*radius)return 0.f;
 float t=std::min(circle(from,travel,start,radius),circle(from,travel,end,radius));
 const float dy=travel.dot(normal);
 if(dy!=0.f){
  const float side=dy<0.f?radius:-radius;
  const float edge=(side-y)/dy;
  const float hit_x=x+travel.dot(axis)*edge;
  if(edge>=0.f&&edge<=1.f&&hit_x>=0.f&&hit_x<=length)t=std::min(t,edge);
 }
 return t;
}

template<class V> float shield_with_direction(V from,V to,V center,V facing,V incoming){
 if(incoming.dot(facing)<=0.58f)return std::numeric_limits<float>::infinity();
 const V front=center+facing*13.f;
 const V side=facing.orthogonal()*17.f;
 const V start=front-side,end=front+side;
 const V segment=end-start;
 const float length=segment.length();
 const float radius=2.f+bullet_radius;
 if(length<=0.0001f)return circle(from,to-from,start,radius);
 const V axis=segment/length;
 return capsule(from,to-from,start,end,axis,axis.orthogonal(),length,radius);
}
template<class V> float shield(V from,V to,V center,V facing){return shield_with_direction(from,to,center,facing,(from-to).normalized());}
}
