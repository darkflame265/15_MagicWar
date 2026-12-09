#pragma once
#include <cmath>
#include <limits>

namespace MeleeBatch {
// Inputs are immutable during a query. Preserve original candidate order
// for ties, and use the same radius-adjusted distance as gameplay.
template<class V>
int nearest(V origin,const V *points,const double *radii,int count) {
 double best=std::numeric_limits<double>::infinity();
 int choice=-1;
 for(int i=0;i<count;++i) {
  const double gap=origin.distance_to(points[i])-radii[i];
  if(gap<best){best=gap;choice=i;}
 }
 return choice;
}

template<class V,class Flag>
V separation(int slot,const V *points,const Flag *eligible,int count,double spacing) {
 V push{};
 const V origin=points[slot];
 for(int i=0;i<count;++i){
  if(i==slot||!eligible[i])continue;
  const V offset=origin-points[i];
  const double gap_sq=offset.length_squared();
  if(gap_sq>0&&gap_sq<spacing*spacing){
   const double gap=std::sqrt(gap_sq);
   push+=(offset/gap)*((spacing-gap)*5.0);
  }
 }
 return push.limit_length(62.0);
}

template<class V>
double approach_cost(V origin,V candidate,const V *reserved,int count,double spacing) {
 double penalty=0;
 for(int i=0;i<count;++i) {
  const double gap=candidate.distance_squared_to(reserved[i]);
  if(gap<spacing*spacing)penalty+=(spacing-std::sqrt(gap))*3.0;
 }
 return origin.distance_to(candidate)+penalty;
}
}
