#include "../../native/melee_batch.hpp"
#include <cassert>
#include <iostream>
#include <random>
#include <vector>
struct V {
 double x,y;
 double distance_squared_to(V p) const {const double dx=x-p.x,dy=y-p.y;return dx*dx+dy*dy;}
 double distance_to(V p) const {return std::sqrt(distance_squared_to(p));}
 double length_squared() const {return x*x+y*y;}
 V operator-(V p) const{return {x-p.x,y-p.y};}
 V operator/(double d) const{return {x/d,y/d};}
 V operator*(double d) const{return {x*d,y*d};}
 V& operator+=(V p){x+=p.x;y+=p.y;return *this;}
 V limit_length(double max) const{double d=std::sqrt(length_squared());return d>max?(*this)*(max/d):*this;}
};
int main(){
 V points[]={{10,0},{-10,0},{100,0}};
 double radii[]={5,5,20};
 assert(MeleeBatch::nearest(V{0,0},points,radii,3)==0);
 assert(MeleeBatch::nearest(V{100,0},points,radii,3)==2);
 assert(MeleeBatch::nearest(V{0,0},points,radii,0)==-1);
 V reserved[]={{10,0},{20,0}};
 assert(MeleeBatch::approach_cost(V{0,0},V{10,0},reserved,2,31)==166);
 assert(MeleeBatch::approach_cost(V{0,0},V{30,0},reserved,2,31)==126);
 assert(MeleeBatch::approach_cost(V{0,0},V{70,0},reserved,2,31)==70);
 V motion_points[]={{0,0},{10,0},{0,10},{-5,0}};
 int eligible[]={1,1,1,0};
 V push=MeleeBatch::separation(0,motion_points,eligible,4,34);
 assert(std::abs(push.x+62/std::sqrt(2.0))<1e-8&&std::abs(push.y+62/std::sqrt(2.0))<1e-8);
 motion_points[1]={100,0};
 push=MeleeBatch::separation(0,motion_points,eligible,4,34);
 assert(std::abs(push.x)<1e-8&&std::abs(push.y+62)<1e-8);
 std::mt19937 rng(20261208);
 std::uniform_real_distribution<double> coord(-1500,1500), rad(1,80);
 std::vector<V> targets(500);std::vector<double> sizes(500);
 for(int trial=0;trial<2000;++trial){
  V origin{coord(rng),coord(rng)};
  for(int i=0;i<500;++i){targets[i]={coord(rng),coord(rng)};sizes[i]=rad(rng);}
  int expected=0;
  for(int i=1;i<500;++i)
   if(origin.distance_to(targets[i])-sizes[i]<origin.distance_to(targets[expected])-sizes[expected])expected=i;
  assert(MeleeBatch::nearest(origin,targets.data(),sizes.data(),500)==expected);
  const V candidate{coord(rng),coord(rng)};
  double score=origin.distance_to(candidate);
  for(const auto &p:targets){double d=candidate.distance_to(p);if(d<31)score+=(31-d)*3;}
  assert(std::abs(MeleeBatch::approach_cost(origin,candidate,targets.data(),500,31)-score)<1e-8);
 }
 std::cout<<"PASS: 2000 nearest/approach parity trials, separation sync, radius ties and empty input\n";
}
